# Toolchain Versions

> **Status:** Baseline v2 — infrastructure simulation · **Applies to:** L1–L3
> **Last updated:** 2026-12-12
> **Related:** [Development workflow](development-workflow.md) · [Monorepo](monorepo.md) · [Release and distribution](release-and-distribution.md)

## 1. Verified versions

| Tool | Version used for `v0.3.0` verification |
| --- | --- |
| Flutter | 3.50.1 stable |
| Dart | 3.14.0 |
| Rust | 1.99.1 (edition 2021, MSRV 1.85) |
| Cargo | 1.99.0 |
| `flutter_rust_bridge` / codegen | 2.13.0 |
| SQLite | bundled `rusqlite` 0.37 / libsqlite3-sys |
| CMake | 4.5.0 |
| Ninja | 1.13.2 |
| Clang | 21.1.8 |
| GTK | 3.24.52 development headers |
| Linux | x86_64, glibc 2.35+ target baseline |

The pinned Nix dev shell (`flake.nix`) uses nixpkgs 26.11 with Rust 1.99.1 / Cargo 1.99.0, Flutter 3.50.1,
GTK 3.24.52, and `flutter_rust_bridge` codegen 2.13.0. The release workflow still builds on the
documented Ubuntu 22.04 baseline; CI tracks the stable Rust toolchain with the 1.85 MSRV.

Flutter and Dart versions travel together. Rust crates are pinned by `Cargo.lock`; Dart
packages by each package's `pubspec.lock`. Generated bridge code is tied to the
`flutter_rust_bridge` codegen version 2.13.0; regenerate with the same version.

## 1.1 Reproducible Nix development shell

`flake.nix` pins nixpkgs 26.11 and provides the verified toolchain in an isolated shell:

```bash
nix develop
```

It includes Rust 1.99.1 / Cargo 1.99.0, Flutter 3.50.1 with Dart, GTK 3.24.52 with X11/Xi and
`libepoxy`, clang, cmake, ninja, pkg-config, `just`, and `flutter_rust_bridge_codegen` 2.13.0.
Nix caches the closure in `/nix/store`, so later runs do not download it again.

`packages.koncet` is the NixOS distribution package: it builds the Flutter app and Rust core
from source against the same pinned nixpkgs and links GTK from the store.

```bash
nix build .#koncet
nix run .#koncet
just nix-check        # build, audit the installed tree, smoke launch, offline window
```

`apps/desktop/pubspec.lock.json` is the JSON form of `apps/desktop/pubspec.lock` that the Dart
builder reads. Regenerate it whenever the lock file changes:

```bash
yq apps/desktop/pubspec.lock --output-format=json > apps/desktop/pubspec.lock.json
```

The contributor shell remains `devShells.default`; see
[Release and distribution](release-and-distribution.md).

## 2. Required system packages (Linux)

On NixOS, prefer `nix develop`; the flake supplies these packages. On other distributions,
install the following.

- `clang`, `cmake`, `ninja`, `pkg-config`
- `libgtk-3-dev` (or distribution equivalent)
- `libx11-dev`, `libxi-dev` for the window integration plugin
- `libsqlite3` is not required at runtime because SQLite is bundled by `rusqlite`

## 3. Reproduce the checks

```bash
nix develop           # optional: enter the pinned shell
./run.sh --check      # verify Rust, Flutter, native headers, GTK 3
./run.sh              # run from a checkout
./run.sh --install    # build and install as ~/.local/bin/koncet

just check            # maintainer quality gates
just e2e              # Linux integration journey
just build-release
just package
```

`just e2e` needs a working X11 or Wayland session (or `xvfb-run` in CI). The AppImage build
also needs `curl` to fetch `appimagetool` on first use unless `APPIMAGETOOL` points to a local
binary.

## 4. Compatibility policy

- Minimum supported Rust version: 1.85.
- Minimum supported glibc for release artifacts: 2.35.
- Flutter Linux desktop only; no web, mobile, macOS, or Windows artifacts in `v0.1`.
- Advancing Flutter or Rust major/minor toolchains requires a full `just check` and `just e2e`
  run, a regenerated bridge when FRB changes, and release-note documentation.
