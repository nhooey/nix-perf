{
  config,
  lib,
  pkgs,
  ...
}:
{
  options = {
    projectName = lib.mkOption {
      type = lib.types.str;
      default = "nix-project";
      description = "Project name used for XDG cache subdirectories and flamegraph titles.";
    };

    cacheDir = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional explicit cache root directory overriding $XDG_CACHE_HOME/<projectName>.";
    };

    devShell = {
      name = lib.mkOption {
        type = lib.types.str;
        default = "bench";
        description = "Attribute name under perSystem devshells when numtide/devshell is loaded.";
      };

      category = lib.mkOption {
        type = lib.types.str;
        default = "bench";
        description = "Default devshell command category for benchmarking commands.";
      };
    };

    build = {
      packages = lib.mkOption {
        type = lib.types.listOf lib.types.package;
        default = [ ];
        description = "All enabled nix-perf wrapper and runtime packages.";
      };

      devshellCommands = lib.mkOption {
        type = lib.types.listOf (lib.types.attrsOf lib.types.anything);
        default = [ ];
        description = "Devshell command definitions compatible with numtide/devshell.";
      };

      devShell = lib.mkOption {
        type = lib.types.package;
        readOnly = true;
        default = pkgs.mkShell {
          name = "${config.projectName}-${config.devShell.name}";
          packages = config.build.packages;
        };
        description = "Framework-agnostic mkShell containing all enabled nix-perf packages.";
      };

      configFile = lib.mkOption {
        type = lib.types.package;
        readOnly = true;
        default = pkgs.writeText "${config.projectName}-nix-perf-config.json" (
          builtins.toJSON {
            projectName = config.projectName;
            variants = {
              packages = config.bench.variants.packages or { };
              extraRunners = config.bench.variants.extraRunners or { };
              workloads = config.bench.variants.workloads or { };
            };
          }
        );
        description = "Generated JSON configuration file consumed by bench-variants.";
      };
    };
  };
}
