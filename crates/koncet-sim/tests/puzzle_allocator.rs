//! Static allocator tests for the M1 `Shared Fate` turn.

use koncet_domain::{
    Binding, InstallAction, Loadout, NeedKind, PuzzleTurn, SocketId, ValidationReport,
};
use koncet_sim::allocate;

const FIXTURE: &str = include_str!("../../koncet-domain/tests/fixtures/m1_shared_fate.json");

fn turn() -> PuzzleTurn {
    serde_json::from_str(FIXTURE).expect("fixture matches the puzzle schema")
}

fn bind(piece: &str, need: NeedKind, socket: &str) -> Binding {
    Binding {
        piece: piece.into(),
        need,
        socket: socket.into(),
    }
}

fn install_runtime(socket: &str) -> InstallAction {
    InstallAction::Runtime {
        socket: socket.into(),
    }
}

fn install_memory(socket: &str) -> InstallAction {
    InstallAction::MemoryUpgrade {
        socket: socket.into(),
    }
}

fn install_database(socket: &str) -> InstallAction {
    InstallAction::Database {
        socket: socket.into(),
    }
}

fn auth_bindings(runtime: &str, database: &str) -> Vec<Binding> {
    vec![
        bind("auth", NeedKind::Runtime, runtime),
        bind("auth", NeedKind::Port, "port-8080"),
        bind("auth", NeedKind::Memory, "mem-main"),
        bind("auth", NeedKind::Database, database),
    ]
}

fn catalog_bindings() -> Vec<Binding> {
    vec![
        bind("catalog", NeedKind::Runtime, "rt-r1"),
        bind("catalog", NeedKind::Port, "port-8081"),
        bind("catalog", NeedKind::Memory, "mem-main"),
        bind("catalog", NeedKind::Database, "db-shared"),
    ]
}

fn worker_bindings() -> Vec<Binding> {
    vec![
        bind("worker", NeedKind::Runtime, "rt-r1"),
        bind("worker", NeedKind::Memory, "mem-main"),
        bind("worker", NeedKind::Database, "db-shared"),
    ]
}

fn build_b() -> Loadout {
    let mut bindings = auth_bindings("rt-r2", "db-dedicated");
    bindings.extend(catalog_bindings());
    Loadout {
        installs: vec![install_runtime("rt-r2"), install_database("db-dedicated")],
        bindings,
        ..Loadout::default()
    }
}

fn build_a() -> Loadout {
    let mut bindings = auth_bindings("rt-r2", "db-shared");
    bindings.extend(catalog_bindings());
    bindings.extend(worker_bindings());
    Loadout {
        installs: vec![install_runtime("rt-r2"), install_memory("mem-main")],
        bindings,
        ..Loadout::default()
    }
}

fn error_codes(report: &ValidationReport) -> Vec<&str> {
    report.errors().map(|issue| issue.code.as_str()).collect()
}

#[test]
fn build_b_allocates_two_pieces_for_65_points() {
    let outcome = allocate(&turn(), &build_b());
    assert!(outcome.report.is_valid(), "{:?}", outcome.report);

    let allocation = outcome.allocation.expect("valid loadout allocates");
    assert_eq!(allocation.placed.len(), 2);
    assert_eq!(allocation.points_spent, 65);
    assert_eq!(allocation.points_left, 15);
    assert_eq!(outcome.points_left, 15);
    assert_eq!(allocation.memory_used_mb, 640);
    assert_eq!(allocation.memory_capacity_mb, 1_024);
    assert!(allocation.active_runtime.contains_key("rt-r1"));
    assert!(allocation.active_runtime.contains_key("rt-r2"));
    assert!(allocation
        .active_database
        .contains(&SocketId::from("db-dedicated")));

    let auth = allocation
        .placed
        .iter()
        .find(|piece| piece.id.as_str() == "auth")
        .unwrap();
    assert_eq!(
        auth.database_socket.as_ref().map(SocketId::as_str),
        Some("db-dedicated")
    );
}

#[test]
fn build_a_allocates_three_pieces_for_80_points() {
    let outcome = allocate(&turn(), &build_a());
    assert!(outcome.report.is_valid(), "{:?}", outcome.report);

    let allocation = outcome.allocation.expect("valid loadout allocates");
    assert_eq!(allocation.placed.len(), 3);
    assert_eq!(allocation.points_spent, 80);
    assert_eq!(allocation.points_left, 0);
    assert_eq!(allocation.memory_used_mb, 1_152);
    assert_eq!(allocation.memory_capacity_mb, 1_280);
}

#[test]
fn inactive_runtime_is_rejected() {
    let mut loadout = build_b();
    loadout.installs.retain(
        |action| !matches!(action, InstallAction::Runtime { socket } if socket.as_str() == "rt-r2"),
    );

    let outcome = allocate(&turn(), &loadout);
    assert!(outcome.allocation.is_none());
    assert!(error_codes(&outcome.report).contains(&"runtime_inactive"));
}

#[test]
fn memory_over_capacity_is_rejected() {
    let mut loadout = build_a();
    loadout
        .installs
        .retain(|action| !matches!(action, InstallAction::MemoryUpgrade { .. }));

    let outcome = allocate(&turn(), &loadout);
    assert!(outcome.allocation.is_none());
    assert!(error_codes(&outcome.report).contains(&"memory_capacity"));
}

#[test]
fn points_over_allowance_are_rejected() {
    let mut loadout = build_a();
    loadout.installs.push(install_database("db-dedicated"));

    let outcome = allocate(&turn(), &loadout);
    assert!(outcome.allocation.is_none());
    assert_eq!(outcome.points_spent, 105);
    assert_eq!(outcome.points_left, -25);
    assert!(error_codes(&outcome.report).contains(&"points_exceeded"));
}

#[test]
fn a_port_socket_cannot_be_shared() {
    let mut loadout = build_b();
    for binding in &mut loadout.bindings {
        if binding.piece.as_str() == "catalog" && binding.need == NeedKind::Port {
            binding.socket = "port-8080".into();
        }
    }

    let outcome = allocate(&turn(), &loadout);
    assert!(outcome.allocation.is_none());
    assert!(error_codes(&outcome.report).contains(&"port_conflict"));
}

#[test]
fn incomplete_piece_is_rejected() {
    let loadout = Loadout {
        installs: vec![install_runtime("rt-r2")],
        bindings: vec![bind("auth", NeedKind::Runtime, "rt-r2")],
        ..Loadout::default()
    };

    let outcome = allocate(&turn(), &loadout);
    assert!(outcome.allocation.is_none());
    assert!(error_codes(&outcome.report).contains(&"incomplete_binding"));
}

#[test]
fn offline_piece_is_allowed() {
    let outcome = allocate(&turn(), &Loadout::default());
    assert!(outcome.report.is_valid(), "{:?}", outcome.report);

    let allocation = outcome.allocation.expect("offline turn is valid");
    assert!(allocation.placed.is_empty());
    assert_eq!(allocation.points_spent, 0);
    assert_eq!(allocation.points_left, 80);
}

#[test]
fn a_piece_without_a_port_cannot_bind_one() {
    let mut loadout = build_b();
    loadout
        .bindings
        .push(bind("worker", NeedKind::Port, "port-8081"));

    let outcome = allocate(&turn(), &loadout);
    assert!(outcome.allocation.is_none());
    assert!(error_codes(&outcome.report).contains(&"unexpected_binding"));
}

#[test]
fn runtime_version_mismatch_is_rejected() {
    let mut loadout = build_b();
    for binding in &mut loadout.bindings {
        if binding.piece.as_str() == "auth" && binding.need == NeedKind::Runtime {
            binding.socket = "rt-r1".into();
        }
    }

    let outcome = allocate(&turn(), &loadout);
    assert!(outcome.allocation.is_none());
    assert!(error_codes(&outcome.report).contains(&"runtime_version_mismatch"));
}

#[test]
fn database_capacity_is_enforced() {
    let mut value: serde_json::Value = serde_json::from_str(FIXTURE).unwrap();
    value["sockets"]["database"][0]["capacity"] = serde_json::json!(1);
    let constrained: PuzzleTurn = serde_json::from_value(value).unwrap();

    let outcome = allocate(&constrained, &build_a());
    assert!(outcome.allocation.is_none());
    assert!(error_codes(&outcome.report).contains(&"database_capacity"));
}
