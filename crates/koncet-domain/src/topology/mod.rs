//! Topology v1: the infrastructure graph the simulator runs.
//!
//! A topology is a versioned JSON document. Parsing rejects unknown fields and
//! missing references; validation also reports warnings. Canonical JSON and a
//! semantic hash make inputs reproducible and comparable.

mod canonical;
mod model;
mod record;
mod validate;

pub use model::*;
pub use record::TopologyRecord;

use crate::error::{DomainError, ValidationReport};

impl Topology {
    /// Parses and validates a topology document.
    ///
    /// Unknown fields are rejected by `serde`. The first blocking validation
    /// issue is returned as a typed [`DomainError`].
    pub fn from_json(json: &str) -> Result<Self, DomainError> {
        let topology: Self = serde_json::from_str(json).map_err(|error| {
            DomainError::validation(
                "invalid_json",
                "",
                format!("topology is not valid v1 JSON: {error}"),
            )
        })?;
        let report = topology.validate();
        if let Some(error) = report.to_error() {
            return Err(error);
        }
        Ok(topology)
    }

    /// Validates all fields and references.
    pub fn validate(&self) -> ValidationReport {
        validate::validate(self)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::error::ValidationReport;
    use serde_json::{json, Value};

    fn minimal() -> Value {
        json!({
            "schema_version": 1,
            "id": "top_test",
            "name": "Test topology",
            "zones": [
                {
                    "id": "zone_public",
                    "name": "Public",
                    "kind": "public",
                    "parent_id": null,
                    "network": {
                        "default_ingress": "deny",
                        "rules": [
                            { "action": "allow", "protocol": "tcp", "port": 443, "source": "internet" }
                        ]
                    }
                },
                {
                    "id": "zone_private",
                    "name": "Private",
                    "kind": "private",
                    "parent_id": null,
                    "network": {
                        "default_ingress": "deny",
                        "rules": [
                            { "action": "allow", "protocol": "tcp", "port": 8080, "source": "zone_public" }
                        ]
                    }
                }
            ],
            "nodes": [
                {
                    "id": "node_app",
                    "name": "app-1",
                    "zone_id": "zone_private",
                    "failure_domain": "fd_a",
                    "capacity": { "cpu": 4.0, "memory_mb": 8192 }
                }
            ],
            "services": [
                {
                    "id": "svc_api",
                    "name": "api",
                    "runtime": "node-22",
                    "replicas": 1,
                    "placement": {
                        "zone_ids": ["zone_private"],
                        "node_selector": { "failure_domain": "any" }
                    },
                    "resources": { "cpu": 0.5, "memory_mb": 256 },
                    "ports": [
                        { "name": "http", "port": 8080, "protocol": "http" }
                    ],
                    "health": { "path": "/health", "interval_ms": 5000, "timeout_ms": 1000 },
                    "restart_policy": "on-failure"
                }
            ],
            "components": [
                {
                    "type": "dns",
                    "id": "cmp_dns",
                    "name": "dns",
                    "placement": { "zone_id": "zone_public" },
                    "config": {
                        "zone": "test.koncet.local",
                        "records": [
                            { "name": "api", "type": "A", "ttl_s": 30, "target_ref": "cmp_lb" }
                        ],
                        "resolver_cache": { "enabled": true, "max_ttl_s": 300 }
                    }
                },
                {
                    "type": "load_balancer",
                    "id": "cmp_lb",
                    "name": "lb",
                    "placement": { "zone_id": "zone_public" },
                    "config": {
                        "listeners": [
                            { "port": 443, "protocol": "https", "certificate_id": "cert_main" }
                        ],
                        "routes": [
                            {
                                "host": "api.test.koncet.local",
                                "path": "/",
                                "upstream_ref": "svc_api",
                                "upstream_port": 8080,
                                "timeout_ms": 2000,
                                "retries": 2
                            }
                        ],
                        "health_check": {
                            "path": "/health",
                            "interval_ms": 5000,
                            "timeout_ms": 1000
                        }
                    }
                }
            ],
            "certificates": [
                {
                    "id": "cert_main",
                    "common_name": "api.test.koncet.local",
                    "sans": [],
                    "issued_at_s": 0,
                    "expires_at_s": 3600,
                    "trusted": true
                }
            ],
            "edges": [
                { "id": "e_lb_api", "kind": "request", "from": "cmp_lb", "to": "svc_api", "port": 8080 }
            ]
        })
    }

    fn parse(value: &Value) -> Result<Topology, DomainError> {
        Topology::from_json(&value.to_string())
    }

    fn report_for(value: &Value) -> ValidationReport {
        let topology: Topology =
            serde_json::from_value(value.clone()).expect("fixture must parse as v1");
        topology.validate()
    }

    fn has_error(report: &ValidationReport, code: &str) -> bool {
        report.errors().any(|issue| issue.code == code)
    }

    #[test]
    fn minimal_topology_is_valid() {
        let topology = parse(&minimal()).unwrap();
        let report = topology.validate();
        assert!(report.is_valid(), "unexpected issues: {report:?}");
        assert!(topology.canonical_json().ends_with('\n'));
        assert_eq!(topology.semantic_hash().len(), 64);
    }

    #[test]
    fn rejects_duplicate_ids() {
        let mut value = minimal();
        value["zones"][1]["id"] = json!("zone_public");
        let report = report_for(&value);
        assert!(has_error(&report, "duplicate_id"), "{report:?}");
    }

    #[test]
    fn rejects_missing_reference() {
        let mut value = minimal();
        value["services"][0]["placement"]["zone_ids"][0] = json!("zone_missing");
        let report = report_for(&value);
        assert!(has_error(&report, "missing_reference"), "{report:?}");
    }

    #[test]
    fn rejects_zone_cycle() {
        let mut value = minimal();
        value["zones"][0]["parent_id"] = json!("zone_private");
        value["zones"][1]["parent_id"] = json!("zone_public");
        let report = report_for(&value);
        assert!(has_error(&report, "zone_cycle"), "{report:?}");
    }

    #[test]
    fn semantic_hash_ignores_layout_and_entity_order() {
        let mut first = minimal();
        first["layout"] = json!({
            "zones": {
                "zone_public": { "x": 0.0, "y": 0.0, "w": 100.0, "h": 100.0 }
            },
            "items": {}
        });

        let mut second = minimal();
        second["zones"].as_array_mut().unwrap().reverse();
        second["nodes"].as_array_mut().unwrap().reverse();
        second["services"].as_array_mut().unwrap().reverse();
        second["components"].as_array_mut().unwrap().reverse();
        second["certificates"].as_array_mut().unwrap().reverse();
        second["edges"].as_array_mut().unwrap().reverse();
        second["layout"] = json!({
            "zones": {
                "zone_public": { "x": 900.0, "y": 400.0, "w": 50.0, "h": 50.0 }
            },
            "items": {
                "svc_api": { "x": 10.0, "y": 20.0 }
            }
        });

        let first = parse(&first).unwrap();
        let second = parse(&second).unwrap();
        assert_eq!(first.semantic_hash(), second.semantic_hash());
        assert_ne!(first.canonical_json(), second.canonical_json());
    }

    #[test]
    fn semantic_hash_respects_rule_order() {
        let mut first = minimal();
        first["zones"][0]["network"]["rules"]
            .as_array_mut()
            .unwrap()
            .push(json!({ "action": "deny", "protocol": "tcp", "port": 80, "source": "any" }));

        let mut second = first.clone();
        second["zones"][0]["network"]["rules"]
            .as_array_mut()
            .unwrap()
            .reverse();

        let first = parse(&first).unwrap();
        let second = parse(&second).unwrap();
        assert_ne!(first.semantic_hash(), second.semantic_hash());
    }

    #[test]
    fn canonical_json_sorts_entities() {
        let mut value = minimal();
        value["components"].as_array_mut().unwrap().reverse();
        let topology = parse(&value).unwrap();
        let canonical = topology.canonical_json();
        let dns = canonical.find("\"id\": \"cmp_dns\"").unwrap();
        let lb = canonical.find("\"id\": \"cmp_lb\"").unwrap();
        assert!(dns < lb, "components are not sorted by id");
    }

    #[test]
    fn rejects_topology_without_entry_point() {
        let mut value = minimal();
        value["components"]
            .as_array_mut()
            .unwrap()
            .retain(|component| {
                component.get("type").and_then(Value::as_str) != Some("load_balancer")
            });
        value["services"][0]["placement"]["zone_ids"] = json!(["zone_private"]);
        value["certificates"] = json!([]);
        value["edges"] = json!([]);
        let report = report_for(&value);
        assert!(has_error(&report, "no_entry_point"), "{report:?}");
    }

    #[test]
    fn rejects_explicit_port_conflict() {
        let mut value = minimal();
        value["services"][0]["placement"]["node_selector"]["node_id"] = json!("node_app");
        let mut second = value["services"][0].clone();
        second["id"] = json!("svc_api_two");
        second["name"] = json!("api-two");
        value["services"].as_array_mut().unwrap().push(second);
        let report = report_for(&value);
        assert!(has_error(&report, "port_conflict"), "{report:?}");
    }

    #[test]
    fn rejects_invalid_dns_record() {
        let mut value = minimal();
        value["components"][0]["config"]["records"][0]["type"] = json!("CNAME");
        value["components"][0]["config"]["records"][0]["value"] = json!("api");
        let report = report_for(&value);
        assert!(has_error(&report, "incompatible"), "{report:?}");
    }

    #[test]
    fn rejects_unknown_fields() {
        let mut value = minimal();
        value["unexpected"] = json!(true);
        let error = parse(&value).unwrap_err();
        assert_eq!(error.code(), "invalid_json");
    }

    #[test]
    fn rejects_limit_exceeded() {
        let mut value = minimal();
        value["limits"] = json!({ "max_services": 1 });
        let mut second = value["services"][0].clone();
        second["id"] = json!("svc_api_two");
        second["name"] = json!("api-two");
        value["services"].as_array_mut().unwrap().push(second);
        let report = report_for(&value);
        assert!(has_error(&report, "limit_exceeded"), "{report:?}");
    }
}
