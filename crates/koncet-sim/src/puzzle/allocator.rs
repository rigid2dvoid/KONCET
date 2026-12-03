//! Static allocation for one puzzle turn.
//!
//! The allocator validates the player's loadout against the authored turn and
//! computes point spend. It is pure: no I/O, no clock, no randomness.

use std::collections::{BTreeMap, BTreeSet};

use koncet_domain::{
    Allocation, AllocationOutcome, AppPiece, Binding, DatabaseMode, DatabaseNeed, DatabaseSocket,
    InstallAction, Loadout, MemorySocket, NeedKind, PlacedPiece, PortSocket, PuzzleTurn,
    RuntimeSocket, SocketId, ValidationReport,
};

/// Validates a loadout and computes the static allocation.
///
/// `allocation` is populated only when there are no blocking issues. Point spend
/// and the remaining allowance are always populated so the UI can preview cost.
pub fn allocate(turn: &PuzzleTurn, loadout: &Loadout) -> AllocationOutcome {
    let mut report = turn.validate();

    let pieces: BTreeMap<&str, &AppPiece> = turn
        .pieces
        .iter()
        .map(|piece| (piece.id.as_str(), piece))
        .collect();
    let runtime: BTreeMap<&str, &RuntimeSocket> = turn
        .sockets
        .runtime
        .iter()
        .map(|socket| (socket.id.as_str(), socket))
        .collect();
    let ports: BTreeMap<&str, &PortSocket> = turn
        .sockets
        .ports
        .iter()
        .map(|socket| (socket.id.as_str(), socket))
        .collect();
    let memory: BTreeMap<&str, &MemorySocket> = turn
        .sockets
        .memory
        .iter()
        .map(|socket| (socket.id.as_str(), socket))
        .collect();
    let database: BTreeMap<&str, &DatabaseSocket> = turn
        .sockets
        .database
        .iter()
        .map(|socket| (socket.id.as_str(), socket))
        .collect();

    let (installed_runtime, installed_memory, installed_database, install_points) =
        validate_installs(loadout, &runtime, &memory, &database, &mut report);

    let runtime_is_active =
        |socket: &RuntimeSocket| socket.active || installed_runtime.contains(socket.id.as_str());
    let database_is_active =
        |socket: &DatabaseSocket| socket.active || installed_database.contains(socket.id.as_str());
    let memory_capacity = |socket: &MemorySocket| {
        let upgrade_count = installed_memory
            .get(socket.id.as_str())
            .copied()
            .unwrap_or(0) as u32;
        let upgrade_mb = socket
            .upgrade
            .as_ref()
            .map(|upgrade| upgrade.mb.saturating_mul(upgrade_count))
            .unwrap_or(0);
        socket.capacity_mb.saturating_add(upgrade_mb)
    };

    let mut bindings_by_piece: BTreeMap<&str, Vec<(usize, &Binding)>> = BTreeMap::new();
    for (index, binding) in loadout.bindings.iter().enumerate() {
        if pieces.contains_key(binding.piece.as_str()) {
            bindings_by_piece
                .entry(binding.piece.as_str())
                .or_default()
                .push((index, binding));
        } else {
            report.error(
                "unknown_piece",
                format!("/loadout/bindings/{index}/piece"),
                format!("unknown piece {}", binding.piece),
            );
        }
    }

    let mut placed = Vec::new();
    let mut runtime_usage: BTreeMap<SocketId, u16> = BTreeMap::new();
    let mut port_usage: BTreeMap<SocketId, u16> = BTreeMap::new();
    let mut database_usage: BTreeMap<SocketId, u16> = BTreeMap::new();
    let mut memory_used_mb = 0u32;
    let mut ops_points = 0u32;

    for piece in &turn.pieces {
        let Some(entries) = bindings_by_piece.get(piece.id.as_str()) else {
            // No bindings means the piece is intentionally offline. This is valid.
            continue;
        };
        if entries.is_empty() {
            continue;
        }

        let mut seen: BTreeMap<NeedKind, (usize, &Binding)> = BTreeMap::new();
        let mut piece_ok = true;

        for (index, binding) in entries {
            let path = format!("/loadout/bindings/{index}");
            if !need_is_required(piece, binding.need) {
                report.error(
                    "unexpected_binding",
                    &path,
                    format!(
                        "piece {} does not declare a {} need",
                        piece.id,
                        binding.need.as_str()
                    ),
                );
                piece_ok = false;
                continue;
            }
            if seen.insert(binding.need, (*index, binding)).is_some() {
                report.error(
                    "duplicate_binding",
                    &path,
                    format!(
                        "piece {} has more than one {} binding",
                        piece.id,
                        binding.need.as_str()
                    ),
                );
                piece_ok = false;
            }
        }

        for need in required_needs(piece) {
            if !seen.contains_key(&need) {
                report.error(
                    "incomplete_binding",
                    format!("/pieces/{}", piece.id),
                    format!(
                        "piece {} is missing its {} binding",
                        piece.id,
                        need.as_str()
                    ),
                );
                piece_ok = false;
            }
        }

        if !piece_ok {
            continue;
        }

        let mut runtime_socket: Option<&RuntimeSocket> = None;
        let mut port_socket: Option<&PortSocket> = None;
        let mut memory_socket: Option<&MemorySocket> = None;
        let mut database_socket: Option<&DatabaseSocket> = None;

        if let Some((index, binding)) = seen.get(&NeedKind::Runtime) {
            match runtime.get(binding.socket.as_str()) {
                Some(socket) if socket.version != piece.needs.runtime => {
                    report.error(
                        "runtime_version_mismatch",
                        format!("/loadout/bindings/{index}"),
                        format!(
                            "piece {} needs runtime {}, but socket {} provides {}",
                            piece.id, piece.needs.runtime, socket.id, socket.version
                        ),
                    );
                    piece_ok = false;
                }
                Some(socket) if !runtime_is_active(socket) => {
                    report.error(
                        "runtime_inactive",
                        format!("/loadout/bindings/{index}"),
                        format!("runtime socket {} is inactive; install it first", socket.id),
                    );
                    piece_ok = false;
                }
                Some(socket) => runtime_socket = Some(socket),
                None => {
                    report.error(
                        "unknown_socket",
                        format!("/loadout/bindings/{index}"),
                        format!("unknown runtime socket {}", binding.socket),
                    );
                    piece_ok = false;
                }
            }
        }

        if piece.needs.port.is_some() {
            if let Some((index, binding)) = seen.get(&NeedKind::Port) {
                match ports.get(binding.socket.as_str()) {
                    Some(socket) => port_socket = Some(socket),
                    None => {
                        report.error(
                            "unknown_socket",
                            format!("/loadout/bindings/{index}"),
                            format!("unknown port socket {}", binding.socket),
                        );
                        piece_ok = false;
                    }
                }
            }
        }

        if let Some((index, binding)) = seen.get(&NeedKind::Memory) {
            match memory.get(binding.socket.as_str()) {
                Some(socket) => memory_socket = Some(socket),
                None => {
                    report.error(
                        "unknown_socket",
                        format!("/loadout/bindings/{index}"),
                        format!("unknown memory socket {}", binding.socket),
                    );
                    piece_ok = false;
                }
            }
        }

        if piece.needs.database == DatabaseNeed::Required {
            if let Some((index, binding)) = seen.get(&NeedKind::Database) {
                match database.get(binding.socket.as_str()) {
                    Some(socket) if !database_is_active(socket) => {
                        report.error(
                            "database_inactive",
                            format!("/loadout/bindings/{index}"),
                            format!("database socket {} is inactive; rent it first", socket.id),
                        );
                        piece_ok = false;
                    }
                    Some(socket) => database_socket = Some(socket),
                    None => {
                        report.error(
                            "unknown_socket",
                            format!("/loadout/bindings/{index}"),
                            format!("unknown database socket {}", binding.socket),
                        );
                        piece_ok = false;
                    }
                }
            }
        }

        if !piece_ok {
            continue;
        }

        let (Some(runtime_socket), Some(memory_socket)) = (runtime_socket, memory_socket) else {
            continue;
        };

        *runtime_usage.entry(runtime_socket.id.clone()).or_insert(0) += 1;
        if let Some(socket) = port_socket {
            *port_usage.entry(socket.id.clone()).or_insert(0) += 1;
        }
        if let Some(socket) = database_socket {
            *database_usage.entry(socket.id.clone()).or_insert(0) += 1;
        }
        memory_used_mb = memory_used_mb.saturating_add(piece.needs.memory_mb);
        ops_points =
            ops_points.saturating_add(ops_for_piece(piece, turn.point_costs.ops_per_128mb));

        placed.push(PlacedPiece {
            id: piece.id.clone(),
            weight: piece.weight,
            memory_mb: piece.needs.memory_mb,
            runtime_socket: runtime_socket.id.clone(),
            port_socket: port_socket.map(|socket| socket.id.clone()),
            memory_socket: memory_socket.id.clone(),
            database_socket: database_socket.map(|socket| socket.id.clone()),
        });
    }

    for (socket_id, used) in &runtime_usage {
        if let Some(socket) = runtime.get(socket_id.as_str()) {
            if *used > socket.capacity {
                report.error(
                    "runtime_capacity",
                    format!("/sockets/runtime/{}", socket.id),
                    format!(
                        "runtime socket {} is over capacity ({} used, {} available)",
                        socket.id, used, socket.capacity
                    ),
                );
            }
        }
    }

    for (socket_id, used) in &port_usage {
        if *used > 1 {
            report.error(
                "port_conflict",
                format!("/sockets/ports/{}", socket_id),
                format!("port socket {socket_id} is bound to more than one piece"),
            );
        }
    }

    let memory_capacity_mb: u32 = memory.values().map(|socket| memory_capacity(socket)).sum();
    if memory_used_mb > memory_capacity_mb {
        report.error(
            "memory_capacity",
            "/loadout",
            format!(
                "memory demand is {memory_used_mb} MiB, but only {memory_capacity_mb} MiB is available"
            ),
        );
    }

    for (socket_id, used) in &database_usage {
        if let Some(socket) = database.get(socket_id.as_str()) {
            if *used > socket.capacity {
                report.error(
                    "database_capacity",
                    format!("/sockets/database/{}", socket.id),
                    format!(
                        "database socket {} is over capacity ({} used, {} available)",
                        socket.id, used, socket.capacity
                    ),
                );
            }
        }
    }

    let points_spent = ops_points.saturating_add(install_points);
    let points_left = i64::from(turn.point_allowance) - i64::from(points_spent);
    if points_spent > turn.point_allowance {
        report.error(
            "points_exceeded",
            "/loadout",
            format!(
                "loadout spends {points_spent} points, but only {} are available",
                turn.point_allowance
            ),
        );
    }

    let allocation = if report.is_valid() {
        Some(Allocation {
            placed,
            points_spent,
            points_left: turn.point_allowance.saturating_sub(points_spent),
            memory_capacity_mb,
            memory_used_mb,
            active_runtime: runtime
                .values()
                .filter(|socket| runtime_is_active(socket))
                .map(|socket| (socket.id.clone(), socket.version.clone()))
                .collect(),
            active_database: database
                .values()
                .filter(|socket| database_is_active(socket))
                .map(|socket| socket.id.clone())
                .collect(),
        })
    } else {
        None
    };

    AllocationOutcome {
        allocation,
        points_spent,
        points_left,
        report,
    }
}

fn validate_installs<'t>(
    loadout: &Loadout,
    runtime: &BTreeMap<&'t str, &'t RuntimeSocket>,
    memory: &BTreeMap<&'t str, &'t MemorySocket>,
    database: &BTreeMap<&'t str, &'t DatabaseSocket>,
    report: &mut ValidationReport,
) -> (
    BTreeSet<&'t str>,
    BTreeMap<&'t str, u8>,
    BTreeSet<&'t str>,
    u32,
) {
    let mut installed_runtime = BTreeSet::new();
    let mut installed_memory: BTreeMap<&str, u8> = BTreeMap::new();
    let mut installed_database = BTreeSet::new();
    let mut points = 0u32;

    for (index, action) in loadout.installs.iter().enumerate() {
        let path = format!("/loadout/installs/{index}");
        match action {
            InstallAction::Runtime { socket } => match runtime.get(socket.as_str()) {
                Some(found) => {
                    if found.active {
                        report.error(
                            "already_active",
                            &path,
                            format!("runtime socket {} is already active", found.id),
                        );
                        continue;
                    }
                    if !installed_runtime.insert(found.id.as_str()) {
                        report.error(
                            "duplicate_install",
                            &path,
                            format!("runtime socket {} is installed twice", found.id),
                        );
                        continue;
                    }
                    points = points.saturating_add(found.install_points);
                }
                None => report.error(
                    "unknown_socket",
                    &path,
                    format!("unknown runtime socket {socket}"),
                ),
            },
            InstallAction::MemoryUpgrade { socket } => match memory.get(socket.as_str()) {
                Some(found) => {
                    let Some(upgrade) = &found.upgrade else {
                        report.error(
                            "no_upgrade",
                            &path,
                            format!("memory socket {} has no upgrade", found.id),
                        );
                        continue;
                    };
                    let count = installed_memory.entry(found.id.as_str()).or_insert(0);
                    if *count >= upgrade.max {
                        report.error(
                            "upgrade_exhausted",
                            &path,
                            format!(
                                "memory socket {} already used its {} upgrade(s)",
                                found.id, upgrade.max
                            ),
                        );
                        continue;
                    }
                    *count += 1;
                    points = points.saturating_add(upgrade.points);
                }
                None => report.error(
                    "unknown_socket",
                    &path,
                    format!("unknown memory socket {socket}"),
                ),
            },
            InstallAction::Database { socket } => match database.get(socket.as_str()) {
                Some(found) => {
                    if found.active {
                        report.error(
                            "already_active",
                            &path,
                            format!("database socket {} is already active", found.id),
                        );
                        continue;
                    }
                    if found.mode != DatabaseMode::Dedicated {
                        report.error(
                            "not_rentable",
                            &path,
                            format!("database socket {} is not a dedicated rental", found.id),
                        );
                        continue;
                    }
                    if !installed_database.insert(found.id.as_str()) {
                        report.error(
                            "duplicate_install",
                            &path,
                            format!("database socket {} is rented twice", found.id),
                        );
                        continue;
                    }
                    points = points.saturating_add(found.points);
                }
                None => report.error(
                    "unknown_socket",
                    &path,
                    format!("unknown database socket {socket}"),
                ),
            },
        }
    }

    (
        installed_runtime,
        installed_memory,
        installed_database,
        points,
    )
}

fn required_needs(piece: &AppPiece) -> Vec<NeedKind> {
    let mut needs = vec![NeedKind::Runtime, NeedKind::Memory];
    if piece.needs.port.is_some() {
        needs.push(NeedKind::Port);
    }
    if piece.needs.database == DatabaseNeed::Required {
        needs.push(NeedKind::Database);
    }
    needs
}

fn need_is_required(piece: &AppPiece, need: NeedKind) -> bool {
    match need {
        NeedKind::Runtime | NeedKind::Memory => true,
        NeedKind::Port => piece.needs.port.is_some(),
        NeedKind::Database => piece.needs.database == DatabaseNeed::Required,
    }
}

fn ops_for_piece(piece: &AppPiece, points_per_128mb: u32) -> u32 {
    piece
        .needs
        .memory_mb
        .div_ceil(128)
        .saturating_mul(points_per_128mb)
}
