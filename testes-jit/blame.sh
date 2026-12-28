#!/usr/bin/env bash
# testes-jit/blame.sh -- does the JIT cause a fault, and in which function?
#   blame.sh [-n RUNS] [-t SECONDS] [-x] COMMAND...
#   blame.sh ./lua program.lua        blame.sh ./myhost
# COMMAND, which should end by itself, runs with the JIT off and on.  It fails if it prints
# something else than with the JIT off, ends with another status, crashes, or runs for more than
# SECONDS (default: 10 times as long as with the JIT off, and 10 s more).  Then LUA_JIT_COUNT
# (ljit.h) is halved until the one compilation is found that brings the fault.
#   -n RUNS  a fault that comes only now and then: so many runs before one counts as right
#            (default 3)
#   -x       compare only the exit status: for output that is new each time, with a program
#            that finds the fault by itself (assert)
# LUA_JIT_THRESHOLD and the like pass through; LUA_JIT_THRESHOLD=0 often brings a rare fault
# sooner.  Standard input is empty.  Exit status: 0 no fault, 1 one of the JIT, 2 can't tell.
set -u
RUNS=3 LIMIT="" STATUS=0
while getopts n:t:x o; do
  case $o in n) RUNS=$OPTARG ;; t) LIMIT=$OPTARG ;; x) STATUS=1 ;; *) sed -n 2,16p "$0"; exit 2 ;; esac
done
shift $((OPTIND - 1))
[ $# -gt 0 ] && [ "$RUNS" -gt 0 ] || { sed -n 2,16p "$0"; exit 2; }
CMD=("$@")
W=$(mktemp -d) || exit 2
trap 'rm -rf "$W"' EXIT
say() { printf '%s\n' "$*"; }
giveup() { say "$*"; exit 2; }

# run FILE SECONDS VAR=VALUE...: what COMMAND printed, in FILE
run() {
  local f=$1 t=$2 rc; shift 2
  { env -u LUA_JIT -u LUA_JIT_COUNT "$@" timeout -k 2 "$t" "${CMD[@]}"; } < /dev/null > "$W/out" 2> "$W/err"
  rc=$?
  { [ $STATUS = 1 ] || { cat "$W/out"; grep -av '^\[jit\] ' "$W/err"; }; echo "exit status $rc"; } > "$f"
  return $rc
}

# fails RUNS VAR=VALUE...: does one of so many runs fail?  Leaves how in $W/bad
fails() {
  local k n=$1; shift
  for ((k = 0; k < n; k++)); do
    run "$W/now" "$LIMIT" "$@"
    cmp -s "$W/ref" "$W/now" || { mv "$W/now" "$W/bad"; cp "$W/err" "$W/baderr"; return 0; }
  done
  return 1
}

t0=$(date +%s)
run "$W/ref" "${LIMIT:-3600}" LUA_JIT=0; rc=$?
[ $rc != 124 ] || giveup "With the JIT off it does not end within ${LIMIT:-3600} s."
[ $rc -lt 125 ] || giveup "With the JIT off it can't be started or crashes, too (exit status $rc): not the JIT."
: "${LIMIT:=$((($(date +%s) - t0) * 10 + 10))}"
! fails "$RUNS" LUA_JIT=0 || giveup "With the JIT off, two runs differ: fix random seeds, times and addresses in the output, or use -x."

fails "$RUNS" || { say "No fault in $RUNS runs. Try -n 30, or LUA_JIT_THRESHOLD=0 in the environment."; exit 0; }
case $(tail -n 1 "$W/bad") in
  "exit status 124") how="it does not end within $LIMIT s" ;;
  "exit status 1"[3-9][0-9]) how="it crashes, $(tail -n 1 "$W/bad")" ;;
  *) how="the output or exit status differs:"$'\n'$(diff -a "$W/ref" "$W/bad" | head -n 6 | cut -c1-200) ;;
esac
say "With the JIT on, $how"

tier=2
! fails "$RUNS" LUA_JIT_TIER=1 || tier=1
# good: so many compilations are right; bad: so many are not
good=0 bad=1
fails "$RUNS" LUA_JIT_TIER=$tier LUA_JIT_COUNT=0 && giveup "It fails before tier $tier compiles anything."
until fails "$RUNS" LUA_JIT_TIER=$tier LUA_JIT_COUNT=$bad; do
  grep -aq '^\[jit\] last: ' "$W/err" || giveup "The fault is there (tier $tier), but went away while looking for its place: try a larger -n."
  good=$bad bad=$((bad * 2))
done
while [ $((bad - good)) -gt 1 ]; do
  n=$(((good + bad) / 2))
  if fails "$RUNS" LUA_JIT_TIER=$tier LUA_JIT_COUNT=$n; then bad=$n; else good=$n; fi
done
sure=""
fails $((RUNS * 3)) LUA_JIT_TIER=$tier LUA_JIT_COUNT=$good && sure=" (not certain: $good failed once, too; try a larger -n)"
fails $((RUNS * 3)) LUA_JIT_TIER=$tier LUA_JIT_COUNT=$bad || giveup "The fault went away while looking for its place: try a larger -n."

say "For the report:"
say "- the JIT causes it, tier $tier, compilation $bad$sure"
sed -n 's/^\[jit\] last: /- /p' "$W/baderr" | tail -n 1
say "- right with LUA_JIT_TIER=$tier LUA_JIT_COUNT=$good, wrong with $bad: ${LUA_JIT_THRESHOLD:+LUA_JIT_THRESHOLD=$LUA_JIT_THRESHOLD }${CMD[*]}"
say "- LuaJato $(git -C "$(dirname "$0")" log -1 --format=%h 2>/dev/null || echo '(which commit?)'), $(uname -sm)"
exit 1
