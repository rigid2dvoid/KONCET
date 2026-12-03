//! Domain-level checks for the M1 puzzle turn fixture.

use koncet_domain::{BasisPoints, PuzzleTurn};

const FIXTURE: &str = include_str!("../../koncet-app/assets/m1_shared_fate.json");

fn fixture_value() -> serde_json::Value {
    serde_json::from_str(FIXTURE).expect("fixture is valid JSON")
}

fn fixture_turn() -> PuzzleTurn {
    serde_json::from_str(FIXTURE).expect("fixture matches the puzzle schema")
}

#[test]
fn fixture_is_valid() {
    let report = fixture_turn().validate();
    assert!(report.is_valid(), "unexpected issues: {report:?}");
}

#[test]
fn unknown_fields_are_rejected() {
    let mut value = fixture_value();
    value["unexpected"] = serde_json::json!(true);
    let result: Result<PuzzleTurn, _> = serde_json::from_value(value);
    assert!(result.is_err(), "strict deserialisation must reject extras");
}

#[test]
fn weights_must_be_within_range() {
    let mut value = fixture_value();
    value["pieces"][0]["weight"] = serde_json::json!(0);
    let turn: PuzzleTurn = serde_json::from_value(value).unwrap();
    let report = turn.validate();
    assert!(!report.is_valid());
    assert!(report
        .errors()
        .any(|issue| issue.code == "out_of_range" && issue.path.ends_with("/weight")));
}

#[test]
fn event_targets_must_exist() {
    let mut value = fixture_value();
    value["events"][1]["target"] = serde_json::json!("db-missing");
    let turn: PuzzleTurn = serde_json::from_value(value).unwrap();
    let report = turn.validate();
    assert!(!report.is_valid());
    assert!(report
        .errors()
        .any(|issue| issue.code == "unknown_reference" && issue.path.ends_with("/target")));
}

#[test]
fn targets_are_basis_points() {
    let turn = fixture_turn();
    assert_eq!(turn.targets.uptime, BasisPoints::from_bp(7_500));
    assert_eq!(turn.targets.flow, BasisPoints::from_bp(7_500));
}
