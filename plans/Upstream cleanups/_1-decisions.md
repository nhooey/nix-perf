# Decisions — Upstream cleanups

## Reuse and dependency verification

| Sub-capability                                 | Tier | Pinned library / tool                                                           | Verified public API entry point                                                                                                               |
| ---------------------------------------------- | ---- | ------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| `git-perf` package distribution (target)       | 1    | `NixOS/nixpkgs` (`pkgs.git-perf` via `pkgs/by-name/gi/git-perf/package.nix`)    | `pkgs.git-perf` (verified absent in pinned `nixpkgs`, falling back to Tier 4 `npins` build in `pkgs/git-perf.nix`)                            |
| `nixpkgs` Rust package build and version check | 1    | `NixOS/nixpkgs` (`pkgs.rustPlatform.buildRustPackage`, `pkgs.versionCheckHook`) | `pkgs.rustPlatform.buildRustPackage`, `pkgs.versionCheckHook` (verified present in pinned `nixpkgs`)                                          |
| JUnit XML test-timing import (target)          | 1    | `kaihowl/git-perf` (`git-perf` CLI)                                             | `git perf import junit -` (with temporary Tier 4 `pkgs.xmlstarlet` `xmlstarlet ed -d '//properties \| //system-out \| //system-err'` stopgap) |
| Workaround retirement detection                | 2    | Local canary in `scripts/check-git-perf-junit-workaround.sh`                    | `checks.<system>.git-perf-junit-canary` invoking `git perf import junit - --dry-run` on `tests/fixtures/junit-with-properties.xml`            |

## Independent retirement of upstream workarounds

- **Decision:** Retire the `xmlstarlet` JUnit workaround and the `npins` `git-perf` pin independently as each upstream fix lands rather than holding both behind a single synchronized cutover.
- **Drivers:** The `kaihowl/git-perf` serde fix and `NixOS/nixpkgs` packaging review move on separate upstream schedules, and `nhooey/nix-perf` already decouples them cleanly via `pkgs.git-perf or selfPackages.git-perf` and `checks.<system>.git-perf-junit-canary`.

### Alternatives Considered

- **Wait until both upstream PRs land before cleaning up either stopgap:** Rejected because keeping a tripped JUnit canary (`exit 1`) fails `nix flake check` immediately once `git-perf` is bumped, forcing immediate removal of the `xmlstarlet` filter regardless of `nixpkgs` timing.

## Stopgap compromise: `xmlstarlet` filter plus 3-state canary over patching `git-perf`

- **Decision:** Keep the zero-patch `kaihowl/git-perf` build with a temporary `xmlstarlet` XPath pre-filter and a 3-state `nix flake check` retirement canary until upstream fixes `git_perf/src/parsers/junit_xml.rs`.
- **Drivers:** Live inspection of `kaihowl/git-perf` `v0.22.0` confirmed `#[serde(rename = "$value", default)] testcase: Vec<TestCase>` rejects `<properties>`, `<system-out>`, and `<system-err>`.
  Keeping the workaround in `scripts/perf-record.sh` behind `gitPerf.junit.normalizeXml` keeps `pkgs/git-perf.nix` patch-free and guarantees automatic retirement signaling via exit code `1`.

### Alternatives Considered

- **Carry a `cargoPatches` or `patches` file in `pkgs/git-perf.nix`:** Rejected because carrying a Rust patch complicates `Cargo.lock` and upstream bumps and still breaks if a consumer supplies an unpatched `pkgs.git-perf` override.
- **Strip XML tags with regex in `sed` or `awk`:** Rejected because regex XML editing is brittle on multiline `<properties>` and `<system-out>` blocks compared to `xmlstarlet` XPath deletion.

See [docs/architecture.md](../../docs/architecture.md) for durable repository architecture decisions.
