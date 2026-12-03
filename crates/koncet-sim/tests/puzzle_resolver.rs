//! Golden resolution tests for the M1 `Shared Fate` turn.

mod common;

use common::{build_a, build_b, build_c, build_d, turn};
use koncet_domain::{BasisPoints, Loadout, TurnResolution};
use koncet_sim::{allocate, resolve_turn};

fn resolve(loadout: &Loadout) -> TurnResolution {
    let turn = turn();
    let outcome = allocate(&turn, loadout);
    assert!(outcome.report.is_valid(), "{:?}", outcome.report);
    resolve_turn(&turn, &outcome.allocation.expect("valid allocation"))
}

fn bp(value: u16) -> BasisPoints {
    BasisPoints::from_bp(value)
}

#[test]
fn build_a_golden() {
    let result = resolve(&build_a());

    assert_eq!(result.uptime, bp(6_500));
    assert_eq!(result.flow, bp(6_156));
    assert_eq!(result.points_spent, 80);
    assert_eq!(result.points_left, 0);
    assert_eq!(result.targets_met, 0);
    assert_eq!(result.targets_total, 3);
    assert_eq!(result.primary_reason.as_deref(), Some("db_latency_spike"));
}

#[test]
fn build_b_golden() {
    let result = resolve(&build_b());

    assert_eq!(result.uptime, bp(7_970));
    assert_eq!(result.flow, bp(7_627));
    assert_eq!(result.points_spent, 65);
    assert_eq!(result.points_left, 15);
    assert_eq!(result.targets_met, 2);
    assert_eq!(result.primary_reason.as_deref(), Some("point_pressure"));

    let auth = result
        .pieces
        .iter()
        .find(|piece| piece.piece.as_str() == "auth")
        .unwrap();
    assert!(auth.placed);
    assert_eq!(auth.availability, bp(10_000));
    assert_eq!(auth.flow, bp(10_000));

    let catalog = result
        .pieces
        .iter()
        .find(|piece| piece.piece.as_str() == "catalog")
        .unwrap();
    assert!(catalog.placed);
    assert_eq!(catalog.availability, bp(6_500));
    assert_eq!(catalog.flow, bp(5_666));

    let worker = result
        .pieces
        .iter()
        .find(|piece| piece.piece.as_str() == "worker")
        .unwrap();
    assert!(!worker.placed);
    assert_eq!(worker.availability, bp(0));
    assert_eq!(worker.flow, bp(0));
}

#[test]
fn build_c_golden() {
    let result = resolve(&build_c());

    assert_eq!(result.uptime, bp(6_117));
    assert_eq!(result.flow, bp(5_774));
    assert_eq!(result.points_spent, 40);
    assert_eq!(result.points_left, 40);
    assert_eq!(result.targets_met, 1);
    assert_eq!(result.primary_reason.as_deref(), Some("db_latency_spike"));
}

#[test]
fn build_d_golden() {
    let result = resolve(&build_d());

    assert_eq!(result.uptime, bp(5_294));
    assert_eq!(result.flow, bp(5_294));
    assert_eq!(result.points_spent, 55);
    assert_eq!(result.points_left, 25);
    assert_eq!(result.targets_met, 1);
    assert_eq!(result.primary_reason.as_deref(), Some("coverage"));
}

#[test]
fn resolution_is_deterministic() {
    let first = resolve(&build_b());
    let second = resolve(&build_b());
    assert_eq!(first, second);
}

#[test]
fn samples_cover_every_second() {
    let result = resolve(&build_b());
    assert_eq!(result.samples.len(), 120);
    assert_eq!(result.samples.first().unwrap().at_s, 1);
    assert_eq!(result.samples.last().unwrap().at_s, 120);
}

#[test]
fn events_are_ordered_by_time() {
    let result = resolve(&build_b());
    assert_eq!(result.events.len(), 2);
    assert_eq!(result.events[0].id, "traffic-surge");
    assert_eq!(result.events[0].at_s, 20);
    assert_eq!(result.events[1].id, "db-spike");
    assert_eq!(result.events[1].at_s, 60);
}

#[test]
fn an_empty_loadout_is_degraded_but_valid() {
    let result = resolve(&Loadout::default());

    assert_eq!(result.uptime, bp(0));
    assert_eq!(result.flow, bp(0));
    assert_eq!(result.points_spent, 0);
    assert_eq!(result.points_left, 80);
    assert_eq!(result.targets_met, 1);
    assert_eq!(result.primary_reason.as_deref(), Some("coverage"));
}
