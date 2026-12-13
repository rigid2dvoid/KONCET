//! Scenario v2: a topology plus objectives, constraints, faults, and limits.
//!
//! v1 scenarios (the deployment workbench) remain available and read-only for
//! new work. v2 is the infrastructure-simulation contract from
//! `docs/reference/scenario-schema.md`.

use std::collections::{BTreeMap, BTreeSet};

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sha2::{Digest, Sha256};

use crate::error::{DomainError, ValidationReport};
use crate::topology::Topology;

pub const SCENARIO_V2_SCHEMA_VERSION: u32 = 2;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ScenarioV2 {
    pub schema_version: u32,
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub description: String,
    pub briefing: String,
    pub difficulty: ScenarioDifficulty,
    #[serde(default)]
    pub tags: Vec<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub topology: Option<Topology>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub topology_ref: Option<String>,
    pub seed_policy: SeedPolicyV2,
    pub objectives: Vec<Objective>,
    pub constraints: Constraints,
    #[serde(default)]
    pub faults: Vec<ScenarioFault>,
    pub limits: ScenarioLimits,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ScenarioDifficulty {
    Intro,
    Learner,
    Practitioner,
}

impl ScenarioDifficulty {
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Intro => "intro",
            Self::Learner => "learner",
            Self::Practitioner => "practitioner",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SeedPolicyV2 {
    pub mode: SeedModeV2,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub seed: Option<u32>,
    #[serde(default)]
    pub streams: BTreeMap<String, u32>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SeedModeV2 {
    Fixed,
    Random,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Objective {
    pub id: String,
    pub kind: ObjectiveKind,
    pub operator: ObjectiveOperator,
    pub target: ObjectiveTarget,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub target_s: Option<u32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub window_s: Option<u32>,
    pub required: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ObjectiveKind {
    Health,
    Uptime,
    ErrorRate,
    LatencyP95,
    Throughput,
    RecoveryTime,
    Cost,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum ObjectiveOperator {
    #[serde(rename = "==")]
    Equal,
    #[serde(rename = ">=")]
    GreaterOrEqual,
    #[serde(rename = "<=")]
    LessOrEqual,
    #[serde(rename = ">")]
    Greater,
    #[serde(rename = "<")]
    Less,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(untagged)]
pub enum ObjectiveTarget {
    Number(f64),
    Text(String),
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Constraints {
    pub fixed_topology: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub max_services: Option<u32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub max_zones: Option<u32>,
    #[serde(default)]
    pub required_components: Vec<String>,
    #[serde(default)]
    pub forbidden_components: Vec<String>,
    #[serde(default)]
    pub allowed_interventions: Vec<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub time_limit_s: Option<u32>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ScenarioFault {
    pub id: String,
    #[serde(rename = "type")]
    pub kind: ScenarioFaultKind,
    pub at_s: u32,
    pub target_ref: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub duration_s: Option<u32>,
    #[serde(default)]
    pub params: BTreeMap<String, Value>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ScenarioFaultKind {
    NodeFailure,
    ZoneFailure,
    ServiceCrash,
    ServiceStall,
    DbFailover,
    DbLatency,
    CacheFlush,
    DnsRecordChange,
    DnsLatency,
    CertExpiry,
    NetworkDeny,
    NetworkLatency,
    QueueBacklog,
    ObjectStorageError,
    TrafficSpike,
}

impl ScenarioFaultKind {
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::NodeFailure => "node_failure",
            Self::ZoneFailure => "zone_failure",
            Self::ServiceCrash => "service_crash",
            Self::ServiceStall => "service_stall",
            Self::DbFailover => "db_failover",
            Self::DbLatency => "db_latency",
            Self::CacheFlush => "cache_flush",
            Self::DnsRecordChange => "dns_record_change",
            Self::DnsLatency => "dns_latency",
            Self::CertExpiry => "cert_expiry",
            Self::NetworkDeny => "network_deny",
            Self::NetworkLatency => "network_latency",
            Self::QueueBacklog => "queue_backlog",
            Self::ObjectStorageError => "object_storage_error",
            Self::TrafficSpike => "traffic_spike",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ScenarioLimits {
    pub max_simulated_seconds: u32,
    pub stop_on_terminal_failure: bool,
    pub sample_interval_ms: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub max_events: Option<u32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub max_log_lines: Option<u32>,
}

impl ScenarioV2 {
    pub fn from_json(json: &str) -> Result<Self, DomainError> {
        let scenario: Self = serde_json::from_str(json).map_err(|error| {
            DomainError::validation(
                "invalid_json",
                "",
                format!("scenario is not valid v2 JSON: {error}"),
            )
        })?;
        let report = scenario.validate();
        if let Some(error) = report.to_error() {
            return Err(error);
        }
        Ok(scenario)
    }

    /// Validates against a resolved topology, as the app does for curated
    /// scenarios whose document carries a `topology_ref` instead of an inline
    /// topology.
    pub fn validate_against(&self, topology: &Topology) -> ValidationReport {
        let mut resolved = self.clone();
        resolved.topology = Some(topology.clone());
        resolved.topology_ref = None;
        resolved.validate()
    }

    pub fn validate(&self) -> ValidationReport {
        let mut report = ValidationReport::new();
        if self.schema_version != SCENARIO_V2_SCHEMA_VERSION {
            report.error(
                "unsupported_schema_version",
                "/schema_version",
                format!("schema_version must be exactly {SCENARIO_V2_SCHEMA_VERSION}"),
            );
        }
        validate_id(&self.id, "scn_", "/id", &mut report);
        validate_text(&self.name, "/name", 1, 80, "scenario name", &mut report);
        validate_text(
            &self.description,
            "/description",
            0,
            280,
            "description",
            &mut report,
        );
        validate_text(
            &self.briefing,
            "/briefing",
            1,
            2_000,
            "briefing",
            &mut report,
        );
        for (index, tag) in self.tags.iter().enumerate() {
            if tag.trim().is_empty() || tag.chars().any(char::is_uppercase) {
                report.error(
                    "invalid_format",
                    format!("/tags/{index}"),
                    "tags must be non-empty lowercase strings",
                );
            }
        }
        self.validate_seed(&mut report);
        self.validate_limits(&mut report);

        match (&self.topology, &self.topology_ref) {
            (Some(_), Some(_)) => report.error(
                "invalid_reference",
                "/topology_ref",
                "exactly one of topology or topology_ref must be present",
            ),
            (None, None) => report.error(
                "required",
                "/topology",
                "exactly one of topology or topology_ref must be present",
            ),
            (Some(topology), None) => {
                let topology_report = topology.validate();
                merge_report(&mut report, topology_report, "/topology");
            }
            (None, Some(reference)) => {
                if reference.trim().is_empty() {
                    report.error("required", "/topology_ref", "topology_ref is empty");
                }
            }
        }

        self.validate_objectives(&mut report);
        self.validate_constraints(&mut report);
        self.validate_faults(&mut report);
        validate_external_strings(self, &mut report);
        report
    }

    /// Canonical storage/export form.
    pub fn canonical_json(&self) -> String {
        let mut clone = self.clone();
        clone.normalise();
        let mut value = serde_json::to_value(&clone).expect("scenario v2 is always serialisable");
        if let Some(topology) = &self.topology {
            let topology_value: Value = serde_json::from_str(&topology.canonical_json())
                .expect("canonical topology is valid JSON");
            value["topology"] = topology_value;
        }
        let mut text = serde_json::to_string_pretty(&value).expect("scenario is valid JSON");
        text.push('\n');
        text
    }

    /// SHA-256 of the canonical document with inline topology layout removed.
    pub fn semantic_hash(&self) -> String {
        let mut clone = self.clone();
        if let Some(topology) = &mut clone.topology {
            topology.layout = Default::default();
        }
        let canonical = clone.canonical_json();
        let digest = Sha256::digest(canonical.as_bytes());
        format!("{digest:x}")
    }

    fn normalise(&mut self) {
        self.tags.sort();
        self.tags.dedup();
        self.objectives.sort_by(|a, b| a.id.cmp(&b.id));
        self.constraints.required_components.sort();
        self.constraints.required_components.dedup();
        self.constraints.forbidden_components.sort();
        self.constraints.forbidden_components.dedup();
        self.constraints.allowed_interventions.sort();
        self.constraints.allowed_interventions.dedup();
        self.faults
            .sort_by(|a, b| a.at_s.cmp(&b.at_s).then_with(|| a.id.cmp(&b.id)));
    }

    fn validate_seed(&self, report: &mut ValidationReport) {
        if self.seed_policy.mode == SeedModeV2::Fixed && self.seed_policy.seed.is_none() {
            report.error(
                "required",
                "/seed_policy/seed",
                "a fixed seed policy requires a seed",
            );
        }
        for name in self.seed_policy.streams.keys() {
            if name.trim().is_empty() {
                report.error(
                    "required",
                    "/seed_policy/streams",
                    "stream names must not be empty",
                );
            }
        }
    }

    fn validate_limits(&self, report: &mut ValidationReport) {
        if !(1..=86_400).contains(&self.limits.max_simulated_seconds) {
            report.error(
                "out_of_range",
                "/limits/max_simulated_seconds",
                "max_simulated_seconds must be between 1 and 86400",
            );
        }
        if !(100..=60_000).contains(&self.limits.sample_interval_ms) {
            report.error(
                "out_of_range",
                "/limits/sample_interval_ms",
                "sample_interval_ms must be between 100 and 60000",
            );
        }
    }

    fn validate_objectives(&self, report: &mut ValidationReport) {
        if self.objectives.is_empty() {
            report.error(
                "required",
                "/objectives",
                "at least one objective is required",
            );
        }
        let mut ids = BTreeSet::new();
        for (index, objective) in self.objectives.iter().enumerate() {
            let base = format!("/objectives/{index}");
            validate_id(&objective.id, "obj_", &format!("{base}/id"), report);
            if !ids.insert(objective.id.as_str()) {
                report.error(
                    "duplicate",
                    format!("{base}/id"),
                    format!("objective `{}` is listed more than once", objective.id),
                );
            }
            match objective.kind {
                ObjectiveKind::Health => {
                    let valid = matches!(&objective.target, ObjectiveTarget::Text(text) if text == "healthy" || text == "degraded");
                    if !valid {
                        report.error(
                            "invalid_target",
                            format!("{base}/target"),
                            "health objectives target `healthy` or `degraded`",
                        );
                    }
                    if objective.operator != ObjectiveOperator::Equal {
                        report.error(
                            "invalid_operator",
                            format!("{base}/operator"),
                            "health objectives use the equality operator",
                        );
                    }
                }
                ObjectiveKind::Uptime | ObjectiveKind::ErrorRate => match &objective.target {
                    ObjectiveTarget::Number(value) if (0.0..=1.0).contains(value) => {}
                    _ => report.error(
                        "invalid_target",
                        format!("{base}/target"),
                        "uptime and error_rate targets are fractions between 0 and 1",
                    ),
                },
                ObjectiveKind::LatencyP95 | ObjectiveKind::Throughput | ObjectiveKind::Cost => {
                    match &objective.target {
                        ObjectiveTarget::Number(value) if value.is_finite() && *value >= 0.0 => {}
                        _ => report.error(
                            "invalid_target",
                            format!("{base}/target"),
                            "numeric objectives need a non-negative finite target",
                        ),
                    }
                }
                ObjectiveKind::RecoveryTime => {
                    if objective.target_s.is_none()
                        && !matches!(&objective.target, ObjectiveTarget::Number(_))
                    {
                        report.error(
                            "required",
                            format!("{base}/target_s"),
                            "recovery_time objectives require target_s",
                        );
                    }
                }
            }
            if let Some(window) = objective.window_s {
                if window == 0 {
                    report.error(
                        "out_of_range",
                        format!("{base}/window_s"),
                        "window_s must be greater than zero",
                    );
                }
            }
        }
    }

    fn validate_constraints(&self, report: &mut ValidationReport) {
        if let Some(topology) = &self.topology {
            if let Some(max) = self.constraints.max_services {
                if max > topology.limits.max_services {
                    report.error(
                        "out_of_range",
                        "/constraints/max_services",
                        "max_services exceeds the topology limit",
                    );
                }
            }
            if let Some(max) = self.constraints.max_zones {
                if max > topology.limits.max_zones {
                    report.error(
                        "out_of_range",
                        "/constraints/max_zones",
                        "max_zones exceeds the topology limit",
                    );
                }
            }
            let component_types: BTreeSet<&str> = topology
                .components
                .iter()
                .map(|component| component.type_name())
                .collect();
            for (index, required) in self.constraints.required_components.iter().enumerate() {
                if !is_component_type(required) {
                    report.error(
                        "invalid_value",
                        format!("/constraints/required_components/{index}"),
                        format!("`{required}` is not a component type"),
                    );
                } else if !component_types.contains(required.as_str()) {
                    report.error(
                        "missing_reference",
                        format!("/constraints/required_components/{index}"),
                        format!("required component `{required}` is missing from the topology"),
                    );
                }
            }
            for (index, forbidden) in self.constraints.forbidden_components.iter().enumerate() {
                if !is_component_type(forbidden) {
                    report.error(
                        "invalid_value",
                        format!("/constraints/forbidden_components/{index}"),
                        format!("`{forbidden}` is not a component type"),
                    );
                } else if component_types.contains(forbidden.as_str()) {
                    report.error(
                        "conflict",
                        format!("/constraints/forbidden_components/{index}"),
                        format!("forbidden component `{forbidden}` exists in the topology"),
                    );
                }
            }
        }
        let required: BTreeSet<&str> = self
            .constraints
            .required_components
            .iter()
            .map(String::as_str)
            .collect();
        for forbidden in &self.constraints.forbidden_components {
            if required.contains(forbidden.as_str()) {
                report.error(
                    "conflict",
                    "/constraints/forbidden_components",
                    format!("`{forbidden}` is both required and forbidden"),
                );
            }
        }
        const INTERVENTIONS: &[&str] = &[
            "scale_service",
            "restart_service",
            "drain_node",
            "restore_node",
            "toggle_component",
            "edit_dns_record",
            "expire_certificate",
            "renew_certificate",
            "inject_fault",
            "clear_fault",
        ];
        for (index, intervention) in self.constraints.allowed_interventions.iter().enumerate() {
            if !INTERVENTIONS.contains(&intervention.as_str()) {
                report.error(
                    "invalid_value",
                    format!("/constraints/allowed_interventions/{index}"),
                    format!("`{intervention}` is not a supported intervention"),
                );
            }
        }
        if let Some(limit) = self.constraints.time_limit_s {
            if limit == 0 || limit > self.limits.max_simulated_seconds {
                report.error(
                    "out_of_range",
                    "/constraints/time_limit_s",
                    "time_limit_s must be within the run limits",
                );
            }
        }
    }

    fn validate_faults(&self, report: &mut ValidationReport) {
        let mut ids = BTreeSet::new();
        let mut latest_end = 0u32;
        for (index, fault) in self.faults.iter().enumerate() {
            let base = format!("/faults/{index}");
            validate_id(&fault.id, "f_", &format!("{base}/id"), report);
            if !ids.insert(fault.id.as_str()) {
                report.error(
                    "duplicate",
                    format!("{base}/id"),
                    format!("fault `{}` is listed more than once", fault.id),
                );
            }
            if fault.at_s >= self.limits.max_simulated_seconds {
                report.error(
                    "out_of_range",
                    format!("{base}/at_s"),
                    "a fault must start before the run limit",
                );
            }
            if let Some(duration) = fault.duration_s {
                if duration == 0 {
                    report.error(
                        "out_of_range",
                        format!("{base}/duration_s"),
                        "duration_s must be greater than zero",
                    );
                }
                latest_end = latest_end.max(fault.at_s.saturating_add(duration));
            } else {
                latest_end = latest_end.max(fault.at_s);
            }
            if let Some(topology) = &self.topology {
                if !entity_exists(topology, &fault.target_ref) {
                    report.error(
                        "missing_reference",
                        format!("{base}/target_ref"),
                        format!("`{}` does not exist in the topology", fault.target_ref),
                    );
                } else if let Some(expected) = fault_target_kind(fault.kind) {
                    if !entity_has_kind(topology, &fault.target_ref, expected) {
                        report.error(
                            "wrong_entity_kind",
                            format!("{base}/target_ref"),
                            format!("a {} fault must target a {}", fault.kind.as_str(), expected),
                        );
                    }
                }
            }
        }
        if latest_end > self.limits.max_simulated_seconds {
            report.error(
                "out_of_range",
                "/limits/max_simulated_seconds",
                "the run limit ends before the last fault finishes",
            );
        }
    }
}

fn validate_id(id: &str, prefix: &str, path: &str, report: &mut ValidationReport) {
    if id.is_empty() {
        report.error("required", path, "id is required");
        return;
    }
    if id.chars().count() > 64 {
        report.error("too_long", path, "id must be at most 64 characters");
    }
    if !id.starts_with(prefix) || id.len() == prefix.len() {
        report.error(
            "invalid_format",
            path,
            format!("id must start with `{prefix}` and have a suffix"),
        );
    }
    if !id
        .chars()
        .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_' || c == '-')
    {
        report.error(
            "invalid_format",
            path,
            "id may contain only lowercase ASCII letters, digits, `_`, and `-`",
        );
    }
}

fn validate_text(
    value: &str,
    path: &str,
    min: usize,
    max: usize,
    what: &str,
    report: &mut ValidationReport,
) {
    let count = value.trim().chars().count();
    if count < min {
        report.error("required", path, format!("{what} is required"));
    } else if count > max {
        report.error(
            "too_long",
            path,
            format!("{what} must be at most {max} characters"),
        );
    }
}

fn merge_report(report: &mut ValidationReport, other: ValidationReport, prefix: &str) {
    for issue in other.issues {
        let path = format!("{prefix}{}", issue.path);
        if issue.is_error() {
            report.error(issue.code, path, issue.message);
        } else {
            report.warning(issue.code, path, issue.message);
        }
    }
}

fn is_component_type(value: &str) -> bool {
    matches!(
        value,
        "dns"
            | "load_balancer"
            | "cache"
            | "database"
            | "queue"
            | "object_storage"
            | "observability"
            | "firewall"
    )
}

fn entity_exists(topology: &Topology, id: &str) -> bool {
    topology.zones.iter().any(|zone| zone.id == id)
        || topology.nodes.iter().any(|node| node.id == id)
        || topology.services.iter().any(|service| service.id == id)
        || topology
            .components
            .iter()
            .any(|component| component.id() == id)
        || topology
            .certificates
            .iter()
            .any(|certificate| certificate.id == id)
}

fn entity_has_kind(topology: &Topology, id: &str, kind: &str) -> bool {
    match kind {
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
        _ => true,
    }
}

fn fault_target_kind(kind: ScenarioFaultKind) -> Option<&'static str> {
    match kind {
        ScenarioFaultKind::NodeFailure => Some("node"),
        ScenarioFaultKind::ZoneFailure | ScenarioFaultKind::NetworkDeny => Some("zone"),
        ScenarioFaultKind::ServiceCrash
        | ScenarioFaultKind::ServiceStall
        | ScenarioFaultKind::TrafficSpike => Some("service"),
        ScenarioFaultKind::DbFailover | ScenarioFaultKind::DbLatency => Some("database"),
        ScenarioFaultKind::CacheFlush => Some("cache"),
        _ => None,
    }
}

fn validate_external_strings(scenario: &ScenarioV2, report: &mut ValidationReport) {
    let Ok(value) = serde_json::to_value(scenario) else {
        return;
    };
    scan_external(&value, "", report);
}

fn scan_external(value: &Value, path: &str, report: &mut ValidationReport) {
    match value {
        Value::String(text) => {
            if text.contains("://")
                || text.contains("www.")
                || text.starts_with("/home/")
                || text.starts_with("/etc/")
                || text.to_ascii_lowercase().contains("password=")
            {
                report.error(
                    "external_reference",
                    path,
                    "external URLs, host paths, and credentials are not allowed",
                );
            }
        }
        Value::Array(items) => {
            for (index, item) in items.iter().enumerate() {
                scan_external(item, &format!("{path}/{index}"), report);
            }
        }
        Value::Object(map) => {
            for (key, item) in map {
                scan_external(item, &format!("{path}/{key}"), report);
            }
        }
        _ => {}
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn topology() -> Topology {
        Topology::from_json(include_str!("../tests/fixtures/topology_minimal.json")).unwrap()
    }

    fn document() -> Value {
        json!({
            "schema_version": 2,
            "id": "scn_zone_loss",
            "name": "Zone loss",
            "description": "A node disappears.",
            "briefing": "Traffic fails after a node leaves. Find the failure domain.",
            "difficulty": "learner",
            "tags": ["failure-domain", "routing"],
            "topology": serde_json::to_value(topology()).unwrap(),
            "seed_policy": { "mode": "fixed", "seed": 42 },
            "objectives": [
                { "id": "obj_health", "kind": "health", "operator": "==", "target": "healthy", "required": true },
                { "id": "obj_errors", "kind": "error_rate", "operator": "<=", "target": 0.3, "required": true }
            ],
            "constraints": {
                "fixed_topology": false,
                "max_services": 12,
                "max_zones": 3,
                "required_components": ["load_balancer"],
                "forbidden_components": ["queue"]
            },
            "faults": [
                { "id": "f_node", "type": "node_failure", "at_s": 5, "target_ref": "node_app", "duration_s": 5 }
            ],
            "limits": {
                "max_simulated_seconds": 30,
                "stop_on_terminal_failure": false,
                "sample_interval_ms": 1000
            }
        })
    }

    #[test]
    fn valid_scenario_parses() {
        let scenario = ScenarioV2::from_json(&document().to_string()).unwrap();
        assert_eq!(scenario.id, "scn_zone_loss");
        assert_eq!(scenario.objectives.len(), 2);
        assert_eq!(scenario.faults.len(), 1);
    }

    #[test]
    fn exactly_one_topology_source_is_required() {
        let mut value = document();
        value["topology_ref"] = json!("top_other");
        let error = ScenarioV2::from_json(&value.to_string()).unwrap_err();
        assert_eq!(error.code(), "invalid_reference");

        let mut value = document();
        value.as_object_mut().unwrap().remove("topology");
        let error = ScenarioV2::from_json(&value.to_string()).unwrap_err();
        assert_eq!(error.code(), "required");
    }

    #[test]
    fn unknown_fault_target_is_rejected() {
        let mut value = document();
        value["faults"][0]["target_ref"] = json!("node_missing");
        let error = ScenarioV2::from_json(&value.to_string()).unwrap_err();
        assert_eq!(error.code(), "missing_reference");
    }

    #[test]
    fn run_limit_must_cover_the_last_fault() {
        let mut value = document();
        value["limits"]["max_simulated_seconds"] = json!(6);
        let error = ScenarioV2::from_json(&value.to_string()).unwrap_err();
        assert!(error.code() == "out_of_range");
    }

    #[test]
    fn health_target_must_be_a_health_word() {
        let mut value = document();
        value["objectives"][0]["target"] = json!("green");
        let error = ScenarioV2::from_json(&value.to_string()).unwrap_err();
        assert_eq!(error.code(), "invalid_target");
    }

    #[test]
    fn semantic_hash_ignores_topology_layout() {
        let mut first = ScenarioV2::from_json(&document().to_string()).unwrap();
        let mut second = first.clone();
        if let Some(topology) = &mut second.topology {
            topology.layout.items.insert(
                "svc_api".to_string(),
                crate::topology::ItemLayout { x: 999.0, y: 999.0 },
            );
        }
        assert_eq!(first.semantic_hash(), second.semantic_hash());

        first.objectives.reverse();
        assert_eq!(first.semantic_hash(), second.semantic_hash());
    }

    #[test]
    fn canonical_json_is_sorted_and_stable() {
        let scenario = ScenarioV2::from_json(&document().to_string()).unwrap();
        let canonical = scenario.canonical_json();
        assert!(canonical.ends_with('\n'));
        let reparsed = ScenarioV2::from_json(&canonical).unwrap();
        assert_eq!(reparsed.canonical_json(), canonical);
    }

    #[test]
    fn external_references_are_rejected() {
        let mut value = document();
        value["briefing"] = json!("Open https://example.com to inspect.");
        let error = ScenarioV2::from_json(&value.to_string()).unwrap_err();
        assert_eq!(error.code(), "external_reference");
    }
}
