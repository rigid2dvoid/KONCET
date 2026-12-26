//! Topology v1 document types.
//!
//! These types mirror `docs/reference/topology-schema.md`. The document is the
//! canonical input to the simulator and the data behind the canvas. Validation
//! lives in [`super::validate`]; canonicalisation and hashing live in
//! [`super::canonical`].

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};

/// Version of the topology document schema.
pub const TOPOLOGY_SCHEMA_VERSION: u32 = 1;

/// A complete topology document.
///
/// Unknown top-level fields are rejected. Nested configuration structs also
/// reject unknown fields; component variants are internally tagged by `type`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Topology {
    pub schema_version: u32,
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub description: String,
    #[serde(default)]
    pub metadata: TopologyMetadata,
    pub zones: Vec<Zone>,
    pub nodes: Vec<Node>,
    pub services: Vec<Service>,
    pub components: Vec<Component>,
    #[serde(default)]
    pub certificates: Vec<Certificate>,
    #[serde(default)]
    pub edges: Vec<Edge>,
    #[serde(default)]
    pub layout: Layout,
    #[serde(default)]
    pub limits: Limits,
}

/// Optional display metadata. Tags are sorted in canonical form.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct TopologyMetadata {
    #[serde(default)]
    pub tags: Vec<String>,
}

/// A failure domain and network boundary.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Zone {
    pub id: String,
    pub name: String,
    pub kind: ZoneKind,
    /// `None` for a root zone. Required in the document, including when null.
    pub parent_id: Option<String>,
    pub network: ZoneNetwork,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ZoneKind {
    Public,
    Private,
    Data,
    Management,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ZoneNetwork {
    pub default_ingress: NetworkAction,
    #[serde(default)]
    pub rules: Vec<NetworkRule>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct NetworkRule {
    pub action: NetworkAction,
    pub protocol: NetworkProtocol,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub port: Option<u16>,
    /// `internet`, `any`, a zone id, a component id, or a service id.
    pub source: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum NetworkAction {
    Allow,
    Deny,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum NetworkProtocol {
    Tcp,
    Udp,
    Http,
    Https,
    Any,
}

/// A logical compute host inside a zone.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Node {
    pub id: String,
    pub name: String,
    pub zone_id: String,
    pub failure_domain: String,
    pub capacity: Resources,
}

/// CPU cores and memory. Used for node capacity and service resources.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Resources {
    pub cpu: f64,
    pub memory_mb: u64,
}

/// A deployable unit with replicas and a health check.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Service {
    pub id: String,
    pub name: String,
    pub runtime: String,
    pub replicas: u32,
    pub placement: ServicePlacement,
    pub resources: Resources,
    #[serde(default)]
    pub ports: Vec<ServicePort>,
    pub health: ServiceHealthCheck,
    pub restart_policy: RestartPolicy,
    /// Optional request-per-second limit. Exceeding it returns HTTP 429.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub rate_limit_rps: Option<u32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub source: Option<ServiceSource>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ServicePlacement {
    pub zone_ids: Vec<String>,
    #[serde(default)]
    pub node_selector: NodeSelector,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct NodeSelector {
    #[serde(default = "default_any")]
    pub failure_domain: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node_id: Option<String>,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub labels: BTreeMap<String, String>,
}

impl Default for NodeSelector {
    fn default() -> Self {
        Self {
            failure_domain: default_any(),
            node_id: None,
            labels: BTreeMap::new(),
        }
    }
}

fn default_any() -> String {
    "any".to_string()
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ServicePort {
    pub name: String,
    pub port: u16,
    pub protocol: ServicePortProtocol,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ServicePortProtocol {
    Http,
    Https,
    Tcp,
    Udp,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ServiceHealthCheck {
    pub path: String,
    pub interval_ms: u32,
    pub timeout_ms: u32,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum RestartPolicy {
    #[serde(rename = "no")]
    Never,
    #[serde(rename = "on-failure")]
    OnFailure,
    #[serde(rename = "always")]
    Always,
}

/// Inert source metadata. The engine never executes it.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ServiceSource {
    pub template: String,
    pub entrypoint: String,
}

/// A typed infrastructure component. The `type` tag selects the variant.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum Component {
    Dns {
        id: String,
        name: String,
        placement: ComponentPlacement,
        config: DnsConfig,
    },
    LoadBalancer {
        id: String,
        name: String,
        placement: ComponentPlacement,
        config: LoadBalancerConfig,
    },
    Cache {
        id: String,
        name: String,
        placement: ComponentPlacement,
        config: CacheConfig,
    },
    Database {
        id: String,
        name: String,
        placement: ComponentPlacement,
        config: DatabaseConfig,
    },
    Queue {
        id: String,
        name: String,
        placement: ComponentPlacement,
        config: QueueConfig,
    },
    ObjectStorage {
        id: String,
        name: String,
        placement: ComponentPlacement,
        config: ObjectStorageConfig,
    },
    Observability {
        id: String,
        name: String,
        placement: ComponentPlacement,
        config: ObservabilityConfig,
    },
    Firewall {
        id: String,
        name: String,
        placement: ComponentPlacement,
        config: FirewallConfig,
    },
}

impl Component {
    pub fn id(&self) -> &str {
        match self {
            Self::Dns { id, .. }
            | Self::LoadBalancer { id, .. }
            | Self::Cache { id, .. }
            | Self::Database { id, .. }
            | Self::Queue { id, .. }
            | Self::ObjectStorage { id, .. }
            | Self::Observability { id, .. }
            | Self::Firewall { id, .. } => id,
        }
    }

    pub fn name(&self) -> &str {
        match self {
            Self::Dns { name, .. }
            | Self::LoadBalancer { name, .. }
            | Self::Cache { name, .. }
            | Self::Database { name, .. }
            | Self::Queue { name, .. }
            | Self::ObjectStorage { name, .. }
            | Self::Observability { name, .. }
            | Self::Firewall { name, .. } => name,
        }
    }

    pub fn placement(&self) -> &ComponentPlacement {
        match self {
            Self::Dns { placement, .. }
            | Self::LoadBalancer { placement, .. }
            | Self::Cache { placement, .. }
            | Self::Database { placement, .. }
            | Self::Queue { placement, .. }
            | Self::ObjectStorage { placement, .. }
            | Self::Observability { placement, .. }
            | Self::Firewall { placement, .. } => placement,
        }
    }

    pub fn type_name(&self) -> &'static str {
        match self {
            Self::Dns { .. } => "dns",
            Self::LoadBalancer { .. } => "load_balancer",
            Self::Cache { .. } => "cache",
            Self::Database { .. } => "database",
            Self::Queue { .. } => "queue",
            Self::ObjectStorage { .. } => "object_storage",
            Self::Observability { .. } => "observability",
            Self::Firewall { .. } => "firewall",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ComponentPlacement {
    pub zone_id: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node_id: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct DnsConfig {
    /// Must end with `.koncet.local`.
    pub zone: String,
    #[serde(default)]
    pub records: Vec<DnsRecord>,
    #[serde(default)]
    pub resolver_cache: ResolverCache,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct DnsRecord {
    pub name: String,
    #[serde(rename = "type")]
    pub kind: DnsRecordKind,
    pub ttl_s: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub target_ref: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub value: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum DnsRecordKind {
    #[serde(rename = "A")]
    A,
    #[serde(rename = "AAAA")]
    Aaaa,
    #[serde(rename = "CNAME")]
    Cname,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ResolverCache {
    #[serde(default = "default_true")]
    pub enabled: bool,
    #[serde(default = "default_resolver_max_ttl")]
    pub max_ttl_s: u32,
}

impl Default for ResolverCache {
    fn default() -> Self {
        Self {
            enabled: default_true(),
            max_ttl_s: default_resolver_max_ttl(),
        }
    }
}

const fn default_true() -> bool {
    true
}

const fn default_resolver_max_ttl() -> u32 {
    300
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct LoadBalancerConfig {
    #[serde(default)]
    pub listeners: Vec<Listener>,
    #[serde(default)]
    pub routes: Vec<Route>,
    pub health_check: LbHealthCheck,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Listener {
    pub port: u16,
    pub protocol: ListenerProtocol,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub certificate_id: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ListenerProtocol {
    Http,
    Https,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Route {
    pub host: String,
    pub path: String,
    pub upstream_ref: String,
    pub upstream_port: u16,
    pub timeout_ms: u32,
    #[serde(default)]
    pub retries: u32,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct LbHealthCheck {
    pub path: String,
    pub interval_ms: u32,
    pub timeout_ms: u32,
    #[serde(default = "default_healthy_threshold")]
    pub healthy_threshold: u32,
    #[serde(default = "default_unhealthy_threshold")]
    pub unhealthy_threshold: u32,
}

const fn default_healthy_threshold() -> u32 {
    2
}

const fn default_unhealthy_threshold() -> u32 {
    3
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CacheConfig {
    pub engine: String,
    pub capacity_mb: u64,
    #[serde(default)]
    pub default_ttl_s: u32,
    pub eviction: EvictionPolicy,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum EvictionPolicy {
    Lru,
    Lfu,
    Random,
    None,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct DatabaseConfig {
    pub engine: String,
    pub storage_gb: u64,
    pub pool: PoolConfig,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub replica_of: Option<String>,
    #[serde(default)]
    pub read_write_split: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PoolConfig {
    pub max_connections: u32,
    pub acquire_timeout_ms: u32,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct QueueConfig {
    pub capacity: u64,
    pub visibility_timeout_s: u32,
    pub max_retries: u32,
    #[serde(default)]
    pub dead_letter: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ObjectStorageConfig {
    pub capacity_gb: u64,
    pub bandwidth_mbps: f64,
    pub error_rate: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ObservabilityConfig {
    pub signals: Vec<Signal>,
    pub retention_s: u32,
    #[serde(default)]
    pub alerts: Vec<Alert>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Signal {
    Logs,
    Metrics,
    Traces,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Alert {
    pub metric: String,
    pub operator: AlertOperator,
    pub threshold: f64,
    pub window_s: u32,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum AlertOperator {
    #[serde(rename = ">")]
    Gt,
    #[serde(rename = ">=")]
    Gte,
    #[serde(rename = "<")]
    Lt,
    #[serde(rename = "<=")]
    Lte,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct FirewallConfig {
    pub applies_to: Vec<String>,
    pub default_policy: NetworkAction,
    #[serde(default)]
    pub rules: Vec<NetworkRule>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Certificate {
    pub id: String,
    pub common_name: String,
    #[serde(default)]
    pub sans: Vec<String>,
    pub issued_at_s: i64,
    pub expires_at_s: i64,
    pub trusted: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Edge {
    pub id: String,
    pub kind: EdgeKind,
    pub from: String,
    pub to: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub port: Option<u16>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum EdgeKind {
    Request,
    Dependency,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Layout {
    #[serde(default)]
    pub zones: BTreeMap<String, ZoneLayout>,
    #[serde(default)]
    pub items: BTreeMap<String, ItemLayout>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ZoneLayout {
    pub x: f64,
    pub y: f64,
    pub w: f64,
    pub h: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ItemLayout {
    pub x: f64,
    pub y: f64,
}

/// Document limits. Defaults match the published L3 schema.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Limits {
    #[serde(default = "default_max_services")]
    pub max_services: u32,
    #[serde(default = "default_max_zones")]
    pub max_zones: u32,
    #[serde(default = "default_max_nodes")]
    pub max_nodes: u32,
    #[serde(default = "default_max_edges")]
    pub max_edges: u32,
    #[serde(default = "default_max_rules_per_zone")]
    pub max_rules_per_zone: u32,
}

impl Default for Limits {
    fn default() -> Self {
        Self {
            max_services: default_max_services(),
            max_zones: default_max_zones(),
            max_nodes: default_max_nodes(),
            max_edges: default_max_edges(),
            max_rules_per_zone: default_max_rules_per_zone(),
        }
    }
}

const fn default_max_services() -> u32 {
    50
}

const fn default_max_zones() -> u32 {
    5
}

const fn default_max_nodes() -> u32 {
    20
}

const fn default_max_edges() -> u32 {
    500
}

const fn default_max_rules_per_zone() -> u32 {
    50
}
