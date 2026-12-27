#!/usr/bin/env bash
set -euo pipefail

has_selector=0
for arg in "$@"; do
  case "${arg}" in
    -m | --measurement | -m=* | --measurement=* | -f | --filter | -f=* | --filter=* | -h | --help)
      has_selector=1
      break
      ;;
  esac
done

if [[ ${has_selector} -eq 1 ]]; then
  exec git perf audit "$@"
else
  exec git perf audit -f '.*' "$@"
fi
