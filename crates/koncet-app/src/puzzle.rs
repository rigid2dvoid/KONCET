//! In-memory M1 puzzle session.
//!
//! The turn is authored data embedded as an asset. The session owns the
//! loadout and the last result; SQLite persistence is intentionally deferred
//! until the M1 playtest gate passes.

use serde::{Deserialize, Serialize};

use koncet_domain::{
    Allocation, Binding, DatabaseMode, DiagnosisOutcome, DiagnosisReport, InstallAction, Loadout,
    NeedKind, PuzzleTurn, TurnResolution, ValidationReport,
};
use koncet_sim::{allocate, apply_repair, diagnose, resolve_turn, submit_diagnosis};

use crate::app::App;
use crate::error::{AppError, AppResult};

const M1_SEED_JSON: &str = include_str!("../assets/m1_shared_fate.json");

/// Phase of the current turn.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PuzzlePhase {
    Compose,
    Resolved,
}

/// Everything the composition screen needs for one turn.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PuzzleState {
    pub turn: PuzzleTurn,
    pub loadout: Loadout,
    pub phase: PuzzlePhase,
    pub allocation: Option<Allocation>,
    pub points_spent: u32,
    /// May be negative while the loadout overspends the turn allowance.
    pub points_left: i64,
    pub validation: ValidationReport,
    pub result: Option<TurnResolution>,
    pub diagnosis: Option<DiagnosisReport>,
    pub diagnosis_outcome: Option<DiagnosisOutcome>,
    pub attempt: u32,
    /// `None` means retries are unlimited (the M1 gate behaviour).
    pub max_attempts: Option<u32>,
}

pub(crate) struct PuzzleSession {
    state: PuzzleState,
}

impl PuzzleSession {
    fn new(turn: PuzzleTurn) -> Self {
        let mut state = PuzzleState {
            turn,
            loadout: Loadout::default(),
            phase: PuzzlePhase::Compose,
            allocation: None,
            points_spent: 0,
            points_left: 0,
            validation: ValidationReport::new(),
            result: None,
            diagnosis: None,
            diagnosis_outcome: None,
            attempt: 0,
            max_attempts: None,
        };
        recompute(&mut state);
        Self { state }
    }

    fn install(&mut self, socket_id: &str) -> AppResult<()> {
        let turn = &self.state.turn;
        if let Some(socket) = turn
            .sockets
            .runtime
            .iter()
            .find(|socket| socket.id.as_str() == socket_id)
        {
            if socket.active {
                return Err(AppError::conflict(
                    "socket_already_active",
                    format!("runtime socket {socket_id} is already active"),
                ));
            }
            self.push_install(InstallAction::Runtime {
                socket: socket.id.clone(),
            });
        } else if let Some(socket) = turn
            .sockets
            .memory
            .iter()
            .find(|socket| socket.id.as_str() == socket_id)
        {
            if socket.upgrade.is_none() {
                return Err(AppError::conflict(
                    "socket_not_upgradable",
                    format!("memory socket {socket_id} has no upgrade"),
                ));
            }
            self.push_install(InstallAction::MemoryUpgrade {
                socket: socket.id.clone(),
            });
        } else if let Some(socket) = turn
            .sockets
            .database
            .iter()
            .find(|socket| socket.id.as_str() == socket_id)
        {
            if socket.active {
                return Err(AppError::conflict(
                    "socket_already_active",
                    format!("database socket {socket_id} is already active"),
                ));
            }
            if socket.mode != DatabaseMode::Dedicated {
                return Err(AppError::conflict(
                    "socket_not_rentable",
                    format!("database socket {socket_id} is not a dedicated rental"),
                ));
            }
            self.push_install(InstallAction::Database {
                socket: socket.id.clone(),
            });
        } else {
            return Err(AppError::not_found("socket"));
        }

        self.enter_compose();
        Ok(())
    }

    fn bind(&mut self, piece_id: &str, need: &str, socket_id: &str) -> AppResult<()> {
        let need = NeedKind::parse(need).ok_or_else(|| {
            AppError::conflict("unknown_need", format!("unknown need kind {need}"))
        })?;
        let turn = &self.state.turn;
        if !turn
            .pieces
            .iter()
            .any(|piece| piece.id.as_str() == piece_id)
        {
            return Err(AppError::not_found("piece"));
        }
        let socket_exists = turn
            .sockets
            .runtime
            .iter()
            .any(|socket| socket.id.as_str() == socket_id)
            || turn
                .sockets
                .ports
                .iter()
                .any(|socket| socket.id.as_str() == socket_id)
            || turn
                .sockets
                .memory
                .iter()
                .any(|socket| socket.id.as_str() == socket_id)
            || turn
                .sockets
                .database
                .iter()
                .any(|socket| socket.id.as_str() == socket_id);
        if !socket_exists {
            return Err(AppError::not_found("socket"));
        }

        self.state
            .loadout
            .bindings
            .retain(|binding| !(binding.piece.as_str() == piece_id && binding.need == need));
        self.state.loadout.bindings.push(Binding {
            piece: piece_id.into(),
            need,
            socket: socket_id.into(),
        });
        self.enter_compose();
        Ok(())
    }

    fn unbind(&mut self, piece_id: &str, need: &str) -> AppResult<()> {
        let need = NeedKind::parse(need).ok_or_else(|| {
            AppError::conflict("unknown_need", format!("unknown need kind {need}"))
        })?;
        self.state
            .loadout
            .bindings
            .retain(|binding| !(binding.piece.as_str() == piece_id && binding.need == need));
        self.enter_compose();
        Ok(())
    }

    fn uninstall(&mut self, socket_id: &str) -> AppResult<()> {
        self.state.loadout.installs.retain(|action| match action {
            InstallAction::Runtime { socket }
            | InstallAction::MemoryUpgrade { socket }
            | InstallAction::Database { socket } => socket.as_str() != socket_id,
        });
        self.enter_compose();
        Ok(())
    }

    fn reset(&mut self) {
        self.state.loadout = Loadout::default();
        self.enter_compose();
    }

    fn recompose(&mut self) {
        self.enter_compose();
    }

    fn commit(&mut self) -> AppResult<()> {
        recompute(&mut self.state);
        if !self.state.validation.is_valid() {
            return Ok(());
        }

        let (result, diagnosis) = {
            let allocation = self.state.allocation.as_ref().ok_or_else(|| {
                AppError::internal("puzzle_no_allocation", "valid loadout has no allocation")
            })?;
            let result = resolve_turn(&self.state.turn, allocation);
            let diagnosis = diagnose(&self.state.turn, allocation, &result);
            (result, diagnosis)
        };

        self.state.phase = PuzzlePhase::Resolved;
        self.state.result = Some(result);
        self.state.diagnosis = Some(diagnosis);
        self.state.diagnosis_outcome = None;
        self.state.attempt += 1;
        Ok(())
    }

    fn submit_diagnosis(&mut self, hypothesis_id: &str) -> AppResult<()> {
        let diagnosis = self.state.diagnosis.as_ref().ok_or_else(|| {
            AppError::conflict("no_diagnosis", "resolve the turn before diagnosing")
        })?;
        let outcome = submit_diagnosis(diagnosis, hypothesis_id);
        self.state.diagnosis_outcome = Some(outcome);
        Ok(())
    }

    fn repair(&mut self, repair_id: &str) -> AppResult<()> {
        let diagnosis = self.state.diagnosis.clone().ok_or_else(|| {
            AppError::conflict("no_diagnosis", "resolve the turn before repairing")
        })?;
        let loadout = apply_repair(&self.state.turn, &self.state.loadout, &diagnosis, repair_id)?;
        self.state.loadout = loadout;
        self.enter_compose();
        Ok(())
    }

    fn push_install(&mut self, action: InstallAction) {
        if !self.state.loadout.installs.contains(&action) {
            self.state.loadout.installs.push(action);
        }
    }

    fn enter_compose(&mut self) {
        self.state.phase = PuzzlePhase::Compose;
        self.state.result = None;
        self.state.diagnosis = None;
        self.state.diagnosis_outcome = None;
        recompute(&mut self.state);
    }
}

fn recompute(state: &mut PuzzleState) {
    let outcome = allocate(&state.turn, &state.loadout);
    state.allocation = outcome.allocation;
    state.points_spent = outcome.points_spent;
    state.points_left = outcome.points_left;
    state.validation = outcome.report;
}

impl App {
    /// Starts (or restarts) the authored M1 turn.
    pub fn start_m1_puzzle(&mut self) -> AppResult<PuzzleState> {
        let turn: PuzzleTurn = serde_json::from_str(M1_SEED_JSON)
            .map_err(|error| AppError::internal("invalid_m1_seed", error.to_string()))?;
        let report = turn.validate();
        if !report.is_valid() {
            return Err(AppError::Validation(report));
        }

        let session = PuzzleSession::new(turn);
        let state = session.state.clone();
        self.puzzle = Some(session);
        Ok(state)
    }

    pub fn puzzle_state(&self) -> AppResult<PuzzleState> {
        Ok(self.puzzle_session()?.state.clone())
    }

    pub fn puzzle_install(&mut self, socket_id: &str) -> AppResult<PuzzleState> {
        let session = self.puzzle_session_mut()?;
        session.install(socket_id)?;
        Ok(session.state.clone())
    }

    pub fn puzzle_bind(
        &mut self,
        piece_id: &str,
        need: &str,
        socket_id: &str,
    ) -> AppResult<PuzzleState> {
        let session = self.puzzle_session_mut()?;
        session.bind(piece_id, need, socket_id)?;
        Ok(session.state.clone())
    }

    pub fn puzzle_unbind(&mut self, piece_id: &str, need: &str) -> AppResult<PuzzleState> {
        let session = self.puzzle_session_mut()?;
        session.unbind(piece_id, need)?;
        Ok(session.state.clone())
    }

    pub fn puzzle_uninstall(&mut self, socket_id: &str) -> AppResult<PuzzleState> {
        let session = self.puzzle_session_mut()?;
        session.uninstall(socket_id)?;
        Ok(session.state.clone())
    }

    pub fn puzzle_reset(&mut self) -> AppResult<PuzzleState> {
        let session = self.puzzle_session_mut()?;
        session.reset();
        Ok(session.state.clone())
    }

    pub fn puzzle_recompose(&mut self) -> AppResult<PuzzleState> {
        let session = self.puzzle_session_mut()?;
        session.recompose();
        Ok(session.state.clone())
    }

    pub fn puzzle_commit(&mut self) -> AppResult<PuzzleState> {
        let session = self.puzzle_session_mut()?;
        session.commit()?;
        Ok(session.state.clone())
    }

    pub fn puzzle_submit_diagnosis(&mut self, hypothesis_id: &str) -> AppResult<PuzzleState> {
        let session = self.puzzle_session_mut()?;
        session.submit_diagnosis(hypothesis_id)?;
        Ok(session.state.clone())
    }

    pub fn puzzle_apply_repair(&mut self, repair_id: &str) -> AppResult<PuzzleState> {
        let session = self.puzzle_session_mut()?;
        session.repair(repair_id)?;
        Ok(session.state.clone())
    }

    fn puzzle_session(&self) -> AppResult<&PuzzleSession> {
        self.puzzle
            .as_ref()
            .ok_or_else(|| AppError::conflict("no_puzzle", "start the M1 turn first"))
    }

    fn puzzle_session_mut(&mut self) -> AppResult<&mut PuzzleSession> {
        self.puzzle
            .as_mut()
            .ok_or_else(|| AppError::conflict("no_puzzle", "start the M1 turn first"))
    }
}
