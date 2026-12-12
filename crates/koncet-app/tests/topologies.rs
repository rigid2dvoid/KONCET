//! App-level topology use cases: create, list, load, update, and delete.

use std::fs;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;

use koncet_app::{App, Clock, CreateProjectInput};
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
            "koncet-app-topology-{label}-{}-{unique}",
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

fn fixture() -> Topology {
    Topology::from_json(include_str!(
        "../../koncet-domain/tests/fixtures/topology_minimal.json"
    ))
    .unwrap()
}

fn project(app: &mut App) -> koncet_domain::ProjectId {
    app.create_project(CreateProjectInput {
        name: "Topology project".into(),
        description: "fixture".into(),
        template: ProjectTemplate::StaticWeb,
    })
    .unwrap()
    .project
    .id
}

#[test]
fn create_list_load_update_delete() {
    let temp = TempDir::new("crud");
    let mut app = open(&temp);
    let project_id = project(&mut app);

    let created = app.create_topology(project_id, fixture()).unwrap();
    assert_eq!(created.revision, 1);
    assert_eq!(created.id, "top_fixture");

    let summaries = app.list_topologies(project_id).unwrap();
    assert_eq!(summaries.len(), 1);
    assert_eq!(summaries[0].service_count, 1);

    let loaded = app.get_topology("top_fixture").unwrap();
    assert_eq!(loaded.topology.name, "Fixture topology");

    let mut edited = loaded.topology.clone();
    edited.name = "Edited topology".into();
    let updated = app.update_topology("top_fixture", 1, edited).unwrap();
    assert_eq!(updated.revision, 2);
    assert_eq!(updated.topology.name, "Edited topology");

    app.delete_topology("top_fixture").unwrap();
    assert!(app.get_topology("top_fixture").is_err());
}

#[test]
fn one_topology_per_project() {
    let temp = TempDir::new("single");
    let mut app = open(&temp);
    let project_id = project(&mut app);
    app.create_topology(project_id, fixture()).unwrap();

    let error = app.create_topology(project_id, fixture()).unwrap_err();
    assert_eq!(error.code(), "topology_exists");
}

#[test]
fn generated_id_and_unique_name() {
    let temp = TempDir::new("generated");
    let mut app = open(&temp);
    let project_id = project(&mut app);

    let mut topology = fixture();
    topology.id = String::new();
    topology.name = "Untitled".into();
    let created = app.create_topology(project_id, topology).unwrap();
    assert!(created.id.starts_with("top_"));
    assert_eq!(created.topology.name, "Untitled");
}

#[test]
fn update_rejects_id_change() {
    let temp = TempDir::new("id");
    let mut app = open(&temp);
    let project_id = project(&mut app);
    let created = app.create_topology(project_id, fixture()).unwrap();

    let mut edited = created.topology.clone();
    edited.id = "top_other".into();
    let error = app.update_topology("top_fixture", 1, edited).unwrap_err();
    assert_eq!(error.code(), "topology_id_mismatch");
}
