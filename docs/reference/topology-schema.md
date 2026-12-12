# Topology Schema — v1

> **Status:** Baseline v1 · **Date:** 2026-12-12 · **Applies to:** L1–L3  
> **Related:** [Scenario schema v2](scenario-schema.md) · [Domain model](../architecture/domain-model.md) · [PRD](../product/prd.md)

## 1. Purpose and scope

A **topology document** describes the system the user is simulating: zones, nodes, services, infrastructure components, routes, and certificates. It is the canonical input to the engine and the data behind the canvas.

It is deliberately separate from a **scenario**. A topology answers “what is the system?”; a scenario answers “what are we trying to prove, and what goes wrong?”. The same topology can be used by many scenarios.

The document is:

- **offline** — no external URLs, credentials, or host references;
- **deterministic** — canonical ordering and hashing;
- **portable** — one JSON document, optionally YAML on import/export;
- **versioned** — explicit `schema_version`;
- **layout-independent** — visual positions live in a separate `layout` block.

## 2. Design principles

1. **References, not nesting.** Entities reference each other by stable ID. This keeps diffs readable and avoids deep trees.
2. **Semantics first, layout second.** Moving a node on the canvas never changes the model.
3. **Ordered where order matters.** Routes, firewall rules, and listeners keep document order. Everything else is sorted by ID in canonical form.
4. **No hidden defaults.** Every field that affects the simulation is present or has a documented default.
5. **One document per topology.** No includes, no remote fragments, no environment variables.
6. **Explicit limits.** A topology states its scale limits so import and UI can reject unsafe documents early.

## 3. Canonical example

An L2 topology with DNS, load balancer, API replicas, worker, cache, queue, database with replica, object storage, observability, and three zones.

```json
{
  "schema_version": 1,
  "id": "top_payments",
  "name": "Payments API",
  "description": "Reference L2 topology",
  "metadata": { "tags": ["reference", "l2"] },
  "zones": [
    {
      "id": "zone_edge",
      "name": "Edge",
      "kind": "public",
      "parent_id": null,
      "network": {
        "default_ingress": "deny",
        "rules": [
          { "action": "allow", "protocol": "tcp", "port": 443, "source": "internet" },
          { "action": "allow", "protocol": "tcp", "port": 80, "source": "internet" }
        ]
      }
    },
    {
      "id": "zone_app",
      "name": "Application",
      "kind": "private",
      "parent_id": null,
      "network": {
        "default_ingress": "deny",
        "rules": [
          { "action": "allow", "protocol": "tcp", "port": 8080, "source": "zone_edge" },
          { "action": "allow", "protocol": "tcp", "port": 6379, "source": "zone_app" },
          { "action": "allow", "protocol": "tcp", "port": 5432, "source": "zone_app" }
        ]
      }
    },
    {
      "id": "zone_data",
      "name": "Data",
      "kind": "private",
      "parent_id": null,
      "network": {
        "default_ingress": "deny",
        "rules": [
          { "action": "allow", "protocol": "tcp", "port": 5432, "source": "zone_app" },
          { "action": "allow", "protocol": "tcp", "port": 443, "source": "zone_app" }
        ]
      }
    }
  ],
  "nodes": [
    { "id": "node_app_1", "name": "app-1", "zone_id": "zone_app", "failure_domain": "fd_a",
      "capacity": { "cpu": 8, "memory_mb": 16384 } },
    { "id": "node_app_2", "name": "app-2", "zone_id": "zone_app", "failure_domain": "fd_b",
      "capacity": { "cpu": 8, "memory_mb": 16384 } },
    { "id": "node_data_1", "name": "data-1", "zone_id": "zone_data", "failure_domain": "fd_a",
      "capacity": { "cpu": 8, "memory_mb": 32768 } }
  ],
  "services": [
    {
      "id": "svc_api",
      "name": "api",
      "runtime": "node-22",
      "replicas": 3,
      "placement": { "zone_ids": ["zone_app"], "node_selector": { "failure_domain": "any" } },
      "resources": { "cpu": 0.5, "memory_mb": 512 },
      "ports": [{ "name": "http", "port": 8080, "protocol": "http" }],
      "health": { "path": "/health", "interval_ms": 5000, "timeout_ms": 1000 },
      "restart_policy": "on-failure",
      "source": { "template": "node-http", "entrypoint": "src/server.js" }
    },
    {
      "id": "svc_worker",
      "name": "worker",
      "runtime": "node-22",
      "replicas": 2,
      "placement": { "zone_ids": ["zone_app"], "node_selector": { "failure_domain": "any" } },
      "resources": { "cpu": 0.25, "memory_mb": 256 },
      "ports": [],
      "health": { "path": "/health", "interval_ms": 5000, "timeout_ms": 1000 },
      "restart_policy": "always",
      "source": { "template": "node-worker", "entrypoint": "src/worker.js" }
    }
  ],
  "components": [
    {
      "id": "cmp_dns",
      "type": "dns",
      "name": "dns",
      "placement": { "zone_id": "zone_edge", "node_id": null },
      "config": {
        "zone": "payments.koncet.local",
        "records": [
          { "name": "api", "type": "A", "ttl_s": 30, "target_ref": "cmp_lb" },
          { "name": "www", "type": "CNAME", "ttl_s": 300, "value": "api" }
        ],
        "resolver_cache": { "enabled": true, "max_ttl_s": 300 }
      }
    },
    {
      "id": "cmp_lb",
      "type": "load_balancer",
      "name": "public-lb",
      "placement": { "zone_id": "zone_edge", "node_id": null },
      "config": {
        "listeners": [
          { "port": 443, "protocol": "https", "certificate_id": "cert_main" }
        ],
        "routes": [
          {
            "host": "api.payments.koncet.local",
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
          "timeout_ms": 1000,
          "healthy_threshold": 2,
          "unhealthy_threshold": 3
        }
      }
    },
    {
      "id": "cmp_cache",
      "type": "cache",
      "name": "session-cache",
      "placement": { "zone_id": "zone_app", "node_id": null },
      "config": { "engine": "redis-like", "capacity_mb": 256, "default_ttl_s": 60, "eviction": "lru" }
    },
    {
      "id": "cmp_queue",
      "type": "queue",
      "name": "jobs",
      "placement": { "zone_id": "zone_app", "node_id": null },
      "config": { "capacity": 10000, "visibility_timeout_s": 30, "max_retries": 3, "dead_letter": true }
    },
    {
      "id": "cmp_db_primary",
      "type": "database",
      "name": "primary",
      "placement": { "zone_id": "zone_data", "node_id": "node_data_1" },
      "config": {
        "engine": "postgres-like",
        "storage_gb": 20,
        "pool": { "max_connections": 20, "acquire_timeout_ms": 500 },
        "read_write_split": true
      }
    },
    {
      "id": "cmp_db_replica",
      "type": "database",
      "name": "replica",
      "placement": { "zone_id": "zone_data", "node_id": null },
      "config": {
        "engine": "postgres-like",
        "storage_gb": 20,
        "replica_of": "cmp_db_primary",
        "pool": { "max_connections": 20, "acquire_timeout_ms": 500 }
      }
    },
    {
      "id": "cmp_bucket",
      "type": "object_storage",
      "name": "media",
      "placement": { "zone_id": "zone_data", "node_id": null },
      "config": { "capacity_gb": 100, "bandwidth_mbps": 50, "error_rate": 0.001 }
    },
    {
      "id": "cmp_obs",
      "type": "observability",
      "name": "observability",
      "placement": { "zone_id": "zone_data", "node_id": null },
      "config": {
        "signals": ["logs", "metrics", "traces"],
        "retention_s": 3600,
        "alerts": [
          { "metric": "http_error_rate", "operator": ">", "threshold": 0.05, "window_s": 60 }
        ]
      }
    },
    {
      "id": "cmp_fw",
      "type": "firewall",
      "name": "edge-firewall",
      "placement": { "zone_id": "zone_edge", "node_id": null },
      "config": {
        "applies_to": ["zone_edge"],
        "default_policy": "deny",
        "rules": [
          { "action": "allow", "protocol": "tcp", "port": 443, "source": "internet" },
          { "action": "allow", "protocol": "tcp", "port": 80, "source": "internet" }
        ]
      }
    }
  ],
  "certificates": [
    {
      "id": "cert_main",
      "common_name": "api.payments.koncet.local",
      "sans": ["www.payments.koncet.local"],
      "issued_at_s": 0,
      "expires_at_s": 7776000,
      "trusted": true
    }
  ],
  "edges": [
    { "id": "e_lb_api", "kind": "request", "from": "cmp_lb", "to": "svc_api", "port": 8080 },
    { "id": "e_api_cache", "kind": "dependency", "from": "svc_api", "to": "cmp_cache" },
    { "id": "e_api_db", "kind": "dependency", "from": "svc_api", "to": "cmp_db_primary" },
    { "id": "e_api_bucket", "kind": "dependency", "from": "svc_api", "to": "cmp_bucket" },
    { "id": "e_worker_queue", "kind": "dependency", "from": "svc_worker", "to": "cmp_queue" },
    { "id": "e_worker_db", "kind": "dependency", "from": "svc_worker", "to": "cmp_db_primary" },
    { "id": "e_replica", "kind": "dependency", "from": "cmp_db_replica", "to": "cmp_db_primary" },
    { "id": "e_obs", "kind": "dependency", "from": "cmp_obs", "to": "svc_api" }
  ],
  "layout": {
    "zones": {
      "zone_edge": { "x": 0, "y": 0, "w": 360, "h": 360 },
      "zone_app": { "x": 400, "y": 0, "w": 520, "h": 520 },
      "zone_data": { "x": 960, "y": 0, "w": 520, "h": 520 }
    },
    "items": {
      "cmp_dns": { "x": 40, "y": 80 },
      "cmp_lb": { "x": 40, "y": 200 },
      "cmp_fw": { "x": 200, "y": 200 },
      "svc_api": { "x": 460, "y": 80 },
      "svc_worker": { "x": 460, "y": 280 },
      "cmp_cache": { "x": 700, "y": 80 },
      "cmp_queue": { "x": 700, "y": 280 },
      "cmp_db_primary": { "x": 1020, "y": 80 },
      "cmp_db_replica": { "x": 1200, "y": 80 },
      "cmp_bucket": { "x": 1020, "y": 260 },
      "cmp_obs": { "x": 1200, "y": 260 }
    }
  },
  "limits": { "max_services": 50, "max_zones": 5, "max_nodes": 20, "max_edges": 500 }
}
```

## 4. Root field reference

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `schema_version` | integer | yes | `1` for this document. |
| `id` | string | yes | Stable ID, `top_` prefix, 1–64 chars, `[a-z0-9_-]`. |
| `name` | string | yes | 1–80 chars. |
| `description` | string | no | 0–280 chars. |
| `metadata` | object | no | `tags` array, optional display metadata. |
| `zones` | array | yes | At least one. Ordered by `id` in canonical form. |
| `nodes` | array | yes | At least one. |
| `services` | array | yes | May be empty only for a pure-infrastructure topology. |
| `components` | array | yes | May be empty. |
| `certificates` | array | no | Required only if a listener references one. |
| `edges` | array | yes | May be empty. |
| `layout` | object | no | Missing entries are auto-laid out deterministically. |
| `limits` | object | no | Defaults apply; explicit limits are validated. |

## 5. Entity reference

### 5.1 Zone

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `id` | string | yes | `zone_` prefix. |
| `name` | string | yes | Display name. |
| `kind` | enum | yes | `public`, `private`, `data`, `management`. |
| `parent_id` | string \| null | yes | Must reference a zone; hierarchy must be acyclic. |
| `network` | object | yes | `default_ingress`: `allow` or `deny`; `rules` array. |

Network rule:

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `action` | enum | yes | `allow` or `deny`. |
| `protocol` | enum | yes | `tcp`, `udp`, `http`, `https`, `any`. |
| `port` | integer | no | 1–65535; omitted for `any`. |
| `source` | string | yes | `internet`, a zone ID, a component ID, a service ID, or `any`. |

Rules are evaluated in order; the first match wins. The zone default applies when no rule matches.

### 5.2 Node

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `id` | string | yes | `node_` prefix. |
| `name` | string | yes | Display name. |
| `zone_id` | string | yes | Must reference a zone. |
| `failure_domain` | string | yes | Groups nodes that fail together. |
| `capacity` | object | yes | `cpu` (cores, number) and `memory_mb` (integer). |

### 5.3 Service

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `id` | string | yes | `svc_` prefix. |
| `name` | string | yes | Display name; unique within the topology. |
| `runtime` | string | yes | Simulated runtime label, e.g. `node-22`, `python-312`, `go-123`. |
| `replicas` | integer | yes | 1–50. |
| `placement` | object | yes | `zone_ids` (array) and `node_selector` (object). |
| `resources` | object | yes | `cpu` (cores per replica) and `memory_mb` (per replica). |
| `ports` | array | yes | May be empty. Each port: `name`, `port`, `protocol`. |
| `health` | object | yes | `path`, `interval_ms`, `timeout_ms`. |
| `restart_policy` | enum | yes | `no`, `on-failure`, `always`. |
| `source` | object | no | `template` and `entrypoint`; inert display metadata. |

`node_selector` keys: `failure_domain` (`any` or a specific value), `node_id` (optional exact placement), `labels` (optional map). The engine places replicas deterministically and spreads them across failure domains when possible.

### 5.4 Component (common)

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `id` | string | yes | `cmp_` prefix. |
| `type` | enum | yes | See §6. |
| `name` | string | yes | Display name. |
| `placement` | object | yes | `zone_id` required; `node_id` optional. |
| `config` | object | yes | Type-specific; see §6. |

### 5.5 Certificate

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `id` | string | yes | `cert_` prefix. |
| `common_name` | string | yes | Must end in `.koncet.local`. |
| `sans` | array | no | Additional names; same suffix rule. |
| `issued_at_s` | integer | yes | Simulated seconds relative to run start. |
| `expires_at_s` | integer | yes | Must be greater than `issued_at_s`. |
| `trusted` | boolean | yes | Whether the simulated client trusts the chain. |

### 5.6 Edge

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `id` | string | yes | `e_` prefix. |
| `kind` | enum | yes | `request` or `dependency`. |
| `from` | string | yes | Entity ID. |
| `to` | string | yes | Entity ID. |
| `port` | integer | no | Required for `request` when the target has multiple ports. |

Semantics:

- `request` means traffic enters `from` and is routed to `to`.
- `dependency` means `from` depends on `to` (`from` uses `to`).
- A dependency is not automatically a request path; the engine evaluates the request path from entry points.
- Network policy is not an edge; it is derived from zone rules and firewall components.

### 5.7 Layout

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `zones` | object | no | Map of zone ID to `{ x, y, w, h }`. |
| `items` | object | no | Map of entity ID to `{ x, y }`. |

Layout values are display-only. They are never part of the topology hash used for determinism.

## 6. Component types

| `type` | Purpose |
| --- | --- |
| `dns` | Name resolution, records, TTL, resolver cache. |
| `load_balancer` | Listeners, routes, health checks, TLS termination. |
| `cache` | TTL, capacity, eviction, hit/miss. |
| `database` | Pool, latency, read/write split, replicas. |
| `queue` | Backlog, visibility timeout, retries, dead-letter. |
| `object_storage` | Capacity, bandwidth, error rate. |
| `observability` | Signals, retention, alerts. |
| `firewall` | Shared rules applied to zones. |

### 6.1 `dns`

```json
{
  "zone": "payments.koncet.local",
  "records": [
    { "name": "api", "type": "A", "ttl_s": 30, "target_ref": "cmp_lb" },
    { "name": "www", "type": "CNAME", "ttl_s": 300, "value": "api" }
  ],
  "resolver_cache": { "enabled": true, "max_ttl_s": 300 }
}
```

- `zone` must end in `.koncet.local`.
- `A` records require `target_ref`; `CNAME` records require `value` (a name within the zone).
- `ttl_s` is 0–86400.
- Resolution latency is derived from the record and cache state, not configured per record.

### 6.2 `load_balancer`

| Field | Notes |
| --- | --- |
| `listeners[]` | `port`, `protocol` (`http`/`https`), optional `certificate_id`. |
| `routes[]` | `host`, `path`, `upstream_ref`, `upstream_port`, `timeout_ms`, `retries`. Order matters. |
| `health_check` | `path`, `interval_ms`, `timeout_ms`, `healthy_threshold`, `unhealthy_threshold`. |

Routes are matched by host then longest path prefix. The first match wins.

### 6.3 `cache`

| Field | Notes |
| --- | --- |
| `engine` | Simulated label, e.g. `redis-like`, `memcached-like`. |
| `capacity_mb` | Positive integer. |
| `default_ttl_s` | 0–86400. |
| `eviction` | `lru`, `lfu`, `random`, `none`. |

### 6.4 `database`

| Field | Notes |
| --- | --- |
| `engine` | Simulated label, e.g. `postgres-like`. |
| `storage_gb` | Positive integer. |
| `pool.max_connections` | Positive integer. |
| `pool.acquire_timeout_ms` | Positive integer. |
| `read_write_split` | Boolean; requires at least one replica. |
| `replica_of` | Component ID of another database; null for a primary. |

A replica inherits the primary's engine and storage baseline; explicit overrides are allowed.

### 6.5 `queue`

| Field | Notes |
| --- | --- |
| `capacity` | Maximum messages. |
| `visibility_timeout_s` | Positive integer. |
| `max_retries` | 0–20. |
| `dead_letter` | Boolean. |

### 6.6 `object_storage`

| Field | Notes |
| --- | --- |
| `capacity_gb` | Positive integer. |
| `bandwidth_mbps` | Positive number. |
| `error_rate` | 0–1. |

### 6.7 `observability`

| Field | Notes |
| --- | --- |
| `signals` | Subset of `logs`, `metrics`, `traces`. |
| `retention_s` | Positive integer. |
| `alerts[]` | `metric`, `operator` (`>`, `>=`, `<`, `<=`), `threshold`, `window_s`. |

### 6.8 `firewall`

| Field | Notes |
| --- | --- |
| `applies_to` | Array of zone IDs. |
| `default_policy` | `allow` or `deny`. |
| `rules[]` | Same shape as zone network rules. Firewall rules are evaluated before zone rules. |

## 7. Validation

A document is valid only when all of these hold:

1. `schema_version` is supported.
2. IDs are unique, correctly prefixed, and match the allowed character set.
3. Every reference (`zone_id`, `parent_id`, `placement.zone_id`, `placement.node_id`, `upstream_ref`, `replica_of`, `target_ref`, `certificate_id`, edge endpoints, `applies_to`) resolves.
4. The zone hierarchy is acyclic.
5. At least one entry point exists: a public listener or a service reachable from the internet through a zone rule.
6. Every service has `replicas >= 1` and at least one placement zone.
7. Ports are 1–65535; a service's ports are unique; two services on the same node do not claim the same port.
8. DNS names and certificate names end in `.koncet.local`.
9. A TLS listener references an existing certificate; `expires_at_s > issued_at_s`.
10. `read_write_split` has at least one replica; `replica_of` points to a primary.
11. Edge endpoints are not self-references; request edges target a routable upstream.
12. `limits` are respected: services, zones, nodes, edges, and rules.
13. No field contains a URL, credential, host path, or external endpoint.

Errors are returned as a list of `{ path, code, message }`, where `path` is a JSON Pointer. The UI links each error to the node, field, or edge.

## 8. Canonicalisation and hashing

- Serialise JSON with sorted object keys.
- Sort `zones`, `nodes`, `services`, `components`, `certificates`, and `edges` by `id`.
- Sort `metadata.tags` and `certificates.sans` lexicographically.
- Preserve order for `listeners`, `routes`, `records`, `rules`, and `alerts`.
- Omit `layout` from the semantic hash.
- Hash the canonical JSON with SHA-256; store the hash with every run snapshot.

Two documents with the same semantic content and different layout must produce the same hash. Two documents with different rule order must produce different hashes.

## 9. Import and export

- Accept JSON and YAML; convert YAML to JSON before validation.
- Reject unknown top-level fields in strict mode; warn in permissive mode.
- Export writes canonical JSON by default; YAML is an option.
- Import never mutates the current topology until validation succeeds.
- A failed import leaves the Library unchanged.

## 10. Versioning and migration

- `schema_version` is an integer. Unknown versions are rejected with a clear message.
- Migrations are append-only and covered by fixture tests.
- A v1 document is never mutated in place; a new version is written.
- The run snapshot stores the exact document and schema version used.
- Future versions may add fields; unknown fields are preserved on round-trip in permissive mode.

## 11. Limits and presets

Default limits:

| Limit | Default | L1 | L2 | L3 |
| --- | ---: | ---: | ---: | ---: |
| Services | 50 | 5 | 12 | 50 |
| Zones | 5 | 1 | 3 | 5 |
| Nodes | 20 | 1 | 6 | 20 |
| Edges | 500 | 50 | 200 | 500 |
| Rules per zone | 50 | 20 | 50 | 50 |

Presets shipped with the app:

- **Web + DB** — one public zone, one private zone, LB, two API replicas, one database.
- **Queue + Worker** — API, queue, two workers, one database.
- **Multi-tier** — DNS, LB, API, cache, database with replica, object storage, observability.
- **Blank** — one zone, one node, no services.

The seeded generator uses these presets as building blocks and must respect the same validation rules.
