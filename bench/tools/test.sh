#!/usr/bin/env bash
# Harness regression checks. This needs just the controller and Linux tools.
set -euo pipefail
cd "$(dirname "$0")/.."
suite=$PWD; source tools/env.sh
lua=$LUA55
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
reject() {
  local message=$1
  shift
  if "$@" >"$tmp/out" 2>"$tmp/error"; then
    printf 'Unexpected success running %s\n' "$*" >&2
    exit 1
  fi
  grep -Fq -- "$message" "$tmp/error" || { cat "$tmp/error" >&2; exit 1; }
}

"$lua" tools/index.lua --check
./run.sh list --split holdout >"$tmp/holdout"
awk -F '\t' '$2!="holdout"{exit 1}' "$tmp/holdout"
reject "cannot profile the holdout" ./run.sh train --split holdout
reject "cannot profile the holdout" ./run.sh train --split evaluation
reject "cannot profile the holdout" ./run.sh train --split all
reject "need at least three" ./run.sh time --batches 2
reject "data seed" ./run.sh check --data 2147483647
reject "no matching cases" ./run.sh check --match '^missing/'
reject "expected " "$lua" worker.lua cases/runtime/control/fib.lua fib program 24 check 1 wrong
stock=${STOCK:-$(command -v "$lua")}
reject "expected a QLua release build" ./run.sh check --engines qlua --qlua "$stock" --match '/bubble$'
./run.sh check --engines stock --stock "$stock" --match '/dkjson_'
./run.sh check --engines stock --stock "$stock" --input shuffle --data 71411
./run.sh probe --stock "$stock" --match '^runtime/control/fib$' >"$tmp/probe"
grep -Fxf "$tmp/probe" expected.lua >/dev/null
./run.sh list --match '/bubble$' --match '/bubble$' --match '/selection$' >"$tmp/union"
test "$(wc -l <"$tmp/union")" = 2
printf 'os.exit(0)\n' >"$tmp/exit.lua"
"$lua" runner/check.lua "$tmp/exit.lua" exit program 1 check 20 wrong >"$tmp/marker"
test ! -s "$tmp/marker"
"$lua" runner/check.lua cases/runtime/control/fib.lua fib program 24 check 20 $'fib 46368\n' 2 >"$tmp/marker"
grep -qx checked "$tmp/marker"

# Synthetic CPU times with different iteration counts. The LuaJIT comparison
# covers only the first case and PGO divides the times in the other direction.
cat >"$tmp/valid.tsv" <<'DATA'
# fixture
# rounds=2 ms=5 seed=42 jobs=1 cpus= engines=qlua,stock,luajit,pgo cases=2
case	split	compat	cpu	engine	round	first_s	iterations	batch_s
test/area/a	train	all	-	qlua	1	0.001	2	0.002
test/area/a	train	all	-	qlua	2	0.003	1	0.003
test/area/a	train	all	-	stock	1	0.008	1	0.008
test/area/a	train	all	-	stock	2	0.008	3	0.024
test/area/a	train	all	-	luajit	1	0.001	1	0.001
test/area/a	train	all	-	luajit	2	0.001	1	0.001
test/area/a	train	all	-	pgo	1	0.001	1	0.001
test/area/a	train	all	-	pgo	2	0.001	1	0.001
test/area/b	holdout	55	-	qlua	1	0.002	1	0.002
test/area/b	holdout	55	-	qlua	2	0.002	1	0.002
test/area/b	holdout	55	-	stock	1	0.002	1	0.002
test/area/b	holdout	55	-	stock	2	0.002	1	0.002
test/area/b	holdout	55	-	pgo	1	0.001	1	0.001
test/area/b	holdout	55	-	pgo	2	0.001	1	0.001
# passed=7 failed=0 skipped=1
DATA
"$lua" report.lua "$tmp/valid.tsv" >"$tmp/report.html"
grep -Fq 'QLua vs Lua 5.5</h3><b>2.00×' "$tmp/report.html"
grep -Fq 'QLua vs LuaJIT</h3><b>0.50×' "$tmp/report.html"
grep -Fq 'PGO vs QLua · holdout</h3><b>2.00×' "$tmp/report.html"
sed '4d' "$tmp/valid.tsv" >"$tmp/missing.tsv"
reject "missing samples" "$lua" report.lua "$tmp/missing.tsv"
sed '4p' "$tmp/valid.tsv" >"$tmp/duplicate.tsv"
reject "bad round" "$lua" report.lua "$tmp/duplicate.tsv"
sed '$d' "$tmp/valid.tsv" >"$tmp/interrupted.tsv"
reject "incomplete run" "$lua" report.lua "$tmp/interrupted.tsv"
# The first-call medians both equal 59.5 µs. Round only after the median.
cat >"$tmp/tied.tsv" <<'DATA'
# fixture
# rounds=2 ms=5 seed=42 jobs=1 cpus= engines=qlua,pgo cases=1
# suite 0123abcdef
# protocol=2 batches=3 calls=1 input=fixed data=1729
case	split	compat	cpu	engine	round	first_us	warmup_calls	iterations	batches_us
test/area/a	train	all	-	qlua	1	57	0	1	10,10,10
test/area/a	train	all	-	qlua	2	62	0	1	10,10,10
test/area/a	train	all	-	pgo	1	59	0	1	10,10,10
test/area/a	train	all	-	pgo	2	60	0	1	10,10,10
# passed=2 failed=0 skipped=0
DATA
"$lua" report.lua "$tmp/tied.tsv" >"$tmp/tied.html"
grep 'First invocation</td>' "$tmp/tied.html" | grep -Fq '<small>0/1</small>'
sed '3a # threshold 100' "$tmp/tied.tsv" >"$tmp/other.tsv"
reject "incompatible fixed-call study" "$lua" report.lua "$tmp/tied.tsv" --thresholds "$tmp/other.tsv"
./tools/test-compare.sh
./metrics/test.sh
./paired/test.sh
./diversity/test.sh
./tools/test-experiment.sh "$@"   # [QLUA [SOURCES]]: with real builds too
echo "Harness and catalog checks passed."
