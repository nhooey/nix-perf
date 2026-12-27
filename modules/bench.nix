{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.bench;

  baseEnv = {
    NIX_PERF_PROJECT = config.projectName;
  }
  // lib.optionalAttrs (config.cacheDir != null) {
    NIX_PERF_CACHE_DIR = config.cacheDir;
  };

  benchBuildWrapper = pkgs.writeShellApplication {
    name = cfg.build.commandName;
    runtimeInputs = [
      cfg.build.package
      pkgs.coreutils
      pkgs.jq
    ];
    runtimeEnv = baseEnv // {
      NIX_PERF_EVAL_WORKERS = toString cfg.build.evalWorkers;
      NIX_PERF_EVAL_MAX_MEMORY_SIZE = toString cfg.build.evalMaxMemorySize;
      NIX_PERF_BUILD_GROUPS = lib.concatStringsSep " " cfg.build.groups;
      NIX_PERF_BENCH_BUILD_MERGE_JQ = "${../scripts/bench-build-merge.jq}";
      NIX_PERF_BENCH_BUILD_RANK_JQ = "${../scripts/bench-build-rank.jq}";
    };
    text = builtins.readFile ../scripts/bench-build.sh;
  };

  benchEvalFlamegraphWrapper = pkgs.writeShellApplication {
    name = cfg.evalFlamegraph.commandName;
    runtimeInputs = [
      cfg.evalFlamegraph.flamegraphPackage
      pkgs.coreutils
    ];
    runtimeEnv =
      baseEnv
      // {
        NIX_PERF_FLAMEGRAPH_RENDERER = cfg.evalFlamegraph.renderer;
      }
      // lib.optionalAttrs (cfg.evalFlamegraph.defaultAttr != null) {
        NIX_PERF_EVAL_ATTR = cfg.evalFlamegraph.defaultAttr;
      };
    text = builtins.readFile ../scripts/bench-eval-flamegraph.sh;
  };

  benchVariantsWrapper = pkgs.writeShellApplication {
    name = cfg.variants.commandName;
    runtimeInputs = [
      cfg.variants.hyperfinePackage
      pkgs.coreutils
      pkgs.jq
    ];
    runtimeEnv = baseEnv // {
      NIX_PERF_CONFIG_FILE = "${config.build.configFile}";
      NIX_PERF_CLOSURES_JQ = "${../scripts/bench-variants-closures.jq}";
      NIX_PERF_WARMUP = toString cfg.variants.warmup;
    };
    text = builtins.readFile ../scripts/bench-variants.sh;
  };

  variantPackageType = lib.types.submodule {
    options = {
      attr = lib.mkOption {
        type = lib.types.str;
        description = "Flake output attribute name (string only, never a derivation) built via .#<attr>.";
      };

      bin = lib.mkOption {
        type = lib.types.str;
        description = "Binary name under <store-path>/bin/ invoked by hyperfine.";
      };

      systems = lib.mkOption {
        type = lib.types.nullOr (lib.types.listOf lib.types.str);
        default = null;
        description = "Optional list of Nix systems where this variant is built; null enables all systems.";
      };
    };
  };

  extraRunnerType = lib.types.submodule {
    options = {
      command = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        description = "Command prefix tokens prepended to each workload's args.";
      };
    };
  };

  workloadType = lib.types.submodule {
    options = {
      args = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "CLI arguments passed to each runner; {outDir} expands to an ephemeral output directory.";
      };
    };
  };
in
{
  options.bench = {
    enable = lib.mkEnableOption "Nix build/eval profiling and variant benchmarking commands";

    build = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable the bench-build nix-fast-build profiler command.";
      };

      package = lib.mkOption {
        type = lib.types.package;
        default = pkgs.nix-fast-build;
        description = "nix-fast-build package used by bench-build.";
      };

      evalWorkers = lib.mkOption {
        type = lib.types.ints.positive;
        default = 2;
        description = "Default number of nix-fast-build evaluation workers.";
      };

      evalMaxMemorySize = lib.mkOption {
        type = lib.types.ints.positive;
        default = 2048;
        description = "Default maximum memory per evaluation worker in MiB.";
      };

      groups = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "packages"
          "checks"
        ];
        description = "Flake output groups profiled by bench-build.";
      };

      commandName = lib.mkOption {
        type = lib.types.str;
        default = "bench-build";
        description = "Executable and devshell command name for build profiling.";
      };
    };

    evalFlamegraph = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable the bench-eval-flamegraph Nix evaluation profiler command.";
      };

      flamegraphPackage = lib.mkOption {
        type = lib.types.package;
        default = pkgs.inferno;
        description = "Flamegraph renderer package (defaults to pkgs.inferno; override with pkgs.flamegraph if desired).";
      };

      renderer = lib.mkOption {
        type = lib.types.enum [
          "inferno"
          "flamegraph"
        ];
        default = "inferno";
        description = "Flamegraph renderer CLI to invoke (inferno-flamegraph or flamegraph.pl).";
      };

      defaultAttr = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Default flake attribute to evaluate (null defaults to .#checks.<system>).";
      };

      commandName = lib.mkOption {
        type = lib.types.str;
        default = "bench-eval-flamegraph";
        description = "Executable and devshell command name for evaluation flamegraph profiling.";
      };
    };

    variants = {
      enable = lib.mkEnableOption "Parameterized runtime and closure variant benchmarking via hyperfine";

      hyperfinePackage = lib.mkOption {
        type = lib.types.package;
        default = pkgs.hyperfine;
        description = "hyperfine package used by bench-variants.";
      };

      commandName = lib.mkOption {
        type = lib.types.str;
        default = "bench-variants";
        description = "Executable and devshell command name for variant benchmarking.";
      };

      warmup = lib.mkOption {
        type = lib.types.ints.unsigned;
        default = 3;
        description = "Default number of hyperfine warmup runs.";
      };

      packages = lib.mkOption {
        type = lib.types.attrsOf variantPackageType;
        default = { };
        description = "Named flake package variants (flake attribute strings only, never derivations).";
      };

      extraRunners = lib.mkOption {
        type = lib.types.attrsOf extraRunnerType;
        default = { };
        description = "Additional non-Nix command runners benchmarked alongside built variants.";
      };

      workloads = lib.mkOption {
        type = lib.types.attrsOf workloadType;
        default = { };
        description = "Named CLI workloads executed across all configured runners.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    build = {
      packages =
        lib.optional cfg.build.enable benchBuildWrapper
        ++ lib.optional cfg.evalFlamegraph.enable benchEvalFlamegraphWrapper
        ++ lib.optional cfg.variants.enable benchVariantsWrapper;

      devshellCommands =
        lib.optional cfg.build.enable {
          name = cfg.build.commandName;
          category = config.devShell.category;
          help = "Profile Nix eval and build durations with nix-fast-build";
          package = benchBuildWrapper;
        }
        ++ lib.optional cfg.evalFlamegraph.enable {
          name = cfg.evalFlamegraph.commandName;
          category = config.devShell.category;
          help = "Generate a Nix evaluation flamegraph SVG";
          package = benchEvalFlamegraphWrapper;
        }
        ++ lib.optional cfg.variants.enable {
          name = cfg.variants.commandName;
          category = config.devShell.category;
          help = "Benchmark variant closures and CLI startup latencies with hyperfine";
          package = benchVariantsWrapper;
        };
    };
  };
}
