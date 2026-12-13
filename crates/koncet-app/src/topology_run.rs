//! In-memory topology run session with finalised persistence.
//!
//! The session owns the L1 topology engine and the wall-clock speed/pause
//! controls. Evidence is accumulated while the run is live and written in one
//! transaction when the run reaches a terminal state.

use koncet_domain::{DomainEvent, LogRecord, ProjectId, RunId, TimestampUtc, MAX_SEED};
use koncet_sim::{
    RequestTrace, TopologyEngine, TopologyInputs, TopologyMetricSample, TopologyRunConfig,
    TopologyRunStatus, TopologySnapshot,
};
use koncet_storage::{TopologyEvidenceRecord, TopologyRunRecord, TopologyRunSummary};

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
    /// Present when the run was started from a curated v2 scenario.
    pub scenario: Option<ScenarioBinding>,
}

/// The scenario snapshot attached to a topology run.
#[derive(Debug, Clone, PartialEq)]
pub struct ScenarioBinding {
    pub key: String,
    pub name: String,
    pub hash: String,
    pub objectives: Vec<koncet_domain::Objective>,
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
    pub events: Vec<DomainEvent>,
    pub logs: Vec<LogRecord>,
    pub metrics: Vec<TopologyMetricSample>,
    pub requests: Vec<RequestTrace>,
    pub finalised: bool,
}

pub struct TopologyRunSession {
    engine: TopologyEngine,
    project_id: ProjectId,
    topology_id: String,
    topology_name: String,
    topology_hash: String,
    seed: u64,
    started_at: TimestampUtc,
    config: TopologyRunConfig,
    scenario: Option<ScenarioBinding>,
    paused: bool,
    speed: u8,
    stopped: bool,
    history_events: Vec<DomainEvent>,
    history_logs: Vec<LogRecord>,
    history_metrics: Vec<TopologyMetricSample>,
    history_requests: Vec<RequestTrace>,
}

impl TopologyRunSession {
    #[allow(clippy::too_many_arguments)]
    pub fn new(
        engine: TopologyEngine,
        project_id: ProjectId,
        topology_id: String,
        topology_name: String,
        topology_hash: String,
        seed: u64,
        started_at: TimestampUtc,
        config: TopologyRunConfig,
        scenario: Option<ScenarioBinding>,
    ) -> Self {
        Self {
            engine,
            project_id,
            topology_id,
            topology_name,
            topology_hash,
            seed,
            started_at,
            config,
            scenario,
            paused: false,
            speed: 1,
            stopped: false,
            history_events: Vec::new(),
            history_logs: Vec::new(),
            history_metrics: Vec::new(),
            history_requests: Vec::new(),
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
        let events = self.engine.drain_events();
        let logs = self.engine.drain_logs();
        let metrics = self.engine.drain_metrics();
        let requests = self.engine.drain_requests();
        self.history_events.extend(events.iter().cloned());
        self.history_logs.extend(logs.iter().cloned());
        self.history_metrics.extend(metrics.iter().cloned());
        self.history_requests.extend(requests.iter().cloned());
        TopologyRunUpdate {
            frame,
            events,
            logs,
            metrics,
            requests,
            finalised: self.is_terminal(),
        }
    }

    /// Builds the durable run row and all accumulated evidence.
    pub(crate) fn storage_payload(&self) -> (TopologyRunRecord, Vec<TopologyEvidenceRecord>) {
        let snapshot = self.engine.snapshot();
        let status = if self.stopped {
            "cancelled"
        } else if snapshot.status == TopologyRunStatus::Failed {
            "failed"
        } else {
            "completed"
        };
        let degraded = snapshot.counters.failed > 0
            || snapshot
                .services
                .iter()
                .any(|service| service.healthy_instances == 0);
        let result = if snapshot.status == TopologyRunStatus::Failed {
            "failed"
        } else if degraded {
            "degraded"
        } else {
            "healthy"
        };
        let (objectives_json, verdict) = match &self.scenario {
            Some(binding) => {
                let report = crate::scenario_run::evaluate_objectives(
                    binding,
                    &snapshot,
                    &self.history_requests,
                    self.stopped,
                );
                (
                    serde_json::to_string(&report).ok(),
                    Some(report.verdict.clone()),
                )
            }
            None => (None, None),
        };
        let ended_at = TimestampUtc::from_millis(
            self.started_at
                .as_millis()
                .saturating_add(snapshot.clock_ms),
        );
        let record = TopologyRunRecord {
            id: self.run_id(),
            project_id: self.project_id,
            topology_id: self.topology_id.clone(),
            topology_name: self.topology_name.clone(),
            topology_hash: self.topology_hash.clone(),
            seed: self.seed.to_string(),
            config_json: serde_json::to_string(&self.config).unwrap_or_else(|_| "{}".to_string()),
            status: status.to_string(),
            result: result.to_string(),
            started_at: self.started_at,
            ended_at,
            clock_ms: snapshot.clock_ms,
            counters_json: serde_json::to_string(&snapshot.counters)
                .unwrap_or_else(|_| "{}".to_string()),
            snapshot_json: serde_json::to_string(&snapshot).unwrap_or_else(|_| "{}".to_string()),
            scenario_key: self.scenario.as_ref().map(|binding| binding.key.clone()),
            scenario_name: self.scenario.as_ref().map(|binding| binding.name.clone()),
            scenario_hash: self.scenario.as_ref().map(|binding| binding.hash.clone()),
            objectives_json,
            verdict,
        };

        let mut evidence = Vec::new();
        for event in &self.history_events {
            push_evidence(&mut evidence, "event", event.seq, event.sim_time_ms, event);
        }
        for log in &self.history_logs {
            push_evidence(&mut evidence, "log", log.seq, log.sim_time_ms, log);
        }
        for (index, metric) in self.history_metrics.iter().enumerate() {
            push_evidence(
                &mut evidence,
                "metric",
                index as u64 + 1,
                metric.sim_time_ms,
                metric,
            );
        }
        for (index, request) in self.history_requests.iter().enumerate() {
            push_evidence(
                &mut evidence,
                "request",
                index as u64 + 1,
                request.at_ms,
                request,
            );
        }
        (record, evidence)
    }
}

fn push_evidence<T: serde::Serialize>(
    evidence: &mut Vec<TopologyEvidenceRecord>,
    kind: &str,
    seq: u64,
    at_ms: i64,
    value: &T,
) {
    if let Ok(payload) = serde_json::to_string(value) {
        evidence.push(TopologyEvidenceRecord {
            kind: kind.to_string(),
            seq,
            at_ms,
            payload_json: payload,
        });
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
        let topology_hash = record.topology.semantic_hash();
        let engine = TopologyEngine::start(TopologyInputs {
            run_id,
            project_id: record.project_id,
            topology: record.topology.clone(),
            seed,
            started_at: now,
            app_version: self.app_version().to_string(),
            engine_version: self.engine_version().to_string(),
            config: input.config.clone(),
        })?;

        let handle = TopologyRunHandle {
            run_id,
            topology_id: record.id.clone(),
            topology_name: record.topology.name.clone(),
            seed: seed.to_string(),
            started_at: now,
        };
        self.active_topology = Some(TopologyRunSession::new(
            engine,
            record.project_id,
            record.id,
            record.topology.name,
            topology_hash,
            seed,
            now,
            input.config,
            input.scenario,
        ));
        tracing::info!(
            run = %run_id,
            topology = %handle.topology_id,
            seed,
            "started topology run"
        );
        Ok(handle)
    }

    pub fn advance_topology_run(
        &mut self,
        elapsed_ms: u64,
    ) -> AppResult<Option<TopologyRunUpdate>> {
        let Some(mut session) = self.active_topology.take() else {
            return Ok(None);
        };
        session.advance(elapsed_ms);
        let update = session.update();
        if update.finalised {
            let (record, evidence) = session.storage_payload();
            if let Err(error) = self.database.save_topology_run(&record, &evidence) {
                self.active_topology = Some(session);
                return Err(AppError::Storage(error));
            }
        } else {
            self.active_topology = Some(session);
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
        let Some(mut session) = self.active_topology.take() else {
            return Err(AppError::conflict(
                "run_not_active",
                "the topology run is not active",
            ));
        };
        if session.run_id() != run_id {
            self.active_topology = Some(session);
            return Err(AppError::conflict(
                "run_not_active",
                "another topology run is active",
            ));
        }
        session.stop();
        let update = session.update();
        let (record, evidence) = session.storage_payload();
        if let Err(error) = self.database.save_topology_run(&record, &evidence) {
            self.active_topology = Some(session);
            return Err(AppError::Storage(error));
        }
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

    pub fn list_topology_runs(
        &self,
        project_id: Option<ProjectId>,
        limit: u32,
    ) -> AppResult<Vec<TopologyRunSummary>> {
        Ok(self.database.list_topology_runs(project_id, limit)?)
    }

    pub fn get_topology_run(&self, run_id: RunId) -> AppResult<TopologyRunRecord> {
        self.database
            .load_topology_run(run_id)?
            .ok_or_else(|| AppError::not_found("topology run"))
    }

    pub fn load_topology_evidence(
        &self,
        run_id: RunId,
        kind: Option<&str>,
        after_seq: u64,
        limit: u32,
    ) -> AppResult<Vec<TopologyEvidenceRecord>> {
        Ok(self
            .database
            .load_topology_evidence(run_id, kind, after_seq, limit)?)
    }

    pub fn delete_topology_run(&mut self, run_id: RunId) -> AppResult<()> {
        self.database.delete_topology_run(run_id)?;
        Ok(())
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
