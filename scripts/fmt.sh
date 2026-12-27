#!/usr/bin/env bash
set -euo pipefail

if [[ $# -gt 0 ]]; then
  exec nixfmt "$@"
fi

git ls-files -z '*.nix' | xargs -0 nixfmt
