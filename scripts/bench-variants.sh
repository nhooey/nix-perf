#!/usr/bin/env bash
set -euo pipefail

project="${NIX_PERF_PROJECT:-nix-project}"
config_file="${NIX_PERF_CONFIG_FILE:?NIX_PERF_CONFIG_FILE must be set}"
closures_jq="${NIX_PERF_CLOSURES_JQ:?NIX_PERF_CLOSURES_JQ must be set}"
warmup="${NIX_PERF_WARMUP:-3}"
runs=""
min_runs=""
out_dir=""

usage() {
  cat <<'EOF'
Usage: bench-variants [options]

Build configured flake package variants, measure closure sizes via
`nix path-info --json -S`, and run `hyperfine` across configured workloads.

Options:
  --warmup <n>      Number of hyperfine warmup runs
  --runs <n>        Exact number of hyperfine runs per command
  --min-runs <n>    Minimum number of hyperfine runs per command
  --out-dir <dir>   Output directory for benchmark artifacts
  -h, --help        Show usage help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --warmup)
      warmup="$2"
      shift 2
      ;;
    --warmup=*)
      warmup="${1#--warmup=}"
      shift
      ;;
    --runs)
      runs="$2"
      shift 2
      ;;
    --runs=*)
      runs="${1#--runs=}"
      shift
      ;;
    --min-runs)
      min_runs="$2"
      shift 2
      ;;
    --min-runs=*)
      min_runs="${1#--min-runs=}"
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

shell_quote() {
  local s="$1"
  printf "'%s'" "${s//\'/\'\\\'\'}"
}

system="$(nix eval --impure --raw --expr builtins.currentSystem)"

if [[ -n ${out_dir} ]]; then
  mkdir -p "${out_dir}"
  run_dir="$(cd "${out_dir}" && pwd -P)"
else
  cache_base="${NIX_PERF_CACHE_DIR:-${XDG_CACHE_HOME:-${HOME}/.cache}/${project}}/bench"
  mkdir -p "${cache_base}"
  ts="$(date -u +%Y%m%dT%H%M%SZ)"
  run_dir="$(mktemp -d "${cache_base}/${ts}-variants-XXXXXX")"
fi

# Collect variants eligible for the current system.
variant_names=()
variant_attrs=()
variant_bins=()
installables=()

while IFS=$'\t' read -r vname vattr vbin; do
  [[ -n ${vname} ]] || continue
  variant_names+=("${vname}")
  variant_attrs+=("${vattr}")
  variant_bins+=("${vbin}")
  installables+=(".#${vattr}")
done < <(
  jq -r --arg sys "${system}" '
    .variants.packages
    | to_entries
    | sort_by(.key)
    | .[]
    | select(.value.systems == null or (.value.systems | index($sys) != null))
    | [.key, .value.attr, .value.bin]
    | @tsv
  ' "${config_file}"
)

built_json="${run_dir}/built.json"
closures_file="${run_dir}/closures.json"

if [[ ${#variant_names[@]} -gt 0 ]]; then
  printf 'Building runtime variants for %s: %s\n' "${system}" "${variant_names[*]}"
  mapfile -t store_paths < <(nix build --no-link --print-out-paths "${installables[@]}")
  if [[ ${#store_paths[@]} -ne ${#variant_names[@]} ]]; then
    printf 'Expected %d store paths from nix build, got %d\n' "${#variant_names[@]}" "${#store_paths[@]}" >&2
    exit 1
  fi

  built_entries=()
  for i in "${!variant_names[@]}"; do
    built_entries+=("$(jq -n \
      --arg variant "${variant_names[$i]}" \
      --arg attr "${variant_attrs[$i]}" \
      --arg bin "${store_paths[$i]}/bin/${variant_bins[$i]}" \
      --arg store_path "${store_paths[$i]}" \
      '{ variant: $variant, attr: $attr, bin: $bin, store_path: $store_path }')")
  done
  printf '%s\n' "${built_entries[@]}" | jq -s '.' >"${built_json}"

  nix path-info --json -S "${store_paths[@]}" \
    | jq --slurpfile built "${built_json}" -f "${closures_jq}" >"${closures_file}"

  printf '\n=== Closure sizes ===\n'
  printf '%-20s %14s %12s  %s\n' "variant" "bytes" "human" "store-path"
  jq -r '.[] | [.variant, (.bytes | tostring), .human, .store_path] | @tsv' "${closures_file}" \
    | while IFS=$'\t' read -r vname bytes human spath; do
      printf '%-20s %14s %12s  %s\n' "${vname}" "${bytes}" "${human}" "${spath}"
    done
else
  printf '[]\n' >"${closures_file}"
fi

# Build runner list: extraRunners first, then built variants.
runner_names=()
runner_prefixes=()

while IFS= read -r rname; do
  [[ -n ${rname} ]] || continue
  parts=()
  while IFS= read -r tok; do
    parts+=("$(shell_quote "${tok}")")
  done < <(jq -r --arg r "${rname}" '.variants.extraRunners[$r].command[]' "${config_file}")
  runner_names+=("${rname}")
  runner_prefixes+=("${parts[*]}")
done < <(jq -r '.variants.extraRunners | keys | sort | .[]' "${config_file}")

while IFS=$'\t' read -r vname vbin; do
  [[ -n ${vname} ]] || continue
  runner_names+=("${vname}")
  runner_prefixes+=("$(shell_quote "${vbin}")")
done < <(jq -r '.[] | [.variant, .bin] | @tsv' "${closures_file}")

if [[ ${#runner_names[@]} -eq 0 ]]; then
  printf 'No runners configured for bench-variants.\n' >&2
  exit 1
fi

while IFS= read -r wid; do
  [[ -n ${wid} ]] || continue
  workload_out="${run_dir}/workload-${wid}-out"
  mkdir -p "${workload_out}"

  arg_parts=()
  while IFS= read -r raw_arg; do
    resolved="${raw_arg//\{outDir\}/${workload_out}}"
    arg_parts+=("$(shell_quote "${resolved}")")
  done < <(jq -r --arg w "${wid}" '.variants.workloads[$w].args[]' "${config_file}")
  args_str="${arg_parts[*]:-}"

  hf_args=(
    --warmup "${warmup}"
    --export-json "${run_dir}/hyperfine-${wid}.json"
    --export-markdown "${run_dir}/hyperfine-${wid}.md"
  )
  if [[ -n ${runs} ]]; then
    hf_args+=(--runs "${runs}")
  fi
  if [[ -n ${min_runs} ]]; then
    hf_args+=(--min-runs "${min_runs}")
  fi

  for i in "${!runner_names[@]}"; do
    cmd="${runner_prefixes[$i]}"
    if [[ -n ${args_str} ]]; then
      cmd="${cmd} ${args_str}"
    fi
    hf_args+=(-n "${runner_names[$i]}" "${cmd}")
  done

  printf '\n=== Workload: %s ===\n' "${wid}"
  hyperfine "${hf_args[@]}"
done < <(jq -r '.variants.workloads | keys | sort | .[]' "${config_file}")

printf '\nRun directory: %s\n' "${run_dir}"
