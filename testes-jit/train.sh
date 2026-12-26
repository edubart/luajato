#!/usr/bin/env bash
# testes-jit/train.sh LUA -- runs the programs whose profile 'make pgo' uses
# (LUA is instrumented): the training cases of the benchmarks, then programs,
# libraries of others and the tests of the standard library, each with the JIT
# and without.
set -eu
LUA=$(realpath "$1"); export LUA
cd "$(dirname "$(realpath "$0")")"
run() {        # LUA_JIT FILE [SIZE]
  cd "$(dirname "$2")"; local r=0
  env -i PATH="$PATH" LC_ALL=C LUA_JIT="$1" timeout 100 "$LUA" "${@:2}" > /dev/null 2>&1 < /dev/null || r=$?
  [ $r = 0 ] || [ $r = 3 ] || { echo "train: FAILED ($r): LUA_JIT=$1 $2" >&2; exit 1; }  # (3: suite/lib/base.lua)
}
export -f run
# (lua_boot, which the build makes for itself, can run the benchmark scripts)
LUA55=${LUA55:-$(dirname "$LUA")/lua_boot} ../bench/run.sh train --qlua "$LUA" --jobs "$(nproc)" | tail -n 1
{
  printf '1 %s\n0 %s\n' $(for f in "$PWD"/suite/{programs,libs,lib}/[!_]*.lua; do echo "$f" "$f"; done)
} | xargs -P "$(nproc)" -L 1 bash -c 'run "$@"' _
