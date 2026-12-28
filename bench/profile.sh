#!/usr/bin/env bash
# bench/profile.sh BUILD TARGET... [--split S] [--calls N] [--label L] -- where
# the time of a LuaJato build goes, for benchmark cases (as 'experiment.sh quick'):
#  1. perf record with LUA_JIT_DUMP over N checked calls of each case (default:
#     enough for about a second); each sample is put in a category
#     (tools/profile.lua): interpreter, tier-1 code by kind of opcode, tier-2
#     regions, helpers, the compiler, garbage collector, tables, strings, ...
#  2. a LUA_JIT_STATS=1 run: which loops got no region, and why.
# Results: bench/.build/profile/L.{tsv,md} (default latest). Needs perf; without
# hardware counters it samples by time.
set -euo pipefail
export LC_ALL=C
suite=$(cd "$(dirname "$0")" && pwd)
die() { echo "profile.sh: $*" >&2; exit 2; }
split=train calls= label=latest bin= targets=()
while (($#)); do
  case $1 in
    --split) split=$2; shift 2 ;;
    --calls) calls=$2; shift 2 ;;
    --label) label=$2; shift 2 ;;
    --*) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
    *) if [[ $bin ]]; then targets+=("$1"); else bin=$(realpath "$1"); fi; shift ;;
  esac
done
[[ $bin && ${#targets[@]} -gt 0 ]] || { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
source "$suite/tools/env.sh"
source "$suite/tools/cores.sh"
perf=   # (Ubuntu's /usr/bin/perf only looks for one made for the running kernel)
for p in perf /usr/lib/linux-tools/*/perf; do
  if "$p" --version >/dev/null 2>&1; then perf=$p; break; fi
done
[[ $perf ]] || die 'no perf'
cd "$suite"
ids=$("$LUA55" tools/experiment.lua select "$split" "${targets[@]}")
out=.build/profile; mkdir -p "$out"
tmp=$(mktemp -d "$suite/.build/prof.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
event=cycles:u
[[ ! -d /sys/bus/event_source/devices/cpu_core ]] || event=cpu_core/cycles/u
works() { "$perf" record -q -e "$event" -o "$tmp/try" true >/dev/null 2>&1; }
works || { event=cpu-clock:u; works; } || die 'perf record does not work here (perf_event_paranoid must be <= 2)'

cores -x 1
clean=(env -i PATH="$PATH" LC_ALL=C)
dirs=()
"$LUA55" - $ids >"$tmp/list" <<'LUA'
local want, expected = {}, dofile("expected.lua")
for _, id in ipairs(arg) do want[id] = true end
for _, c in ipairs(dofile("catalog.lua")) do
  if want[c.id] then io.write(table.concat({ c.id, c.file, c.name, c.kind, c.size, expected[c.id] }, "\0"), "\0") end
end
LUA
while IFS= read -r -d '' id && IFS= read -r -d '' file && IFS= read -r -d '' name &&
      IFS= read -r -d '' kind && IFS= read -r -d '' size && IFS= read -r -d '' answer; do
  d=$tmp/${id//\//_}; mkdir -p "$d/dump"; dirs+=("$d")
  echo "$id" >"$d/name"; echo "$bin" >"$d/bin"
  args=(worker.lua "$file" "$name" "$kind" "$size" check 1 "$answer")
  n=$calls
  if [[ ! $n ]]; then
    t=$("${clean[@]}" taskset -c "$cpus" "$bin" "${args[@]:0:5}" time 20 "$answer" 1 3 |
      awk '{split($4, b, ","); print int(1e6 * $3 / b[3]) + 1}')
    n=$((t < 2 ? 2 : t))
  fi
  "${clean[@]}" LUA_JIT_DUMP="$d/dump" taskset -c "$cpus" "$perf" record -q -e "$event" -F max -m 16 \
    -o "$d/perf.data" "$bin" "${args[@]}" "$n" >"$d/out" 2>"$d/err" &&
  "$perf" script -i "$d/perf.data" --show-mmap-events -F ip,sym,dso >"$d/script.txt" 2>/dev/null &&
  "$LUA55" tools/profile.lua attr "$suite/.." "$d" || die "$id: $(head -c 300 "$d/err")"
  rm -f "$d/perf.data" "$d/script.txt"
  "${clean[@]}" LUA_JIT_STATS=1 "$bin" "${args[@]}" "$n" >"$d/out" 2>"$d/stats.txt" || die "$id failed"
done <"$tmp/list"
"$LUA55" tools/profile.lua report "$out/$label.tsv" "$out/$label.md" "${dirs[@]}"
echo "event $event" >>"$out/$label.md"
cat "$out/$label.md"
echo "== $suite/$out/$label.md" >&2
