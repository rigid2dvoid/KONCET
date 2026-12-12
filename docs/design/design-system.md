# KONCET Design System

> **Status:** Baseline v2 — infrastructure-simulator direction · **Applies to:** L1–L3  
> **Date:** 2026-12-12  
> **Related:** [Screens and flows](screens-and-flows.md) · [PRD principles](../product/prd.md#4-product-principles)

## 1. Brand direction

**Personality:** precise, calm, legible, honest. KONCET should feel like a well-made instrument for understanding systems — not a game console, a cloud marketing dashboard, or a cyberpunk terminal.

**Design pillars**

1. **Simulation is always visible.** A restrained “SIMULATED” marker and honest copy, never fake real-world indicators.
2. **State over decoration.** Status, time, cause, and evidence are the visual hierarchy.
3. **Legible density.** Density adapts to context: comfortable for reading, compact for tables and logs, detail-on-demand on the canvas.
4. **One accent, disciplined status colours.** The interface is mostly neutral; colour means something.
5. **Native desktop behaviour.** Keyboard, focus, resizing, and window state are first-class.

**Avoid:** neon gradients, glassmorphism, dark-pattern motion, oversized hero art inside the workspace, mixed icon styles, more than one brand accent, colour-only status, and decorative animation in logs, charts, or the canvas.

## 2. Identity

- Wordmark: `KONCET` in Inter SemiBold, uppercase, +0.08em tracking. No gradient.
- Product line: **“Offline infrastructure simulator”**.
- Monogram direction (future asset): a `K` formed from stacked horizontal layers/brackets, usable as a 16 px favicon and AppImage icon. Monochrome first; one-colour inverted variant.
- Tone of voice: direct, technically accurate, non-hyped. Say “simulated DNS TTL”, not “DNS”; say “virtual node”, not “server”; say “virtual port”, not “port”.

## 3. Colour

### 3.1 Material 3 scheme

Use Material 3 `ColorScheme.fromSeed` with a **fixed** light and dark scheme. Dynamic colour (wallpaper extraction) is disabled for consistency.

- Canonical seed: **KONCET Teal `#00696E`**
- Light surface family: `surface` `#F4FAF9`, `surfaceContainerLowest` `#FFFFFF`, `surfaceContainerLow` `#EEF5F3`, `surfaceContainer` `#E8EFED`, `surfaceContainerHigh` `#E2E9E7`
- Dark surface family: `surface` `#0D1514`, `surfaceContainerLowest` `#08100F`, `surfaceContainerLow` `#151D1C`, `surfaceContainer` `#192120`, `surfaceContainerHigh` `#242C2B`

The theme is generated during implementation with Material Theme Builder and checked in as Dart tokens. The seed and surface anchors above are authoritative; components must use `ColorScheme` roles, never raw palette values.

### 3.2 Semantic status extension

Status colours are a `ThemeExtension<KoncetStatusColors>`, not part of the seed scheme.

| State | Light | Dark | Used for |
| --- | --- | --- | --- |
| Healthy / running | `#1B7F4B` | `#6FD79A` | healthy service, succeeded, running |
| Simulated / neutral active | `#00696E` | `#80D5D0` | simulation markers, paused clock accent |
| Warning / degraded | `#8A5A00` | `#F2C14E` | degraded, retrying, warning |
| Danger / failed | `#B3261E` | `#FFB4AB` | failed, error logs, destructive actions |
| Stopped / neutral | `#5C6462` | `#B8C4C1` | stopped, disabled, cancelled |
| Info | `#0061A4` | `#9ECAFF` | neutral information, request in flight |

Rules:

- Every status uses **icon + text label**, not colour alone.
- Status containers use low-emphasis tinted surfaces; saturated colour is reserved for icons, badges, rings, and chart strokes.
- Error red is never used for decorative emphasis.
- Contrast for text on tinted status surfaces must meet WCAG AA (4.5:1 for body text).

### 3.3 Data visualisation palette

Use role-based series colours in this order: primary, tertiary, info, warning, healthy, muted. Strokes 2 px; area fills ≤ 10% opacity; grid lines `outlineVariant`; axis labels `onSurfaceVariant`; no rainbow palettes. Series must also be distinguishable by line style or direct labels, not only hue.

## 4. Typography

Bundle **Inter** (UI) and **JetBrains Mono** (code, logs, identifiers, clock). Both are SIL OFL and must ship with licence texts. Do not fetch fonts at runtime.

| Token | Face / weight | Size / line height | Usage |
| --- | --- | --- | --- |
| `displaySmall` | Inter SemiBold 600 | 32 / 40 | Welcome/empty-state headline only |
| `headlineSmall` | Inter SemiBold 600 | 24 / 32 | Page titles |
| `titleLarge` | Inter SemiBold 600 | 20 / 28 | Section/dialog titles |
| `titleMedium` | Inter Medium 500 | 16 / 24 | Cards, list group headers |
| `titleSmall` | Inter Medium 500 | 14 / 20 | Table headers, labels |
| `bodyLarge` | Inter Regular 400 | 16 / 24 | Long-form onboarding |
| `bodyMedium` | Inter Regular 400 | 14 / 20 | Default body and controls |
| `bodySmall` | Inter Regular 400 | 12 / 16 | Secondary metadata |
| `labelLarge` | Inter Medium 500 | 14 / 20 | Buttons, tabs |
| `labelMedium` | Inter Medium 500 | 12 / 16 | Chips, badges |
| `monoSmall` | JetBrains Mono Regular 400 | 12 / 18 | Logs, code, IDs, seeds |
| `monoMedium` | JetBrains Mono Medium 500 | 13 / 20 | Sim clock, metric values |

- Use tabular numerals for clocks, metrics, tables, and logs (`fontFeatures: [tnum]`).
- Do not use all-caps for body text; only for wordmark and short overlines with tracking.
- Minimum body size 12 px; minimum log size 12 px. Respect OS text scaling up to 200%.
- Truncate with tooltip/expand affordance; never clip identifiers silently.
- On the canvas, node labels truncate with a tooltip; LOD controls how much metadata is shown.

## 5. Spacing, shape, and density

**Spacing scale (4 px base):** 4, 8, 12, 16, 20, 24, 32, 40, 48, 64.  
**Layout:** page padding 24 px (32 px at ≥1440); gutters 16/24; section gap 24; control gap 8/12.

| Token | Value | Usage |
| --- | --- | --- |
| `radius.xs` | 4 px | Checkboxes, small tags |
| `radius.sm` | 8 px | Inputs, menu items |
| `radius.md` | 12 px | Cards, panels, popovers |
| `radius.lg` | 16 px | Dialogs, large containers |
| `radius.full` | 999 px | Status chips, avatar-like marks |

### 5.1 Adaptive density

| Context | Density | Guidance |
| --- | --- | --- |
| Forms, onboarding, scenario briefings | Comfortable | 16 px body, generous grouping |
| Tables, logs, inspector lists | Compact | 36 px rows, 12–13 px metadata |
| Canvas | Adaptive | Detail follows zoom (LOD), not a fixed density |

- Grouping and alignment carry complexity; decoration does not.
- Never hide essential status to make a screen look calm.
- A dense surface is acceptable when it is scannable and keyboard-navigable.
- Whitespace is a tool for grouping, not a quota.

### 5.2 Surfaces and rules

- Surfaces are mostly tonal. Shadows only for dialogs, menus, and floating overlays; use `surfaceContainer*` roles instead of stacking elevations.
- Dividers: 1 px `outlineVariant`. Cards use a hairline border and no heavy shadow.
- Content maximum width 1440 px for reading surfaces; readable prose max 72 characters.
- Workspace canvas is full-bleed; it is not constrained to the reading width.
- Default control height 36 px; table row 36 px; top bar 56 px.

## 6. Iconography

- Material Symbols Rounded, bundled, 20 px in controls and 24 px in headers.
- Default: outlined; filled only for selected navigation or strong status.
- Icons always pair with labels in navigation, status, and destructive actions.
- Custom illustrations are limited to empty states; line-based, one accent, no stock 3D art.
- Never use emoji as interface iconography.
- Canvas node icons are the same family; no bespoke icon set per component.

## 7. Motion

| Token | Duration | Usage |
| --- | --- | --- |
| `motion.micro` | 100 ms | Hover, focus, small state change |
| `motion.short` | 150 ms | Menus, chips, tab indicator, glow fade |
| `motion.medium` | 200 ms | Panels, drawer, expanding sections |
| `motion.long` | 300 ms | Dialogs, route transitions |
| `motion.inspector` | 180 ms | Inspector slide; ease-out, no overshoot |

Rules:

- Use standard Material easing; no springy overshoot in operational surfaces.
- Respect `MediaQuery.disableAnimations` and a reduced-motion preference.
- Live logs and charts update without entrance animations.
- Speed changes of the simulation clock are discrete and labelled, not animated numbers.
- Simulation-derived motion — request flow, health pulses — follows the virtual clock. It pauses when the run is paused or finalised, and becomes static under reduced motion.
- Motion never carries information that is absent from the label, badge, or evidence.

## 8. Layout system

### 8.1 Global shell

- **Top bar 56 px:** wordmark/Home, Library, History, flexible space, active-session chip, SIMULATED chip, Help, Settings.
- **No navigation rail.** No permanent left panel.
- Content padding 24 px (32 px at ≥1440) for Home, Library, History, Settings, Help.
- Workspace is full-bleed: the canvas touches the left edge.

### 8.2 Workspace

- **Canvas:** fills the workspace width minus the open inspector.
- **Inspector:** 360 px default, resizable 280–480 px, docked right.
- **Bottom drawer:** full workspace width, 220–420 px when open, collapsed by default.
- **Floating toolbar:** top-left or bottom-left of the canvas; never a permanent panel.
- **Minimap and zoom:** bottom-right, floating, collapsible.
- **Focus mode:** hides top bar, inspector, and drawer; canvas, minimap, and zoom remain.

### 8.3 Breakpoints

| Width | Behaviour |
| --- | --- |
| ≥1440 | Inspector 360, comfortable padding |
| 1100–1439 | Inspector 320, compact controls |
| <1100 | Inspector becomes an overlay drawer; top bar condenses |
| 1024×720 | Minimum supported layout; no horizontal page scroll |

### 8.4 Reading surfaces

- Home, Library, History, Settings, and Help use the standard content width and page padding.
- Workspace uses the full width; the inspector is the only docked panel.
- Empty states appear inside the content region, not as full-screen blocking modals.
- Tables: sticky header, 36 px rows, horizontal scroll with frozen first column, right-aligned numerics.
- Logs: monospace, line height 18, optional timestamp/source columns, wrap off by default.

## 9. Topology canvas

### 9.1 Surface tokens

| Token | Value / behaviour |
| --- | --- |
| `canvas.grid.spacing` | 24 px base; 16–32 px with zoom |
| `canvas.grid.dotRadius` | 1.2 px |
| `canvas.grid.color` | `outlineVariant` at ~30% opacity |
| `canvas.glow.radius` | 140 px |
| `canvas.glow.opacity` | 8% accent |
| `canvas.glow.fade` | 150 ms |
| `canvas.zoom.range` | 25%–200% |
| `node.radius` | 12 px |
| `node.border` | 1 px `outlineVariant`; 2 px on selection |
| `node.healthRing` | 2 px ring in the status colour; icon + label inside |
| `edge.request` | Solid 2 px, arrowhead, accent tone |
| `edge.dependency` | Dashed 1.5 px, neutral tone |
| `zone.fill` | `surfaceContainerLow` at low opacity; 1 px border |
| `zone.header` | 12 px label, collapse chevron, aggregate health |
| `selection.halo` | 2 px accent ring + 4 px soft halo |
| `validation.badge` | 16 px danger/warning dot with icon on hover |

### 9.2 Nodes and edges

| Element | Treatment |
| --- | --- |
| Service node | Card with name, runtime badge, replica count, health ring, status icon + label |
| Component node | Typed icon, name, capacity/utilization, health ring |
| Zone | Soft container with label and capacity; collapsible |
| Node (host) | Container inside a zone with capacity and failure state |
| Request edge | Directed, solid; animated dots only when live and motion is allowed |
| Dependency edge | Directed, dashed; label on selection or hover |
| Blocked traffic | Deny marker plus status ring; never colour-only |
| Invalid edge | Danger ring plus a validation badge; links to the inspector error list |

### 9.3 Level of detail

| Zoom | Shows |
| --- | --- |
| Low (25–50%) | Zones/groups, aggregate health, service count |
| Medium (50–100%) | Node name, type icon, health ring, replica count |
| High (100–200%) | Ports, key metrics, edge labels, recent status |

Rules:

- LOD changes presentation only; it never changes the model.
- Collapsing a zone must surface an aggregate warning if any child is unhealthy.
- Dimming is used for search and focus, not for hiding unhealthy nodes.
- The glow is a spotlight, not a decoration layer: it appears only over the canvas and only while the pointer is present. It must not reduce text contrast or sit above nodes.

## 10. Status at scale

Keep the semantic status colours. Add:

| Element | Treatment |
| --- | --- |
| Health ring | Status colour around the node; icon + label always present |
| Aggregate health | Zone/group header shows the worst child state plus a count |
| Cascade highlight | Root cause uses a strong ring; downstream symptoms use a muted ring |
| Dimming | Unrelated nodes drop to ~40% opacity during diagnosis or search |
| Alert badge | Small count on the zone/component; opens evidence |
| Request flow | Accent dots along the path; static under reduced motion |

Rules:

- Never encode status by hue alone.
- A healthy aggregate must not hide a degraded child without a count.
- Cascade colour is not a new status; it is an emphasis layer over the existing status.
- The legend is available in Help and in the canvas overflow.

## 11. Inspector, drawer, and palette

### 11.1 Inspector

```text
┌──────────────────────────────┐
│ Service · api                │  header: type, name, close/collapse
│ [Overview] [Runtime] [Logs]  │  tabs, only when needed
│                              │
│ Status      Healthy          │  scroll body
│ Replicas    3 / 3            │
│ Connections  LB, cache, DB   │
│                              │
│ [Open source]   [⋯]          │  footer actions, one primary at most
└──────────────────────────────┘
```

- Collapse control in the header; the strip remains at the right edge.
- Sections use `KoncetSectionCard`; no nested cards more than one level.
- Long values truncate with a tooltip; identifiers are copyable.
- The inspector never covers the selected node without re-centring.

### 11.2 Collapsed strip

- A thin vertical strip at the right edge, ~28 px wide.
- Icon + rotated label “Inspector”; hover reveals a tooltip.
- Always visible in the workspace; hidden in focus mode.
- Keyboard `Ctrl/Cmd+I` toggles it.

### 11.3 Drawer

- Tabs: Events, Logs, Metrics, Requests.
- Header shows counts and a collapse control.
- Auto-opens on error/alert; never steals focus from the canvas.
- Resizable; remembers height per workspace.

### 11.4 Palette

- Opens from the canvas toolbar or `+`.
- Search first; categories second.
- Click or drag to add; incompatible placement explains why.
- Closes on selection or `Esc`; never a permanent left panel.

## 12. Component inventory

All shared components live in `packages/koncet_ui`. Apps compose them; no private one-off variants in screens.

| Component | Responsibility |
| --- | --- |
| `KoncetTopBar` | Wordmark, Library, History, session chip, SIMULATED, Help, Settings |
| `KoncetWorkspaceHeader` | Back, breadcrumb, save state, phase tabs |
| `KoncetPageHeader` | Title, description, one primary action |
| `KoncetButton` | Primary/secondary/tertiary/danger with loading/disabled |
| `KoncetStatusBadge` | Icon + label + tone |
| `KoncetHealthRing` | Node/zone health ring with accessible label |
| `KoncetSimulatedTag` | Consistent “SIMULATED” marker |
| `KoncetSectionCard` | Titled surface group |
| `KoncetEmptyState` / `KoncetErrorState` | Explanation, action, retry/diagnostics |
| `KoncetDataTable` | Sticky header, empty/loading, keyboard |
| `KoncetTopologyCanvas` | Grid, glow, nodes, edges, zones, selection |
| `KoncetNodeCard` | Service/component node with health ring and badges |
| `KoncetZoneGroup` | Collapsible zone/node container with aggregate health |
| `KoncetEdgeLayer` | Request/dependency edges and labels |
| `KoncetCanvasToolbar` | Add, templates, zoom, fit, focus, list toggle |
| `KoncetMinimap` | Spatial overview with viewport rectangle |
| `KoncetInspector` | Right-side detail panel with tabs and sections |
| `KoncetInspectorStrip` | Floating reopen strip |
| `KoncetRunDrawer` | Events, logs, metrics, requests |
| `KoncetComponentPalette` | Searchable, grouped add-component surface |
| `KoncetRunControls` | Run/pause/stop/speed/clock |
| `KoncetInterventionMenu` | Scale, restart, drain, toggle, fault, DNS, TLS |
| `KoncetRequestTrace` | Path, status, latency, producing component |
| `KoncetCascadePath` | Root cause → symptoms emphasis |
| `KoncetScenarioCard` / `KoncetCampaignChapter` | Scenario and campaign summaries |
| `KoncetListFallback` | Table with parity for selection, editing, validation |
| `KoncetConfirmDialog` | Destructive confirmation with consequences |
| `KoncetValidationMessage` | Field/node-linked inline error |

Retired: `KoncetAppShell` as a rail-based shell; `KoncetOperationsBoard` as a top-level board. Their information moves to the top bar, canvas, inspector, and drawer.

Status-to-visual mapping is centralised once. Components accept a semantic status enum, not arbitrary colours.

`packages/koncet_ui` contains the theme, status colours, typography extension, and presentational components. Data-bound widgets live in `apps/desktop/lib/src/widgets` and compose those primitives. The design package never imports the bridge, app state, or SQL.

## 13. Core interaction patterns

- **One primary action per surface.** Design → Run; Run → Pause/Stop; Diagnose → Repair; Library → New/Open.
- **Contextual controls.** Panels appear for the current task and close when done.
- **No permanent navigation chrome** beyond the top bar.
- **Autosave** for topology and scenario edits: debounce, show `Saving…` / `Saved` / `Save failed`, never block navigation without warning if a write failed.
- **Validation before run.** Blocking issues are listed and linked; warnings explain their effect.
- **Destructive actions** use the danger role, an explicit consequence sentence, and a confirm action labelled with the verb (“Delete project”), never “OK”.
- **Long operations** show determinate progress when duration is known and a busy indicator otherwise, always with a cancel/stop path where safe.
- **Errors** are contextual first (field, node, stage, route); global only for app-level failures.
- **Notifications** use inline status/snackbar for transient success; no toast for critical failure. Errors stay visible until resolved or dismissed.
- **Tooltips** explain icons and truncated values; never the only source of essential information.
- **Focus** is always visible and follows logical order. `Esc` closes overlays.
- **Loading** uses skeletons for data views, not spinners on a blank page.
- **Command palette** is optional and never replaces visible navigation.

## 14. Keyboard and accessibility

- Minimum target 32×32 px for pointer targets; 24 px only for secondary inline icons.
- WCAG 2.1 AA: 4.5:1 body text, 3:1 large text/UI boundaries, visible focus.
- Every icon-only button has a semantic label and tooltip.
- Every canvas operation has a keyboard and list/table equivalent.
- Canvas keyboard model: `Tab` through nodes in reading order; arrows move a selected node; `Enter` opens the inspector; `Delete` removes; `Esc` clears.
- Logs and timeline are navigable and copyable; screen readers announce filter results, status changes, and new errors — not every new log line.
- Charts and request traces provide a summary, an accessible data-table alternative, and non-colour encoding.
- Reduced motion disables glow, request dots, and panel transitions; no essential information is conveyed by animation.
- Text scaling up to 200% must not clip actions or hide status.
- Shortcuts: `Ctrl/Cmd+K` palette, `Ctrl/Cmd+I` inspector, `Ctrl/Cmd+F` canvas search, `F` focus mode, `Esc` close, `+`/`-`/`0` zoom, `Space+drag` pan, `Delete` remove, `Ctrl+Z/Y` undo/redo, `Ctrl+S` save, `Ctrl+Enter` run.

## 15. Review checklist

- [ ] Uses design tokens from `koncet_ui`; no hard-coded colours, radii, or spacing in screens.
- [ ] No navigation rail or permanent left panel exists.
- [ ] Top bar exposes Home, Library, History, Help, Settings.
- [ ] Workspace canvas uses the full width when the inspector is collapsed.
- [ ] Inspector is open by default, collapses right, and reopens from the strip.
- [ ] Dot grid and glow match the tokens and respect reduced motion.
- [ ] Status always has icon + label; aggregates expose unhealthy children.
- [ ] Every canvas operation has a list/table equivalent.
- [ ] One primary action per surface.
- [ ] Empty, loading, error, retry, and disabled states exist.
- [ ] Destructive flows explain consequences and use the verb.
- [ ] Keyboard-only completion works; focus order is logical.
- [ ] Light and dark screenshots reviewed at 1440×900 and 1024×720.
- [ ] Text at 200% and display scaling at 150% remain usable.
- [ ] Numbers use tabular figures; logs use mono; headings follow the type scale.
- [ ] No new icon style, chart palette, or component variant without updating this document.

## 16. Deprecated rules

These are no longer valid:

- Navigation rail as part of the app shell.
- Permanent left panel or fixed palette.
- “One operations board” as the only workspace.
- “Calm density” as a reason to hide status or remove useful controls.
- Single-service visual hierarchy as the default.
- Fixed 320 px inspector that cannot collapse.
- Canvas without a list/table equivalent.

## 17. What remains unchanged

- Brand direction, wordmark, and tone.
- Material 3 seeded colour scheme and semantic status colours.
- Inter and JetBrains Mono typography, tabular numerals.
- Spacing scale, shape radii, icon family.
- Simulation boundary and the “SIMULATED” marker.
- Accessibility baseline and reduced-motion requirement.
