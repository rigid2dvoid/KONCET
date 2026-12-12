# Puzzle Turn Schema — M1

> **Status:** Archived (historical) · **Puzzle schema version:** 2  
> **Last updated:** 2026-12-12  
> **Superseded by:** [Scenario schema v2](scenario-schema.md) for product use; M1 remains an introductory tutorial scenario.  
> **Related:** [ADR-0009](../architecture/adr/0009-puzzle-composition-layer.md) · [ADR-0010](../architecture/adr/0010-infrastructure-simulation-scope.md) · [Domain model](../architecture/domain-model.md) · [Simulation engine](../architecture/simulation-engine.md)

> **Archive note:** This document describes the M1 composition turn as shipped in `v0.3.0`. It is retained for reference and migration. New work uses the [topology schema](topology-schema.md) and [scenario schema v2](scenario-schema.md); `Shared Fate` is represented as an introductory scenario with `fixed_topology: true`.

This document describes the authored turn document used by the M1 composition layer. It is
separate from the deployment [scenario schema](scenario-schema.md) and does not replace it.

The canonical fixture is
[`crates/koncet-app/assets/m1_shared_fate.json`](../../crates/koncet-app/assets/m1_shared_fate.json).
Schema version `2` is strict: unknown fields are rejected.

## 1. Root

```json
{
  "schema_version": 2,
  "seed": "6641770497",
  "turn": { "index": 1, "title": "Shared Fate", "resolve_seconds": 120 },
  "point_allowance": 80,
  "pieces": [],
  "sockets": {},
  "point_costs": { "ops_per_128mb": 5 },
  "events": [],
  "targets": { "uptime": 7500, "flow": 7500, "points_left": 25 }
}
```

| Field | Type | Rules |
| --- | --- | --- |
| `schema_version` | integer | Exactly `2` |
| `seed` | decimal string | Non-empty, digits only |
| `turn.index` | integer | ≥ 1 |
| `turn.title` | string | 1–80 characters after trim |
| `turn.resolve_seconds` | integer | 1–3600 |
| `point_allowance` | integer | 1–10000; reset each turn |
| `pieces` | array | 1–32 |
| `sockets` | object | Runtime, ports, memory, database |
| `point_costs.ops_per_128mb` | integer | 1–1000 |
| `events` | array | At most 8 |
| `targets.uptime` | basis points | 0–10000 |
| `targets.flow` | basis points | 0–10000 |
| `targets.points_left` | integer | ≤ point allowance |

## 2. Piece

```json
{
  "id": "auth",
  "name": "Auth Service",
  "weight": 90,
  "needs": {
    "runtime": "R2",
    "port": 8080,
    "memory_mb": 384,
    "database": "required"
  }
}
```

- `id`: 1–64 lowercase letters, digits, `-`, `_`; unique within the turn.
- `weight`: 1–100. The UI displays `weight / 100`.
- `needs.runtime`: version label matched against a runtime socket.
- `needs.port`: optional preferred port; `null` means no inbound port.
- `needs.memory_mb`: 16–16384.
- `needs.database`: `required` or `none`.

A piece with no bindings is **offline**, which is valid. A piece with some but not all required
bindings is an invalid partial placement.

## 3. Sockets

### Runtime

```json
{ "id": "rt-r2", "version": "R2", "capacity": 1, "active": false, "install_points": 15 }
```

`active=false` requires an install action. Version must match the piece need.

### Port

```json
{ "id": "port-8080", "port": 8080 }
```

One socket serves at most one piece. Port numbers are unique within the socket set.

### Memory

```json
{ "id": "mem-main", "capacity_mb": 1024,
  "upgrade": { "mb": 256, "points": 20, "max": 1 } }
```

A memory upgrade is an optional install action. The allocator checks total placed memory
against the active capacity.

### Database

```json
{ "id": "db-shared", "mode": "shared", "capacity": 3, "active": true, "points": 0 }
```

`shared` sockets create correlated failure. `dedicated` sockets have capacity 1 and isolate one
piece. Inactive database sockets require a rental install.

## 4. Events

```json
{ "kind": "traffic_surge", "id": "traffic-surge", "target": "catalog",
  "start_s": 20, "end_s": 50, "offered_percent": 150 }
```

```json
{ "kind": "db_latency_spike", "id": "db-spike", "target": "db-shared",
  "start_s": 60, "end_s": 120, "availability_percent": 30 }
```

- `start_s < end_s <= turn.resolve_seconds`.
- `offered_percent` is 100–1000.
- `availability_percent` is 1–100.
- Targets must reference an existing piece or database socket.

## 5. Loadout

```json
{
  "installs": [
    { "kind": "runtime", "socket": "rt-r2" },
    { "kind": "database", "socket": "db-dedicated" }
  ],
  "bindings": [
    { "piece": "auth", "need": "database", "socket": "db-dedicated" }
  ],
  "layout": { "auth": { "x": 3000, "y": 2000 } }
}
```

- Install kinds: `runtime`, `memory_upgrade`, `database`.
- Need kinds: `runtime`, `port`, `memory`, `database`.
- `layout` is normalized `0..10000` presentation data. It is **not** part of resolution and must
  never affect meters or validation.

## 6. Validation codes

The allocator returns structured issues with stable codes:

| Code | Meaning |
| --- | --- |
| `runtime_version_mismatch` | Socket version does not match the piece need |
| `runtime_inactive` | Runtime socket is not installed/active |
| `runtime_capacity` | Runtime socket is over capacity |
| `port_conflict` | One port socket bound to more than one piece |
| `memory_capacity` | Placed memory exceeds active capacity |
| `database_capacity` | Database socket is over capacity |
| `database_inactive` | Database socket is not active/rented |
| `incomplete_binding` | A required need is missing |
| `duplicate_binding` | More than one binding for the same need |
| `unexpected_binding` | Binding for a need the piece does not declare |
| `unknown_piece` / `unknown_socket` | Reference does not exist |
| `points_exceeded` | Loadout spends more than the turn allowance |
| `already_active` / `duplicate_install` | Install action repeats an active or existing socket |
| `no_upgrade` / `upgrade_exhausted` | Memory socket cannot upgrade further |
| `not_rentable` | Database socket is not a dedicated rental |
| `unknown_repair` | Repair id is not in the diagnosis report |

## 7. Persistence

M1 keeps the turn, loadout, result, and diagnosis in memory. The schema above is the
in-memory contract and the canonical fixture; it is not yet a SQLite table. Persistence is
deferred until the M1 playtest gate passes. See
[Data model §13](../architecture/data-model.md#13-m1-composition-state-in-memory).
