#!/usr/bin/env bash
set -euo pipefail

action="${1:-pull}"
if [[ $# -gt 0 ]]; then
  shift
fi

case "${action}" in
  pull)
    exec git perf pull "$@"
    ;;
  push)
    exec git perf push "$@"
    ;;
  both)
    git perf pull
    exec git perf push "$@"
    ;;
  -h | --help | help)
    cat <<'EOF'
Usage: perf-sync [pull|push|both] [git-perf-args...]

Opt-in synchronization of `refs/notes/perf-v3` with the configured git remote.
Defaults to `pull`.
EOF
    exit 0
    ;;
  *)
    printf 'Unknown perf-sync action: %s (expected pull, push, or both)\n' "${action}" >&2
    exit 2
    ;;
esac
