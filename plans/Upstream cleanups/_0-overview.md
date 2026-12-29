---
state: proposed
needs:
  - retire-upstream-git-perf-pin-and-junit-workaround
---

# Upstream cleanups

Retire the temporary `npins` `git-perf` package pin and `xmlstarlet` JUnit XML normalization workaround once their upstream fixes propagate through `kaihowl/git-perf` and `NixOS/nixpkgs`.
Both stopgaps stay isolated behind automatic fallbacks and an automated retirement canary until upstream releases land.

| Before                                                                                                                 | After                                                                                                                |
| ---------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| `git-perf` built locally from `npins/sources.json` via `pkgs/git-perf.nix`                                             | `git-perf` consumed directly from `pkgs.git-perf` in `NixOS/nixpkgs` with `npins/` removed                           |
| `perf-record` strips `<properties>`, `<system-out>`, and `<system-err>` with `xmlstarlet`, guarded by a 3-state canary | `perf-record` pipes JUnit XML directly to `git perf import junit -` with no `xmlstarlet` dependency or canary script |

**Scope:** Refactor / consolidation · Target `nhooey/nix-perf` · Triggered independently by upstream merges in `kaihowl/git-perf` and `NixOS/nixpkgs`.

## Desired state

- `nhooey/nix-perf` consumes `pkgs.git-perf` directly from `NixOS/nixpkgs` with `npins/` and `pkgs/git-perf.nix` removed.
- `scripts/perf-record.sh` imports standard JUnit XML containing `<properties>`, `<system-out>`, and `<system-err>` directly into `git perf import junit -` without `xmlstarlet` normalization or the temporary canary check.
- `README.md` and `docs/architecture.md` reflect direct `pkgs.git-perf` consumption and direct JUnit import with zero references to retired workarounds.

### Check

- `checks.<system>.git-perf-junit-canary` exits `1` (`fixed`) against the updated `git-perf` release, after which removing `xmlstarlet` stripping and the canary keeps `nix flake check` and `nix flake check ./dev` green (including `wrappers-smoke` importing `tests/fixtures/junit-with-properties.xml` directly).
- `nix eval .#packages.<system>.git-perf.meta.position` resolves into `nixpkgs`, zero files remain under `npins/` or `pkgs/git-perf.nix`, and `nix fmt`, `nix flake check`, and `nix flake check ./dev` pass.

## Scope boundaries

### Non-Goals

- **Helper runtime rewrites:** Rewriting shell and `.jq` helpers in Rust or another compiled language is outside this cleanup plan.
- **Benchmarking feature changes:** Adding metrics, `bench-*` flags, or `gitPerf` workflow options belongs in dedicated feature plans.
- **Carrying a patched `git-perf` fork:** Upstream fixes land in `kaihowl/git-perf` rather than custom patches inside `pkgs/git-perf.nix`.

### Rabbit Holes

> [!WARNING]
> Do not delete `xmlstarlet` normalization before `scripts/check-git-perf-junit-workaround.sh` exits `1`, or `perf-record` will break on standard JUnit XML containing `<properties>`, `<system-out>`, or `<system-err>`.
> Do not remove `npins/sources.json` before `pkgs.git-perf` reaches the pinned `nixos-unstable` revision in `flake.lock`, or evaluations will fail on missing `pkgs.git-perf`.

## Architecture and domains

```mermaid
flowchart LR
  JUnitPR["Upstream PR: kaihowl/git-perf junit_xml.rs"] --> Canary["git-perf-junit-canary exits 1"]
  Canary --> DropXml["Remove xmlstarlet filter and canary"]
  NixpkgsPR["Upstream PR: NixOS/nixpkgs pkgs/by-name/gi/git-perf"] --> Unstable["nixos-unstable includes pkgs.git-perf"]
  Unstable --> DropNpins["Remove npins and pkgs/git-perf.nix"]
```

| Deliverable                                  | Owns                                                                                             | Leaf                                                                                                                       |
| -------------------------------------------- | ------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------- |
| Upstream `git-perf` pin and JUnit retirement | Upstream PR triggers, `xmlstarlet` and canary deletion, `npins` and `pkgs/git-perf.nix` deletion | [Retire upstream git-perf pin and JUnit workaround](01%20Retire%20upstream%20git-perf%20pin%20and%20JUnit%20workaround.md) |

- **Decisions and reuse verification:** [`_1-decisions.md`](_1-decisions.md)
- **Repository architecture:** [`docs/architecture.md`](../../docs/architecture.md)
