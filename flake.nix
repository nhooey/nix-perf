{
  description = "Shareable Nix benchmarking, evaluation flamegraph profiling, and git-perf historical stats library";

  inputs = {
    # Rolling unstable for current nix-fast-build, hyperfine, inferno, and Rust toolchain.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;
      supportedSystems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-darwin"
        "x86_64-linux"
      ];
      forAllSystems =
        f:
        lib.genAttrs supportedSystems (
          system:
          f {
            inherit system;
            pkgs = nixpkgs.legacyPackages.${system};
          }
        );

      mkSubmoduleWith =
        {
          pkgs,
          modules ? [ ],
          specialArgs ? { },
        }:
        lib.evalModules {
          modules = [
            ./modules/default.nix
          ]
          ++ modules;
          specialArgs = {
            inherit pkgs;
            selfPackages = self.packages.${pkgs.stdenv.hostPlatform.system} or { };
          }
          // specialArgs;
        };

      evalModule =
        pkgs: module:
        mkSubmoduleWith {
          inherit pkgs;
          modules = [ module ];
        };

      flakeModules = {
        default = import ./flake-module.nix {
          inherit self;
          mode = "default";
        };
        bench = import ./flake-module.nix {
          inherit self;
          mode = "bench";
        };
        git-perf = import ./flake-module.nix {
          inherit self;
          mode = "git-perf";
        };
      };
    in
    {
      lib = {
        inherit evalModule;
        submoduleWith = mkSubmoduleWith;
      };

      flakeModule = flakeModules.default;
      inherit flakeModules;
      modules.flake = flakeModules;

      packages = forAllSystems (
        { pkgs, ... }:
        let
          gitPerf = import ./pkgs/git-perf.nix {
            inherit lib pkgs;
          };
          standaloneEval = evalModule pkgs {
            enable = true;
            gitPerf = {
              enable = true;
              package = pkgs.git-perf or gitPerf;
            };
          };
          byName = lib.listToAttrs (
            map (pkg: {
              name = pkg.name;
              value = pkg;
            }) standaloneEval.config.build.packages
          );
        in
        {
          default = gitPerf;
          git-perf = gitPerf;
          inherit (byName)
            bench-build
            bench-eval-flamegraph
            perf-audit
            perf-report
            perf-sync
            ;
        }
      );

      apps = forAllSystems (
        { system, ... }:
        let
          pkgsFor = self.packages.${system};
          mkApp = name: description: {
            type = "app";
            program = "${pkgsFor.${name}}/bin/${name}";
            meta.description = description;
          };
        in
        {
          bench-build = mkApp "bench-build" "Profile Nix eval and build durations with nix-fast-build";
          bench-eval-flamegraph = mkApp "bench-eval-flamegraph" "Generate a Nix evaluation flamegraph SVG with inferno-flamegraph";
          perf-audit = mkApp "perf-audit" "Audit commit performance history with git-perf";
          perf-report = mkApp "perf-report" "Generate HTML performance trend reports with git-perf";
          perf-sync = mkApp "perf-sync" "Pull or push git-perf notes with the git remote";
        }
      );

      formatter = forAllSystems (
        { pkgs, ... }:
        pkgs.writeShellApplication {
          name = "nix-perf-fmt";
          runtimeInputs = [
            pkgs.findutils
            pkgs.git
            pkgs.nixfmt
          ];
          text = builtins.readFile ./scripts/fmt.sh;
        }
      );

      checks = forAllSystems (
        { pkgs, system }:
        import ./tests/checks.nix {
          inherit
            lib
            pkgs
            self
            system
            ;
        }
      );
    };
}
