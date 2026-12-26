//! Deterministic L1 request-flow tests for the topology engine.

use koncet_domain::topology::{
    Certificate, Component, Listener, ListenerProtocol, NetworkAction, Topology,
};
use koncet_domain::{ProjectId, RunId, TimestampUtc};
use koncet_sim::{
    RequestOutcome, TopologyEngine, TopologyFault, TopologyFaultKind, TopologyInputs,
    TopologyOutput, TopologyRunConfig, TopologyRunStatus,
};

fn topology() -> Topology {
    Topology::from_json(include_str!("fixtures/topology_l1.json")).unwrap()
}

fn fixed_ids() -> (RunId, ProjectId) {
    (
        RunId::parse("00000000-0000-0000-0000-000000000001").unwrap(),
        ProjectId::parse("00000000-0000-0000-0000-000000000002").unwrap(),
    )
}

fn inputs(topology: Topology, config: TopologyRunConfig) -> TopologyInputs {
    let (run_id, project_id) = fixed_ids();
    TopologyInputs {
        run_id,
        project_id,
        topology,
        seed: 42,
        started_at: TimestampUtc::from_millis(1_700_000_000_000),
        app_version: "0.4.0".to_string(),
        engine_version: "0.4.0".to_string(),
        config,
    }
}

fn run(topology: Topology, config: TopologyRunConfig) -> TopologyOutput {
    let mut engine = TopologyEngine::start(inputs(topology, config)).unwrap();
    engine.run_to_completion(100_000);
    engine.into_output()
}

fn short_config() -> TopologyRunConfig {
    TopologyRunConfig {
        max_sim_seconds: 3,
        requests_per_second: 10,
        warmup_ms: 200,
        faults: Vec::new(),
    }
}

#[test]
fn healthy_flow_is_deterministic() {
    let output = run(topology(), short_config());

    assert!(output.snapshot.counters.requests > 0);
    assert_eq!(output.snapshot.counters.failed, 0);
    assert!(output.snapshot.counters.succeeded > 0);
    assert!(output.snapshot.counters.cache_hits > 0);
    assert!(output.snapshot.counters.cache_misses > 0);
    assert!(output.snapshot.counters.db_queries > 0);
    assert_eq!(output.snapshot.services[0].healthy_instances, 2);
    assert!(output.requests.iter().all(|request| request.status == 200));
    assert!(output
        .requests
        .iter()
        .any(|request| request.hops.iter().any(|hop| hop.outcome == "miss")));
    assert!(output
        .requests
        .iter()
        .any(|request| request.outcome == RequestOutcome::CacheHit));

    let second = run(topology(), short_config());
    assert_eq!(output, second);
}

#[test]
fn service_down_produces_503_and_recovers() {
    let mut config = short_config();
    config.faults = vec![TopologyFault {
        at_ms: 1_000,
        duration_ms: 1_000,
        kind: TopologyFaultKind::ServiceDown,
        target: "svc_api".to_string(),
        value: None,
    }];
    let output = run(topology(), config);

    assert!(output
        .requests
        .iter()
        .any(|request| request.status == 503 && request.at_ms >= 1_000 && request.at_ms < 2_000));
    assert!(output
        .requests
        .iter()
        .any(|request| request.status == 200 && request.at_ms >= 2_000));
    assert_eq!(
        output
            .events
            .iter()
            .filter(|event| event.event_type == "fault.applied")
            .count(),
        1
    );
}

#[test]
fn database_latency_increases_request_latency() {
    let mut topology = topology();
    for component in &mut topology.components {
        if let Component::Cache { config, .. } = component {
            config.default_ttl_s = 0;
        }
    }
    let mut config = short_config();
    config.faults = vec![TopologyFault {
        at_ms: 1_000,
        duration_ms: 1_000,
        kind: TopologyFaultKind::DatabaseLatency,
        target: "cmp_db".to_string(),
        value: Some(200.0),
    }];
    let output = run(topology, config);

    assert!(output.requests.iter().any(|request| request.at_ms >= 1_000
        && request.at_ms < 2_000
        && request.latency_ms >= 200));
    assert!(output.snapshot.counters.db_queries > 0);
}

#[test]
fn node_down_marks_all_instances_unhealthy() {
    let mut config = short_config();
    config.faults = vec![TopologyFault {
        at_ms: 1_000,
        duration_ms: 1_000,
        kind: TopologyFaultKind::NodeDown,
        target: "node_app".to_string(),
        value: None,
    }];
    let output = run(topology(), config);

    assert!(output
        .requests
        .iter()
        .any(|request| request.status == 503 && request.at_ms >= 1_000 && request.at_ms < 2_000));
    assert!(output
        .requests
        .iter()
        .any(|request| request.status == 200 && request.at_ms >= 2_000));
    assert_eq!(output.snapshot.services[0].healthy_instances, 2);
    assert!(output.snapshot.counters.failed > 0);
}

#[test]
fn firewall_denial_blocks_requests() {
    let mut topology = topology();
    let zone = topology
        .zones
        .iter_mut()
        .find(|zone| zone.id == "zone_public")
        .unwrap();
    zone.network.rules.clear();
    zone.network.default_ingress = NetworkAction::Deny;

    let output = run(topology, short_config());
    assert!(output.snapshot.counters.blocked > 0);
    assert!(output
        .requests
        .iter()
        .any(|request| request.status == 403 && request.outcome == RequestOutcome::Blocked));
}

#[test]
fn run_completes_at_the_limit() {
    let mut config = short_config();
    config.max_sim_seconds = 1;
    let output = run(topology(), config);
    assert_eq!(output.snapshot.status, TopologyRunStatus::Completed);
    assert_eq!(output.snapshot.clock_ms, 1_000);
}

#[test]
fn cache_flush_forces_a_miss() {
    let mut config = short_config();
    config.faults = vec![TopologyFault {
        at_ms: 1_500,
        duration_ms: 50,
        kind: TopologyFaultKind::CacheFlush,
        target: "cmp_cache".to_string(),
        value: None,
    }];
    let output = run(topology(), config);
    assert!(output.snapshot.counters.cache_misses >= 2);
    assert!(output
        .requests
        .iter()
        .any(|request| request.at_ms >= 1_500 && request.outcome == RequestOutcome::Served));
}

#[test]
fn service_rate_limit_returns_429() {
    let mut topology = topology();
    topology.services[0].rate_limit_rps = Some(1);
    let output = run(topology, short_config());
    assert!(output
        .requests
        .iter()
        .any(|request| request.status == 429 && request.outcome == RequestOutcome::RateLimited));
}

#[test]
fn certificate_expiry_fault_returns_tls_failure() {
    let mut topology = topology();
    topology.certificates.push(Certificate {
        id: "cert_starter".to_string(),
        common_name: "api.test.koncet.local".to_string(),
        sans: Vec::new(),
        issued_at_s: 0,
        expires_at_s: 86_400,
        trusted: true,
    });
    for component in &mut topology.components {
        if let Component::LoadBalancer { config, .. } = component {
            config.listeners = vec![Listener {
                port: 443,
                protocol: ListenerProtocol::Https,
                certificate_id: Some("cert_starter".to_string()),
            }];
        }
    }
    let mut config = short_config();
    config.faults = vec![TopologyFault {
        at_ms: 1_000,
        duration_ms: 500,
        kind: TopologyFaultKind::CertificateExpiry,
        target: "cert_starter".to_string(),
        value: None,
    }];
    let output = run(topology, config);
    assert!(output.requests.iter().any(|request| {
        request.at_ms >= 1_000
            && request.at_ms < 1_500
            && request.status == 495
            && request.outcome == RequestOutcome::TlsFailure
    }));
}

#[test]
fn cache_component_is_wired_from_dependency_edges() {
    let topology = topology();
    let cache = topology
        .components
        .iter()
        .find(|component| matches!(component, Component::Cache { .. }))
        .unwrap();
    assert_eq!(cache.id(), "cmp_cache");
    let db = topology
        .components
        .iter()
        .find(|component| matches!(component, Component::Database { .. }))
        .unwrap();
    assert_eq!(db.id(), "cmp_db");
}
