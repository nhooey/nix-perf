#!/usr/bin/env bash
set -euo pipefail

project="${NIX_PERF_PROJECT:-nix-project}"
out_dir=""
extra_args=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out-dir)
      out_dir="$2"
      shift 2
      ;;
    --out-dir=*)
      out_dir="${1#--out-dir=}"
      shift
      ;;
    -h | --help)
      cat <<'EOF'
Usage: perf-report [--out-dir <dir>] [git-perf-report-args...]

Render self-contained HTML trend charts via `git perf report` into
`${XDG_CACHE_HOME:-$HOME/.cache}/<project>/stats/<run-id>/perf-report.html`.
EOF
      exit 0
      ;;
    *)
      extra_args+=("$1")
      shift
      ;;
  esac
done

if [[ -n ${out_dir} ]]; then
  mkdir -p "${out_dir}"
  run_dir="$(cd "${out_dir}" && pwd -P)"
else
  cache_base="${NIX_PERF_CACHE_DIR:-${XDG_CACHE_HOME:-${HOME}/.cache}/${project}}/stats"
  mkdir -p "${cache_base}"
  ts="$(date -u +%Y%m%dT%H%M%SZ)"
  run_dir="$(mktemp -d "${cache_base}/${ts}-report-XXXXXX")"
fi

report_file="${run_dir}/perf-report.html"
git perf report -o "${report_file}" "${extra_args[@]}"
printf 'Wrote performance report to %s\n' "${report_file}"
