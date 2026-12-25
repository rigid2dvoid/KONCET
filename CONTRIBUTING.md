# Contributing to KONCET

KONCET is designed as a long-lived, documentation-first project. Contributions are
welcome. The current public release is `0.4.0` (the L1 topology foundation); the
v2 direction and L2/L3 scope are documented in `docs/`. Useful contributions include
bug reports, tests, docs corrections, accessibility review, and focused improvements
that stay inside the simulation boundary.

## Before you start

1. Read the [documentation index](docs/README.md).
2. Check the [PRD](docs/product/prd.md) and [non-goals](docs/product/prd.md#5-goals-and-non-goals).
   KONCET is intentionally a simulation, not an integration with real infrastructure.
3. For a substantial change, open a proposal issue first. Architecture decisions
   use the [ADR process](docs/architecture/adr/README.md).

## Development workflow

KONCET is currently maintained in a lightweight solo-development mode. Day-to-day
app work is edited locally and may be committed directly to `main` or a local
branch without a PR, automatic CI, or packaging/distribution builds until the
result feels right. Full release gates, tests, the portable distro matrix, SBOM,
checksums, and bundling run when requested or before a stable release tag. See
[docs/engineering/development-workflow.md](docs/engineering/development-workflow.md)
§0 for the tiered policy.

External contributions are welcome via pull requests: keep them focused, run
lightweight checks as relevant, and include tests or contract notes where they
apply. Use `nix develop` (or the documented toolchain prerequisites); run
`just check` when you want a full local quality pass. Tagged releases publish
only after the native Nix package and the five-distro portable matrix pass.

## Documentation changes

- Keep documents in English so the project remains accessible to contributors.
- Use relative links, Mermaid for diagrams, and the metadata block at the top of
  each document.
- Refresh the relevant documents, README, release notes, and screenshots when
  preparing a release, or when schemas, FFI, or core engine contracts change.
  Routine solo UI experiments may defer doc updates.
- Do not document features that are not in scope without linking to the roadmap.

## Licensing

KONCET is licensed under **GPL-3.0-or-later**. By submitting a contribution you
agree that it is licensed under the same terms. There is no separate CLA.
Only add dependencies with licences compatible with GPL-3.0-or-later and permitted
by [the dependency policy](docs/engineering/development-workflow.md#9-dependency-policy).

## Reporting security issues

Do not open a public issue for a vulnerability. Follow [SECURITY.md](SECURITY.md).
