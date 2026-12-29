# nix-perf

Shareable Nix benchmarking, evaluation flamegraph profiling, and commit-linked `git-perf` historical stats library.

Root `flake.nix` depends only on `nixpkgs` (zero `flake-parts`, `devshell`, `treefmt-nix`, or third-party `git-perf-src` lock nodes for downstream consumers).
`kaihowl/git-perf` is pinned via `npins/sources.json` until `pkgs.git-perf` lands in `nixpkgs`, preferring `pkgs.git-perf` automatically when present.

## Quick start (zero-config apps)

Run build profiling, evaluation flamegraphs, or `git-perf` inspection directly against any flake repository:

```bash
nix run github:nhooey/nix-perf#bench-build -- --help
nix run github:nhooey/nix-perf#bench-eval-flamegraph -- --help
nix run github:nhooey/nix-perf#perf-audit -- --help
nix run github:nhooey/nix-perf#perf-report -- --help
nix run github:nhooey/nix-perf#perf-sync -- --help
```

## Usage with `flake-parts`

Import `nix-perf.flakeModule` (or orthogonal `nix-perf.flakeModules.{bench, git-perf}` / `nix-perf.modules.flake.*`) inside your `dev/` partition:

```nix
{
  perSystem = _: {
    devshells.bench.name = "my-app-bench";

    nixPerf = {
      enable = true;
      projectName = "my-app";
      devShell.name = "bench"; # Or "default"

      bench.variants = {
        enable = true;
        packages.app-jvm = {
          attr = "my-app-jvm";
          bin = "my-app";
        };
        workloads.help.args = [ "--help" ];
      };

      gitPerf = {
        enable = true;
        junit.command = "tests-junit";
      };
    };
  };
}
```

Pass flake attribute strings (`{ attr = "my-app-jvm"; bin = "my-app"; }`) to `nixPerf.bench.variants.packages` rather than package derivations so everyday `direnv` evaluation stays instant across source edits.

## Usage without `flake-parts`

Evaluate the module directly with `lib.evalModule` or `lib.submoduleWith` and consume the framework-agnostic `build.{packages, devShell, devshellCommands, configFile}` outputs:

```nix
let
  perfEval = nix-perf.lib.evalModule pkgs {
    enable = true;
    projectName = "my-app";
    gitPerf.enable = true;
  };
in
perfEval.config.build.devShell
```

## Commands

| Command                 | Sub-module | Purpose                                                                                                   |
| ----------------------- | ---------- | --------------------------------------------------------------------------------------------------------- |
| `bench-build`           | `bench`    | Runs `nix-fast-build --no-nom` across configured output groups, merges `nfb.json`, and ranks durations.   |
| `bench-eval-flamegraph` | `bench`    | Runs `nix eval --no-eval-cache --eval-profiler flamegraph` and renders SVG via `inferno-flamegraph`.      |
| `bench-variants`        | `bench`    | Builds configured variant attrs, measures `nix path-info --json -S` closures, and runs `hyperfine`.       |
| `perf-record`           | `gitPerf`  | Imports JUnit XML (normalized with `xmlstarlet`), `hyperfine-*.json`, `closures.json`, and `nfb.json`.    |
| `perf-audit`            | `gitPerf`  | Runs `git perf audit` (defaulting to `-f '.*'` when no selector is provided).                             |
| `perf-report`           | `gitPerf`  | Renders self-contained HTML trend charts via `git perf report` under `$XDG_CACHE_HOME/<project>/stats/`.  |
| `perf-sync`             | `gitPerf`  | Opt-in `pull`, `push`, or `both` sync for `refs/notes/perf-v3`.                                           |

## Architecture

See [docs/architecture.md](docs/architecture.md) for the architectural design rationale and closure trade-offs behind `nix-perf`.

## Verification

```bash
nix fmt
nix flake check
nix flake check ./dev
```
