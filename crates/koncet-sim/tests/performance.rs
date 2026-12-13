//! A loose L1 performance budget for the headless topology engine.
//!
//! The budget is intentionally generous in debug builds. It catches accidental
//! quadratic work without turning CI timing into a flaky test.

use std::time::Instant;

use koncet_domain::topology::Topology;
use koncet_domain::{ProjectId, RunId, TimestampUtc};
use koncet_sim::{
    TopologyEngine, TopologyInputs, TopologyRunConfig, TopologyRunStatus, TOPOLOGY_TICK_MS,
};

fn topology() -> Topology {
    Topology::from_json(include_str!("fixtures/topology_l1.json")).unwrap()
}

#[test]
fn a_twenty_second_l1_run_finishes_within_the_budget() {
    let ticks = 20_000 / TOPOLOGY_TICK_MS as u64;
    let started = Instant::now();
    let mut engine = TopologyEngine::start(TopologyInputs {
        run_id: RunId::parse("01900000-0000-7000-8000-000000000001").unwrap(),
        project_id: ProjectId::parse("01900000-0000-7000-8000-000000000002").unwrap(),
        topology: topology(),
        seed: 42,
        started_at: TimestampUtc::from_millis(1_700_000_000_000),
        app_version: "0.4.0-rc.1".into(),
        engine_version: "0.4.0-rc.1".into(),
        config: TopologyRunConfig {
            max_sim_seconds: 20,
            requests_per_second: 20,
            warmup_ms: 200,
            faults: Vec::new(),
        },
    })
    .unwrap();
    engine.advance_ticks(ticks);
    let elapsed = started.elapsed();
    let snapshot = engine.snapshot();

    assert_eq!(snapshot.status, TopologyRunStatus::Completed);
    assert!(snapshot.counters.requests > 0);
    assert!(
        elapsed.as_secs() < 5,
        "20 simulated seconds took {elapsed:?}, above the 5s debug budget"
    );
}
