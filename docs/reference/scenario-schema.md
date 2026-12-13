# Scenario Schema — v2

> **Status:** Baseline v2 · **Date:** 2026-12-12 · **Applies to:** L1–L3  
> **Implementation status:** v2 is implemented in `koncet-domain` with canonical JSON and hashing. Curated scenarios run against the L1 engine; health, uptime, error rate, latency p95, and throughput objectives are evaluated. Recovery-time, cost, and mid-run interventions remain deferred. v1 scenarios stay read-only for new authoring.
> **Related:** [Topology schema v1](topology-schema.md) · [PRD](../product/prd.md) · [Simulation engine](../architecture/simulation-engine.md)

## 1. Purpose

A **scenario** is a topology plus a purpose: what the user is trying to achieve, what constraints apply, what goes wrong, and how success is measured. It is the unit used by Sandbox presets, the curated scenario library, and the campaign.

A scenario never replaces the topology model. It references or embeds one.

## 2. Relationship to topology and campaign

```text
Topology (reusable)  ──┐
                       ├──> Scenario (purpose + faults + objectives)
Campaign (ordered) ────┘
```

- A **project** owns a topology and may have many scenarios.
- A **scenario** either references a topology in the project (`topology_ref`) or embeds one (`topology`) for portability.
- A **campaign** is an ordered set of scenarios with completion-based progression.
- At run start, the engine snapshots the resolved topology, the scenario, and the seed.

## 3. Document structure

```text
scenario
├── identity: id, name, description, difficulty, tags
├── briefing: what the user sees before starting
├── topology: inline document | topology_ref
├── seed_policy
├── objectives[]
├── constraints
├── faults[]
└── limits
```

## 4. Canonical example

```json
{
  "schema_version": 2,
  "id": "scn_dns_ttl",
  "name": "DNS TTL trap",
  "description": "A stale record keeps traffic on a drained node.",
  "briefing": "Traffic is failing after a node drain. The load balancer looks healthy. Find out why and restore service.",
  "difficulty": "learner",
  "tags": ["dns", "ttl", "routing"],
  "topology_ref": "top_payments",
  "seed_policy": { "mode": "fixed", "seed": 42 },
  "objectives": [
    { "id": "obj_health", "kind": "health", "operator": "==", "target": "healthy", "required": true },
    { "id": "obj_errors", "kind": "error_rate", "operator": "<=", "target": 0.01, "window_s": 60, "required": true },
    { "id": "obj_recovery", "kind": "recovery_time", "operator": "<=", "target_s": 60, "required": false }
  ],
  "constraints": {
    "fixed_topology": false,
    "max_services": 12,
    "max_zones": 3,
    "required_components": ["dns", "load_balancer", "database"],
    "forbidden_components": [],
    "allowed_interventions": ["drain_node", "edit_dns_record", "scale_service", "restart_service"]
  },
  "faults": [
    {
      "id": "f_drain",
      "type": "node_failure",
      "at_s": 30,
      "target_ref": "node_app_1",
      "duration_s": 120
    },
    {
      "id": "f_ttl",
      "type": "dns_record_change",
      "at_s": 35,
      "target_ref": "cmp_dns",
      "params": { "record": "api", "ttl_s": 300 }
    }
  ],
  "limits": {
    "max_simulated_seconds": 600,
    "stop_on_terminal_failure": false,
    "sample_interval_ms": 1000
  }
}
```

## 5. Root field reference

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `schema_version` | integer | yes | `2` for this document. |
| `id` | string | yes | `scn_` prefix, stable, 1–64 chars. |
| `name` | string | yes | 1–80 chars. |
| `description` | string | no | 0–280 chars. |
| `briefing` | string | yes | 1–2,000 chars; shown before start and in the workspace. |
| `difficulty` | enum | yes | `intro`, `learner`, `practitioner`. |
| `tags` | array | no | Lowercase strings; used by the Library filter. |
| `topology` | object | one of | Inline topology document (v1). |
| `topology_ref` | string | one of | ID of a topology in the same project or Library. |
| `seed_policy` | object | yes | See §6. |
| `objectives` | array | yes | At least one. See §7. |
| `constraints` | object | yes | See §8. |
| `faults` | array | no | See §9. |
| `limits` | object | yes | See §10. |

Exactly one of `topology` or `topology_ref` must be present.

## 6. Seed policy

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `mode` | enum | yes | `fixed` or `random`. |
| `seed` | integer | required for `fixed` | 0–2³²−1. |
| `streams` | object | no | Optional named offsets, e.g. `{ "dns": 1, "traffic": 2 }`. |

Rules:

- A fixed seed is recorded with the run and shown in the UI.
- A random seed is generated once at run start and then treated as fixed.
- Reproducibility requires the seed, topology hash, scenario hash, command trace, and engine version.
- Named streams are derived from the base seed; if omitted, the engine uses documented defaults.

## 7. Objectives

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `id` | string | yes | `obj_` prefix. |
| `kind` | enum | yes | See the table below. |
| `operator` | enum | yes | `==`, `>=`, `<=`, `>`, `<`. |
| `target` | number \| string | yes | Meaning depends on `kind`. |
| `target_s` | integer | conditional | Required for `recovery_time`. |
| `window_s` | integer | no | Evaluation window; defaults to the last 60 simulated seconds. |
| `required` | boolean | yes | Required objectives determine completion. |
| `description` | string | no | Shown in the briefing and result. |

| `kind` | Target | Example |
| --- | --- | --- |
| `health` | `healthy` or `degraded` | `{ "kind": "health", "operator": "==", "target": "healthy" }` |
| `uptime` | Fraction 0–1 | `{ "kind": "uptime", "operator": ">=", "target": 0.99 }` |
| `error_rate` | Fraction 0–1 | `{ "kind": "error_rate", "operator": "<=", "target": 0.01 }` |
| `latency_p95` | Milliseconds | `{ "kind": "latency_p95", "operator": "<=", "target": 250 }` |
| `throughput` | Requests per simulated second | `{ "kind": "throughput", "operator": ">=", "target": 100 }` |
| `recovery_time` | Simulated seconds | `{ "kind": "recovery_time", "operator": "<=", "target_s": 60 }` |
| `cost` | Simulated cost units | `{ "kind": "cost", "operator": "<=", "target": 100 }` |

Completion:

- The scenario is **complete** when every `required` objective is met.
- Optional objectives are reported but do not block completion.
- The result shows `met / total` targets, never stars or currency.
- A failed run can still report which objectives were met before termination.

## 8. Constraints

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `fixed_topology` | boolean | yes | If true, the user cannot add or remove entities. |
| `max_services` | integer | no | Must not exceed the topology limit. |
| `max_zones` | integer | no | Must not exceed the topology limit. |
| `required_components` | array | no | Component types that must exist. |
| `forbidden_components` | array | no | Component types that must not exist. |
| `allowed_interventions` | array | no | If present, only these interventions are allowed. |
| `time_limit_s` | integer | no | Hard stop for the scenario; defaults to `limits.max_simulated_seconds`. |

Intervention identifiers: `scale_service`, `restart_service`, `drain_node`, `restore_node`, `toggle_component`, `edit_dns_record`, `expire_certificate`, `renew_certificate`, `inject_fault`, `clear_fault`.

## 9. Fault catalog

| `type` | Target | Parameters | Effect |
| --- | --- | --- | --- |
| `node_failure` | Node | `duration_s` | Node and its instances become unavailable. |
| `zone_failure` | Zone | `duration_s` | All nodes in the zone fail together. |
| `service_crash` | Service | `replicas`, `duration_s` | Selected replicas exit and restart per policy. |
| `service_stall` | Service | `duration_s`, `latency_ms` | Replicas accept but respond slowly. |
| `db_failover` | Database primary | `duration_s` | Primary fails; a replica is promoted if eligible. |
| `db_latency` | Database | `duration_s`, `latency_ms` | Query latency increases. |
| `cache_flush` | Cache | — | All entries are evicted immediately. |
| `dns_record_change` | DNS | `record`, `value`, `ttl_s` | A record changes; resolvers keep stale entries until TTL. |
| `dns_latency` | DNS | `duration_s`, `latency_ms` | Resolution slows down. |
| `cert_expiry` | Certificate | — | Certificate becomes expired. |
| `network_deny` | Zone or firewall | `source`, `port`, `duration_s` | Matching traffic is denied. |
| `network_latency` | Zone | `duration_s`, `latency_ms` | Traffic in the zone gains latency. |
| `queue_backlog` | Queue | `messages` | A burst is enqueued. |
| `object_storage_error` | Object storage | `duration_s`, `error_rate` | Transfers fail at the given rate. |
| `traffic_spike` | Load balancer or service | `duration_s`, `multiplier` | Request volume increases. |

Rules:

- Faults are scheduled by `at_s` (simulated seconds from run start), then by `id` for ties.
- A fault must target an entity that exists in the resolved topology.
- Faults are deterministic; no wall-clock or external randomness is involved.
- Faults may be injected by the user during a run if `allowed_interventions` permits it; the injection is recorded in the command trace.

## 10. Limits

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `max_simulated_seconds` | integer | yes | 1–86,400. |
| `stop_on_terminal_failure` | boolean | yes | If true, a terminal failure ends the run. |
| `sample_interval_ms` | integer | yes | 100–60,000; observability sampling cadence. |
| `max_events` | integer | no | Per-run cap; defaults to the engine cap. |
| `max_log_lines` | integer | no | Per-run cap; defaults to the engine cap. |

## 11. Validation

A scenario is valid only when:

1. `schema_version` is supported.
2. Exactly one of `topology` or `topology_ref` is present.
3. The resolved topology is valid under the topology schema.
4. `objectives` contains at least one entry and every `id` is unique.
5. Every objective has a valid operator for its kind.
6. Every fault targets an existing entity and uses a supported type.
7. `constraints.required_components` and `forbidden_components` do not contradict the topology.
8. `constraints.max_services` and `max_zones` do not exceed the topology limits.
9. `limits.max_simulated_seconds` is at least the latest fault time plus its duration.
10. `seed_policy.seed` is present when mode is `fixed`.
11. No field contains a URL, credential, host path, or external endpoint.

Errors use the same `{ path, code, message }` shape as the topology schema.

## 12. Reproducibility contract

A run is reproducible when all of the following are recorded:

- resolved topology (canonical JSON + hash);
- scenario document (canonical JSON + hash);
- seed and named stream offsets;
- ordered command trace, including interventions;
- engine version and app version;
- fixed task order and deterministic tie-breakers.

Given the same inputs and engine version, the event stream, logs, metrics, objective results, and final health are byte-equivalent under canonical serialisation.

## 13. Migration from v1

The v1 scenario described one service, one proxy route, and an inbound firewall. Migration to v2 maps:

| v1 field | v2 destination |
| --- | --- |
| `service` | `topology.services[0]` with `replicas: 1` |
| `proxy` | `topology.components[]` of type `load_balancer` |
| `firewall` | `topology.zones[0].network` or a `firewall` component |
| `build` | service `source.template` and run limits; build is a service-level detail |
| `faults` | scenario `faults[]` using the catalog in §9 |
| `monitoring` | `topology.components[]` of type `observability` |
| `seed_policy` | scenario `seed_policy` |
| `limits` | scenario `limits` + topology `limits` |

Migration is one-way. A migrated scenario is written as a new document and keeps a reference to its v1 source for audit.

The M1 puzzle schema is archived. M1 turns are represented as v2 scenarios with `fixed_topology: true` and introductory objectives; no direct field-level migration is required.

## 14. Campaign schema — v1

A campaign is an ordered set of scenarios. It does not introduce currency.

```json
{
  "schema_version": 1,
  "id": "camp_foundations",
  "name": "Foundations",
  "description": "From a request path to a diagnosed cascade.",
  "chapters": [
    {
      "id": "ch_requests",
      "name": "Request flow",
      "scenario_ids": ["scn_first_request", "scn_cache_intro"]
    },
    {
      "id": "ch_failure",
      "name": "Failure domains",
      "scenario_ids": ["scn_dns_ttl", "scn_zone_loss"]
    }
  ],
  "progression": {
    "mode": "completion",
    "require_all_targets": true
  }
}
```

Rules:

- Chapters and scenarios are ordered.
- Progression is by completion; replay is always allowed.
- No permanent currency, shop, streak, or leaderboard.
- A campaign references scenarios by ID; it does not embed them.

## 15. Presets

| Preset | Difficulty | Focus |
| --- | --- | --- |
| First request | intro | DNS → LB → service → response |
| Cache or database | intro | Cache TTL and hit ratio |
| Queue backlog | learner | Worker capacity and retry |
| DNS TTL trap | learner | Stale resolution after a drain |
| Database failover | learner | Replica promotion and pool exhaustion |
| Zone loss | practitioner | Blast radius and multi-zone recovery |

Presets are ordinary v2 scenarios and must pass the same validation.
