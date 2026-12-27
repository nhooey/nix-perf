#!/usr/bin/env bash
set -euo pipefail

fixtures_dir="${1:?usage: test-wrappers.sh <fixtures-dir>}"

for cmd in bench-build bench-eval-flamegraph bench-variants perf-record perf-audit perf-report perf-sync; do
  help_out="$("${cmd}" --help)"
  if [[ -z ${help_out} ]]; then
    printf 'empty --help output from %s\n' "${cmd}" >&2
    exit 1
  fi
done

tmp_repo="$(mktemp -d)"
trap 'rm -rf "${tmp_repo}"' EXIT

(
  cd "${tmp_repo}"
  git init -q -b master
  git config user.name "nix-perf-test"
  git config user.email "test@example.invalid"
  printf 'test\n' >README.md
  git add README.md
  git commit -q -m "Initial test commit"

  mkdir -p "${tmp_repo}/bench"
  cp "${fixtures_dir}/hyperfine-help.json" "${tmp_repo}/bench/hyperfine-help.json"

  record_out="$(perf-record --dry-run --skip-tests --junit "${fixtures_dir}/junit-with-properties.xml" --bench-dir "${tmp_repo}/bench" --out-dir "${tmp_repo}/out")"
  case "${record_out}" in
    *"Importing JUnit XML:"*"[dry-run] git perf add 452.1 -m cli.app-jvm.help_ms"*) ;;
    *)
      printf 'unexpected perf-record --dry-run output:\n%s\n' "${record_out}" >&2
      exit 1
      ;;
  esac
)

printf 'All wrapper smoke tests passed.\n'
