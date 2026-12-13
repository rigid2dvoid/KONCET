//! Golden L1 runs: the three curated scenarios must produce identical results
//! 100 consecutive times for the same seed.

use std::collections::BTreeMap;
use std::fs;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;

use koncet_app::{App, Clock};
use koncet_domain::TimestampUtc;
use koncet_storage::{StoragePaths, TopologyEvidenceRecord, TopologyRunRecord};
use serde_json::Value;

static COUNTER: AtomicU64 = AtomicU64::new(0);

struct TempDir {
    path: PathBuf,
}

impl TempDir {
    fn new(label: &str) -> Self {
        let unique = COUNTER.fetch_add(1, Ordering::SeqCst);
        let path = std::env::temp_dir().join(format!(
            "koncet-golden-{label}-{}-{unique}",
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

const SCENARIOS: [&str; 3] = ["scn_zone_loss", "scn_cache_storm", "scn_locked_down"];
const REPEATS: usize = 100;

#[test]
fn curated_scenarios_are_golden_for_one_hundred_runs() {
    let temp = TempDir::new("curated");
    let mut app = open(&temp);
    for key in SCENARIOS {
        let prepared = app.prepare_curated_scenario(key).unwrap();
        let mut baseline: Option<String> = None;
        for iteration in 0..REPEATS {
            let handle = app
                .start_curated_scenario_run(&prepared.topology_id, key, Some("42".into()))
                .unwrap();
            let mut finalised = false;
            for _ in 0..60 {
                let update = app.advance_topology_run(1_000).unwrap().unwrap();
                if update.finalised {
                    finalised = true;
                    break;
                }
            }
            assert!(finalised, "{key} did not finish on iteration {iteration}");

            let record = app.get_topology_run(handle.run_id).unwrap();
            let evidence = load_evidence(&app, handle.run_id);
            let fingerprint = fingerprint(&record, &evidence);
            match &baseline {
                None => baseline = Some(fingerprint),
                Some(expected) => assert_eq!(
                    &fingerprint, expected,
                    "{key} diverged on iteration {iteration}"
                ),
            }
        }
        eprintln!("{key}: {REPEATS} identical runs");
    }
}

fn load_evidence(app: &App, run_id: koncet_domain::RunId) -> Vec<TopologyEvidenceRecord> {
    let mut all = Vec::new();
    for kind in ["event", "log", "metric", "request"] {
        all.extend(
            app.load_topology_evidence(run_id, Some(kind), 0, 100_000)
                .unwrap(),
        );
    }
    all
}

fn fingerprint(record: &TopologyRunRecord, evidence: &[TopologyEvidenceRecord]) -> String {
    let mut snapshot: Value = serde_json::from_str(&record.snapshot_json).unwrap();
    if let Some(object) = snapshot.as_object_mut() {
        object.remove("run_id");
        object.remove("project_id");
        object.remove("topology_id");
    }
    let mut counts: BTreeMap<&str, usize> = BTreeMap::new();
    for item in evidence {
        *counts.entry(item.kind.as_str()).or_default() += 1;
    }
    format!(
        "status={}\nresult={}\nverdict={}\ncounters={}\nsnapshot={}\nobjectives={}\nevidence={:?}",
        record.status,
        record.result,
        record.verdict.as_deref().unwrap_or(""),
        record.counters_json,
        snapshot,
        record.objectives_json.as_deref().unwrap_or(""),
        counts,
    )
}
