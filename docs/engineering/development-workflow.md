# Development Workflow and Standards

> **Status:** Baseline v2 — infrastructure simulation · **Applies to:** L1–L3
> **Last updated:** 2026-12-25
> **Related:** [Monorepo](monorepo.md) · [Toolchain](toolchain.md) · [Testing](testing-strategy.md) · [Contributing](../../CONTRIBUTING.md)

## 0. Solo-development mode and release-only gates

KONCET is currently maintained by a solo owner. Work runs in two tiers:

- **Daily/experimental tier (default):** edit the app locally; commit directly to `main` or a
  short-lived local branch. No pull request, CI run, self-review record, screenshot set, docs
  sync, or packaging/bundling/distribution build is required while iterating. Run lightweight
  checks as needed for the files touched.
- **Release/requested tier:** before a stable release tag, or whenever explicitly requested, run
  the full release gates in [Release and distribution](release-and-distribution.md) and
  [Testing strategy](testing-strategy.md): full tests, 100× golden runs, performance, offline
  and licence checks, five-distro portable matrix, `nix-check`, artifacts, SBOM, checksums, and
  documentation/release notes/screenshots.

External contributions still use pull requests and review. Hard product invariants remain in
force at all times: offline/local-first operation, no real execution or network access, local
data hygiene, GPL-compatible dependencies, and no secrets or user data in the repository.
Older statements in this document that require PR/CI/docs on every change are superseded by
this tiering for the solo maintainer.

## 1. Toolchain

Exact versions are pinned by `flake.nix`/`flake.lock` and by CI/release runs. Update them deliberately.

| Tool | Purpose | Pin |
| --- | --- | --- |
| Flutter 3.50.1 | Desktop UI | `flake.nix` devShell + CI |
| Dart 3.14.0 | UI language | Bundled with Flutter |
| Rust 1.99.1 (MSRV 1.85) | Core crates | `flake.nix` devShell + CI |
| `flutter_rust_bridge_codegen` 2.13.0 | Bindings | `flake.nix` devShell + CI |
| `just` | Task recipes | `flake.nix` devShell + CI |
| Nix | Reproducible dev environment | `flake.nix` + `flake.lock` |
| SQLite | Bundled through `rusqlite` | Crate-pinned |
| Linux build deps | Toolchain | `clang`, `cmake`, `ninja`, `pkg-config`, GTK3 dev, X11/Xi |
| `cargo-deny`, `cargo-llvm-cov` | Supply chain and coverage | Pinned in CI/tooling docs |
| `xvfb` | Headless desktop test support | CI image |

A new contributor must be able to go from a clean Ubuntu 22.04/24.04 machine — or `nix develop`
on NixOS — to a running debug build using the README, `just`, and documented packages only.

## 2. Bootstrap sequence

On Nix, start with `nix develop`; it provides Flutter 3.50.1, Rust 1.99.1, GTK3, `just`, and
`flutter_rust_bridge_codegen`. The manual steps below are for non-Nix systems.

1. Install Flutter and Rust per [Toolchain versions](toolchain.md).
2. Install Linux packages from the documented list.
3. `./run.sh --check` — verify Rust, Flutter, native headers, and GTK 3.
4. `./run.sh` — fetch Dart dependencies and launch the Flutter desktop app.
5. `./run.sh --install` — build release and install as `~/.local/bin/koncet`.
6. `just check` — format check, lint, Rust tests, Dart analyse/tests.
7. `just e2e` — run the Linux deployment integration journey on a display.
8. `just puzzle-e2e` — run the M1 composition loop on a display with a fresh local profile.
9. `just codegen` — regenerate the committed bridge after changing the FFI surface.
10. `just build-release` / `just package` — produce and verify release artifacts.

The documented toolchain for this tree is in [Toolchain versions](toolchain.md). Generated
bridge code is committed, so a fresh checkout can build without running codegen.

## 3. Branching and pull requests

- Trunk-based development: `main` is the integration branch.
- The solo maintainer may commit directly to `main` or use short-lived local branches
  (`feat/...`, `fix/...`, `docs/...`, `chore/...`) during experimentation. Direct commits are
  the default while shaping UI and app behaviour locally.
- Pull requests are for external contributions, or when the owner explicitly requests one.
  When a PR is opened, keep it reviewable in one sitting and include the problem, approach,
  relevant tests, and any migration, rollback, or licence notes that apply.
- Before a stable release tag or when requested, record the release-gate result in the release
  notes/checklist; a formal self-review record is not required for ordinary local commits.
- Do not rewrite published history or retag released versions. Do not commit secrets, real
  databases, generated build output, or machine paths.

## 4. Commit conventions

Use Conventional Commit prefixes so history is readable and automation can classify changes:

```text
feat(sim): add restart backoff
fix(storage): roll back failed migration
docs(adr): record offline simulation boundary
test(ui): add dark-mode log viewer golden
refactor(ffi): map domain errors centrally
chore(release): prepare v0.1.0
```

Rules:

- Subject in imperative mood, ≤ 72 characters, no trailing period.
- Body explains *why* and any user-visible consequence.
- Reference issues (`Refs: #123`) where useful.
- Do not use “misc”, “updates”, or “fix stuff”.
- Commits must not contain secrets, local databases, generated build output, or machine paths.

## 5. Rust standards

- Run `cargo fmt` and `cargo clippy --workspace --all-targets -- -D warnings` before a release
  or requested quality run, and as needed while touching core crates.
- Prefer typed errors (`thiserror` or domain enums) over stringly errors.
- No `unwrap`/`expect` in production paths unless the invariant is proven and documented; tests
  may use them.
- No `unsafe` outside generated FFI glue; any exception requires an ADR and focused review.
- No I/O, threads, wall clock, OS RNG, or environment access in `koncet-domain`/`koncet-sim`.
- Public APIs are documented; internal visibility defaults to private.
- Avoid unchecked integer casts; validate bounds at DTO boundaries.
- Keep engine state ordered and canonical; do not leak hash iteration order into output.
- Use `tracing` for diagnostics; simulation logs go through the engine log model.
- Deny network/process APIs in shipping crates via lint/architecture tests.
- New dependencies require a short justification and licence review before release or when
  requested; record it in the commit message or release notes.

## 6. Dart/Flutter standards

- Run `dart format` and `flutter analyze` before a release or requested quality run, and as
  needed while iterating; no ignored warnings without an inline justification.
- Riverpod for dependency injection and async/stream state; `go_router` for routes.
- Widgets are small, const where possible, and contain no business/validation logic.
- Use design tokens/components from `packages/koncet_ui`; no hard-coded colours/spacings.
- All user-visible strings go through localization keys (`v0.1` English catalogue).
- Async UI handles loading/empty/error/retry; avoid fire-and-forget calls.
- Use semantics labels for icon-only controls and charts.
- No network packages or remote asset loading.
- Prefer immutable DTOs generated by the bridge; do not maintain duplicate domain models.
- Rebuild scope: selectors/`select` on providers; avoid rebuilding whole run screens on ticks.

## 7. Testing and review gates

Release/requested tier:

- Every engine rule includes a headless deterministic test; every schema change includes a
  migration test from each supported version; bug fixes add regression tests before release.
- Screen changes get widget/golden coverage for light and dark before release; accessibility
  and keyboard paths are verified for UI changes before release.
- New dependencies get licence and security review before release.
- Coverage is measured and checked against the agreed thresholds at release/requested runs.
- Performance-sensitive changes require before/after numbers on reference hardware before
  release or when requested.

Daily/experimental tier:

- Tests, golden, coverage, performance, and distro-matrix runs are optional and may be deferred
  until the change feels right or the owner requests a quality/release run. Keep changes to
  schemas, FFI, and engine contracts locally coherent; their dedicated tests are still required
  before release.

See [Testing strategy](testing-strategy.md).

## 8. Documentation standards

- Follow the structure and metadata block used in `docs/`.
- Use relative links and Mermaid for diagrams; no binary-only architecture diagrams.
- Use RFC 2119 terms precisely.
- Keep prose direct and implementable; avoid marketing language in technical documents.
- Daily UI experiments may defer docs, screenshots, and golden updates. Refresh docs, README,
  release notes, and screenshots when preparing a release, or when schemas, FFI, or core engine
  contracts change.
- Add an ADR for cost-of-reversal decisions, not for routine choices.
- Run a Markdown link check when CI/release gates are run; relative links must resolve.
- Record code-of-conduct and translation processes before the first external contributor joins.

## 9. Dependency policy

Allowed licences (GPL-3.0-or-later compatible): MIT, Apache-2.0, BSD-2/3-Clause, ISC, Zlib,
MPL-2.0 (with care), OFL for fonts, public domain (SQLite). GPL-compatible copyleft is allowed
when obligations are understood.

Rejected or escalated: proprietary, source-available without OSI approval, SSPL, Commons Clause,
unknown licence, GPL-incompatible terms, packages with unclear maintenance or excessive native
surface. Apache-2.0 is compatible with GPLv3; do not add GPLv2-only dependencies.

For each new dependency, record:

- why the standard library or an existing dependency is insufficient;
- maintenance activity and security history;
- transitive licence/native impact;
- whether it opens network, filesystem, process, or unsafe surface;
- removal/replacement plan if abandoned.

Dart packages with native Linux plugins need explicit desktop verification; web/mobile-only
packages are rejected.

## 10. Local data hygiene

- Development uses a dedicated data directory (for example `KONCET_DATA_DIR=/tmp/koncet-dev`).
- Never commit a real database, backup, diagnostic log, or user content.
- Test fixtures are synthetic and contain no personal data.
- Reset local data only with the app closed and a backup when relevant.

## 11. Definition of Done

Daily/experimental change (solo):

- behaviour works as expected in the local app and no hard invariant is violated;
- no secrets or user data are committed;
- docs, golden/screenshot updates, coverage, and packaging are deferred until release or
  requested quality run.

Release/requested change:

- full release gates in [Release and distribution](release-and-distribution.md) pass;
- schemas, ADRs, docs, changelog, release notes, and screenshots are updated where affected;
- tests cover success, failure, and boundary cases;
- format/lint/type checks pass;
- accessibility and keyboard paths are verified for UI changes;
- performance budgets are not regressed;
- licence obligations are satisfied;
- rollout/migration/rollback notes are recorded where relevant.
