#!/usr/bin/env bash
# Self-contained fixtures exercise both recorded timing formats.
set -euo pipefail
cd "$(dirname "$0")/.."
suite=$PWD; source tools/env.sh
lua=$LUA55
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The second batch is deliberately expensive. Only the final three count
# toward the per-process warm median. Case b is noisy in one candidate run.
fixture() {
  "$lua" - "$@" <<'LUA'
local run,n,metric=arg[1],tonumber(arg[2]),arg[3] or "luajato"
local rows=run=="subset" and 1 or 3
print("# 2026-12-26T16:00:00Z Linux x86_64 fixture")
print(("# rounds=%d ms=5 seed=42 jobs=1 cpus=2 engines=%s cases=%d"):format(n,metric,rows))
print("# suite 0123abcdef")
print("# driver 123456")
print("# protocol=2 batches=5 calls=2 input=fixed data=1729")
print("# "..metric.." Lua 5.5.1 "..(run=="base" and "aa33" or "dd44"))
print("case\tsplit\tcompat\tcpu\tengine\tround\tfirst_us\twarmup_calls\titerations\tbatches_us")
for r=1,n do
  local function emit(id,split,first,early,value)
    print("test/group/"..id,split,"all",2,metric,r,first,0,2,
      table.concat({2*early,10000,value,3*value,2*value},","))
  end
  emit("a","train",run=="base" and 20 or 10,run=="base" and 100 or 150,run=="base" and 100 or 120)
  if rows==3 then
    emit("b","holdout",20,100,run=="base" and 100 or r==1 and 50 or 150)
    emit("c","evaluation",20,100,run=="base" and 200 or 100)
  end
end
print("# passed="..rows.." failed=0 skipped=0")
LUA
}

compare() {
  local expected=$1 actual=0
  shift
  "$lua" tools/compare.lua "$@" >"$tmp/out" 2>"$tmp/err" || actual=$?
  if [[ $expected != "$actual" ]]; then
    cat "$tmp/out" "$tmp/err" >&2
    printf 'Expected exit %s, got %s\n' "$expected" "$actual" >&2
    exit 1
  fi
}

contains() {
  if ! grep -Fq -- "$1" "$tmp/${2:-out}"; then
    cat "$tmp/out" "$tmp/err" >&2
    printf 'Missing expected text %s\n' "$1" >&2
    exit 1
  fi
}

base="$tmp/old run.tsv"
new="$tmp/new run.tsv"
fixture base 8 >"$base"
fixture new 8 >"$new"
compare 0 "$base" "$new"
contains "3** matched cases"
contains "100.000 | 120.000 | +20.00% | +20.00% to +20.00%"
contains "1 regression"
contains "1 improvement"
contains "-50.00% to +50.00%"
cp "$tmp/out" "$tmp/saved"
compare 0 "$base" "$new"
cmp "$tmp/out" "$tmp/saved"

# Eight draws suffice for three simultaneous comparisons but seven do not.
compare 1 "$base" "$new" --gate --budget 10
contains "Gate failed"
compare 1 "$base" "$new" --gate --limit 1
contains "test/group/a"
contains "test/group/b"
compare 0 "$base" "$new" --gate --budget 25
contains "Gate passed"
compare 0 "$base" "$new" --gate --match '/b$'
contains "check slowdown"
compare 0 "$base" "$new" --gate --split evaluation
contains "200.000 | 100.000 | -50.00%"
compare 0 "$base" "$new" --metric first --match '/a$'
contains "20.000 | 10.000 | -50.00%"
compare 1 "$base" "$new" --metric early --gate --budget 30
contains "100.000 | 150.000 | +50.00%"
compare 0 "$base" "$new" --limit 1
contains "test/group/b"
contains "test/group/c"
compare 2 "$base" "$new" --match '^missing/'
contains "no matched cases" err
compare 2 "$base" "$new" --budget -1
compare 2 "$base" "$new" --engine unknown
compare 2 "$base" "$new" --metric unknown
compare 2 "$base" "$new" --surprise
compare 0 "$base" "$new" --limit 0
contains "test/group/a"
contains "test/group/b"

sed 's|test/group/b|other/group/b|' "$base" >"$tmp/groups-old"
sed 's|test/group/b|other/group/b|' "$new" >"$tmp/groups-new"
compare 0 "$tmp/groups-old" "$tmp/groups-new"
contains "By category"
contains "other | 1 | +50.00% | 0 | 0"
contains "test | 2 | -22.54% | 1 | 1"

fixture new 7 >"$tmp/short"
compare 2 "$base" "$tmp/short" --gate
contains "at least 8 rounds" err
compare 1 "$base" "$tmp/short" --gate --match '/a$'
fixture new 5 >"$tmp/short"
compare 0 "$base" "$tmp/short"
contains "at least 7 rounds"
compare 2 "$base" "$tmp/short" --gate
fixture new 12 >"$tmp/long"
fixture base 12 >"$tmp/old"
compare 1 "$tmp/old" "$tmp/long" --gate --match '/b$'
contains "+50.00% to +50.00%"

fixture subset 8 >"$tmp/subset"
compare 0 "$base" "$tmp/subset"
contains "2 baseline-only and 0 new-only"
compare 2 "$base" "$tmp/subset" --gate
compare 0 "$tmp/subset" "$base"
contains "0 baseline-only and 2 new-only"
fixture base 8 stock >"$tmp/stock"
compare 0 "$tmp/stock" "$tmp/stock" --engine stock
contains "stock · warm"

changed() {
  sed "$1" "$new" >"$tmp/changed"
}
for edit in 's/suite 0/suite 9/' '/^# suite/d' 's/input=fixed/input=runs/' \
  's/data=1729/data=88/' 's/calls=2/calls=3/' 's/holdout/evaluation/' \
  '/^# driver/a# threshold 0' '$d'; do
  changed "$edit"
  compare 2 "$base" "$tmp/changed"
done
for edit in 's/Linux/Darwin/' 's/jobs=1/jobs=2/' 's/driver 123/driver 456/' \
  $'s/all\t2/all\t3/'; do
  changed "$edit"
  compare 0 "$base" "$tmp/changed"
  contains "Warning"
  compare 2 "$base" "$tmp/changed" --gate
done

# Legacy batch seconds are divided by each process's own iteration count.
cat >"$tmp/legacy" <<'DATA'
# 2026-12-26T16:00:00Z Linux x86_64 fixture
# rounds=2 ms=5 seed=42 jobs=1 cpus=2 engines=luajato cases=1
# suite 0123abcdef
case	split	compat	cpu	engine	round	first_s	iterations	batch_s
test/group/a	train	all	2	luajato	1	0.001	2	0.002
test/group/a	train	all	2	luajato	2	0.003	1	0.003
# passed=1 failed=0 skipped=0
DATA
sed 's/0.002$/0.004/' "$tmp/legacy" >"$tmp/legacy2"
compare 0 "$tmp/legacy" "$tmp/legacy2"
contains "2000.000 | 2500.000 | +25.00%"
compare 2 "$tmp/legacy" "$new"
contains "different timing protocols" err
sed 's/ms=5/ms=9/' "$tmp/legacy" >"$tmp/legacy2"
compare 2 "$tmp/legacy" "$tmp/legacy2"
contains "calibration targets" err
echo "Historical comparison tests passed."
