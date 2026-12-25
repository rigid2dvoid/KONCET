# Testing Strategy

> **Status:** Baseline v2 — infrastructure simulation · **Applies to:** L1–L3
> **Last updated:** 2026-12-25
> **Related:** [Development workflow](development-workflow.md) · [Simulation engine](../architecture/simulation-engine.md) · [Topology schema](../reference/topology-schema.md) · [Scenario schema v2](../reference/scenario-schema.md)

> **v2 note:** the `v0.1.0`–`v0.3.0` tests below remain valid for the workbench and the M1 tutorial. L1 now includes topology/scenario validation, canonical hashing, topology-engine determinism and fault tests, storage/FFI round trips, live topology-session tests, topology run/evidence persistence tests, and the bridge flow for starting, controlling, and reading a topology run. Canvas interaction and 50-service performance tests remain with the L3/gate work.

## 0. Execution tiers

- **Daily/experimental tier (default):** the solo maintainer edits locally and commits directly
  to `main` or a local branch without PR, automatic CI, docs/golden sync, bundling, or
  distribution builds. Run fast checks relevant to the files touched as needed; full golden
  100×, coverage thresholds, the five-distro matrix, SBOM, and performance runs are not required
  for everyday iteration.
- **Release/requested tier:** before a stable release tag or whenever requested, run the full
  suite below plus the release gates in [Release and distribution](release-and-distribution.md).
  This includes golden 100×, performance budgets, coverage targets, offline/security checks,
  the five-distro portable matrix, `nix-check`, artifacts, SBOM, checksums, and the manual QA
  matrix.
- **Always-on invariants:** deterministic engine rules without network/process APIs in
  shipping crates, local data protections, no secrets/user data in commits, and tests for any
  schema/FFI/engine contract you change before release.
- **CI triggers:** `ci.yml` runs only on `workflow_dispatch` or external pull requests;
  `portable-matrix.yml` runs on pull requests or manually; `release.yml` runs on release tags.
  Direct solo commits do not trigger automatic CI.

## 1. Principles

- Test the **contract**, not implementation details: observable events, state, persistence, and
  UI behaviour.
- The engine must be testable without the UI, display server, wall-clock waiting, or network.
- Prefer deterministic fixtures and golden runs over brittle timing-based tests.
- Bug fixes should add a regression test; shipped regressions must have one before release.
- Coverage is a diagnostic, not a vanity target. Critical state machines and persistence paths
  are held to a higher bar at release/requested runs.
- Tests must be runnable locally with the same commands used in CI/release runs.

## 2. Test pyramid

| Layer | Scope | Tooling | Runs on |
| --- | --- | --- | --- |
| Unit | Domain invariants, validators, formatting, repository mappings | Rust test, Dart test | Fast, no display |
| Headless simulation | Scenario → canonical events/logs/metrics/final state | Rust test harness, golden JSON | Fast, no display |
| Property | State-machine legality, no panics, bounded data | `proptest` | Fast, no display |
| Storage integration | Migrations, transactions, cascades, corruption handling | Temporary SQLite files | Linux |
| FFI contract | DTO mapping, stream batching, error mapping, panic containment | Rust + Dart integration | Linux |
| Widget/golden | Design system, screen states, light/dark, scaling | Flutter widget/golden tests | Linux, `xvfb` where needed |
| End-to-end | Core journey through the desktop app | Flutter integration_test | Linux CI/display |
| Performance | Engine throughput, log scrolling, startup, DB queries | Benchmarks with budgets | Reference runner |
| Security/offline | Path corpus, oversized inputs, network syscalls, licences | Scripts + `strace`, `cargo-deny` | Release gate |

## 3. Required Rust tests

### Domain

- Constructors reject empty names, invalid paths, bad seeds, resource values, and route rules.
- Every state machine rejects illegal transitions with the correct typed error.
- Deployment-status derivation is table-driven across all subsystem combinations.
- Invariants from [Domain model §7](../architecture/domain-model.md#7-invariants-worth-testing)
  are executable tests.

### Simulation

- Golden run for each preset: Happy Path, Build Failure, Blocked Port, Crash Loop.
- Same inputs run twice → identical canonical event/log/metric output and final snapshot.
- Command trace changes outcome only through recorded commands; replaying the trace reproduces.
- Build failure produces no image/deployment; blocked firewall yields DEGRADED, not HEALTHY.
- Restart backoff, exhaustion, and manual restart follow the documented timeline.
- Log cap emits exactly one truncation event; domain events remain complete.
- Duration limit terminates cleanly and finalises the run.
- No wall-clock, thread, filesystem, or network APIs in `koncet-sim` (architecture test).
- Property tests: event sequence is gapless; clock is monotonic; restart count never decreases;
  no terminal state transitions.

### Storage

- Fresh database applies all migrations and passes `foreign_key_check`.
- Each supported older schema migrates successfully, with backup creation verified.
- Altered migration checksum aborts startup safely.
- Project deletion leaves no orphans in every owned table.
- Run deletion removes events, logs, metrics, builds, images, containers, deployments.
- Concurrent read during write does not fail or block UI-level time budgets.
- Keyset pagination returns stable, non-duplicated results.
- Backup → mutate → restore produces the original state (at least for smoke fixtures).

### FFI/app

- Every domain error has a mapping; an unmapped error fails the contract test.
- A deliberately panicking test endpoint is converted to `internal_error` without unwinding.
- Stream frames are ordered, bounded, and recover from a dropped subscriber.
- Starting a second run returns `active_run_exists` and leaves the first unaffected.
- Large log/metric queries respect page and batch limits.

## 4. Dart/Flutter tests

- Design-system component tests for every shared widget, including disabled/loading/error.
- Status mapping: every enum value has icon + label + tone; no unknown falls through silently.
- Golden tests at 1024×720 and 1440×900, light and dark, for:
  - Projects empty/loading/list;
  - Source editor with validation error;
  - Scenario editor subset;
  - Run overview healthy and build-failed;
  - Runtime crash loop;
  - Network blocked;
  - Logs empty/filtered/truncated;
  - Metrics with data and empty.
- Accessibility checks for semantics, focus order, and minimum target sizes.
- Text scaling 200% and reduced motion variants for critical screens.
- Riverpod controller tests with fake new bridge streams: subscription lifecycle, duplicate frame
  rejection, active-run reconnect, error states.
- No widget test relies on real time; inject fake clocks/streams.

## 5. End-to-end tests

At least these automated journeys on Linux (headless display allowed):

1. Create Static Web project → start Happy Path → run at 8× to completion → assert HEALTHY,
   image present, logs/metrics visible, run appears in history.
2. Build Failure preset → assert failing stage, no image, result `build_failed`, log message.
3. Blocked Port preset → assert DEGRADED, primary reason `firewall_denied`, connectivity check
   fails, fixing the rule in a new run yields HEALTHY.
4. Crash Loop preset → assert restart count reaches limit, container FAILED, reason
   `restart_exhausted`.
5. Restart the app → completed run reopens in read-only mode with the same final data.
6. Quit during active run → prompt path stops cleanly and finalises; forced kill → next launch
   reconciles to `app_terminated`.
7. Second-instance launch is refused or focuses the existing window without opening a second
   database writer.

Tests may use a debug-only accelerated clock or “run to completion” test hook, never production
shortcuts that alter determinism.

## 6. Golden-run format

- Inputs: scenario JSON, source fixture, seed, command trace, engine version.
- Output: canonical JSON files for events, logs, metrics, final snapshot, and summary.
- Keys sorted, floats rounded to fixed precision, timestamps normalised.
- Stored under test fixtures for the owning crate; fixture changes must be explained in review.
- A tool prints a readable diff of the first divergence; raw snapshots alone are insufficient.

## 7. Performance tests

| Test | Budget |
| --- | --- |
| Cold start to interactive Projects (release, warm OS cache) | ≤ 2.5 s |
| Idle CPU with UI open, no run | < 2% |
| Memory, typical project with one completed run | < 400 MB |
| Engine headless: 1 simulated hour at 100 ms ticks | < 3 s |
| UI update handling with active run at 8× | 60 fps target; no frame > 33 ms p95 |
| Log list with 25,000 records | responsive scroll, filter < 300 ms |
| Run history with 1,000 runs | first page < 200 ms p95 |
| Backup of 500 MB database | bounded and progress-visible |

Benchmarks run on documented reference hardware; results are recorded for release or requested
quality runs. Micro-benchmarks do not gate daily commits; performance budgets are release gates.

## 8. Security and offline verification

- Path traversal corpus: `..`, absolute paths, NUL, Unicode confusables, overlong paths.
- Oversized source, scenario, env, log, and page-size inputs are rejected or capped.
- SQL injection payloads are stored as literal data and displayed safely.
- `strace -f -e trace=network` over a full smoke run: no application `connect`/`bind`/`listen`.
  The window runs against both the portable bundle and the native Nix package.
- `check-nix-package.sh` builds `packages.koncet`, checks that it links GTK from the store
  rather than bundling it, rejects build-host RUNPATH entries, smoke-launches it under Xvfb,
  and runs the same network-syscall window.
- `cargo-deny` prohibits incompatible licences, advisories, and banned crates.
- Dart dependency licence audit and native-plugin review.
- File permissions test: data dir `0700`, db/backups `0600`.
- Fuzz scenario deserialisation and FFI DTO boundaries (bounded time in CI).
- Release asset checksums verify against the built files.

## 9. CI triggers and stages

CI runs only when explicitly requested or on external pull requests; release tags run the full
release workflow. Direct solo commits to `main` do not trigger CI automatically.

When CI or a requested quality run is used:

1. Docs: Markdown links, Mermaid syntax where feasible, version references.
2. Format/lint: `cargo fmt --check`, `cargo clippy -D warnings`, `dart format --output=none`,
   `flutter analyze`.
3. Rust tests: unit, golden, property, storage, FFI contract.
4. Dart tests: unit, widget, golden; headless display if required.
5. Build: Linux debug/release, generated bindings drift check.
6. End-to-end smoke: minimal journey under `xvfb`.
7. Supply chain: `cargo-deny`, Dart licence audit.
8. Release job on tag: full gate + packaging + checksums + SBOM + notices.

The same `just` recipes are the local release/requested gate; no stable release is made without
them.

## 10. Coverage and quality targets

Coverage and quality targets are checked at release/requested quality runs; they are not
blocking gates for daily iteration.

- `koncet-domain` and `koncet-sim`: **≥ 90% branch coverage**, including all state transitions
  and preset paths.
- `koncet-storage` and `koncet-app`: **≥ 85% line coverage**, with migration and deletion paths
  fully covered.
- UI: critical screens and components have golden/state coverage; percentage is not the gate.
- Zero unwaived lints; zero high/critical security advisories; zero denied licences.
- Known skipped tests require a reason and owner recorded with the release/quality run.

## 11. Manual QA matrix before release

- Ubuntu 22.04, Ubuntu 24.04, Fedora latest, Arch current.
- X11 and Wayland; 100%, 125%, 150%, 200% display scaling.
- Light/dark/system themes; reduced motion; 200% text.
- Install/run via AppImage (FUSE) and AppImage extraction fallback; tar.gz launch.
- Fresh profile, upgraded profile with pre-existing database, read-only data directory failure.
- No network at runtime; no unexpected writes outside XDG dirs.
- Keyboard-only main journey; screen-reader smoke test where tooling permits.

## 12. `v0.2.0` implementation status

Implemented and runnable:

- Rust: 38 domain unit tests, 10 simulation tests (four presets, determinism, sequence
  integrity, pause, limits), 18 storage tests (migrations, round trips, cascades, backup,
  lock, corruption, query-only reader), 13 application tests, 2 bridge error tests, and one
  end-to-end bridge smoke test. Architecture guards scan `koncet-domain` and `koncet-sim`
  source for filesystem/network/process APIs.
- Dart: theme/component tests, formatting/status mapping tests, an active-run controller test
  with fake streams, and a Linux integration journey covering project creation, source editor,
  scenario editor, live run to healthy, stop, history, details, and settings.
- A separate screenshot harness seeds representative healthy, failed, degraded, and crashed
  runs and captures the README showcase from the real Flutter render tree at 1440×900.
- Release: the `release.yml` build job produces the AppImage and `.tar.gz`, verifies
  checksums, RUNPATH, permissions, SBOM, notices, and launches the tar bundle without
  `LD_LIBRARY_PATH`. The native Nix package builds from source, audits its installed tree,
  launches under Xvfb, and passes the offline window. `distro-matrix` then runs both portable
  artifacts in parallel on Ubuntu 22.04/24.04, Fedora, Arch, and Debian minimal (no host GTK3)
  before `publish` creates the GitHub Release. The same matrix runs on pull requests via
  `portable-matrix.yml`; the recorded `v0.4.0` run is `51590039618`.
- On Ubuntu 24.04 the Xvfb/Mesa 24 headless environment cannot create an EGL context; the
  matrix allows those two known headless-render log lines while still requiring a live
  process and `koncet.db`. Real UI rendering is reviewed manually on NixOS/desktop.

Not yet checked in for this release branch:

- Canonical golden JSON fixture files. Determinism is enforced by the 100× golden harness,
  engine equality tests, sequence checks, and preset assertions; fixture files would make review
  diffs even more explicit.
- `proptest` suites. A loose L1 performance budget now runs in CI.
- Pixel-compared golden screenshots at 1024×720 and 1440×900 in both themes. The screenshot
  harness captures the changed screens for manual review instead.
- A full assistive-technology audit. The static offline guard, packaged runtime syscall window,
  distro matrix, and native Nix package check run in CI and release builds; UI and a11y review
  stay on NixOS/desktop.

These gaps are release gates, not optional polish, and are tracked in the phase-1 plan.

## 13. `v0.3.0` composition tests

The M1 layer adds a vertical test stack:

- **Domain:** strict M1 seed deserialization, invariant validation, unknown-field rejection.
- **Allocator:** 11 tests covering runtime activation/version, port uniqueness, memory
  capacity, database capacity, offline pieces, incomplete bindings, and point overspend.
- **Resolver:** golden A–D builds, determinism, one sample per second, ordered events, and an
  empty loadout.
- **Diagnosis:** evidence for build A, no occupied isolation socket for build B, inactive
  diagnosis for build D, deterministic output, repair rebinding, and unknown repairs.
- **Application session:** start, build B resolution, invalid loadout, diagnosis → repair →
  retry, recompose, reset, and binding replacement.
- **Bridge:** `puzzle_*` endpoints return a parseable canonical state and complete a loop.
- **Flutter:** model parsing, socket options, canvas drag/drop and snap compatibility, install,
  and offline tray behavior.
- **Linux integration:** `integration_test/puzzle_flow_test.dart` runs the full trap → diagnosis
  → repair → retry loop and writes screenshots `10-14` to `docs/assets/screenshots`.

Run the composition loop directly with:

```bash
just puzzle-e2e
```

The recipe uses a dedicated `XDG_DATA_HOME` and screenshot directory so it can run after the
deployment journey without a stale lock. Because the integration test overwrites the debug
bundle entrypoint with a test listener, run `flutter build linux --debug` before launching
`apps/desktop/build/linux/x64/debug/bundle/koncet` manually afterwards.

M1 has no SQLite tests because the session is in-memory; persistence tests become a release
gate when those tables land.

## 14. L1 authoring and scenario tests

The topology authoring and scenario slices add:

- **Editor:** nine Dart unit tests cover entity creation, untouched-field preservation,
  layout-only moves, request-port inheritance, duplicate connections, reference cleanup,
  zone protection, dirty tracking, load-balancer defaults, and blank documents.
- **Domain v2:** eight tests cover parse/validate, exactly one topology source, fault targets,
  run limits, health targets, layout-independent hashing, canonical stability, and external
  reference rejection.
- **Application:** catalog validation, scenario preparation, a full Zone Loss run with a
  stored `passed` verdict, and a broken fault target after editing.
- **Storage:** migration 4 round trips scenario columns through the run record and protects
  topologies that have history.
- **Bridge:** topology run detail exposes the objective report; history rows expose the
  scenario name and verdict.
- **Linux integration:** `integration_test/authoring_flow_test.dart` adds, renames, connects,
  saves, and runs a service; `integration_test/scenario_flow_test.dart` opens a briefing,
  starts a curated scenario, and reads the stored verdict.

Run them directly with:

```bash
just authoring-e2e
just scenario-e2e
```

Golden JSON fixtures, the performance harness, accessibility evidence, and the offline syscall
proof are still release gates rather than part of this slice.
