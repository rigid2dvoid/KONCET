//! App-level live topology run session tests.

use std::fs;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;

use koncet_app::{App, Clock, CreateProjectInput, StartTopologyRunInput, TopologyRunConfig};
use koncet_domain::topology::Topology;
use koncet_domain::{ProjectTemplate, TimestampUtc};
use koncet_storage::StoragePaths;

static COUNTER: AtomicU64 = AtomicU64::new(0);

struct TempDir {
    path: PathBuf,
}

impl TempDir {
    fn new(label: &str) -> Self {
        let unique = COUNTER.fetch_add(1, Ordering::SeqCst);
        let path = std::env::temp_dir().join(format!(
            "koncet-topology-run-{label}-{}-{unique}",
            std::process::id()
        ));
        let _ = fs::remove_dir_all(&path);
        fs::create_dir_all(&path).unwrap();
        Self { path }
    }

    fn storage(&self) -> StoragePaths {
        StoragePaths::at(self.path.join("data"))
    }
}

impl Drop for TempDir {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.path);
    }
}

#[derive(Debug, Clone, Copy)]
struct FixedClock(i64);

impl Clock for FixedClock {
    fn now(&self) -> TimestampUtc {
        TimestampUtc::from_millis(self.0)
    }
}

const START: i64 = 1_700_000_000_000;

fn open(temp: &TempDir) -> App {
    App::open(temp.storage(), Arc::new(FixedClock(START))).unwrap()
}

fn topology() -> Topology {
    Topology::from_json(include_str!(
        "../../koncet-sim/tests/fixtures/topology_l1.json"
    ))
    .unwrap()
}

fn config() -> TopologyRunConfig {
    TopologyRunConfig {
        max_sim_seconds: 3,
        requests_per_second: 10,
        warmup_ms: 200,
        faults: Vec::new(),
    }
}

fn setup(app: &mut App) -> String {
    let project = app
        .create_project(CreateProjectInput {
            name: "Topology run".into(),
            description: "fixture".into(),
            template: ProjectTemplate::StaticWeb,
        })
        .unwrap();
    app.create_topology(project.project.id, topology())
        .unwrap()
        .id
}

#[test]
fn start_advance_pause_resume_stop() {
    let temp = TempDir::new("controls");
    let mut app = open(&temp);
    let topology_id = setup(&mut app);

    let handle = app
        .start_topology_run(StartTopologyRunInput {
            topology_id: topology_id.clone(),
            seed: Some("42".into()),
            config: config(),
            scenario: None,
        })
        .unwrap();
    assert_eq!(handle.seed, "42");
    assert_eq!(app.active_topology_run_id(), Some(handle.run_id));
    assert_eq!(handle.topology_id, topology_id);

    let update = app.advance_topology_run(1_000).unwrap().unwrap();
    assert!(update.frame.snapshot.counters.requests > 0);
    assert!(update.frame.snapshot.clock_ms >= 1_000);
    assert!(!update.requests.is_empty());

    let paused = app.pause_topology_run(handle.run_id).unwrap();
    assert!(paused.frame.paused);
    let clock = paused.frame.snapshot.clock_ms;
    let still = app.advance_topology_run(1_000).unwrap().unwrap();
    assert_eq!(still.frame.snapshot.clock_ms, clock);
    assert!(still.frame.paused);

    let resumed = app.resume_topology_run(handle.run_id).unwrap();
    assert!(!resumed.frame.paused);
    let sped = app.set_topology_run_speed(handle.run_id, 4).unwrap();
    assert_eq!(sped.frame.speed, 4);

    let stopped = app.stop_topology_run(handle.run_id).unwrap();
    assert!(stopped.finalised);
    assert!(stopped.frame.stopped);
    assert!(app.active_topology_run_id().is_none());

    let runs = app.list_topology_runs(None, 10).unwrap();
    assert_eq!(runs.len(), 1);
    assert_eq!(runs[0].status, "cancelled");
}

#[test]
fn only_one_active_run() {
    let temp = TempDir::new("single");
    let mut app = open(&temp);
    let topology_id = setup(&mut app);
    app.start_topology_run(StartTopologyRunInput {
        topology_id: topology_id.clone(),
        seed: Some("42".into()),
        config: config(),
        scenario: None,
    })
    .unwrap();

    let error = app
        .start_topology_run(StartTopologyRunInput {
            topology_id,
            seed: Some("43".into()),
            config: config(),
            scenario: None,
        })
        .unwrap_err();
    assert_eq!(error.code(), "active_run_exists");
}

#[test]
fn run_completes_and_releases_the_session() {
    let temp = TempDir::new("complete");
    let mut app = open(&temp);
    let topology_id = setup(&mut app);
    let project_id = app.get_topology(&topology_id).unwrap().project_id;
    let handle = app
        .start_topology_run(StartTopologyRunInput {
            topology_id,
            seed: Some("42".into()),
            config: TopologyRunConfig {
                max_sim_seconds: 1,
                ..config()
            },
            scenario: None,
        })
        .unwrap();

    let update = app.advance_topology_run(2_000).unwrap().unwrap();
    assert!(update.finalised);
    assert!(app.active_topology_run_id().is_none());

    let runs = app.list_topology_runs(Some(project_id), 10).unwrap();
    assert_eq!(runs.len(), 1);
    assert_eq!(runs[0].status, "completed");
    let detail = app.get_topology_run(handle.run_id).unwrap();
    assert_eq!(detail.status, "completed");
    assert_eq!(detail.result, "healthy");
    let evidence = app
        .load_topology_evidence(handle.run_id, Some("event"), 0, 100)
        .unwrap();
    assert!(!evidence.is_empty());
}

#[test]
fn invalid_speed_is_rejected() {
    let temp = TempDir::new("speed");
    let mut app = open(&temp);
    let topology_id = setup(&mut app);
    let handle = app
        .start_topology_run(StartTopologyRunInput {
            topology_id,
            seed: Some("42".into()),
            config: config(),
            scenario: None,
        })
        .unwrap();
    let error = app.set_topology_run_speed(handle.run_id, 3).unwrap_err();
    assert_eq!(error.code(), "invalid_speed");
}
