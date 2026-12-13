//! Bridge round trip for live topology runs.

use std::fs;

use koncet_ffi::api::*;
use koncet_ffi::dto::{ProjectTemplateDto, TopologyRunConfigDto};

fn topology_json() -> String {
    include_str!("../../koncet-sim/tests/fixtures/topology_l1.json").to_string()
}

#[test]
fn topology_run_bridge_flow() {
    let root = std::env::temp_dir().join(format!("koncet-ffi-topology-run-{}", std::process::id()));
    let _ = fs::remove_dir_all(&root);
    fs::create_dir_all(&root).unwrap();

    init_app_at(root.to_string_lossy().to_string(), false).unwrap();
    let project = create_project(
        "Bridge topology run".into(),
        "fixture".into(),
        ProjectTemplateDto::StaticWeb,
    )
    .unwrap();
    let topology = create_topology(project.id.clone(), topology_json()).unwrap();

    let handle = start_topology_run(
        topology.id.clone(),
        Some("42".into()),
        TopologyRunConfigDto {
            max_sim_seconds: 3,
            requests_per_second: 10,
            warmup_ms: 200,
            faults: Vec::new(),
        },
    )
    .unwrap();
    assert_eq!(handle.seed, "42");
    assert_eq!(
        get_active_topology_run_id().unwrap().as_deref(),
        Some(handle.run_id.as_str())
    );

    let update = advance_topology_run(1_000).unwrap().unwrap();
    assert!(update.frame.snapshot.counters.requests > 0);
    assert!(!update.requests.is_empty());
    assert!(update.frame.snapshot.clock_ms >= 1_000);

    let paused = pause_topology_run(handle.run_id.clone()).unwrap();
    assert!(paused.frame.paused);
    let clock = paused.frame.snapshot.clock_ms;
    let still = advance_topology_run(1_000).unwrap().unwrap();
    assert_eq!(still.frame.snapshot.clock_ms, clock);

    let resumed = resume_topology_run(handle.run_id.clone()).unwrap();
    assert!(!resumed.frame.paused);
    let sped = set_topology_run_speed(handle.run_id.clone(), 4).unwrap();
    assert_eq!(sped.frame.speed, 4);
    assert!(get_active_topology_frame().unwrap().is_some());

    let stopped = stop_topology_run(handle.run_id.clone()).unwrap();
    assert!(stopped.finalised);
    assert!(stopped.frame.stopped);
    assert!(get_active_topology_run_id().unwrap().is_none());
}
