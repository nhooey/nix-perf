#!/usr/bin/env bash
set -euo pipefail

# Three-state retirement canary for the kaihowl/git-perf JUnit XML workaround:
#   0 = still-broken (git perf import junit still rejects <properties>/<system-out>/<system-err>)
#   1 = fixed        (upstream accepts standard JUnit XML; delete xmlstarlet workaround + canary)
#   2 = inconclusive (missing binary or unexpected probe failure)

fixture="${1:?usage: check-git-perf-junit-workaround.sh <junit-fixture.xml>}"

if ! command -v git >/dev/null 2>&1 || ! command -v git-perf >/dev/null 2>&1; then
  printf 'inconclusive: git or git-perf not found on PATH\n' >&2
  exit 2
fi

if [[ ! -f ${fixture} ]]; then
  printf 'inconclusive: fixture not found: %s\n' "${fixture}" >&2
  exit 2
fi

version="$(git-perf --version 2>&1 || true)"
tmp_repo="$(mktemp -d)"
trap 'rm -rf "${tmp_repo}"' EXIT

(
  cd "${tmp_repo}"
  git init -q -b master
  git config user.name "nix-perf-canary"
  git config user.email "canary@example.invalid"
  printf 'canary\n' >README.md
  git add README.md
  git commit -q -m "Initial canary commit"

  set +e
  err_out="$(git perf import junit - --dry-run <"${fixture}" 2>&1)"
  rc=$?
  set -e

  if [[ ${rc} -eq 0 ]]; then
    cat >&2 <<EOF
fixed: ${version} now accepts JUnit XML with <properties>, <system-out>, and <system-err>.
Retire the temporary workaround and this canary together:
  - Remove xmlstarlet normalization from scripts/perf-record.sh
  - Remove or deprecate nixPerf.gitPerf.junit.normalizeXml in modules/git-perf.nix
  - Delete scripts/check-git-perf-junit-workaround.sh and its check entry
EOF
    exit 1
  fi

  case "${err_out}" in
    *"missing field"* | *"unknown field"* | *"deserialize"* | *"Deserialization"* | *"Failed to parse JUnit"* | *"Custom("* | *"invalid type"* | *"expected"*)
      printf 'still-broken (%s): %s\n' "${version}" "${err_out}"
      exit 0
      ;;
    *)
      printf 'inconclusive (%s, exit %d): %s\n' "${version}" "${rc}" "${err_out}" >&2
      exit 2
      ;;
  esac
)
