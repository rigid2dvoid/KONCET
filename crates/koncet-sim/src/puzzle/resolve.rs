//! Deterministic turn resolution.
//!
//! The resolver advances a fixed virtual clock, applies scheduled events, and
//! aggregates weighted uptime and flow. All arithmetic is integer-only so the
//! canonical result does not depend on floating-point formatting.

use std::collections::BTreeMap;

use koncet_domain::{
    Allocation, BasisPoints, MeterSample, PieceResolution, PlacedPiece, PuzzleTurn, ResolvedEvent,
    TurnEvent, TurnResolution,
};

use crate::TICK_MS;

/// Resolves one turn for an already validated allocation.
pub fn resolve_turn(turn: &PuzzleTurn, allocation: &Allocation) -> TurnResolution {
    let tick_ms = TICK_MS as u64;
    let total_ms = u64::from(turn.turn.resolve_seconds) * 1_000;
    let ticks = (total_ms / tick_ms).max(1);
    let total_weight = turn
        .pieces
        .iter()
        .map(|piece| u64::from(piece.weight))
        .sum::<u64>()
        .max(1);

    let placed: BTreeMap<&str, &PlacedPiece> = allocation
        .placed
        .iter()
        .map(|piece| (piece.id.as_str(), piece))
        .collect();

    let mut piece_sums = vec![(0u64, 0u64); turn.pieces.len()];
    let mut samples = Vec::with_capacity((ticks / 10) as usize);

    for tick in 0..ticks {
        let at_ms = tick * tick_ms;
        let mut weighted_uptime = 0u64;
        let mut weighted_flow = 0u64;

        for (index, piece) in turn.pieces.iter().enumerate() {
            let (availability_bp, flow_bp) = match placed.get(piece.id.as_str()) {
                Some(placed_piece) => {
                    let availability_bp = availability_at(turn, placed_piece, at_ms);
                    let offered_percent = offered_percent_at(turn, piece.id.as_str(), at_ms);
                    let flow_bp = if offered_percent > 100 {
                        ((u32::from(availability_bp) * 100) / u32::from(offered_percent)) as u16
                    } else {
                        availability_bp
                    };
                    (availability_bp, flow_bp.min(availability_bp))
                }
                None => (0, 0),
            };

            piece_sums[index].0 += u64::from(availability_bp);
            piece_sums[index].1 += u64::from(flow_bp);
            weighted_uptime += u64::from(piece.weight) * u64::from(availability_bp);
            weighted_flow += u64::from(piece.weight) * u64::from(flow_bp);
        }

        if (tick + 1) % 10 == 0 {
            samples.push(MeterSample {
                at_s: ((tick + 1) * tick_ms / 1_000) as u32,
                uptime: BasisPoints::from_bp((weighted_uptime / total_weight) as u16),
                flow: BasisPoints::from_bp((weighted_flow / total_weight) as u16),
            });
        }
    }

    let pieces: Vec<PieceResolution> = turn
        .pieces
        .iter()
        .enumerate()
        .map(|(index, piece)| {
            let is_placed = placed.contains_key(piece.id.as_str());
            let availability = if is_placed {
                (piece_sums[index].0 / ticks) as u16
            } else {
                0
            };
            let flow = if is_placed {
                (piece_sums[index].1 / ticks) as u16
            } else {
                0
            };
            PieceResolution {
                piece: piece.id.clone(),
                weight: piece.weight,
                placed: is_placed,
                availability: BasisPoints::from_bp(availability),
                flow: BasisPoints::from_bp(flow),
            }
        })
        .collect();

    let uptime_bp = weighted_bp(&pieces, |piece| piece.availability.as_bp(), total_weight);
    let flow_bp = weighted_bp(&pieces, |piece| piece.flow.as_bp(), total_weight);
    let targets = [
        uptime_bp >= turn.targets.uptime.as_bp(),
        flow_bp >= turn.targets.flow.as_bp(),
        allocation.points_left >= turn.targets.points_left,
    ];
    let targets_met = targets.iter().filter(|met| **met).count() as u8;
    let primary_reason = primary_reason(turn, allocation, &targets, targets_met);

    TurnResolution {
        uptime: BasisPoints::from_bp(uptime_bp),
        flow: BasisPoints::from_bp(flow_bp),
        points_spent: allocation.points_spent,
        points_left: allocation.points_left,
        targets_met,
        targets_total: 3,
        primary_reason,
        pieces,
        samples,
        events: resolved_events(turn),
    }
}

fn availability_at(turn: &PuzzleTurn, placed: &PlacedPiece, at_ms: u64) -> u16 {
    let mut availability = BasisPoints::FULL.as_bp();

    for event in &turn.events {
        if let TurnEvent::DbLatencySpike {
            target,
            start_s,
            end_s,
            availability_percent,
            ..
        } = event
        {
            if window_active(*start_s, *end_s, at_ms)
                && placed.database_socket.as_ref() == Some(target)
            {
                let factor = u16::from(*availability_percent) * 100;
                availability = availability.min(factor);
            }
        }
    }

    availability
}

fn offered_percent_at(turn: &PuzzleTurn, piece: &str, at_ms: u64) -> u16 {
    let mut offered_percent = 100u16;

    for event in &turn.events {
        if let TurnEvent::TrafficSurge {
            target,
            start_s,
            end_s,
            offered_percent: event_percent,
            ..
        } = event
        {
            if window_active(*start_s, *end_s, at_ms) && target.as_str() == piece {
                offered_percent = offered_percent.max(*event_percent);
            }
        }
    }

    offered_percent
}

fn window_active(start_s: u32, end_s: u32, at_ms: u64) -> bool {
    let start_ms = u64::from(start_s) * 1_000;
    let end_ms = u64::from(end_s) * 1_000;
    at_ms >= start_ms && at_ms < end_ms
}

fn weighted_bp(
    pieces: &[PieceResolution],
    value: impl Fn(&PieceResolution) -> u16,
    total_weight: u64,
) -> u16 {
    let sum = pieces
        .iter()
        .map(|piece| u64::from(piece.weight) * u64::from(value(piece)))
        .sum::<u64>();
    (sum / total_weight) as u16
}

fn primary_reason(
    turn: &PuzzleTurn,
    allocation: &Allocation,
    targets: &[bool; 3],
    targets_met: u8,
) -> Option<String> {
    if targets_met == 3 {
        return None;
    }
    if targets[0] && targets[1] && !targets[2] {
        return Some("point_pressure".into());
    }
    if turn.events.iter().any(|event| {
        matches!(
            event,
            TurnEvent::DbLatencySpike { target, .. }
                if allocation
                    .placed
                    .iter()
                    .any(|piece| piece.database_socket.as_ref() == Some(target))
        )
    }) {
        return Some("db_latency_spike".into());
    }
    if allocation.placed.len() < turn.pieces.len() {
        return Some("coverage".into());
    }
    if turn
        .events
        .iter()
        .any(|event| matches!(event, TurnEvent::TrafficSurge { .. }))
    {
        return Some("traffic_surge".into());
    }
    Some("degraded".into())
}

fn resolved_events(turn: &PuzzleTurn) -> Vec<ResolvedEvent> {
    let mut events: Vec<ResolvedEvent> = turn
        .events
        .iter()
        .map(|event| match event {
            TurnEvent::TrafficSurge {
                id,
                target,
                start_s,
                end_s,
                offered_percent,
            } => ResolvedEvent {
                id: id.clone(),
                kind: "traffic_surge".into(),
                at_s: *start_s,
                message: format!(
                    "{} offered load {}% for {}s",
                    target,
                    offered_percent,
                    end_s.saturating_sub(*start_s)
                ),
            },
            TurnEvent::DbLatencySpike {
                id,
                target,
                start_s,
                end_s,
                availability_percent,
            } => ResolvedEvent {
                id: id.clone(),
                kind: "db_latency_spike".into(),
                at_s: *start_s,
                message: format!(
                    "{} availability {}% for {}s",
                    target,
                    availability_percent,
                    end_s.saturating_sub(*start_s)
                ),
            },
        })
        .collect();
    events.sort_by(|left, right| {
        left.at_s
            .cmp(&right.at_s)
            .then_with(|| left.id.cmp(&right.id))
    });
    events
}
