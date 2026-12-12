# Screens and User Flows

> **Status:** Baseline v2 — infrastructure-simulator direction · **Applies to:** L1–L3 · **Date:** 2026-12-12  
> **Supersedes:** the `v0.1.0`–`v0.3.0` top-level navigation (Projects/Puzzle/Run history/Settings).  
> **Related:** [Design system](design-system.md) · [PRD](../product/prd.md) · [Use cases](../product/use-cases.md)

## 1. Information architecture

```mermaid
flowchart LR
    Home["Home"] --> Sandbox["Sandbox"]
    Home --> Scenarios["Scenarios"]
    Home --> Campaign["Campaign"]
    Home --> Library["Library"]
    Home --> History["History"]
    Library --> Projects["Projects"]
    Library --> Topologies["Topologies"]
    Library --> ScenarioLib["Scenarios"]
    Library --> Templates["Templates"]
    Sandbox --> Workspace["Workspace"]
    Scenarios --> Workspace
    Campaign --> Workspace
    Library --> Workspace
    Workspace --> Design["Design"]
    Workspace --> Run["Run"]
    Workspace --> Diagnose["Diagnose"]
    TopBar["Top bar"] --> Library
    TopBar --> History
    TopBar --> Help["Help"]
    TopBar --> Settings["Settings"]
```

**Top-level areas:** Home, Library, History, Help, Settings.  
**Workspace phases:** Design, Run, Diagnose.  
**Product modes:** Sandbox, Scenarios, Campaign — all enter the same workspace.

There is no navigation rail and no permanent left panel. The workspace belongs to the canvas.

## 2. Global shell

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│ KONCET   Library   History                    ● Session   SIMULATED   ?   ⚙  │
├──────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  Content                                                                     │
│                                                                              │
└──────────────────────────────────────────────────────────────────────────────┘
```

Rules:

- **Top bar height 56 px.** Wordmark returns to Home. Library and History are always visible.
- **Active session chip** appears only when a run exists; it opens the workspace or explains why another project cannot start.
- **SIMULATED chip** is small, persistent, and never dominant.
- **Help (`?`)** and **Settings (`⚙`)** live at the far right. No account or update area exists.
- **No rail.** No permanent left panel. The left edge of the workspace is canvas.
- **Command palette** (`Ctrl/Cmd+K`) is optional for power users; it never replaces visible navigation.
- **Focus mode** (`F`) hides global chrome; `Esc` restores it.

### 2.1 Workspace header

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│ ← Home  Payments API / Production topology      ● Session  Saved  ?   ⚙      │
├──────────────────────────────────────────────────────────────────────────────┤
│ Design   Run   Diagnose                                          [ Run ]     │
├──────────────────────────────────────────────────────────────────────────────┤
│ Canvas                                                                       │
└──────────────────────────────────────────────────────────────────────────────┘
```

- Back returns to the previous global area (Home or Library), not to a hidden stack.
- Breadcrumb identifies project / topology / phase.
- Save state (`Saved`, `Saving…`, `Unsaved`) is visible but quiet.
- The active-session chip remains in the header while a run is live.
- Only one primary action is visible per phase.

## 3. Home

**Purpose:** orient, resume, or start.  
**Entry:** app launch or wordmark.

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│  Start a simulation                                                          │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐                       │
│  │ Sandbox      │  │ Scenarios    │  │ Campaign     │                       │
│  │ free build   │  │ curated      │  │ progression  │                       │
│  └──────────────┘  └──────────────┘  └──────────────┘                       │
│                                                                              │
│  Continue                                                                    │
│  ┌────────────────────────────────────────────────────────────────────────┐  │
│  │ Payments API · Production topology · Running 02:14                     │  │
│  └────────────────────────────────────────────────────────────────────────┘  │
│                                                                              │
│  Recent                                                                      │
│  ...                                                                         │
└──────────────────────────────────────────────────────────────────────────────┘
```

- **Continue** shows the active run, or the last opened project if none is active.
- **Three mode cards** are the only primary choices. Each explains itself in one line.
- **Recent** lists up to eight projects or runs with a clear type label.
- **Learner path:** a small “New here?” link opens the guided tour and the first scenario.
- **Practitioner path:** “Import” and “Generate” appear inside Sandbox, not on Home.
- Empty state: one sentence about the simulator, three mode cards, and a “Take the tour” link.

## 4. Library

**Purpose:** one place for everything that can be opened.  
**Route:** top-bar Library.

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│ Library                                        [ Import ]  [ New ▾ ]         │
│ All · Projects · Topologies · Scenarios · Templates        Search…           │
├──────────────────────────────────────────────────────────────────────────────┤
│ Name                    Type        Services  Updated        Last result     │
│ Payments API            Project     12        today          Healthy         │
│ Queue + worker          Template    5         —              —               │
│ DNS failure drill       Scenario    8         —              —               │
└──────────────────────────────────────────────────────────────────────────────┘
```

- **One list, filtered by type.** No separate “Projects” menu.
- Columns: name, type, service count, updated, last result, tags.
- Actions: open, duplicate, export, delete. Destructive actions state what is removed.
- **New** offers: blank topology, template, import YAML/JSON, generate from seed.
- Import errors link to the offending field or node and never leave a half-created item.
- Empty state per filter; search no-results keeps the query and offers reset.

## 5. Workspace

**Purpose:** design, run, and diagnose one topology.  
**Entry:** Sandbox, Scenario, Campaign, or Library.

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│ ← Home  Payments API / Production topology      ● Session  Saved  ?   ⚙      │
├──────────────────────────────────────────────────────────────────────────────┤
│ Design   Run   Diagnose                                          [ Run ]     │
│ ┌──────────────────────────────────────────────────────┬────────────────────┐ │
│ │                                                      │ Inspector          │ │
│ │                  CANVAS — full width                 │ (open by default)  │ │
│ │                                                      │                    │ │
│ └──────────────────────────────────────────────────────┴────────────────────┘ │
│ [Canvas | List]                                        [Minimap] [Zoom 100%]  │
└──────────────────────────────────────────────────────────────────────────────┘
```

- **Design:** compose and validate. Primary action: **Run**.
- **Run:** live virtual clock, interventions, drawer with events/logs/metrics/requests.
- **Diagnose:** failure highlights, evidence, cascade, repair. Primary action: **Repair** or **Re-run**.
- **Canvas/List toggle** is always available and preserves selection.
- **Inspector** is open by default; it can be collapsed to the right.
- **Focus mode** hides the header, inspector, and drawer; only the canvas, minimap, and zoom remain.
- Switching phase never discards the run or the draft; a live run keeps running unless stopped.

## 6. Canvas system

### 6.1 Surface

- **Dot grid:** 24 px base spacing, dot radius 1.2 px, `outlineVariant` at ~30% opacity.
- Grid spacing adapts between 16 and 32 px with zoom; dots fade at extreme zoom.
- **Cursor glow:** radial gradient, ~140 px radius, accent colour at ~8% opacity; fade in/out ~150 ms.
- Glow appears only while the pointer is over the canvas; it is disabled when reduced motion is on.
- The canvas background is one static painter layer; the glow is a separate layer; nodes repaint independently.

### 6.2 Nodes and edges

| Element | Treatment |
| --- | --- |
| Service node | Card with name, runtime badge, replica count, health ring, status icon + label |
| Component node | Typed icon, name, capacity/utilization, health ring |
| Zone | Soft container with label and capacity; collapsible |
| Node (host) | Container inside a zone with capacity and failure state |
| Request edge | Directed, solid; animated dots only when live and motion is allowed |
| Dependency edge | Directed, dashed; label on selection or hover |
| Network policy | Blocked style with a clear deny marker; never colour-only |
| Invalid edge | Danger ring plus a validation badge; links to the inspector error list |

### 6.3 Navigation and scale

- Wheel/trackpad zoom, space+drag pan, `+`/`-` zoom, `0` fit to screen.
- Minimap floats at the bottom-right; it can be hidden.
- Zoom percentage is always readable.
- **Grouping:** zones contain nodes; services can be grouped by tier or tag.
- **Level of detail:** low zoom shows zone/group summaries; medium shows name + health; high shows ports, replicas, and key metrics.
- **Search** (`Ctrl/Cmd+F` on canvas) dims non-matches and lists results.
- **Focus mode** (`F`) hides chrome; `Esc` exits.
- Collapsing a zone never hides an unhealthy child without an aggregate warning.

### 6.4 Selection and editing

- Click selects; `Shift` extends; marquee selects; `Esc` clears.
- Context menu for duplicate, delete, connect, inspect, and run-from-here.
- Keyboard: `Tab` moves through nodes in reading order; arrow keys move a selected node; `Enter` opens its inspector.
- Every canvas operation has a list/table equivalent; the list is not a read-only fallback.

### 6.5 Validation

- Inline badges appear on the node or edge.
- The inspector lists all blocking issues with links.
- Run is disabled while blocking issues exist; the reason is explicit.
- Warnings do not block a run unless the scenario marks them as required.

## 7. Inspector

**Default:** open on the right, ~360 px. Resizable 280–480 px.

```text
Inspector open                          Inspector collapsed
┌──────────────────────────┬──────────┐  ┌──────────────────────────────────┐
│                          │ Inspector│  │                                  │
│        Canvas            │          │  │             Canvas               │⟨
│                          │          │  │                                  │
└──────────────────────────┴──────────┘  └──────────────────────────────────┘
```

- **Collapse:** chevron or drag handle; slides right in ~180 ms.
- **Reopen:** a thin floating strip at the right edge, always visible, labelled “Inspector”; keyboard `Ctrl/Cmd+I` also works.
- **Remember state** per workspace; a closed inspector stays closed when returning.
- **Narrow windows (<1100 px):** the inspector becomes an overlay drawer from the right and does not push the canvas.
- **Viewport stability:** collapsing or resizing keeps the canvas centre and zoom.
- **Content by selection:**
  - Service: overview, runtime, replicas, source (optional), build/deploy, logs, connections.
  - Component: configuration, capacity, metrics, dependencies, logs.
  - Zone/node: capacity, placement, failure state, affected services.
  - Edge: route, policy, status, latency, evidence.
  - Nothing selected: topology summary, validation list, and quick actions.
- **Empty state** explains how to select something; it is not a blank panel.

## 8. Component palette

- Opened by `+` in the canvas toolbar or by dragging from the toolbar.
- Searchable, grouped by category: Services, Traffic, Data, Async, Observability, Network, Placement.
- Click adds at the viewport centre; drag places at the pointer.
- Incompatible placement is rejected with a reason (for example, a public service inside a private zone without a route).
- Templates are offered at the top of the palette.
- The palette is contextual and closable; it is **not** a permanent left panel.

## 9. Run experience

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│ ● RUNNING   ◐ 00:02:14   1× ▾   ⏸   ■   SIMULATED               [Intervene] │
├──────────────────────────────────────────────────────────────────────────────┤
│ Canvas with live request flow                                                │
├──────────────────────────────────────────────────────────────────────────────┤
│ Events | Logs | Metrics | Requests                                  [▴]      │
└──────────────────────────────────────────────────────────────────────────────┘
```

- **Controls:** run, pause/resume, stop, speed 1×/2×/4×/8×.
- **Intervene** groups: scale a service, restart, drain a node, toggle a component, edit a DNS record, expire/renew a certificate, inject or clear a fault.
- Every intervention is recorded in order and is visible in history.
- **Bottom drawer** is collapsed by default; it opens automatically on an error or alert. Tabs: Events, Logs, Metrics, Requests.
- The drawer is resizable and never covers the selected node; the canvas re-centres if needed.
- **Completion:** the header shows the result; a summary sheet lists duration, seed, inputs, targets, and actions (**Run again**, **View history**, **Back to Home**).
- No modal celebration. Success is clear and quiet.

## 10. Diagnosis

- **Failure highlights:** the root cause is marked distinctly from downstream symptoms.
- **Evidence panel:** primary reason, contributing factors, request traces, metric changes, relevant logs, and the first event in the cascade.
- **Cascade path:** a highlighted path from root cause to user-visible symptom.
- **Repair:** edit the topology or configuration, then **Apply & continue** (if supported) or **Re-run from snapshot**. The two choices explain their different consequences.
- **Scenario mode:** a hypothesis step may ask the user to choose the cause; evidence is always visible and sufficient.
- **History mode:** diagnosis is read-only; no repair actions.

## 11. Scenarios

- Scenario library cards show title, one-line briefing, concepts, difficulty, estimated time, and targets.
- A scenario detail shows constraints, injected faults, the starting topology (editable if the scenario allows it), and **Start**.
- In the workspace, the briefing and targets live in the inspector; they never cover the canvas.
- Completion reports targets met, evidence, and the next scenario.
- The M1 composition turn appears as an introductory tutorial scenario; it is not a separate top-level mode.

## 12. Campaign

- Chapters group scenarios by concept: request flow, caching, queues, database failover, zones and failure domains.
- Progress is by completion; there is no permanent currency, shop, or unlock tree.
- The campaign screen shows current chapter, completed scenarios, and the next action.
- A completed chapter unlocks the next; replay is always allowed.
- No leaderboard, streak, or telemetry.

## 13. History

- One list for all runs; filters by project, scenario, result, and date.
- Columns: result, project/scenario, started, duration, seed, services.
- Open a run read-only with the same canvas, inspector, and drawer surfaces.
- Compare two runs by inputs, interventions, and final health.
- Delete one run or clear filtered history with explicit consequences; an active run is never deleted.
- Empty and no-results states explain how to reset filters.

## 14. Settings

Reached from the gear, not a main menu.

1. **Appearance** — system/light/dark, reduced motion.
2. **Simulation defaults** — default speed, auto-open drawer on error, confirm before quit.
3. **Storage** — data directory, database/WAL/backup usage, counts, integrity check, backup/restore.
4. **Diagnostics** — copy diagnostics, open log folder, app/engine/schema versions.
5. **About** — licence, third-party notices, no-telemetry statement.

## 15. Help and onboarding

- **Tiered onboarding:** learners get a short tour, a template, and the first tutorial scenario; practitioners can skip and land in Sandbox.
- **Glossary** explains every infrastructure term in place.
- **Fidelity table** states exactly what is simulated and what is not.
- **Shortcuts** reference.
- **Feedback** opens a local copyable report; nothing is sent automatically.
- Help never blocks the workspace; it opens as a panel or a separate route.

## 16. Cross-cutting states

| State | Behaviour |
| --- | --- |
| No projects | Home explains the simulator and offers three modes |
| No active run | Run controls disabled with an explanation; no fake clock |
| Backend initialising | Skeleton shell; forms disabled until ready |
| DB recovery | Blocking recovery screen with path, diagnostics, backup/restore |
| Active run elsewhere | Chip identifies project/run; offers open or stop |
| Save failure | Persistent inline error with retry; never silent |
| Import error | Field/node-linked error; no partial item is created |
| Empty canvas | Guidance and a template shortcut, not a blank void |
| No selection | Inspector shows topology summary and validation |
| Validation errors | Run disabled with a visible reason and links |
| Truncated logs | Explicit notice with the cap and retention policy |
| Missing historical data | Run opens; unavailable links are disabled with an explanation |

## 17. Accessibility, keyboard, and motion

- **Keyboard shortcuts:** `Ctrl/Cmd+K` palette, `Ctrl/Cmd+I` inspector, `Ctrl/Cmd+F` canvas search, `F` focus mode, `Esc` close, `+`/`-`/`0` zoom, `Space+drag` pan, `Delete` remove, `Ctrl+Z/Y` undo/redo, `Ctrl+S` save, `Ctrl+Enter` run.
- Every pointer action has a keyboard and list/table equivalent.
- Focus is always visible; focus order follows reading order.
- Status uses icon + label, never colour alone.
- Charts and canvases expose summaries and accessible data tables.
- Reduced motion disables glow, request dots, and panel transitions.
- Text scaling up to 200% must not clip actions or hide status.
- Screen readers announce status changes and new errors, not every log line.

## 18. Responsive behaviour

| Width | Behaviour |
| --- | --- |
| ≥1440 px | Inspector 360 px, drawer full width, comfortable spacing |
| 1100–1439 px | Inspector 320 px, controls compact |
| <1100 px | Inspector becomes an overlay drawer; top bar condenses; tabs scroll |
| 1024×720 minimum | All primary actions remain reachable; no horizontal page scroll |

## 19. UX acceptance checklist

- [ ] Home offers exactly three starting modes and a Continue action.
- [ ] Library is the only place for projects, topologies, scenarios, and templates.
- [ ] History is reachable in one click from the top bar.
- [ ] No rail and no permanent left panel exist.
- [ ] The canvas uses the full workspace width.
- [ ] The inspector is open by default, collapses to the right, and reopens from the corner strip.
- [ ] The canvas has a dot grid and a subtle glow that respects reduced motion.
- [ ] Every canvas operation has a list/table equivalent.
- [ ] One primary action per surface.
- [ ] The active run is visible and reachable from anywhere.
- [ ] Focus mode works and `Esc` restores chrome.
- [ ] Empty, loading, error, and retry states exist.
- [ ] Destructive actions state exactly what is removed.
- [ ] Keyboard-only completion of the primary journey works.
- [ ] Light/dark, 1024×720, and 1440×900 layouts are reviewed.

## 20. Appendix: legacy mapping

| Old surface (`v0.3.0`) | New home |
| --- | --- |
| Projects (top-level) | Home + Library |
| Project overview | Library detail + Workspace |
| Source editor | Service inspector → Source (optional) |
| Scenario editor | Library → Scenarios + Workspace constraints |
| Run workspace (Server/Timeline/Logs/Metrics tabs) | Workspace Run + bottom drawer + inspector |
| Run history (top-level) | History |
| Puzzle (top-level) | Introductory tutorial scenario in Scenarios/Campaign |
| Settings (top-level) | Gear in the top bar |
| Operations board | Topology canvas + Run drawer |
| Navigation rail | Removed |
| Permanent left panel | Removed; contextual palette only |

**Removed top-level menus:** Projects, Puzzle, Run history, Settings.  
**Removed chrome:** navigation rail, permanent left panel, decorative hero art inside the workspace.  
**Kept:** all simulation semantics, source/build/container depth (as service-level detail), deterministic run history, accessibility and list fallback.
