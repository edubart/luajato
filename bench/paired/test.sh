#!/usr/bin/env bash
# Synthetic data only. The tests require the same controller as run.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
suite=$PWD; source tools/env.sh
lua=$LUA55
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
trial() {
  local expected=$1 actual=0
  shift
  "$lua" paired/analyze.lua "$@" >"$tmp/report" 2>"$tmp/log" || actual=$?
  if [[ $actual != "$expected" ]]; then
    cat "$tmp/report" "$tmp/log" >&2
    printf 'Expected exit %s, got %s\n' "$expected" "$actual" >&2
    exit 1
  fi
}
"$lua" - "$tmp" <<'LUA'
local load=dofile("paired/stats.lua")
local function fixture(n,pilot)
  local path=arg[1].."/"..n..".tsv"
  local out=assert(io.open(path,"w"))
  local function line(...)
    out:write(table.concat({...},"\t"),"\n")
  end
  local mode=pilot and "calls=0 ms=5" or "calls=2 ms=0"
  line("# paired=1 cases=4 pairs="..n.." batches=5 "..mode.." seed=42 cpu=0")
  for _,name in ipairs{"a","b","suite","driver"} do
    line("# "..name.." "..string.rep(name=="b" and "b" or "a",64))
  end
  line("# host Fixture")
  line("# utc 2026-03-01T10:01:02Z")
  if pilot then
    for _,id in ipairs{"a","b","c","d"} do
      line("# pilot test/group/"..id.." 2 100000 7 9000,1,9000")
    end
  end
  line("case","split","cpu","pair","order","calls","first_a_us","first_b_us","batches_a_us","batches_b_us")
  local function emit(i,id,a,b)
    local function times(x) return table.concat({1,1,x,10000,x},",") end
    line("test/group/"..id,"train",0,i,i%2==1 and "AB" or "BA",2,1,9999,times(a),times(b))
  end
  for i=1,n do
    emit(i,"a",80,100)
    -- Median of ratios is 2 while ratio of medians is 1.5.
    local pair=({{6,3},{6,4},{10,5}})[i%3+1]
    emit(i,"b",pair[1],pair[2])
    emit(i,"c",i%2==1 and 80 or 120,100)
    emit(i,"d",100,105)
  end
  line("# completed="..n*4)
  assert(out:close())
  return load(path)
end
local p=fixture(21,true)
assert(p.minimum==8 and p.rank==5)
assert(p.rows[1].speedup==.8 and p.rows[1].status=="regression")
assert(p.rows[2].speedup==2 and p.rows[2].status=="improvement")
assert(p.rows[2].wins==21 and p.rows[2].low==1.5 and p.rows[2].high==2)
assert(p.rows[3].ab==.8 and p.rows[3].ba==1.2 and p.rows[3].abCount==11)
assert(p.rows[3].status=="uncertain" and p.rows[4].status=="within")
assert(fixture(7).rank==0)
assert(fixture(8).rank==1)
assert(fixture(1000).rank>400)
LUA
# Bounded summaries preserve regressions, uncertainty and the per-case budget.
code=0; ./experiment.sh summary "$tmp/21.tsv" --limit 1 >"$tmp/short" || code=$?
[[ $code == 1 && $(wc -l <"$tmp/short") == 4 ]]
grep -q "^test/group/a.*regression$" "$tmp/short"
code=0; ./experiment.sh summary "$tmp/7.tsv" >"$tmp/short" || code=$?
[[ $code == 3 ]]
./experiment.sh summary "$tmp/21.tsv" --budget 60 >"$tmp/short"
grep -q "^A/B resolved" "$tmp/short"
trial 0 "$tmp/21.tsv" --format tsv
grep -q '^test/group/a.*regression$' "$tmp/report"
trial 1 "$tmp/21.tsv" --gate
trial 0 "$tmp/21.tsv" --gate --budget 25
trial 0 "$tmp/7.tsv"
trial 2 "$tmp/7.tsv" --gate
trial 2 "$tmp/21.tsv" --budget 100
for expr in '$d' '13p' '13d' 's/^# suite ./# suite /' 's/ 7 9000/ 6 9000/' \
    's/AB/XX/' 's/,10000,/,0,/' 's/AB\t2/AB\t3/' 's/BA\t2/BA\t3/'; do
  sed "$expr" "$tmp/21.tsv" >"$tmp/bad.tsv"
  trial 2 "$tmp/bad.tsv"
done
echo "Paired comparison tests passed."
