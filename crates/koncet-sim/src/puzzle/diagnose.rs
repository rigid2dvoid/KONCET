//! Evidence, hypothesis, and repair generation for a resolved turn.
//!
//! Diagnosis is deterministic and derived only from the authored turn, the
//! allocation, and the resolution. The UI never invents clues.

use koncet_domain::{
    Allocation, DiagnosisOutcome, DiagnosisReport, DomainError, EvidenceItem, EvidenceSource,
    Hypothesis, InstallAction, Loadout, NeedKind, PieceId, PieceResolution, PuzzleTurn,
    RepairOption, SocketId, TurnEvent, TurnResolution,
};

/// Builds the diagnosis view. `active` is false when degradation is caused by
/// composition choices (offline pieces) rather than an infrastructure event.
pub fn diagnose(
    turn: &PuzzleTurn,
    allocation: &Allocation,
    resolution: &TurnResolution,
) -> DiagnosisReport {
    let degraded: Vec<&PieceResolution> = resolution
        .pieces
        .iter()
        .filter(|piece| piece.placed && piece.availability.as_bp() < 10_000)
        .collect();
    let db_target = db_spike_event(turn);
    let db_affected = affected_shared_piece(turn, allocation);
    let traffic_affected = affected_traffic_piece(turn, allocation);
    let active = !degraded.is_empty() && (db_affected.is_some() || traffic_affected.is_some());

    if !active {
        let offline = resolution
            .pieces
            .iter()
            .filter(|piece| !piece.placed)
            .count();
        return DiagnosisReport {
            active: false,
            symptom: if offline > 0 {
                format!("No event-driven degradation; {offline} piece(s) are offline.")
            } else {
                "No event-driven degradation detected.".into()
            },
            evidence: vec![EvidenceItem {
                id: "obs-coverage".into(),
                source: EvidenceSource::Observation,
                at_s: None,
                message: format!(
                    "{} piece(s) offline; weighted uptime is {}%.",
                    offline,
                    resolution.uptime.as_bp() / 100
                ),
            }],
            hypotheses: Vec::new(),
            repairs: Vec::new(),
            correct_hypothesis: None,
            explanation:
                "Uptime is limited by composition choices, not by an infrastructure incident."
                    .into(),
        };
    }

    let start_s = db_target
        .map(|(_, start, _)| start)
        .or_else(|| traffic_event(turn).map(|(_, start, _)| start))
        .unwrap_or(0);
    let symptom = format!(
        "Availability dropped on {} piece(s) starting at t={}s.",
        degraded.len(),
        start_s
    );

    let mut evidence = Vec::new();
    for event in &resolution.events {
        evidence.push(EvidenceItem {
            id: format!("event-{}", event.id),
            source: EvidenceSource::Event,
            at_s: Some(event.at_s),
            message: event.message.clone(),
        });
    }

    if let Some((target, start, _)) = db_target {
        evidence.push(EvidenceItem {
            id: "log-db-latency".into(),
            source: EvidenceSource::Log,
            at_s: Some(start),
            message: format!("{target} p99 latency 1800 ms"),
        });
        evidence.push(EvidenceItem {
            id: "metric-db-connections".into(),
            source: EvidenceSource::Metric,
            at_s: Some(start),
            message: format!("{target} connections saturated (100%)"),
        });
    }

    for piece in &degraded {
        evidence.push(EvidenceItem {
            id: format!("obs-{}", piece.piece),
            source: EvidenceSource::Observation,
            at_s: None,
            message: format!(
                "{} availability {}% (weight {}).",
                piece.piece,
                piece.availability.as_bp() / 100,
                piece.weight
            ),
        });
    }

    if let (Some((_, _, traffic_end)), Some((_, db_start, _))) = (traffic_event(turn), db_target) {
        evidence.push(EvidenceItem {
            id: "obs-traffic-ended".into(),
            source: EvidenceSource::Observation,
            at_s: Some(traffic_end),
            message: format!(
                "Traffic surge ended at t={}s, before the degradation at t={}s.",
                traffic_end, db_start
            ),
        });
    }

    evidence.sort_by(|left, right| {
        left.at_s
            .unwrap_or(u32::MAX)
            .cmp(&right.at_s.unwrap_or(u32::MAX))
            .then_with(|| left.id.cmp(&right.id))
    });

    let correct_hypothesis = if db_affected.is_some() {
        "h-db"
    } else {
        "h-traffic"
    };
    let hypotheses = vec![
        Hypothesis {
            id: "h-memory".into(),
            label: "Memory pressure or OOM".into(),
        },
        Hypothesis {
            id: "h-port".into(),
            label: "Port collision".into(),
        },
        Hypothesis {
            id: "h-db".into(),
            label: "Shared database saturation".into(),
        },
        Hypothesis {
            id: "h-traffic".into(),
            label: "Catalog traffic surge".into(),
        },
    ];

    let explanation = if correct_hypothesis == "h-db" {
        "The degradation starts with the shared database event. Pieces on the dedicated database stay healthy, and the traffic surge had already ended."
    } else {
        "The degradation aligns with the traffic surge and no shared database event affected the placed pieces."
    };

    DiagnosisReport {
        active: true,
        symptom,
        evidence,
        hypotheses,
        repairs: build_repairs(turn, allocation, active, db_affected),
        correct_hypothesis: Some(correct_hypothesis.into()),
        explanation: explanation.into(),
    }
}

/// Submits a hypothesis. Wrong answers are not penalised; the caller can retry.
pub fn submit_diagnosis(report: &DiagnosisReport, hypothesis_id: &str) -> DiagnosisOutcome {
    let correct = report.active && report.correct_hypothesis.as_deref() == Some(hypothesis_id);
    let explanation = if correct {
        report.explanation.clone()
    } else if !report.active {
        "No infrastructure incident is active for this turn.".into()
    } else {
        "That is not the common cause. Check which pieces degraded together and which ones stayed healthy."
            .into()
    };
    DiagnosisOutcome {
        correct,
        explanation,
        recommended_repair: if correct {
            report
                .repairs
                .iter()
                .find(|repair| repair.id == "fix-dedicated")
                .map(|repair| repair.id.clone())
        } else {
            None
        },
    }
}

/// Applies a repair to a copy of the loadout. The result may still need
/// recomposition (for example, dropping a piece to afford the repair).
pub fn apply_repair(
    turn: &PuzzleTurn,
    loadout: &Loadout,
    report: &DiagnosisReport,
    repair_id: &str,
) -> Result<Loadout, DomainError> {
    let repair = report
        .repairs
        .iter()
        .find(|repair| repair.id == repair_id)
        .ok_or_else(|| {
            DomainError::validation(
                "unknown_repair",
                "/loadout/repairs",
                format!("unknown repair {repair_id}"),
            )
        })?;
    let socket = repair.socket.as_ref().ok_or_else(|| {
        DomainError::validation(
            "invalid_repair",
            "/loadout/repairs",
            "repair has no infrastructure socket",
        )
    })?;

    let mut next = loadout.clone();
    match repair.id.as_str() {
        "fix-dedicated" => {
            if !turn
                .sockets
                .database
                .iter()
                .any(|candidate| candidate.id.as_str() == socket.as_str())
            {
                return Err(DomainError::validation(
                    "invalid_repair",
                    "/loadout/repairs",
                    format!("unknown database socket {socket}"),
                ));
            }
            install_once(
                &mut next,
                InstallAction::Database {
                    socket: socket.clone(),
                },
            );
            if let Some(piece) = &repair.target_piece {
                if let Some(binding) = next.bindings.iter_mut().find(|binding| {
                    binding.piece.as_str() == piece.as_str() && binding.need == NeedKind::Database
                }) {
                    binding.socket = socket.clone();
                }
            }
        }
        "fix-memory" => {
            if !turn
                .sockets
                .memory
                .iter()
                .any(|candidate| candidate.id.as_str() == socket.as_str())
            {
                return Err(DomainError::validation(
                    "invalid_repair",
                    "/loadout/repairs",
                    format!("unknown memory socket {socket}"),
                ));
            }
            install_once(
                &mut next,
                InstallAction::MemoryUpgrade {
                    socket: socket.clone(),
                },
            );
        }
        _ => {
            return Err(DomainError::validation(
                "unknown_repair",
                "/loadout/repairs",
                format!("unknown repair {repair_id}"),
            ))
        }
    }

    Ok(next)
}

fn install_once(loadout: &mut Loadout, action: InstallAction) {
    let already_present = loadout
        .installs
        .iter()
        .any(|candidate| candidate == &action);
    if !already_present {
        loadout.installs.push(action);
    }
}

fn db_spike_event(turn: &PuzzleTurn) -> Option<(&SocketId, u32, u32)> {
    turn.events.iter().find_map(|event| match event {
        TurnEvent::DbLatencySpike {
            target,
            start_s,
            end_s,
            ..
        } => Some((target, *start_s, *end_s)),
        _ => None,
    })
}

fn traffic_event(turn: &PuzzleTurn) -> Option<(&PieceId, u32, u32)> {
    turn.events.iter().find_map(|event| match event {
        TurnEvent::TrafficSurge {
            target,
            start_s,
            end_s,
            ..
        } => Some((target, *start_s, *end_s)),
        _ => None,
    })
}

fn affected_shared_piece<'a>(turn: &PuzzleTurn, allocation: &'a Allocation) -> Option<&'a PieceId> {
    let (target, _, _) = db_spike_event(turn)?;
    allocation
        .placed
        .iter()
        .find(|piece| piece.database_socket.as_ref() == Some(target))
        .map(|piece| &piece.id)
}

fn affected_traffic_piece<'a>(
    turn: &PuzzleTurn,
    allocation: &'a Allocation,
) -> Option<&'a PieceId> {
    let (target, _, _) = traffic_event(turn)?;
    allocation
        .placed
        .iter()
        .find(|piece| piece.id.as_str() == target.as_str())
        .map(|piece| &piece.id)
}

fn build_repairs(
    turn: &PuzzleTurn,
    allocation: &Allocation,
    active: bool,
    target_piece: Option<&PieceId>,
) -> Vec<RepairOption> {
    if !active {
        return Vec::new();
    }

    let mut repairs = Vec::new();
    if let Some(piece) = target_piece {
        let dedicated = turn.sockets.database.iter().find(|socket| {
            socket.mode == koncet_domain::DatabaseMode::Dedicated
                && !socket.active
                && !allocation.active_database.contains(&socket.id)
        });
        if let Some(socket) = dedicated {
            repairs.push(RepairOption {
                id: "fix-dedicated".into(),
                label: format!("Isolate {piece} on a dedicated database"),
                points: socket.points,
                effect: "Removes the piece from shared-database failure propagation.".into(),
                target_piece: Some(piece.clone()),
                socket: Some(socket.id.clone()),
            });
        }
    }

    if let Some(socket) = turn
        .sockets
        .memory
        .iter()
        .find(|socket| socket.upgrade.is_some())
    {
        let upgrade = socket.upgrade.as_ref().expect("checked upgrade presence");
        repairs.push(RepairOption {
            id: "fix-memory".into(),
            label: "Add memory headroom".into(),
            points: upgrade.points,
            effect: "Adds memory capacity but does not address the shared database.".into(),
            target_piece: None,
            socket: Some(socket.id.clone()),
        });
    }

    repairs
}
