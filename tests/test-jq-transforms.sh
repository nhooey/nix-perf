#!/usr/bin/env bash
set -euo pipefail

scripts_dir="${1:?usage: test-jq-transforms.sh <scripts-dir> <fixtures-dir>}"
fixtures_dir="${2:?usage: test-jq-transforms.sh <scripts-dir> <fixtures-dir>}"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "${tmp_dir}"' EXIT

# 1. bench-build-merge.jq + bench-build-rank.jq
pkg_entry="$(jq -n --arg group "packages" --slurpfile data "${fixtures_dir}/nfb-packages.json" '{ group: $group, data: $data[0] }')"
chk_entry="$(jq -n --arg group "checks" --slurpfile data "${fixtures_dir}/nfb-checks.json" '{ group: $group, data: $data[0] }')"
printf '%s\n%s\n' "${pkg_entry}" "${chk_entry}" \
  | jq -s --arg system "aarch64-darwin" -f "${scripts_dir}/bench-build-merge.jq" >"${tmp_dir}/nfb.json"

merged_count="$(jq '.results | length' "${tmp_dir}/nfb.json")"
if [[ ${merged_count} -ne 5 ]]; then
  printf 'expected 5 merged nfb results, got %s\n' "${merged_count}" >&2
  exit 1
fi

first_attr="$(jq -r '.results[0].attr' "${tmp_dir}/nfb.json")"
if [[ ${first_attr} != "packages.app-jvm" ]]; then
  printf 'expected packages.app-jvm, got %s\n' "${first_attr}" >&2
  exit 1
fi

native_attr="$(jq -r '.results[2].attr' "${tmp_dir}/nfb.json")"
if [[ ${native_attr} != "packages.app-native" ]]; then
  printf 'expected non-doubled packages.app-native, got %s\n' "${native_attr}" >&2
  exit 1
fi

rank_out="$(jq -r -f "${scripts_dir}/bench-build-rank.jq" "${tmp_dir}/nfb.json")"
first_rank_line="$(printf '%s\n' "${rank_out}" | head -n 1)"
case "${first_rank_line}" in
  "packages.app-jvm"*"EVAL=0.42s"*"BUILD=3.5s"*"cacheStatus=notBuilt") ;;
  *)
    printf 'unexpected top ranked line: %s\n' "${first_rank_line}" >&2
    exit 1
    ;;
esac

# 2. bench-variants-closures.jq (object and array Nix path-info shapes)
jq --slurpfile built "${fixtures_dir}/built-variants.json" \
  -f "${scripts_dir}/bench-variants-closures.jq" \
  "${fixtures_dir}/path-info-object.json" >"${tmp_dir}/closures-obj.json"

jq --slurpfile built "${fixtures_dir}/built-variants.json" \
  -f "${scripts_dir}/bench-variants-closures.jq" \
  "${fixtures_dir}/path-info-array.json" >"${tmp_dir}/closures-arr.json"

diff -u "${tmp_dir}/closures-obj.json" "${tmp_dir}/closures-arr.json"

jvm_human="$(jq -r '.[0].human' "${tmp_dir}/closures-obj.json")"
if [[ ${jvm_human} != "400 MiB" ]]; then
  printf 'expected 400 MiB, got %s\n' "${jvm_human}" >&2
  exit 1
fi

# 3. perf-record-nfb.jq
nfb_metrics="$(jq -r -f "${scripts_dir}/perf-record-nfb.jq" "${tmp_dir}/nfb.json")"
case "${nfb_metrics}" in
  *"build.packages.app-jvm.duration_s"*"3.5"*"build.checks.unit-tests.duration_s"*"2"*) ;;
  *)
    printf 'unexpected nfb metrics:\n%s\n' "${nfb_metrics}" >&2
    exit 1
    ;;
esac

# 4. perf-record-closures.jq
closure_metrics="$(jq -r -f "${scripts_dir}/perf-record-closures.jq" "${tmp_dir}/closures-obj.json")"
case "${closure_metrics}" in
  *"closure.app-jvm.bytes"*"419430400"*"closure.app-native.bytes"*"20971520"*) ;;
  *)
    printf 'unexpected closure metrics:\n%s\n' "${closure_metrics}" >&2
    exit 1
    ;;
esac

# 5. perf-record-hyperfine.jq
hf_metrics="$(jq -r --arg workload "help" -f "${scripts_dir}/perf-record-hyperfine.jq" "${fixtures_dir}/hyperfine-help.json")"
case "${hf_metrics}" in
  *"cli.app-jvm.help_ms"*"452.1"*"cli.app-native.help_ms"*"12.3"*) ;;
  *)
    printf 'unexpected hyperfine metrics:\n%s\n' "${hf_metrics}" >&2
    exit 1
    ;;
esac

printf 'All jq transform tests passed.\n'
