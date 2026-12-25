# Release and Distribution

> **Status:** Baseline v2 — infrastructure simulation + distribution hardening
> **Applies to:** `0.4.0` and later
> **Last updated:** 2026-12-25
> **Related:** [ADR-0007](../architecture/adr/0007-gpl-3.0-or-later.md) · [ADR-0008](../architecture/adr/0008-github-only-distribution.md) · [Monorepo](monorepo.md)

## 1. Release model

- **One product, one version, one tag.** Tags follow `vMAJOR.MINOR.PATCH` (or `-rc.N`).
- Releases are GitHub Releases only. No app stores, package repositories, or independent
  package publication.
- Pre-1.0 releases are development releases; data compatibility is still protected by migrations.
- A release is generated from an annotated/signed tag on `main` after all release gates pass.
- No automatic updater exists. Users download and replace the application manually.
- Daily solo iteration does not require PRs, automatic CI, docs sync, bundling, or release
  gates. Those gates apply when a stable release is tagged or whenever requested; see
  [Development workflow](development-workflow.md) §0.

## 2. Versioning

| Change | Version |
| --- | --- |
| Incompatible product contract or data format (with migration) after 1.0 | MAJOR |
| New user-facing capability, backwards-compatible data | MINOR |
| Bug fix, performance, docs, packaging | PATCH |
| Release candidate | `-rc.N`, published as GitHub pre-release |
| Broken release that must be withdrawn | Never re-tag; publish a fixed PATCH and mark notes |

The root `VERSION`, Cargo workspace, Flutter manifests, and tag must match exactly. Pre-release
versions carry the suffix consistently in all manifests.

## 3. Supported platform and artifacts

**Baseline:** Linux x86_64. Two build channels ship from the same tag:

- **Native Nix** — `packages.koncet` builds from source against the pinned nixpkgs Flutter SDK
  and links GTK from `/nix/store`. No FUSE, AppImage, or `LD_LIBRARY_PATH` is involved.
- **Portable** — built on Ubuntu 22.04 (glibc 2.35+) with the GTK stack bundled into `lib/`.

| Asset | Purpose |
| --- | --- |
| `nix run github:rigid2dvoid/KONCET/<tag>` | Native NixOS build with desktop entry and icon |
| `KONCET-<version>-linux-x86_64.AppImage` | Primary portable application |
| `KONCET-<version>-linux-x86_64.tar.gz` | Fallback bundle for FUSE-restricted systems |
| `install.sh` | User-local installer, desktop entry, uninstaller, and opt-in `--latest` updater |
| `SHA256SUMS` | Integrity verification |
| `KONCET-<version>-sbom.cdx.json` | Dependency inventory (CycloneDX) |
| `THIRD_PARTY_NOTICES.md` | Licence obligations |
| `KONCET-<version>-source.tar.gz` (optional) | Convenience source snapshot; the git tag is canonical |

Assets include a text/PDF-free licence file and a link to the source tag in release notes.
Windows/macOS are not supported; no artifacts are published for them.

## 3.1 Distribution hardening for `0.4.0`

Decision recorded 2026-12-09, updated 2026-12-24.

- `0.4.0` ships two channels from one tag: the portable bundle and the native Nix package.
- Portable artifacts carry a **user-space toolkit bundle**: GTK3 stack, X11 client libraries,
  GTK modules, pixbuf loaders, GSettings schemas, and GIO modules. Every bundled library gets
  an `$ORIGIN`-relative RUNPATH, including libraries that had none; missing or build-host
  RUNPATH entries are rejected by `verify-artifacts`.
- The host provides glibc/loader, GPU/GL/EGL/GLX/GBM/DRM drivers, Wayland client libraries,
  GCC/C++ runtimes, the GLVND user API libraries, the display server, and the D-Bus session.
  Bundling the old build-host copies of those shadows newer drivers and aborts EGL startup.
- NixOS users get a source-built package (`packages.koncet`) from the flake, with a desktop
  entry and icon, built and checked by the release workflow. `programs.appimage.enable = true`
  also lets the portable AppImage run through `appimage-run`; no manual `LD_LIBRARY_PATH`
  workaround is needed in either path.
- A minimal container without host GTK3 must run the portable artifact.
- A size increase of roughly 30–60 MB compressed is accepted for the portable artifact.
- The **development** flake (`devShells.default`) remains the contributor shell and is separate
  from `packages.koncet`.
- Native distribution packages beyond Nix (`.deb`, `.rpm`, AUR) remain deferred, not part of
  `0.4.0`.
- Do not retag `v0.3.0`.
- `v0.4.0-rc.1` was the validation candidate; the matrix below was recorded before the final
  `v0.4.0` tag, and the same matrix gates the release publish job.

### 3.2 Distro matrix

Verified in GitHub Actions (`Portable distro matrix` run `51590039618`, commit `87cbe3e`,
included in `v0.4.0`). Each container installs host X11/Mesa/Wayland runtime packages but no
GTK3, then runs both the tar.gz directly (`./koncet` without `LD_LIBRARY_PATH`) and the
AppImage with `APPIMAGE_EXTRACT_AND_RUN=1`, checking that the process stays alive and creates
`koncet.db`.

| Target | tar.gz | AppImage | Notes |
| --- | --- | --- | --- |
| Ubuntu 22.04 | pass | pass | baseline glibc 2.35 build host |
| Ubuntu 24.04 | pass | pass | Xvfb/Mesa 24 has no EGL context headless; launch + DB checked |
| Fedora latest | pass | pass | host libwayland + Mesa 26 loaded, EGL renders |
| Arch latest | pass | pass | host libwayland + Mesa loaded, EGL renders |
| Debian minimal | pass | pass | no host GTK3; toolkit comes from the bundle |

The native Nix package is built and verified by the release workflow `nix` job (including a
headless smoke launch on Ubuntu 24 using pinned nixpkgs Mesa) and by `just nix-check` on
NixOS. UI rendering and accessibility checks stay manual on a real NixOS/desktop session.

Acceptance: `ldd` reports no `not found`; `verify-artifacts` rejects absolute or missing
RUNPATH, world-writable files, and development data; `check-nix-package.sh` passes; Ubuntu
22.04/24.04, Fedora, Arch, NixOS, and a minimal container pass; theme, input method, and basic
accessibility remain usable; notices and SBOM list bundled libraries.

## 4. Release gates

Run before a stable release tag or when explicitly requested; they are not mandatory for
everyday local commits. All must pass:

1. `VERSION` equals tag and all manifests.
2. Working tree clean; build from the tagged commit only.
3. Format, lint, Rust/Dart tests, golden runs, migration tests, FFI contract tests.
4. End-to-end smoke journey under Linux.
5. Performance budgets not regressed beyond agreed tolerance.
6. Accessibility/golden review evidence for changed screens.
7. Offline check: no runtime network syscalls in smoke run.
8. `cargo-deny` and Dart licence audit pass; GPL compatibility confirmed.
9. Database backup/migration path tested; rollback notes written.
10. Docs, changelog, screenshots, and known issues updated.
11. AppImage and tar.gz launch on the test matrix: Ubuntu 22.04/24.04, Fedora, Arch,
    NixOS without `LD_LIBRARY_PATH`, and a minimal container without host GTK3 (from `0.4.0`);
    the native Nix package builds and launches on NixOS (`just nix-check`).
12. Artifact checksums and SBOM generated and verified; no absolute RUNPATH in portable
    artifacts.
13. No P0/P1 defects open; security advisories triaged.
14. Release notes describe user-visible changes, migration notes, and limitations.
15. For composition releases, the M1 integration loop passes and the README, ADR, PRD,
    roadmap, architecture, glossary, screenshots, and in-memory limitation are current.

### 4.1 Gate commands

```text
just release-gates                      # check, codegen, golden, performance, offline, audit
xvfb-run -a just e2e                    # deployment journey
xvfb-run -a just puzzle-e2e             # M1 loop
xvfb-run -a just authoring-e2e          # compose, save, run
xvfb-run -a just scenario-e2e           # curated scenario and verdict
just nix-check                          # build packages.koncet, audit tree, launch, offline window
just package && just verify-artifacts   # bundle, checksums, RUNPATH, ldd, smoke launch
KONCET_RUNTIME_OFFLINE=1 just offline-check  # packaged runtime network-syscall window
```

`.github/workflows/release.yml` runs on release tags: the `nix` job builds and verifies
`packages.koncet`, then `release` builds the portable artifacts and uploads them, then
`distro-matrix` runs the five container checks in parallel, and only then does `publish` create
the GitHub Release. `.github/workflows/portable-matrix.yml` runs on pull requests or manually to
validate packaging changes before tagging. `.github/workflows/ci.yml` runs only on pull requests
or manual dispatch; direct solo commits to `main` do not trigger automatic CI.

`cargo-deny` covers licences, bans, and sources in every CI run and release build. Advisory
checks are run manually when the advisory database is reachable.

## 5. Build procedure

```text
1. just check                         # local parity with CI
2. just version-check                 # VERSION == manifests
3. just build-release                 # Flutter Linux release + Rust cdylib
4. just package                       # AppImage + tar.gz + notices + SBOM
5. just verify-artifacts              # sha256, launch smoke, permission audit
6. git tag -a vX.Y.Z -m "KONCET vX.Y.Z" && git push --tags
7. GitHub Actions release workflow builds from the tag, repeats gates, uploads assets
8. Create GitHub Release with notes, checksums, SBOM, notices; mark pre-release if -rc
```

Packaging rules:

- Strip debug symbols from the shipped binary; keep a separate symbol archive if needed.
- Bundle fonts, icons, GTK/Flutter runtime pieces allowed by their licences.
- Do not bundle personal data, dev databases, test fixtures, or source maps.
- AppImage desktop entry: name KONCET, category Development, icon installed at 256×256.
- `install.sh` installs under `~/.local` without `sudo`, verifies `SHA256SUMS`, writes a
  desktop entry, and supports `--uninstall`. It must not modify application data.
- `install.sh --latest` may download a public GitHub release when explicitly requested;
  the running application never performs network access.
- `--appimage-extract-and-run` documented for FUSE-less environments.
- Build number metadata includes tag and commit; no dirty builds are released.

## 6. Checksums, signing, and provenance

- Publish `SHA256SUMS` and include verification commands in the release notes.
- Prefer GitHub artifact attestations/build provenance for CI-produced assets.
- A detached GPG signature may be added when a stable maintainer key exists; it is optional.
  Checksums and GitHub HTTPS are the baseline, with artifact attestations preferred once the
  release workflow is public.
- Users are instructed to download only from the official GitHub Releases page.
- Third-party notices and the GPL source link are mandatory on every release.

## 7. Changelog and release notes

- `CHANGELOG.md` follows Keep a Changelog and is updated when preparing a release or requested
  release notes.
- Release notes start with a short user-facing summary, then sections:
  **Added**, **Changed**, **Fixed**, **Security**, **Known issues**, **Upgrade notes**,
  **Verification**.
- Call out simulation-fidelity changes and deterministic golden updates.
- Link to the diff and the exact source tag.
- Do not promise dates or unsupported platforms.

## 8. Upgrade, migration, and rollback

- Data migrations run automatically at startup after a verified backup.
- Backups are stored under the XDG data directory and the path is shown in Settings.
- An older application refuses a newer database schema; it does not attempt a downgrade.
- Rollback procedure: close the app, restore the pre-migration backup, install the older
  version. This is documented in release notes for schema-changing releases.
- Historical runs remain readable across upgrades; unknown event types render generically.
- Engine changes do not recompute historical runs.

## 9. Distribution policy

- GitHub Releases is the sole official distribution channel. There are no official mirrors,
  package repositories, stores, paid tiers, hosted services, telemetry, or runtime network calls.
- Third-party mirrors are unsupported; users should verify checksums and obtain assets only from
  the project's GitHub Releases page.
- A release may be withdrawn (marked as pre-release/edited notes) if unsafe; a fixed version is
  issued rather than silently replacing bytes.
- Security fixes are released as PATCH versions with an advisory when appropriate.

## 10. Post-release

- Verify downloads and checksums from a clean machine.
- Announce in the repository discussions/release notes only; no tracking links.
- Triage issues with labels: `bug`, `regression`, `docs`, `security`, `needs-repro`.
- Schedule a retrospective for release-gate failures; update this document and automation.
- Keep at least the latest stable release assets available; old releases may be retained for
  reproducibility but are unsupported.

## 11. Release checklist

- [ ] Scope matches the milestone exit criteria.
- [ ] Version synced and tag created from a clean commit.
- [ ] Full automated and manual gates recorded.
- [ ] Changelog, docs, screenshots, known issues updated.
- [ ] AppImage and tar.gz verified on the distribution matrix.
- [ ] SHA256SUMS, SBOM, third-party notices attached.
- [ ] GPL source link and licence present.
- [ ] Database backup/rollback notes verified.
- [ ] No network calls, no secrets, no user data in artifacts.
- [ ] GitHub Release published with correct pre-release flag.
- [ ] Post-download verification completed.
