#!/usr/bin/env bash
set -euo pipefail

project="${NIX_PERF_PROJECT:-nix-project}"
renderer="${NIX_PERF_FLAMEGRAPH_RENDERER:-inferno}"
attr="${NIX_PERF_EVAL_ATTR:-}"
out_dir=""

usage() {
  cat <<'EOF'
Usage: bench-eval-flamegraph [--out-dir <dir>] [--attr <flake-attr>]

Profile Nix flake evaluation with `--eval-profiler flamegraph` and render
`<run-dir>/eval.svg` via `inferno-flamegraph` (or `flamegraph.pl`).
EOF
}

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
    --attr)
      attr="$2"
      shift 2
      ;;
    --attr=*)
      attr="${1#--attr=}"
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      printf 'Unknown argument: %s\n' "$1" >&2
      exit 2
      ;;
  esac
done

system="$(nix eval --impure --raw --expr builtins.currentSystem)"
if [[ -z ${attr} ]]; then
  attr=".#checks.${system}"
fi

if [[ -n ${out_dir} ]]; then
  mkdir -p "${out_dir}"
  run_dir="$(cd "${out_dir}" && pwd -P)"
else
  cache_base="${NIX_PERF_CACHE_DIR:-${XDG_CACHE_HOME:-${HOME}/.cache}/${project}}/bench"
  mkdir -p "${cache_base}"
  ts="$(date -u +%Y%m%dT%H%M%SZ)"
  run_dir="$(mktemp -d "${cache_base}/${ts}-eval-XXXXXX")"
fi

folded_file="${run_dir}/eval.folded"
svg_file="${run_dir}/eval.svg"

nix eval --no-eval-cache \
  --eval-profiler flamegraph \
  --eval-profile-file "${folded_file}" \
  --apply builtins.attrNames \
  "${attr}" >/dev/null

title="${project} Nix evaluation (${attr})"
case "${renderer}" in
  inferno)
    inferno-flamegraph --title "${title}" <"${folded_file}" >"${svg_file}"
    ;;
  flamegraph)
    flamegraph.pl --title "${title}" "${folded_file}" >"${svg_file}"
    ;;
  *)
    printf 'Unknown flamegraph renderer: %s\n' "${renderer}" >&2
    exit 2
    ;;
esac

printf 'Folded profile: %s\n' "${folded_file}"
printf 'Flamegraph SVG: %s\n' "${svg_file}"
printf 'Run directory:  %s\n' "${run_dir}"
