# ADR-0010: Infrastructure Simulation Scope and Staged L1–L3

> **Status:** Accepted · **Date:** 2026-12-12 · **Decision owner:** project owner  
> **Related:** [PRD](../../product/prd.md) · [Roadmap](../../product/roadmap.md) · [Topology schema](../../reference/topology-schema.md) · [Scenario schema v2](../../reference/scenario-schema.md)

## Context

KONCET began as a single-service deployment workbench. `v0.1.0` modelled one service, one proxy route, and an inbound firewall. `v0.3.0` added the M1 composition turn: a turn-based piece/socket exercise about runtime, port, memory, and shared-database conflicts.

Those limits were partly deliberate token-era scope control, not a permanent product identity. The product direction is now broader: an offline simulator where a user can compose a realistic infrastructure topology, run it on a virtual clock, observe request flow and failures, diagnose causes, and repair the design.

Two things must not change:

- **Offline, local-first, no real effects.** No containers, sockets, network, cloud, accounts, or telemetry.
- **Determinism.** The same inputs and engine version must produce the same event stream.

The open question is not whether to broaden, but how to broaden without producing many shallow boxes or an unreadable canvas.

## Decision

1. **KONCET is an infrastructure simulator.** It models systems, not a single deployment pipeline. A topology contains services, DNS, load balancers/reverse proxies, caches, databases and replicas, object storage, queues and workers, observability, firewalls/subnets, and logical nodes/zones.

2. **The target is L3.** 16–50 services across 3–5 logical nodes/zones, with the full component catalog. Multi-node means **logical failure domains**, not Kubernetes scheduling.

3. **Delivery is staged L1 → L2 → L3.** Each stage has an exit gate and must be diagnosable before the next begins. A component ships only when its behaviour supports a diagnosis.

4. **Fidelity is hybrid.** Model logic and the protocol consequences that change a design decision: DNS TTL, HTTP status/routing, TLS validity, cache hit/miss, database latency/pool/replica, queue backlog/retry, object-storage bandwidth/error, firewall isolation, and node/zone failure. Do not emulate packets, kernels, real timing, or vendor-specific configuration.

5. **Topology and scenario are separate documents.** A topology describes the system and is reusable. A scenario wraps a topology with objectives, constraints, faults, a seed, and limits. Both are versioned and canonicalised.

6. **One active run, many projects.** Concurrency is bounded to one live simulation to keep determinism and the UI simple. Projects, topologies, scenarios, and history remain stored.

7. **The workspace is canvas-first.** Global navigation lives in a top bar. There is no navigation rail and no permanent left panel. The inspector is on the right, open by default, collapsible, and reopenable from a floating corner strip. A list/table fallback has parity with the canvas.

8. **The identity ADRs remain in force.** ADR-0003 (in-process Rust core), ADR-0004 (SQLite), ADR-0005 (deterministic virtual time), ADR-0006 (offline boundary), ADR-0007 (GPL), and ADR-0008 (GitHub-only distribution) are unchanged.

9. **M1 is absorbed, not discarded.** The piece/socket composition turn becomes an introductory tutorial scenario in the scenario/campaign structure. ADR-0009 receives an addendum; it is not silently deleted.

## Consequences

**Positive**

- The product can represent realistic multi-tier systems without abandoning determinism or offline operation.
- Reusable topologies make scenarios, campaigns, imports, and the generator coherent.
- The staged model keeps each level testable and diagnosable.
- A single canvas-first workspace scales from 4 to 50 services with LOD and a list fallback.

**Negative**

- Scope and test surface grow substantially: more subsystems, schemas, migrations, and UI states.
- The canvas and inspector carry a real performance budget.
- Schema churn during L1–L3 requires disciplined migration fixtures.
- More components mean more chances of shallow behaviour; the stage rule must be enforced.
- The old single-service screens and routes are restructured, which is a breaking UI change.

**Mitigations**

- Golden runs, canonical ordering, and seeded streams protect determinism.
- Topology and scenario JSON documents plus index tables keep storage manageable.
- LOD, grouping, search, minimap, and list fallback address scale.
- A fidelity table and per-stage gate prevent “box-counting” progress.
- ADRs and a single documentation set keep decisions traceable.

## Alternatives considered

| Alternative | Why rejected |
| --- | --- |
| Stay single-service | Contradicts the product direction and the user's goal; limits were token-era, not identity. |
| Ship L3 immediately | Produces shallow components and an unreadable canvas; no reliable gate. |
| Full protocol emulation | High cost, low decision value; packet-level realism is not the product promise. |
| Real Docker/Kubernetes/cloud adapters | Violates the offline simulation boundary and local-first ownership. |
| Multiple active simulations | Adds nondeterminism and UI complexity without serving the core loop. |
| Replace the workbench entirely | Loses build/container depth that remains useful as service-level detail. |

## Relationship to ADR-0009

ADR-0009 introduced the M1 composition layer. This ADR does not erase it:

- The piece/socket concepts map to services, components, and constrained placements.
- The turn loop maps to a scenario with `fixed_topology: true`, objectives, and faults.
- `Shared Fate` becomes an introductory tutorial scenario.
- There is no separate “Puzzle” top-level mode.

An addendum on ADR-0009 must state this absorption when the docs are promoted.

## Follow-ups

1. Promote the PRD, UI/IA, design-system, roadmap, topology schema, scenario schema, and architecture drafts into `docs/`.
2. Add the ADR-0009 addendum and update the ADR index.
3. Implement L1 first: topology document, canvas, services, LB, cache, database, request flow, run controls, evidence, and SQLite persistence.
4. Keep `v0.3.0` untouched; ship future work as new versions.
5. Track distribution hardening separately (`0.4.0` full bundle and native Nix package;
   other native packages later).
