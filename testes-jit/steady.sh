#!/usr/bin/env bash
# testes-jit/steady.sh [--lua BIN] [-v] [NAME] -- does compiled code come to rest?
# Results stay right when code is compiled again and again, or leaves its region
# in every turn, and only the time shows it.  So, for each loop of steady.lua, the
# counts of LUA_JIT_STATS after CALLS calls and after twice as many:
# - more than one more compilation or one more refusal: "compiles"
# - more than 0.3 failed checks a call: "fails"
# - more than 0.9 entries for each item: "enters" (it leaves without a failed check;
#   not asked where each item has a call from 'pcall', which may enter one)
# And for loops with 1200 and 2500 statements of one kind: more than 0.7 s is "long"
# (two sizes: beyond a limit the compiler refuses a loop, and is quick again).
# Those of KNOWN are that way; any other is a failure, and so is a line of KNOWN
# that fits none.  -v: a line for each loop.  NAME: only names that contain it.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
LUA=$HERE/.build/release/lua V= NAME=
while [ $# -gt 0 ]; do case "$1" in --lua) LUA=$(realpath "$2"); shift ;; -v) V=1 ;; -*) sed -n 2,15p "$0"; exit 2 ;; *) NAME=$1 ;; esac; shift; done
[ -x "$LUA" ] || { echo "steady: no $LUA"; exit 2; }
# PATTERN:NAME:RESULT, each a pattern of the shell
KNOWN=(
  # what an exit in a function called by 'pcall' teaches is not used there
  "call:[#-]x*:fails" "call:not x:fails" "call:concat*:fails" "call:new object:fails" "call:x?1 *:fails" "call:x//1 *:fails"
  "huge:x+3:fails"  # the loop begins in tier 1 each time
  "other:x?1 strings:enters" "other:x//1 strings:enters"  # strings to numbers: tier 1
  "*:pcall:enters" "*:xpcall:enters" "leave:call objects:enters"  # calls of functions with '...'
)
CALLS=1000
counts() { LUA_JIT_STATS=1 timeout 60 "$LUA" "$HERE/steady.lua" turns "$1" "$2" "$3" 2>&1 |
  sed -nE 's/.*compiled ([0-9]+), rejected ([0-9]+); entries ([0-9]+); deopts ([0-9]+).*/\1 \2 \3 \4/p'; }
one() {
  local kind=$1 name=$2 p=$3 many=1 a=() b=() r=ok u TIMEFORMAT=%U
  if [ "$kind" = long ]; then
    for u in 1200 2500; do
      b+=($({ time timeout 60 "$LUA" "$HERE/steady.lua" long "$name" "$p" $u >&2 || echo 99; } 2>&1))
      case ${b[-1]} in 0.[0-6]*) ;; *) r=long ;; esac
    done
    printf '%s\t%s\t%s\t%s\n' $r "long $p" "$name" "${b[*]}"; return
  fi
  case $p in leave|huge) many=20 ;; esac
  a=($(counts "$name" "$p" $CALLS)) b=($(counts "$name" "$p" $((2 * CALLS))))
  if [ ${#b[@]} != 4 ] || [ ${#a[@]} != 4 ]; then r=error
  elif [ $((b[0] - a[0])) -gt 1 ] || [ $((b[1] - a[1])) -gt 1 ]; then r=compiles
  # ('leave' and 'huge' make 20 calls for each of the others, with 20 items)
  elif [ $((10 * (b[3] - a[3]))) -gt $((3 * CALLS * many)) ]; then r=fails
  elif [ $p != call ] && [ $((b[2] - a[2])) -gt $((360 * CALLS)) ]; then r=enters; fi
  printf '%s\t%s\t%s\t%s\n' $r "$p" "$name" "${a[*]}, ${b[*]}"
}
export -f one counts; export LUA HERE CALLS
. "$HERE/pool.sh"
out=$("$LUA" "$HERE/steady.lua" | grep -F -- "$NAME" | tr '\t' '\n' | tr '\n' '\0' |
  taskset -c "${GATE_CPUS:-16-31}" xargs -0 -P "$NCPU" -n 3 bash -c 'one "$@"' _ | sort -t$'\t' -k2)
[ -z "$V" ] || printf '%s\n' "$out"
rc=0 n=0 seen=
while IFS=$'\t' read -r r p name what; do
  n=$((n + 1)); [ $r = ok ] && continue
  for i in "${!KNOWN[@]}"; do [[ "$p:$name:$r" == ${KNOWN[i]} ]] && { seen="$seen $i "; continue 2; }; done
  echo "FAIL steady: $p, $name: $r ($what)"; rc=1
done <<<"$out"
[ -n "$NAME" ] || for i in "${!KNOWN[@]}"; do [[ $seen == *" $i "* ]] || { echo "FAIL steady: '${KNOWN[i]}' fits no loop: take it out of the list"; rc=1; }; done
[ $rc = 0 ] && echo "steady: $n loops, all as expected"
exit $rc
