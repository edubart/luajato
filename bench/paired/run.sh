#!/usr/bin/env bash
set -euo pipefail
export BENCH_CALLER="$PWD"
suite=$(cd "$(dirname "$0")/.." && pwd)
source "$suite/tools/env.sh"
probe
BENCH_PREFIX=$(repeatable)
export BENCH_PREFIX
cd "$suite"
exec "$LUA55" paired/run.lua "$@"
