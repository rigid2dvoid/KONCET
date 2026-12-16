# Product Roadmap

> **Status:** Baseline v2 — capability backbone + indicative versions · **Date:** 2026-12-12  
> **Directional, not a commitment.** A stage closes only when its exit criteria and documentation are complete.  
> **Related:** [PRD](prd.md) · [UI/IA](../design/screens-and-flows.md) · [ADR-0010](../architecture/adr/0010-infrastructure-simulation-scope.md)

## Direction

The north star is **L3**: 16–50 services across 3–5 logical nodes/zones, with the full component catalog, hybrid fidelity, and a legible workspace.

The roadmap is organised by **capability**, not by version number. Versions are **indicative markers** for release planning; they may shift without changing the stage. The binding unit is the stage and its exit gate.

One rule keeps the model honest: **a stage ships only when its components are deep enough to support a diagnosis**, not merely present.

## Stage table

| Stage | Capability | Version (indicative) | Scale | Exit gate |
| --- | --- | --- | --- | --- |
| **M1** (delivered) | Composition turn | `0.3.0` | One curated turn | Turn composes, resolves, diagnoses, repairs, retries |
| **M2 Foundation** | L1 | `0.4.x` | 3–5 services, 1 node | Build, run, observe, and diagnose one failure |
| **M3 Production** | L2 | `0.5–0.6` | 6–12 services, 1–3 nodes | Diagnose a multi-component cascade and repair it |
| **M4 Scale** | L3 | `0.7–0.8` | 16–50 services, 3–5 zones | Legible at scale; generator and campaign work |
| **M5 Product** | Stabilisation | `0.9–1.0` | L3 | Stable contracts, onboarding, distribution, docs |

## M2 Foundation — L1

**Included**

- Topology document v1: services, components, edges, one node.
- Full-width canvas, templates, validation, list/table fallback.
- Top bar shell: Home, Library, History, Help, Settings; no rail.
- Inspector: open by default, collapsible, floating strip.
- Services with replicas, resources, health checks, restart policy.
- Load balancer/reverse proxy with host/path routes and health checks.
- Cache with TTL, hit/miss, eviction.
- Database with connection pool and query latency.
- Request flow, virtual clock, pause/resume/speed.
- Basic logs, events, metrics, request traces, primary reason.
- SQLite persistence for projects and runs.
- Two to three curated scenarios; M1 composition absorbed as a tutorial scenario.
- Tiered onboarding: learner path and practitioner shortcut.

**Exit criteria**

- A new user builds a 4–5 service topology from a template and runs it.
- The user diagnoses one injected failure from evidence, not by guessing.
- A completed run reopens after restart with identical state and evidence.
- L1 golden runs pass 100 consecutive times.
- Offline, accessibility, and packaging gates pass.

**Not included**

- DNS, queue/worker, object storage, observability stack, firewall/subnet, multi-zone.
- Import/export, generator, campaign.
- Advanced TLS/retry policies.

## M3 Production — L2

**Included**

- DNS with records, TTL, resolver cache, and propagation.
- Database replicas, read/write routing, lag, failover.
- Queue/worker with backlog, retry/backoff, dead-letter.
- Object storage with bandwidth, latency, errors.
- Observability stack with logs, metrics, alerts, evidence links.
- Firewall/subnet zones and deterministic allow/deny.
- Logical nodes and zones with capacity and failure domains.
- YAML/JSON import and export with a versioned schema.
- Scenario library with tags, difficulty, and concepts.
- Cascade diagnosis across at least three components.
- Run comparison.
- Inspector depth for source/build/runtime as optional service detail.

**Exit criteria**

- A user rebuilds the reference topology: DNS → LB → app replicas → cache → DB + replica → queue/worker → object storage → observability, inside firewall zones.
- A cascade across at least three components is diagnosed to its root cause.
- The repaired topology reaches healthy without changing unrelated components.
- Import/export round-trips without semantic loss.
- L2 golden runs pass 100 consecutive times.

**Not included**

- 16–50 service scale, grouping/LOD, generator, campaign.
- Advanced rate limits, sticky sessions, and certificate automation.

## M4 Scale — L3

**Included**

- 16–50 services across 3–5 zones.
- Grouping, layers, level-of-detail, search, minimap, focus mode.
- Seeded topology generator with constraints.
- Performance work: 60 fps pan/zoom at scale; event and log backpressure.
- Campaign: ordered scenarios with progression and completion.
- Full topology and campaign persistence.
- Cross-zone cascades and blast-radius analysis.
- Advanced policies: certificate renewal automation, retries, sticky sessions, rate limits.

**Exit criteria**

- A 30+ service topology across 3–5 zones remains legible and responsive.
- The generator produces valid, runnable topologies with documented constraints.
- A campaign can be completed end-to-end with deterministic outcomes.
- L3 golden runs pass 100 consecutive times.
- Memory and CPU budgets pass on reference hardware.

**Not included**

- Real infrastructure adapters, cloud, accounts, telemetry.
- Multiple simultaneous active simulations.

## M5 Product — stabilisation

**Included**

- Contract stability for topology, scenario, campaign, and storage schemas.
- Onboarding polish, glossary, fidelity reference, and accessibility audit.
- Localisation readiness; English shipped first.
- Distribution hardening and reproducible artifacts.
- Documentation, ADRs, screenshots, and release notes complete.
- Defect, compatibility, and performance fixes only.

**Exit criteria**

- Schema and contract stability with documented compatibility promises.
- A new user completes the first journey without external instructions.
- An external reviewer builds and runs the release artifact from the release notes.
- No P0/P1 defects open at release.

## Parallel tracks

These run alongside the stages; they are not stage gates unless stated.

| Track | Scope |
| --- | --- |
| **Distribution 0.4.0** | Full user-space GTK bundle, `ldd` audit, distro matrix, native Nix package (`packages.koncet`), NixOS without `LD_LIBRARY_PATH` |
| **Distribution later** | `.deb`/`.rpm`/AUR packages, reproducible build notes |
| **Documentation** | PRD, UI/IA, schema, architecture, ADRs, glossary, release notes |
| **Testing** | Golden runs, determinism harness, accessibility, performance, offline audit |
| **Accessibility** | Keyboard paths, list/table parity, reduced motion, screen-reader announcements |

Distribution work is tracked separately in
[release-and-distribution.md](../engineering/release-and-distribution.md). It must not delay the
L1 product gate unless a release blocker is found.

## Deliberately not planned

- Real Docker/Kubernetes/cloud adapters.
- Real DNS, sockets, HTTP, firewall, or host networking.
- Hosted accounts, sync, collaboration, or telemetry.
- Mobile or web versions.
- Windows and macOS for now; revisit after L3.
- Auto-update that performs network access.
- A plugin marketplace or arbitrary extension execution.
- Emulating a specific vendor's exact implementation.
- Permanent currency, unlock trees, or gamification that obscures the model.
- Multiple simultaneous active simulations.

## Version policy

- Versions are **indicative**, not promises. A stage may span multiple releases.
- A release note must state which stage gate it claims and which requirements are covered.
- A version may ship a subset of a stage only if the subset is independently useful and the remaining gate is explicit.
- `v0.3.0` is never retagged. Distribution fixes ship as `0.4.0` and later.
- `1.0.0` is reserved for schema and contract stability, not for feature completeness.

## Change control

Adding a stage, promoting a candidate, or changing a gate requires:

1. an updated problem statement and acceptance criteria in the PRD;
2. an ADR for material architecture or product choices;
3. an impact assessment on determinism, storage, UI, performance, and licensing;
4. explicit confirmation that the simulation boundary remains intact;
5. a documentation update in the same change.
