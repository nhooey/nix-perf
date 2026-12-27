{
  lib,
  pkgs,
  self,
  system,
}:
let
  moduleEval = import ./module-eval.nix {
    inherit lib pkgs self;
  };
  gitPerfPkg = pkgs.git-perf or self.packages.${system}.git-perf;
in
{
  module-eval =
    pkgs.runCommand "nix-perf-module-eval"
      {
        passed = builtins.concatStringsSep "\n" moduleEval.passed;
      }
      ''
        printf '%s\n' "$passed" > "$out"
      '';

  jq-transforms =
    pkgs.runCommand "nix-perf-jq-transforms"
      {
        nativeBuildInputs = [
          pkgs.diffutils
          pkgs.jq
        ];
      }
      ''
        bash ${./test-jq-transforms.sh} ${../scripts} ${./fixtures}
        touch "$out"
      '';

  wrappers-smoke =
    pkgs.runCommand "nix-perf-wrappers-smoke"
      {
        nativeBuildInputs = moduleEval.fullEval.config.build.packages ++ [
          pkgs.git
        ];
      }
      ''
        bash ${./test-wrappers.sh} ${./fixtures}
        touch "$out"
      '';

  git-perf-junit-canary =
    pkgs.runCommand "nix-perf-git-perf-junit-canary"
      {
        nativeBuildInputs = [
          gitPerfPkg
          pkgs.git
        ];
      }
      ''
        bash ${../scripts/check-git-perf-junit-workaround.sh} ${./fixtures/junit-with-properties.xml}
        touch "$out"
      '';
}
