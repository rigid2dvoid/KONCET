//! Shared fixtures and loadout builders for puzzle tests.

#![allow(dead_code)]

use koncet_domain::{Binding, InstallAction, Loadout, NeedKind, PuzzleTurn};

pub const FIXTURE: &str = include_str!("../../../koncet-domain/tests/fixtures/m1_shared_fate.json");

pub fn turn() -> PuzzleTurn {
    serde_json::from_str(FIXTURE).expect("fixture matches the puzzle schema")
}

pub fn bind(piece: &str, need: NeedKind, socket: &str) -> Binding {
    Binding {
        piece: piece.into(),
        need,
        socket: socket.into(),
    }
}

pub fn install_runtime(socket: &str) -> InstallAction {
    InstallAction::Runtime {
        socket: socket.into(),
    }
}

pub fn install_memory(socket: &str) -> InstallAction {
    InstallAction::MemoryUpgrade {
        socket: socket.into(),
    }
}

pub fn install_database(socket: &str) -> InstallAction {
    InstallAction::Database {
        socket: socket.into(),
    }
}

pub fn auth_bindings(runtime: &str, database: &str) -> Vec<Binding> {
    vec![
        bind("auth", NeedKind::Runtime, runtime),
        bind("auth", NeedKind::Port, "port-8080"),
        bind("auth", NeedKind::Memory, "mem-main"),
        bind("auth", NeedKind::Database, database),
    ]
}

pub fn catalog_bindings() -> Vec<Binding> {
    vec![
        bind("catalog", NeedKind::Runtime, "rt-r1"),
        bind("catalog", NeedKind::Port, "port-8081"),
        bind("catalog", NeedKind::Memory, "mem-main"),
        bind("catalog", NeedKind::Database, "db-shared"),
    ]
}

pub fn worker_bindings() -> Vec<Binding> {
    vec![
        bind("worker", NeedKind::Runtime, "rt-r1"),
        bind("worker", NeedKind::Memory, "mem-main"),
        bind("worker", NeedKind::Database, "db-shared"),
    ]
}

/// All three pieces, shared database, memory upgrade. 80 points.
pub fn build_a() -> Loadout {
    let mut bindings = auth_bindings("rt-r2", "db-shared");
    bindings.extend(catalog_bindings());
    bindings.extend(worker_bindings());
    Loadout {
        installs: vec![install_runtime("rt-r2"), install_memory("mem-main")],
        bindings,
        ..Loadout::default()
    }
}

/// Auth isolated, catalog shared, worker offline. 65 points.
pub fn build_b() -> Loadout {
    let mut bindings = auth_bindings("rt-r2", "db-dedicated");
    bindings.extend(catalog_bindings());
    Loadout {
        installs: vec![install_runtime("rt-r2"), install_database("db-dedicated")],
        bindings,
        ..Loadout::default()
    }
}

/// Auth and catalog shared, worker offline. 40 points.
pub fn build_c() -> Loadout {
    let mut bindings = auth_bindings("rt-r2", "db-shared");
    bindings.extend(catalog_bindings());
    Loadout {
        installs: vec![install_runtime("rt-r2")],
        bindings,
        ..Loadout::default()
    }
}

/// Auth isolated, everything else offline. 55 points.
pub fn build_d() -> Loadout {
    Loadout {
        installs: vec![install_runtime("rt-r2"), install_database("db-dedicated")],
        bindings: auth_bindings("rt-r2", "db-dedicated"),
        ..Loadout::default()
    }
}
