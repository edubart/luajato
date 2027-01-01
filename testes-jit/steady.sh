#!/usr/bin/env bash
# testes-jit/steady.sh [--lua BIN] [-v] [NAME] -- does compiled code come to rest?
# Results stay right when code is compiled again and again, or leaves its region
# in every turn, and only the time shows it.  So, for each loop of steady.lua, the
# counts of LUA_JIT_STATS after CALLS calls and after twice as many:
# - more than one more compilation or one more refusal: "compiles"
# - more than 0.3 failed checks a call: "fails"
# - more than 0.9 entries for each item: "enters" (it leaves without a failed check;
#   not asked where each item has a call from 'pcall', which may enter one)
# Functions with short loops, compiled as a whole: more than 1.5 entries a call is
# "parts" (it was given up, and each loop is entered by itself).
# Fewer than 0.5 entries a call, for all of these: "none" (there is no region).
# And for loops with as many statements of one kind as the compiler takes, and half as many:
# more than 0.7 s is "long", no region for so large a loop is "none".
# Those of KNOWN are that way.  Any other is a failure, and so is one of KNOWN that is right
# by now.  -v: a line for each loop.  NAME: only names that contain it.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
LUA=$HERE/.build/release/lua V= NAME=
while [ $# -gt 0 ]; do case "$1" in --lua) LUA=$(realpath "$2"); shift ;; -v) V=1 ;; -*) sed -n 2,16p "$0"; exit 2 ;; *) NAME=$1 ;; esac; shift; done
[ -x "$LUA" ] || { echo "steady: no $LUA"; exit 2; }
# PATTERN:NAME:RESULT, each a pattern of the shell
NEWOBJ=compiles; [ "${CC:-gcc}" != gcc-14 ] || NEWOBJ=fails  # (its code is larger)
KNOWN=(
  "other:x?1 strings:enters" "other:x//1 strings:enters"  # strings to numbers: tier 1
  "[!c]*:pcall:enters" "[!c]*:xpcall:enters" "leave:call objects:enters"  # calls of functions with '...'
  "odd:x:*:enters" "odd:method of strings:enters" "leave:method of strings:enters" "leave:x:byte:enters"  # methods of strings
  "many:call:fails" "many:method:compiles" "many:new object:$NEWOBJ"  # no room for so many versions
  "long mixed:constructors:none"  # too many names of values
)
[ $NEWOBJ = compiles ] || KNOWN+=("many:concat:fails")
CALLS=1000
counts() { LUA_JIT_STATS=1 timeout 60 "$LUA" "$HERE/steady.lua" "$@" 2>&1 |
  sed -nE 's/.*compiled ([0-9]+), rejected ([0-9]+); entries ([0-9]+); deopts ([0-9]+).*/\1 \2 \3 \4/p'; }
one() {
  local kind=$1 name=$2 p=$3 many=1 calls=$CALLS a=() b=() r=ok u t TIMEFORMAT=%U
  if [ "$kind" = long ]; then
    for u in 50 100; do
      t=$({ time LUA_JIT_STATS=1 timeout 60 "$LUA" "$HERE/steady.lua" long "$name" "$p" $u 2>&1 || echo 99; } 2>&1)
      b+=("${t##*$'\n'}")
      case ${b[-1]} in 0.[0-6]*) ;; *) r=long ;; esac
      [ $r != ok ] || [[ $t =~ "compiled loop at pc "[0-9]+-[0-9]{4} ]] || r=none
    done
    printf '%s\t%s\t%s\t%s\n' $r "long $p" "$name" "${b[*]}"; return
  fi
  case $p in leave|huge) many=20 ;; esac
  [ $kind = turns ] || calls=$((10 * CALLS)) many=10
  a=($(counts $kind "$name" "$p" $calls)) b=($(counts $kind "$name" "$p" $((2 * calls))))
  # (no counts: the program fails)
  if [ ${#b[@]} != 4 ] || [ ${#a[@]} != 4 ]; then r=error
  elif [ $((b[0] - a[0])) -gt 1 ] || [ $((b[1] - a[1])) -gt 1 ]; then r=compiles
  # ('leave' and 'huge' make 20 calls for each of the others, with 20 items)
  elif [ $((10 * (b[3] - a[3]))) -gt $((3 * CALLS * many)) ]; then r=fails
  elif [ $((2 * (b[2] - a[2]))) -lt $calls ]; then r=none
  elif [ $kind = loops ]; then [ $((b[2] - a[2])) -le $((3 * calls / 2)) ] || r=parts
  elif [ $p != call ] && [ $((b[2] - a[2])) -gt $((360 * CALLS)) ]; then r=enters; fi
  [ $kind = turns ] || p="loops $p"
  printf '%s\t%s\t%s\t%s\n' $r "$p" "$name" "${a[*]}, ${b[*]}"
}
export -f one counts; export LUA HERE CALLS
. "$HERE/pool.sh"
out=$("$LUA" "$HERE/steady.lua" | grep -F -- "$NAME" | tr '\t' '\n' | tr '\n' '\0' |
  taskset -c "${GATE_CPUS:-16-31}" xargs -0 -P "$NCPU" -n 3 bash -c 'one "$@"' _ | sort -t$'\t' -k2)
[ -z "$V" ] || printf '%s\n' "$out"
rc=0 n=0 seen=
while IFS=$'\t' read -r r p name what; do
  n=$((n + 1))
  for i in "${!KNOWN[@]}"; do
    k=${KNOWN[i]}
    [[ "$p:$name" == ${k%:*} ]] || continue
    seen="$seen $i "
    [ $r = "${k##*:}" ] || { echo "FAIL steady: $p, $name is $r now, not '${k##*:}': change the list ($what)"; rc=1; }
    continue 2
  done
  [ $r = ok ] || { echo "FAIL steady: $p, $name: $r ($what)"; rc=1; }
done <<<"$out"
[ -n "$NAME" ] || for i in "${!KNOWN[@]}"; do [[ $seen == *" $i "* ]] || { echo "FAIL steady: there is no '${KNOWN[i]}'"; rc=1; }; done
[ $rc = 0 ] && echo "steady: $n loops, all as expected"
exit $rc
