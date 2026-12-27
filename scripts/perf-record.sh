#!/usr/bin/env bash
set -euo pipefail

project="${NIX_PERF_PROJECT:-nix-project}"
junit_command="${NIX_PERF_JUNIT_COMMAND:-}"
junit_out_flag="${NIX_PERF_JUNIT_OUT_FLAG:---out}"
junit_normalize="${NIX_PERF_JUNIT_NORMALIZE:-1}"
nfb_jq="${NIX_PERF_RECORD_NFB_JQ:?NIX_PERF_RECORD_NFB_JQ must be set}"
closures_jq="${NIX_PERF_RECORD_CLOSURES_JQ:?NIX_PERF_RECORD_CLOSURES_JQ must be set}"
hyperfine_jq="${NIX_PERF_RECORD_HYPERFINE_JQ:?NIX_PERF_RECORD_HYPERFINE_JQ must be set}"

bench_dir=""
commit=""
dry_run=0
junit_file=""
nfb_file=""
out_dir=""
skip_tests=0

usage() {
  cat <<'EOF'
Usage: perf-record [options]

Import JUnit XML test timings, `hyperfine` startup latencies, `nix-fast-build`
build durations, and `nix path-info -S` closure sizes into `git-perf`
(`refs/notes/perf-v3`) without mutating tracked files.

Options:
  --bench-dir <dir>  Directory containing hyperfine-*.json, closures.json, nfb.json
  --commit <ref>     Target git commit for git-perf notes (default: HEAD)
  --dry-run          Print git-perf commands without writing notes
  --junit <path>     Existing JUnit XML file to import
  --nfb <path>       Existing nix-fast-build JSON file to import
  --out-dir <dir>    Output directory for ephemeral stats run artifacts
  --skip-tests       Skip running configured junit.command when --junit is omitted
  -h, --help         Show usage help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --bench-dir)
      bench_dir="$2"
      shift 2
      ;;
    --bench-dir=*)
      bench_dir="${1#--bench-dir=}"
      shift
      ;;
    --commit)
      commit="$2"
      shift 2
      ;;
    --commit=*)
      commit="${1#--commit=}"
      shift
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    --junit)
      junit_file="$2"
      shift 2
      ;;
    --junit=*)
      junit_file="${1#--junit=}"
      shift
      ;;
    --nfb)
      nfb_file="$2"
      shift 2
      ;;
    --nfb=*)
      nfb_file="${1#--nfb=}"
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
    --skip-tests)
      skip_tests=1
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

cache_root="${NIX_PERF_CACHE_DIR:-${XDG_CACHE_HOME:-${HOME}/.cache}/${project}}"
bench_root="${cache_root}/bench"

if [[ -n ${out_dir} ]]; then
  mkdir -p "${out_dir}"
  run_dir="$(cd "${out_dir}" && pwd -P)"
else
  stats_base="${cache_root}/stats"
  mkdir -p "${stats_base}"
  ts="$(date -u +%Y%m%dT%H%M%SZ)"
  run_dir="$(mktemp -d "${stats_base}/${ts}-record-XXXXXX")"
fi

latest_matching_file() {
  local root="$1"
  local pattern="$2"
  [[ -d ${root} ]] || return 0
  local best=""
  local candidate
  for dir in "${root}"/*; do
    [[ -d ${dir} ]] || continue
    for candidate in "${dir}"/${pattern}; do
      [[ -f ${candidate} ]] || continue
      if [[ -z ${best} || ${candidate} -nt ${best} ]]; then
        best="${candidate}"
      fi
    done
  done
  printf '%s' "${best}"
}

git_perf_add() {
  local metric="$1"
  local value="$2"
  local args=(git perf add "${value}" -m "${metric}")
  if [[ -n ${commit} ]]; then
    args+=(--commit "${commit}")
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    printf '[dry-run] %s\n' "${args[*]}"
  else
    "${args[@]}"
    printf 'Recorded %-48s = %s\n' "${metric}" "${value}"
  fi
}

import_junit() {
  local xml_path="$1"
  local args=(git perf import junit -)
  if [[ -n ${commit} ]]; then
    args+=(--commit "${commit}")
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    args+=(--dry-run)
  fi
  printf 'Importing JUnit XML: %s\n' "${xml_path}"
  if [[ ${junit_normalize} == "1" ]]; then
    # Workaround for kaihowl/git-perf JUnit deserializer rejecting <properties>,
    # <system-out>, and <system-err>; guarded by scripts/check-git-perf-junit-workaround.sh.
    xmlstarlet ed -d '//properties | //system-out | //system-err' "${xml_path}" | "${args[@]}"
  else
    "${args[@]}" <"${xml_path}"
  fi
}

if [[ -z ${junit_file} && ${skip_tests} -eq 0 && -n ${junit_command} ]]; then
  junit_file="${run_dir}/junit.xml"
  read -r -a junit_cmd_parts <<<"${junit_command}"
  "${junit_cmd_parts[@]}" "${junit_out_flag}" "${junit_file}"
fi

if [[ -n ${junit_file} ]]; then
  import_junit "${junit_file}"
fi

# Import hyperfine-*.json files from explicit --bench-dir or latest bench run.
if [[ -n ${bench_dir} ]]; then
  for hf_path in "${bench_dir}"/hyperfine-*.json "${bench_dir}"/hyperfine.json; do
    [[ -f ${hf_path} ]] || continue
    base="$(basename "${hf_path}" .json)"
    workload="${base#hyperfine-}"
    if [[ ${base} == "hyperfine" ]]; then
      workload="run"
    fi
    while IFS=$'\t' read -r metric value; do
      [[ -n ${metric} ]] || continue
      git_perf_add "${metric}" "${value}"
    done < <(jq -r --arg workload "${workload}" -f "${hyperfine_jq}" "${hf_path}")
  done
else
  latest_hf="$(latest_matching_file "${bench_root}" "hyperfine-*.json")"
  if [[ -n ${latest_hf} ]]; then
    latest_hf_dir="$(dirname "${latest_hf}")"
    for hf_path in "${latest_hf_dir}"/hyperfine-*.json "${latest_hf_dir}"/hyperfine.json; do
      [[ -f ${hf_path} ]] || continue
      base="$(basename "${hf_path}" .json)"
      workload="${base#hyperfine-}"
      if [[ ${base} == "hyperfine" ]]; then
        workload="run"
      fi
      while IFS=$'\t' read -r metric value; do
        [[ -n ${metric} ]] || continue
        git_perf_add "${metric}" "${value}"
      done < <(jq -r --arg workload "${workload}" -f "${hyperfine_jq}" "${hf_path}")
    done
  fi
fi

# Import closures.json.
closures_path=""
if [[ -n ${bench_dir} ]]; then
  if [[ -f "${bench_dir}/closures.json" ]]; then
    closures_path="${bench_dir}/closures.json"
  fi
else
  closures_path="$(latest_matching_file "${bench_root}" "closures.json")"
fi
if [[ -n ${closures_path} ]]; then
  while IFS=$'\t' read -r metric value; do
    [[ -n ${metric} ]] || continue
    git_perf_add "${metric}" "${value}"
  done < <(jq -r -f "${closures_jq}" "${closures_path}")
fi

# Import nfb.json.
if [[ -z ${nfb_file} ]]; then
  if [[ -n ${bench_dir} ]]; then
    if [[ -f "${bench_dir}/nfb.json" ]]; then
      nfb_file="${bench_dir}/nfb.json"
    fi
  else
    nfb_file="$(latest_matching_file "${bench_root}" "nfb.json")"
  fi
fi
if [[ -n ${nfb_file} ]]; then
  while IFS=$'\t' read -r metric value; do
    [[ -n ${metric} ]] || continue
    git_perf_add "${metric}" "${value}"
  done < <(jq -r -f "${nfb_jq}" "${nfb_file}")
fi

printf 'Stats run directory: %s\n' "${run_dir}"
