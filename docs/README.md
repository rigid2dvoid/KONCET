# KONCET Documentation

> **Status:** Baseline v2 — infrastructure simulation · **Applies to:** L1–L3  
> **Date:** 2026-12-25  
> **Current release:** `0.4.0` — L1 topology foundation

This directory is the source of truth for KONCET's product intent, architecture,
interaction design, engineering process, and release plan. KONCET is an offline,
deterministic, local-first infrastructure simulator. The single-service deployment
workbench and the M1 composition turn remain documented as historical detail; the v2
direction is a topology-first simulator delivered in stages L1 → L2 → L3.

## Reading paths

| If you are… | Read, in order |
| --- | --- |
| Evaluating the product | [PRD](product/prd.md) → [Use cases](product/use-cases.md) → [Roadmap](product/roadmap.md) |
| Implementing the core | [Architecture overview](architecture/overview.md) → [Simulation engine](architecture/simulation-engine.md) → [Domain model](architecture/domain-model.md) → [Data model](architecture/data-model.md) |
| Working on topology or scenarios | [Topology schema](reference/topology-schema.md) → [Scenario schema v2](reference/scenario-schema.md) → [Domain model](architecture/domain-model.md) |
| Building the UI | [Design system](design/design-system.md) → [Screens and flows](design/screens-and-flows.md) → [Desktop bridge](architecture/desktop-bridge.md) |
| Setting up a dev environment | [Toolchain](engineering/toolchain.md) → [Development workflow](engineering/development-workflow.md) |
| Preparing a release | [Monorepo](engineering/monorepo.md) → [Testing](engineering/testing-strategy.md) → [Release and distribution](engineering/release-and-distribution.md) |
| Understanding the direction | [ADR-0010](architecture/adr/0010-infrastructure-simulation-scope.md) → [ADR-0009 addendum](architecture/adr/0009-puzzle-composition-layer.md) |
| Contributing | [Development workflow](engineering/development-workflow.md) → [Roadmap](product/roadmap.md) |

The repository ships a pinned Nix dev shell; run `nix develop` to enter the same toolchain family
used by CI. The flake also exposes the native NixOS package `packages.koncet`; portable
AppImage/tar.gz releases are built and checked on the five-distro container matrix in GitHub
Actions. See [Release and distribution](engineering/release-and-distribution.md).

## Structure

```text
docs/
├── product/        Problem, users, scope, requirements, journeys, roadmap
├── architecture/   System structure, engine, domain, data, FFI, security, ADRs
├── design/         Brand, Material 3 tokens, components, screens, UX flows
├── engineering/    Monorepo, workflow, testing, release and distribution
├── project/        Historical phase plans and delivery gates
└── reference/      Topology, scenario, puzzle archive, events, glossary
```

## Document index

| Area | Documents |
| --- | --- |
| Product | [PRD](product/prd.md) · [Use cases](product/use-cases.md) · [Roadmap](product/roadmap.md) |
| Architecture | [Overview](architecture/overview.md) · [Stack](architecture/stack.md) · [Simulation engine](architecture/simulation-engine.md) · [Domain model](architecture/domain-model.md) · [Data model](architecture/data-model.md) · [Desktop bridge](architecture/desktop-bridge.md) · [Security](architecture/security.md) · [ADRs](architecture/adr/README.md) |
| Direction | [ADR-0010](architecture/adr/0010-infrastructure-simulation-scope.md) · [ADR-0009](architecture/adr/0009-puzzle-composition-layer.md) |
| Design | [Design system](design/design-system.md) · [Screens and flows](design/screens-and-flows.md) |
| Toolchain | [Toolchain versions](engineering/toolchain.md) |
| Engineering | [Monorepo](engineering/monorepo.md) · [Workflow](engineering/development-workflow.md) · [Testing](engineering/testing-strategy.md) · [Release](engineering/release-and-distribution.md) |
| Project | [Phase 1 plan](project/phase-1-plan.md) (historical) |
| Reference | [Topology schema](reference/topology-schema.md) · [Scenario schema v2](reference/scenario-schema.md) · [Puzzle schema (archived)](reference/puzzle-schema.md) · [Event catalogue](reference/event-catalog.md) · [Glossary](reference/glossary.md) |

## Conventions

- Documents are written in English and use RFC 2119 keywords (`MUST`, `SHOULD`,
  `MAY`) where requirements are normative.
- Each document starts with a status block. Statuses are:
  - **Draft** — under discussion; not safe to implement.
  - **Baseline** — approved direction for the stated stage; implementation must
    conform or raise a change.
  - **Decision** — an accepted ADR; supersedes earlier conflicting text.
  - **Archived** — retained for history; links to its replacement.
  - **Superseded** — replaced by a later document or ADR.
- Architecture documents may contain a **historical** section for the `v0.1.0`–`v0.3.0`
  single-service model. The v2 section at the top wins where they conflict.
- Diagrams use Mermaid and live in the Markdown source.
- Links are relative so the documentation works offline and in GitHub.
- Terminology is defined in the [glossary](reference/glossary.md). Product copy and
  code identifiers should use those terms consistently.

## Document precedence

When documents conflict, resolve in this order:

1. Accepted ADRs in [`architecture/adr/`](architecture/adr/README.md).
2. Architecture contracts (`simulation-engine.md`, `data-model.md`, `desktop-bridge.md`),
   with the v2 section ahead of any historical section.
3. The PRD and reference schemas.
4. Design and engineering guidance.
5. Root-level prose.

Conflicts must be fixed in the same change that reveals them. Silent divergence between
documentation and implementation is treated as a defect.

## Maintaining the documentation

- Update the affected document in the same pull request as a behaviour or interface change.
- Changing a normative requirement requires a PRD change and, where relevant, an ADR.
- Changing persisted data requires a migration plan and an update to the data model.
- Changing the engine's observable behaviour requires a golden-run update, an engine
  compatibility note, and usually a version bump.
- Changing a topology or scenario field requires a schema version decision, a migration
  note, and fixture updates.
- Add an ADR only for decisions that are costly to reverse or shape multiple components.
  Do not use ADRs for routine implementation details.
- Keep the historical sections accurate enough for migration, but do not extend them with
  new product scope.
