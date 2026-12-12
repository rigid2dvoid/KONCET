# KONCET — Product Requirements Document

> **Status:** Baseline v2 — infrastructure-simulator direction · **Applies to:** L1–L3 · **Date:** 2026-12-12  
> **Supersedes:** the single-service framing of the `v0.1.0`–`v0.3.0` PRD. History is preserved in git and in §0.  
> **Related:** [Roadmap](roadmap.md) · [Screens and flows](../design/screens-and-flows.md) · [Topology schema](../reference/topology-schema.md) · [Architecture](../architecture/overview.md)

## 0. Amendment history

| Version | Date | Change |
| --- | --- | --- |
| `v0.1.0` | — | Single-service deployment workbench: source, build, image, container, proxy, firewall. |
| `v0.3.0` | 2026-12-03 | Composition layer (M1): turn-based piece/socket loop, shared-database cascade, evidence-based diagnosis. |
| v2 baseline | 2026-12-12 | KONCET becomes an offline infrastructure simulator. Single-service limits are removed. Target L3, delivered in stages L1 → L2 → L3. New UI/IA. |

This document is normative for the **direction**. Stage-specific commitments are gated by the roadmap and by the exit criteria in §13.

## 1. Summary

KONCET is an offline, deterministic, local-first **infrastructure simulator** for Linux desktop. A user composes a topology of services and infrastructure components — DNS, load balancer/reverse proxy, cache, database and replicas, object storage, queue and workers, observability, firewall/subnets, and logical nodes/zones — then runs it on a virtual clock. The simulator produces request flow, protocol consequences, health, logs, metrics, and failure cascades. The user observes, diagnoses, and repairs the design.

**Target:** L3 — 16–50 services across 3–5 logical nodes/zones, with the full component catalog. It is delivered in stages, each with its own gate.

KONCET is **not** a real container manager, a cloud deployment tool, a CI/CD product, or a game. It never touches real infrastructure, opens a socket, or sends telemetry.

**Product promise:** *Design a system, watch it behave, understand why it fails — safely, visibly, and repeatably.*

The `v0.3.0` composition turn is the starting point, not the ceiling. Its piece/socket concepts are absorbed into the topology and scenario model rather than kept as a separate product.

## 2. Problem and opportunity

Learning and practising infrastructure usually requires live environments. That brings three problems:

- **Cost and risk.** Mistakes affect real hosts, data, and bills.
- **Hidden state.** Failures are hard to attribute across DNS, proxies, pools, queues, and nodes.
- **Non-reproducibility.** The same failure often cannot be replayed exactly.

Existing tools are either real (and therefore risky), games (visually rich but shallow), narrow demos, or tied to one vendor. There is room for a local simulator that models the **consequences that change design decisions** — DNS TTL, HTTP status, TLS validity, cache hit ratio, database pool exhaustion, queue backlog, object-storage bandwidth, firewall isolation, and node failure — and makes them deterministic and explainable.

KONCET addresses three needs:

1. **Safe practice.** Compose and break systems without touching a host or account.
2. **Reproducibility.** Re-run the same topology, seed, and interventions to study the same events.
3. **A defensible portfolio product.** Demonstrate product thinking, systems design, native desktop engineering, and disciplined release engineering in one GPL project.

## 3. Target users

| Persona | Context | Primary need |
| --- | --- | --- |
| **Learner** — student or self-taught developer | Knows the vocabulary but has not operated a multi-service system | A guided path from a template to a diagnosed failure, with plain-language explanations |
| **Practitioner** — working engineer | Wants to test a design or a failure hypothesis without provisioning anything | A fast sandbox: import or generate a topology, run it, intervene, compare |
| **Instructor / workshop lead** (secondary) | Needs repeatable demonstrations and exercises | Deterministic scenarios, seeds, and exportable reports |

KONCET is built for a single local user. Accounts, roles, sharing, and collaboration are out of scope. The primary interaction language is English; the architecture must not preclude localisation.

Onboarding is **tiered**: a learner gets templates, a guided tour, and explanations; a practitioner can skip directly to the sandbox, import, and detailed controls. Neither path is hidden behind the other.

## 4. Product principles

1. **Simulation, never impersonation.** The UI always says what is simulated. No host mutation, no network calls, no hidden real execution.
2. **Determinism over spectacle.** A run is driven by virtual time, a seed, a snapshot, and a recorded command trace. Reproducibility is a correctness property.
3. **One coherent loop per stage.** Design → run → observe → diagnose → repair. Depth within the loop beats breadth across DevOps, even as the component catalog grows.
4. **Legible at scale.** A 30-service topology must remain understandable. The canvas is backed by grouping, search, level-of-detail, and a list/table fallback.
5. **Straightforward by default.** One primary action per surface. Navigation is recognisable. No permanent chrome competes with the workspace. Advanced controls appear when relevant.
6. **Local-first ownership.** All user data lives in one SQLite database on the device. No account, telemetry, cloud, or background network activity.
7. **Honest fidelity.** Model consequences and limitations explicitly. Say “simulated DNS TTL”, not “DNS”; explain why an outcome happened instead of showing mystery numbers.

## 5. Scope model: L1, L2, L3

The target is L3. It is reached through stages so that every level is diagnosable and the UI remains usable.

| Dimension | **L1 — Foundation** | **L2 — Production** | **L3 — Scale** |
| --- | --- | --- | --- |
| Services | 3–5 | 6–12 | 16–50 |
| Nodes/zones | 1 | 1–3 logical | 3–5 logical |
| Components | LB/proxy, app replicas, cache, database, basic observability | + DNS, DB replica, queue/worker, object storage, observability stack, firewall/subnet | Full catalog, multi-zone failure domains, cross-zone cascades |
| Fidelity | Core request flow, cache and DB consequences | Protocol consequences: DNS TTL, HTTP, TLS, queue, object storage | Full consequences at scale, correlated failures |
| Authoring | Canvas + templates | + YAML/JSON import/export + seeded generator | + grouping, layers, LOD, search, minimap, performance |
| Product modes | Sandbox + 2–3 scenarios | + curated scenario library | + campaign |
| UI gate | Full-width canvas, inspector, list fallback | Grouping, search, diagnostics across components | Legible 16–50 services, generator, campaign |

**Stage rule:** a stage ships only when its components are deep enough to support a real diagnosis. Presence of a component is not completion.

**Gates:**

- **L1 exit:** a user can build a 4–5 service topology from a template, run it live, observe a request flow, and diagnose one injected failure using evidence.
- **L2 exit:** a user can rebuild the reference topology (DNS → LB → app replicas → cache → DB + replica → queue/worker → object storage → observability, inside firewall zones), diagnose a cascade, and repair it to healthy.
- **L3 exit:** a 30+ service topology across 3–5 zones remains legible and responsive; the seeded generator produces valid topologies; a campaign can be completed; golden runs stay deterministic.

## 6. Core concepts

| Term | Meaning |
| --- | --- |
| **Project** | A container for one topology, its scenarios, and its run history. |
| **Library** | The global collection of projects, templates, imported topologies, and scenarios. |
| **Topology** | A versioned graph of services, infrastructure components, routes, nodes, and zones. |
| **Service** | A deployable unit with a runtime, resource profile, replica count, and health check. |
| **Instance** | One replica of a service, placed on a node. |
| **Component** | A typed infrastructure resource: DNS zone, load balancer, cache, database, bucket, queue, firewall, observability stack. |
| **Node** | A logical compute host with capacity and a failure state. |
| **Zone** | A failure domain containing nodes; zone loss is a first-class event. |
| **Edge / Route** | A directed relationship: request path, dependency, or network policy. |
| **Request** | A simulated unit of traffic with a path, status, latency, and outcome. |
| **Scenario** | A topology plus objectives, constraints, fault injections, and a seed policy. |
| **Campaign** | An ordered set of scenarios with progression. |
| **Run** | One simulation session bound to a topology snapshot, scenario snapshot, seed, and command trace. |
| **Snapshot** | Immutable inputs captured when a run starts. |
| **Intervention** | A user action during a live run: scale, restart, drain, toggle a component, change a record, inject or clear a fault. |
| **Diagnosis** | An evidence-based explanation of a failure, with a primary reason and contributing factors. |
| **Fidelity profile** | The documented set of consequences modelled at a given stage. |

See the [glossary](../reference/glossary.md) for the full vocabulary.

## 7. Primary journeys

1. **First topology (learner).** Choose a template, run it, watch a request succeed, inject a failure, follow the evidence, and repair it. The guided path explains each term in context.
2. **Practitioner sandbox.** Import a YAML/JSON topology or generate one from a seed, run it at speed, intervene (scale, drain a node, expire a certificate), and compare the outcome with a previous run.
3. **Campaign progression.** Complete a sequence of scenarios that introduce DNS, caching, queue backlogs, database failover, and zone loss. Progression is by completion, not by permanent currency.
4. **Diagnose a cascade.** A zone failure degrades a database replica, exhausts a connection pool, increases queue backlog, and surfaces as HTTP 5xx. The user separates root cause from symptoms.
5. **Review and compare.** Open a historical run, inspect the topology and evidence, and compare two runs by seed, intervention, and final health.

Detailed flows and acceptance criteria are in [Use cases](use-cases.md) and [Screens and flows](../design/screens-and-flows.md).

## 8. Functional requirements

Priorities: **M** = must ship in the stage; **S** = should ship if quality allows; **C** = later.  
Stages: **L1**, **L2**, **L3**, or **All**.

### 8.1 Library and projects

| ID | Stage | Priority | Requirement |
| --- | --- | --- | --- |
| FR-LIB-01 | L1 | M | Create a project from a template, a blank topology, or an import. |
| FR-LIB-02 | All | M | List, search, filter, tag, archive, and delete projects; deletion requires confirmation and removes owned data. |
| FR-LIB-03 | All | M | Show metadata: name, description, template, service count, last edited, latest run result. |
| FR-LIB-04 | L2 | S | Duplicate a project including topology and scenarios, excluding run history. |
| FR-LIB-05 | L2 | S | Export and import a portable project bundle (topology + scenarios + metadata). |
| FR-LIB-06 | All | M | Validate names and paths; reject empty or whitespace-only names. |
| FR-LIB-07 | L3 | S | Generate a project from a seed and constraints directly from the Library. |

### 8.2 Topology authoring

| ID | Stage | Priority | Requirement |
| --- | --- | --- | --- |
| FR-TOP-01 | L1 | M | Add, move, connect, and delete services and components on a canvas. |
| FR-TOP-02 | L1 | M | Offer templates: Web + DB, Queue + Worker, Multi-tier, and a minimal blank topology. |
| FR-TOP-03 | L2 | M | Import and export a topology as YAML or JSON; validate against a versioned schema. |
| FR-TOP-04 | L3 | S | Generate a topology from a seed and constraints (service count, zones, required components). |
| FR-TOP-05 | L1 | M | Validate unreachable services, missing dependencies, port conflicts, and invalid placements before a run. |
| FR-TOP-06 | All | M | Store the topology as a versioned document; capture an immutable snapshot at run start. |
| FR-TOP-07 | L2 | M | Place nodes in zones and define failure domains. |
| FR-TOP-08 | L3 | S | Provide grouping, layers, level-of-detail, search, and a minimap for large topologies. |
| FR-TOP-09 | All | M | Provide a list/table view with the same bindings and validation as the canvas. |
| FR-TOP-10 | L3 | S | Support bulk selection and bulk edit. |
| FR-TOP-11 | L2 | M | Link import and validation errors to the offending field or node. |
| FR-TOP-12 | L3 | C | Compare two topology versions and show the diff. |

### 8.3 Component catalog and semantics

| Component | Modelled behaviour | Stage |
| --- | --- | --- |
| **Service** | Runtime, replicas, CPU/memory, health check, restart policy, placement | L1 |
| **Load balancer / reverse proxy** | Listeners, host/path routes, health checks, HTTP status, timeouts, TLS termination | L1 / L2 |
| **Cache** | TTL, hit/miss, eviction, stampede, upstream pressure | L1 / L2 |
| **Database** | Connection pool, query latency, read/write split, replica lag, failover | L1 / L2 |
| **DNS** | Records, TTL, resolver cache, propagation, resolution latency, stale records | L2 / L3 |
| **Queue / worker** | Enqueue/dequeue, backlog, worker capacity, retry/backoff, dead-letter | L2 |
| **Object storage** | Bandwidth, latency, error rate, availability, cost signal | L2 |
| **Observability** | Logs, metrics, alerts, thresholds, evidence links | L1 basic / L2 full |
| **Firewall / subnet** | Zones, allow/deny, isolation, egress rules | L2 |
| **Node / zone** | Capacity, failure, blast radius, logical rescheduling | L2 / L3 |

Requirements:

| ID | Stage | Priority | Requirement |
| --- | --- | --- | --- |
| FR-CMP-01 | L1 | M | Services support replicas, resources, health checks, and restart policy. |
| FR-CMP-02 | L1 | M | The load balancer routes by host/path and reflects upstream health. |
| FR-CMP-03 | L1 | M | The cache models TTL, hit/miss, and eviction. |
| FR-CMP-04 | L1 | M | The database models connection pooling and query latency. |
| FR-CMP-05 | L2 | M | DNS models records, TTL, resolver cache, and propagation. |
| FR-CMP-06 | L2 | M | The database supports replicas, read/write routing, lag, and failover. |
| FR-CMP-07 | L2 | M | Queues model backlog, worker capacity, retry, and dead-letter. |
| FR-CMP-08 | L2 | M | Object storage models bandwidth, latency, and errors. |
| FR-CMP-09 | L2 | M | Observability collects logs, metrics, and alerts from all components. |
| FR-CMP-10 | L2 | M | Firewall/subnet rules isolate zones and allow/deny traffic deterministically. |
| FR-CMP-11 | L2 | M | Nodes and zones have capacity and can fail; failure has a bounded blast radius. |
| FR-CMP-12 | L3 | S | Advanced policies: certificate renewal automation, retries, sticky sessions, rate limits. |

### 8.4 Fidelity model

| Area | Consequences modelled (hybrid fidelity) |
| --- | --- |
| DNS | TTL, negative cache, stale records, resolution latency, propagation delay |
| HTTP | 2xx/4xx/5xx, host/path routing, timeouts, retries, connection reuse |
| TLS | Certificate validity, expiry, trust chain, handshake failure |
| Cache | TTL, hit ratio, eviction, stampede, stale reads |
| Database | Query latency, pool exhaustion, replica lag, read/write split, failover |
| Queue | Backlog, worker saturation, retry/backoff, dead-letter |
| Object storage | Bandwidth, latency, error rate, availability |
| Observability | Logs, metrics, alert thresholds, evidence links |
| Firewall/subnet | Zone isolation, allow/deny, egress |
| Multi-node | Node/zone capacity, failure, blast radius, logical rescheduling |

Requirements:

| ID | Stage | Priority | Requirement |
| --- | --- | --- | --- |
| FR-FID-01 | All | M | Model only consequences that can change a design decision; document each one. |
| FR-FID-02 | All | M | Do not emulate packets, kernels, real timing, or vendor-specific configuration. |
| FR-FID-03 | All | M | Every modelled consequence is deterministic and explainable from evidence. |
| FR-FID-04 | All | M | Publish the fidelity table in the docs and in Help. |
| FR-FID-05 | L3 | S | Offer a detailed evidence view over the same underlying state; never a second simulation. |

### 8.5 Run model

| ID | Stage | Priority | Requirement |
| --- | --- | --- | --- |
| FR-RUN-01 | All | M | Allow exactly one active simulation at a time; many projects remain stored. |
| FR-RUN-02 | All | M | Separate **plan** (compose and validate) from **run** (live virtual clock). |
| FR-RUN-03 | All | M | Support pause, resume, stop, and speeds 1×, 2×, 4×, and 8×. |
| FR-RUN-04 | All | M | Record interventions in order and apply them deterministically. |
| FR-RUN-05 | All | M | Record the seed, topology snapshot, scenario snapshot, command trace, app version, and engine version. |
| FR-RUN-06 | All | M | Re-running identical inputs produces an identical ordered event stream for the same engine version. |
| FR-RUN-07 | All | M | Keep the active run alive while navigating; warn on quit. |
| FR-RUN-08 | All | M | Mark a run left active by an abnormal exit as `cancelled` with reason `app_terminated`. |
| FR-RUN-09 | L2 | S | Support “apply fix and continue” and “re-run from snapshot”, with clearly different consequences. |
| FR-RUN-10 | L3 | S | Replay a historical run to a chosen tick, read-only. |

### 8.6 Observation and diagnosis

| ID | Stage | Priority | Requirement |
| --- | --- | --- | --- |
| FR-OBS-01 | All | M | Display logs, events, and metrics from every component with simulated timestamps. |
| FR-OBS-02 | L1 | M | Show request traces with path, status, latency, and the component that produced the outcome. |
| FR-OBS-03 | All | M | Derive health per service, node, zone, and whole topology. |
| FR-OBS-04 | All | M | Detect cascades and distinguish root cause from symptoms. |
| FR-OBS-05 | All | M | Present a primary reason plus supporting evidence; diagnosis is evidence-based. |
| FR-OBS-06 | All | M | Filter by component, level, zone, and time; search logs and events. |
| FR-OBS-07 | L3 | S | Compare metrics and outcomes across two runs. |
| FR-OBS-08 | L2 | S | Raise alerts from thresholds and link each alert to evidence. |

### 8.7 Scenarios and campaign

| ID | Stage | Priority | Requirement |
| --- | --- | --- | --- |
| FR-SCN-01 | L1 | M | Provide curated scenarios with a briefing, objectives, constraints, faults, and success targets. |
| FR-SCN-02 | L2 | M | Provide a scenario library with tags, difficulty, and expected concepts. |
| FR-SCN-03 | L3 | M | Provide a campaign: an ordered sequence of scenarios with progression on completion. |
| FR-SCN-04 | All | M | Seed every scenario; the same seed and inputs produce the same events. |
| FR-SCN-05 | All | M | Report targets, not stars; no permanent currency or meta-progression that obscures the model. |
| FR-SCN-06 | All | M | Absorb the M1 composition turn as an introductory scenario/tutorial, not a separate mode. |
| FR-SCN-07 | L3 | C | Export and import scenarios for sharing or classroom use. |
| FR-SCN-08 | All | M | A scenario never mutates the user's project without an explicit action. |

### 8.8 History and comparison

| ID | Stage | Priority | Requirement |
| --- | --- | --- | --- |
| FR-HIS-01 | All | M | List runs with project, scenario, result, duration, seed, and start time; filter and search. |
| FR-HIS-02 | All | M | Open a historical run read-only with the same evidence surfaces. |
| FR-HIS-03 | L2 | S | Compare two runs by inputs, interventions, and final health. |
| FR-HIS-04 | L3 | S | Step through a historical event timeline. |
| FR-HIS-05 | All | M | Delete one run or clear filtered history with explicit consequences; never delete an active run. |
| FR-HIS-06 | All | S | Export a run report for a portfolio or classroom. |

### 8.9 Persistence and portability

| ID | Stage | Priority | Requirement |
| --- | --- | --- | --- |
| FR-DAT-01 | All | M | Persist projects, topologies, scenarios, runs, events, logs, metrics, and settings in local SQLite. |
| FR-DAT-02 | All | M | Store topology as a versioned JSON document plus index tables for list, search, and metadata. |
| FR-DAT-03 | All | M | Run transactional migrations with a pre-migration backup. |
| FR-DAT-04 | All | M | Provide manual backup and restore; never silently discard user data. |
| FR-DAT-05 | L2 | S | Export and import a portable project bundle. |
| FR-DAT-06 | All | M | Enforce a single running instance to protect the database. |
| FR-DAT-07 | All | M | Apply retention caps for per-run events, logs, and metric points; show truncation. |

### 8.10 Settings, help, and onboarding

| ID | Stage | Priority | Requirement |
| --- | --- | --- | --- |
| FR-SYS-01 | All | M | Provide appearance, reduced motion, default speed, storage, backup, and diagnostics settings. |
| FR-SYS-02 | All | M | Show app/engine/schema versions, licence, third-party notices, and a diagnostics path. |
| FR-SYS-03 | All | M | Provide tiered onboarding: a guided learner path and a direct practitioner path. |
| FR-SYS-04 | All | M | Provide an in-app glossary and keyboard shortcut reference. |
| FR-SYS-05 | L3 | S | Provide a command palette for navigation and common actions. |
| FR-SYS-06 | All | M | Run fully offline; expose no telemetry, update check, or remote content. |

### 8.11 Interface and navigation

| ID | Stage | Priority | Requirement |
| --- | --- | --- | --- |
| FR-UI-01 | All | M | Use a top bar for global navigation; no permanent rail. |
| FR-UI-02 | All | M | Reserve the workspace for the canvas: no permanent left panel. |
| FR-UI-03 | All | M | Provide a right-side inspector, open by default, collapsible to the right, reopenable from a floating corner strip. |
| FR-UI-04 | All | M | Render the canvas with a dot grid and a subtle cursor glow (about 8% opacity, 140 px radius). |
| FR-UI-05 | All | M | Provide a list/table fallback with parity for selection, editing, and validation. |
| FR-UI-06 | All | M | One primary action per surface; secondary actions live in an overflow or contextual menu. |
| FR-UI-07 | L2 | S | Provide a focus mode that hides global chrome while keeping the canvas usable. |
| FR-UI-08 | All | M | Remember inspector and layout state per workspace. |

## 9. Non-functional requirements

| ID | Requirement |
| --- | --- |
| NFR-PERF-01 | Cold start to an interactive Home/Library screen ≤ 2.5 s on reference hardware; no blocking FFI call > 16 ms on the UI isolate. |
| NFR-PERF-02 | Canvas pan and zoom remain at 60 fps for a topology at the L3 limits (50 services, 500 edges, 5 zones) on reference hardware. |
| NFR-PERF-03 | The engine supports at least 2,000 simulation ticks/s headlessly; one simulated hour completes in under 3 s at 100 ms ticks in tests. |
| NFR-PERF-04 | Steady-state idle CPU < 2%; typical memory < 500 MB; large L3 runs < 900 MB. |
| NFR-SCALE-01 | Support 100 projects, 1,000 stored runs, 25,000 log lines per run, 50 services per topology, and 1,000 metric points per series. |
| NFR-REL-01 | All committed data survives normal shutdown and recoverable crashes; SQLite remains consistent. |
| NFR-REL-02 | Migrations are transactional, backed up before execution, and covered by fixture tests across supported schema versions. |
| NFR-DET-01 | For the same engine version and recorded inputs, event ordering, logs, metrics, and final state are byte-equivalent under canonical serialisation. |
| NFR-SEC-01 | The runtime executes no user source, spawns no host processes, binds no sockets, and writes only inside its XDG application directories. |
| NFR-SEC-02 | Database files are user-private (directory `0700`, file `0600`); SQL is parameterised; panics never cross the FFI boundary. |
| NFR-UX-01 | Every asynchronous surface has loading, empty, error, and retry states; destructive actions are confirmed. |
| NFR-UX-02 | WCAG 2.1 AA colour contrast, visible focus, full keyboard paths, semantic labels, 200% text scaling, and reduced-motion support. |
| NFR-UX-03 | Minimum window 1024×720; reference 1440×900; layouts remain usable at 100–200% display scaling. |
| NFR-UX-04 | Every canvas operation has a list/table equivalent; no workflow is pointer-only. |
| NFR-MAINT-01 | Domain and engine crates are I/O-free; dependencies point in one direction; architecture tests enforce the boundary. |
| NFR-MAINT-02 | Critical domain/engine logic has ≥ 90% branch coverage; workspace overall ≥ 80% line coverage. Coverage is a signal, not a goal. |
| NFR-DIST-01 | Linux x86_64 AppImage and tar.gz are reproducible from a tagged commit; checksums and notices ship with each release. |
| NFR-LIC-01 | All distributed code is GPL-3.0-or-later compatible; third-party notices ship with the app. |
| NFR-I18N-01 | No user-facing string is hard-coded in widgets; dates, numbers, and pluralisation use locale-aware formatting. |

## 10. Success metrics per stage

These are product-quality gates, not growth targets. There is no telemetry; evidence comes from tests, release QA, and structured feedback.

**L1**

- A new user builds a 4–5 service topology from a template without external instructions.
- The user diagnoses one injected failure from evidence, not by guessing.
- A completed run reopens after restart with identical final state, logs, metrics, and summary.
- All L1 golden runs pass 100 consecutive times.

**L2**

- A user rebuilds the reference topology and explains the role of DNS, LB, cache, DB replica, queue, object storage, and firewall zones.
- A cascade across at least three components is diagnosed to its root cause.
- The repaired topology reaches healthy without changing unrelated components.

**L3**

- A 30+ service topology across 3–5 zones remains legible and responsive at 60 fps.
- The seeded generator produces valid, runnable topologies with documented constraints.
- A campaign can be completed end-to-end with deterministic outcomes.
- Golden runs remain byte-equivalent across 100 runs.

**All stages**

- Zero network connections observed during a full smoke run under `strace`.
- Keyboard-only completion of the primary journey.
- No P0/P1 defects open at release; all release-gate tests pass on supported distributions.
- At least one external reviewer can build and run the release artifact from the release notes.

## 11. Constraints and assumptions

- Single developer initially; architecture and process must stay proportionate.
- Linux x86_64 and glibc 2.35+ are the supported baseline.
- Flutter stable and Rust stable are pinned; upgrades are deliberate changes with tests.
- SQLite is sufficient for local, single-user data; no external database is permitted.
- The product is distributed only through GitHub Releases; no store or package repository.
- The app's runtime never depends on network availability.
- AI-generated or third-party assets must be licence-checked and recorded.
- The canvas is a first-class surface, not a decorative view; its performance budget is part of the release gate.

## 12. Risks and mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Scope expands into a real infrastructure platform | Missed releases, diluted product | Non-goals are normative; simulation-boundary review on every feature; future ideas go to the roadmap. |
| Many components, shallow behaviour | Looks broad but teaches little | Stage rule: a component ships only when it supports a diagnosis; fidelity table is reviewed per stage. |
| Canvas unreadable at 16–50 services | The core surface fails | Grouping, LOD, search, minimap, list fallback, and a performance gate are part of L3. |
| Determinism drifts as components interact | Product promise fails | Virtual clock, seeded streams, canonical ordering, golden runs, engine versioning. |
| UI becomes cluttered again | Poor navigation and focus | Top bar only; no rail; one primary action; contextual panels; design review gate. |
| SQLite growth or corruption | Loss of history, slow app | Per-run caps, retention, WAL, pre-migration backups, migration tests, storage screen. |
| Schema churn during L1–L3 | Migration bugs and lost data | Versioned topology document, append-only migrations, fixture tests, export/import escape hatch. |
| Flutter↔Rust bridge blocks or complicates delivery | Schedule and performance risk | Walking skeleton first; thin generated API; no business logic in Flutter. |
| GPL-incompatible dependency slips in | Legal/distribution risk | `cargo-deny`, Dart licence audit, dependency policy, generated notices at release. |
| Solo maintainer burnout | Stalled project | Stage-based plan, documentation, ADRs, tests that protect past work, no artificial deadlines. |

## 13. Release criteria per stage

A stage is releasable only when:

- every **M** requirement for that stage is implemented and verified;
- all golden runs for the stage pass in CI and locally;
- migration and backup/restore paths are tested;
- accessibility, performance, offline, and packaging gates pass;
- the fidelity table, docs, ADRs, screenshots, and release notes match shipped behaviour;
- the simulation boundary is audited: no real infrastructure, sockets, or telemetry;
- an AppImage and `.tar.gz` are attached to a GitHub Release with `SHA256SUMS`.

**L1** additionally requires a completed first-run journey and a diagnosed injected failure.  
**L2** additionally requires a diagnosed multi-component cascade and a repaired healthy topology.  
**L3** additionally requires a legible 30+ service topology, a valid generated topology, and a completed campaign.

## 14. Non-goals

These are permanent or explicitly deferred. They are not hidden stretch goals.

- Real Docker/Podman/containerd, Kubernetes, registries, cloud providers, or CI/CD integration.
- Real DNS, sockets, HTTP requests, firewall rules, or host networking.
- Executing source code, real compilers, dependency downloads, or security scans.
- Accounts, collaboration, sync, hosted services, telemetry, or crash reporting.
- Mobile or web versions.
- Windows and macOS support for now; the architecture should not block them, but they are not planned in this cycle.
- Auto-update that performs network access.
- A plugin marketplace or arbitrary extension execution.
- Emulating a specific vendor's exact implementation.
- Gamification that obscures the engineering model, permanent currency, or unlock trees.
- Multiple simultaneous active simulations. One active run, many stored projects.

The permanent boundary is the simulation itself: **no external application or service is part of the product's runtime**. A future feature may export a report for the user to read elsewhere, but KONCET will not orchestrate real infrastructure.

## 15. Deferred decisions

| Question | Default | Revisit |
| --- | --- | --- |
| Exact campaign mechanics and chapter count | Completion-based, no permanent currency | L3 design |
| Fidelity depth per component | Hybrid; decisions first | Each stage gate |
| Localisation | English UI, i18n-ready architecture | After L2 |
| macOS/Windows | Deferred | After L3 |
| Auto-update | None | Not planned |
| Topology schema version naming | v2 document with explicit `schema_version` | Schema draft |
| Detailed vs simplified evidence view | Detailed view over the same state | L3 |

## 16. Glossary

See the [glossary](../reference/glossary.md). New terms introduced by this document — topology, node, zone, instance, request, intervention, fidelity profile, campaign — must be added there in the same change.
