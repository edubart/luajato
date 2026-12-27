#!/usr/bin/env bash
# testes-jit/mini.sh -- miniqlua.h, QLua in a single file: makes it, and with each
# compiler builds the 'lua' program from it for the Lua tests (run.sh, decide.sh),
# and programs that embed it (mini.c).
#   mini.sh [--light] [CC ...]      default: gcc; others: gcc-14, gcc-15, clang
# --light: without the Lua tests, which are only for the JIT.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SRC=$(cd "$HERE/.." && pwd)
LIGHT=0; [ "${1:-}" = --light ] && { LIGHT=1; shift; }
[ $# -gt 0 ] || set -- gcc
B=$HERE/.build/mini; rm -rf "$B"; mkdir -p "$B"
make -C "$SRC" -j"$(nproc)" miniqlua.h > "$B/make.log" 2>&1 || { tail -5 "$B/make.log"; echo "mini: FAILED"; exit 1; }
cp "$SRC/miniqlua.h" "$B"
rc=0
# runs NAME JIT PROGRAM: it prints nothing, and has compiled code if JIT is 1.  (A small
# C stack: tail calls of helpers have to be some)
runs() {
  local out; out=$(ulimit -s 512; LUA_JIT_STATS=1 timeout 60 "$3" 2>&1) || out+=" (exit $?)"
  [ "$(grep -v '^\[jit\]' <<< "$out")" = "" ] || { echo "FAIL $1: $(head -c 600 <<< "$out")"; rc=1; }
  [ "$(grep -c 'compiled [1-9]' <<< "$out")" = $((3 * $2)) ] || { echo "FAIL $1: JIT is not $2"; rc=1; }
}
# ok NAME CMD...: CMD succeeds and prints nothing (warnings count)
ok() {
  local n=$1 out; shift
  out=$("$@" 2>&1) && [ -z "$out" ] || { echo "FAIL $n: $(head -c 600 <<< "$out")"; rc=1; }
}
one() {  # CC
  local cc=$1 d=$B/${1//\//_} jit=1 pids= rc=0 w="-Wall -Wextra -I$B"
  mkdir -p "$d"
  # what the head of the file promises: a JIT for GCC 14 or newer
  $cc -E -x c - > /dev/null 2>&1 <<< $'#if __GNUC__ < 14 || defined __clang__\n#error\n#endif' || jit=0
  printf '#define LUA_IMPL\n#include "miniqlua.h"\n' > "$d/impl.c"
  { ok "$cc lua" $cc -O2 $w -DLUA_MAKE_LUA -Wl,-E -o "$d/lua" "$d/impl.c" -lm; exit $rc; } & pids+=" $!"
  { ok "$cc embed" $cc -O2 $w -o "$d/embed" "$d/impl.c" "$HERE/mini.c" -lm
    runs "$cc embed" $jit "$d/embed"
    LUA_JIT=0 runs "$cc LUA_JIT=0" 0 "$d/embed"; exit $rc; } & pids+=" $!"
  { ok "$cc shared" $cc -Og -g $w -fPIC -shared -o "$d/libmini.so" "$d/impl.c" -lm
    ok "$cc shared" $cc $w -o "$d/dyn" "$HERE/mini.c" "$d/libmini.so" "-Wl,-rpath,$d"
    runs "$cc shared" $jit "$d/dyn"; exit $rc; } & pids+=" $!"
  { printf '#define LUA_IMPL_PART 1\n' | cat - "$d/impl.c" > "$d/part1.c"
    printf '#define LUA_IMPL_PART 2\n' | cat - "$d/impl.c" > "$d/part2.c"
    ok "$cc parts" $cc -O2 $w -o "$d/parts" "$d/part1.c" "$d/part2.c" "$HERE/mini.c" -lm
    runs "$cc parts" $jit "$d/parts"; exit $rc; } & pids+=" $!"
  { ok "$cc no JIT" $cc -O1 $w -DLUA_NO_JIT -o "$d/nojit" "$d/impl.c" "$HERE/mini.c" -lm
    runs "$cc no JIT" 0 "$d/nojit"; exit $rc; } & pids+=" $!"
  for p in $pids; do wait "$p" || rc=1; done
  # (the plain interpreter needs no Lua tests: NaN's sign depends on its compiler)
  [ $rc = 0 ] && [ $LIGHT = 0 ] && [ $jit = 1 ] || return $rc
  "$HERE/run.sh" --mode thr0,dflt --lua "$d/lua" --out "$d/run" > "$d/run.log" 2>&1 ||
    { grep -E 'DIFF|FAIL|TIMEOUT' "$d/run.log" | head -n 12; rc=1; }
  "$HERE/decide.sh" --lua "$d/lua" > "$d/decide.log" 2>&1 ||
    { grep FAIL "$d/decide.log" | head -n 12; rc=1; }
  return $rc
}
fail=0
for cc in "$@"; do
  if one "$cc"; then echo "mini: $cc OK"; else echo "mini: $cc FAILED (logs: $B/${cc//\//_})"; fail=1; fi
done
exit $fail
