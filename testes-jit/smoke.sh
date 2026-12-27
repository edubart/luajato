#!/usr/bin/env bash
# testes-jit/smoke.sh [--no-jit] LUA [RUNNER ...] -- is this 'lua' fit to be given away?
# Seconds, a minute under emulation.  Needs no stock Lua, no compiler and no GNU tools:
#   smoke.sh ./lua                  smoke.sh ./lua qemu-riscv64 -L /usr/riscv64-linux-gnu
#   jit     the JIT is in it and compiles a loop (--no-jit: it is a plain interpreter)
#   cases   some Lua tests do the same as with LUA_JIT=0, and none dies
#   suite   some of the upstream testes files, everything compiled
# The release workflow runs it on each binary.  It does not replace check.sh or port.sh.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
JIT=1; [ "${1:-}" != --no-jit ] || { JIT=0; shift; }
[ $# -gt 0 ] || { sed -n 2,9p "$0"; exit 2; }
BIN=$(cd "$(dirname "$1")" && pwd)/$(basename "$1"); shift
OUT=$HERE/.build/smoke; rm -rf "$OUT"; mkdir -p "$OUT/bin"
printf '#!/bin/bash\nexec %s "%s" "$@"\n' "$*" "$BIN" > "$OUT/bin/lua"; chmod +x "$OUT/bin/lua"
export OUT HERE JIT PATH="$OUT/bin:$PATH" LC_ALL=C; FAILS=0
ulimit -S -t 200  # (seconds of CPU time for each program, for hangs)
report() {     # NAME STATUS TEXT
  if [ "$2" = 0 ]; then echo "PASS $1: $3"; else echo "FAIL $1: $3"; FAILS=$((FAILS + 1)); fi
}
runjobs() { xargs -P "$(getconf _NPROCESSORS_ONLN)" -L 1 bash -c '"$@"' _; }

LUA_JIT_STATS=1 lua -e 'local s = 0; for i = 1, 1e6 do s = s + i end; print(s)' > "$OUT/jit.log" 2>&1
grep -q '^500000500000' "$OUT/jit.log" &&
  [ "$(grep -c '^\[jit\] tier2: compiled loop' "$OUT/jit.log")" = $JIT ]
report jit $? "$([ $JIT = 1 ] && echo yes || echo 'none, as asked'), $(lua -v 2>&1 | tr -d '\r')"

case1() {      # FILE: with LUA_JIT=0, all compiled at once, and by default
  local o m; o=$OUT/$(basename "$1")
  cd "$(dirname "$1")" || return 1
  for m in LUA_JIT=0 LUA_JIT_THRESHOLD=0 LUA_JIT=1; do
    env $m lua "$(basename "$1")" > "$o.$m" 2>&1 < /dev/null; echo "exit=$?" >> "$o.$m"
    cmp "$o.LUA_JIT=0" "$o.$m" && ! grep -qE '^exit=(12[4-9]|1[3-9].|2..)$' "$o.$m" ||
      { echo "FAILED $1 [$m]"; tail -n 5 "$o.$m"; return 1; }
  done
}
suite1() {     # FILE
  cd "$HERE/../testes" || return 1
  LUA_JIT_THRESHOLD=0 lua -e "_port=true" -W ../testes-jit/suite.lua -port "$1" > "$OUT/$1.log" 2>&1 < /dev/null &&
    grep -q '^final OK' "$OUT/$1.log" || { echo "FAILED $1"; tail -n 5 "$OUT/$1.log"; return 1; }
}
export -f case1 suite1
FILES=$(cd "$HERE/suite" && ls programs/*.lua lib/{base,strings,tablelib,mathlib}.lua lang/{calls,coroutines,metamethods,forloops}.lua)
(cd "$HERE/suite" && printf "case1 $HERE/suite/%s\n" $FILES | runjobs)
report cases $? "$(echo $FILES)"
FILES="calls closure coroutine events goto locals math nextvar pm sort strings tpack utf8 vararg"
printf 'suite1 %s.lua\n' $FILES | runjobs
report suite $? "$FILES"
[ $FAILS = 0 ]
