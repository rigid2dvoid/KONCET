//! Bridge smoke test for the M1 puzzle endpoints.

use std::fs;

use koncet_ffi::api::*;
use serde_json::Value;

fn state(raw: String) -> Value {
    serde_json::from_str(&raw).expect("puzzle state is JSON")
}

#[test]
fn puzzle_bridge_flow() {
    let root = std::env::temp_dir().join(format!("koncet-ffi-puzzle-{}", std::process::id()));
    let _ = fs::remove_dir_all(&root);
    fs::create_dir_all(&root).unwrap();

    init_app_at(root.to_string_lossy().to_string(), false).unwrap();

    let started = state(puzzle_start_m1().unwrap());
    assert_eq!(started["phase"], "compose");
    assert_eq!(started["points_spent"], 0);
    assert_eq!(started["points_left"], 80);

    let installed = state(puzzle_install("rt-r2".into()).unwrap());
    assert_eq!(installed["points_spent"], 15);

    let _ = puzzle_bind("auth".into(), "runtime".into(), "rt-r2".into()).unwrap();
    let _ = puzzle_bind("auth".into(), "port".into(), "port-8080".into()).unwrap();
    let _ = puzzle_bind("auth".into(), "memory".into(), "mem-main".into()).unwrap();
    let _ = puzzle_bind("auth".into(), "database".into(), "db-shared".into()).unwrap();
    let _ = puzzle_bind("catalog".into(), "runtime".into(), "rt-r1".into()).unwrap();
    let _ = puzzle_bind("catalog".into(), "port".into(), "port-8081".into()).unwrap();
    let _ = puzzle_bind("catalog".into(), "memory".into(), "mem-main".into()).unwrap();
    let _ = puzzle_bind("catalog".into(), "database".into(), "db-shared".into()).unwrap();
    let resolved = state(puzzle_commit().unwrap());

    assert_eq!(resolved["phase"], "resolved");
    assert_eq!(resolved["result"]["uptime"], 6_117);
    assert_eq!(resolved["result"]["targets_met"], 1);
    assert_eq!(resolved["diagnosis"]["correct_hypothesis"], "h-db");

    let diagnosed = state(puzzle_submit_diagnosis("h-db".into()).unwrap());
    assert_eq!(diagnosed["diagnosis_outcome"]["correct"], true);

    let repaired = state(puzzle_apply_repair("fix-dedicated".into()).unwrap());
    assert_eq!(repaired["phase"], "compose");
    assert_eq!(repaired["points_spent"], 65);

    let _ = puzzle_unbind("catalog".into(), "database".into()).unwrap();
    let _ = puzzle_bind("catalog".into(), "database".into(), "db-shared".into()).unwrap();
    let reset = state(puzzle_reset().unwrap());
    assert_eq!(reset["phase"], "compose");
    assert_eq!(reset["points_spent"], 0);

    shutdown_app().unwrap();
}
