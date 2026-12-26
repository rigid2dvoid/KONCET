//! Pure validation for topology v1 documents.
//!
//! Validation is shared by the editor, import, and run start. Errors block a
//! run; warnings describe surprising but valid choices. Paths are JSON
//! Pointers so the UI can link a finding to a node or field.

use std::collections::{BTreeMap, BTreeSet};

use serde_json::Value;

use crate::error::ValidationReport;

use super::model::*;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum EntityKind {
    Zone,
    Node,
    Service,
    Component,
    Certificate,
    Edge,
}

impl EntityKind {
    const fn label(self) -> &'static str {
        match self {
            Self::Zone => "zone",
            Self::Node => "node",
            Self::Service => "service",
            Self::Component => "component",
            Self::Certificate => "certificate",
            Self::Edge => "edge",
        }
    }
}

struct Index<'a> {
    ids: BTreeMap<&'a str, EntityKind>,
    zones: BTreeMap<&'a str, &'a Zone>,
    nodes: BTreeMap<&'a str, &'a Node>,
    services: BTreeMap<&'a str, &'a Service>,
    components: BTreeMap<&'a str, &'a Component>,
    certificates: BTreeMap<&'a str, &'a Certificate>,
}

impl<'a> Index<'a> {
    fn build(topology: &'a Topology, report: &mut ValidationReport) -> Self {
        let mut index = Self {
            ids: BTreeMap::new(),
            zones: BTreeMap::new(),
            nodes: BTreeMap::new(),
            services: BTreeMap::new(),
            components: BTreeMap::new(),
            certificates: BTreeMap::new(),
        };

        for (position, zone) in topology.zones.iter().enumerate() {
            let base = format!("/zones/{position}");
            validate_id(&zone.id, "zone_", &format!("{base}/id"), report);
            validate_name(&zone.name, &format!("{base}/name"), "zone name", report);
            index.register(&zone.id, EntityKind::Zone, &format!("{base}/id"), report);
            index.zones.entry(zone.id.as_str()).or_insert(zone);
        }

        for (position, node) in topology.nodes.iter().enumerate() {
            let base = format!("/nodes/{position}");
            validate_id(&node.id, "node_", &format!("{base}/id"), report);
            validate_name(&node.name, &format!("{base}/name"), "node name", report);
            index.register(&node.id, EntityKind::Node, &format!("{base}/id"), report);
            index.nodes.entry(node.id.as_str()).or_insert(node);
        }

        for (position, service) in topology.services.iter().enumerate() {
            let base = format!("/services/{position}");
            validate_id(&service.id, "svc_", &format!("{base}/id"), report);
            validate_name(
                &service.name,
                &format!("{base}/name"),
                "service name",
                report,
            );
            index.register(
                &service.id,
                EntityKind::Service,
                &format!("{base}/id"),
                report,
            );
            index.services.entry(service.id.as_str()).or_insert(service);
        }

        for (position, component) in topology.components.iter().enumerate() {
            let base = format!("/components/{position}");
            validate_id(component.id(), "cmp_", &format!("{base}/id"), report);
            validate_name(
                component.name(),
                &format!("{base}/name"),
                "component name",
                report,
            );
            index.register(
                component.id(),
                EntityKind::Component,
                &format!("{base}/id"),
                report,
            );
            index.components.entry(component.id()).or_insert(component);
        }

        for (position, certificate) in topology.certificates.iter().enumerate() {
            let base = format!("/certificates/{position}");
            validate_id(&certificate.id, "cert_", &format!("{base}/id"), report);
            index.register(
                &certificate.id,
                EntityKind::Certificate,
                &format!("{base}/id"),
                report,
            );
            index
                .certificates
                .entry(certificate.id.as_str())
                .or_insert(certificate);
        }

        for (position, edge) in topology.edges.iter().enumerate() {
            let base = format!("/edges/{position}");
            validate_id(&edge.id, "e_", &format!("{base}/id"), report);
            index.register(&edge.id, EntityKind::Edge, &format!("{base}/id"), report);
        }

        index
    }

    fn register(
        &mut self,
        id: &'a str,
        kind: EntityKind,
        path: &str,
        report: &mut ValidationReport,
    ) {
        if let Some(existing) = self.ids.get(id) {
            report.error(
                "duplicate_id",
                path,
                format!("id `{id}` is already used by a {}", existing.label()),
            );
        } else {
            self.ids.insert(id, kind);
        }
    }

    fn expect(&self, id: &str, kind: EntityKind, path: &str, report: &mut ValidationReport) {
        match self.ids.get(id) {
            Some(actual) if *actual == kind => {}
            Some(actual) => report.error(
                "wrong_entity_kind",
                path,
                format!(
                    "expected a {}, but `{id}` is a {}",
                    kind.label(),
                    actual.label()
                ),
            ),
            None => report.error(
                "missing_reference",
                path,
                format!("`{id}` does not exist in this topology"),
            ),
        }
    }

    fn expect_any(&self, id: &str, path: &str, report: &mut ValidationReport) {
        if !self.ids.contains_key(id) {
            report.error(
                "missing_reference",
                path,
                format!("`{id}` does not exist in this topology"),
            );
        }
    }

    fn expect_component_or_service(&self, id: &str, path: &str, report: &mut ValidationReport) {
        match self.ids.get(id) {
            Some(kind) if *kind == EntityKind::Component || *kind == EntityKind::Service => {}
            Some(actual) => report.error(
                "wrong_entity_kind",
                path,
                format!(
                    "expected a component or service, but `{id}` is a {}",
                    actual.label()
                ),
            ),
            None => report.error(
                "missing_reference",
                path,
                format!("`{id}` does not exist in this topology"),
            ),
        }
    }
}

/// Validates a parsed topology document.
pub(super) fn validate(topology: &Topology) -> ValidationReport {
    let mut report = ValidationReport::new();

    if topology.schema_version != TOPOLOGY_SCHEMA_VERSION {
        report.error(
            "unsupported_schema_version",
            "/schema_version",
            format!("schema_version must be exactly {TOPOLOGY_SCHEMA_VERSION}"),
        );
    }

    validate_id(&topology.id, "top_", "/id", &mut report);
    validate_name(&topology.name, "/name", "topology name", &mut report);
    if topology.description.chars().count() > 280 {
        report.error(
            "too_long",
            "/description",
            "description must be at most 280 characters",
        );
    }
    validate_limits(&topology.limits, &mut report);

    let index = Index::build(topology, &mut report);
    validate_counts(topology, &mut report);
    validate_service_names(topology, &mut report);
    validate_component_names(topology, &mut report);

    for (position, zone) in topology.zones.iter().enumerate() {
        validate_zone(zone, position, topology, &index, &mut report);
    }
    for (position, node) in topology.nodes.iter().enumerate() {
        validate_node(node, position, &index, &mut report);
    }
    for (position, service) in topology.services.iter().enumerate() {
        validate_service(service, position, &index, &mut report);
    }
    validate_explicit_port_conflicts(topology, &mut report);
    for (position, component) in topology.components.iter().enumerate() {
        validate_component(component, position, &index, &mut report);
    }
    validate_database_replicas(topology, &index, &mut report);
    for (position, certificate) in topology.certificates.iter().enumerate() {
        validate_certificate(certificate, position, &mut report);
    }
    validate_edge_duplicates(topology, &mut report);
    for (position, edge) in topology.edges.iter().enumerate() {
        validate_edge(edge, position, &index, &mut report);
    }
    validate_layout(topology, &index, &mut report);
    validate_entry_point(topology, &index, &mut report);
    validate_external_references(topology, &mut report);

    report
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

fn validate_name(name: &str, path: &str, what: &str, report: &mut ValidationReport) {
    let trimmed = name.trim();
    if trimmed.is_empty() {
        report.error("required", path, format!("{what} is required"));
    } else if trimmed.chars().count() > 80 {
        report.error(
            "too_long",
            path,
            format!("{what} must be at most 80 characters"),
        );
    }
}

fn validate_limits(limits: &Limits, report: &mut ValidationReport) {
    let values = [
        ("max_services", limits.max_services),
        ("max_zones", limits.max_zones),
        ("max_nodes", limits.max_nodes),
        ("max_edges", limits.max_edges),
        ("max_rules_per_zone", limits.max_rules_per_zone),
    ];
    for (field, value) in values {
        if value == 0 {
            report.error(
                "out_of_range",
                format!("/limits/{field}"),
                format!("{field} must be greater than zero"),
            );
        }
    }
}

fn validate_counts(topology: &Topology, report: &mut ValidationReport) {
    let limits = topology.limits;
    if topology.zones.len() > limits.max_zones as usize {
        report.error(
            "limit_exceeded",
            "/zones",
            format!(
                "{} zones exceed the limit of {}",
                topology.zones.len(),
                limits.max_zones
            ),
        );
    }
    if topology.nodes.len() > limits.max_nodes as usize {
        report.error(
            "limit_exceeded",
            "/nodes",
            format!(
                "{} nodes exceed the limit of {}",
                topology.nodes.len(),
                limits.max_nodes
            ),
        );
    }
    if topology.services.len() > limits.max_services as usize {
        report.error(
            "limit_exceeded",
            "/services",
            format!(
                "{} services exceed the limit of {}",
                topology.services.len(),
                limits.max_services
            ),
        );
    }
    if topology.edges.len() > limits.max_edges as usize {
        report.error(
            "limit_exceeded",
            "/edges",
            format!(
                "{} edges exceed the limit of {}",
                topology.edges.len(),
                limits.max_edges
            ),
        );
    }
}

fn validate_service_names(topology: &Topology, report: &mut ValidationReport) {
    let mut names = BTreeSet::new();
    for (position, service) in topology.services.iter().enumerate() {
        if !names.insert(service.name.as_str()) {
            report.error(
                "duplicate",
                format!("/services/{position}/name"),
                format!("service name `{}` is already used", service.name),
            );
        }
    }
}

fn validate_component_names(topology: &Topology, report: &mut ValidationReport) {
    let mut names = BTreeSet::new();
    for (position, component) in topology.components.iter().enumerate() {
        if !names.insert(component.name()) {
            report.warning(
                "duplicate",
                format!("/components/{position}/name"),
                format!("component name `{}` is already used", component.name()),
            );
        }
    }
}

fn validate_zone(
    zone: &Zone,
    position: usize,
    topology: &Topology,
    index: &Index<'_>,
    report: &mut ValidationReport,
) {
    let base = format!("/zones/{position}");
    if let Some(parent) = &zone.parent_id {
        index.expect(
            parent,
            EntityKind::Zone,
            &format!("{base}/parent_id"),
            report,
        );
        if parent == &zone.id {
            report.error(
                "invalid_reference",
                format!("{base}/parent_id"),
                "a zone cannot be its own parent",
            );
        }
        let mut seen = BTreeSet::new();
        let mut current = zone.parent_id.as_deref();
        while let Some(id) = current {
            if !seen.insert(id) {
                report.error(
                    "zone_cycle",
                    format!("{base}/parent_id"),
                    "the zone hierarchy contains a cycle",
                );
                break;
            }
            current = index
                .zones
                .get(id)
                .and_then(|parent| parent.parent_id.as_deref());
        }
    }

    if zone.network.rules.len() > topology.limits.max_rules_per_zone as usize {
        report.error(
            "limit_exceeded",
            format!("{base}/network/rules"),
            format!(
                "{} rules exceed the zone limit of {}",
                zone.network.rules.len(),
                topology.limits.max_rules_per_zone
            ),
        );
    }
    validate_network_rules(
        &zone.network.rules,
        &format!("{base}/network/rules"),
        index,
        report,
    );
}

fn validate_network_rules(
    rules: &[NetworkRule],
    base: &str,
    index: &Index<'_>,
    report: &mut ValidationReport,
) {
    for (position, rule) in rules.iter().enumerate() {
        let path = format!("{base}/{position}");
        if let Some(port) = rule.port {
            if port == 0 {
                report.error(
                    "out_of_range",
                    format!("{path}/port"),
                    "port must be between 1 and 65535",
                );
            }
        }
        let needs_port = !matches!(rule.protocol, NetworkProtocol::Any);
        if needs_port && rule.port.is_none() {
            report.error(
                "required",
                format!("{path}/port"),
                "port is required for this protocol",
            );
        }
        if !needs_port && rule.port.is_some() {
            report.error(
                "incompatible",
                format!("{path}/port"),
                "port must be omitted for protocol `any`",
            );
        }

        match rule.source.as_str() {
            "internet" | "any" => {}
            source
                if index.zones.contains_key(source)
                    || index.components.contains_key(source)
                    || index.services.contains_key(source) => {}
            _ => report.error(
                "missing_reference",
                format!("{path}/source"),
                format!(
                    "source `{}` must be `internet`, `any`, a zone, a component, or a service",
                    rule.source
                ),
            ),
        }
        if contains_external_reference(&rule.source) {
            report.error(
                "external_reference",
                format!("{path}/source"),
                "external URLs are not allowed in a topology",
            );
        }
    }
}

fn validate_node(node: &Node, position: usize, index: &Index<'_>, report: &mut ValidationReport) {
    let base = format!("/nodes/{position}");
    index.expect(
        &node.zone_id,
        EntityKind::Zone,
        &format!("{base}/zone_id"),
        report,
    );
    if node.failure_domain.trim().is_empty() {
        report.error(
            "required",
            format!("{base}/failure_domain"),
            "failure_domain is required",
        );
    }
    validate_resources(&node.capacity, &format!("{base}/capacity"), report);
}

fn validate_resources(resources: &Resources, base: &str, report: &mut ValidationReport) {
    if !resources.cpu.is_finite() || resources.cpu <= 0.0 {
        report.error(
            "out_of_range",
            format!("{base}/cpu"),
            "cpu must be a positive finite number",
        );
    }
    if resources.memory_mb == 0 {
        report.error(
            "out_of_range",
            format!("{base}/memory_mb"),
            "memory_mb must be greater than zero",
        );
    }
}

fn validate_service(
    service: &Service,
    position: usize,
    index: &Index<'_>,
    report: &mut ValidationReport,
) {
    let base = format!("/services/{position}");
    if service.runtime.trim().is_empty() {
        report.error("required", format!("{base}/runtime"), "runtime is required");
    }
    if !(1..=50).contains(&service.replicas) {
        report.error(
            "out_of_range",
            format!("{base}/replicas"),
            "replicas must be between 1 and 50",
        );
    }

    if service.placement.zone_ids.is_empty() {
        report.error(
            "required",
            format!("{base}/placement/zone_ids"),
            "at least one placement zone is required",
        );
    }
    let mut zones = BTreeSet::new();
    for (zone_position, zone_id) in service.placement.zone_ids.iter().enumerate() {
        index.expect(
            zone_id,
            EntityKind::Zone,
            &format!("{base}/placement/zone_ids/{zone_position}"),
            report,
        );
        if !zones.insert(zone_id.as_str()) {
            report.error(
                "duplicate",
                format!("{base}/placement/zone_ids/{zone_position}"),
                format!("zone `{zone_id}` is listed more than once"),
            );
        }
    }

    if let Some(node_id) = &service.placement.node_selector.node_id {
        index.expect(
            node_id,
            EntityKind::Node,
            &format!("{base}/placement/node_selector/node_id"),
            report,
        );
        if let Some(node) = index.nodes.get(node_id.as_str()) {
            if !zones.contains(node.zone_id.as_str()) {
                report.error(
                    "invalid_placement",
                    format!("{base}/placement/node_selector/node_id"),
                    format!(
                        "node `{node_id}` is in zone `{}`, which is not in the service placement",
                        node.zone_id
                    ),
                );
            }
        }
    }

    let failure_domain = &service.placement.node_selector.failure_domain;
    if failure_domain.trim().is_empty() {
        report.error(
            "required",
            format!("{base}/placement/node_selector/failure_domain"),
            "failure_domain must be `any` or a specific value",
        );
    } else if failure_domain.as_str() != "any"
        && !index.nodes.values().any(|node| {
            zones.contains(node.zone_id.as_str()) && node.failure_domain == *failure_domain
        })
    {
        report.warning(
            "no_matching_node",
            format!("{base}/placement/node_selector/failure_domain"),
            format!("no node in the selected zones has failure domain `{failure_domain}`"),
        );
    }

    validate_resources(&service.resources, &format!("{base}/resources"), report);
    validate_service_ports(&service.ports, &format!("{base}/ports"), report);
    validate_service_health(&service.health, &format!("{base}/health"), report);
    if matches!(service.rate_limit_rps, Some(0)) {
        report.error(
            "out_of_range",
            format!("{base}/rate_limit_rps"),
            "rate_limit_rps must be greater than zero",
        );
    }

    if let Some(source) = &service.source {
        let source_base = format!("{base}/source");
        if source.template.trim().is_empty() {
            report.error(
                "required",
                format!("{source_base}/template"),
                "template is required",
            );
        }
        let entrypoint = source.entrypoint.trim();
        if entrypoint.is_empty() {
            report.error(
                "required",
                format!("{source_base}/entrypoint"),
                "entrypoint is required",
            );
        } else if entrypoint.starts_with('/') || entrypoint.contains("..") {
            report.error(
                "invalid_format",
                format!("{source_base}/entrypoint"),
                "entrypoint must be a relative path without `..`",
            );
        }
        if contains_external_reference(entrypoint) {
            report.error(
                "external_reference",
                format!("{source_base}/entrypoint"),
                "external URLs are not allowed in a topology",
            );
        }
    }
}

fn validate_service_ports(ports: &[ServicePort], base: &str, report: &mut ValidationReport) {
    let mut names = BTreeSet::new();
    let mut numbers = BTreeSet::new();
    for (position, port) in ports.iter().enumerate() {
        let path = format!("{base}/{position}");
        if port.name.trim().is_empty() {
            report.error("required", format!("{path}/name"), "port name is required");
        } else if !names.insert(port.name.as_str()) {
            report.error(
                "duplicate",
                format!("{path}/name"),
                format!("port name `{}` is already used", port.name),
            );
        }
        if port.port == 0 {
            report.error(
                "out_of_range",
                format!("{path}/port"),
                "port must be between 1 and 65535",
            );
        } else if !numbers.insert(port.port) {
            report.error(
                "duplicate",
                format!("{path}/port"),
                format!("port {} is already exposed by this service", port.port),
            );
        }
    }
}

fn validate_service_health(health: &ServiceHealthCheck, base: &str, report: &mut ValidationReport) {
    if !health.path.starts_with('/') {
        report.error(
            "invalid_format",
            format!("{base}/path"),
            "health path must start with `/`",
        );
    }
    validate_health_timing(health.interval_ms, health.timeout_ms, base, report);
}

fn validate_health_timing(
    interval_ms: u32,
    timeout_ms: u32,
    base: &str,
    report: &mut ValidationReport,
) {
    if interval_ms == 0 {
        report.error(
            "out_of_range",
            format!("{base}/interval_ms"),
            "interval_ms must be greater than zero",
        );
    }
    if timeout_ms == 0 {
        report.error(
            "out_of_range",
            format!("{base}/timeout_ms"),
            "timeout_ms must be greater than zero",
        );
    } else if interval_ms > 0 && timeout_ms > interval_ms {
        report.warning(
            "timeout_longer_than_interval",
            format!("{base}/timeout_ms"),
            "timeout_ms is longer than the check interval",
        );
    }
}

fn validate_explicit_port_conflicts(topology: &Topology, report: &mut ValidationReport) {
    let mut used: BTreeMap<(&str, u16), &str> = BTreeMap::new();
    for (service_position, service) in topology.services.iter().enumerate() {
        if let Some(node_id) = service.placement.node_selector.node_id.as_deref() {
            for (port_position, port) in service.ports.iter().enumerate() {
                if port.port == 0 {
                    continue;
                }
                if let Some(existing) = used.insert((node_id, port.port), service.id.as_str()) {
                    if existing != service.id.as_str() {
                        report.error(
                            "port_conflict",
                            format!("/services/{service_position}/ports/{port_position}/port"),
                            format!(
                                "port {} on node `{node_id}` is already used by service `{existing}`",
                                port.port
                            ),
                        );
                    }
                }
            }
        }
    }
}

fn validate_component(
    component: &Component,
    position: usize,
    index: &Index<'_>,
    report: &mut ValidationReport,
) {
    let base = format!("/components/{position}");
    let placement = component.placement();
    index.expect(
        &placement.zone_id,
        EntityKind::Zone,
        &format!("{base}/placement/zone_id"),
        report,
    );
    if let Some(node_id) = &placement.node_id {
        index.expect(
            node_id,
            EntityKind::Node,
            &format!("{base}/placement/node_id"),
            report,
        );
        if let Some(node) = index.nodes.get(node_id.as_str()) {
            if node.zone_id != placement.zone_id {
                report.error(
                    "invalid_placement",
                    format!("{base}/placement/node_id"),
                    format!(
                        "node `{node_id}` is in zone `{}`, not `{}`",
                        node.zone_id, placement.zone_id
                    ),
                );
            }
        }
    }

    match component {
        Component::Dns { config, .. } => validate_dns(config, &base, index, report),
        Component::LoadBalancer { config, .. } => validate_lb(config, &base, index, report),
        Component::Cache { config, .. } => validate_cache(config, &base, report),
        Component::Database { config, .. } => validate_database(config, &base, report),
        Component::Queue { config, .. } => validate_queue(config, &base, report),
        Component::ObjectStorage { config, .. } => validate_object_storage(config, &base, report),
        Component::Observability { config, .. } => validate_observability(config, &base, report),
        Component::Firewall { config, .. } => validate_firewall(config, &base, index, report),
    }
}

fn validate_dns(config: &DnsConfig, base: &str, index: &Index<'_>, report: &mut ValidationReport) {
    if !has_simulated_suffix(&config.zone) {
        report.error(
            "invalid_hostname",
            format!("{base}/config/zone"),
            "DNS zone must end with `.koncet.local`",
        );
    }
    if config.resolver_cache.max_ttl_s > 86_400 {
        report.error(
            "out_of_range",
            format!("{base}/config/resolver_cache/max_ttl_s"),
            "max_ttl_s must be at most 86400",
        );
    }

    let mut seen = BTreeSet::new();
    for (position, record) in config.records.iter().enumerate() {
        let path = format!("{base}/config/records/{position}");
        if record.name.trim().is_empty() {
            report.error(
                "required",
                format!("{path}/name"),
                "record name is required",
            );
        } else if record.name.chars().any(char::is_whitespace) {
            report.error(
                "invalid_format",
                format!("{path}/name"),
                "record name must not contain whitespace",
            );
        }
        if contains_external_reference(&record.name) {
            report.error(
                "external_reference",
                format!("{path}/name"),
                "external URLs are not allowed in a DNS record",
            );
        }
        if record.ttl_s > 86_400 {
            report.error(
                "out_of_range",
                format!("{path}/ttl_s"),
                "ttl_s must be at most 86400",
            );
        }
        if !seen.insert((record.name.as_str(), record.kind)) {
            report.warning(
                "duplicate",
                format!("{path}/name"),
                "the same record name and type appears more than once",
            );
        }

        match record.kind {
            DnsRecordKind::A | DnsRecordKind::Aaaa => {
                if record.target_ref.is_none() {
                    report.error(
                        "required",
                        format!("{path}/target_ref"),
                        "A and AAAA records require target_ref",
                    );
                }
                if record.value.is_some() {
                    report.error(
                        "incompatible",
                        format!("{path}/value"),
                        "A and AAAA records must not set value",
                    );
                }
                if let Some(target) = &record.target_ref {
                    index.expect_component_or_service(
                        target,
                        &format!("{path}/target_ref"),
                        report,
                    );
                }
            }
            DnsRecordKind::Cname => {
                if record.value.as_deref().unwrap_or("").trim().is_empty() {
                    report.error(
                        "required",
                        format!("{path}/value"),
                        "CNAME records require a non-empty value",
                    );
                }
                if record.target_ref.is_some() {
                    report.error(
                        "incompatible",
                        format!("{path}/target_ref"),
                        "CNAME records must not set target_ref",
                    );
                }
                if let Some(value) = &record.value {
                    if contains_external_reference(value) {
                        report.error(
                            "external_reference",
                            format!("{path}/value"),
                            "external URLs are not allowed in a DNS record",
                        );
                    }
                }
            }
        }
    }
}

fn validate_lb(
    config: &LoadBalancerConfig,
    base: &str,
    index: &Index<'_>,
    report: &mut ValidationReport,
) {
    if config.listeners.is_empty() {
        report.warning(
            "empty_listener",
            format!("{base}/config/listeners"),
            "a load balancer without listeners cannot serve traffic",
        );
    }
    let mut ports = BTreeSet::new();
    for (position, listener) in config.listeners.iter().enumerate() {
        let path = format!("{base}/config/listeners/{position}");
        if listener.port == 0 {
            report.error(
                "out_of_range",
                format!("{path}/port"),
                "port must be between 1 and 65535",
            );
        } else if !ports.insert(listener.port) {
            report.error(
                "duplicate",
                format!("{path}/port"),
                format!("listener port {} is already used", listener.port),
            );
        }
        if let Some(certificate_id) = &listener.certificate_id {
            index.expect(
                certificate_id,
                EntityKind::Certificate,
                &format!("{path}/certificate_id"),
                report,
            );
        }
        if matches!(listener.protocol, ListenerProtocol::Https) && listener.certificate_id.is_none()
        {
            report.error(
                "required",
                format!("{path}/certificate_id"),
                "an HTTPS listener requires a certificate",
            );
        }
    }

    if config.routes.is_empty() {
        report.warning(
            "empty_route",
            format!("{base}/config/routes"),
            "a load balancer without routes cannot reach a service",
        );
    }
    let mut routes = BTreeSet::new();
    for (position, route) in config.routes.iter().enumerate() {
        let path = format!("{base}/config/routes/{position}");
        if !has_simulated_suffix(&route.host) {
            report.error(
                "invalid_hostname",
                format!("{path}/host"),
                "route host must end with `.koncet.local`",
            );
        }
        if !route.path.starts_with('/') {
            report.error(
                "invalid_format",
                format!("{path}/path"),
                "route path must start with `/`",
            );
        }
        if route.timeout_ms == 0 {
            report.error(
                "out_of_range",
                format!("{path}/timeout_ms"),
                "timeout_ms must be greater than zero",
            );
        }
        if route.retries > 10 {
            report.error(
                "out_of_range",
                format!("{path}/retries"),
                "retries must be at most 10",
            );
        }
        if route.upstream_port == 0 {
            report.error(
                "out_of_range",
                format!("{path}/upstream_port"),
                "upstream_port must be between 1 and 65535",
            );
        }
        index.expect(
            &route.upstream_ref,
            EntityKind::Service,
            &format!("{path}/upstream_ref"),
            report,
        );
        if let Some(service) = index.services.get(route.upstream_ref.as_str()) {
            if service.ports.is_empty() {
                report.error(
                    "missing_port",
                    format!("{path}/upstream_ref"),
                    format!(
                        "service `{}` has no exposed ports and cannot be a route upstream",
                        service.id
                    ),
                );
            } else if !service
                .ports
                .iter()
                .any(|port| port.port == route.upstream_port)
            {
                report.error(
                    "missing_port",
                    format!("{path}/upstream_port"),
                    format!(
                        "service `{}` does not expose port {}",
                        service.id, route.upstream_port
                    ),
                );
            }
        }
        if !routes.insert((route.host.as_str(), route.path.as_str())) {
            report.warning(
                "duplicate",
                path.to_string(),
                "the same host and path match more than one route",
            );
        }
    }

    validate_lb_health(
        &config.health_check,
        &format!("{base}/config/health_check"),
        report,
    );
}

fn validate_lb_health(health: &LbHealthCheck, base: &str, report: &mut ValidationReport) {
    if !health.path.starts_with('/') {
        report.error(
            "invalid_format",
            format!("{base}/path"),
            "health path must start with `/`",
        );
    }
    validate_health_timing(health.interval_ms, health.timeout_ms, base, report);
    if health.healthy_threshold == 0 {
        report.error(
            "out_of_range",
            format!("{base}/healthy_threshold"),
            "healthy_threshold must be greater than zero",
        );
    }
    if health.unhealthy_threshold == 0 {
        report.error(
            "out_of_range",
            format!("{base}/unhealthy_threshold"),
            "unhealthy_threshold must be greater than zero",
        );
    }
}

fn validate_cache(config: &CacheConfig, base: &str, report: &mut ValidationReport) {
    if config.engine.trim().is_empty() {
        report.error(
            "required",
            format!("{base}/config/engine"),
            "cache engine is required",
        );
    }
    if config.capacity_mb == 0 {
        report.error(
            "out_of_range",
            format!("{base}/config/capacity_mb"),
            "capacity_mb must be greater than zero",
        );
    }
    if config.default_ttl_s > 86_400 {
        report.error(
            "out_of_range",
            format!("{base}/config/default_ttl_s"),
            "default_ttl_s must be at most 86400",
        );
    }
}

fn validate_database(config: &DatabaseConfig, base: &str, report: &mut ValidationReport) {
    if config.engine.trim().is_empty() {
        report.error(
            "required",
            format!("{base}/config/engine"),
            "database engine is required",
        );
    }
    if config.storage_gb == 0 {
        report.error(
            "out_of_range",
            format!("{base}/config/storage_gb"),
            "storage_gb must be greater than zero",
        );
    }
    if config.pool.max_connections == 0 {
        report.error(
            "out_of_range",
            format!("{base}/config/pool/max_connections"),
            "max_connections must be greater than zero",
        );
    }
    if config.pool.acquire_timeout_ms == 0 {
        report.error(
            "out_of_range",
            format!("{base}/config/pool/acquire_timeout_ms"),
            "acquire_timeout_ms must be greater than zero",
        );
    }
    if config.replica_of.is_some() && config.read_write_split {
        report.error(
            "incompatible",
            format!("{base}/config/read_write_split"),
            "a replica cannot enable read_write_split",
        );
    }
}

fn validate_database_replicas(
    topology: &Topology,
    index: &Index<'_>,
    report: &mut ValidationReport,
) {
    for (position, component) in topology.components.iter().enumerate() {
        let Component::Database { config, .. } = component else {
            continue;
        };
        let base = format!("/components/{position}/config");
        if let Some(primary_id) = &config.replica_of {
            match index.components.get(primary_id.as_str()).copied() {
                Some(Component::Database {
                    config: primary, ..
                }) => {
                    if primary.replica_of.is_some() {
                        report.error(
                            "invalid_reference",
                            format!("{base}/replica_of"),
                            "replica_of must target a primary database",
                        );
                    }
                }
                Some(_) => report.error(
                    "wrong_entity_kind",
                    format!("{base}/replica_of"),
                    "replica_of must target a database component",
                ),
                None => report.error(
                    "missing_reference",
                    format!("{base}/replica_of"),
                    format!("`{primary_id}` does not exist in this topology"),
                ),
            }
        }

        if config.read_write_split {
            let has_replica = topology.components.iter().any(|candidate| {
                matches!(
                    candidate,
                    Component::Database { config: replica, .. }
                        if replica.replica_of.as_deref() == Some(component.id())
                )
            });
            if !has_replica {
                report.error(
                    "missing_replica",
                    format!("{base}/read_write_split"),
                    "read_write_split requires at least one replica of this database",
                );
            }
        }
    }
}

fn validate_queue(config: &QueueConfig, base: &str, report: &mut ValidationReport) {
    if config.capacity == 0 {
        report.error(
            "out_of_range",
            format!("{base}/config/capacity"),
            "capacity must be greater than zero",
        );
    }
    if config.visibility_timeout_s == 0 {
        report.error(
            "out_of_range",
            format!("{base}/config/visibility_timeout_s"),
            "visibility_timeout_s must be greater than zero",
        );
    }
    if config.max_retries > 20 {
        report.error(
            "out_of_range",
            format!("{base}/config/max_retries"),
            "max_retries must be at most 20",
        );
    }
}

fn validate_object_storage(
    config: &ObjectStorageConfig,
    base: &str,
    report: &mut ValidationReport,
) {
    if config.capacity_gb == 0 {
        report.error(
            "out_of_range",
            format!("{base}/config/capacity_gb"),
            "capacity_gb must be greater than zero",
        );
    }
    if !config.bandwidth_mbps.is_finite() || config.bandwidth_mbps <= 0.0 {
        report.error(
            "out_of_range",
            format!("{base}/config/bandwidth_mbps"),
            "bandwidth_mbps must be a positive finite number",
        );
    }
    if !(0.0..=1.0).contains(&config.error_rate) {
        report.error(
            "out_of_range",
            format!("{base}/config/error_rate"),
            "error_rate must be between 0 and 1",
        );
    }
}

fn validate_observability(config: &ObservabilityConfig, base: &str, report: &mut ValidationReport) {
    if config.signals.is_empty() {
        report.error(
            "required",
            format!("{base}/config/signals"),
            "at least one signal is required",
        );
    }
    let mut signals = BTreeSet::new();
    for (position, signal) in config.signals.iter().enumerate() {
        if !signals.insert(*signal) {
            report.error(
                "duplicate",
                format!("{base}/config/signals/{position}"),
                "signal is listed more than once",
            );
        }
    }
    if config.retention_s == 0 {
        report.error(
            "out_of_range",
            format!("{base}/config/retention_s"),
            "retention_s must be greater than zero",
        );
    }
    for (position, alert) in config.alerts.iter().enumerate() {
        let path = format!("{base}/config/alerts/{position}");
        if alert.metric.trim().is_empty() {
            report.error("required", format!("{path}/metric"), "metric is required");
        }
        if !alert.threshold.is_finite() {
            report.error(
                "invalid_format",
                format!("{path}/threshold"),
                "threshold must be finite",
            );
        }
        if alert.window_s == 0 {
            report.error(
                "out_of_range",
                format!("{path}/window_s"),
                "window_s must be greater than zero",
            );
        }
    }
}

fn validate_firewall(
    config: &FirewallConfig,
    base: &str,
    index: &Index<'_>,
    report: &mut ValidationReport,
) {
    if config.applies_to.is_empty() {
        report.error(
            "required",
            format!("{base}/config/applies_to"),
            "at least one zone is required",
        );
    }
    for (position, zone_id) in config.applies_to.iter().enumerate() {
        index.expect(
            zone_id,
            EntityKind::Zone,
            &format!("{base}/config/applies_to/{position}"),
            report,
        );
    }
    validate_network_rules(
        &config.rules,
        &format!("{base}/config/rules"),
        index,
        report,
    );
}

fn validate_certificate(certificate: &Certificate, position: usize, report: &mut ValidationReport) {
    let base = format!("/certificates/{position}");
    if !has_simulated_suffix(&certificate.common_name) {
        report.error(
            "invalid_hostname",
            format!("{base}/common_name"),
            "certificate common_name must end with `.koncet.local`",
        );
    }
    for (san_position, san) in certificate.sans.iter().enumerate() {
        if !has_simulated_suffix(san) {
            report.error(
                "invalid_hostname",
                format!("{base}/sans/{san_position}"),
                "certificate SAN must end with `.koncet.local`",
            );
        }
    }
    if certificate.expires_at_s <= certificate.issued_at_s {
        report.error(
            "invalid_range",
            format!("{base}/expires_at_s"),
            "expires_at_s must be greater than issued_at_s",
        );
    }
}

fn validate_edge(edge: &Edge, position: usize, index: &Index<'_>, report: &mut ValidationReport) {
    let base = format!("/edges/{position}");
    index.expect_any(&edge.from, &format!("{base}/from"), report);
    index.expect_any(&edge.to, &format!("{base}/to"), report);
    if edge.from == edge.to {
        report.error(
            "invalid_reference",
            format!("{base}/to"),
            "an edge cannot point to itself",
        );
    }

    if matches!(edge.kind, EdgeKind::Request) {
        index.expect(&edge.to, EntityKind::Service, &format!("{base}/to"), report);
        if let Some(service) = index.services.get(edge.to.as_str()) {
            if let Some(port) = edge.port {
                if port == 0 {
                    report.error(
                        "out_of_range",
                        format!("{base}/port"),
                        "port must be between 1 and 65535",
                    );
                } else if !service
                    .ports
                    .iter()
                    .any(|service_port| service_port.port == port)
                {
                    report.error(
                        "missing_port",
                        format!("{base}/port"),
                        format!("service `{}` does not expose port {port}", service.id),
                    );
                }
            } else if service.ports.len() > 1 {
                report.error(
                    "required",
                    format!("{base}/port"),
                    "port is required when the target service exposes more than one port",
                );
            }
        }
    } else if edge.port.is_some() {
        report.warning(
            "unused_field",
            format!("{base}/port"),
            "port is ignored for dependency edges",
        );
    }
}

fn validate_edge_duplicates(topology: &Topology, report: &mut ValidationReport) {
    let mut seen = BTreeSet::new();
    for (position, edge) in topology.edges.iter().enumerate() {
        if !seen.insert((edge.from.as_str(), edge.to.as_str(), edge.kind)) {
            report.warning(
                "duplicate",
                format!("/edges/{position}"),
                "the same edge appears more than once",
            );
        }
    }
}

fn validate_layout(topology: &Topology, index: &Index<'_>, report: &mut ValidationReport) {
    for (zone_id, layout) in &topology.layout.zones {
        if !index.zones.contains_key(zone_id.as_str()) {
            report.error(
                "missing_reference",
                format!("/layout/zones/{zone_id}"),
                format!("layout references unknown zone `{zone_id}`"),
            );
        }
        if !layout.x.is_finite()
            || !layout.y.is_finite()
            || !layout.w.is_finite()
            || !layout.h.is_finite()
        {
            report.error(
                "invalid_format",
                format!("/layout/zones/{zone_id}"),
                "layout coordinates must be finite",
            );
        }
        if layout.w <= 0.0 || layout.h <= 0.0 {
            report.error(
                "out_of_range",
                format!("/layout/zones/{zone_id}"),
                "zone width and height must be greater than zero",
            );
        }
    }
    for (item_id, layout) in &topology.layout.items {
        if !index.ids.contains_key(item_id.as_str()) {
            report.error(
                "missing_reference",
                format!("/layout/items/{item_id}"),
                format!("layout references unknown entity `{item_id}`"),
            );
        } else if index.zones.contains_key(item_id.as_str()) {
            report.warning(
                "unexpected_entity",
                format!("/layout/items/{item_id}"),
                "zones should use layout.zones, not layout.items",
            );
        }
        if !layout.x.is_finite() || !layout.y.is_finite() {
            report.error(
                "invalid_format",
                format!("/layout/items/{item_id}"),
                "layout coordinates must be finite",
            );
        }
    }
}

fn validate_entry_point(topology: &Topology, index: &Index<'_>, report: &mut ValidationReport) {
    let has_lb = topology.components.iter().any(|component| {
        matches!(
            component,
            Component::LoadBalancer { config, .. }
                if !config.listeners.is_empty() && !config.routes.is_empty()
        )
    });
    let has_public_service = topology.services.iter().any(|service| {
        !service.ports.is_empty()
            && service.placement.zone_ids.iter().any(|zone_id| {
                index
                    .zones
                    .get(zone_id.as_str())
                    .is_some_and(|zone| matches!(zone.kind, ZoneKind::Public))
            })
    });
    if !has_lb && !has_public_service {
        report.error(
            "no_entry_point",
            "/",
            "topology has no public entry point: add a load balancer or a public service with a port",
        );
    }
}

fn validate_external_references(topology: &Topology, report: &mut ValidationReport) {
    for (position, component) in topology.components.iter().enumerate() {
        if let Ok(value) = serde_json::to_value(component) {
            scan_external(&value, &format!("/components/{position}"), report);
        }
    }
    for (position, service) in topology.services.iter().enumerate() {
        if let Some(source) = &service.source {
            if let Ok(value) = serde_json::to_value(source) {
                scan_external(&value, &format!("/services/{position}/source"), report);
            }
        }
    }
}

fn scan_external(value: &Value, path: &str, report: &mut ValidationReport) {
    match value {
        Value::String(text) => {
            if contains_external_reference(text) {
                report.error(
                    "external_reference",
                    path,
                    "external URLs are not allowed in a topology",
                );
            }
        }
        Value::Array(items) => {
            for (position, item) in items.iter().enumerate() {
                scan_external(item, &format!("{path}/{position}"), report);
            }
        }
        Value::Object(map) => {
            for (key, item) in map {
                scan_external(item, &format!("{path}/{key}"), report);
            }
        }
        Value::Null | Value::Bool(_) | Value::Number(_) => {}
    }
}

fn contains_external_reference(value: &str) -> bool {
    value.contains("://")
}

fn has_simulated_suffix(value: &str) -> bool {
    value.len() > ".koncet.local".len() && value.ends_with(".koncet.local")
}
