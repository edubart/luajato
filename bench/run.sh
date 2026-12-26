#!/usr/bin/env bash
set -euo pipefail
suite=$(cd "$(dirname "$0")" && pwd)
source "$suite/tools/env.sh"
if [[ ${1:-} == metrics ]]; then
  shift
  exec "$(dirname "$0")/metrics/run.sh" "$@"
fi
export BENCH_CALLER="$PWD"
cd "$(dirname "$0")"
exec "$LUA55" run.lua "$@"
