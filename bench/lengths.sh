#!/usr/bin/env bash
# lengths.sh A B [--ms 0,10,30] [--runs 5] [--split train] [--jobs 3] [--limit 6] [TARGET...]
# lengths.sh heavy A B [--runs 6] ...
# Two builds in whole processes, from start to exit: compiling, page faults and all.
# A length is as many calls of a case as take stock Lua so many ms, 0 is one call.
# 'heavy' runs the programs of heavy/, about 9 s each with stock Lua.
# A/B above 1 favors B, and the lines below show where B is worst.  Each process has its
# own hash seed, which moves single cases by 20%: repeat those with more --runs.
set -euo pipefail
export LC_ALL=C
root=$(cd "$(dirname "$0")" && pwd)
suite=$root
usage() { sed -n '2,9s/^# //p' "$0" >&2; exit 2; }
ms=0,10,30 runs=5 split=train jobs=3 limit=6 heavy= words=()
if [[ ${1:-} == heavy ]]; then heavy=1 ms=heavy runs=6; shift; fi
while (($#)); do
  case $1 in
    --ms) [[ ${2:-} =~ ^[0-9]+(,[0-9]+)*$ ]] || usage; ms=$2; shift ;;
    --runs|--jobs|--limit) [[ ${2:-} =~ ^[1-9][0-9]{0,3}$ ]] || usage; declare "${1#--}=$2"; shift ;;
    --split) split=${2:-}; if [[ $split == evaluation ]]; then limit=0; fi; shift ;;
    -*) usage ;;
    *) words+=("$1") ;;
  esac
  shift
done
((${#words[@]} >= 2)) && [[ -x ${words[0]} && -x ${words[1]} ]] || usage
[[ ! $heavy || ${#words[@]} == 2 ]] || usage
a=$(realpath "${words[0]}") b=$(realpath "${words[1]}")
source "$root/tools/env.sh"
source "$root/tools/cores.sh"
probe
mkdir -p "$root/.build/experiments"
out=$(mktemp -d "$root/.build/experiments/lengths.XXXXXXXX")
echo "run=$out"
cd "$root"
if [[ ! $heavy ]]; then "$LUA55" tools/experiment.lua select "$split" "${words[@]:2}" >"$out/cases.txt"; fi
cores -x "$jobs"
cpus=(${cpus//,/ })
taskset -c "${cpus[0]}" "$LUA55" tools/lengths.lua plan "$out" "${#cpus[@]}" "$a" "$b" "$ms" "$out/cases.txt"
pids=()
for i in "${!cpus[@]}"; do
  taskset -c "${cpus[i]}" "$PROBE_DIR/spawn" "$runs" <"$out/jobs.$((i+1))" >"$out/times.$((i+1))" 2>>"$out/log" &
  pids+=($!)
done
for p in "${pids[@]}"; do wait "$p" || { head -c 1500 "$out/log" >&2; exit 2; }; done
"$LUA55" tools/lengths.lua sum "$out" "${#cpus[@]}" "$limit"
