# Domain Model

> **Status:** Baseline v2 — infrastructure simulation · **Applies to:** L1–L3 · **Date:** 2026-12-12  
> **Related:** [Simulation engine](simulation-engine.md) · [Data model](data-model.md) · [Topology schema](../reference/topology-schema.md) · [Scenario schema v2](../reference/scenario-schema.md)

## 0. v2 direction — infrastructure simulation

KONCET models a **topology**, not a single deployment pipeline. The aggregates below are normative for L1–L3. Sections 1–7 are the historical `v0.1.0`–`v0.3.0` single-service model, retained for migration and implementation detail; where they conflict with this section, this section wins.

### 0.1 Aggregates

| Aggregate | Identity | Owned by | Key invariants |
| --- | --- | --- | --- |
| **Project** | `prj_` | — | Owns one topology and many scenarios |
| **Topology** | `top_` | Project / Library | Versioned; references resolve; zone hierarchy acyclic |
| **Zone** | `zone_` | Topology | One parent at most; failure-domain grouping |
| **Node** | `node_` | Topology | Belongs to one zone; has capacity |
| **Service** | `svc_` | Topology | Replicas ≥ 1; placement valid; ports unique per node |
| **Instance** | `inst_` | Run | One replica on one node; derives from a service |
| **Component** | `cmp_` | Topology | Type-specific config valid; placement valid |
| **Edge** | `e_` | Topology | Endpoints exist; request edges are routable |
| **Certificate** | `cert_` | Topology | Validity window; `.koncet.local` names |
| **Scenario** | `scn_` | Project / Library | Resolves one topology; objectives and faults valid |
| **Campaign** | `camp_` | Library | Ordered chapters and scenarios; completion-based |
| **Run** | `run_` | Project | One active run; immutable snapshots; deterministic trace |
| **Snapshot** | — | Run | Topology + scenario + seed + versions at start |
| **Intervention** | `int_` | Run | Ordered; recorded in the command trace |
| **Diagnosis** | `dia_` | Run | Evidence-linked; derived, not hand-written |
| **Request** | `req_` | Run | Deterministic path, status, latency, outcome |

### 0.2 Invariants

1. **One active run.** At most one run is `running` or `paused` across the application.
2. **Immutable snapshots.** A run never reads live topology or scenario documents after start.
3. **Stable IDs.** IDs are unique within their scope and never reused after deletion.
4. **Resolved references.** Every reference in a valid document resolves; the engine rejects a run otherwise.
5. **Placement.** An instance belongs to exactly one node; a component belongs to one zone and optionally one node.
6. **Port uniqueness.** Two instances on the same node cannot claim the same port.
7. **Derived health.** Health is computed from evidence; it is not an arbitrary stored label.
8. **No real effects.** No host process, socket, file outside XDG, or network call.
9. **Deterministic ordering.** All iteration that affects the event stream uses stable ordering.
10. **Bounded blast radius.** A node or zone failure affects only entities placed there; shared components fail explicitly.

### 0.3 State machines

**Run**

```text
pending → running ⇄ paused → completed
                    ├──────→ failed
                    └──────→ cancelled
```

- `pending`: snapshot created, engine not started.
- `running`: virtual clock advances.
- `paused`: clock stopped; interventions may still be queued.
- `completed`: all objectives evaluated or the time limit reached.
- `failed`: terminal failure reached with `stop_on_terminal_failure`.
- `cancelled`: stopped by the user or by an abnormal exit.

**Instance / service replica**

```text
pending → starting → running → stopping → stopped
              └──────────────→ failed
```

**Node**

```text
healthy ⇄ degraded
   ├─────→ draining → drained
   └─────→ failed
```

**Component**

```text
active ⇄ degraded
   ├────→ failed
   └────→ stopped
```

### 0.4 Mapping from the historical model

| Historical term | v2 term |
| --- | --- |
| Container | Instance of a service on a node |
| Deployment | Service plus its instances and derived health |
| Proxy route | Load-balancer route; one of many |
| Scenario v1 | Migrated to scenario v2 with a topology |
| M1 puzzle turn | Introductory scenario with `fixed_topology: true` |

The historical sections below remain useful for build, container, process, and storage details. They are **not** the v2 scope contract.

## Historical model (v0.1.0–v0.3.0)

> The sections below describe the single-service workbench and the M1 composition layer. They are retained for migration and implementation detail. Where they conflict with §0, §0 wins.

## 1. Modelling principles

- The domain is expressed in pure Rust types with constructors that enforce invariants.
- Identifiers are UUIDv7 values. User-visible names are not identifiers and may change.
- Simulation time (`SimTime`), wall time (`TimestampUtc`), and durations are distinct types;
  they are never represented by untyped integers in domain APIs.
- State changes go through methods returning typed domain errors; persistence stores results,
  not intentions.
- A historical run is immutable. Live runtime objects belong to the active session; persisted
  snapshots are read models.

## 2. Aggregates

### 2.1 Project

Root entity for authoring data.

| Field | Rules |
| --- | --- |
| `id` | UUIDv7, immutable |
| `name` | 1–80 characters after trim; duplicates allowed but discouraged; user can resolve |
| `description` | ≤ 500 characters |
| `template_id` | Known template at creation; informational afterwards |
| `created_at`, `updated_at` | UTC timestamps |
| `archived_at` | Optional; archived projects are read-only for authoring |

Invariants:

- A project owns a virtual source tree and zero or more scenarios.
- Archiving blocks edits and new runs but preserves history and allows unarchive.
- Deletion is explicit, confirmed, and cascades to owned runs, snapshots, scenarios, logs,
  metrics, and events.
- Project name changes never mutate image repository identifiers or historical records.

### 2.2 Source tree

A set of `SourceFile` records with relative POSIX paths.

- Paths are normalised, relative, use `/`, contain no `.`/`..` segments, no empty segments,
  no leading slash, and no NUL. Maximum depth 16.
- Directories are derived, not stored.
- Allowed text files only; binary content is out of scope. Maximum file size 256 KiB,
  maximum 200 files, maximum total 5 MiB.
- One required entrypoint per build profile is validated at run start.
- Editing is autosaved; every run captures a `SourceSnapshot` containing all files and a
  SHA-256 content hash independent of edit order.

### 2.3 Scenario

Versioned configuration aggregate owned by a project.

- Immutable once a run starts; edits create a new revision of the stored scenario.
- `schema_version` is mandatory; unknown future versions are rejected; older supported
  versions are migrated on load in a future release.
- Validation is pure and shared by UI messages and run start.
- Scenarios may be duplicated; duplicates receive new IDs and a copy suffix.
- Deleting a scenario does not alter historical runs because each run stores a full scenario
  snapshot.

### 2.4 Source snapshot

Immutable value object/entity created at run start.

- Contains every file's path, language hint, content, content hash, and byte count.
- Stable content hash: SHA-256 over canonical JSON of sorted `(path, content)` entries.
- Snapshots are never garbage-collected while any run references them; cascade on project
  delete.

### 2.5 Simulation run

Aggregate root for one execution.

| Field | Meaning |
| --- | --- |
| `id` | UUIDv7 |
| `seed` | 63-bit non-negative integer |
| `source_snapshot_id` | Immutable input |
| `scenario_snapshot` | Canonical JSON + schema version |
| `status` | `running`, `paused`, `completed`, `cancelled`, `failed` |
| `result` | `healthy`, `degraded`, `build_failed`, `runtime_failed`, `unknown` |
| `started_at`, `ended_at` | Wall time metadata |
| `sim_duration_ms` | Simulated duration |
| `last_event_seq` | Monotonic sequence integrity |
| `summary` | Final counts and primary reason |
| `app_version`, `engine_version` | Compatibility context |

Rules:

- Exactly one run may be active in `v0.1`; this is an application-level invariant.
- A run starts only after snapshots and metadata are durably written.
- Only `running` can accept commands. Paused runs accept control commands only.
- Terminal status never transitions again.
- Final state and summary are immutable after finalisation.
- A crash-interrupted run is reconciled to `cancelled` with `app_terminated`; it is not
  resumed.

### 2.6 Build

Child entity of a run.

- `BUILD-01..04` stage ordering is fixed in `v0.1`.
- Every stage has `pending|running|succeeded|failed|skipped`.
- On first failure, remaining stages become `skipped`.
- No image may reference a failed or cancelled build.
- A successful build produces exactly one image in `v0.1`.

### 2.7 Simulated image

Immutable entity.

- Repository must match `[a-z0-9][a-z0-9._/-]*`; tag must match a restricted OCI-like tag
  pattern; both are display-level because no registry exists.
- Digest is a full lowercase `sha256:` hex string computed from the canonical image
  manifest; it is conceptually content-addressed but explicitly simulated.
- Layers are ordered and immutable. Layer size and total size are deterministic integers.
- Tags are metadata; an image cannot be mutated or retagged in place in `v0.1`.
- Images are run-scoped in `v0.1`; a project-wide library is deferred.

### 2.8 Container

Runtime child entity, one per deployment in `v0.1`.

| Field | Notes |
| --- | --- |
| `id`, `run_id`, `image_id` | Immutable references |
| `name` | Unique within the run; safe slug |
| `state` | See state machine |
| `health` | `unknown`, `starting`, `healthy`, `unhealthy` |
| `restart_count` | Monotonic non-negative |
| `config` | Resource limits, env, port, restart policy, health check |
| `exit_code` | Optional; simulated |
| `failure_reason` | Stable reason code when failed |

Validation before creation:

- CPU between 50 and 4,000 millicores; memory between 32 MiB and 4 GiB.
- Env keys match `[A-Z_][A-Z0-9_]*`, max 50 entries, value ≤ 4 KiB; total config ≤ 64 KiB.
- Exposed virtual ports 1–65535; one port in `v0.1`.
- Port conflicts with proxy listener or other simulated sockets are rejected.
- Health-check interval 1–60 s, timeout < interval, retries 1–10.

### 2.9 Process

Simulated supervised process inside a container.

- Attempt count and restart timestamps in simulated time.
- The command string is inert display data.
- Exit may be normal (`0`) or failure (non-zero), or caused by a deterministic fault.
- Restart policy exhaustion moves the container to `FAILED`; logs explain why.
- A process is never shared across containers.

### 2.10 Deployment

Read-mostly aggregate describing the service exposed by a run.

- Exactly one deployment per successful build in `v0.1`.
- Links run, image, container, route, and firewall context via the scenario snapshot.
- Status and primary reason are derived from child subsystem state at a tick boundary, then
  persisted as a change event only when different.
- Uptime is accumulated in simulated time while `HEALTHY`; stopping freezes it.

### 2.11 Event and log records

- Domain events are append-only, ordered per run, and immutable.
- `seq` starts at 1, increments by one, and gaps are integrity errors.
- Logs are ordered by an insert identifier and simulated time; they carry a domain source.
- Metrics are samples keyed by run, entity, metric, and simulation timestamp.
- None of these records may be edited in place.

### 2.12 Puzzle turn (v0.3.0)

The composition layer is a separate domain aggregate from the deployment run. It does not
replace or mutate the single-service deployment model.

| Type | Meaning |
| --- | --- |
| `PuzzleTurn` | Authored, immutable turn: seed, metadata, point allowance, pieces, sockets, events, targets, point costs |
| `AppPiece` | A composable application with a slug id, name, weight 1–100, and typed needs |
| `PieceNeeds` | Runtime version, optional port, memory MiB, optional database requirement |
| `SocketSet` | Runtime, port, memory, and database sockets with capacity, activation, and point costs |
| `Loadout` | Player-owned installs, bindings, and canvas layout |
| `Binding` | One piece need mapped to one socket |
| `Allocation` | Validated static result: placed pieces, point spend, memory use, active sockets |
| `TurnResolution` | Deterministic read model: weighted uptime/flow, 0–3 targets, samples, events, primary reason |
| `DiagnosisReport` | Symptom, evidence, hypotheses, repairs, and the correct hypothesis id |
| `DiagnosisOutcome` | Whether a submitted hypothesis was correct and the recommended repair |

Rules:

- A piece is **offline** when it has no bindings. Offline is a legitimate choice; its weight
  still counts in weighted uptime and flow.
- A piece with some but not all required bindings is invalid, not offline.
- Runtime bindings must match the socket version and the socket must be active.
- One port socket serves at most one piece; memory demand is checked against active capacity;
  database bindings are checked against capacity and activation.
- Points are computed per turn from operations plus installs; they are not persisted as a
  balance.
- `layout` exists only for presentation. It is excluded from resolution and from any
  deterministic input hash.
- M1 sessions are in-memory in `koncet-app`; no SQLite table is defined for this aggregate yet.

## 3. State machines

### 3.1 Run

```mermaid
stateDiagram-v2
    [*] --> Running: start (snapshots committed)
    Running --> Paused: pause
    Paused --> Running: resume
    Running --> Completed: stop / duration limit
    Paused --> Completed: stop
    Running --> Failed: fatal engine/runtime terminal
    Paused --> Failed: fatal engine/runtime terminal
    Running --> Cancelled: user cancel or crash reconciliation
    Paused --> Cancelled: user cancel
    Completed --> [*]
    Failed --> [*]
    Cancelled --> [*]
```

`result` is independent: a completed run may be `healthy`, `degraded`, or `build_failed`
(if the operator allowed observation after failure). `v0.1` defaults to stop-on-terminal
failure but supports observing a degraded endpoint until the user stops.

### 3.2 Build stage

```mermaid
stateDiagram-v2
    [*] --> Pending
    Pending --> Running: scheduled
    Pending --> Skipped: earlier stage failed
    Running --> Succeeded: duration elapsed
    Running --> Failed: injected failure
    Succeeded --> [*]
    Failed --> [*]
    Skipped --> [*]
```

### 3.3 Container

```mermaid
stateDiagram-v2
    [*] --> Created: image available
    Created --> Starting: start
    Starting --> Running: process started + initial checks
    Starting --> Failed: start error / timeout
    Running --> Stopping: stop
    Running --> Failed: restarts exhausted / fatal fault
    Stopping --> Stopped: graceful exit
    Stopping --> Stopped: grace period elapsed (forced)
    Stopped --> Starting: start
    Stopped --> Removed: remove
    Failed --> Starting: manual restart
    Failed --> Removed: remove
    Removed --> [*]
```

Forced removal from `Running` is prohibited in the model; stop first. This keeps audit
history comprehensible.

### 3.4 Deployment status

```mermaid
stateDiagram-v2
    [*] --> Pending
    Pending --> Deploying: image produced
    Deploying --> Healthy: checks pass
    Deploying --> Degraded: container up, route unhealthy
    Deploying --> Failed: container/process failure
    Healthy --> Degraded: health/route/firewall regression
    Degraded --> Healthy: checks recover
    Healthy --> Failed: container failure
    Degraded --> Failed: container failure
    Healthy --> Stopped: run stop
    Degraded --> Stopped: run stop
    Failed --> Stopped: run stop
    Stopped --> [*]
```

`PENDING` when no image exists yet; on build failure the deployment is not created and the
run result is `build_failed`.

## 4. Status derivation

```text
if image absent and build failed       -> run.result = build_failed, no deployment
if container.state in {failed, removed} -> deployment = FAILED
if container.state in {created, stopping, stopped} while run active -> STOPPED or FAILED
if container.state in {starting}        -> DEPLOYING
if container.state == running:
    if app health != healthy or route != reachable -> DEGRADED
    else -> HEALTHY
```

Primary reasons (stable codes): `build_failed`, `image_missing`, `container_failed`,
`restart_exhausted`, `healthcheck_failed`, `route_unreachable`, `firewall_denied`,
`proxy_misconfigured`, `user_stopped`, `app_terminated`.

## 5. Typed errors

Domain errors are exhaustive enums with stable codes and human messages supplied by the UI
layer. Categories:

- `Validation` — field/path/reference problems with a target for inline display.
- `Conflict` — illegal state transition, active run already exists, duplicate key.
- `NotFound` — missing entity; must not reveal internals.
- `Constraint` — limits (file count, log cap, size).
- `Persistence` — storage failure; retryable flag where applicable.
- `Internal` — invariant violation; logged with context, never a panic across FFI.

Errors carry no secrets or host paths. UI maps codes to localised copy; fallback displays a
safe generic message with a copyable diagnostic id.

## 6. Identifier and naming rules

- IDs: lowercase hyphenated UUIDv7 strings in APIs and SQLite `TEXT`.
- Container names: lowercase slug, 3–40 chars, unique within a run.
- Image repository: local-looking namespace (for example `koncet/demo`) but never resolved
  remotely; UI shows “local simulated image”.
- Hostnames: lowercase DNS label + `.koncet.local`; no external TLD.
- Stable reason and event type strings are `snake_case` with dot namespaces
  (`container.failed`, `firewall_denied`).

## 7. Invariants worth testing

1. A terminal run cannot be mutated or resumed.
2. No event sequence has duplicates or gaps.
3. A failed build never produces an image or deployment.
4. A deployment cannot be `HEALTHY` unless container is running, process healthy, route
   reachable, and firewall allows the probe.
5. A container cannot be removed while running.
6. Restart count never decreases; restart schedule is monotonic in simulated time.
7. Source snapshot content is unchanged when the project is edited afterwards.
8. Project deletion leaves no orphaned rows in any owned table.
9. Log truncation never removes domain events.
10. Running the same golden inputs twice produces identical canonical event/log/metric
    output.
11. A valid allocation never overcommits runtime, port, memory, or database capacity.
12. A shared-database degradation affects every dependent placed piece; a dedicated piece is
    unaffected.
13. Changing canvas coordinates never changes a turn result.
14. An offline piece contributes its weight to the denominator but zero availability and flow.
