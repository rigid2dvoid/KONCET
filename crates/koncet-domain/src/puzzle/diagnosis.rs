//! Diagnosis and repair read models for a resolved turn.

use serde::{Deserialize, Serialize};

use crate::{PieceId, SocketId};

/// Where a piece of evidence came from.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum EvidenceSource {
    Event,
    Log,
    Metric,
    Observation,
}

/// One clue presented to the user during diagnosis.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct EvidenceItem {
    pub id: String,
    pub source: EvidenceSource,
    pub at_s: Option<u32>,
    pub message: String,
}

/// A candidate cause the user can select.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Hypothesis {
    pub id: String,
    pub label: String,
}

/// A repair that can be pre-applied before retrying the turn.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RepairOption {
    pub id: String,
    pub label: String,
    /// Point price shown to the user. The allocator remains the source of truth.
    pub points: u32,
    pub effect: String,
    /// Piece to rebind when the repair isolates a database dependency.
    pub target_piece: Option<PieceId>,
    /// Infrastructure socket activated by the repair.
    pub socket: Option<SocketId>,
}

/// The diagnosis view for one resolved turn.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DiagnosisReport {
    /// False when degradation comes from composition choices, not an event.
    pub active: bool,
    pub symptom: String,
    pub evidence: Vec<EvidenceItem>,
    pub hypotheses: Vec<Hypothesis>,
    pub repairs: Vec<RepairOption>,
    /// Correct hypothesis id. The FFI layer may omit this from UI payloads.
    pub correct_hypothesis: Option<String>,
    pub explanation: String,
}

/// Result of submitting one hypothesis.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DiagnosisOutcome {
    pub correct: bool,
    pub explanation: String,
    pub recommended_repair: Option<String>,
}
