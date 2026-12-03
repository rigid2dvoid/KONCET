//! In-memory M1 session tests against a real app instance.

use std::fs;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;

use koncet_app::{App, Clock, PuzzlePhase};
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
            "koncet-puzzle-{label}-{}-{unique}",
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

const START: i64 = 1_700_000_000_000;

fn open(temp: &TempDir) -> App {
    App::open(temp.storage(), Arc::new(FixedClock(START))).unwrap()
}

fn bind_auth(app: &mut App, runtime: &str, database: &str) {
    app.puzzle_bind("auth", "runtime", runtime).unwrap();
    app.puzzle_bind("auth", "port", "port-8080").unwrap();
    app.puzzle_bind("auth", "memory", "mem-main").unwrap();
    app.puzzle_bind("auth", "database", database).unwrap();
}

fn bind_catalog(app: &mut App) {
    app.puzzle_bind("catalog", "runtime", "rt-r1").unwrap();
    app.puzzle_bind("catalog", "port", "port-8081").unwrap();
    app.puzzle_bind("catalog", "memory", "mem-main").unwrap();
    app.puzzle_bind("catalog", "database", "db-shared").unwrap();
}

fn bind_worker(app: &mut App) {
    app.puzzle_bind("worker", "runtime", "rt-r1").unwrap();
    app.puzzle_bind("worker", "memory", "mem-main").unwrap();
    app.puzzle_bind("worker", "database", "db-shared").unwrap();
}

fn build_b(app: &mut App) {
    app.puzzle_install("rt-r2").unwrap();
    app.puzzle_install("db-dedicated").unwrap();
    bind_auth(app, "rt-r2", "db-dedicated");
    bind_catalog(app);
}

fn build_a(app: &mut App) {
    app.puzzle_install("rt-r2").unwrap();
    app.puzzle_install("mem-main").unwrap();
    bind_auth(app, "rt-r2", "db-shared");
    bind_catalog(app);
    bind_worker(app);
}

#[test]
fn starting_the_turn_exposes_a_valid_compose_state() {
    let temp = TempDir::new("start");
    let mut app = open(&temp);

    let state = app.start_m1_puzzle().unwrap();
    assert_eq!(state.phase, PuzzlePhase::Compose);
    assert_eq!(state.turn.turn.title, "Shared Fate");
    assert_eq!(state.points_spent, 0);
    assert_eq!(state.points_left, 80);
    assert!(state.validation.is_valid());
    assert!(state.result.is_none());
    assert!(state.diagnosis.is_none());
}

#[test]
fn build_b_resolves_with_two_targets() {
    let temp = TempDir::new("build-b");
    let mut app = open(&temp);
    app.start_m1_puzzle().unwrap();
    build_b(&mut app);

    let state = app.puzzle_state().unwrap();
    assert_eq!(state.points_spent, 65);
    assert_eq!(state.points_left, 15);
    assert!(state.validation.is_valid());

    let state = app.puzzle_commit().unwrap();
    assert_eq!(state.phase, PuzzlePhase::Resolved);
    assert_eq!(state.attempt, 1);
    let result = state.result.as_ref().unwrap();
    assert_eq!(result.uptime.as_bp(), 7_970);
    assert_eq!(result.targets_met, 2);
    assert!(state.diagnosis.is_some());
}

#[test]
fn an_invalid_loadout_stays_in_compose() {
    let temp = TempDir::new("invalid");
    let mut app = open(&temp);
    app.start_m1_puzzle().unwrap();
    bind_auth(&mut app, "rt-r2", "db-shared");

    let state = app.puzzle_commit().unwrap();
    assert_eq!(state.phase, PuzzlePhase::Compose);
    assert!(state.result.is_none());
    assert!(state
        .validation
        .errors()
        .any(|issue| issue.code == "runtime_inactive"));
}

#[test]
fn diagnosis_repair_and_retry_improve_the_result() {
    let temp = TempDir::new("repair");
    let mut app = open(&temp);
    app.start_m1_puzzle().unwrap();
    build_a(&mut app);

    let resolved = app.puzzle_commit().unwrap();
    let first = resolved.result.as_ref().unwrap();
    assert_eq!(first.uptime.as_bp(), 6_500);
    assert_eq!(first.targets_met, 0);

    let diagnosed = app.puzzle_submit_diagnosis("h-db").unwrap();
    assert!(diagnosed
        .diagnosis_outcome
        .as_ref()
        .is_some_and(|outcome| outcome.correct));

    let repaired = app.puzzle_apply_repair("fix-dedicated").unwrap();
    assert_eq!(repaired.phase, PuzzlePhase::Compose);
    let auth = repaired
        .loadout
        .bindings
        .iter()
        .find(|binding| {
            binding.piece.as_str() == "auth" && binding.need == koncet_domain::NeedKind::Database
        })
        .unwrap();
    assert_eq!(auth.socket.as_str(), "db-dedicated");
    assert_eq!(repaired.points_spent, 105);
    assert!(!repaired.validation.is_valid());

    // Drop the worker and the memory upgrade to afford the isolation.
    for need in ["runtime", "memory", "database"] {
        app.puzzle_unbind("worker", need).unwrap();
    }
    app.puzzle_uninstall("mem-main").unwrap();

    let retry = app.puzzle_commit().unwrap();
    let second = retry.result.as_ref().unwrap();
    assert_eq!(retry.points_spent, 65);
    assert_eq!(second.uptime.as_bp(), 7_970);
    assert_eq!(second.targets_met, 2);
}

#[test]
fn recompose_keeps_the_loadout_and_clears_the_result() {
    let temp = TempDir::new("recompose");
    let mut app = open(&temp);
    app.start_m1_puzzle().unwrap();
    build_b(&mut app);

    let resolved = app.puzzle_commit().unwrap();
    assert_eq!(resolved.phase, PuzzlePhase::Resolved);
    let recomposed = app.puzzle_recompose().unwrap();
    assert_eq!(recomposed.phase, PuzzlePhase::Compose);
    assert_eq!(recomposed.points_spent, 65);
    assert!(recomposed.result.is_none());
    assert!(recomposed.diagnosis.is_none());
}

#[test]
fn reset_clears_the_loadout() {
    let temp = TempDir::new("reset");
    let mut app = open(&temp);
    app.start_m1_puzzle().unwrap();
    build_b(&mut app);

    let state = app.puzzle_reset().unwrap();
    assert_eq!(state.phase, PuzzlePhase::Compose);
    assert!(state.loadout.installs.is_empty());
    assert!(state.loadout.bindings.is_empty());
    assert_eq!(state.points_spent, 0);
}

#[test]
fn binding_replaces_the_previous_socket_for_the_same_need() {
    let temp = TempDir::new("replace");
    let mut app = open(&temp);
    app.start_m1_puzzle().unwrap();
    app.puzzle_bind("auth", "runtime", "rt-r2").unwrap();
    app.puzzle_bind("auth", "runtime", "rt-r1").unwrap();

    let state = app.puzzle_state().unwrap();
    let runtime_bindings: Vec<_> = state
        .loadout
        .bindings
        .iter()
        .filter(|binding| {
            binding.piece.as_str() == "auth" && binding.need == koncet_domain::NeedKind::Runtime
        })
        .collect();
    assert_eq!(runtime_bindings.len(), 1);
    assert_eq!(runtime_bindings[0].socket.as_str(), "rt-r1");
}
