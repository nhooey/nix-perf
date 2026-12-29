---
state: proposed
touches:
  - flake.nix
  - modules/git-perf.nix
  - npins/default.nix
  - npins/sources.json
  - pkgs/git-perf.nix
  - scripts/check-git-perf-junit-workaround.sh
  - scripts/perf-record.sh
  - tests/checks.nix
  - tests/test-wrappers.sh
observed-commit: 7d1851f
---

# Retire upstream git-perf pin and JUnit workaround

## Observed state

`kaihowl/git-perf` `v0.22.0` is absent from `NixOS/nixpkgs` (`pkgs/by-name/gi/git-perf` does not exist), so `pkgs/git-perf.nix` builds it from `npins/sources.json`.
Its `git_perf/src/parsers/junit_xml.rs` uses `#[serde(rename = "$value", default)] testcase: Vec<TestCase>`, causing `git perf import junit` to reject `<properties>`, `<system-out>`, and `<system-err>`, so `scripts/perf-record.sh` strips those elements with `xmlstarlet` under the 3-state canary in `scripts/check-git-perf-junit-workaround.sh`.

## Desired state

- Upstream `kaihowl/git-perf` deserializes JUnit XML containing `<properties>`, `<system-out>`, and `<system-err>` natively, so `scripts/perf-record.sh` pipes JUnit XML directly to `git perf import junit -` with `xmlstarlet` normalization, `scripts/check-git-perf-junit-workaround.sh`, and `checks.<system>.git-perf-junit-canary` removed.
- Upstream `NixOS/nixpkgs` provides `pkgs.git-perf` (`pkgs/by-name/gi/git-perf/package.nix`), so `flake.nix` and `modules/git-perf.nix` consume `pkgs.git-perf` directly with `npins/` and `pkgs/git-perf.nix` removed.
- `tests/test-wrappers.sh` continues verifying direct import of `tests/fixtures/junit-with-properties.xml`, and `README.md` plus `docs/architecture.md` document direct `pkgs.git-perf` resolution and native JUnit import.

### Check

- After the upstream `kaihowl/git-perf` fix releases and is bumped, `scripts/check-git-perf-junit-workaround.sh` exits `1` (`fixed`), and removing `xmlstarlet` normalization plus the canary check keeps `nix flake check` and `nix flake check ./dev` passing (including `wrappers-smoke` importing `tests/fixtures/junit-with-properties.xml` directly).
- After `pkgs.git-perf` merges into `NixOS/nixpkgs` and reaches `nixos-unstable`, updating `flake.lock` resolves `nix eval .#packages.<system>.git-perf.meta.position` into `nixpkgs`, zero files remain under `npins/` or `pkgs/git-perf.nix`, and `nix fmt`, `nix flake check`, and `nix flake check ./dev` pass.

## Transition

1. Open an upstream PR on `kaihowl/git-perf` fixing `TestSuite` and `TestSuites` serde field renaming in `git_perf/src/parsers/junit_xml.rs` with unit tests covering `<properties>`, `<system-out>`, and `<system-err>`.
2. Open an upstream PR on `NixOS/nixpkgs` adding `pkgs/by-name/gi/git-perf/package.nix` (`pkgs.rustPlatform.buildRustPackage` with `versionCheckHook`).
3. Once the `kaihowl/git-perf` fix lands and `checks.<system>.git-perf-junit-canary` exits `1`, remove `xmlstarlet` stripping from `scripts/perf-record.sh`, retire `gitPerf.junit.normalizeXml` in `modules/git-perf.nix`, delete `scripts/check-git-perf-junit-workaround.sh` and its check entry in `tests/checks.nix`, and update `README.md` and `docs/architecture.md`.
4. Once `pkgs.git-perf` reaches `nixos-unstable`, update `flake.lock`, point `flake.nix` and `modules/git-perf.nix` directly at `pkgs.git-perf`, delete `npins/` and `pkgs/git-perf.nix`, and verify `nix fmt`, `nix flake check`, and `nix flake check ./dev`.
