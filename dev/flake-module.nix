{
  inputs,
  ...
}:
{
  imports = [
    inputs.devshell.flakeModule
    inputs.treefmt-nix.flakeModule
  ];

  perSystem =
    {
      pkgs,
      ...
    }:
    {
      treefmt = {
        projectRootFile = "flake.nix";
        programs = {
          nixfmt.enable = true;
          prettier = {
            enable = true;
            includes = [
              "*.md"
              "*.yaml"
              "*.yml"
            ];
          };
          shellcheck.enable = true;
          shfmt = {
            enable = true;
            indent_size = 2;
          };
        };
      };

      devshells.default = {
        name = "nix-perf-dev";
        motd = "nix-perf-dev — run 'menu' to list commands.";
        packages = [
          pkgs.jq
          pkgs.npins
          pkgs.xmlstarlet
        ];
      };
    };
}
