# Architecture

`nix-perf` is a self-contained flake library for Nix benchmarking and commit-linked `git-perf` historical statistics.
Its design prioritizes three constraints:

- **Minimal downstream lock footprint:** root `flake.nix` depends only on `nixpkgs`, keeping framework and third-party source pins out of consumer `flake.lock` graphs.
- **Lightweight store closures:** helper wrappers and default shells stay small across macOS and Linux.
- **Zero-patch upstream dependencies:** temporary upstream workarounds stay isolated behind automatic fallbacks and retirement checks.

## Minimal root flake and dual module API

Root `flake.nix` declares `nixpkgs` as its sole flake input.
Development-only inputs (`flake-parts`, `systems`, `numtide/devshell`, and `numtide/treefmt-nix`) live inside `dev/flake.nix`, keeping downstream `flake.lock` graphs free of framework or formatting dependencies.

Following the dual-API pattern of `numtide/treefmt-nix` and `nix-community/nix-unit`, `flake.nix` exposes both framework-agnostic evaluation and `flake-parts` modules from the same module tree:

| Entry point                                                   | Consumer style                                       | Behavior                                                                                                                                              |
| ------------------------------------------------------------- | ---------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| [`lib.evalModule` / `lib.submoduleWith`](../flake.nix)        | Plain flakes, `numtide/blueprint`, custom evaluators | Evaluates `modules/default.nix` with `pkgs` and returns `config.build.{packages, devShell, devshellCommands, configFile}`.                            |
| [`flakeModule` / `flakeModules.default`](../flake-module.nix) | `flake-parts`                                        | Exposes `perSystem.nixPerf` with both `bench` and `gitPerf` sub-modules and wires `devshells.${cfg.devShell.name}` when `numtide/devshell` is loaded. |
| [`flakeModules.bench`](../flake-module.nix)                   | `flake-parts`                                        | Loads only `modules/common.nix` and `modules/bench.nix` for build, evaluation flamegraph, and variant benchmarking.                                   |
| [`flakeModules.git-perf`](../flake-module.nix)                | `flake-parts`                                        | Loads only `modules/common.nix` and `modules/git-perf.nix` for commit-linked `git-perf` stats workflows.                                              |

`modules.flake.{default, bench, git-perf}` aliases `flakeModules.*` to match the standard Nix flake module output convention.

### Co-locating `bench` and `git-perf`

Both orthogonal sub-modules live in a single repository because the `bench-*` producers (`nfb.json`, `closures.json`, `hyperfine-*.json`) and the `perf-record` importer share one tight JSON contract.
Keeping producer and consumer scripts together lets `tests/checks.nix` verify both sides against shared offline fixtures in `tests/fixtures/`.

### Language-agnostic hooks and lazy variant references

- **`gitPerf.junit.command`:** `perf-record` invokes any user-configured test runner with `gitPerf.junit.outFlag` (supporting Rust `cargo nextest`, Python `pytest`, Clojure Kaocha, or custom wrappers) rather than embedding language-specific test runners in `nix-perf`.
- **String-only variant attrs:** `bench.variants.packages.<name>.attr` accepts flake attribute strings rather than derivations so shell activation and evaluation stay lazy across source edits without forcing variant builds.

## Isolating `kaihowl/git-perf` with `npins`

`pkgs/git-perf.nix` packages `kaihowl/git-perf` (`v0.22.0`) using a source pinned in `npins/sources.json`, with `doCheck = false` because upstream Rust tests spawn temporary Git repositories and local HTTP servers incompatible with sandboxed Nix builds.
`flake.nix` and `modules/git-perf.nix` resolve `pkgs.git-perf` first and fall back to the local derivation (`pkgs.git-perf or selfPackages.git-perf`), so upstream `NixOS/nixpkgs` packaging takes precedence automatically once available.

Pinning `kaihowl/git-perf` via `npins/sources.json` instead of a `flake = false` input in `flake.nix` prevents a transient third-party source node from leaking into every downstream consumer's `flake.lock`.

## Helper runtime and macOS closure weight

All command helpers are thin `pkgs.writeShellApplication` wrappers backed by standalone `.jq` programs under `scripts/` rather than inline shell strings or a heavy scripting runtime.
Empirical `aarch64-darwin` closure measurements (`nix path-info -Sh`) motivate this choice:

| Runtime candidate         | `aarch64-darwin` closure             | Trade-off                                                                                                                                   |
| ------------------------- | ------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------- |
| `bash` + standalone `.jq` | ~3.8 MiB                             | Served from `cache.nixos.org`, zero compilation, clean `nix path-info --json -S` and JSON handling.                                         |
| `pkgs.babashka-unwrapped` | 73.9 MiB                             | Native GraalVM binary (wrapped `pkgs.babashka` grows to 433.2 MiB due to a 338.6 MiB JDK 21), unexpected runtime for non-Clojure consumers. |
| Stdlib Python 3           | 1.3 GiB                              | Pulls `clang-wrapper` and Apple SDK 14.4 on macOS.                                                                                          |
| Compiled Rust CLI         | Small binary, build-time Cargo graph | Clean long-term target, but disproportionate build and crate maintenance for ~350 lines of orchestration glue.                              |

Keeping the helper implementation behind the stable Nix option contract (`nixPerf.bench.*`, `nixPerf.gitPerf.*`, and `config.build.*`) allows swapping in a compiled binary later without changing consumer configurations.

## Evaluation flamegraphs with `pkgs.inferno`

`scripts/bench-eval-flamegraph.sh` profiles flake evaluation with native `nix eval --no-eval-cache --eval-profiler flamegraph` instead of legacy `trace-function-calls` parsing and vendored Python scripts.
The default SVG renderer is `pkgs.inferno` (`inferno-flamegraph`) rather than `pkgs.flamegraph` (`flamegraph.pl`), avoiding a `pkgs.perl` runtime dependency.
Consumers that prefer `flamegraph.pl` can override `bench.evalFlamegraph.flamegraphPackage` and set `bench.evalFlamegraph.renderer = "flamegraph"`.

## JUnit XML normalization and 3-state retirement canary

`kaihowl/git-perf` `v0.22.0` defines `#[serde(rename = "$value", default)] testcase: Vec<TestCase>` in `git_perf/src/parsers/junit_xml.rs`, which causes `git perf import junit` to reject standard JUnit XML containing `<properties>`, `<system-out>`, or `<system-err>`.

Rather than stripping XML tags with fragile regular expressions or carrying a patched fork of `git-perf`, `scripts/perf-record.sh` runs structural XPath deletion via `xmlstarlet ed -d '//properties | //system-out | //system-err'` when `gitPerf.junit.normalizeXml` is enabled (the default).

`checks.<system>.git-perf-junit-canary` executes `scripts/check-git-perf-junit-workaround.sh` against `tests/fixtures/junit-with-properties.xml` inside an isolated temporary Git repository during `nix flake check` with three explicit exit states:

| Exit code | State          | Meaning                                                                                                                                                         |
| --------- | -------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `0`       | `still-broken` | `git perf import junit` fails with a deserialization error; the `xmlstarlet` workaround remains required.                                                       |
| `1`       | `fixed`        | Upstream `git-perf` accepts `<properties>`, `<system-out>`, and `<system-err>`; fail the check to trigger deleting the `xmlstarlet` filter and canary together. |
| `2`       | `inconclusive` | Missing binary, missing fixture, or unexpected error; fail loudly instead of masking probe failures.                                                            |

## Opt-in `bench` devshell default

`nixPerf.devShell.name` defaults to `"bench"` rather than `"default"`.
`nix-fast-build` carries a ~1.4 GiB closure on `aarch64-darwin`, so placing benchmarking commands in a dedicated `bench` devshell keeps everyday `direnv` activation fast and lightweight.
`flake-module.nix` only populates `devshells.${cfg.devShell.name}` when `numtide/devshell` is present (`options ? devshells`).

Consumers have three ways to control shell placement:

- **Dedicated `bench` shell (default):** enter `nix develop .#bench` when running benchmarks while keeping `devshells.default` free of `nix-fast-build`.
- **Single default shell:** set `nixPerf.devShell.name = "default"` when `bench-*` and `perf-*` belong in the primary development shell.
- **Split shell wiring:** evaluate `lib.evalModule` separately or wire `config.build.packages` and `config.build.devshellCommands` directly to keep lightweight `perf-*` commands in `default` and `bench-build` in `bench`.
