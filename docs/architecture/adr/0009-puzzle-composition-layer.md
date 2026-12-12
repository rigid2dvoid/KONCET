# ADR-0009: Turn-based composition layer

> **Status:** Accepted; amended by ADR-0010
> **Date:** 2026-12-03
> **Decision owners:** KONCET maintainers

## Context

Through `v0.2.0`, KONCET is a deterministic, single-service deployment workbench. The
deployment loop is real and tested, but its interaction model is linear: author a project,
start a run, and observe one release pipeline. The product direction for `v0.3.0` is a
**systems simulator with a puzzle lens**: the user composes multiple app pieces onto shared
infrastructure, resolves resource conflicts, and diagnoses correlated failure.

Two constraints shape the decision:

1. **Simulation, never impersonation.** The new layer must stay offline, deterministic, and
   honest about what is modelled. It must not become a game economy that hides the engineering
   model.
2. **Reuse the deterministic core.** The virtual clock, seeded streams, event/log/metric
   output, golden-run discipline, and FFI boundary are already the right substrate. The new
   layer should be a first-class simulation mode, not a UI veneer over the old run screen.

## Decision

Add a turn-based composition layer (M1) to the existing simulator.

- **Domain model:** `PuzzleTurn`, `AppPiece`, `Need`, `Socket`, `Loadout`, `Binding`,
  `Allocation`, `TurnResolution`, and `DiagnosisReport`. Pieces declare runtime, port, memory,
  and database needs; sockets provide compatible capacity.
- **Four conflicts:** runtime version, port allocation, memory capacity, and database capacity.
  The shared database also creates correlated failure: a latency spike degrades every dependent
  piece. A dedicated database isolates one piece at a point cost.
- **Turn loop:** Briefing → Compose → Validate → Resolve → Diagnose → Result → Repair/Retry.
- **Points, not currency:** each turn has a point allowance that resets. Points are not a
  balance, not a meta-currency, and not permanent progression. The economy is a decision
  constraint, not a reward loop.
- **Targets, not stars:** uptime, flow, and remaining points each have a target. The M1 turn
  deliberately has no 3-of-3 solution.
- **Composition canvas:** free placement with snap to sockets, plus an accessible list view
  with the same bindings. Layout coordinates are presentation-only and never affect resolution.
- **Deterministic resolver:** the existing 100 ms virtual clock, integer basis points, scheduled
  events, and stable ordering. Identical turn, loadout, and seed produce identical output.
- **Diagnosis:** evidence is generated from the authored turn and resolution (event, log,
  metric, observation). The user selects a hypothesis and then a repair. Wrong hypotheses are
  not punished.
- **M1 scope:** one curated turn (`Shared Fate`), an in-memory session, and a JSON-shaped FFI
  state. SQLite persistence for puzzle sessions is deferred until the playtest gate passes.

## Consequences

Positive:

- The composition layer exercises the same deterministic engine and improves the product's
  systems-design story without a second simulation runtime.
- The four conflicts are visible, testable, and reproducible; golden tests can pin A–D builds.
- The free canvas plus list fallback serves both direct manipulation and keyboard/accessibility
  needs.
- The pivot is explicit in the domain model, not hidden in the UI.

Negative:

- Two interaction loops now share one product. Onboarding must explain which loop is which.
- The M1 session is in-memory, so closing the app discards the turn. This must be documented
  until persistence lands.
- The nested puzzle state crosses the FFI as JSON. That is pragmatic for M1 but should be
  revisited if the API grows further.
- A single curated turn is not a campaign. The layer is a vertical slice, not a complete game.

Follow-up:

- Run the M1 playtest gate before adding a generator, multi-turn progression, or persistence.
- If the gate passes, add SQLite tables for turns, loadouts, results, diagnoses, and repairs.
- Keep ADR-0006 (offline boundary) and ADR-0005 (determinism) authoritative for the new layer.

## Alternatives considered

- **UI-only puzzle over the existing run screen.** Rejected: it would reproduce the current
  "visual deployment" limitation and make the four conflicts cosmetic.
- **A full game economy with unlocks, currency, and permanent progression.** Rejected: it
  conflicts with the simulator identity and the product's stated non-goal of gamification that
  obscures the engineering model.
- **A separate product with its own repository.** Deferred: it would duplicate the deterministic
  core and the release process. The monorepo can host both loops under one version.
- **A logical slot board only.** Rejected for M1: a free canvas better matches the "piece and
  socket" mental model. The list view remains the accessibility and precision fallback.

## Addendum (2026-12-12) — absorbed into infrastructure simulation

ADR-0010 broadens KONCET to an offline infrastructure simulator with staged L1–L3 scope. The M1
composition layer is not removed; it is absorbed:

- `Shared Fate` becomes an introductory tutorial scenario with `fixed_topology: true`,
  objectives, constraints, and faults.
- Piece/socket concepts map to services, components, placement, and scenario constraints.
- There is no separate **Puzzle** top-level mode. The turn loop is a scenario inside Scenarios
  or Campaign.
- The M1 in-memory limitation is historical. Scenario runs use the normal run snapshot and
  evidence path once the v2 schema lands.
- This ADR remains accepted for the M1 vertical slice. ADR-0010 governs the broader product
  scope and supersedes conflicting product-level text, not the M1 implementation detail.
