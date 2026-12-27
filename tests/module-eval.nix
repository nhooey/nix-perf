{
  lib,
  pkgs,
  self,
}:
let
  disabledEval = self.lib.evalModule pkgs { };

  benchOnlyEval = self.lib.evalModule pkgs {
    enable = true;
    projectName = "sample-app";
    bench.variants = {
      enable = true;
      packages = {
        app-jvm = {
          attr = "sample-app-jvm";
          bin = "sample-app";
        };
        app-native = {
          attr = "sample-app-native";
          bin = "sample-app";
          systems = [
            "aarch64-darwin"
            "x86_64-linux"
          ];
        };
      };
      extraRunners.cli-dev.command = [
        "echo"
        "dev"
      ];
      workloads.help.args = [ "--help" ];
    };
  };

  fullEval = self.lib.evalModule pkgs {
    enable = true;
    projectName = "sample-app";
    devShell.name = "bench";
    bench.variants = {
      enable = true;
      packages.app-jvm = {
        attr = "sample-app-jvm";
        bin = "sample-app";
      };
      workloads.help.args = [ "--help" ];
    };
    gitPerf = {
      enable = true;
      junit.command = "tests-junit";
    };
  };

  submoduleEval = self.lib.submoduleWith {
    inherit pkgs;
    modules = [
      {
        projectName = "sub-app";
        gitPerf.enable = true;
      }
    ];
  };

  # Test flake-parts integration (default, bench, git-perf) including
  # conditional numtide/devshell auto-wiring without pulling flake-parts.
  mockFlakePartsLib = {
    mkPerSystemOption =
      f:
      lib.mkOption {
        type = lib.types.submoduleWith {
          modules = [
            f
            {
              options.devshells = lib.mkOption {
                type = lib.types.attrsOf (
                  lib.types.submodule {
                    options = {
                      packages = lib.mkOption {
                        type = lib.types.listOf lib.types.package;
                        default = [ ];
                      };
                      commands = lib.mkOption {
                        type = lib.types.listOf (lib.types.attrsOf lib.types.anything);
                        default = [ ];
                      };
                    };
                  }
                );
                default = { };
              };
            }
          ];
          specialArgs = {
            inherit pkgs;
            system = pkgs.stdenv.hostPlatform.system;
          };
        };
        default = { };
      };
  };

  evalFlakeModule =
    flakeMod: perSystemCfg:
    lib.evalModules {
      modules = [
        (flakeMod { flake-parts-lib = mockFlakePartsLib; })
        { perSystem = perSystemCfg; }
      ];
    };

  fpDefaultEval = evalFlakeModule self.flakeModules.default {
    nixPerf = {
      enable = true;
      projectName = "fp-app";
      devShell.name = "bench";
      gitPerf.enable = true;
    };
  };

  fpBenchEval = evalFlakeModule self.flakeModules.bench {
    nixPerf = {
      projectName = "fp-bench";
      bench.enable = true;
    };
  };

  fpGitPerfEval = evalFlakeModule self.flakeModules.git-perf {
    nixPerf = {
      projectName = "fp-perf";
      gitPerf.enable = true;
    };
  };

  sorted = lib.sort lib.lessThan;
  benchCommandNames = sorted (map (c: c.name) benchOnlyEval.config.build.devshellCommands);
  fullCommandNames = sorted (map (c: c.name) fullEval.config.build.devshellCommands);
  subCommandNames = sorted (map (c: c.name) submoduleEval.config.build.devshellCommands);
  fpDefaultBenchCommands = sorted (
    map (c: c.name) fpDefaultEval.config.perSystem.devshells.bench.commands
  );
  fpBenchCommands = sorted (map (c: c.name) fpBenchEval.config.perSystem.devshells.bench.commands);
  fpGitPerfCommands = sorted (
    map (c: c.name) fpGitPerfEval.config.perSystem.devshells.bench.commands
  );

  assertions = [
    {
      name = "disabled-produces-no-packages";
      ok = disabledEval.config.build.packages == [ ];
    }
    {
      name = "disabled-produces-no-commands";
      ok = disabledEval.config.build.devshellCommands == [ ];
    }
    {
      name = "bench-only-commands";
      ok =
        benchCommandNames == [
          "bench-build"
          "bench-eval-flamegraph"
          "bench-variants"
        ];
    }
    {
      name = "full-commands";
      ok =
        fullCommandNames == [
          "bench-build"
          "bench-eval-flamegraph"
          "bench-variants"
          "perf-audit"
          "perf-record"
          "perf-report"
          "perf-sync"
        ];
    }
    {
      name = "submodule-git-perf-only";
      ok =
        subCommandNames == [
          "perf-audit"
          "perf-record"
          "perf-report"
          "perf-sync"
        ];
    }
    {
      name = "default-devshell-name-is-bench";
      ok = fullEval.config.devShell.name == "bench";
    }
    {
      name = "config-file-preserves-string-context";
      ok = builtins.hasContext "${benchOnlyEval.config.build.configFile}";
    }
    {
      name = "devshell-derivation-preserves-context";
      ok = builtins.hasContext "${fullEval.config.build.devShell}";
    }
    {
      name = "flake-module-default-wires-bench-devshell";
      ok =
        fpDefaultBenchCommands == [
          "bench-build"
          "bench-eval-flamegraph"
          "perf-audit"
          "perf-record"
          "perf-report"
          "perf-sync"
        ];
    }
    {
      name = "flake-module-default-does-not-touch-default-devshell";
      ok = !(fpDefaultEval.config.perSystem.devshells ? default);
    }
    {
      name = "flake-module-bench-orthogonal";
      ok =
        fpBenchCommands == [
          "bench-build"
          "bench-eval-flamegraph"
        ];
    }
    {
      name = "flake-module-git-perf-orthogonal";
      ok =
        fpGitPerfCommands == [
          "perf-audit"
          "perf-record"
          "perf-report"
          "perf-sync"
        ];
    }
  ];

  failures = builtins.filter (a: !a.ok) assertions;
in
assert lib.assertMsg (failures == [ ])
  "nix-perf module-eval failures: ${lib.concatMapStringsSep ", " (f: f.name) failures}";
{
  inherit
    benchOnlyEval
    disabledEval
    fullEval
    submoduleEval
    ;
  passed = map (a: a.name) assertions;
}
