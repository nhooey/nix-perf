#!/usr/bin/env bash
set -euo pipefail

project="${NIX_PERF_PROJECT:-nix-project}"
eval_workers="${NIX_PERF_EVAL_WORKERS:-2}"
eval_max_memory_size="${NIX_PERF_EVAL_MAX_MEMORY_SIZE:-2048}"
groups_raw="${NIX_PERF_BUILD_GROUPS:-packages checks}"
merge_jq="${NIX_PERF_BENCH_BUILD_MERGE_JQ:?NIX_PERF_BENCH_BUILD_MERGE_JQ must be set}"
rank_jq="${NIX_PERF_BENCH_BUILD_RANK_JQ:?NIX_PERF_BENCH_BUILD_RANK_JQ must be set}"
out_dir=""

usage() {
  cat <<'EOF'
Usage: bench-build [options]

Profile Nix evaluation and build durations across flake output groups via
`nix-fast-build`, merge results into `nfb.json`, and rank durations with `jq`.

Options:
  --eval-workers <n>           Number of nix-fast-build eval workers
  --eval-max-memory-size <mb>  Max eval worker memory in MiB
  --groups <list>              Space-separated flake output groups (default: "packages checks")
  --out-dir <dir>              Output directory for benchmark artifacts
  -h, --help                   Show usage help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --eval-workers)
      eval_workers="$2"
      shift 2
      ;;
    --eval-workers=*)
      eval_workers="${1#--eval-workers=}"
      shift
      ;;
    --eval-max-memory-size)
      eval_max_memory_size="$2"
      shift 2
      ;;
    --eval-max-memory-size=*)
      eval_max_memory_size="${1#--eval-max-memory-size=}"
      shift
      ;;
    --groups)
      groups_raw="$2"
      shift 2
      ;;
    --groups=*)
      groups_raw="${1#--groups=}"
      shift
      ;;
    --out-dir)
      out_dir="$2"
      shift 2
      ;;
    --out-dir=*)
      out_dir="${1#--out-dir=}"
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

if [[ -n ${out_dir} ]]; then
  mkdir -p "${out_dir}"
  run_dir="$(cd "${out_dir}" && pwd -P)"
else
  cache_base="${NIX_PERF_CACHE_DIR:-${XDG_CACHE_HOME:-${HOME}/.cache}/${project}}/bench"
  mkdir -p "${cache_base}"
  ts="$(date -u +%Y%m%dT%H%M%SZ)"
  run_dir="$(mktemp -d "${cache_base}/${ts}-build-XXXXXX")"
fi

read -r -a groups <<<"${groups_raw}"
group_entries=()

for group in "${groups[@]}"; do
  flake_ref=".#${group}.${system}"
  result_file="${run_dir}/nfb-${group}.json"
  printf 'Running nix-fast-build on %s ...\n' "${flake_ref}"
  nix-fast-build \
    --no-nom \
    --eval-workers "${eval_workers}" \
    --eval-max-memory-size "${eval_max_memory_size}" \
    --result-file "${result_file}" \
    --flake "${flake_ref}"
  group_entries+=("$(jq -n --arg group "${group}" --slurpfile data "${result_file}" '{ group: $group, data: $data[0] }')")
done

merged_file="${run_dir}/nfb.json"
printf '%s\n' "${group_entries[@]}" | jq -s --arg system "${system}" -f "${merge_jq}" >"${merged_file}"

printf '\n=== Ranked EVAL and BUILD durations ===\n'
jq -r -f "${rank_jq}" "${merged_file}"
printf '\nResult file: %s\n' "${merged_file}"
printf 'Run directory: %s\n' "${run_dir}"
