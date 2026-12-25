<div align="center">

<img src="apps/desktop/packaging/koncet.svg" alt="KONCET" width="88" height="88" />

# KONCET

**Kit for Operations, Network, Configuration, Environment & Testing**

A local-first systems simulator for Linux. Deployments, resources, and resilience decisions —
offline, deterministic, and observable.

[![Version](https://img.shields.io/badge/version-v0.4.0-00696E?style=flat-square)](CHANGELOG.md)
[![Platform](https://img.shields.io/badge/platform-Linux%20x86__64-00696E?style=flat-square)](docs/engineering/toolchain.md)
[![Licence](https://img.shields.io/badge/licence-GPL--3.0--or--later-8A5A00?style=flat-square)](LICENSE)
[![Runtime](https://img.shields.io/badge/runtime-offline-1B7F4B?style=flat-square)](docs/architecture/overview.md)

</div>

KONCET simulates the complete deployment lifecycle — source snapshot → build → image →
container → deployment → logs and monitoring — without operating Docker, Kubernetes, a real
reverse proxy, a real firewall, or any external service. Everything runs inside one desktop
application process, on a deterministic virtual clock.

`v0.4.0` is the **L1 topology foundation release**: compose a small infrastructure graph on a canvas,
save it, run it live, and diagnose injected failures. Three curated scenarios add briefings,
fault windows, and stored objective verdicts. The deployment workbench and the M1 composition
turn remain available as earlier lenses on the same deterministic core.

> **Project status: `v0.4.0` — L1 topology foundation.** The deterministic core,
> SQLite storage, Flutter↔Rust bridge, topology editor, curated scenarios, and Linux desktop
> loop are in place. L1 covers 3–5 services, one or two logical nodes/zones, request flow,
> firewall rules, cache, database latency, and five fault types.
>
> **This is a simulator, not a game.** Scenario objectives report `met / total`, never stars or
> currency. The M1 turn remains a tutorial and is still in memory; closing the app discards that
> turn. Topology runs are persisted at completion or stop.
>
> **Direction after `v0.4.0`:** L2 adds DNS, queue/worker, object storage, database replicas,
> observability, multi-zone scheduling, and cascade diagnosis. See the
> [PRD](docs/product/prd.md) and
> [ADR-0010](docs/architecture/adr/0010-infrastructure-simulation-scope.md).

| See | Do |
| --- | --- |
| [See it in action](#see-it-in-action) · [What you can do](#what-you-can-do) · [How it works](#how-it-works) | [Installation](#installation) · [Quick start](#quick-start) · [Build from source](#build-from-source) |

## Why KONCET

Deployment tooling is difficult to learn safely: mistakes can be expensive, environments are
hard to reproduce, and most tutorials assume a cloud account or a running daemon. KONCET makes
the full deployment loop observable, deterministic, and disposable.

- **Offline by design.** No network access at runtime, no accounts, no telemetry.
- **Deterministic.** A scenario, source snapshot, seed, and command trace reproduce the same
  event history.
- **Safe by construction.** Simulated builds and containers never execute user code or touch
  the host.
- **Small and complete.** One mature product loop instead of a shallow imitation of every
  DevOps tool.
- **Linux first.** Distributed as a desktop application from GitHub Releases.

## See it in action

### L1 topology authoring and scenarios

<p align="center">
  <img src="docs/assets/screenshots/21-topology-compose.png" alt="KONCET topology workspace in compose mode with a public zone, API replica, cache, database, and load balancer" width="100%" />
</p>
<p align="center"><em>Compose mode: add entities, connect dependencies, edit the inspector, then save before running.</em></p>

| Curated scenarios | Stored verdict |
| :---: | :---: |
| ![Home scenario catalog with briefing cards](docs/assets/screenshots/23-home-scenarios.png) <br><sub>Each scenario carries a briefing, a fault window, and required objectives.</sub> | ![A completed scenario with a passed verdict and per-objective evidence](docs/assets/screenshots/26-scenario-verdict.png) <br><sub>The run stores its scenario snapshot, seed, evidence, and objective verdict.</sub> |

### M1 composition

<p align="center">
  <img src="docs/assets/screenshots/10-puzzle-compose.png" alt="KONCET M1 composition canvas with app pieces, runtime and port sockets, memory bank, and shared database" width="100%" />
</p>
<p align="center"><em>The M1 composition canvas: drag app pieces, bind each need to a socket, and see the point cost before committing.</em></p>

| Resolve and measure | Read the evidence |
| :---: | :---: |
| ![KONCET M1 turn result with uptime, flow, points, and per-piece metrics](docs/assets/screenshots/11-puzzle-result.png) <br><sub>Three meters, 0–3 targets, and a deterministic sample of the whole turn.</sub> | ![KONCET M1 diagnosis with event, log, metric, and observation evidence](docs/assets/screenshots/12-puzzle-diagnosis.png) <br><sub>Diagnosis is evidence-first: event, log, metric, and per-piece observations.</sub> |
| ![KONCET M1 repair with an over-budget loadout and a blocking conflict](docs/assets/screenshots/13-puzzle-repair.png) <br><sub>Repairs are applied to the loadout; overspending is a visible, blockable decision.</sub> | ![KONCET M1 retry with two of three targets met](docs/assets/screenshots/14-puzzle-retry.png) <br><sub>Retry with isolation: uptime and flow recover, while the point target is the remaining trade-off.</sub> |

All screenshots come from the simulated app. No real Docker daemon, proxy, firewall,
network listener, or cloud account is involved.

### Deployment workbench

The v0.2.0 deployment loop remains available alongside the composition layer:

<p align="center">
  <img src="docs/assets/screenshots/04-live-server.png" alt="KONCET live deployment run workspace showing the release conveyor, simulated host stack, and resource monitor" width="100%" />
</p>
<p align="center"><em>One operations board for the whole simulated release: build stages, image, container, proxy, health, and resource samples.</em></p>

## What you can do

| Question | What KONCET gives you |
| --- | --- |
| **How do my services talk?** | Compose zones, nodes, services, and components, connect request and dependency edges, then run routing, firewall, cache TTL, and database latency on a virtual clock. |
| **What happens when a zone fails?** | Inject one of five fault types, watch health and traffic change, and read the primary reason and evidence from the run. |
| **Can I practise an incident?** | Start one of three curated scenarios (Zone Loss, Cache Flush Storm, Locked Down), follow the briefing, and review the stored per-objective verdict. |
| **Which app can I afford to lose?** | A weighted composition puzzle: every app has an importance weight, and an offline app still counts against weighted uptime. |
| **Why did uptime drop?** | Evidence-first diagnosis: event, log, metric, and observation clues, then a hypothesis and a repair. |
| **Is a shared database worth the risk?** | A shared database is cheap but creates correlated failure. A dedicated database isolates one app at a point cost. |
| **Can I reproduce it?** | A seed, an authored scenario or topology, and a deterministic engine. The same inputs produce the same event history and metrics. |
| **Can I practise safely?** | Everything is simulated; no Docker, network, or host state is touched. |
| **Where does my data live?** | Projects, topologies, scenarios, and completed runs are local SQLite; M1 puzzle state is in memory for now. No accounts, telemetry, or network calls. |
| **Can I still run a deployment?** | Yes. The v0.2.0 deployment workbench remains: source tree, scenario, build, container, proxy, firewall, logs, metrics. |

## Composition layer (M1)

The M1 turn is deliberately small: one authored scenario called `Shared Fate`, three app
pieces, and a deterministic 120-second resolution.

- **Turn loop:** Briefing → Compose → Validate → Resolve → Diagnose → Result → Repair/Retry.
- **Canvas:** free placement with snap to sockets. Each plug is a typed need; a socket is a
  compatible provider. The List view exposes the same bindings without a pointer.
- **Four conflicts:** runtime version, port allocation, memory capacity, and shared database
  capacity.
- **Shared fate:** a shared database couples every dependent app. A latency spike degrades all
  of them; a dedicated database isolates one app at a cost.
- **Points, not currency:** 80 points are available on this turn and reset next turn. A repair
  is an actual point decision, not a permanent balance.
- **Targets, not stars:** uptime, flow, and remaining points each have a target. M1 deliberately
  has no 3-of-3 solution.
- **Diagnosis:** the symptom is visible; the evidence is event, log, metric, and observation.
  The user chooses a hypothesis and then a repair. Wrong hypotheses are not punished.
- **Scope:** in-memory session, one curated turn, no campaign generator, multi-turn progression,
  or seed sharing yet. SQLite persistence is deferred until the playtest gate.

Read the decision record: [ADR-0009: turn-based composition layer](docs/architecture/adr/0009-puzzle-composition-layer.md).

## How it works

A run follows one deterministic loop:

1. **Author** a project with a virtual source tree and a versioned scenario.
2. **Start** a run. KONCET captures the source snapshot and scenario, resolves the seed, and records the run identity.
3. **Simulate** the release through build stages, an immutable image, container/process lifecycle,
   health checks, proxy/firewall probes, and metrics.
4. **Observe** the live board, timeline, logs, metrics, and details panels, then stop and reopen the
   run from history without re-running it.

The L1 topology loop uses the same deterministic core:

1. **Compose** zones, nodes, services, components, and request or dependency edges on the canvas.
2. **Save** with optimistic revision checks; validation and canonical hashing run before the run.
3. **Run** live with pause/resume/stop, inject one of five faults, and switch between canvas and
   list/table views.
4. **Diagnose** from events, logs, metrics, request traces, and the stored snapshot; curated
   scenarios add an objective verdict.

The composition layer (M1) uses the same deterministic core with a different loop:

1. **Brief** the turn: pieces, sockets, events, targets, and the point allowance are known.
2. **Compose** a loadout on the canvas or in the list view; validate runtime, port, memory, and
   database constraints as you go.
3. **Resolve** 120 simulated seconds on the existing 100 ms tick, including the announced
   traffic surge and database latency spike.
4. **Diagnose** the result from evidence, choose a repair, and **retry** with a modified loadout.

The engine is local Rust on a virtual clock. Flutter is the instrument panel. SQLite is the only
persistent store for the deployment workbench. M1 puzzle state lives in the application process
for now; canvas coordinates are presentation-only and never affect resolution. Neither loop
compiles or executes your files.

## Installation

KONCET ships as a self-contained Linux desktop application. The recommended path uses the
small user-local installer: no `sudo`, package repository, account, or daemon is involved.

| Artifact | Best for |
| --- | --- |
| `nix run github:rigid2dvoid/KONCET/<tag>` | NixOS, built from source against nixpkgs GTK |
| `KONCET-<version>-linux-x86_64.AppImage` | Recommended bundle for other distributions |
| `KONCET-<version>-linux-x86_64.tar.gz` | Systems where FUSE is unavailable or restricted |
| `install.sh` | One-command user-local install, desktop entry, and uninstall |

Download the latest assets from the project's GitHub Releases page. The examples below use
`v0.4.0`; substitute the version you downloaded.

### Requirements

- Linux **x86_64**, glibc **2.35 or newer**
- An X11 or Wayland session
- FUSE 2 for direct AppImage execution (otherwise use `--appimage-extract-and-run`)
- No GTK runtime packages: the AppImage and tar.gz bundle the GTK 3 stack; the Nix package
  takes GTK from nixpkgs. Host GL/EGL drivers, Wayland libraries, and the C++ runtime are
  provided by the distribution.
- No Docker, Kubernetes, cloud account, or network connection is required

### Option A — Installer (recommended)

Download the artifact, `install.sh`, and `SHA256SUMS`, then install into `~/.local`:

```bash
chmod +x install.sh
./install.sh KONCET-0.4.0-linux-x86_64.AppImage

# Launch by name from now on:
koncet
```

If the installer is in the same directory as exactly one KONCET artifact, it can find it:

```bash
./install.sh
```

The installer verifies the release checksum, installs the application under
`~/.local/lib/koncet`, creates `~/.local/bin/koncet`, adds the icon, and writes a desktop entry
so KONCET also appears in the application menu.

Useful options:

```bash
./install.sh --prefix "$HOME/.local"       # choose another installation prefix
./install.sh --no-desktop                  # skip the application-menu entry
./install.sh --uninstall                   # remove the app; keep local data
./install.sh --latest                      # download and install the latest public release
```

`--latest` is the only installer mode that uses the network. It reads the latest public GitHub
Release, downloads the AppImage and `SHA256SUMS`, verifies them, and then replaces the installed
application. The running KONCET application itself remains completely offline. If the repository
is still private or has no release yet, the installer stops with an actionable message.

### Option B — AppImage without the installer

```bash
# 1. Verify what you received.
sha256sum -c SHA256SUMS --ignore-missing

# 2. Make it executable and launch it.
chmod +x KONCET-0.4.0-linux-x86_64.AppImage
./KONCET-0.4.0-linux-x86_64.AppImage
```

If FUSE is unavailable on your system:

```bash
./KONCET-0.4.0-linux-x86_64.AppImage --appimage-extract-and-run
```

### Option C — `.tar.gz` fallback

```bash
# 1. Verify the archive.
sha256sum -c SHA256SUMS --ignore-missing

# 2. Extract and run from the bundle directory.
tar -xzf KONCET-0.4.0-linux-x86_64.tar.gz
./KONCET-0.4.0-linux-x86_64/koncet
```

Or install the extracted bundle with the same user-local installer:

```bash
./install.sh --bundle KONCET-0.4.0-linux-x86_64
koncet
```

### Option D — NixOS (native)

The repository is a flake. `packages.koncet` builds the application from source with the
pinned Flutter SDK and links GTK from the Nix store. It needs no FUSE, no AppImage, and no
`LD_LIBRARY_PATH`:

```bash
# Run directly from the tagged release.
nix run github:rigid2dvoid/KONCET/v0.4.0

# Or install into your profile, with desktop entry and icon.
nix profile install github:rigid2dvoid/KONCET/v0.4.0
```

On NixOS, `programs.appimage.enable = true` also lets the AppImage run through `appimage-run`
if you prefer the release bundle. The flake's `devShells.default` is the contributor shell and
is separate from `packages.koncet`.

### First launch and local data

The first launch creates the local database and opens **Home** with **Sandbox**, **Scenarios**,
and **Campaign** cards. **Library** holds projects and topologies; **History** lists topology and
deployment runs; curated scenarios start from a briefing and store their verdict with the run.
The **Shared Fate** card opens the M1 composition turn. Persistent data is written to the XDG
data directory; the M1 puzzle session is kept in memory for now and is not part of SQLite:

```text
${XDG_DATA_HOME:-$HOME/.local/share}/koncet
├── koncet.db          SQLite database (WAL mode)
└── backups/           verified online backups
```

The application never writes outside this directory, never sends telemetry, and never checks
for updates. A single instance owns the database writer; a stale lock after an abnormal exit is
handled by the recovery screen.

To reset all local data, close KONCET and remove that directory. **This permanently deletes
projects, scenarios, snapshots, runs, logs, metrics, settings, and backups.**

### Upgrading

Watch the repository with **Watch → Custom → Releases** to be notified when a new version is
published. Then either:

```bash
# From the installer directory
./install.sh --latest

# Or download the new artifact and install it explicitly
./install.sh KONCET-0.4.0-linux-x86_64.AppImage
```

The installer replaces the installed application while keeping local data. SQLite migrations
run automatically at startup; a verified pre-migration backup is created before a non-empty
database is migrated. An older application refuses a newer schema rather than downgrading it.

GitHub Releases is the only official distribution channel. There is no in-app auto-updater and
no background update check.

### Uninstalling

```bash
./install.sh --uninstall

# Optional: remove local application data (destructive)
rm -rf "${XDG_DATA_HOME:-$HOME/.local/share}/koncet"
```

The uninstaller removes the executable, desktop entry, and icon. Projects, runs, backups, and
settings are intentionally kept until you remove the data directory. If you installed an
AppImage or extracted bundle manually, remove that file/directory instead.

### Troubleshooting

| Symptom | Resolution |
| --- | --- |
| AppImage reports a FUSE error | Run it with `--appimage-extract-and-run`, or install FUSE 2 |
| Startup shows a lock error | Close every KONCET window. Only remove a stale lock from the recovery screen after confirming no other process is running |
| Window is too large for the desktop | Resize it once; KONCET persists window geometry and enforces a 1024×720 minimum |
| Puzzle state disappears after closing the app | Expected in M1: the current turn is in memory. Topology runs are persisted |
| Database cannot be opened | Use **Copy diagnostics** on the recovery screen and check the data directory permissions |

## Compose and run an L1 topology

1. Open **Home**, choose **Open sandbox**, and create a project.
2. In the project, open **Topologies** and choose **New topology** (starter or blank).
3. In the workspace, use the pencil button to enter editing mode. Add a service, drag it,
   connect entities, edit the inspector, then press **Save**.
4. Press **Run** to start the simulated topology, or open the bug menu to inject a failure.
   Evidence appears in the drawer and the inspector explains the primary reason.

The **Scenarios** section on Home lists curated v2 exercises. Open a briefing, choose
**Start in a new project**, and the run starts automatically. The finished run stores its
objective verdict in **Topology runs**.

## Try the M1 composition turn

1. Open **Home**, then **Open tutorial** under **Shared Fate**.
2. Start with the trap: install `R2` and the memory upgrade, then bind all three pieces to
   `db-shared`. Commit.
3. The result should be **0/3 targets**, with the shared database as the primary reason.
4. Choose **Shared database saturation**, then apply **Isolate auth on a dedicated database**.
5. Recompose: take the worker offline and remove the memory upgrade. Commit again.
6. The retry should reach **2/3 targets** — uptime 79.7%, flow 76.3%, 65/80 points.

The point is the trade-off, not a perfect score. M1 deliberately has no 3-of-3 build.

## Deployment workbench quick start

1. **Create a project** from the Static Web or HTTP Service template.
2. **Review the virtual source tree** and the generated Happy Path scenario.
3. **Start a run**, then switch to `8×` speed to watch the deterministic build progress.
4. Follow the **build pipeline**, image promotion, container start, health checks, and
   deployment status.
5. Explore **Server**, **Timeline**, **Logs**, **Metrics**, and **Details** while the run is active.
6. **Stop** the run, then reopen it from **Run history** to see the immutable snapshot and
   recorded command trace.

Everything is simulated. The `.koncet.local` endpoint and every port are virtual.

## What KONCET simulates

| Area | Simulated behaviour |
| --- | --- |
| Composition turn (M1) | Authored pieces, runtime/port/memory/database sockets, player bindings |
| Resource conflicts | Runtime version compatibility, one-piece ports, memory capacity, database fan-in |
| Points and targets | Per-turn allowance that resets; uptime, flow, and remaining-point targets |
| Diagnosis | Event, log, metric, and observation evidence; hypotheses; repairs |
| Shared database | Correlated failure across dependents; dedicated isolation at a point cost |
| Topology authoring | Canvas compose, connections, inspector editing, validation, optimistic revisions |
| Live topology run | Request flow, load balancer, firewall, cache, database latency, five fault types |
| Scenarios | v2 briefings, fault windows, objective verdicts, stored run evidence |
| Curated scenarios | Zone Loss, Cache Flush Storm, Locked Down |
| Project management | Projects, virtual source trees, templates, snapshots |
| Source code | Editing and validation only; nothing is compiled or executed |
| Build process | Staged, deterministic builds with logs and injected failures |
| Container image | Immutable local images with layers, tags, digests, and size |
| Container engine | Create, start, stop, restart, remove, resource settings, state transitions |
| Process manager | Supervised app process, restart policy, backoff, crash loops |
| Reverse proxy | Virtual host/path routes and deterministic connectivity checks |
| Firewall | Virtual allow/deny rules with observable consequences |
| Deployment status | Pending, deploying, healthy, degraded, failed, stopped |
| Logs and monitoring | Structured logs, event timeline, CPU/memory/network samples, health |

> The table describes what `v0.4.0` ships. The next stage adds DNS, database replicas,
> queues/workers, object storage, observability, firewall zones, and multi-zone scheduling; see
> the [PRD](docs/product/prd.md).

Hostnames use the reserved `.koncet.local` suffix and all ports are virtual.

## Stack

| Layer | Choice |
| --- | --- |
| Desktop UI | Flutter, Dart, Material 3 |
| Core engine and persistence | Rust |
| Composition rules | Rust domain and deterministic simulation modules |
| UI ↔ core boundary | In-process FFI via `flutter_rust_bridge` |
| Local database | SQLite (WAL mode) for the deployment workbench |
| M1 puzzle state | In-memory application session; SQLite persistence deferred |
| Target platform | Linux x86_64, glibc 2.35+ |
| Distribution | GitHub Releases: AppImage (primary) and `.tar.gz` |
| Licence | GPL-3.0-or-later |

The rationale and rejected alternatives are recorded in [Architecture decisions](docs/architecture/adr/README.md)
and [Stack selection](docs/architecture/stack.md). Verified toolchain versions are listed in
[Toolchain versions](docs/engineering/toolchain.md).

## Build from source

### Run from a checkout

After the one-time toolchain setup below (or `nix develop` on Nix), a fresh checkout runs with one command:

```bash
git clone <repository-url> KONCET
cd KONCET
./run.sh
```

`run.sh` checks the toolchain, fetches Dart dependencies, then launches the Linux app. It does
not require `just` or `flutter_rust_bridge_codegen` because the generated bridge is committed.

```bash
./run.sh --check      # verify Rust, Flutter, native headers, and GTK 3
./run.sh              # development launch
./run.sh --release    # build the release bundle and launch it
./run.sh --install    # build and install as ~/.local/bin/koncet
./run.sh --help
```

### Nix (reproducible dev shell)

On Nix, the flake provides the pinned toolchain and native libraries:

```bash
nix develop
./run.sh --check
```

The shell contains Rust 1.99.1, Flutter 3.50.1, GTK 3.24.52, and the maintainer tools. See
[Toolchain versions](docs/engineering/toolchain.md).

### Prerequisites

- Rust **1.85+** (1.99.1 verified)
- Flutter **3.50.x** stable with Dart **3.14**
- CMake, Ninja, Clang, `pkg-config`
- GTK 3, X11, and Xi development headers
- Python 3 for the SBOM generator and release tooling
- `curl` if packaging needs to download `appimagetool`
- `just` and `flutter_rust_bridge_codegen` **2.13.0** only for maintainer tasks and codegen

<details>
<summary><strong>Debian / Ubuntu</strong></summary>

```bash
sudo apt update
sudo apt install -y build-essential clang cmake ninja-build pkg-config \
  libgtk-3-dev libx11-dev libxi-dev python3 curl git
```

</details>

<details>
<summary><strong>Fedora</strong></summary>

```bash
sudo dnf install -y clang cmake ninja-build pkgconf-pkg-config \
  gtk3-devel libX11-devel libXi-devel python3 curl git
```

</details>

<details>
<summary><strong>Arch Linux</strong></summary>

```bash
sudo pacman -S --needed base-devel clang cmake ninja pkgconf \
  gtk3 libx11 libxi python curl git
```

</details>

### Install the toolchain

```bash
# Rust (if not already installed)
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
source "$HOME/.cargo/env"

# Flutter: install 3.50.x stable, then put it on PATH.
export PATH="$HOME/.local/share/flutter/bin:$PATH"
flutter --version
flutter config --enable-linux-desktop

# Maintainer tooling (optional for simply running the app)
cargo install just --locked
cargo install flutter_rust_bridge_codegen --version 2.13.0 --locked
```

### Regenerate the bridge

The generated bridge (`apps/desktop/lib/src/rust`, `crates/koncet-ffi/src/frb_generated.rs`)
is committed, so running KONCET never needs codegen. After changing the FFI surface:

```bash
just codegen
just codegen-check
```

### Build release artifacts

```bash
# Without just:
./scripts/build-release.sh
./scripts/package-linux.sh

# Or with the maintainer recipes:
just build-release
just package

ls -lh dist/
```

`package-linux.sh` downloads `appimagetool` on first use unless `APPIMAGETOOL` points to a
local binary. Release artifacts are built from a clean tagged commit on the documented Ubuntu
22.04 baseline. Pushing a `v*` tag runs `.github/workflows/release.yml`: `nix` builds and
verifies the native package, `release` runs the gates and builds the portable artifacts,
`distro-matrix` runs both artifacts in Ubuntu 22.04/24.04, Fedora, Arch, and Debian minimal
containers in parallel, and `publish` creates the GitHub Release only after the matrix passes.
`.github/workflows/portable-matrix.yml` runs the same matrix on pull requests.

## Development

```bash
just check            # format, clippy, Rust tests, Dart analyze/tests
just e2e              # Linux deployment end-to-end journey
just puzzle-e2e       # Linux M1 composition loop; writes screenshots to /tmp
just authoring-e2e    # Edit, save, and run a topology
just scenario-e2e     # Start a curated scenario and read its verdict
just codegen-check    # fail if generated bridge output is stale
just nix-check        # build packages.koncet and verify the native Nix package
just package          # portable release artifacts
just verify-artifacts # checksums, RUNPATH, ldd, permissions, smoke launch
```

After any `flutter test integration_test/...`, the debug bundle in
`apps/desktop/build/linux/x64/debug/bundle` points at a test listener. Rebuild before launching
it directly:

```bash
flutter build linux --debug --dart-define=KONCET_INITIAL_ROUTE=/puzzle
```

| Command | Purpose |
| --- | --- |
| `./run.sh` | Launch from a checkout without requiring `just` |
| `./run.sh --check` | Verify the source-run toolchain |
| `./run.sh --install` | Build and install as `~/.local/bin/koncet` |
| `just bootstrap` | Fetch Rust and Dart dependencies |
| `just fmt` | Format Rust and Dart sources |
| `just fmt-check` | Verify formatting without modifying files |
| `just clippy` | Run Clippy with warnings denied |
| `just rust-test` | Run the Rust workspace test suite |
| `just dart-analyze` | Analyze the Flutter app and design system |
| `just dart-test` | Run Dart unit/controller/theme tests |
| `just e2e` | Run the Linux desktop deployment integration journey |
| `just puzzle-e2e` | Run the M1 composition loop and capture its screenshots |
| `just authoring-e2e` | Edit, save, and run a topology |
| `just scenario-e2e` | Start a curated scenario and read its objective verdict |
| `just screenshots` | Seed demo runs and regenerate the README showcase at 1440×900 |
| `just golden` | Repeat each curated scenario 100 times and require identical results |
| `just performance` | Run the L1 performance budget test |
| `just offline-check` | Static network-API scan, plus a runtime window when a bundle is set |
| `just audit` | Audit Rust dependency licences, bans, and sources |
| `just nix-package` | Build the native Nix package (`packages.koncet`) |
| `just nix-check` | Build and verify the native Nix package |
| `just run` | Launch the app in development mode |
| `just version-check` | Verify all manifests agree on `VERSION` |

## Repository layout

```text
KONCET/
├── apps/desktop/          Flutter Linux desktop application
│   ├── lib/               presentation, routing, Riverpod state
│   ├── integration_test/  Linux end-to-end journey
│   ├── linux/             native runner + Rust cdylib build
│   └── packaging/         AppImage/desktop/icon assets
├── crates/                Rust workspace
│   ├── koncet-domain/     Pure domain model, state machines, puzzle types
│   ├── koncet-sim/        Deterministic engine, turn allocator/resolver/diagnosis
│   ├── koncet-storage/    SQLite migrations and repositories
│   ├── koncet-app/        Use cases, orchestration, puzzle session, fan-out
│   └── koncet-ffi/        flutter_rust_bridge API surface
├── packages/koncet_ui/    Shared Material 3 design system
├── .github/workflows/     Linux CI, pull-request portable matrix, tagged release automation
├── docs/                  Product, architecture, design, engineering, project
├── scripts/               Version, codegen, packaging, and SBOM tooling
├── run.sh                One-command source launcher
├── install.sh            User-local installer and uninstaller
├── VERSION               Single product version
├── justfile              Developer and release recipes
├── flutter_rust_bridge.yaml
├── CHANGELOG.md
├── CONTRIBUTING.md
├── LICENSE
└── SECURITY.md
```

This is a monorepo with **one product version**. The repository is the only release unit; there
are no independently published packages.

## Documentation

Start at the [documentation index](docs/README.md).

| Audience | Start here |
| --- | --- |
| Product and scope | [PRD](docs/product/prd.md) · [Use cases](docs/product/use-cases.md) · [Roadmap](docs/product/roadmap.md) |
| Engineering | [Architecture](docs/architecture/overview.md) · [Simulation engine](docs/architecture/simulation-engine.md) · [Data model](docs/architecture/data-model.md) |
| Topology and scenarios | [Topology schema](docs/reference/topology-schema.md) · [Scenario schema v2](docs/reference/scenario-schema.md) · [ADR-0010](docs/architecture/adr/0010-infrastructure-simulation-scope.md) |
| Composition (M1, historical) | [ADR-0009](docs/architecture/adr/0009-puzzle-composition-layer.md) · [Puzzle schema (archived)](docs/reference/puzzle-schema.md) · [Glossary](docs/reference/glossary.md) |
| Design | [Design system](docs/design/design-system.md) · [Screens and flows](docs/design/screens-and-flows.md) |
| Delivery | [Monorepo](docs/engineering/monorepo.md) · [Workflow](docs/engineering/development-workflow.md) · [Release](docs/engineering/release-and-distribution.md) |
| Toolchain | [Verified toolchain versions](docs/engineering/toolchain.md) |
| Implementation | [Roadmap](docs/product/roadmap.md) · [Phase 1 plan (historical)](docs/project/phase-1-plan.md) |

## Simulation boundary

KONCET is inspired by real deployment concepts but is not an emulator of a specific product.
It does not:

- execute source code or run real build tools;
- create namespaces, cgroups, virtual machines, or OS-level containers;
- bind ports, modify `nftables`/`iptables`, or configure a host proxy;
- call GitHub, container registries, cloud APIs, or any network endpoint;
- read or write files outside its own application data directory;
- send telemetry or check for updates.

The UI labels simulated environments explicitly. Product wording must always distinguish
KONCET's models from real infrastructure.

## Security and contributing

- Security policy and private reporting: [SECURITY.md](SECURITY.md)
- Contribution workflow, commit conventions, and review expectations: [CONTRIBUTING.md](CONTRIBUTING.md)
- Every change must keep documentation, tests, migrations, and generated bindings in sync.

## Licence

Copyright © 2026 KONCET contributors.

Licensed under the [GNU General Public License v3.0 or later](LICENSE). If you distribute a
modified binary, you must make the corresponding source available under the same licence.
