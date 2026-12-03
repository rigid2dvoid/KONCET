//! Authored puzzle turn and player loadout types.
//!
//! A turn describes the pieces, infrastructure sockets, point costs, events, and
//! targets. A loadout is the player's binding of piece needs to sockets. Both are
//! pure data: validation lives here and in the simulation allocator, never in UI.

use std::borrow::Borrow;
use std::collections::{BTreeMap, BTreeSet};
use std::fmt;

use serde::{Deserialize, Serialize};

use crate::ValidationReport;

/// Schema version for the puzzle turn document.
pub const PUZZLE_SCHEMA_VERSION: u32 = 2;

/// Maximum basis points, representing `1.0`.
pub const BASIS_POINTS_FULL: u16 = 10_000;

/// A stable, human-authored identifier for an application piece.
#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(transparent)]
pub struct PieceId(String);

impl PieceId {
    pub fn new(value: impl Into<String>) -> Self {
        Self(value.into())
    }

    pub fn as_str(&self) -> &str {
        &self.0
    }
}

impl fmt::Display for PieceId {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.0)
    }
}

impl From<&str> for PieceId {
    fn from(value: &str) -> Self {
        Self::new(value)
    }
}

impl From<String> for PieceId {
    fn from(value: String) -> Self {
        Self::new(value)
    }
}

impl AsRef<str> for PieceId {
    fn as_ref(&self) -> &str {
        &self.0
    }
}

impl Borrow<str> for PieceId {
    fn borrow(&self) -> &str {
        &self.0
    }
}

/// A stable, human-authored identifier for an infrastructure socket.
#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(transparent)]
pub struct SocketId(String);

impl SocketId {
    pub fn new(value: impl Into<String>) -> Self {
        Self(value.into())
    }

    pub fn as_str(&self) -> &str {
        &self.0
    }
}

impl fmt::Display for SocketId {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.0)
    }
}

impl From<&str> for SocketId {
    fn from(value: &str) -> Self {
        Self::new(value)
    }
}

impl From<String> for SocketId {
    fn from(value: String) -> Self {
        Self::new(value)
    }
}

impl AsRef<str> for SocketId {
    fn as_ref(&self) -> &str {
        &self.0
    }
}

impl Borrow<str> for SocketId {
    fn borrow(&self) -> &str {
        &self.0
    }
}

/// A ratio in basis points (`0..=10_000`). Integer-only so canonical output and
/// determinism are unaffected by floating-point formatting.
#[derive(
    Debug, Default, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize,
)]
#[serde(transparent)]
pub struct BasisPoints(u16);

impl BasisPoints {
    pub const ZERO: Self = Self(0);
    pub const FULL: Self = Self(BASIS_POINTS_FULL);

    pub const fn from_bp(value: u16) -> Self {
        Self(value)
    }

    pub const fn as_bp(self) -> u16 {
        self.0
    }

    /// Returns `None` when the value is outside `0..=10_000`.
    pub fn checked(value: u16) -> Option<Self> {
        (value <= BASIS_POINTS_FULL).then_some(Self(value))
    }
}

/// The kind of need a piece declares.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum NeedKind {
    Runtime,
    Port,
    Memory,
    Database,
}

impl NeedKind {
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Runtime => "runtime",
            Self::Port => "port",
            Self::Memory => "memory",
            Self::Database => "database",
        }
    }

    pub fn parse(value: &str) -> Option<Self> {
        match value {
            "runtime" => Some(Self::Runtime),
            "port" => Some(Self::Port),
            "memory" => Some(Self::Memory),
            "database" => Some(Self::Database),
            _ => None,
        }
    }
}

/// Whether a piece requires a database at all.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum DatabaseNeed {
    #[default]
    None,
    Required,
}

/// Infrastructure database sharing mode.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum DatabaseMode {
    Shared,
    Dedicated,
}

/// One app piece that can be placed on the composition canvas.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct AppPiece {
    pub id: PieceId,
    pub name: String,
    /// Importance weight, `1..=100`. Stored as an integer for determinism.
    pub weight: u8,
    pub needs: PieceNeeds,
}

/// The needs declared by an app piece.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PieceNeeds {
    /// Runtime version label such as `R1` or `R2`.
    pub runtime: String,
    /// Preferred inbound port. `None` means the piece has no inbound port.
    pub port: Option<u16>,
    pub memory_mb: u32,
    #[serde(default)]
    pub database: DatabaseNeed,
}

/// A runtime socket that can serve one or more pieces of a matching version.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct RuntimeSocket {
    pub id: SocketId,
    pub version: String,
    pub capacity: u16,
    pub active: bool,
    pub install_points: u32,
}

/// A virtual inbound port socket. One piece may bind to one port socket.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PortSocket {
    pub id: SocketId,
    pub port: u16,
}

/// A one-time memory bank upgrade.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct MemoryUpgrade {
    pub mb: u32,
    pub points: u32,
    pub max: u8,
}

/// A simulated memory bank.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct MemorySocket {
    pub id: SocketId,
    pub capacity_mb: u32,
    pub upgrade: Option<MemoryUpgrade>,
}

/// A database socket. Shared sockets create correlated failure; dedicated ones
/// isolate a single piece.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct DatabaseSocket {
    pub id: SocketId,
    pub mode: DatabaseMode,
    pub capacity: u16,
    pub active: bool,
    pub points: u32,
}

/// All infrastructure sockets available in a turn.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SocketSet {
    pub runtime: Vec<RuntimeSocket>,
    pub ports: Vec<PortSocket>,
    pub memory: Vec<MemorySocket>,
    pub database: Vec<DatabaseSocket>,
}

/// Point pricing for operations.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PointCosts {
    /// Points charged per started 128 MiB of placed app memory.
    pub ops_per_128mb: u32,
}

/// A deterministic event scheduled during resolution.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum TurnEvent {
    TrafficSurge {
        id: String,
        target: PieceId,
        start_s: u32,
        end_s: u32,
        /// Offered load as a percentage of capacity. `150` means 1.5×.
        offered_percent: u16,
    },
    DbLatencySpike {
        id: String,
        target: SocketId,
        start_s: u32,
        end_s: u32,
        /// Availability factor as a percentage. `30` means 30% available.
        availability_percent: u8,
    },
}

impl TurnEvent {
    pub fn id(&self) -> &str {
        match self {
            Self::TrafficSurge { id, .. } | Self::DbLatencySpike { id, .. } => id,
        }
    }

    pub fn start_s(&self) -> u32 {
        match self {
            Self::TrafficSurge { start_s, .. } | Self::DbLatencySpike { start_s, .. } => *start_s,
        }
    }

    pub fn end_s(&self) -> u32 {
        match self {
            Self::TrafficSurge { end_s, .. } | Self::DbLatencySpike { end_s, .. } => *end_s,
        }
    }
}

/// Success targets for a turn.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct TurnTargets {
    pub uptime: BasisPoints,
    pub flow: BasisPoints,
    pub points_left: u32,
}

/// Turn metadata.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct TurnMeta {
    pub index: u32,
    pub title: String,
    pub resolve_seconds: u32,
}

/// A complete authored turn.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PuzzleTurn {
    pub schema_version: u32,
    pub seed: String,
    pub turn: TurnMeta,
    pub point_allowance: u32,
    pub pieces: Vec<AppPiece>,
    pub sockets: SocketSet,
    pub point_costs: PointCosts,
    pub events: Vec<TurnEvent>,
    pub targets: TurnTargets,
}

impl PuzzleTurn {
    /// Validates the authored turn's own invariants. Cross-entity loadout rules
    /// live in the allocator.
    pub fn validate(&self) -> ValidationReport {
        let mut report = ValidationReport::new();

        if self.schema_version != PUZZLE_SCHEMA_VERSION {
            report.error(
                "unsupported_schema_version",
                "/schema_version",
                format!(
                    "expected schema_version {PUZZLE_SCHEMA_VERSION}, got {}",
                    self.schema_version
                ),
            );
        }
        if self.seed.is_empty() || !self.seed.chars().all(|c| c.is_ascii_digit()) {
            report.error(
                "invalid_seed",
                "/seed",
                "seed must be a non-empty decimal string",
            );
        }
        if self.turn.index == 0 {
            report.error(
                "out_of_range",
                "/turn/index",
                "turn index must be at least 1",
            );
        }
        if self.turn.title.trim().is_empty() || self.turn.title.len() > 80 {
            report.error(
                "out_of_range",
                "/turn/title",
                "title must be 1-80 characters after trim",
            );
        }
        if self.turn.resolve_seconds == 0 || self.turn.resolve_seconds > 3_600 {
            report.error(
                "out_of_range",
                "/turn/resolve_seconds",
                "resolve_seconds must be between 1 and 3600",
            );
        }
        if self.point_allowance == 0 || self.point_allowance > 10_000 {
            report.error(
                "out_of_range",
                "/point_allowance",
                "point_allowance must be between 1 and 10000",
            );
        }
        if self.pieces.is_empty() || self.pieces.len() > 32 {
            report.error(
                "out_of_range",
                "/pieces",
                "a turn must contain between 1 and 32 pieces",
            );
        }
        if self.point_costs.ops_per_128mb == 0 || self.point_costs.ops_per_128mb > 1_000 {
            report.error(
                "out_of_range",
                "/point_costs/ops_per_128mb",
                "ops_per_128mb must be between 1 and 1000",
            );
        }
        if self.targets.uptime > BasisPoints::FULL || self.targets.flow > BasisPoints::FULL {
            report.error(
                "out_of_range",
                "/targets",
                "uptime and flow targets must be at most 10000 basis points",
            );
        }
        if self.targets.points_left > self.point_allowance {
            report.error(
                "out_of_range",
                "/targets/points_left",
                "points_left target cannot exceed the point allowance",
            );
        }

        let mut piece_ids = BTreeSet::new();
        for (index, piece) in self.pieces.iter().enumerate() {
            let path = format!("/pieces/{index}");
            validate_slug(&mut report, format!("{path}/id"), piece.id.as_str());
            if !piece_ids.insert(piece.id.as_str()) {
                report.error("duplicate_id", format!("{path}/id"), "duplicate piece id");
            }
            if piece.name.trim().is_empty() || piece.name.len() > 80 {
                report.error(
                    "out_of_range",
                    format!("{path}/name"),
                    "piece name must be 1-80 characters after trim",
                );
            }
            if !(1..=100).contains(&piece.weight) {
                report.error(
                    "out_of_range",
                    format!("{path}/weight"),
                    "piece weight must be between 1 and 100",
                );
            }
            if piece.needs.runtime.trim().is_empty() || piece.needs.runtime.len() > 16 {
                report.error(
                    "out_of_range",
                    format!("{path}/needs/runtime"),
                    "runtime version must be 1-16 characters",
                );
            }
            if let Some(port) = piece.needs.port {
                if port == 0 {
                    report.error(
                        "out_of_range",
                        format!("{path}/needs/port"),
                        "port must be between 1 and 65535",
                    );
                }
            }
            if !(16..=16_384).contains(&piece.needs.memory_mb) {
                report.error(
                    "out_of_range",
                    format!("{path}/needs/memory_mb"),
                    "memory_mb must be between 16 and 16384",
                );
            }
        }

        let mut socket_ids = BTreeSet::new();
        if self.sockets.runtime.is_empty() || self.sockets.runtime.len() > 8 {
            report.error(
                "out_of_range",
                "/sockets/runtime",
                "a turn must contain between 1 and 8 runtime sockets",
            );
        }
        for (index, socket) in self.sockets.runtime.iter().enumerate() {
            let path = format!("/sockets/runtime/{index}");
            validate_slug(&mut report, format!("{path}/id"), socket.id.as_str());
            if !socket_ids.insert(socket.id.as_str()) {
                report.error("duplicate_id", format!("{path}/id"), "duplicate socket id");
            }
            if socket.version.trim().is_empty() || socket.version.len() > 16 {
                report.error(
                    "out_of_range",
                    format!("{path}/version"),
                    "runtime version must be 1-16 characters",
                );
            }
            if socket.capacity == 0 || socket.capacity > 64 {
                report.error(
                    "out_of_range",
                    format!("{path}/capacity"),
                    "runtime capacity must be between 1 and 64",
                );
            }
            if socket.install_points > 10_000 {
                report.error(
                    "out_of_range",
                    format!("{path}/install_points"),
                    "install_points must be at most 10000",
                );
            }
        }

        if self.sockets.ports.len() > 16 {
            report.error(
                "out_of_range",
                "/sockets/ports",
                "a turn may contain at most 16 port sockets",
            );
        }
        let mut port_numbers = BTreeSet::new();
        for (index, socket) in self.sockets.ports.iter().enumerate() {
            let path = format!("/sockets/ports/{index}");
            validate_slug(&mut report, format!("{path}/id"), socket.id.as_str());
            if !socket_ids.insert(socket.id.as_str()) {
                report.error("duplicate_id", format!("{path}/id"), "duplicate socket id");
            }
            if socket.port == 0 {
                report.error(
                    "out_of_range",
                    format!("{path}/port"),
                    "port must be between 1 and 65535",
                );
            }
            if !port_numbers.insert(socket.port) {
                report.error(
                    "duplicate_port",
                    format!("{path}/port"),
                    "port number is already provided by another socket",
                );
            }
        }

        if self.sockets.memory.is_empty() || self.sockets.memory.len() > 4 {
            report.error(
                "out_of_range",
                "/sockets/memory",
                "a turn must contain between 1 and 4 memory sockets",
            );
        }
        for (index, socket) in self.sockets.memory.iter().enumerate() {
            let path = format!("/sockets/memory/{index}");
            validate_slug(&mut report, format!("{path}/id"), socket.id.as_str());
            if !socket_ids.insert(socket.id.as_str()) {
                report.error("duplicate_id", format!("{path}/id"), "duplicate socket id");
            }
            if !(64..=65_536).contains(&socket.capacity_mb) {
                report.error(
                    "out_of_range",
                    format!("{path}/capacity_mb"),
                    "memory capacity must be between 64 and 65536 MiB",
                );
            }
            if let Some(upgrade) = &socket.upgrade {
                if upgrade.mb == 0 || upgrade.mb > 16_384 {
                    report.error(
                        "out_of_range",
                        format!("{path}/upgrade/mb"),
                        "upgrade size must be between 1 and 16384 MiB",
                    );
                }
                if upgrade.points > 10_000 {
                    report.error(
                        "out_of_range",
                        format!("{path}/upgrade/points"),
                        "upgrade points must be at most 10000",
                    );
                }
                if upgrade.max == 0 || upgrade.max > 4 {
                    report.error(
                        "out_of_range",
                        format!("{path}/upgrade/max"),
                        "upgrade max must be between 1 and 4",
                    );
                }
            }
        }

        if self.sockets.database.is_empty() || self.sockets.database.len() > 4 {
            report.error(
                "out_of_range",
                "/sockets/database",
                "a turn must contain between 1 and 4 database sockets",
            );
        }
        for (index, socket) in self.sockets.database.iter().enumerate() {
            let path = format!("/sockets/database/{index}");
            validate_slug(&mut report, format!("{path}/id"), socket.id.as_str());
            if !socket_ids.insert(socket.id.as_str()) {
                report.error("duplicate_id", format!("{path}/id"), "duplicate socket id");
            }
            if socket.capacity == 0 || socket.capacity > 16 {
                report.error(
                    "out_of_range",
                    format!("{path}/capacity"),
                    "database capacity must be between 1 and 16",
                );
            }
            if socket.mode == DatabaseMode::Dedicated && socket.capacity != 1 {
                report.error(
                    "invalid_capacity",
                    format!("{path}/capacity"),
                    "a dedicated database socket must have capacity 1",
                );
            }
            if socket.points > 10_000 {
                report.error(
                    "out_of_range",
                    format!("{path}/points"),
                    "database points must be at most 10000",
                );
            }
        }

        if self.events.len() > 8 {
            report.error(
                "out_of_range",
                "/events",
                "a turn may contain at most 8 events",
            );
        }
        let mut event_ids = BTreeSet::new();
        for (index, event) in self.events.iter().enumerate() {
            let path = format!("/events/{index}");
            validate_slug(&mut report, format!("{path}/id"), event.id());
            if !event_ids.insert(event.id()) {
                report.error("duplicate_id", format!("{path}/id"), "duplicate event id");
            }
            if event.start_s() >= event.end_s() || event.end_s() > self.turn.resolve_seconds {
                report.error(
                    "out_of_range",
                    format!("{path}/start_s"),
                    "event window must satisfy start_s < end_s <= resolve_seconds",
                );
            }
            match event {
                TurnEvent::TrafficSurge {
                    target,
                    offered_percent,
                    ..
                } => {
                    if !piece_ids.contains(target.as_str()) {
                        report.error(
                            "unknown_reference",
                            format!("{path}/target"),
                            "traffic surge target must be a piece in this turn",
                        );
                    }
                    if !(100..=1_000).contains(offered_percent) {
                        report.error(
                            "out_of_range",
                            format!("{path}/offered_percent"),
                            "offered_percent must be between 100 and 1000",
                        );
                    }
                }
                TurnEvent::DbLatencySpike {
                    target,
                    availability_percent,
                    ..
                } => {
                    let known = self
                        .sockets
                        .database
                        .iter()
                        .any(|socket| socket.id == *target);
                    if !known {
                        report.error(
                            "unknown_reference",
                            format!("{path}/target"),
                            "database spike target must be a database socket in this turn",
                        );
                    }
                    if !(1..=100).contains(availability_percent) {
                        report.error(
                            "out_of_range",
                            format!("{path}/availability_percent"),
                            "availability_percent must be between 1 and 100",
                        );
                    }
                }
            }
        }

        report
    }
}

fn validate_slug(report: &mut ValidationReport, path: impl Into<String>, value: &str) {
    let valid = !value.is_empty()
        && value.len() <= 64
        && value
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-' || b == b'_');
    if !valid {
        report.error(
            "invalid_identifier",
            path,
            "identifier must be 1-64 lowercase ASCII letters, digits, '-' or '_'",
        );
    }
}

/// A single need-to-socket binding.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Binding {
    pub piece: PieceId,
    pub need: NeedKind,
    pub socket: SocketId,
}

/// A paid infrastructure action selected by the player.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum InstallAction {
    Runtime { socket: SocketId },
    MemoryUpgrade { socket: SocketId },
    Database { socket: SocketId },
}

/// A normalized canvas position (`0..=10_000`). Presentation only; never part of
/// resolution or the deterministic input hash.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct NormalizedPoint {
    pub x: u16,
    pub y: u16,
}

/// The player's composition for a turn.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Loadout {
    #[serde(default)]
    pub installs: Vec<InstallAction>,
    #[serde(default)]
    pub bindings: Vec<Binding>,
    /// Canvas layout keyed by piece. Stored for display/replay only.
    #[serde(default)]
    pub layout: BTreeMap<PieceId, NormalizedPoint>,
}
