//! Application services for KONCET.
//!
//! This crate owns use cases, the single active run session, persistence
//! ordering, and event fan-out. It performs no presentation work and exposes no
//! SQL or database rows; the FFI layer maps these types to bridge DTOs.

mod app;
mod clock;
mod error;
mod history;
mod projects;
mod puzzle;
mod runs;
mod scenario_run;
mod scenarios;
mod session;
mod settings;
mod topologies;
mod topology_run;

pub use app::{App, AppInfo};
pub use clock::{Clock, SystemClock};
pub use error::{AppError, AppResult};
pub use projects::{CreateProjectInput, TemplateInfo};
pub use puzzle::{PuzzlePhase, PuzzleState};
pub use runs::{parse_seed, RunHandle, StartRunInput};
pub use scenario_run::{CuratedScenarioInfo, ObjectiveReport, ObjectiveResult, PreparedScenario};
pub use scenarios::PresetInfo;
pub use session::{RunFrame, RunUpdate, MAX_TICKS_PER_ADVANCE};
pub use settings::DiagnosticsInfo;
pub use topology_run::{
    ScenarioBinding, StartTopologyRunInput, TopologyRunFrame, TopologyRunHandle,
    TopologyRunSession, TopologyRunUpdate,
};

// Stable read models shared with the bridge. The FFI re-exports these through
// `koncet-app`, so it never needs to depend on storage directly.
pub use koncet_storage::{
    BackupInfo, BackupKind, LogFilter, OpenOptions, PersistedRun, ProjectSummary, ProjectWithFiles,
    RunHistoryFilter, RunHistoryItem, ScenarioSummary, SnapshotSummary, StorageUsage,
    TopologyEvidenceRecord, TopologyRunRecord, TopologyRunSummary, TopologySummary,
};

pub use koncet_sim::{
    NodeSnapshot, RequestHop, RequestHopKind, RequestOutcome, RequestTrace, ServiceSnapshot,
    TopologyCounters, TopologyFault, TopologyFaultKind, TopologyMetricSample, TopologyRunConfig,
    TopologyRunStatus, TopologySnapshot,
};
