{
  config,
  lib,
  ...
}:
{
  imports = [
    ./common.nix
    ./bench.nix
    ./git-perf.nix
  ];

  options.enable = lib.mkEnableOption "Nix benchmarking and git-perf tooling";

  config = {
    bench.enable = lib.mkDefault config.enable;
  };
}
