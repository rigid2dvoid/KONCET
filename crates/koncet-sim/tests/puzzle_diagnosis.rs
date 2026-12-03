//! Diagnosis and repair tests for the M1 `Shared Fate` turn.

mod common;

use common::{build_a, build_b, build_c, build_d, turn};
use koncet_domain::{
    DiagnosisReport, InstallAction, Loadout, NeedKind, PuzzleTurn, TurnResolution,
};
use koncet_sim::{allocate, apply_repair, diagnose, resolve_turn, submit_diagnosis};

fn diagnose_build(loadout: &Loadout) -> (PuzzleTurn, Loadout, DiagnosisReport) {
    let turn = turn();
    let outcome = allocate(&turn, loadout);
    assert!(outcome.report.is_valid(), "{:?}", outcome.report);
    let allocation = outcome.allocation.expect("valid allocation");
    let resolution: TurnResolution = resolve_turn(&turn, &allocation);
    let report = diagnose(&turn, &allocation, &resolution);
    (turn, loadout.clone(), report)
}

#[test]
fn build_a_points_to_the_shared_database() {
    let (_, _, report) = diagnose_build(&build_a());

    assert!(report.active);
    assert_eq!(report.correct_hypothesis.as_deref(), Some("h-db"));
    assert_eq!(report.hypotheses.len(), 4);
    assert!(report.symptom.contains("3 piece(s)"));

    let ids: Vec<&str> = report
        .evidence
        .iter()
        .map(|item| item.id.as_str())
        .collect();
    assert!(ids.contains(&"event-db-spike"));
    assert!(ids.contains(&"log-db-latency"));
    assert!(ids.contains(&"metric-db-connections"));
    assert!(ids.contains(&"obs-auth"));
    assert!(ids.contains(&"obs-traffic-ended"));

    let isolation = report
        .repairs
        .iter()
        .find(|repair| repair.id == "fix-dedicated")
        .expect("isolation is available");
    assert_eq!(isolation.points, 25);
    assert_eq!(
        isolation.target_piece.as_ref().map(|piece| piece.as_str()),
        Some("auth")
    );
    assert_eq!(
        isolation.socket.as_ref().map(|socket| socket.as_str()),
        Some("db-dedicated")
    );
}

#[test]
fn correct_hypothesis_recommends_isolation() {
    let (_, _, report) = diagnose_build(&build_a());

    let correct = submit_diagnosis(&report, "h-db");
    assert!(correct.correct);
    assert_eq!(correct.recommended_repair.as_deref(), Some("fix-dedicated"));

    let wrong = submit_diagnosis(&report, "h-memory");
    assert!(!wrong.correct);
    assert!(wrong.recommended_repair.is_none());
}

#[test]
fn isolation_rebinds_the_target_piece() {
    let (turn, loadout, report) = diagnose_build(&build_a());
    let repaired = apply_repair(&turn, &loadout, &report, "fix-dedicated").unwrap();

    assert!(repaired.installs.iter().any(|action| {
        matches!(action, InstallAction::Database { socket } if socket.as_str() == "db-dedicated")
    }));
    let auth = repaired
        .bindings
        .iter()
        .find(|binding| binding.piece.as_str() == "auth" && binding.need == NeedKind::Database)
        .expect("auth has a database binding");
    assert_eq!(auth.socket.as_str(), "db-dedicated");

    // The repair alone overspends the current composition; the player must drop
    // a piece and the memory upgrade. The resulting build B is valid and better.
    let overspent = allocate(&turn, &repaired);
    assert!(!overspent.report.is_valid());
    assert!(overspent
        .report
        .errors()
        .any(|issue| issue.code == "points_exceeded"));

    let retry = allocate(&turn, &build_b());
    assert!(retry.report.is_valid());
    let allocation = retry.allocation.unwrap();
    assert_eq!(allocation.points_spent, 65);
}

#[test]
fn build_b_does_not_offer_an_occupied_isolation_socket() {
    let (_, _, report) = diagnose_build(&build_b());

    assert!(report.active);
    assert_eq!(report.correct_hypothesis.as_deref(), Some("h-db"));
    let isolation = report
        .repairs
        .iter()
        .find(|repair| repair.id == "fix-dedicated");
    assert!(
        isolation.is_none(),
        "db-dedicated is already occupied by auth"
    );
    assert!(report
        .repairs
        .iter()
        .any(|repair| repair.id == "fix-memory"));
    assert!(report.explanation.contains("dedicated database"));
}

#[test]
fn build_d_has_no_event_driven_incident() {
    let (_, _, report) = diagnose_build(&build_d());

    assert!(!report.active);
    assert!(report.hypotheses.is_empty());
    assert!(report.repairs.is_empty());
    assert!(report.correct_hypothesis.is_none());
}

#[test]
fn build_c_offers_isolation_for_auth() {
    let (_, _, report) = diagnose_build(&build_c());

    assert!(report.active);
    let isolation = report
        .repairs
        .iter()
        .find(|repair| repair.id == "fix-dedicated")
        .expect("isolation is available");
    assert_eq!(
        isolation.target_piece.as_ref().map(|piece| piece.as_str()),
        Some("auth")
    );
}

#[test]
fn diagnosis_is_deterministic() {
    let first = diagnose_build(&build_a()).2;
    let second = diagnose_build(&build_a()).2;
    assert_eq!(first, second);
}

#[test]
fn unknown_repair_is_rejected() {
    let (turn, loadout, report) = diagnose_build(&build_a());
    let error = apply_repair(&turn, &loadout, &report, "fix-unknown").unwrap_err();
    assert_eq!(error.code(), "unknown_repair");
}
