# Product Roadmap

> **Status:** Baseline · **Directional, not a commitment**  
> **Last updated:** 2026-12-03  
> **Related:** [PRD](prd.md) · [Phase 1 plan](../project/phase-1-plan.md) · [ADR-0009](../architecture/adr/0009-puzzle-composition-layer.md)

KONCET follows capability milestones rather than dates. A milestone closes only when
its exit criteria and documentation are complete. The single product version advances
with the monorepo; there are no separately versioned packages.

| Phase | Version | Theme | Exit criteria |
| --- | --- | --- | --- |
| 0 | — | Blueprint | Product, architecture, UX, and engineering docs baselined; contradictions resolved. |
| 1 | `0.1.0` | Single-service deployment simulator | Full loop works offline on Linux; release artifacts and notices published. |
| 1.x | `0.1.x` | Hardening | Defects, compatibility, accessibility, performance, and packaging fixes only. |
| 2 | `0.2.0` | Operations board and reproducible release | Live board, release artifacts, installer, checksums, and release workflow shipped. |
| 3 | `0.3.0` | Composition layer (M1) | One curated turn composes, resolves, diagnoses, repairs, and retries; docs and gate complete. |
| 4 | `0.4.0` | Multi-turn composition campaign | Seeded campaign, generator, persistence, and progression decisions. |
| 5 | `0.9.0` | Release candidate | Feature freeze; only defects, compatibility, accessibility, and polish. |
| 6 | `1.0.0` | Stable | Schema and contract stability with documented compatibility promises. |

## Phase 1 — `0.1.0` Single-service simulator

**Included**

- Project and virtual source management with templates and snapshots.
- Scenario editor and four presets.
- Deterministic virtual clock, seeded simulation, command trace.
- Staged build, immutable image, container lifecycle, process supervisor.
- Deployment status derived from app health, proxy reachability, and firewall policy.
- Structured logs, timeline, and basic CPU/memory/network monitoring.
- Run history with read-only detail.
- SQLite persistence, backup, retention, single-instance and crash recovery.
- Material 3 desktop UI, light/dark/system, accessibility baseline.
- Linux AppImage and `.tar.gz`, GPL notices, checksums, GitHub Release.

**Excluded**

Real infrastructure, remote services, accounts, collaboration, mobile/web, Windows,
macOS, arbitrary code execution, automatic updates, telemetry, and background network
access.

## Phase 2 — `0.2.0` Operations board and reproducible release

Delivered:

- Live operations board, release conveyor, simulated host stack, traffic path, resource monitor,
  and activity feed.
- Installer, AppImage/tar.gz packaging, checksums, SBOM, and GitHub release workflow.
- Build metadata, window geometry persistence, recovery screen, and release documentation.

Candidate scope that was considered but not delivered in `0.2.0`:

- Multiple services per deployment and multiple proxy routes.
- Container-to-container network model, service discovery aliases, and richer firewall
  evaluation.
- Run replay from the persisted command trace with step/seek controls.
- Run comparison by scenario, seed, and final state.
- Portable project/scenario bundles with versioned schema.
- Larger scenario library and guided failure exercises.
- Optional synthetic traffic profiles to exercise proxy and monitoring behaviour.

Those remain candidates for later phases. They still must not integrate with real containers,
registries, or CI/CD.

## Phase 3 — `0.3.0` Composition layer (M1)

**Delivered in `0.3.0`**

- Turn-based loop: Briefing → Compose → Validate → Resolve → Diagnose → Result →
  Repair/Retry.
- Free-form composition canvas with snap to sockets, plus an accessible list view.
- Four conflicts: runtime version, port allocation, memory capacity, and shared database
  capacity.
- Shared-database cascade and dedicated-database isolation as a point trade-off.
- Per-turn points (reset, not currency), uptime/flow/points targets, no stars.
- Evidence-based diagnosis with event, log, metric, and observation clues.
- Deterministic resolver on the existing virtual clock, with golden A–D builds.
- One curated turn, `Shared Fate`; in-memory session; no campaign generator or progression.

**Exit criteria**

- M1 playtest gate passes (see PRD §15.6).
- The full loop is exercised by a Linux integration test.
- README, CHANGELOG, ADR-0009, PRD, roadmap, architecture, glossary, and screenshots match
  the shipped behaviour.
- The in-memory limitation is documented.

## Phase 4 — `0.4.0` Multi-turn composition campaign

Candidates:

- Seeded campaign generator over the full piece/socket pool.
- SQLite persistence for turns, loadouts, results, diagnoses, and repairs.
- Light roguelite consequences and flat progression, as decided for the product.
- More piece/socket types, event decks, and difficulty bands.
- Headless balance harness over many seeds.

## Phase 5 — `0.9.0` Learning and portability

Candidates:

- Bahasa Indonesia localisation (`id_ID`) and translation infrastructure hardening.
- Curated in-app scenario library with explanations and expected outcomes.
- Additional packaging: `.deb` and Flatpak or Snap, if a clear maintenance model exists.
- macOS and Windows feasibility spikes, with platform-specific packaging and QA.
- Exportable run reports for portfolios or classroom use.

## Deliberately not planned

These ideas conflict with the product's identity or realistic maintenance:

- Real Docker/Kubernetes/cloud adapters.
- A plugin marketplace or arbitrary extension execution.
- Hosted accounts, sync, collaboration, or telemetry.
- Auto-update that silently performs network access.
- Emulating a specific vendor's exact implementation.
- Gamification that obscures the engineering model.
- Permanent points, meta-currency, or unlock trees in the composition layer.

## Change control

Adding a roadmap phase or promoting a candidate requires:

1. an updated problem statement and acceptance criteria in the PRD;
2. an ADR for material architecture choices;
3. an impact assessment on determinism, storage, UI, and licensing;
4. explicit confirmation that the simulation boundary remains intact.
