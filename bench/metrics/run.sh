#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C BENCH_CALLER="$PWD"
cd "$(dirname "$0")/.."
suite=$PWD; source tools/env.sh
lua=$LUA55
if [[ $# == 0 || $1 == --help ]]; then "$lua" metrics/collect.lua --help; exit; fi
work=$(mktemp -d /tmp/bench-counters.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
export METRIC_TMP=$work
"$lua" metrics/collect.lua plan "$@"
pids=()
while read -r cpu; do
  "$lua" metrics/collect.lua collect "$cpu" "$@" &
  pids+=("$!")
done <"$work/cpus"
failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
if [[ $failed == 1 ]]; then exit 1; fi
"$lua" metrics/collect.lua publish "$@"
