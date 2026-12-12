# Architecture Overview

> **Status:** Baseline v2 — infrastructure simulation · **Applies to:** L1–L3  
> **Date:** 2026-12-12  
> **Related:** [Stack](stack.md) · [Simulation engine](simulation-engine.md) · [Domain model](domain-model.md) · [Data model](data-model.md) · [Desktop bridge](desktop-bridge.md) · [ADR-0010](adr/0010-infrastructure-simulation-scope.md)

## 1. Architectural intent

KONCET is a **single-process, local-first infrastructure simulator**. A Flutter UI renders a canvas-first workspace; an embedded Rust core owns simulation correctness, persistence, and long-running work. The process performs no network I/O and executes no user code.

The product models a **topology**: services, DNS, load balancers, caches, databases and replicas, object storage, queues and workers, observability, firewalls/subnets, and logical nodes/zones. A run produces request flow, protocol consequences, health, evidence, and failure cascades.

The architecture optimises for:

1. **Deterministic behaviour** — one owner of simulation state, virtual time, seeded random streams, and an append-only evidence history.
2. **A responsive UI** — no database or engine work on Flutter's UI isolate; the canvas has an explicit frame budget.
3. **Clear boundaries** — pure domain and engine crates, SQLite isolated behind repositories, FFI as a thin typed adapter.
4. **Legible scale** — the canvas, inspector, list fallback, and evidence surfaces are designed for 16–50 services.
5. **Long-term evolution** — versioned topology, scenario, campaign, event, and database schemas.

The `v0.3.0` M1 composition turn is absorbed as an introductory tutorial scenario; it is not a second runtime.

## 2. System context

```mermaid
flowchart TB
    User["Operator\n(single local user)"]
    subgraph App["KONCET desktop application"]
        UI["Flutter desktop UI\ncanvas + inspector + drawer"]
        Core["Rust core\ndomain + engine + storage + use cases"]
        UI <-->|"in-process FFI"| Core
    end
    FS[("XDG application data\nSQLite + backups")]
    User --> UI
    Core --> FS
    GitHub["GitHub Releases\n(manual download only)"]
    User -.->|"installs / updates manually"| GitHub
    App -.- NoNet["No runtime network access"]
```

There is no server tier, account service, remote database, or background agent. The only external interaction in the product lifecycle is the user manually downloading a release.

## 3. Layers and containers

```mermaid
flowchart TB
    subgraph Flutter["apps/desktop — Flutter"]
        Screens["Screens: Home, Library, History, Workspace"]
        State["Riverpod controllers/providers"]
        Design["packages/koncet_ui — tokens and components"]
        Bridge["Generated FRB Dart bindings"]
        Screens --> State
        Screens --> Design
        State --> Bridge
    end

    subgraph Rust["Rust workspace"]
        FFI["koncet-ffi\nDTOs, streams, error mapping"]
        App["koncet-app\nuse cases, RunSession, event fan-out"]
        Sim["koncet-sim\nvirtual clock, request flow, subsystems"]
        Store["koncet-storage\nrepositories, migrations, backup"]
        Domain["koncet-domain\nentities, invariants, topology + scenario schemas"]
        FFI --> App
        App --> Sim
        App --> Store
        Sim --> Domain
        Store --> Domain
    end

    Bridge <--> FFI
    Store --> DB[("SQLite (WAL)")]
```

### Responsibilities

| Component | Owns | Must not |
| --- | --- | --- |
| `apps/desktop` | Presentation, navigation, canvas rendering, ephemeral view state, design-system use | Contain engine rules, SQL, or direct filesystem writes |
| `packages/koncet_ui` | Theme tokens, shared widgets, status semantics, component goldens | Import app/domain logic or perform I/O |
| `koncet-ffi` | Stable FRB API, DTO mapping, stream/batching, panic containment, error codes | Implement business rules |
| `koncet-app` | Use cases, active-session lifecycle, persistence ordering, subscriptions | Contain UI concerns or expose rows directly |
| `koncet-sim` | Virtual time, tick pipeline, request flow, simulated subsystems, deterministic RNG | Touch the filesystem, network, system clock, or SQLite |
| `koncet-storage` | Schema, migrations, transactions, queries, backup, retention | Decide product rules |
| `koncet-domain` | Types, invariants, state machines, canonical identifiers, topology/scenario/event schemas | Perform I/O or depend on Flutter |

Dependency direction is strictly:

```text
koncet-ffi → koncet-app → { koncet-sim, koncet-storage } → koncet-domain
```

`koncet-sim` and `koncet-storage` never depend on each other. There are no cycles. This is enforced by Cargo's dependency graph and an architecture test that forbids I/O crates in `domain` and `sim`.

## 4. Runtime view

```mermaid
sequenceDiagram
    participant UI as Flutter UI
    participant FFI as koncet-ffi
    participant App as koncet-app
    participant Sim as koncet-sim
    participant DB as koncet-storage

    UI->>FFI: startRun(projectId, scenarioId, seed)
    FFI->>App: validate + map DTO
    App->>DB: resolve topology/scenario + insert run snapshot
    App->>Sim: create session(snapshot, seed)
    App-->>UI: RunHandle
    UI->>FFI: subscribeSession(runId)
    loop virtual ticks / batched frames
        Sim-->>App: requests, events, logs, metrics, alerts
        App->>DB: append events; batch logs/metrics/requests
        App-->>UI: RunView + evidence batches
    end
    UI->>FFI: pause / speed / intervene / stop
    FFI->>App: command with sim timestamp
    App->>Sim: enqueue command
    Sim-->>App: objective results + final state
    App->>DB: finalise summary, flush, checkpoint
```

### Process and thread model

| Executor | Work |
| --- | --- |
| Flutter UI isolate | Rendering, gestures, navigation, keyboard; consumes streams and sends commands only |
| FRB worker pool | Async command handlers and queries; never blocks the UI isolate |
| **Engine thread** (one) | Owns mutable simulation state and advances ticks; sole producer of engine events |
| **DB writer thread** (one) | Serialises writes and transactions; SQLite single-writer rule |
| Read pool | Bounded read-only WAL connections for history and log queries |

Only one run may be active. The active session survives navigation but not process exit; abrupt termination is reconciled at next startup. Details are in [Desktop bridge](desktop-bridge.md).

## 5. Key data flows

### 5.1 Start run

1. UI sends `StartRun(projectId, scenarioId, seed?)`.
2. `koncet-app` resolves the topology, validates the scenario and topology schemas, checks limits, and confirms no other active run.
3. It captures immutable topology and scenario snapshots plus the canonical hashes.
4. It inserts the run with app/engine versions and seed, then starts the engine session.
5. The engine emits requests, events, logs, metrics, and alerts. Domain events are appended to SQLite before being published to the UI; high-volume evidence is batched and flushed on pause, stop, and shutdown.

### 5.2 User intervention

Commands (pause, speed, scale, restart, drain, toggle, edit DNS, expire certificate, inject fault) are timestamped at the current simulation tick and recorded in the command trace. This makes interactive runs reproducible and ensures every final state has an explanation.

### 5.3 Historical view

History uses only SQLite. It never starts the engine. Stored snapshots and evidence are read and rendered read-only; unknown fields/types from older versions degrade gracefully.

## 6. Persistence architecture

- One SQLite database in the XDG data directory; WAL mode, foreign keys, strict tables.
- Migrations are embedded, ordered, transactional, and preceded by a verified backup.
- UUIDv7 text identifiers; UTC integer milliseconds for wall time; simulation time in integer milliseconds and stored separately.
- Topology and scenario documents are versioned JSON, canonicalised for hashing and golden tests.
- Run snapshots are immutable and stored separately from live documents.
- Events, logs, metrics, requests, and interventions are append-only and batched.
- Deleting a project cascades to all owned data after confirmation.
- M1 puzzle state is not migrated; M1 becomes a tutorial scenario.
- See [Data model](data-model.md) for schema and retention policy.

## 7. Security architecture

The central safety property is **non-execution**: project files are inert text, builds are simulated, and the infrastructure components are software models. There are no shells, sockets, namespaces, host firewall mutations, or network calls. Imported topology/scenario documents are treated as untrusted input and validated before use. Input validation, FFI panic containment, path confinement, database permissions, dependency licensing, and offline verification are covered in [Security](security.md).

## 8. Quality attributes

| Attribute | Design response |
| --- | --- |
| Determinism | Single engine thread, virtual clock, seeded independent RNG streams, stable map ordering, canonical JSON, golden runs |
| Responsiveness | Batched UI updates (max ~20 Hz), virtualised lists, SQLite off UI thread, no blocking FFI, downsampled metrics, canvas frame budget |
| Scale | Grouping/LOD/search/minimap, list fallback, incremental canvas painting, 60 fps target at 50 services |
| Reliability | WAL, transactions, pre-migration backup, graceful drain, single-instance lock, startup reconciliation |
| Maintainability | Five Rust crates with one-way dependencies, design-system package, typed bridge, ADRs, docs-as-contract |
| Testability | Pure domain/sim crates, scripted command traces, in-memory SQLite, golden fixtures, widget/golden tests, headless harness |
| Portability | Linux first; platform-specific code confined to Flutter shell and packaging; no OS-specific engine logic |
| Privacy | Offline, no telemetry, all data local under user-controlled directories |
| Accessibility | Central design tokens, semantic status mapping, keyboard-first canvas and list parity, contrast and scaling gates |

## 9. Explicit architecture constraints

1. No real provisioning or execution APIs in shipping crates.
2. No network client/server, IPC socket, or localhost server.
3. Domain and simulation crates remain I/O-free.
4. FFI exposes use cases and read models, not internal entities or SQL rows.
5. The UI never fabricates simulation state. If the core cannot initialise, it shows a fatal recovery screen with diagnostics rather than fake data.
6. Simulation and real infrastructure never share identifiers, screens, or commands in a way that implies real effects. UI labels use “Simulated”.
7. Only one run may be active; many projects remain stored.
8. Topology and scenario snapshots are immutable for the life of a run.

## 10. Decomposition map

| Document | Covers |
| --- | --- |
| [Simulation engine](simulation-engine.md) | Clock, tick pipeline, request flow, subsystems, determinism, evidence |
| [Domain model](domain-model.md) | Aggregates, state machines, invariants, status derivation |
| [Data model](data-model.md) | Tables, documents, relationships, migrations, retention, backup |
| [Desktop bridge](desktop-bridge.md) | FFI API, DTOs, streams, errors, threading, lifecycle |
| [Security](security.md) | Threat model and controls |
| [Topology schema](../reference/topology-schema.md) | Zones, nodes, services, components, edges, certificates |
| [Scenario schema v2](../reference/scenario-schema.md) | Objectives, constraints, faults, seeds, campaigns |
| [Design system](../design/design-system.md) | Visual language and components |
| [ADR-0010](adr/0010-infrastructure-simulation-scope.md) | Infrastructure-simulation scope and staged L1–L3 |

## 11. Topology simulator (v2)

The v2 simulator is one loop over the deterministic core:

| Layer | Responsibility |
| --- | --- |
| `koncet-domain::topology` | Topology, zone, node, service, instance, component, edge, certificate |
| `koncet-domain::scenario` | Objectives, constraints, faults, seed policy, limits, campaign |
| `koncet-sim::flow` | Request admission, DNS, LB, cache, database, queue, object storage, firewall |
| `koncet-sim::health` | Service/component/node/zone health, alerts, cascade |
| `koncet-app` | Active run, snapshots, interventions, evidence fan-out |
| `koncet-ffi` | Topology/scenario commands, run control, evidence queries |
| `apps/desktop` | Canvas, inspector, drawer, list fallback, diagnosis |

Invariants:

- The engine is pure with respect to I/O; it reads no clock, network, or filesystem.
- Canvas coordinates are presentation-only and are not part of the deterministic input.
- Every request hop, fault, and intervention is recorded as evidence.
- A failed write is visible; evidence is never silently dropped.
- M1 remains as a tutorial scenario; it is not a separate runtime.
