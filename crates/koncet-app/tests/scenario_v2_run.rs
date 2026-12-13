//! Curated scenario v2 preparation, run, and verdict tests.

use std::fs;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;

use koncet_app::{App, Clock};
use koncet_domain::TimestampUtc;
use koncet_storage::StoragePaths;

static COUNTER: AtomicU64 = AtomicU64::new(0);

struct TempDir {
    path: PathBuf,
}

impl TempDir {
    fn new(label: &str) -> Self {
        let unique = COUNTER.fetch_add(1, Ordering::SeqCst);
        let path = std::env::temp_dir().join(format!(
            "koncet-scenario-v2-{label}-{}-{unique}",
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

fn open(temp: &TempDir) -> App {
    App::open(temp.storage(), Arc::new(FixedClock(1_700_000_000_000))).unwrap()
}

#[test]
fn catalog_lists_three_valid_scenarios() {
    let temp = TempDir::new("catalog");
    let app = open(&temp);
    let items = app.list_curated_scenarios().unwrap();
    assert_eq!(items.len(), 3);
    for item in &items {
        assert!(!item.name.is_empty());
        assert!(!item.briefing.is_empty());
        assert!(item.objective_count >= 1);
        assert!(item.fault_count >= 1);
        assert!(item.service_count >= 1);
        assert!(!item.fixed_topology);
    }
}

#[test]
fn zone_loss_scenario_prepares_and_produces_a_verdict() {
    let temp = TempDir::new("zone-loss");
    let mut app = open(&temp);
    let prepared = app.prepare_curated_scenario("scn_zone_loss").unwrap();
    assert_eq!(prepared.scenario_name, "Zone Loss");
    assert_eq!(app.list_topologies(prepared.project_id).unwrap().len(), 1);

    let handle = app
        .start_curated_scenario_run(&prepared.topology_id, "scn_zone_loss", Some("42".into()))
        .unwrap();
    assert_eq!(handle.seed, "42");

    let mut finalised = false;
    for _ in 0..40 {
        let update = app.advance_topology_run(1_000).unwrap().unwrap();
        if update.finalised {
            finalised = true;
            break;
        }
    }
    assert!(finalised, "the scenario did not finish");

    let runs = app
        .list_topology_runs(Some(prepared.project_id), 10)
        .unwrap();
    assert_eq!(runs.len(), 1);
    assert_eq!(runs[0].scenario_name.as_deref(), Some("Zone Loss"));
    assert!(matches!(
        runs[0].verdict.as_deref(),
        Some("passed") | Some("failed")
    ));

    let report = app.topology_run_objectives(handle.run_id).unwrap().unwrap();
    assert_eq!(report.scenario_key, "scn_zone_loss");
    assert_eq!(report.objectives.len(), 2);
    assert!(report.total >= 2);
    assert_eq!(report.verdict, "passed");
    assert_eq!(report.met, 2);
}

#[test]
fn editing_a_topology_can_break_scenario_targets() {
    let temp = TempDir::new("broken");
    let mut app = open(&temp);
    let prepared = app.prepare_curated_scenario("scn_zone_loss").unwrap();
    let record = app.get_topology(&prepared.topology_id).unwrap();
    let mut topology = record.topology;
    topology.nodes.retain(|node| node.id != "node_app");
    assert!(topology.validate().is_valid());
    app.update_topology(&prepared.topology_id, record.revision, topology)
        .unwrap();

    let error = app
        .start_curated_scenario_run(&prepared.topology_id, "scn_zone_loss", None)
        .unwrap_err();
    assert_eq!(error.code(), "validation_failed");
}
