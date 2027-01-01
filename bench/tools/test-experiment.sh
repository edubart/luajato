#!/usr/bin/env bash
# Optional live tests take an absolute release binary and optionally its source directory.
set -euo pipefail
cd "$(dirname "$0")/.."
suite=$PWD; source tools/env.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
lua=$LUA55
expect() {
  local code=$1 actual=0
  shift
  ./experiment.sh "$@" >"$tmp/stdout" 2>"$tmp/stderr" || actual=$?
  if [[ $actual != "$code" ]]; then
    cat "$tmp/stdout" "$tmp/stderr" >&2
    echo "Expected $code, received $actual for $*" >&2
    exit 1
  fi
}
"$lua" tools/experiment.lua sample train 42 >"$tmp/sample"
"$lua" tools/experiment.lua sample train 42 | cmp - "$tmp/sample"
./run.sh list --split train 2>/dev/null | cut -d/ -f1,2 | sort -u >"$tmp/areas"
cut -d/ -f1,2 "$tmp/sample" | cmp - "$tmp/areas"
expect 0 find runtime/iteration --limit 2
[[ $(wc -l <"$tmp/stdout") == 3 ]]
for split in train holdout evaluation; do
  expect 0 find / --split "$split" --limit 1000
  tail -n +2 "$tmp/stdout" | cut -f1 >"$tmp/located"
  ./run.sh list --split "$split" 2>/dev/null | cut -f1 >"$tmp/$split.ids"
  cmp "$tmp/$split.ids" "$tmp/located"
  "$lua" tools/experiment.lua select "$split" | cmp - "$tmp/$split.ids"
done
expect 0 grep ':reverse(' --split holdout
grep -Eq '^runtime/inlinecache/library_shadow[[:space:]]cases/runtime/inlinecache/sites.lua:[0-9]+$' "$tmp/stdout"
if grep -q 'stdlib/strings' "$tmp/stdout"; then exit 1; fi
expect 0 grep ':reverse(' --limit 100
[[ $(grep -c '^stdlib/strings/' "$tmp/stdout") == 1 ]]
grep -q '^stdlib/strings/reverse' "$tmp/stdout"
expect 2 grep
expect 2 prepare
expect 2 prepare "$tmp"
expect 2 prepare "$tmp" --jobs 0
expect 2 prepare "$tmp" --cache --reuse
expect 2 quick a b --jobs 0
expect 2 check a stdlib --keep
expect 2 check
expect 2 check a --split all
expect 2 quick a b --keep --keep
expect 2 compare a b stdlib --cpu 0 --jobs 2
expect 2 check a stdlib --cpu 0 --jobs 1
expect 2 quick --build "$tmp" runtime/iteration/next
expect 2 compare --build "$tmp" --grep nonexistent_xyz
grep -q 'No train cases' "$tmp/stderr"
expect 2 quick --build "$tmp" stdlib/strings --grep reverse
expect 0 hot GETTABLE --limit 1
grep -q 'split=train' "$tmp/stdout"
[[ $(wc -l <"$tmp/stdout") == 3 ]]
expect 0 hot runtime/iteration/ipairs --limit 2
grep -q 'similarity' "$tmp/stdout"
expect 2 hot NO_SUCH_OPCODE
expect 2 count
expect 2 count a runtime --whole
expect 2 count a --seeds 0
expect 2 quick a b --whole
expect 2 find --split all
expect 2 quick missing
expect 2 compare missing missing
expect 2 compare a b x --ms 1 --calls 5
expect 2 full a b --split evaluation
expect 2 full a b --jobs 2 --cpu 0
expect 2 full a --pairs 3
stock=$(command -v "$lua")
expect 2 quick "$stock" "" runtime/iteration --out "$tmp/missing/unused"
grep -q "Empty argument" "$tmp/stderr"
expect 2 check "$stock" algorithms/sorting/bubble missing
grep -q 'No exact train target missing' "$tmp/stderr"
expect 2 check "$stock" classic/sunspider/3d-cube
grep -q 'No exact train target' "$tmp/stderr"
"$lua" tools/experiment.lua select all >"$tmp/ids"
./run.sh list 2>/dev/null | cut -f1 | cmp - "$tmp/ids"
if (($# >= 1)); then
  bin=$1
  expect 0 check "$bin" --out "$tmp/all-train"
  cmp "$tmp/train.ids" "$tmp/all-train/cases.txt"
  grep -q "^$(wc -l <"$tmp/train.ids") cases, .* 0 failed," "$tmp/stdout"
  expect 0 check "$bin" --split holdout --out "$tmp/all-holdout"
  cmp "$tmp/holdout.ids" "$tmp/all-holdout/cases.txt"
  grep -q "^$(wc -l <"$tmp/holdout.ids") cases, .* 0 failed," "$tmp/stdout"
  expect 0 check "$bin" --grep ':reverse(' --split holdout --jobs 2 --out "$tmp/code"
  expect 0 grep ':reverse(' --split holdout --limit 1000
  tail -n +2 "$tmp/stdout" | cut -f1 | cmp - "$tmp/code/cases.txt"
  expect 0 check "$bin" classic/sunspider/3d-cube --split evaluation --out "$tmp/check"
  expect 2 check "$bin" algorithms/sorting/bubble --out "$tmp/check"
  expect 0 quick "$bin" "$bin" runtime/iteration runtime/iteration/next --pairs 1 --limit 1 --out "$tmp/run one"
  grep -q 'A/A screen split=train' "$tmp/stdout"
  [[ $(wc -l <"$tmp/stdout") == 5 && ! -e "$tmp/run one/A" && ! -e "$tmp/run one/B" ]]
  [[ $(wc -l <"$tmp/run one/cases.txt") == $(grep -c '^runtime/iteration/' "$tmp/run one/estimates.tsv") ]]
  grep -q "^split/train" "$tmp/run one/groups.tsv"
  grep -q "^cd " "$tmp/run one/command.txt"
  expect 3 summary "$tmp/run one/pairs.tsv"
  expect 3 compare "$bin" "$bin" algorithms/sorting/bubble --pairs 1 --keep --out "$tmp/kept run"
  grep -Eq ' cpu=[0-9]+$' "$tmp/kept run/pairs.tsv"
  status=0
  "$tmp/kept run/replay.sh" --out "$tmp/fresh run" >"$tmp/replay" || status=$?
  [[ $status == 3 ]]
  replay=$(sed -n 's/^run=//p' "$tmp/replay")
  [[ $replay == "$tmp/fresh run" ]]
  for file in cases.txt builds.txt; do cmp "$tmp/kept run/$file" "$replay/$file"; done
  chmod u+w "$tmp/kept run/B"
  printf 'changed' >>"$tmp/kept run/B"
  status=0
  "$tmp/kept run/replay.sh" >/dev/null 2>&1 || status=$?
  [[ $status == 2 ]]
  expect 3 compare "$bin" "$bin" runtime/iteration --jobs 2 --pairs 2 --out "$tmp/parallel"
  cmp "$tmp/run one/cases.txt" "$tmp/parallel/cases.txt"
  awk '/^# paired=/{split($NF,fields,"="); n=split(fields[2],cpu,","); if(n>2)exit 1}
    /^[^#]/ && $1!="case"{if(($1 in core) && core[$1]!=$3)exit 1; core[$1]=$3; used[$3]=1}
    END{if(!n || length(used)!=n)exit 1}' "$tmp/parallel/pairs.tsv"
  expect 2 check "$stock" runtime/iteration --out "$tmp/invalid"
  # Counts repeat, also from another run's copies, and the second time from the cache.
  if "$lua" -e 'os.exit(os.execute("test -x \"${BENCH_QEMU:-$(command -v qemu-x86_64)}\"") and true or false)'; then
    expect 0 count "$bin" runtime/iteration --seeds 2 --out "$tmp/count1"
    expect 0 count "$bin" "$bin" runtime/iteration --seeds 2 --out "$tmp/count2"
    grep -q 'processes=0 ' "$tmp/stdout"
    grep -q 'late=1.0000 total=1.0000, fewer in 0 cases, more in 0' "$tmp/stdout"
    rm -rf .build/counts/"$(sha256sum <"$bin" | cut -c1-16)"
    expect 0 count "$bin" runtime/iteration --seeds 2 --out "$tmp/count3"
    awk -F'\t' 'NR==FNR{a[$1]=$7; next} FNR>1 && ($7/a[$1]>1.0005 || $7/a[$1]<0.9995){print $1, a[$1], $7; bad=1} END{exit bad}' \
      "$tmp/count1/counts.tsv" "$tmp/count3/counts.tsv"
  fi
  cpu=$(awk '/^Cpus_allowed_list:/ {print $2}' /proc/self/status |cut -d, -f1 |cut -d- -f1)
  path=/sys/devices/system/cpu/cpu$cpu/topology/thread_siblings_list
  group=$cpu
  if [[ -r $path ]]; then read -r group <"$path"; fi
  exec 8>>"/tmp/luajato-cores-$UID/core-$group"
  flock -n 8
  CORES_WAIT=0 expect 75 check "$bin" runtime/iteration --cpu "$cpu"
  flock -n -s 8   # tests and counts share a core, a timing has it alone
  CORES_WAIT=0 expect 0 check "$bin" runtime/iteration --cpu "$cpu"
  CORES_WAIT=0 expect 75 quick "$bin" "$bin" runtime/iteration --cpu "$cpu"
  exec 8>&-
  ./lengths.sh "$bin" "$bin" runtime/iteration/next runtime/iteration/pairs --ms 0,10 --runs 2 >"$tmp/lengths"
  [[ $(grep -Ec '^(0|10)[[:space:]]2[[:space:]]' "$tmp/lengths") == 2 ]]
  if ./lengths.sh /bin/false /bin/false runtime/iteration/next --runs 1 >"$tmp/stdout" 2>"$tmp/stderr"; then exit 1; fi
  grep -q 'wrong answer or crash in runtime/iteration/next' "$tmp/stderr"
fi
if (($# == 2)); then
  mkdir "$tmp/private builds"
  TMPDIR="$tmp/private builds" expect 0 prepare "$2" --cache
  build=$(cat "$tmp/stdout")
  [[ $build == "$tmp/private builds/"* && ! $build/lua.c -ef $2/lua.c ]]
  cmp "$bin" "$build/base"
  archive="$tmp/private builds/luajato-bench-cache-$UID/build.tar"
  stamp=$(stat -c %y "$archive")
  TMPDIR="$tmp/private builds" expect 0 prepare "$2" --cache
  cached=$(cat "$tmp/stdout")
  [[ $stamp == "$(stat -c %y "$archive")" && ! $build/lua.o -ef $cached/lua.o ]]
  cmp "$bin" "$cached/base"
  if [[ -f $build/.lto-cache/cachedata ]]; then
    cmp "$build/.lto-cache/cachedata" "$cached/.lto-cache/cachedata"
    [[ ! $build/.lto-cache/cachedata -ef $cached/.lto-cache/cachedata ]]
  fi
  touch "$cached/liblua.a"
  expect 0 quick --build "$cached" runtime/iteration/next
  cmp "$bin" "$cached/lua"
  printf '\n$(error changed makefile)\n' >>"$cached/makefile"
  TMPDIR="$tmp/private builds" expect 2 prepare "$cached" --cache
  grep -q 'changed makefile' "$tmp/stderr"
  expect 0 quick --build "$build" runtime/iteration/next --out "$tmp/skipped"
  grep -q 'Byte-identical' "$tmp/stdout"
  [[ ! -e $tmp/skipped ]]
  TMPDIR="$tmp" expect 0 prepare "$build" --reuse
  other=$(cat "$tmp/stdout")
  [[ ! $build/lua.o -ef $other/lua.o ]]
  cmp "$build/base" "$other/base"
  printf '\nint test_marker(void); int test_marker(void) {return 1;}\n' >>"$build/lua.c"
  expect 0 check --build "$build" runtime/iteration/next --out "$tmp/check-build"
  expect 0 quick --build "$build" runtime/iteration/next --out "$tmp/timed"
  grep -q 'A/B screen' "$tmp/stdout"
  cmp "$bin" "$build/base"
  cmp "$bin" "$other/lua"
  printf '\n#error test build failure\n' >>"$build/lua.c"
  expect 2 compare --build "$build" runtime/iteration/next --out "$tmp/broken"
  grep -q 'Build failed' "$tmp/stderr"
  [[ ! -e $tmp/broken ]]
fi
echo "Experiment interface checks passed."
