//! In-memory topology run session.
//!
//! The session owns the L1 topology engine and the wall-clock speed/pause
//! controls. Persistence and historical evidence land in the next slice.

use koncet_domain::{LogRecord, RunId, TimestampUtc, MAX_SEED};
use koncet_sim::{
    RequestTrace, TopologyEngine, TopologyInputs, TopologyMetricSample, TopologyRunConfig,
    TopologySnapshot,
};

use crate::app::App;
use crate::error::{AppError, AppResult};
use crate::runs::parse_seed;
use crate::session::MAX_TICKS_PER_ADVANCE;

/// Start request from the UI.
#[derive(Debug, Clone, PartialEq)]
pub struct StartTopologyRunInput {
    pub topology_id: String,
    pub seed: Option<String>,
    pub config: TopologyRunConfig,
}

/// Identity returned as soon as the in-memory session starts.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TopologyRunHandle {
    pub run_id: RunId,
    pub topology_id: String,
    pub topology_name: String,
    pub seed: String,
    pub started_at: TimestampUtc,
}

/// Compact state for the topology workspace.
#[derive(Debug, Clone, PartialEq)]
pub struct TopologyRunFrame {
    pub snapshot: TopologySnapshot,
    pub topology_name: String,
    pub speed: u8,
    pub paused: bool,
    pub stopped: bool,
}

/// One drained batch of topology engine output.
#[derive(Debug, Clone, PartialEq)]
pub struct TopologyRunUpdate {
    pub frame: TopologyRunFrame,
    pub events: Vec<koncet_domain::DomainEvent>,
    pub logs: Vec<LogRecord>,
    pub metrics: Vec<TopologyMetricSample>,
    pub requests: Vec<RequestTrace>,
    pub finalised: bool,
}

pub struct TopologyRunSession {
    engine: TopologyEngine,
    topology_name: String,
    paused: bool,
    speed: u8,
    stopped: bool,
}

impl TopologyRunSession {
    pub fn new(engine: TopologyEngine, topology_name: String) -> Self {
        Self {
            engine,
            topology_name,
            paused: false,
            speed: 1,
            stopped: false,
        }
    }

    pub fn run_id(&self) -> RunId {
        self.engine.run_id()
    }

    pub fn is_paused(&self) -> bool {
        self.paused
    }

    pub fn speed(&self) -> u8 {
        self.speed
    }

    pub fn is_terminal(&self) -> bool {
        self.stopped || self.engine.status().is_terminal()
    }

    pub fn pause(&mut self) {
        self.paused = true;
    }

    pub fn resume(&mut self) {
        self.paused = false;
    }

    pub fn set_speed(&mut self, speed: u8) {
        self.speed = speed;
    }

    pub fn stop(&mut self) {
        self.stopped = true;
        self.engine.stop();
    }

    /// Advances by wall-clock milliseconds multiplied by the selected speed.
    pub fn advance(&mut self, elapsed_ms: u64) -> u64 {
        if elapsed_ms == 0 || self.paused || self.is_terminal() {
            return 0;
        }
        let ticks = elapsed_ms.saturating_mul(u64::from(self.speed))
            / u64::try_from(koncet_sim::TOPOLOGY_TICK_MS).unwrap_or(100);
        self.engine.advance_ticks(ticks.min(MAX_TICKS_PER_ADVANCE))
    }

    pub fn frame(&self) -> TopologyRunFrame {
        TopologyRunFrame {
            snapshot: self.engine.snapshot(),
            topology_name: self.topology_name.clone(),
            speed: self.speed,
            paused: self.paused,
            stopped: self.stopped,
        }
    }

    pub fn update(&mut self) -> TopologyRunUpdate {
        let frame = self.frame();
        TopologyRunUpdate {
            frame,
            events: self.engine.drain_events(),
            logs: self.engine.drain_logs(),
            metrics: self.engine.drain_metrics(),
            requests: self.engine.drain_requests(),
            finalised: self.is_terminal(),
        }
    }
}

impl App {
    pub fn start_topology_run(
        &mut self,
        input: StartTopologyRunInput,
    ) -> AppResult<TopologyRunHandle> {
        self.check_active()?;
        let record = self.get_topology(&input.topology_id)?;
        let project = self.get_project(record.project_id)?;
        project.project.ensure_editable()?;

        let seed = match input.seed {
            Some(text) => parse_seed(&text)?,
            None => rand::random::<u64>() & MAX_SEED,
        };
        let now = self.clock.now();
        let run_id = RunId::new();
        let engine = TopologyEngine::start(TopologyInputs {
            run_id,
            project_id: record.project_id,
            topology: record.topology.clone(),
            seed,
            started_at: now,
            app_version: self.app_version().to_string(),
            engine_version: self.engine_version().to_string(),
            config: input.config,
        })?;

        let handle = TopologyRunHandle {
            run_id,
            topology_id: record.id.clone(),
            topology_name: record.topology.name.clone(),
            seed: seed.to_string(),
            started_at: now,
        };
        self.active_topology = Some(TopologyRunSession::new(engine, record.topology.name));
        tracing::info!(
            run = %run_id,
            topology = %record.id,
            seed,
            "started topology run"
        );
        Ok(handle)
    }

    pub fn advance_topology_run(
        &mut self,
        elapsed_ms: u64,
    ) -> AppResult<Option<TopologyRunUpdate>> {
        let Some(session) = self.active_topology.as_mut() else {
            return Ok(None);
        };
        session.advance(elapsed_ms);
        let update = session.update();
        if update.finalised {
            self.active_topology = None;
        }
        Ok(Some(update))
    }

    pub fn pause_topology_run(&mut self, run_id: RunId) -> AppResult<TopologyRunUpdate> {
        let session = self.topology_session_mut(run_id)?;
        session.pause();
        Ok(session.update())
    }

    pub fn resume_topology_run(&mut self, run_id: RunId) -> AppResult<TopologyRunUpdate> {
        let session = self.topology_session_mut(run_id)?;
        session.resume();
        Ok(session.update())
    }

    pub fn set_topology_run_speed(
        &mut self,
        run_id: RunId,
        speed: u8,
    ) -> AppResult<TopologyRunUpdate> {
        if !matches!(speed, 1 | 2 | 4 | 8) {
            return Err(AppError::conflict(
                "invalid_speed",
                "speed must be one of 1, 2, 4, or 8",
            ));
        }
        let session = self.topology_session_mut(run_id)?;
        session.set_speed(speed);
        Ok(session.update())
    }

    pub fn stop_topology_run(&mut self, run_id: RunId) -> AppResult<TopologyRunUpdate> {
        let update = {
            let session = self.topology_session_mut(run_id)?;
            session.stop();
            session.update()
        };
        self.active_topology = None;
        Ok(update)
    }

    pub fn active_topology_run_id(&self) -> Option<RunId> {
        self.active_topology
            .as_ref()
            .map(TopologyRunSession::run_id)
    }

    pub fn active_topology_frame(&self) -> Option<TopologyRunFrame> {
        self.active_topology.as_ref().map(TopologyRunSession::frame)
    }

    fn topology_session_mut(&mut self, run_id: RunId) -> AppResult<&mut TopologyRunSession> {
        match self.active_topology.as_mut() {
            Some(session) if session.run_id() == run_id => Ok(session),
            Some(_) => Err(AppError::conflict(
                "run_not_active",
                "another topology run is active",
            )),
            None => Err(AppError::conflict(
                "run_not_active",
                "the topology run is not active",
            )),
        }
    }
}
