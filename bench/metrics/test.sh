#!/usr/bin/env bash
# Offline tests use a single synthetic timing row per engine. Only stock is run.
set -euo pipefail
cd "$(dirname "$0")/.."
suite=$PWD; source tools/env.sh
export LC_ALL=C
lua=$LUA55
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
"$lua" metrics/test.lua
stock=$(command -v "${STOCK:-$lua}")
suite=$(find cases catalog.lua worker.lua expected.lua -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)
cat >"$tmp/time" <<DATA
# fixture
# rounds=1 ms=5 seed=42 jobs=1 cpus= engines=luajato,stock cases=1
# suite $suite
# protocol=2 batches=3 calls=3 input=fixed data=1729
# stock fixture $(sha256sum < "$stock" | cut -d' ' -f1)
case	split	compat	cpu	engine	round	first_us	warmup_calls	iterations	batches_us
algorithms/sorting/bubble	train	all	-	luajato	1	200	0	3	50,40,30
algorithms/sorting/bubble	train	all	-	stock	1	500	0	3	150,140,130
# passed=2 failed=0 skipped=0
DATA
collect=(./run.sh metrics --baseline "$tmp/time" --rounds 2 --engines stock --stock "$stock")
mkdir "$tmp/disable"
printf '#!/bin/sh\nexit 127\n' >"$tmp/disable/perf"
chmod +x "$tmp/disable/perf"
if [[ ${1:-} == --real ]]; then
  # Make perf unavailable while leaving the installed Hyperfine in PATH.
  PATH="$tmp/disable:$PATH" "${collect[@]}" --output "$tmp/auto"
  grep -q 'backend=hyperfine' "$tmp/auto"
  "$lua" report.lua "$tmp/time" --metrics "$tmp/auto" >"$tmp/hf.html"
  grep -q 'Event counts cover the entire process' "$tmp/hf.html"
  "${collect[@]}" --backend hyperfine --schedule "$tmp/auto" --output "$tmp/replay"
  "$lua" metrics/compare.lua "$tmp/auto" "$tmp/replay" stock --tsv >"$tmp/deltas"
  grep -q 'process_cpu_us_change_pct' "$tmp/deltas"
fi
cp "$tmp/disable/perf" "$tmp/disable/hyperfine"
export PATH="$tmp/disable:$PATH"
"${collect[@]}" --output "$tmp/cpu"
grep -q 'backend=cpu' "$tmp/cpu"
"$lua" report.lua "$tmp/time" --metrics "$tmp/cpu" >"$tmp/summary"
grep -q 'CPU and memory only' "$tmp/summary"
"${collect[@]}" --backend cpu --schedule "$tmp/cpu" --output "$tmp/repeat"
"$lua" metrics/compare.lua "$tmp/cpu" "$tmp/repeat" stock >"$tmp/comparison"
grep -q 'cycles | 0 | —' "$tmp/comparison"
for backend in perf hyperfine; do
  if "${collect[@]}" --backend "$backend" --output "$tmp/reject" 2>"$tmp/error"; then exit 1; fi
  test ! -e "$tmp/reject"
done
if "${collect[@]}" --output "$tmp/repeat" 2>"$tmp/error"; then exit 1; fi
grep -q 'choose a new output' "$tmp/error"
echo 'Metrics selection, schedule and publication checks passed.'
