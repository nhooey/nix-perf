{
  lib,
  pkgs,
  gitPerfSrc ? (import ../npins).git-perf,
}:
pkgs.rustPlatform.buildRustPackage {
  pname = "git-perf";
  version = "0.22.0";
  src = gitPerfSrc;
  cargoLock.lockFile = "${gitPerfSrc}/Cargo.lock";
  cargoBuildFlags = [
    "-p"
    "git-perf"
  ];
  # Upstream tests spawn temporary git repositories and local HTTP servers.
  doCheck = false;

  meta = {
    description = "Track, plot, and statistically validate simple measurements using git-notes";
    homepage = "https://github.com/kaihowl/git-perf";
    license = lib.licenses.mit;
    mainProgram = "git-perf";
  };
}
