# Use Cases and User Journeys

> **Status:** Baseline v2 — infrastructure simulation · **Applies to:** L1–L3  
> **Date:** 2026-12-12  
> **Related:** [PRD](prd.md) · [Screens and flows](../design/screens-and-flows.md) · [Topology schema](../reference/topology-schema.md) · [Scenario schema v2](../reference/scenario-schema.md)

This document describes the behaviours KONCET must support from the user's point of view. Each use case has observable acceptance criteria. UI layout is specified in [Screens and flows](../design/screens-and-flows.md); internal rules are in the [Simulation engine](../architecture/simulation-engine.md).

## Actor

**Operator** — a single local user. There are no roles, accounts, or privileged users.

## Coverage map

| Journey | Requirements |
| --- | --- |
| UC-01 | FR-LIB-01..06, FR-TOP-01..06, FR-CMP-01..04, FR-RUN-01..08, FR-OBS-01..05 |
| UC-02 | FR-TOP-01..12, FR-RUN-03..09, FR-OBS-01..06, FR-HIS-01..03 |
| UC-03 | FR-OBS-01..08, FR-CMP-05..11, FR-RUN-04 |
| UC-04 | FR-SCN-01..08 |
| UC-05 | FR-TOP-03, FR-TOP-11, FR-SCN-07, FR-DAT-05 |
| UC-06 | FR-TOP-04, FR-LIB-07 |
| UC-07 | FR-HIS-01..06, FR-OBS-07 |
| UC-08 | FR-DAT-01..07, FR-SYS-01..06 |

## v2 journeys


### UC-01 — First topology (learner)

**Actor:** Learner.  
**Goal:** Build and run a small system, then understand one failure.  
**Preconditions:** App installed; no project required.

**Main flow**

1. Home offers Sandbox, Scenarios, and Campaign; the learner opens the tour or the first scenario.
2. The tour explains zones, services, and request flow in place.
3. The learner picks the **Web + DB** template.
4. The canvas shows a public zone, a private zone, a load balancer, two API replicas, and a database.
5. The learner presses **Run**; the request flow animates and the service becomes healthy.
6. A fault is injected by the scenario or by the tour.
7. The learner opens the inspector, follows the evidence, and identifies the cause.
8. The learner repairs the topology and re-runs.

**Postconditions:** A completed run is stored in History; the learner can explain the cause.  
**Acceptance:** No external instructions; keyboard path works; evidence is sufficient without guessing.

### UC-02 — Practitioner sandbox

**Actor:** Practitioner.  
**Goal:** Test a design or a failure hypothesis quickly.  
**Preconditions:** At least one topology or import.

**Main flow**

1. Open Sandbox from Home or Library.
2. Import a YAML/JSON topology, generate one from a seed, or start from a template.
3. Validate; fix field/node-linked errors.
4. Run at 4× or 8×, pause, and intervene: scale, drain a node, change a DNS record, expire a certificate.
5. Inspect request traces, metrics, and logs in the drawer.
6. Diagnose the cascade, repair, and compare with the previous run.

**Postconditions:** The run and interventions are recorded; the topology can be exported.  
**Acceptance:** Import/export round-trips; interventions are deterministic; comparison shows inputs and outcomes.

### UC-03 — Diagnose a cascade

**Actor:** Learner or practitioner.  
**Goal:** Separate root cause from symptoms across DNS, LB, cache, database, and queue.  
**Preconditions:** A running or historical scenario with an injected cascade.

**Main flow**

1. A zone or node failure occurs.
2. The topology shows degraded and failed nodes; the drawer raises an alert.
3. The user opens **Diagnose**; the root cause is emphasised and downstream symptoms are muted.
4. The evidence panel lists the first event, request traces, pool saturation, and queue backlog.
5. The user chooses a hypothesis (scenario mode) or reads the diagnosis (sandbox mode).
6. The user repairs the design and re-runs or continues.

**Postconditions:** Diagnosis is stored with evidence links; the repaired run reaches healthy.  
**Acceptance:** At least three components are involved; the root cause is identifiable from evidence; unrelated components are unchanged.

### UC-04 — Campaign progression

**Actor:** Learner.  
**Goal:** Progress through concepts without grinding.  
**Preconditions:** Campaign available.

**Main flow**

1. Open Campaign from Home.
2. A chapter lists scenarios with concepts and targets.
3. Complete a scenario by meeting required objectives.
4. Review targets met, evidence, and the next scenario.
5. Replay any completed scenario at any time.

**Postconditions:** Chapter progress is recorded; no currency or unlock tree exists.  
**Acceptance:** Completion is deterministic; optional objectives do not block; replay works.

### UC-05 — Import and export

**Actor:** Practitioner or instructor.  
**Goal:** Move a topology or scenario between projects or people.  
**Preconditions:** A valid document.

**Main flow**

1. Choose **Import** in Library.
2. Select YAML or JSON; the app validates against the schema.
3. Errors link to the field or node; the Library is unchanged until validation succeeds.
4. On success, the topology or scenario appears in Library.
5. Export writes canonical JSON (or YAML) with the schema version.

**Postconditions:** No partial item on failure; round-trip preserves semantics and hash.  
**Acceptance:** Unknown fields are handled per mode; layout is optional; no external references.

### UC-06 — Generate a topology

**Actor:** Practitioner.  
**Goal:** Produce a valid large topology without manual placement.  
**Preconditions:** L3 generator available.

**Main flow**

1. Choose **Generate** in Library or Sandbox.
2. Set seed, service count, zone count, and required components.
3. Preview the generated topology and validation result.
4. Accept, edit on the canvas, or regenerate with the same seed.

**Postconditions:** The topology is stored and runnable; the same seed and constraints produce the same topology.  
**Acceptance:** Generated documents pass the same validation as manual ones; limits are enforced.

### UC-07 — Compare runs

**Actor:** Practitioner.  
**Goal:** Understand what changed between two runs.  
**Preconditions:** At least two runs.

**Main flow**

1. Open History and select two runs.
2. Compare inputs (topology hash, scenario, seed), interventions, objectives, and final health.
3. Inspect differences in request traces and metrics.
4. Export a report if needed.

**Postconditions:** The comparison is read-only; no run is mutated.  
**Acceptance:** Differences are attributable to inputs or interventions; missing data is explained.

### UC-08 — Backup and restore

**Actor:** Any user.  
**Goal:** Protect local data and recover from a mistake.  
**Preconditions:** Settings → Storage.

**Main flow**

1. Create a backup; the app checkpoints WAL and copies the database safely.
2. Restore from a backup; the app validates the schema and runs migrations if needed.
3. If recovery is needed after a crash, the recovery screen offers the latest backup and diagnostics.

**Postconditions:** Data is consistent; migrations are transactional.  
**Acceptance:** A restored database opens with the same projects, runs, and evidence; no silent data loss.
## Historical workbench journeys (v0.1.0–v0.3.0)

> The journeys below describe the single-service deployment workbench and the M1 composition turn. They are retained for migration and implementation detail. Where they conflict with the v2 journeys above, the v2 journeys win. The M1 journey is now an introductory tutorial scenario.

### UC-01 — First project and baseline deployment

**Goal:** Go from an empty application to a healthy simulated deployment.  
**Preconditions:** KONCET is installed and the database is empty or contains no active run.  
**Scenario:** `Happy Path`, template `Static Web`.

#### Main flow

```mermaid
sequenceDiagram
    actor U as Operator
    participant UI as Flutter UI
    participant Core as Rust application core
    participant Sim as Simulation engine
    U->>UI: Create project from Static Web template
    UI->>Core: createProject(template)
    Core->>Core: Insert project + source files + Happy Path scenario
    UI->>U: Open project overview
    U->>UI: Review source and scenario
    U->>UI: Start run
    UI->>Core: startRun(projectId, scenarioId, seed)
    Core->>Core: Capture source and scenario snapshots
    Core->>Sim: Start deterministic session
    Sim-->>Core: Build, image, deployment events + logs + metrics
    Core-->>UI: Session updates
    UI->>U: Show build stages, image, healthy deployment, logs, charts
    U->>UI: Stop run
    UI->>Core: stopRun()
    Core->>Sim: Graceful stop and flush
    Core->>Core: Finalise summary and result
    UI->>U: Show completed run summary
```

#### Acceptance criteria

1. Creating the project takes no more than one dialog/wizard and produces valid source,
   one baseline scenario, and no run.
2. The source view shows the template files; the scenario view shows the Happy Path preset.
3. Starting a run captures an immutable snapshot; editing source afterwards is possible
   but does not change the active run.
4. Stages progress Validate → Prepare → Build → Package and log their transitions.
5. On build success, exactly one image and one deployment are created.
6. The container reaches `RUNNING`; the process manager reports a live process; the proxy
   route and firewall rule permit the simulated health check.
7. The deployment becomes `HEALTHY` and the UI shows its endpoint
   `http://app.koncet.local`.
8. CPU, memory, network, and health metrics appear in the Metrics tab.
9. Stopping the run moves the container through a graceful stop and finalises the run.
10. The completed run appears in history and reopens after an app restart with the same
    result, image digest, logs, and final statuses.

**Postcondition:** One completed run is stored; project source remains editable.

### UC-02 — Diagnose and fix a failed build

**Goal:** Understand a build failure and make the next run succeed.  
**Precondition:** No active run.

1. The operator duplicates the `Build Failure` preset or edits a scenario to inject a
   failure in the `Build` stage with message `Compiler exploded`.
2. Starting the run shows stage `Build` become `failed`; later stages remain `skipped`.
3. The image and deployment are absent; the run result is `build_failed`.
4. The Logs tab is filtered to the failing stage, with the injected message and the source
   file context.
5. The operator disables the fault injection, returns to the scenario, and starts a new run.
6. The new run builds, deploys, and reaches `HEALTHY`.

**Acceptance criteria**

- The failure event points to the scenario field that caused it.
- No partial image is visible as deployable.
- The failed run remains in history with its original configuration.
- The second run uses a new source/scenario snapshot and is independently reproducible.

### UC-03 — Repair blocked connectivity

**Goal:** Learn how a firewall rule changes end-to-end health.  
**Precondition:** A baseline scenario exists and no run is active.

1. The operator duplicates the baseline scenario, opens its Networking section, and removes
   the inbound allow rule from source `proxy` to the service port.
2. Starting the run results in:
   - container health checks passing (the app itself is running);
   - proxy connectivity checks failing with `connection_denied`;
   - a firewall event and proxy error log;
   - deployment status `DEGRADED` with reason `firewall_denied`.
3. On the Network tab, the route is visually marked unreachable and the missing rule is
   linked to the scenario editor. A connectivity check confirms the failure.
4. The operator restores the allow rule in the scenario and starts a **new run**, which
   reaches `HEALTHY`. The first run remains `DEGRADED` in history.
5. Scenario edits never mutate an active or historical run.

**Acceptance criteria**

- Firewall evaluation is deterministic and shown in logs.
- A blocked route never produces fake success.
- The UI distinguishes container health from deployment health.
- Hostnames and ports are visibly marked as simulated.

### UC-04 — Observe a crash loop

**Goal:** Understand restart policy and exhaustion.  
**Precondition:** The `Crash Loop` scenario is configured and no run is active.

1. The operator starts the `Crash Loop` preset with `on-failure` restart policy,
   maximum three restarts, and a crash fault.
2. The process exits; the supervisor schedules a restart with deterministic backoff.
3. Each restart increments the restart count and emits process/container events and logs.
4. After the third retry, the supervisor stops; the container becomes `FAILED`; the
   deployment becomes `FAILED` with reason `restart_exhausted`.
5. The Metrics tab shows restart count and health status over time.

**Acceptance criteria**

- Restart intervals are deterministic and visible.
- Logs identify the exit reason and retry count.
- A manual restart after exhaustion is possible and recorded as a user command.
- A separate scenario with restart policy `always` continues retrying until stopped, while
  still surfacing repeated failure. The active run's policy is never changed mid-run.

### UC-05 — Review historical run

**Goal:** Inspect a previous run without re-running the simulation.  
**Precondition:** At least one completed run exists.

1. The operator opens Run History, filters by project and result, and opens a run.
2. The detail view shows summary, final build/image, deployment/container snapshot,
   timeline, logs, and charts.
3. All controls that mutate a run are absent or disabled; the view is read-only.
4. The operator copies the seed and scenario values to understand reproducibility.
5. The operator may delete the run after confirmation; related events, logs, and metrics
   are removed with it.

**Acceptance criteria**

- History opens without starting the engine.
- Values match the information observed live.
- Empty/loading/error states are present.
- Unknown event types from older versions render as a generic timeline item rather than
  crashing.

### UC-06 — Manage local data safely

**Goal:** Keep ownership and control of local data.

1. Settings shows database path, disk usage, schema version, and last backup.
2. The operator triggers Backup; a timestamped copy is written under the app data
   `backups/` directory and verified.
3. Before any schema migration, the app creates and verifies a backup automatically.
4. If the app is opened twice, the second instance is refused or focuses the existing one;
   it never opens a concurrent writer.
5. Quitting with an active run requires an explicit choice; on abnormal termination the
   next start marks the run `cancelled` with `app_terminated`.

**Acceptance criteria**

- No file outside the documented application directories is created or modified.
- Backup and restore/rollback instructions are available in the UI or documentation.
- No network access occurs during any use case.

### UC-07 — Compose, diagnose, and retry an M1 turn

**Goal:** Practise resource allocation and correlated-failure diagnosis in a deterministic
turn.
**Precondition:** The app is open; the **Puzzle** entry is available.

1. The operator opens `Shared Fate` and reads the briefing: pieces, sockets, events, targets,
   and the 80-point allowance.
2. The operator composes the trap: install R2 and the memory upgrade, then bind all three
   pieces to the shared database.
3. Commit resolves 120 seconds. The result shows 0/3 targets and a database-latency primary
   reason.
4. The operator inspects the evidence, selects **Shared database saturation**, and applies the
   isolation repair.
5. The operator recomposes: worker offline, memory upgrade removed, auth on the dedicated
   database.
6. Commit resolves again to 2/3 targets (uptime 79.7%, flow 76.3%, 65/80 points).
7. The operator may recompose or restart the turn; M1 does not persist the session across app
   restarts.

**Acceptance criteria**

- The four conflicts are visible and block commit when they are blocking errors.
- An offline piece is a valid choice and still counts in weighted uptime/flow.
- Points are described as a per-turn allowance that resets, not as currency.
- The evidence is sufficient to identify the shared database without guessing.
- The canvas and list view produce the same bindings and validation.
- The result reports 0–3 targets and no star rating.
- Closing the app discards the current turn; this limitation is visible in the product docs.

### Coverage map (historical v0.1–v0.3)

| Journey | Requirements |
| --- | --- |
| UC-01 | FR-PROJ, FR-SRC, FR-SCN, FR-RUN, FR-BLD, FR-CNT, FR-DEP, FR-OBS |
| UC-02 | FR-BLD-01..06, FR-OBS-01..03, FR-RUN-03..04 |
| UC-03 | FR-NET-01..06, FR-DEP-02 |
| UC-04 | FR-CNT-02..05, FR-OBS-04..05 |
| UC-05 | FR-HIS-01..02, FR-OBS-06 |
| UC-06 | FR-SYS-02..07, FR-RUN-06 |
| UC-07 | M1 C-01..C-10 (historical PRD v0.3.0 §15) |
