//! Curated scenario catalog, preparation, fault mapping, and objective verdicts.

use koncet_domain::{
    Objective, ObjectiveKind, ObjectiveOperator, ObjectiveTarget, ProjectTemplate, ScenarioV2,
    SeedModeV2, Topology,
};
use koncet_sim::{RequestTrace, TopologySnapshot};
use serde::{Deserialize, Serialize};

use crate::app::App;
use crate::error::{AppError, AppResult};
use crate::projects::CreateProjectInput;
use crate::topology_run::{ScenarioBinding, StartTopologyRunInput, TopologyRunHandle};
use crate::{TopologyFault, TopologyFaultKind, TopologyRunConfig};

const CURATED_SCENARIOS: &[&str] = &[
    include_str!("../assets/scenarios/zone_loss.json"),
    include_str!("../assets/scenarios/cache_storm.json"),
    include_str!("../assets/scenarios/locked_down.json"),
    include_str!("../assets/scenarios/shared_db.json"),
];

const BUNDLED_TOPOLOGY: &str = include_str!("../assets/scenarios/l1_topology.json");

/// Catalog entry shown in the scenario picker.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CuratedScenarioInfo {
    pub key: String,
    pub name: String,
    pub description: String,
    pub briefing: String,
    pub difficulty: String,
    pub tags: Vec<String>,
    pub objective_count: usize,
    pub fault_count: usize,
    pub service_count: usize,
    pub fixed_topology: bool,
}

/// A scenario prepared as a project and topology, before the run starts.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PreparedScenario {
    pub project_id: koncet_domain::ProjectId,
    pub topology_id: String,
    pub scenario_key: String,
    pub scenario_name: String,
}

/// One evaluated objective, stored with the run.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ObjectiveResult {
    pub id: String,
    pub kind: String,
    pub required: bool,
    pub met: bool,
    pub observed: String,
    pub target: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
}

/// The verdict for a scenario run.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ObjectiveReport {
    pub scenario_key: String,
    pub scenario_name: String,
    /// `passed`, `failed`, or `incomplete` when the user stopped early.
    pub verdict: String,
    pub met: usize,
    pub total: usize,
    pub objectives: Vec<ObjectiveResult>,
}

impl App {
    pub fn list_curated_scenarios(&self) -> AppResult<Vec<CuratedScenarioInfo>> {
        let topology = bundled_topology()?;
        let mut items = Vec::new();
        for json in CURATED_SCENARIOS {
            let scenario = ScenarioV2::from_json(json)?;
            items.push(info_for(&scenario, &topology));
        }
        Ok(items)
    }

    pub fn get_curated_scenario(&self, key: &str) -> AppResult<CuratedScenarioInfo> {
        let scenario = find_scenario(key)?;
        Ok(info_for(&scenario, &bundled_topology()?))
    }

    /// Creates a project and topology for a curated scenario without starting a
    /// run. This is the explicit "start from scenario" action.
    pub fn prepare_curated_scenario(&mut self, key: &str) -> AppResult<PreparedScenario> {
        let scenario = find_scenario(key)?;
        let mut topology = resolve_topology(&scenario)?;
        let report = scenario.validate_against(&topology);
        if !report.is_valid() {
            return Err(AppError::Validation(report));
        }
        ensure_supported_objectives(&scenario)?;

        let project = self.create_project(CreateProjectInput {
            name: scenario.name.clone(),
            description: scenario.description.clone(),
            template: ProjectTemplate::StaticWeb,
        })?;
        topology.id = format!("top_{:x}", rand::random::<u32>());
        topology.name = format!("{} topology", scenario.name);
        let record = self.create_topology(project.project.id, topology)?;
        Ok(PreparedScenario {
            project_id: project.project.id,
            topology_id: record.id,
            scenario_key: scenario.id,
            scenario_name: scenario.name,
        })
    }

    /// Starts the scenario against an already prepared topology.
    pub fn start_curated_scenario_run(
        &mut self,
        topology_id: &str,
        key: &str,
        seed: Option<String>,
    ) -> AppResult<TopologyRunHandle> {
        let scenario = find_scenario(key)?;
        ensure_supported_objectives(&scenario)?;
        let record = self.get_topology(topology_id)?;
        let report = scenario.validate_against(&record.topology);
        if !report.is_valid() {
            return Err(AppError::Validation(report));
        }
        let faults = map_faults(&scenario, &record.topology)?;
        let seed = seed.or_else(|| match scenario.seed_policy.mode {
            SeedModeV2::Fixed => scenario.seed_policy.seed.map(|value| value.to_string()),
            SeedModeV2::Random => None,
        });
        let binding = ScenarioBinding {
            key: scenario.id.clone(),
            name: scenario.name.clone(),
            hash: scenario.semantic_hash(),
            objectives: scenario.objectives.clone(),
        };
        self.start_topology_run(StartTopologyRunInput {
            topology_id: topology_id.to_string(),
            seed,
            config: TopologyRunConfig {
                max_sim_seconds: scenario.limits.max_simulated_seconds,
                requests_per_second: 10,
                warmup_ms: 200,
                faults: faults.clone(),
            },
            scenario: Some(binding),
        })
    }

    /// Reads the stored objective verdict for a finished scenario run.
    pub fn topology_run_objectives(
        &self,
        run_id: koncet_domain::RunId,
    ) -> AppResult<Option<ObjectiveReport>> {
        let record = self.get_topology_run(run_id)?;
        let Some(json) = record.objectives_json else {
            return Ok(None);
        };
        serde_json::from_str(&json).map(Some).map_err(|_| {
            AppError::internal(
                "corrupt_evidence",
                "stored objective report is not valid JSON",
            )
        })
    }
}

fn find_scenario(key: &str) -> AppResult<ScenarioV2> {
    for json in CURATED_SCENARIOS {
        let scenario = ScenarioV2::from_json(json)?;
        if scenario.id == key {
            return Ok(scenario);
        }
    }
    Err(AppError::not_found("scenario"))
}

fn bundled_topology() -> AppResult<Topology> {
    Ok(Topology::from_json(BUNDLED_TOPOLOGY)?)
}

fn resolve_topology(scenario: &ScenarioV2) -> AppResult<Topology> {
    if let Some(topology) = &scenario.topology {
        return Ok(topology.clone());
    }
    if scenario.topology_ref.as_deref() == Some("top_bundled_l1") {
        return bundled_topology();
    }
    Err(AppError::not_found("scenario topology"))
}

fn info_for(scenario: &ScenarioV2, bundled: &Topology) -> CuratedScenarioInfo {
    CuratedScenarioInfo {
        key: scenario.id.clone(),
        name: scenario.name.clone(),
        description: scenario.description.clone(),
        briefing: scenario.briefing.clone(),
        difficulty: scenario.difficulty.as_str().to_string(),
        tags: scenario.tags.clone(),
        objective_count: scenario.objectives.len(),
        fault_count: scenario.faults.len(),
        service_count: scenario.topology.as_ref().unwrap_or(bundled).services.len(),
        fixed_topology: scenario.constraints.fixed_topology,
    }
}

fn ensure_supported_objectives(scenario: &ScenarioV2) -> AppResult<()> {
    for objective in &scenario.objectives {
        if !matches!(
            objective.kind,
            ObjectiveKind::Health
                | ObjectiveKind::Uptime
                | ObjectiveKind::ErrorRate
                | ObjectiveKind::LatencyP95
                | ObjectiveKind::Throughput
        ) {
            return Err(AppError::conflict(
                "objective_not_supported",
                format!(
                    "objective {} uses a kind the L1 engine cannot evaluate yet",
                    objective.id
                ),
            ));
        }
    }
    Ok(())
}

fn map_faults(scenario: &ScenarioV2, topology: &Topology) -> AppResult<Vec<TopologyFault>> {
    let mut faults = Vec::new();
    for fault in &scenario.faults {
        let at_ms = i64::from(fault.at_s) * 1_000;
        let duration_ms = fault
            .duration_s
            .map(|duration| i64::from(duration) * 1_000)
            .unwrap_or_else(|| {
                (i64::from(scenario.limits.max_simulated_seconds) - i64::from(fault.at_s)) * 1_000
            })
            .max(1_000);
        match fault.kind {
            koncet_domain::ScenarioFaultKind::NodeFailure => {
                require_entity(topology, &fault.target_ref, "node")?;
                faults.push(TopologyFault {
                    at_ms,
                    duration_ms,
                    kind: TopologyFaultKind::NodeDown,
                    target: fault.target_ref.clone(),
                    value: None,
                });
            }
            koncet_domain::ScenarioFaultKind::ZoneFailure => {
                let zone = require_entity(topology, &fault.target_ref, "zone")?;
                let nodes: Vec<String> = topology
                    .nodes
                    .iter()
                    .filter(|node| node.zone_id == zone)
                    .map(|node| node.id.clone())
                    .collect();
                if nodes.is_empty() {
                    return Err(AppError::conflict(
                        "scenario_target_missing",
                        "the zone has no nodes to fail",
                    ));
                }
                for node in nodes {
                    faults.push(TopologyFault {
                        at_ms,
                        duration_ms,
                        kind: TopologyFaultKind::NodeDown,
                        target: node,
                        value: None,
                    });
                }
            }
            koncet_domain::ScenarioFaultKind::ServiceCrash => {
                require_entity(topology, &fault.target_ref, "service")?;
                faults.push(TopologyFault {
                    at_ms,
                    duration_ms,
                    kind: TopologyFaultKind::ServiceDown,
                    target: fault.target_ref.clone(),
                    value: None,
                });
            }
            koncet_domain::ScenarioFaultKind::DbLatency => {
                require_entity(topology, &fault.target_ref, "database")?;
                let latency = fault
                    .params
                    .get("latency_ms")
                    .and_then(|value| value.as_f64())
                    .unwrap_or(300.0);
                faults.push(TopologyFault {
                    at_ms,
                    duration_ms,
                    kind: TopologyFaultKind::DatabaseLatency,
                    target: fault.target_ref.clone(),
                    value: Some(latency),
                });
            }
            koncet_domain::ScenarioFaultKind::CacheFlush => {
                require_entity(topology, &fault.target_ref, "cache")?;
                faults.push(TopologyFault {
                    at_ms,
                    duration_ms,
                    kind: TopologyFaultKind::CacheFlush,
                    target: fault.target_ref.clone(),
                    value: None,
                });
            }
            koncet_domain::ScenarioFaultKind::NetworkDeny => {
                let targets = network_targets(topology, &fault.target_ref)?;
                for target in targets {
                    faults.push(TopologyFault {
                        at_ms,
                        duration_ms,
                        kind: TopologyFaultKind::NetworkDeny,
                        target,
                        value: None,
                    });
                }
            }
            koncet_domain::ScenarioFaultKind::CertExpiry => {
                require_entity(topology, &fault.target_ref, "certificate")?;
                faults.push(TopologyFault {
                    at_ms,
                    duration_ms,
                    kind: TopologyFaultKind::CertificateExpiry,
                    target: fault.target_ref.clone(),
                    value: None,
                });
            }
            other => {
                return Err(AppError::conflict(
                    "fault_not_supported",
                    format!("the L1 engine cannot inject `{}` yet", other.as_str()),
                ));
            }
        }
    }
    Ok(faults)
}

fn require_entity<'a>(topology: &'a Topology, id: &'a str, kind: &str) -> AppResult<&'a str> {
    let exists = match kind {
        "node" => topology.nodes.iter().any(|node| node.id == id),
        "zone" => topology.zones.iter().any(|zone| zone.id == id),
        "service" => topology.services.iter().any(|service| service.id == id),
        "database" => topology
            .components
            .iter()
            .any(|component| component.id() == id && component.type_name() == "database"),
        "cache" => topology
            .components
            .iter()
            .any(|component| component.id() == id && component.type_name() == "cache"),
        "certificate" => topology
            .certificates
            .iter()
            .any(|certificate| certificate.id == id),
        _ => false,
    };
    if exists {
        Ok(id)
    } else {
        Err(AppError::conflict(
            "scenario_target_missing",
            format!("the topology no longer contains {kind} `{id}`"),
        ))
    }
}

fn network_targets(topology: &Topology, target: &str) -> AppResult<Vec<String>> {
    if topology.services.iter().any(|service| service.id == target) {
        return Ok(vec![target.to_string()]);
    }
    let zones: Vec<String> = if topology.zones.iter().any(|zone| zone.id == target) {
        vec![target.to_string()]
    } else {
        topology
            .components
            .iter()
            .find_map(|component| match component {
                koncet_domain::topology::Component::Firewall { id, config, .. } if id == target => {
                    Some(config.applies_to.clone())
                }
                _ => None,
            })
            .ok_or_else(|| {
                AppError::conflict(
                    "scenario_target_missing",
                    format!("`{target}` is not a service, zone, or firewall"),
                )
            })?
    };
    let services: Vec<String> = topology
        .services
        .iter()
        .filter(|service| {
            service
                .placement
                .zone_ids
                .iter()
                .any(|zone| zones.contains(zone))
        })
        .map(|service| service.id.clone())
        .collect();
    if services.is_empty() {
        return Err(AppError::conflict(
            "scenario_target_missing",
            "the denial window has no service to affect",
        ));
    }
    Ok(services)
}

pub(crate) fn evaluate_objectives(
    binding: &ScenarioBinding,
    snapshot: &TopologySnapshot,
    requests: &[RequestTrace],
    stopped: bool,
) -> ObjectiveReport {
    let counters = &snapshot.counters;
    let health = if !snapshot.services.is_empty()
        && snapshot.services.iter().all(|service| {
            service.total_instances > 0 && service.healthy_instances == service.total_instances
        }) {
        "healthy"
    } else {
        "degraded"
    };
    let requests_total = counters.requests.max(1);
    let error_rate = counters.failed as f64 / requests_total as f64;
    let uptime = counters.succeeded as f64 / requests_total as f64;
    let seconds = (snapshot.clock_ms.max(0) as f64 / 1_000.0).max(1.0);
    let throughput = counters.requests as f64 / seconds;

    let mut results = Vec::new();
    let mut required_met = 0usize;
    let mut required_total = 0usize;
    for objective in &binding.objectives {
        let (observed_text, observed_value) = match objective.kind {
            ObjectiveKind::Health => (health.to_string(), None),
            ObjectiveKind::ErrorRate => (format!("{:.1}%", error_rate * 100.0), Some(error_rate)),
            ObjectiveKind::Uptime => (format!("{:.1}%", uptime * 100.0), Some(uptime)),
            ObjectiveKind::LatencyP95 => {
                let value = percentile95(requests);
                (format!("{value:.0} ms"), Some(value))
            }
            ObjectiveKind::Throughput => (format!("{throughput:.1} req/s"), Some(throughput)),
            ObjectiveKind::RecoveryTime | ObjectiveKind::Cost => {
                ("not evaluated".to_string(), None)
            }
        };
        let met = match (&objective.target, observed_value) {
            (ObjectiveTarget::Text(target), None) => observed_text == *target,
            (ObjectiveTarget::Number(target), Some(observed)) => {
                compare(observed, objective.operator, *target)
            }
            (ObjectiveTarget::Number(_target), None) => false,
            (_, Some(_)) => false,
        };
        if objective.required {
            required_total += 1;
            if met {
                required_met += 1;
            }
        }
        results.push(ObjectiveResult {
            id: objective.id.clone(),
            kind: objective_kind(objective.kind).to_string(),
            required: objective.required,
            met,
            observed: observed_text,
            target: target_text(objective),
            description: objective.description.clone(),
        });
    }

    let verdict = if stopped {
        "incomplete"
    } else if required_met == required_total {
        "passed"
    } else {
        "failed"
    };
    ObjectiveReport {
        scenario_key: binding.key.clone(),
        scenario_name: binding.name.clone(),
        verdict: verdict.to_string(),
        met: results.iter().filter(|result| result.met).count(),
        total: results.len(),
        objectives: results,
    }
}

fn percentile95(requests: &[RequestTrace]) -> f64 {
    if requests.is_empty() {
        return 0.0;
    }
    let mut latencies: Vec<u32> = requests.iter().map(|request| request.latency_ms).collect();
    latencies.sort_unstable();
    let index = ((latencies.len() as f64 * 0.95).ceil() as usize)
        .saturating_sub(1)
        .min(latencies.len() - 1);
    f64::from(latencies[index])
}

fn compare(observed: f64, operator: ObjectiveOperator, target: f64) -> bool {
    match operator {
        ObjectiveOperator::Equal => (observed - target).abs() < f64::EPSILON,
        ObjectiveOperator::GreaterOrEqual => observed >= target,
        ObjectiveOperator::LessOrEqual => observed <= target,
        ObjectiveOperator::Greater => observed > target,
        ObjectiveOperator::Less => observed < target,
    }
}

fn objective_kind(kind: ObjectiveKind) -> &'static str {
    match kind {
        ObjectiveKind::Health => "health",
        ObjectiveKind::Uptime => "uptime",
        ObjectiveKind::ErrorRate => "error_rate",
        ObjectiveKind::LatencyP95 => "latency_p95",
        ObjectiveKind::Throughput => "throughput",
        ObjectiveKind::RecoveryTime => "recovery_time",
        ObjectiveKind::Cost => "cost",
    }
}

fn target_text(objective: &Objective) -> String {
    match &objective.target {
        ObjectiveTarget::Text(text) => text.clone(),
        ObjectiveTarget::Number(value) => format!("{value}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use koncet_domain::{ProjectId, RunId};

    fn binding() -> ScenarioBinding {
        let scenario = ScenarioV2::from_json(CURATED_SCENARIOS[0]).unwrap();
        let hash = scenario.semantic_hash();
        ScenarioBinding {
            key: scenario.id,
            name: scenario.name,
            hash,
            objectives: scenario.objectives,
        }
    }

    fn snapshot(requests: u64, succeeded: u64, failed: u64, healthy: bool) -> TopologySnapshot {
        TopologySnapshot {
            run_id: RunId::new(),
            project_id: ProjectId::new(),
            topology_id: "top_l1".into(),
            topology_hash: "hash".into(),
            clock_ms: 20_000,
            status: koncet_sim::TopologyRunStatus::Completed,
            services: vec![koncet_sim::ServiceSnapshot {
                service_id: "svc_api".into(),
                total_instances: 2,
                healthy_instances: if healthy { 2 } else { 1 },
                requests,
                errors: failed,
                cache_hits: 0,
                cache_misses: 0,
                db_queries: 0,
            }],
            nodes: Vec::new(),
            counters: koncet_sim::TopologyCounters {
                requests,
                succeeded,
                failed,
                blocked: 0,
                cache_hits: 0,
                cache_misses: 0,
                db_queries: 0,
            },
        }
    }

    #[test]
    fn healthy_run_passes_required_objectives() {
        let report = evaluate_objectives(&binding(), &snapshot(100, 90, 10, true), &[], false);
        assert_eq!(report.verdict, "passed");
        assert_eq!(report.met, 2);
        assert_eq!(report.total, 2);
    }

    #[test]
    fn unhealthy_run_fails() {
        let report = evaluate_objectives(&binding(), &snapshot(100, 50, 50, false), &[], false);
        assert_eq!(report.verdict, "failed");
    }

    #[test]
    fn stopped_run_is_incomplete() {
        let report = evaluate_objectives(&binding(), &snapshot(100, 90, 10, true), &[], true);
        assert_eq!(report.verdict, "incomplete");
    }

    #[test]
    fn percentile_uses_the_nearest_rank() {
        let mut requests = Vec::new();
        for latency in 1..=100u32 {
            requests.push(RequestTrace {
                id: format!("req_{latency}"),
                at_ms: 0,
                host: "api.koncet.local".into(),
                path: "/".into(),
                status: 200,
                latency_ms: latency,
                outcome: koncet_sim::RequestOutcome::Served,
                service_id: Some("svc_api".into()),
                instance_id: None,
                hops: Vec::new(),
            });
        }
        assert_eq!(percentile95(&requests), 95.0);
    }

    #[test]
    fn curated_catalog_is_valid_against_the_bundled_topology() {
        let topology = bundled_topology().unwrap();
        for json in CURATED_SCENARIOS {
            let scenario = ScenarioV2::from_json(json).unwrap();
            let report = scenario.validate_against(&topology);
            assert!(report.is_valid(), "{}: {report}", scenario.id);
            assert!(
                map_faults(&scenario, &topology).is_ok(),
                "{} faults did not map",
                scenario.id
            );
        }
    }
}
