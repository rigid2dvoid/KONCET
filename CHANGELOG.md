# Changelog

All notable changes to KONCET are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) with a single product
version across the monorepo.

## [0.4.0] — 2026-12-24

### Added

- Reproducible Nix development shell (`flake.nix`/`flake.lock`) pinning Rust 1.99.1,
  Cargo 1.99.0, Flutter 3.50.1, GTK 3.24.52, X11/Xi, libepoxy, `just`, and
  `flutter_rust_bridge_codegen` 2.13.0.
- Topology v1 domain model: zones, nodes, services, components, edges, certificates, layout,
  limits, validation, canonical JSON, semantic hashing, and unit tests.
- Topology persistence: migration 2 adds the `topologies` table, a strict repository with
  optimistic revision checks and canonical-hash verification, app use cases, FFI commands, and
  regenerated Dart bindings. Tests cover storage round trips, app CRUD, and the bridge.
- L1 topology engine: deterministic replica placement, request generation, load-balancer
  routing, firewall allow/deny, cache TTL/hit-miss, database latency, health changes, and five
  fault types. Emits requests, events, logs, metrics, and snapshots with eight headless tests.
- Live topology run and workspace: in-memory start/advance/pause/resume/stop, a full-width
  topology canvas with dot grid and cursor glow, a collapsible inspector, live request/health
  counters, a run-with-failure menu, and a starter-topology entry from project detail.
- Topology run history and evidence: migration 3 adds `topology_runs` and `topology_evidence`;
  finalised runs persist their snapshot, counters, events, logs, metrics, and request traces.
  Add topology history and detail screens, an evidence drawer, a diagnosis panel, and list/table
  parity in the workspace.
- New top-bar shell: Home with Sandbox/Scenarios/Campaign cards, Library, History, Help, and
  Settings. The navigation rail and permanent left panel are removed; the topology workspace
  stays full width.
- Editable topology canvas: the original topology JSON is the editing surface, so certificates,
  metadata, and component config survive edits. Compose mode adds services, nodes, zones, and
  components, drags cards, connects entities, removes references safely, edits the inspector,
  validates inline, saves with optimistic revisions, and runs after saving. Projects manage
  multiple topologies with starter/blank creation, rename, duplicate, and delete.
- Scenario v2: a topology-bound contract with a briefing, difficulty, tags, seed policy,
  objectives, constraints, the fault catalog, and run limits. Three curated scenarios ship as
  bundled assets (Zone Loss, Cache Flush Storm, Locked Down) with a briefing screen, automatic
  run start, and an objective verdict saved with the run.
- Migration 4 adds the scenario snapshot and verdict columns to `topology_runs`; topology
  history shows the scenario name, verdict, and per-objective results.
- Authoring and scenario end-to-end journeys run in CI alongside the deployment and M1 loops.
- Release engineering: a golden harness repeats each curated scenario 100 times, a headless
  performance budget covers a 20-second L1 run, a static and runtime offline guard checks for
  network syscalls, `cargo-deny` audits licences/bans/sources, and the release workflow runs
  these gates before packaging.
- Distribution: the AppImage and tar.gz bundle the user-space GTK stack (libraries, GSettings
  schemas, GIO modules, GdkPixbuf loaders, GTK modules). `verify-artifacts` checks the archive,
  resolves every shared library, audits permissions and development leakage, and smoke-launches
  the tar bundle.
- Native NixOS package: `packages.koncet` builds the Flutter app and Rust core from source
  against the pinned nixpkgs Flutter SDK, links GTK from the store, and installs a desktop entry
  and icon. `nix run .#koncet` and `nix profile install` work without FUSE, an AppImage, or
  `LD_LIBRARY_PATH`. The release workflow builds and verifies this package before publishing
  portable assets.
- Application icon redrawn as a K-shaped topology with node endpoints. PNG exports cover 16,
  32, 48, 64, 128, 256, and 512 px; `scripts/render-icons.sh` regenerates them from
  `apps/desktop/packaging/koncet.svg` (requires `resvg`). The GTK runner sets the window icon
  name, and the Nix package installs the full icon set plus the same desktop entry used by the
  AppImage instead of a separate generated entry.

### Changed

- Product version advanced to `0.4.0`; the Cargo workspace, Flutter manifests, and `VERSION`
  agree.
- Portable artifact RUNPATH is rewritten to `$ORIGIN`-relative paths for every library and
  module, including libraries that had no RUNPATH; `verify-artifacts` rejects missing or
  build-host paths, and transitive module dependencies are bundled too. Host Wayland client
  libraries, `libstdc++`/`libgcc_s`, and the GLVND user API libraries are no longer bundled,
  so newer host Mesa/LLVM drivers and Wayland libraries load correctly.
- The AppImage builder runs with `APPIMAGE_EXTRACT_AND_RUN=1`, so hosts without FUSE can still
  produce the artifact.
- NixOS contributors can use `nix develop` for the verified toolchain; `packages.koncet` is now
  the distribution package. Native packages for other distributions remain deferred.
- v1 scenarios remain available to the deployment workbench and are read-only for new
  authoring. Curated scenario runs currently evaluate health, uptime, error rate, latency p95,
  and throughput; recovery time and cost are deferred.

### Fixed

- The portable tar.gz now starts directly without `LD_LIBRARY_PATH`; `verify-artifacts` no
  longer masks missing RUNPATH entries.
- Portable artifacts no longer abort during EGL/GL startup on newer Fedora, Arch, and Ubuntu
  hosts caused by bundled `libstdc++`/`libgcc_s` or Wayland libraries shadowing host drivers.
- The Nix smoke check resolves the package closure with the package's own dynamic loader and
  uses pinned nixpkgs Mesa on hosts without `/run/opengl-driver`, so it passes on the Ubuntu
  release runner.
- The release workflow now builds, runs the five-distro container matrix in parallel, and only
  publishes the GitHub Release after the matrix passes. A pull-request `Portable distro matrix`
  workflow builds and exercises the same artifacts on every packaging change.

### Known limitations

- Accessibility evidence is a manual review of the changed screens at 1440×900 with keyboard
  focus and semantics checks; a full assistive-technology audit remains a follow-up.
- The portable matrix passed on Ubuntu 22.04/24.04, Fedora, Arch, and Debian minimal (run
  `51590039618`). On Ubuntu 24.04 the Xvfb/Mesa headless environment cannot create an EGL
  context, so the matrix verifies launch and database creation there while UI rendering was
  reviewed on NixOS; real desktop sessions with DRI3 are expected to render normally.
- The runtime offline guard observes a short packaged smoke window. Source-level guards cover
  the application crates and Dart UI, but they are not a whole-program proof.
- A live topology run is still persisted at completion or stop, not incrementally, so a crash
  mid-run loses that active session. Completed runs reopen with full evidence.
- Objective evaluation covers health, uptime, error rate, latency p95, and throughput.
  Recovery-time and cost objectives, mid-run interventions, and campaign progression are
  deferred.

### Upgrade notes

- Schema 4 adds scenario columns to `topology_runs`. Startup creates a verified pre-migration
  backup and migrates automatically.
- An older application refuses schema 4 instead of downgrading. To roll back, close KONCET,
  restore the pre-migration backup from the XDG data directory, and run the older binary.
- Existing v1 scenarios remain readable in the deployment workbench. New authoring uses v2.
- Starting a curated scenario creates a new project and topology; it does not modify an
  existing project.

## [0.3.0] — 2026-12-03

### Added

- Turn-based composition layer (M1) for the deterministic simulator: an authored `Shared Fate`
  turn with three app pieces, runtime/port/memory/database sockets, a free-form canvas with
  socket snap, and an accessible list-view fallback.
- Four conflict classes: runtime version, port allocation, memory capacity, and shared database
  capacity. The shared database introduces correlated failure and cascading degradation.
- Deterministic turn resolver on the existing 100 ms virtual clock: scheduled traffic surge and
  database latency spike, weighted uptime/flow, 120 one-second samples, and a primary reason.
- Per-turn point allowance (reset each turn, not a currency), three meters (uptime, flow, points),
  and 0–3 target outcomes without star ratings.
- Evidence-based diagnosis loop: symptom, event/log/metric evidence, hypotheses, and repair
  options (`fix-dedicated`, with `fix-memory` as a distractor), plus recompose and retry.
- FFI surface for the M1 session (`puzzle_*`) and regenerated Dart bindings.
- Domain/simulation tests (allocator, golden resolver A–D, diagnosis), bridge smoke test, Flutter
  model/canvas tests, and a full-loop Linux integration test.
- In-app Puzzle navigation entry, composition canvas, list fallback, and diagnosis panels.

### Changed

- Product version advanced to `0.3.0`.
- KONCET is presented as a systems simulator with a puzzle lens; the deployment workbench remains
  available. The composition layer is explicitly not a game economy.
- README and product/architecture docs describe the M1 composition layer and its limits.
- Release documentation applies to `v0.3.0`.

### Known limitations

- M1 puzzle state is in-memory: closing the app discards the current turn. SQLite persistence is
  deferred until after the M1 playtest gate.
- One curated turn; no campaign generator, multi-turn progression, or seed sharing yet.
- The composition layer is a vertical slice for evaluation, not a claim of a complete game.

### Documentation

- ADR-0009: turn-based composition layer.
- README concept, quick start, screenshots, and limitations.
- PRD amendment, roadmap update, architecture/domain/simulation/data-model notes, glossary, and
  screen-flow/testing updates.

## [0.2.0] — 2026-11-25

### Added

- Live operations board: release conveyor, simulated host stack, animated traffic path,
  resource monitor, and activity feed derived from committed run state.
- Project overview now keeps scenarios, the primary Start run action, virtual source, and recent
  runs close together; duplicate per-scenario Run buttons were removed.
- Repeatable screenshot harness (`just screenshots`) and README showcase assets at 1440×900.
- One-command source launcher (`run.sh`) and user-local installer (`install.sh`) with desktop
  entry, icon, checksum verification, and uninstall support.
- Optional `install.sh --latest` upgrade path from public GitHub Releases. The running app stays
  offline; network access happens only when the installer is explicitly asked to update.
- Build metadata (version, commit, date) in Settings and diagnostics.
- GitHub Actions workflows for Linux quality gates and tagged release packaging.

### Changed

- Product version advanced to `0.2.0`; generated bridge and release artifacts were rebuilt.
- Scenario lists keep the baseline first, and new HTTP-service projects describe their actual
  profile.
- Live runs show “In progress” instead of an unknown result, and uptime comes from simulation
  metrics rather than the final-only summary.
- Metric chart axes were cleaned up for readability.
- Release builds refuse a dirty working tree unless `KONCET_ALLOW_DIRTY=1` is explicitly set.

### Fixed

- Settings and project layouts stay readable at the supported 1024×720 minimum width.
- The installed desktop entry no longer points at a stale build after reinstalling from a newer
  release.

### Documentation

- Benefit-first README with real UI screenshots, scope, installation, upgrading, and update
  guidance.
- Scenario schema, screen flows, design system, toolchain, testing, release, and phase status
  aligned with the implemented `0.2.0` build.

### Known issues

- GitHub tag and release are not created in this workspace; publish from a clean tagged commit.
- Distribution QA on the full Linux matrix and the offline syscall proof remain release gates.
- Local artifacts were built on a newer baseline than Ubuntu 22.04; the release workflow rebuilds
  on the documented Ubuntu 22.04 runner.
- The in-app scenario editor covers the main fields plus a canonical JSON preview; it does not
  yet expose a raw JSON editing mode.

## [0.1.0] — Superseded before public release

### Added

- Deterministic simulation core: seeded virtual time, build stages, failure injection,
  immutable image manifests, container/process lifecycle, restart backoff, proxy/firewall
  probes, health checks, metrics, logs, and recorded commands.
- SQLite storage with embedded migrations, WAL, pre-migration backups, retention, query-only
  readers, single-instance locking, corruption checks, and interrupted-run reconciliation.
- Application layer for projects, virtual source trees, templates, scenario presets and
  optimistic revisions, one active run session, persisted event/log/metric fan-out, history,
  settings, backups, and diagnostics.
- `flutter_rust_bridge` v2 surface with stable DTOs, typed errors, session/log/metric streams,
  panic containment, and a 100 ms ticker that persists before publishing.
- Initial Flutter Linux desktop app with Material 3 design system, bundled Inter/JetBrains Mono,
  project flow, source editor with autosave, scenario editor, live run workspace, history,
  settings, recovery screen, quit confirmation, and window geometry persistence.
- Version, codegen, test, release, packaging, checksum, notices, and SBOM tooling (`VERSION`,
  `justfile`, `scripts/`).

### Documentation

- Initial product requirements, use cases, and roadmap.
- Architecture overview, simulation-engine design, domain model, data model,
  desktop FFI design, and security model.
- Material 3 design system and screen/flow specification.
- Monorepo, development workflow, testing, and release planning.
- Scenario schema and event catalogue references.
- GPL-3.0-or-later licensing and repository governance documents.
