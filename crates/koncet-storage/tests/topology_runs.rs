//! Topology run history and evidence persistence.

use std::fs;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};

use koncet_domain::topology::{Topology, TopologyRecord};
use koncet_domain::{Project, ProjectTemplate, RunId, SourceTree, TimestampUtc};
use koncet_storage::{
    Database, StorageError, StoragePaths, TopologyEvidenceRecord, TopologyRunRecord,
};

static COUNTER: AtomicU64 = AtomicU64::new(0);

struct TempDir {
    path: PathBuf,
}

impl TempDir {
    fn new(label: &str) -> Self {
        let unique = COUNTER.fetch_add(1, Ordering::SeqCst);
        let path = std::env::temp_dir().join(format!(
            "koncet-topology-run-storage-{label}-{}-{unique}",
            std::process::id()
        ));
        let _ = fs::remove_dir_all(&path);
        fs::create_dir_all(&path).unwrap();
        Self { path }
    }

    fn paths(&self) -> StoragePaths {
        StoragePaths::at(self.path.join("data"))
    }
}

impl Drop for TempDir {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.path);
    }
}

fn fixture() -> Topology {
    Topology::from_json(include_str!(
        "../../koncet-domain/tests/fixtures/topology_minimal.json"
    ))
    .unwrap()
}

#[test]
fn run_and_evidence_round_trip() {
    let temp = TempDir::new("roundtrip");
    let mut database = Database::open(temp.paths()).unwrap();
    let now = TimestampUtc::from_millis(1_700_000_000_000);

    let project = Project::new(
        "Topology history",
        "fixture",
        ProjectTemplate::StaticWeb,
        now,
    )
    .unwrap();
    let tree = SourceTree::new(ProjectTemplate::StaticWeb.seed_files()).unwrap();
    database.create_project(&project, &tree).unwrap();
    let topology = fixture();
    let topology_record = TopologyRecord::new(project.id, topology.clone(), now).unwrap();
    database.create_topology(&topology_record).unwrap();

    let run_id = RunId::new();
    let record = TopologyRunRecord {
        id: run_id,
        project_id: project.id,
        topology_id: topology_record.id.clone(),
        topology_name: topology_record.topology.name.clone(),
        topology_hash: topology.semantic_hash(),
        seed: "42".into(),
        config_json: r#"{"max_sim_seconds":3}"#.into(),
        status: "completed".into(),
        result: "healthy".into(),
        started_at: now,
        ended_at: TimestampUtc::from_millis(now.as_millis() + 3_000),
        clock_ms: 3_000,
        counters_json: r#"{"requests":10}"#.into(),
        snapshot_json: "{}".into(),
        scenario_key: None,
        scenario_name: None,
        scenario_hash: None,
        objectives_json: None,
        verdict: None,
    };
    let evidence = vec![
        TopologyEvidenceRecord {
            kind: "event".into(),
            seq: 1,
            at_ms: 0,
            payload_json: r#"{"type":"topology.run_started"}"#.into(),
        },
        TopologyEvidenceRecord {
            kind: "request".into(),
            seq: 1,
            at_ms: 1_000,
            payload_json: r#"{"status":200}"#.into(),
        },
        TopologyEvidenceRecord {
            kind: "metric".into(),
            seq: 1,
            at_ms: 1_000,
            payload_json: r#"{"metric":"requests"}"#.into(),
        },
    ];
    database.save_topology_run(&record, &evidence).unwrap();

    let loaded = database.load_topology_run(run_id).unwrap().unwrap();
    assert_eq!(loaded.id, run_id);
    assert_eq!(loaded.status, "completed");
    assert_eq!(loaded.clock_ms, 3_000);

    let runs = database.list_topology_runs(Some(project.id), 10).unwrap();
    assert_eq!(runs.len(), 1);
    assert_eq!(runs[0].topology_name, "Fixture topology");

    let events = database
        .load_topology_evidence(run_id, Some("event"), 0, 10)
        .unwrap();
    assert_eq!(events.len(), 1);
    assert_eq!(events[0].kind, "event");

    let all = database
        .load_topology_evidence(run_id, None, 0, 10)
        .unwrap();
    assert_eq!(all.len(), 3);

    database.delete_topology_run(run_id).unwrap();
    assert!(database.load_topology_run(run_id).unwrap().is_none());
}

#[test]
fn topology_with_runs_cannot_be_deleted() {
    let temp = TempDir::new("protect");
    let mut database = Database::open(temp.paths()).unwrap();
    let now = TimestampUtc::from_millis(1_700_000_000_000);
    let project = Project::new(
        "Topology protect",
        "fixture",
        ProjectTemplate::StaticWeb,
        now,
    )
    .unwrap();
    let tree = SourceTree::new(ProjectTemplate::StaticWeb.seed_files()).unwrap();
    database.create_project(&project, &tree).unwrap();
    let topology = fixture();
    let topology_record = TopologyRecord::new(project.id, topology.clone(), now).unwrap();
    database.create_topology(&topology_record).unwrap();

    let record = TopologyRunRecord {
        id: RunId::new(),
        project_id: project.id,
        topology_id: topology_record.id.clone(),
        topology_name: topology_record.topology.name.clone(),
        topology_hash: topology.semantic_hash(),
        seed: "42".into(),
        config_json: "{}".into(),
        status: "completed".into(),
        result: "healthy".into(),
        started_at: now,
        ended_at: now,
        clock_ms: 0,
        counters_json: "{}".into(),
        snapshot_json: "{}".into(),
        scenario_key: None,
        scenario_name: None,
        scenario_hash: None,
        objectives_json: None,
        verdict: None,
    };
    database.save_topology_run(&record, &[]).unwrap();

    let error = database.delete_topology(&topology_record.id).unwrap_err();
    assert!(matches!(error, StorageError::Conflict(_)));
}
