# Glossary

> **Status:** Baseline · **Last updated:** 2026-12-03

Terms are listed as used in product copy, documentation, and code. Code identifiers should use
the English term; UI copy may phrase it naturally but must not imply a real effect.

| Term | Definition |
| --- | --- |
| **Active run** | The single run currently accepting simulation commands. Only one is allowed in `v0.1`. |
| **App process** | The simulated process supervised inside a simulated container. It never executes. |
| **Build stage** | One of Validate, Prepare, Build, Package. Fixed order, deterministic duration. |
| **Command trace** | Ordered record of user commands with simulated timestamps, used for reproducibility. |
| **Container engine (simulated)** | Model that creates and manages simulated containers from simulated images. Not Docker/Podman. |
| **Deployment** | The simulated service exposed by a run, with derived status/health and an endpoint. |
| **Determinism** | Same engine version + inputs + command trace ⇒ byte-equivalent observable output. |
| **Digest** | Simulated content-addressed SHA-256 identifier for an image manifest. Not a registry digest. |
| **Engine version** | Version of the simulation semantics, recorded on each run. Equals the product version in `v0.1`. |
| **Event** | Immutable, ordered domain fact persisted before UI publication. |
| **Firewall (simulated)** | Ordered policy rules evaluated for simulated traffic. Does not touch host firewall. |
| **Golden run** | Test fixture comparing canonical simulator output for fixed inputs. |
| **Image (simulated)** | Immutable local artifact with layers, tag, digest, and size; not an OCI image. |
| **Preset** | Built-in scenario used as a starting point (Happy Path, Build Failure, Blocked Port, Crash Loop). |
| **Primary reason** | Stable code + human explanation for a non-healthy deployment status. |
| **Project** | Authoring unit owning virtual source files, scenarios, and run history. |
| **Proxy (simulated)** | Virtual host/path route to a service port; performs simulated connectivity probes. |
| **Run** | One deterministic simulation session bound to snapshots, seed, versions, and command trace. |
| **Scenario** | Versioned JSON configuration for build, service, networking, faults, and limits. |
| **Simulation time** | Virtual elapsed time in milliseconds; advanced by fixed 100 ms ticks. |
| **Source snapshot** | Immutable copy of the virtual source tree captured at run start. |
| **Source tree** | Virtual files stored in SQLite; never mapped to host files or executed. |
| **Virtual time** | See simulation time. |
| **Xvfb** | Virtual framebuffer used to run Linux UI tests headlessly. |
| **`.koncet.local`** | Reserved simulated hostname suffix; not resolved on the network. |
| **App piece** | A composable application in the M1 layer, with an importance weight and typed needs. |
| **Composition canvas** | Free-form placement surface where pieces and sockets are connected. Coordinates are presentation-only. |
| **Composition layer (M1)** | The turn-based systems-composition mode added in `v0.3.0`. A simulator lens, not a game economy. |
| **Dedicated database** | A database socket that isolates one piece from shared-database failure, at a point cost. |
| **Diagnosis** | Evidence-based step after resolution: symptom, clues, hypothesis, and repair. |
| **Evidence** | Event, log, metric, or observation shown during diagnosis. |
| **Flow** | Weighted share of demand served during a turn, in basis points. |
| **Hypothesis** | A candidate cause selected during diagnosis. Wrong choices are not punished. |
| **Loadout** | The player's installs and need-to-socket bindings for a turn. |
| **Need (plug)** | A typed requirement declared by a piece: runtime, port, memory, or database. |
| **Point allowance** | The points available on one turn. It resets each turn and is never a balance or currency. |
| **Repair** | A paid action applied to a copy of the loadout before retrying. |
| **Shared database** | A database socket shared by multiple pieces; it creates correlated failure and cascading degradation. |
| **Shared fate** | The condition where several pieces depend on one shared resource and fail together. |
| **Socket** | An infrastructure provider for a need: runtime version, port, memory capacity, or database capacity. |
| **Target** | One of the three M1 outcomes: uptime, flow, or remaining points. A turn reports 0–3 targets, not stars. |
| **Turn** | One compose → resolve → diagnose → result cycle in the composition layer. |
| **Uptime** | Weighted availability across pieces during a turn, in basis points. Offline pieces count as zero. |
