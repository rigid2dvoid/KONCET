//! Topology L1 engine: deterministic request flow with LB, cache, database,
//! firewall, health, faults, events, logs, and metrics.
//!
//! The engine is pure: it performs no I/O and reads no clock. Callers advance it
//! by fixed ticks. It is deliberately separate from the single-service workbench
//! engine; both share the same virtual-time and determinism rules.

mod placement;
mod rng;

use std::collections::{BTreeMap, BTreeSet};

use koncet_domain::event_types;
use koncet_domain::topology::{
    Component, EdgeKind, ListenerProtocol, NetworkAction, NetworkProtocol, Topology, Zone, ZoneKind,
};
use koncet_domain::{
    DomainError, DomainEvent, EventSource, LogRecord, LogSource, ProjectId, RunId, Severity,
    SimTime, TimestampUtc, MAX_SEED,
};
use serde::{Deserialize, Serialize};
use serde_json::json;

pub use placement::InstancePlacement;

use rng::TopologyRng;

pub const TOPOLOGY_TICK_MS: i64 = crate::TICK_MS;
const METRIC_INTERVAL_MS: i64 = 1_000;
const BASE_SERVICE_LATENCY_MS: u32 = 4;
const BASE_DB_LATENCY_MS: u32 = 6;

/// Stable outcome for one simulated request.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RequestOutcome {
    Served,
    CacheHit,
    Blocked,
    NoHealthyInstance,
    RateLimited,
    TlsFailure,
    Timeout,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RequestHopKind {
    LoadBalancer,
    Firewall,
    Service,
    Cache,
    Database,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RequestHop {
    pub component_id: String,
    pub kind: RequestHopKind,
    pub outcome: String,
    pub latency_ms: u32,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RequestTrace {
    pub id: String,
    pub at_ms: i64,
    pub host: String,
    pub path: String,
    pub status: u16,
    pub latency_ms: u32,
    pub outcome: RequestOutcome,
    pub service_id: Option<String>,
    pub instance_id: Option<String>,
    pub hops: Vec<RequestHop>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TopologyRunStatus {
    Running,
    Completed,
    Failed,
}

impl TopologyRunStatus {
    pub const fn is_terminal(self) -> bool {
        !matches!(self, Self::Running)
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TopologyFaultKind {
    NodeDown,
    ServiceDown,
    DatabaseLatency,
    CacheFlush,
    NetworkDeny,
    CertificateExpiry,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TopologyFault {
    pub at_ms: i64,
    pub duration_ms: i64,
    pub kind: TopologyFaultKind,
    pub target: String,
    pub value: Option<f64>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TopologyRunConfig {
    pub max_sim_seconds: u32,
    pub requests_per_second: u32,
    pub warmup_ms: i64,
    pub faults: Vec<TopologyFault>,
}

impl Default for TopologyRunConfig {
    fn default() -> Self {
        Self {
            max_sim_seconds: 300,
            requests_per_second: 10,
            warmup_ms: 1_000,
            faults: Vec::new(),
        }
    }
}

#[derive(Debug, Clone)]
pub struct TopologyInputs {
    pub run_id: RunId,
    pub project_id: ProjectId,
    pub topology: Topology,
    pub seed: u64,
    pub started_at: TimestampUtc,
    pub app_version: String,
    pub engine_version: String,
    pub config: TopologyRunConfig,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct TopologyCounters {
    pub requests: u64,
    pub succeeded: u64,
    pub failed: u64,
    pub blocked: u64,
    pub cache_hits: u64,
    pub cache_misses: u64,
    pub db_queries: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ServiceSnapshot {
    pub service_id: String,
    pub total_instances: u32,
    pub healthy_instances: u32,
    pub requests: u64,
    pub errors: u64,
    pub cache_hits: u64,
    pub cache_misses: u64,
    pub db_queries: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct NodeSnapshot {
    pub node_id: String,
    pub zone_id: String,
    pub healthy: bool,
    pub instances: u32,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TopologySnapshot {
    pub run_id: RunId,
    pub project_id: ProjectId,
    pub topology_id: String,
    pub topology_hash: String,
    pub clock_ms: i64,
    pub status: TopologyRunStatus,
    pub services: Vec<ServiceSnapshot>,
    pub nodes: Vec<NodeSnapshot>,
    pub counters: TopologyCounters,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TopologyMetricSample {
    pub sim_time_ms: i64,
    pub entity_kind: String,
    pub entity_id: String,
    pub metric: String,
    pub value: f64,
    pub unit: String,
}

impl TopologyMetricSample {
    fn new(
        sim_time_ms: i64,
        entity_kind: &str,
        entity_id: &str,
        metric: &str,
        value: f64,
        unit: &str,
    ) -> Self {
        Self {
            sim_time_ms,
            entity_kind: entity_kind.to_string(),
            entity_id: entity_id.to_string(),
            metric: metric.to_string(),
            value: koncet_domain::round_to(value, 3),
            unit: unit.to_string(),
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct TopologyOutput {
    pub snapshot: TopologySnapshot,
    pub events: Vec<DomainEvent>,
    pub logs: Vec<LogRecord>,
    pub metrics: Vec<TopologyMetricSample>,
    pub requests: Vec<RequestTrace>,
}

#[derive(Debug, Clone)]
struct InstanceRuntime {
    instance_id: String,
    node_id: String,
    zone_id: String,
}

#[derive(Debug, Clone, Default, PartialEq, Eq)]
struct ServiceStats {
    requests: u64,
    errors: u64,
    cache_hits: u64,
    cache_misses: u64,
    db_queries: u64,
    db_latency_ms_total: u64,
}

#[derive(Debug, Clone)]
struct ServiceRuntime {
    instances: Vec<InstanceRuntime>,
    round_robin: usize,
    healthy_instances: u32,
    last_healthy_instances: Option<u32>,
    cache_component: Option<String>,
    db_component: Option<String>,
    cache: BTreeMap<String, i64>,
    stats: ServiceStats,
    rate_limit_rps: Option<u32>,
    rate_window_s: i64,
    rate_window_count: u32,
}

#[derive(Debug, Clone)]
struct NodeRuntime {
    node: koncet_domain::topology::Node,
}

#[derive(Debug, Clone)]
struct DatabaseRuntime {
    base_latency_ms: u32,
}

#[derive(Debug, Clone)]
struct CacheRuntime {
    default_ttl_s: u32,
}

#[derive(Debug, Clone)]
struct LoadBalancerRuntime {
    component_id: String,
    zone_id: String,
    host: String,
    path: String,
    upstream_service: String,
    upstream_port: u16,
    timeout_ms: u32,
    retries: u32,
    tls_certificate_id: Option<String>,
}

#[derive(Debug, Clone)]
struct ScheduledFault {
    fault: TopologyFault,
    applied: bool,
    cleared: bool,
}

pub struct TopologyEngine {
    run_id: RunId,
    project_id: ProjectId,
    topology: Topology,
    topology_hash: String,
    config: TopologyRunConfig,
    started_wall_ms: i64,
    app_version: String,
    engine_version: String,

    clock: SimTime,
    status: TopologyRunStatus,
    rng: TopologyRng,

    lb: LoadBalancerRuntime,
    services: BTreeMap<String, ServiceRuntime>,
    nodes: BTreeMap<String, NodeRuntime>,
    databases: BTreeMap<String, DatabaseRuntime>,
    caches: BTreeMap<String, CacheRuntime>,
    faults: Vec<ScheduledFault>,

    events: Vec<DomainEvent>,
    logs: Vec<LogRecord>,
    metrics: Vec<TopologyMetricSample>,
    requests: Vec<RequestTrace>,
    counters: TopologyCounters,
    event_seq: u64,
    log_seq: u64,
    request_seq: u64,
    traffic_accumulator: u32,
    next_metric_at: i64,
    failure_reported: BTreeSet<String>,
}

impl TopologyEngine {
    pub fn start(inputs: TopologyInputs) -> Result<Self, DomainError> {
        if inputs.seed > MAX_SEED {
            return Err(DomainError::validation(
                "out_of_range",
                "/seed",
                "seed must be a 63-bit non-negative integer",
            ));
        }
        let config = inputs.config;
        if config.requests_per_second == 0 || config.requests_per_second > 10_000 {
            return Err(DomainError::validation(
                "out_of_range",
                "/config/requests_per_second",
                "requests_per_second must be between 1 and 10000",
            ));
        }
        if config.max_sim_seconds == 0 || config.max_sim_seconds > 86_400 {
            return Err(DomainError::validation(
                "out_of_range",
                "/config/max_sim_seconds",
                "max_sim_seconds must be between 1 and 86400",
            ));
        }
        if config.warmup_ms < 0 || config.warmup_ms > i64::from(config.max_sim_seconds) * 1_000 {
            return Err(DomainError::validation(
                "out_of_range",
                "/config/warmup_ms",
                "warmup_ms must fit within the run limit",
            ));
        }

        let report = inputs.topology.validate();
        if let Some(error) = report.to_error() {
            return Err(error);
        }

        let topology_hash = inputs.topology.semantic_hash();
        let placements = placement::place(&inputs.topology)?;
        let components: BTreeMap<&str, &Component> = inputs
            .topology
            .components
            .iter()
            .map(|component| (component.id(), component))
            .collect();

        let mut services = BTreeMap::new();
        for service in &inputs.topology.services {
            let instances = placements
                .iter()
                .filter(|placement| placement.service_id == service.id)
                .map(|placement| InstanceRuntime {
                    instance_id: placement.instance_id.clone(),
                    node_id: placement.node_id.clone(),
                    zone_id: placement.zone_id.clone(),
                })
                .collect();
            let cache_component =
                dependency_target(&inputs.topology, &components, &service.id, |component| {
                    matches!(component, Component::Cache { .. })
                });
            let db_component =
                dependency_target(&inputs.topology, &components, &service.id, |component| {
                    matches!(component, Component::Database { .. })
                });
            services.insert(
                service.id.clone(),
                ServiceRuntime {
                    instances,
                    round_robin: 0,
                    healthy_instances: 0,
                    last_healthy_instances: None,
                    cache_component,
                    db_component,
                    cache: BTreeMap::new(),
                    stats: ServiceStats::default(),
                    rate_limit_rps: service.rate_limit_rps,
                    rate_window_s: -1,
                    rate_window_count: 0,
                },
            );
        }

        let nodes = inputs
            .topology
            .nodes
            .iter()
            .map(|node| (node.id.clone(), NodeRuntime { node: node.clone() }))
            .collect();

        let databases = inputs
            .topology
            .components
            .iter()
            .filter_map(|component| match component {
                Component::Database { id, .. } => Some((
                    id.clone(),
                    DatabaseRuntime {
                        base_latency_ms: BASE_DB_LATENCY_MS,
                    },
                )),
                _ => None,
            })
            .collect();

        let caches = inputs
            .topology
            .components
            .iter()
            .filter_map(|component| match component {
                Component::Cache { id, config, .. } => Some((
                    id.clone(),
                    CacheRuntime {
                        default_ttl_s: config.default_ttl_s,
                    },
                )),
                _ => None,
            })
            .collect();

        let lb = find_load_balancer(&inputs.topology)?;
        let faults = validate_faults(&inputs.topology, config.faults.clone())?;

        let mut engine = Self {
            run_id: inputs.run_id,
            project_id: inputs.project_id,
            topology: inputs.topology,
            topology_hash,
            config,
            started_wall_ms: inputs.started_at.as_millis(),
            app_version: inputs.app_version,
            engine_version: inputs.engine_version,
            clock: SimTime::ZERO,
            status: TopologyRunStatus::Running,
            rng: TopologyRng::from_seed(inputs.seed),
            lb,
            services,
            nodes,
            databases,
            caches,
            faults,
            events: Vec::new(),
            logs: Vec::new(),
            metrics: Vec::new(),
            requests: Vec::new(),
            counters: TopologyCounters::default(),
            event_seq: 0,
            log_seq: 0,
            request_seq: 0,
            traffic_accumulator: 0,
            next_metric_at: METRIC_INTERVAL_MS,
            failure_reported: BTreeSet::new(),
        };

        engine.emit_started(inputs.seed);
        engine.apply_faults();
        engine.recompute_health();
        Ok(engine)
    }

    pub fn advance_ticks(&mut self, ticks: u64) -> u64 {
        let mut processed = 0;
        for _ in 0..ticks {
            if self.status.is_terminal() {
                break;
            }
            self.clock = self.clock.saturating_add(TOPOLOGY_TICK_MS);
            self.step();
            processed += 1;
        }
        processed
    }

    pub fn advance_to(&mut self, time: SimTime) -> u64 {
        if time.as_millis() <= self.clock.as_millis() {
            return 0;
        }
        let ticks = ((time.as_millis() - self.clock.as_millis()) / TOPOLOGY_TICK_MS) as u64;
        self.advance_ticks(ticks)
    }

    pub fn run_to_completion(&mut self, max_ticks: u64) -> u64 {
        self.advance_ticks(max_ticks)
    }

    pub fn clock(&self) -> SimTime {
        self.clock
    }

    pub fn run_id(&self) -> RunId {
        self.run_id
    }

    /// Stops the run early and finalises it as completed.
    pub fn stop(&mut self) {
        if self.status == TopologyRunStatus::Running {
            self.status = TopologyRunStatus::Completed;
            self.emit(
                Severity::Info,
                EventSource::Engine,
                event_types::TOPOLOGY_RUN_COMPLETED,
                json!({ "clock_ms": self.clock.as_millis(), "reason": "stopped" }),
            );
        }
    }

    pub fn status(&self) -> TopologyRunStatus {
        self.status
    }

    pub fn counters(&self) -> &TopologyCounters {
        &self.counters
    }

    pub fn requests(&self) -> &[RequestTrace] {
        &self.requests
    }

    pub fn snapshot(&self) -> TopologySnapshot {
        let services = self
            .services
            .iter()
            .map(|(id, service)| ServiceSnapshot {
                service_id: id.clone(),
                total_instances: service.instances.len() as u32,
                healthy_instances: service.healthy_instances,
                requests: service.stats.requests,
                errors: service.stats.errors,
                cache_hits: service.stats.cache_hits,
                cache_misses: service.stats.cache_misses,
                db_queries: service.stats.db_queries,
            })
            .collect();
        let nodes = self
            .nodes
            .iter()
            .map(|(id, node)| NodeSnapshot {
                node_id: id.clone(),
                zone_id: node.node.zone_id.clone(),
                healthy: self.node_healthy(id),
                instances: self.instance_count_on_node(id),
            })
            .collect();
        TopologySnapshot {
            run_id: self.run_id,
            project_id: self.project_id,
            topology_id: self.topology.id.clone(),
            topology_hash: self.topology_hash.clone(),
            clock_ms: self.clock.as_millis(),
            status: self.status,
            services,
            nodes,
            counters: self.counters.clone(),
        }
    }

    pub fn drain_events(&mut self) -> Vec<DomainEvent> {
        std::mem::take(&mut self.events)
    }

    pub fn drain_logs(&mut self) -> Vec<LogRecord> {
        std::mem::take(&mut self.logs)
    }

    pub fn drain_metrics(&mut self) -> Vec<TopologyMetricSample> {
        std::mem::take(&mut self.metrics)
    }

    pub fn drain_requests(&mut self) -> Vec<RequestTrace> {
        std::mem::take(&mut self.requests)
    }

    pub fn into_output(self) -> TopologyOutput {
        let snapshot = self.snapshot();
        TopologyOutput {
            snapshot,
            events: self.events,
            logs: self.logs,
            metrics: self.metrics,
            requests: self.requests,
        }
    }

    fn step(&mut self) {
        self.apply_faults();
        self.recompute_health();
        self.generate_requests();
        self.metric_step();
        self.limit_step();
    }

    fn generate_requests(&mut self) {
        if self.clock.as_millis() < self.config.warmup_ms {
            return;
        }
        let ticks_per_second = (1_000 / TOPOLOGY_TICK_MS) as u32;
        self.traffic_accumulator = self
            .traffic_accumulator
            .saturating_add(self.config.requests_per_second);
        let per_tick = self.traffic_accumulator / ticks_per_second;
        self.traffic_accumulator %= ticks_per_second;
        for _ in 0..per_tick {
            self.process_request();
        }
    }

    fn process_request(&mut self) {
        let at = self.clock.as_millis();
        self.request_seq += 1;
        let id = format!("req_{:06}", self.request_seq);
        let lb = self.lb.clone();
        let service_id = lb.upstream_service.clone();
        let mut hops = Vec::with_capacity(5);
        hops.push(RequestHop {
            component_id: lb.component_id.clone(),
            kind: RequestHopKind::LoadBalancer,
            outcome: "route_selected".to_string(),
            latency_ms: 1,
        });

        if let Some(certificate_id) = &lb.tls_certificate_id {
            let certificate = self
                .topology
                .certificates
                .iter()
                .find(|certificate| certificate.id == *certificate_id);
            let invalid = certificate.is_none_or(|certificate| {
                !certificate.trusted
                    || at / 1_000 >= certificate.expires_at_s
                    || at / 1_000 < certificate.issued_at_s
            }) || self
                .active_fault(TopologyFaultKind::CertificateExpiry, certificate_id)
                .is_some();
            if invalid {
                hops.push(RequestHop {
                    component_id: lb.component_id.clone(),
                    kind: RequestHopKind::LoadBalancer,
                    outcome: "tls_failure".to_string(),
                    latency_ms: 0,
                });
                self.finish_request(RequestTrace {
                    id,
                    at_ms: at,
                    host: lb.host,
                    path: lb.path,
                    status: 495,
                    latency_ms: 1,
                    outcome: RequestOutcome::TlsFailure,
                    service_id: Some(service_id),
                    instance_id: None,
                    hops,
                });
                return;
            }
        }

        let source_zone = self.lb.zone_id.clone();
        let target_zone = self
            .services
            .get(&service_id)
            .and_then(|service| {
                service
                    .instances
                    .first()
                    .map(|instance| instance.zone_id.clone())
            })
            .unwrap_or_else(|| source_zone.clone());

        if !self.firewall_allows(&source_zone, &target_zone, lb.upstream_port) {
            hops.push(RequestHop {
                component_id: "firewall".to_string(),
                kind: RequestHopKind::Firewall,
                outcome: "denied".to_string(),
                latency_ms: 0,
            });
            self.finish_request(RequestTrace {
                id,
                at_ms: at,
                host: lb.host,
                path: lb.path,
                status: 403,
                latency_ms: 1,
                outcome: RequestOutcome::Blocked,
                service_id: Some(service_id),
                instance_id: None,
                hops,
            });
            return;
        }

        let (healthy, cache_component, db_component) = match self.services.get(&service_id) {
            Some(service) => (
                service.healthy_instances,
                service.cache_component.clone(),
                service.db_component.clone(),
            ),
            None => (0, None, None),
        };
        if self.service_down(&service_id)
            || self.service_network_denied(&service_id)
            || healthy == 0
        {
            hops.push(RequestHop {
                component_id: service_id.clone(),
                kind: RequestHopKind::Service,
                outcome: "no_healthy_instance".to_string(),
                latency_ms: 0,
            });
            self.finish_request(RequestTrace {
                id,
                at_ms: at,
                host: lb.host,
                path: lb.path,
                status: 503,
                latency_ms: 2,
                outcome: RequestOutcome::NoHealthyInstance,
                service_id: Some(service_id),
                instance_id: None,
                hops,
            });
            return;
        }

        if let Some(limit) = self
            .services
            .get(&service_id)
            .and_then(|service| service.rate_limit_rps)
        {
            let second = at / 1_000;
            let limited = self.services.get_mut(&service_id).is_some_and(|service| {
                if service.rate_window_s != second {
                    service.rate_window_s = second;
                    service.rate_window_count = 0;
                }
                if service.rate_window_count >= limit {
                    true
                } else {
                    service.rate_window_count += 1;
                    false
                }
            });
            if limited {
                hops.push(RequestHop {
                    component_id: service_id.clone(),
                    kind: RequestHopKind::Service,
                    outcome: "rate_limited".to_string(),
                    latency_ms: 0,
                });
                self.finish_request(RequestTrace {
                    id,
                    at_ms: at,
                    host: lb.host,
                    path: lb.path,
                    status: 429,
                    latency_ms: 1,
                    outcome: RequestOutcome::RateLimited,
                    service_id: Some(service_id),
                    instance_id: None,
                    hops,
                });
                return;
            }
        }

        let Some(instance) = self.choose_instance(&service_id) else {
            hops.push(RequestHop {
                component_id: service_id.clone(),
                kind: RequestHopKind::Service,
                outcome: "no_healthy_instance".to_string(),
                latency_ms: 0,
            });
            self.finish_request(RequestTrace {
                id,
                at_ms: at,
                host: lb.host,
                path: lb.path,
                status: 503,
                latency_ms: 2,
                outcome: RequestOutcome::NoHealthyInstance,
                service_id: Some(service_id),
                instance_id: None,
                hops,
            });
            return;
        };

        hops.push(RequestHop {
            component_id: instance.instance_id.clone(),
            kind: RequestHopKind::Service,
            outcome: "accepted".to_string(),
            latency_ms: BASE_SERVICE_LATENCY_MS,
        });

        let mut latency = BASE_SERVICE_LATENCY_MS + self.rng.latency_jitter_ms();
        let mut cache_hit = false;

        if let Some(cache_id) = &cache_component {
            let ttl_s = self
                .caches
                .get(cache_id)
                .map(|cache| cache.default_ttl_s)
                .unwrap_or(0);
            let key = format!("{service_id}:{}:{}", lb.host, lb.path);
            let hit = {
                let service = self.services.get_mut(&service_id).expect("service exists");
                match service.cache.get(&key).copied() {
                    Some(expires_at) if at < expires_at => true,
                    Some(_) => {
                        service.cache.remove(&key);
                        false
                    }
                    None => false,
                }
            };
            if hit {
                cache_hit = true;
                latency += 1;
                hops.push(RequestHop {
                    component_id: cache_id.clone(),
                    kind: RequestHopKind::Cache,
                    outcome: "hit".to_string(),
                    latency_ms: 1,
                });
                if let Some(service) = self.services.get_mut(&service_id) {
                    service.stats.cache_hits += 1;
                }
                self.counters.cache_hits += 1;
            } else {
                latency += 2;
                hops.push(RequestHop {
                    component_id: cache_id.clone(),
                    kind: RequestHopKind::Cache,
                    outcome: "miss".to_string(),
                    latency_ms: 2,
                });
                if let Some(service) = self.services.get_mut(&service_id) {
                    service.stats.cache_misses += 1;
                    if ttl_s > 0 {
                        service
                            .cache
                            .insert(key, at.saturating_add(i64::from(ttl_s) * 1_000));
                    }
                }
                self.counters.cache_misses += 1;
            }
        }

        if !cache_hit {
            if let Some(db_id) = &db_component {
                let db_latency = self.database_latency(db_id);
                latency += db_latency;
                hops.push(RequestHop {
                    component_id: db_id.clone(),
                    kind: RequestHopKind::Database,
                    outcome: "query".to_string(),
                    latency_ms: db_latency,
                });
                if let Some(service) = self.services.get_mut(&service_id) {
                    service.stats.db_queries += 1;
                    service.stats.db_latency_ms_total += u64::from(db_latency);
                }
                self.counters.db_queries += 1;
            }
        }

        let (status, outcome, reported_latency) = if latency > lb.timeout_ms {
            let attempts = lb.retries.saturating_add(1);
            (
                504,
                RequestOutcome::Timeout,
                lb.timeout_ms.saturating_mul(attempts).max(latency),
            )
        } else if cache_hit {
            (200, RequestOutcome::CacheHit, latency)
        } else {
            (200, RequestOutcome::Served, latency)
        };

        self.finish_request(RequestTrace {
            id,
            at_ms: at,
            host: lb.host,
            path: lb.path,
            status,
            latency_ms: reported_latency,
            outcome,
            service_id: Some(service_id),
            instance_id: Some(instance.instance_id),
            hops,
        });
    }

    fn finish_request(&mut self, trace: RequestTrace) {
        self.counters.requests += 1;
        if trace.status == 200 {
            self.counters.succeeded += 1;
        } else {
            self.counters.failed += 1;
            if trace.status == 403 {
                self.counters.blocked += 1;
            }
        }
        if let Some(service_id) = &trace.service_id {
            if let Some(service) = self.services.get_mut(service_id) {
                service.stats.requests += 1;
                if trace.status != 200 {
                    service.stats.errors += 1;
                }
            }
        }

        if trace.status != 200 {
            let key = format!(
                "{}:{:?}",
                trace.service_id.as_deref().unwrap_or("-"),
                trace.outcome
            );
            if self.failure_reported.insert(key) {
                let service = trace
                    .service_id
                    .clone()
                    .unwrap_or_else(|| "topology".to_string());
                self.emit(
                    Severity::Warn,
                    EventSource::Deployment,
                    event_types::REQUEST_FAILED,
                    json!({
                        "request_id": trace.id,
                        "service_id": service,
                        "status": trace.status,
                        "outcome": trace.outcome,
                        "latency_ms": trace.latency_ms,
                    }),
                );
                self.log(
                    LogSource::Deployment,
                    Severity::Warn,
                    format!("request {} failed with HTTP {}", trace.id, trace.status),
                );
            }
        }

        self.requests.push(trace);
    }

    fn choose_instance(&mut self, service_id: &str) -> Option<InstanceRuntime> {
        let (instances, start, down) = {
            let service = self.services.get(service_id)?;
            (
                service.instances.clone(),
                service.round_robin,
                self.service_down(service_id),
            )
        };
        if down || instances.is_empty() {
            return None;
        }
        for offset in 0..instances.len() {
            let index = (start + offset) % instances.len();
            if self.node_healthy(&instances[index].node_id) {
                if let Some(service) = self.services.get_mut(service_id) {
                    service.round_robin = (index + 1) % instances.len();
                }
                return Some(instances[index].clone());
            }
        }
        None
    }

    fn recompute_health(&mut self) {
        let ids: Vec<String> = self.services.keys().cloned().collect();
        let mut changes = Vec::new();
        for id in ids {
            let (healthy, total) = {
                let service = self.services.get(&id).expect("service exists");
                let healthy = service
                    .instances
                    .iter()
                    .filter(|instance| {
                        self.node_healthy(&instance.node_id) && !self.service_down(&id)
                    })
                    .count() as u32;
                (healthy, service.instances.len() as u32)
            };
            let changed = {
                let service = self.services.get_mut(&id).expect("service exists");
                let changed = service.last_healthy_instances != Some(healthy);
                service.healthy_instances = healthy;
                if changed {
                    service.last_healthy_instances = Some(healthy);
                }
                changed
            };
            if changed {
                changes.push((id, healthy, total));
            }
        }
        for (service_id, healthy, total) in changes {
            self.emit(
                Severity::Info,
                EventSource::Deployment,
                event_types::SERVICE_HEALTH_CHANGED,
                json!({
                    "service_id": service_id,
                    "healthy_instances": healthy,
                    "total_instances": total,
                }),
            );
        }
    }

    fn node_healthy(&self, node_id: &str) -> bool {
        self.active_fault(TopologyFaultKind::NodeDown, node_id)
            .is_none()
    }

    fn service_down(&self, service_id: &str) -> bool {
        self.active_fault(TopologyFaultKind::ServiceDown, service_id)
            .is_some()
    }

    fn service_network_denied(&self, service_id: &str) -> bool {
        self.active_fault(TopologyFaultKind::NetworkDeny, service_id)
            .is_some()
    }

    fn active_fault(&self, kind: TopologyFaultKind, target: &str) -> Option<&TopologyFault> {
        let now = self.clock.as_millis();
        self.faults.iter().find_map(|state| {
            let fault = &state.fault;
            (state.applied
                && !state.cleared
                && fault.kind == kind
                && fault.target == target
                && now >= fault.at_ms
                && now < fault.at_ms.saturating_add(fault.duration_ms))
            .then_some(fault)
        })
    }

    fn database_latency(&self, database_id: &str) -> u32 {
        let base = self
            .databases
            .get(database_id)
            .map(|database| database.base_latency_ms)
            .unwrap_or(0);
        let extra = self
            .active_fault(TopologyFaultKind::DatabaseLatency, database_id)
            .and_then(|fault| fault.value)
            .unwrap_or(0.0)
            .max(0.0);
        base.saturating_add(extra as u32)
    }

    fn apply_faults(&mut self) {
        let now = self.clock.as_millis();
        let mut applied = Vec::new();
        let mut cleared = Vec::new();
        for state in &mut self.faults {
            if !state.applied && now >= state.fault.at_ms {
                state.applied = true;
                applied.push(state.fault.clone());
            }
            if state.applied
                && !state.cleared
                && now >= state.fault.at_ms.saturating_add(state.fault.duration_ms)
            {
                state.cleared = true;
                cleared.push(state.fault.clone());
            }
        }
        for fault in applied {
            if fault.kind == TopologyFaultKind::CacheFlush {
                self.clear_caches(&fault.target);
            }
            self.emit(
                Severity::Warn,
                EventSource::Engine,
                event_types::FAULT_APPLIED,
                json!({
                    "kind": fault.kind,
                    "target": fault.target,
                    "at_ms": fault.at_ms,
                    "duration_ms": fault.duration_ms,
                    "value": fault.value,
                }),
            );
            self.log(
                LogSource::Engine,
                Severity::Warn,
                format!("fault {:?} applied to {}", fault.kind, fault.target),
            );
        }
        for fault in cleared {
            self.emit(
                Severity::Info,
                EventSource::Engine,
                event_types::FAULT_CLEARED,
                json!({
                    "kind": fault.kind,
                    "target": fault.target,
                }),
            );
        }
    }

    fn clear_caches(&mut self, cache_id: &str) {
        let mut cleared = false;
        for service in self.services.values_mut() {
            if service.cache_component.as_deref() == Some(cache_id) {
                service.cache.clear();
                cleared = true;
            }
        }
        if cleared {
            self.emit(
                Severity::Info,
                EventSource::Engine,
                event_types::CACHE_FLUSHED,
                json!({ "cache_id": cache_id }),
            );
        }
    }

    fn metric_step(&mut self) {
        if self.clock.as_millis() < self.next_metric_at {
            return;
        }
        self.sample_metrics();
        self.next_metric_at = self.next_metric_at.saturating_add(METRIC_INTERVAL_MS);
    }

    fn sample_metrics(&mut self) {
        let at = self.clock.as_millis();
        let mut samples = Vec::new();
        for (id, service) in &self.services {
            let requests = service.stats.requests as f64;
            let errors = service.stats.errors as f64;
            let lookups = service.stats.cache_hits + service.stats.cache_misses;
            let error_rate = if requests > 0.0 {
                errors / requests
            } else {
                0.0
            };
            let cache_hit_ratio = if lookups > 0 {
                service.stats.cache_hits as f64 / lookups as f64
            } else {
                0.0
            };
            let db_latency_avg = if service.stats.db_queries > 0 {
                service.stats.db_latency_ms_total as f64 / service.stats.db_queries as f64
            } else {
                0.0
            };
            samples.push(TopologyMetricSample::new(
                at, "service", id, "requests", requests, "count",
            ));
            samples.push(TopologyMetricSample::new(
                at, "service", id, "errors", errors, "count",
            ));
            samples.push(TopologyMetricSample::new(
                at,
                "service",
                id,
                "error_rate",
                error_rate,
                "ratio",
            ));
            samples.push(TopologyMetricSample::new(
                at,
                "service",
                id,
                "cache_hit_ratio",
                cache_hit_ratio,
                "ratio",
            ));
            samples.push(TopologyMetricSample::new(
                at,
                "service",
                id,
                "healthy_instances",
                f64::from(service.healthy_instances),
                "count",
            ));
            samples.push(TopologyMetricSample::new(
                at,
                "service",
                id,
                "db_latency_ms_avg",
                db_latency_avg,
                "ms",
            ));
        }
        for (id, node) in &self.nodes {
            samples.push(TopologyMetricSample::new(
                at,
                "node",
                id,
                "healthy",
                if self.node_healthy(id) { 1.0 } else { 0.0 },
                "bool",
            ));
            samples.push(TopologyMetricSample::new(
                at,
                "node",
                id,
                "instances",
                f64::from(self.instance_count_on_node(id)),
                "count",
            ));
            let _ = node;
        }
        self.metrics.extend(samples);
    }

    fn instance_count_on_node(&self, node_id: &str) -> u32 {
        self.services
            .values()
            .flat_map(|service| service.instances.iter())
            .filter(|instance| instance.node_id == node_id)
            .count() as u32
    }

    fn firewall_allows(&self, source_zone_id: &str, target_zone_id: &str, port: u16) -> bool {
        let Some(target_zone) = self
            .topology
            .zones
            .iter()
            .find(|zone| zone.id == target_zone_id)
        else {
            return true;
        };
        let source_zone = self
            .topology
            .zones
            .iter()
            .find(|zone| zone.id == source_zone_id);

        for component in &self.topology.components {
            if let Component::Firewall { config, .. } = component {
                if config.applies_to.iter().any(|zone| zone == target_zone_id) {
                    let action =
                        first_matching_action(&config.rules, source_zone_id, source_zone, port)
                            .unwrap_or(config.default_policy);
                    if action != NetworkAction::Allow {
                        return false;
                    }
                }
            }
        }

        let action = first_matching_action(
            &target_zone.network.rules,
            source_zone_id,
            source_zone,
            port,
        )
        .unwrap_or(target_zone.network.default_ingress);
        action == NetworkAction::Allow
    }

    fn limit_step(&mut self) {
        if self.status == TopologyRunStatus::Running
            && self.clock.as_millis() >= i64::from(self.config.max_sim_seconds) * 1_000
        {
            self.status = TopologyRunStatus::Completed;
            self.emit(
                Severity::Info,
                EventSource::Engine,
                event_types::TOPOLOGY_RUN_COMPLETED,
                json!({ "clock_ms": self.clock.as_millis() }),
            );
        }
    }

    fn emit_started(&mut self, seed: u64) {
        self.emit(
            Severity::Info,
            EventSource::Engine,
            event_types::TOPOLOGY_RUN_STARTED,
            json!({
                "topology_id": self.topology.id,
                "topology_hash": self.topology_hash,
                "seed": seed,
                "app_version": self.app_version,
                "engine_version": self.engine_version,
                "services": self.services.len(),
                "nodes": self.nodes.len(),
                "requests_per_second": self.config.requests_per_second,
                "max_sim_seconds": self.config.max_sim_seconds,
            }),
        );
    }

    fn emit(
        &mut self,
        severity: Severity,
        source: EventSource,
        event_type: &str,
        payload: serde_json::Value,
    ) {
        self.event_seq += 1;
        self.events.push(DomainEvent::new(
            self.run_id,
            self.event_seq,
            self.clock,
            self.started_wall_ms.saturating_add(self.clock.as_millis()),
            event_type,
            severity,
            source,
            payload,
        ));
    }

    fn log(&mut self, source: LogSource, level: Severity, message: impl Into<String>) {
        self.log_seq += 1;
        self.logs.push(LogRecord::new(
            self.run_id,
            self.log_seq,
            self.clock,
            source,
            level,
            message,
        ));
    }
}

fn find_load_balancer(topology: &Topology) -> Result<LoadBalancerRuntime, DomainError> {
    for component in &topology.components {
        if let Component::LoadBalancer {
            id,
            placement,
            config,
            ..
        } = component
        {
            if config.listeners.is_empty() {
                continue;
            }
            if let Some(route) = config.routes.first() {
                if !topology
                    .services
                    .iter()
                    .any(|service| service.id == route.upstream_ref)
                {
                    return Err(DomainError::validation(
                        "missing_reference",
                        "/components",
                        format!("route upstream `{}` does not exist", route.upstream_ref),
                    ));
                }
                let tls_certificate_id = config
                    .listeners
                    .iter()
                    .find(|listener| {
                        matches!(listener.protocol, ListenerProtocol::Https)
                            && listener.certificate_id.is_some()
                    })
                    .and_then(|listener| listener.certificate_id.clone());
                return Ok(LoadBalancerRuntime {
                    component_id: id.clone(),
                    zone_id: placement.zone_id.clone(),
                    host: route.host.clone(),
                    path: route.path.clone(),
                    upstream_service: route.upstream_ref.clone(),
                    upstream_port: route.upstream_port,
                    timeout_ms: route.timeout_ms,
                    retries: route.retries,
                    tls_certificate_id,
                });
            }
        }
    }
    Err(DomainError::validation(
        "no_load_balancer",
        "/components",
        "L1 requires a load balancer with a listener and route",
    ))
}

fn dependency_target(
    topology: &Topology,
    components: &BTreeMap<&str, &Component>,
    service_id: &str,
    predicate: impl Fn(&Component) -> bool,
) -> Option<String> {
    for edge in &topology.edges {
        if edge.kind == EdgeKind::Dependency && edge.from == service_id {
            if let Some(component) = components.get(edge.to.as_str()) {
                if predicate(component) {
                    return Some(edge.to.clone());
                }
            }
        }
    }
    None
}

fn validate_faults(
    topology: &Topology,
    mut faults: Vec<TopologyFault>,
) -> Result<Vec<ScheduledFault>, DomainError> {
    let components: BTreeMap<&str, &Component> = topology
        .components
        .iter()
        .map(|component| (component.id(), component))
        .collect();
    for (index, fault) in faults.iter().enumerate() {
        let path = format!("/config/faults/{index}");
        if fault.at_ms < 0 {
            return Err(DomainError::validation(
                "out_of_range",
                format!("{path}/at_ms"),
                "at_ms must be non-negative",
            ));
        }
        if fault.duration_ms <= 0 {
            return Err(DomainError::validation(
                "out_of_range",
                format!("{path}/duration_ms"),
                "duration_ms must be greater than zero",
            ));
        }
        if let Some(value) = fault.value {
            if !value.is_finite() {
                return Err(DomainError::validation(
                    "invalid_format",
                    format!("{path}/value"),
                    "value must be finite",
                ));
            }
        }
        match fault.kind {
            TopologyFaultKind::NodeDown => {
                if !topology.nodes.iter().any(|node| node.id == fault.target) {
                    return Err(DomainError::validation(
                        "missing_reference",
                        format!("{path}/target"),
                        format!("node `{}` does not exist", fault.target),
                    ));
                }
            }
            TopologyFaultKind::ServiceDown | TopologyFaultKind::NetworkDeny => {
                if !topology
                    .services
                    .iter()
                    .any(|service| service.id == fault.target)
                {
                    return Err(DomainError::validation(
                        "missing_reference",
                        format!("{path}/target"),
                        format!("service `{}` does not exist", fault.target),
                    ));
                }
            }
            TopologyFaultKind::DatabaseLatency => {
                if !matches!(
                    components.get(fault.target.as_str()),
                    Some(Component::Database { .. })
                ) {
                    return Err(DomainError::validation(
                        "missing_reference",
                        format!("{path}/target"),
                        format!("database component `{}` does not exist", fault.target),
                    ));
                }
            }
            TopologyFaultKind::CacheFlush => {
                if !matches!(
                    components.get(fault.target.as_str()),
                    Some(Component::Cache { .. })
                ) {
                    return Err(DomainError::validation(
                        "missing_reference",
                        format!("{path}/target"),
                        format!("cache component `{}` does not exist", fault.target),
                    ));
                }
            }
            TopologyFaultKind::CertificateExpiry => {
                if !topology
                    .certificates
                    .iter()
                    .any(|certificate| certificate.id == fault.target)
                {
                    return Err(DomainError::validation(
                        "missing_reference",
                        format!("{path}/target"),
                        format!("certificate `{}` does not exist", fault.target),
                    ));
                }
            }
        }
    }
    faults.sort_by(|left, right| {
        (left.at_ms, &left.kind, &left.target).cmp(&(right.at_ms, &right.kind, &right.target))
    });
    Ok(faults
        .into_iter()
        .map(|fault| ScheduledFault {
            fault,
            applied: false,
            cleared: false,
        })
        .collect())
}

fn first_matching_action(
    rules: &[koncet_domain::topology::NetworkRule],
    source_zone_id: &str,
    source_zone: Option<&Zone>,
    port: u16,
) -> Option<NetworkAction> {
    rules.iter().find_map(|rule| {
        let source_matches = match rule.source.as_str() {
            "any" => true,
            "internet" => source_zone.is_some_and(|zone| zone.kind == ZoneKind::Public),
            other => other == source_zone_id,
        };
        let protocol_matches = matches!(
            rule.protocol,
            NetworkProtocol::Any
                | NetworkProtocol::Tcp
                | NetworkProtocol::Http
                | NetworkProtocol::Https
        );
        let port_matches = rule.port.is_none_or(|rule_port| rule_port == port);
        (source_matches && protocol_matches && port_matches).then_some(rule.action)
    })
}
