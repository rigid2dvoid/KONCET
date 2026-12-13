//! Topology persistence round trips and revision handling.

use std::fs;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};

use koncet_domain::topology::{Topology, TopologyRecord};
use koncet_domain::{Project, ProjectTemplate, SourceTree, TimestampUtc};
use koncet_storage::{Database, StoragePaths};

static COUNTER: AtomicU64 = AtomicU64::new(0);

struct TempDir {
    path: PathBuf,
}

impl TempDir {
    fn new(label: &str) -> Self {
        let unique = COUNTER.fetch_add(1, Ordering::SeqCst);
        let path = std::env::temp_dir().join(format!(
            "koncet-topology-{label}-{}-{unique}",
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
fn topology_round_trip_and_revision() {
    let temp = TempDir::new("roundtrip");
    let mut database = Database::open(temp.paths()).unwrap();
    let now = TimestampUtc::from_millis(1_700_000_000_000);

    let project = Project::new(
        "Storage topology",
        "fixture",
        ProjectTemplate::StaticWeb,
        now,
    )
    .unwrap();
    let tree = SourceTree::new(ProjectTemplate::StaticWeb.seed_files()).unwrap();
    database.create_project(&project, &tree).unwrap();

    let topology = fixture();
    let mut record = TopologyRecord::new(project.id, topology.clone(), now).unwrap();
    database.create_topology(&record).unwrap();

    let loaded = database.load_topology(&record.id).unwrap().unwrap();
    assert_eq!(loaded.id, "top_fixture");
    assert_eq!(loaded.project_id, project.id);
    assert_eq!(loaded.revision, 1);
    assert_eq!(loaded.service_count(), 1);
    assert_eq!(loaded.document_hash, topology.semantic_hash());
    assert_eq!(loaded.canonical_json, topology.canonical_json());

    let summaries = database.list_topologies(project.id, 10).unwrap();
    assert_eq!(summaries.len(), 1);
    assert_eq!(summaries[0].name, "Fixture topology");

    let mut renamed = topology.clone();
    renamed.name = "Renamed topology".into();
    record.revision = 2;
    record
        .refresh(renamed, TimestampUtc::from_millis(now.as_millis() + 1))
        .unwrap();
    database.update_topology(&record, 1).unwrap();

    let loaded = database.load_topology(&record.id).unwrap().unwrap();
    assert_eq!(loaded.revision, 2);
    assert_eq!(loaded.topology.name, "Renamed topology");

    database.delete_topology(&record.id).unwrap();
    assert!(database.load_topology(&record.id).unwrap().is_none());
}

#[test]
fn save_topology_bumps_revision() {
    let temp = TempDir::new("save");
    let mut database = Database::open(temp.paths()).unwrap();
    let now = TimestampUtc::from_millis(1_700_000_000_000);
    let project = Project::new("Storage save", "fixture", ProjectTemplate::StaticWeb, now).unwrap();
    let tree = SourceTree::new(ProjectTemplate::StaticWeb.seed_files()).unwrap();
    database.create_project(&project, &tree).unwrap();

    let mut record = TopologyRecord::new(project.id, fixture(), now).unwrap();
    database.save_topology(&mut record).unwrap();
    assert_eq!(record.revision, 1);

    let mut updated = fixture();
    updated.description = "edited".into();
    record
        .refresh(updated, TimestampUtc::from_millis(now.as_millis() + 1))
        .unwrap();
    database.save_topology(&mut record).unwrap();
    assert_eq!(record.revision, 2);

    let loaded = database.load_topology(&record.id).unwrap().unwrap();
    assert_eq!(loaded.revision, 2);
    assert_eq!(loaded.topology.description, "edited");
}

#[test]
fn migration_two_and_three_apply_to_existing_database() {
    let temp = TempDir::new("migrate");
    let paths = temp.paths();
    {
        let database = Database::open(paths.clone()).unwrap();
        assert_eq!(database.schema_version().unwrap(), 4);
        database.shutdown().unwrap();
    }

    let conn = rusqlite::Connection::open(paths.database()).unwrap();
    conn.execute_batch(
        "DROP TABLE topology_evidence;
         DROP TABLE topology_runs;
         DROP TABLE topologies;
         DELETE FROM schema_migrations WHERE version IN (2, 3);
         PRAGMA user_version = 1;",
    )
    .unwrap();
    drop(conn);

    let database = Database::open(paths).unwrap();
    assert_eq!(database.schema_version().unwrap(), 4);
    let reader = database.reader().unwrap();
    let present: i64 = reader
        .conn()
        .query_row(
            "SELECT COUNT(*) FROM sqlite_master
             WHERE type = 'table' AND name IN ('topologies', 'topology_runs', 'topology_evidence')",
            [],
            |row| row.get(0),
        )
        .unwrap();
    assert_eq!(present, 3);
}

#[test]
fn stored_hash_mismatch_is_corrupt() {
    let temp = TempDir::new("corrupt");
    let paths = temp.paths();
    let mut database = Database::open(paths.clone()).unwrap();
    let now = TimestampUtc::from_millis(1_700_000_000_000);
    let project = Project::new(
        "Storage corrupt",
        "fixture",
        ProjectTemplate::StaticWeb,
        now,
    )
    .unwrap();
    let tree = SourceTree::new(ProjectTemplate::StaticWeb.seed_files()).unwrap();
    database.create_project(&project, &tree).unwrap();
    let record = TopologyRecord::new(project.id, fixture(), now).unwrap();
    database.create_topology(&record).unwrap();

    let conn = rusqlite::Connection::open(paths.database()).unwrap();
    conn.execute(
        "UPDATE topologies SET document_hash = 'bad' WHERE id = 'top_fixture'",
        [],
    )
    .unwrap();
    drop(conn);

    let error = database.load_topology("top_fixture").unwrap_err();
    assert!(error.to_string().contains("hash"), "{error}");
}
