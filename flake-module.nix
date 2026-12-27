{
  self,
  mode ? "default",
}:
{
  flake-parts-lib,
  ...
}:
let
  selectedModules =
    if mode == "bench" then
      [
        ./modules/common.nix
        ./modules/bench.nix
      ]
    else if mode == "git-perf" then
      [
        ./modules/common.nix
        ./modules/git-perf.nix
      ]
    else
      [ ./modules/default.nix ];
in
{
  options.perSystem = flake-parts-lib.mkPerSystemOption (
    {
      config,
      lib,
      options,
      pkgs,
      system,
      ...
    }:
    let
      cfg = config.nixPerf;
      isEnabled = (cfg.enable or false) || (cfg.bench.enable or false) || (cfg.gitPerf.enable or false);
      gitPerfPkgList = lib.optional (cfg.gitPerf.enable or false) cfg.gitPerf.package;
    in
    {
      options.nixPerf = lib.mkOption {
        type = lib.types.submoduleWith {
          modules = selectedModules;
          specialArgs = {
            inherit pkgs;
            selfPackages = self.packages.${system} or { };
          };
        };
        default = { };
        description = "Nix benchmarking, evaluation flamegraph profiling, and git-perf configuration.";
      };

      config = lib.mkIf isEnabled (
        lib.optionalAttrs (options ? devshells) {
          devshells.${cfg.devShell.name} = {
            packages = gitPerfPkgList;
            commands = cfg.build.devshellCommands;
          };
        }
      );
    }
  );
}
