//! Resolved allocation and turn-result read models.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};

use crate::{BasisPoints, PieceId, SocketId, ValidationReport};

/// A piece with all required needs bound and accepted by static validation.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PlacedPiece {
    pub id: PieceId,
    pub weight: u8,
    pub memory_mb: u32,
    pub runtime_socket: SocketId,
    pub port_socket: Option<SocketId>,
    pub memory_socket: SocketId,
    pub database_socket: Option<SocketId>,
}

/// The validated static allocation for a turn.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Allocation {
    pub placed: Vec<PlacedPiece>,
    pub points_spent: u32,
    pub points_left: u32,
    pub memory_capacity_mb: u32,
    pub memory_used_mb: u32,
    /// Active runtime sockets mapped to their version label.
    pub active_runtime: BTreeMap<SocketId, String>,
    pub active_database: Vec<SocketId>,
}

/// Allocation plus a validation report. `allocation` is `None` when any blocking
/// issue exists; `points_spent` is still populated for live UI previews.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AllocationOutcome {
    pub allocation: Option<Allocation>,
    pub points_spent: u32,
    /// May be negative when the loadout overspends the turn allowance.
    pub points_left: i64,
    pub report: ValidationReport,
}

/// Per-piece resolution metrics.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PieceResolution {
    pub piece: PieceId,
    pub weight: u8,
    pub placed: bool,
    pub availability: BasisPoints,
    pub flow: BasisPoints,
}

/// One point-in-time sample for the resolution chart.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MeterSample {
    pub at_s: u32,
    pub uptime: BasisPoints,
    pub flow: BasisPoints,
}

/// A notable event emitted during resolution.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ResolvedEvent {
    pub id: String,
    pub kind: String,
    pub at_s: u32,
    pub message: String,
}

/// Complete deterministic result of one turn.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TurnResolution {
    pub uptime: BasisPoints,
    pub flow: BasisPoints,
    pub points_spent: u32,
    pub points_left: u32,
    pub targets_met: u8,
    pub targets_total: u8,
    pub primary_reason: Option<String>,
    pub pieces: Vec<PieceResolution>,
    pub samples: Vec<MeterSample>,
    pub events: Vec<ResolvedEvent>,
}
