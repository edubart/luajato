#!/usr/bin/env bash
# testes-jit/smoke.sh LUA [RUNNER ...] -- is this 'lua' fit to be given away?  Seconds, also
# under emulation, and nothing but LUA is needed (no stock Lua, no compiler):
#   smoke.sh ./lua                  smoke.sh ./lua qemu-riscv64 -L /usr/riscv64-linux-gnu
#   jit     the JIT is in it and compiles a loop
#   cases   some Lua tests: the same output as with LUA_JIT=0
#   suite   some of the upstream testes files, everything compiled
#   modules C modules can be loaded (testes/attrib.lua), if testes/libs is built
# The release workflow runs it on each binary.  It does not replace check.sh or port.sh.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
[ $# -gt 0 ] || { sed -n 2,9p "$0"; exit 2; }
BIN=$(realpath "$1"); shift
export GATE_CPUS=${GATE_CPUS:-0-$(($(nproc) - 1))}
. "$HERE/pool.sh"
OUT=$HERE/.build/smoke; rm -rf "$OUT"; mkdir -p "$OUT/bin"
if [ $# -gt 0 ]; then  # (tests start 'lua' by its name)
  printf '#!/bin/bash\nexec %s "%s" "$@"\n' "$*" "$BIN" > "$OUT/bin/lua"; chmod +x "$OUT/bin/lua"
else ln -s "$BIN" "$OUT/bin/lua"; fi
LUA=$OUT/bin/lua; FAILS=0
report() {     # NAME STATUS TEXT
  if [ "$2" = 0 ]; then echo "PASS $1: $3"; else echo "FAIL $1: $3"; FAILS=$((FAILS + 1)); fi
}

LUA_JIT_STATS=1 timeout 60 "$LUA" -e 'local s = 0; for i = 1, 1e6 do s = s + i end; print(s)' > "$OUT/jit.log" 2>&1
grep -qx 500000500000 "$OUT/jit.log" && grep -q '^\[jit\] tier2: compiled loop' "$OUT/jit.log"
report jit $? "$("$LUA" -v 2>&1)"

"$HERE/run.sh" --self --lua "$LUA" --mode thr0,dflt --out "$OUT/cases" "$HERE"/suite/programs \
  "$HERE"/suite/lib/{base,strings,tablelib,mathlib}.lua "$HERE"/suite/lang/{calls,coroutines,metamethods,forloops}.lua \
  > "$OUT/cases.log" 2>&1
rc=$?; report cases $rc "$(tail -n 1 "$OUT/cases.log")"
[ $rc = 0 ] || cat "$OUT/cases.log"

suite1() {     # FILE [-port]
  (cd "$HERE/../testes" && ulimit -S -s 1100 && : | env -i PATH="$OUT/bin:$PATH" HOME="$OUT" LUA_JIT_THRESHOLD=0 \
    timeout -k 3 200 lua ${2:+-e "_port=true"} -W "$HERE/suite.lua" ${2:-} "$1") > "$OUT/$1.log" 2>&1 &&
    grep -q '^final OK' "$OUT/$1.log" || { echo "FAILED $1"; tail -n 5 "$OUT/$1.log"; return 1; }
}
export -f suite1; export OUT HERE
FILES="calls closure coroutine events goto locals math nextvar pm sort strings tpack utf8 vararg"
printf 'suite1 %s.lua -port\n' $FILES | runjobs smoke
report suite $? "$FILES"
if [ -e "$HERE/../testes/libs/lib1.so" ]; then suite1 attrib.lua; report modules $? "attrib"
else echo "---- modules: not tested, testes/libs is not built"; fi
[ $FAILS = 0 ]
