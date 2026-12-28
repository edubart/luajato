#!/usr/bin/env bash
# testes-jit/smoke.sh [--no-jit] LUA [RUNNER ...] -- is this 'lua' fit to be given away?
# Seconds, two minutes under emulation.  Needs no stock Lua, no compiler and no GNU tools:
#   smoke.sh ./lua                  smoke.sh ./lua qemu-riscv64 -L /usr/riscv64-linux-gnu
#   jit     the JIT is in it, compiles a loop, and can be switched off (--no-jit: it is a plain interpreter)
#   cases   Lua tests do the same as with LUA_JIT=0 in tier 1 alone, in both tiers at once and by default
#   suite   the upstream testes files, in the same ways
# (with --no-jit once each, in the interpreter)
# The release workflow runs it on each binary.  It does not replace check.sh or port.sh.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
JIT=1; [ "${1:-}" != --no-jit ] || { JIT=0; shift; }
[ $# -gt 0 ] || { sed -n 2,10p "$0"; exit 2; }
BIN=$(cd "$(dirname "$1")" && pwd)/$(basename "$1"); shift
OUT=$HERE/.build/smoke; rm -rf "$OUT"; mkdir -p "$OUT/bin"
printf '#!/bin/bash\nexec %s "%s" "$@"\n' "$*" "$BIN" > "$OUT/bin/lua"; chmod +x "$OUT/bin/lua"
export OUT HERE JIT PATH="$OUT/bin:$PATH" LC_ALL=C; FAILS=0
ulimit -S -t 200  # (seconds of CPU time for each program, for hangs)
report() {     # NAME STATUS TEXT
  if [ "$2" = 0 ]; then echo "PASS $1: $3"; else echo "FAIL $1: $3"; FAILS=$((FAILS + 1)); fi
}
runjobs() { xargs -P "$(getconf _NPROCESSORS_ONLN)" -L 1 bash -c '"$@"' _; }

jit1() {       # SETTING N: the loop runs, and gives N regions of tier 2
  env $1 LUA_JIT_STATS=1 lua -e 'local s = 0; for i = 1, 1e6 do s = s + i end; print(s)' > "$OUT/jit.log" 2>&1
  grep -q '^500000500000' "$OUT/jit.log" && [ "$(grep -c '^\[jit\] tier2: compiled loop' "$OUT/jit.log")" = $2 ]
}
jit1 LUA_JIT=1 $JIT && jit1 LUA_JIT_TIER=1 0 && jit1 LUA_JIT=0 0
report jit $? "$([ $JIT = 1 ] && echo yes || echo 'none, as asked'), $(lua -v 2>&1 | tr -d '\r')"

# Together these reach nearly all that the whole of cases/, suite/ and testes/ reaches in the C code of Lua and of both
# tiers and in the stencils: each was taken for what it adds for its time, and prints nothing that depends on the
# machine.
CASES="
  cases: c_sort_calls c_sort_nontable call_tail_hook core_hintflip2 core_longbody debug_traceback_names
  gc_barrier_states iter_ipairs iter_lua mem_code_later mm_hooks mm_loops store_barriers t2_carry t2_ccall
  t2_class_cycle t2_ctor_nils t2_field t2_fmod t2_fn_loops t2_fn_more t2_index t2_inl_compose t2_intflt
  t2_ipairs_items t2_items t2_iter_inl t2_known_arith t2_late_items t2_lib_more t2_loop_leave t2_method_chain
  t2_method_table t2_mm_uptab t2_nest t2_order t2_pcall t2_pcall_rest t2_ret_known t2_slot_table t2_spill
  t2_spill_hooks t2_str_order t2_str_sub t2_val_carrynum t2_val_classlist_str t2_val_copylist t2_val_extstr
  t2_val_findsure t2_val_formatmeta t2_val_guess t2_val_indexforms t2_val_learn t2_val_libany t2_val_libforms
  t2_val_librest t2_val_mixmod t2_val_newforms t2_val_nextkey t2_val_oddtabs t2_val_openways t2_val_ownlist
  t2_val_rare t2_val_rarer t2_val_small t2_val_steps t2_val_string t2_val_stringforms t2_val_types
  t2_val_unpack_ends t2_val_upto t2_ver_cap t2_ver_turns table_audit table_audit_ctor table_fresh_changed
  tr_cmp_mixed tr_loopobj tr_mixmm tr_spill_type tr_unread
  suite/debug: hooks messages
  suite/lang: forloops gc registers syntax
  suite/lib: corners iolib standalone strings tablelib
  suite/libs: luafun lulpeg penlight serpent teal
  suite/programs: algorithms gamelogic numeric"
SUITE="
  api attrib big bitwise calls closure code coroutine cstack db events gc gengc goto literals locals main math
  memerr nextvar pm sort strings tpack utf8 vararg verybig"
[ $JIT = 1 ] && MODES="off tier1 thr0 dflt" || MODES=off; export MODES

run1() {       # MODE OUTPUT ARG...: 'lua ARG...' ends without an error
  local e; case $1 in
    off) e="LUA_JIT=0" ;; tier1) e="LUA_JIT_THRESHOLD=0 LUA_JIT_TIER=1" ;;
    thr0) e="LUA_JIT_THRESHOLD=0" ;; dflt) e="LUA_JIT=1" ;;
  esac
  env $e lua "${@:3}" > "$2" 2>&1 < /dev/null
}
case1() {      # FILE
  local o m r=0; o=$OUT/$(basename "$1"); cd "$HERE/$(dirname "$1")" || return 1
  for m in $MODES; do
    run1 $m "$o.$m" "$(basename "$1")" && cmp "$o.off" "$o.$m" ||
      { r=1; echo "FAILED $1 [$m]"; tail -n 5 "$o.$m"; }
  done; return $r
}
suite1() {     # FILE
  local o m r=0; o=$OUT/testes-$1; cd "$HERE/../testes" || return 1
  for m in $MODES; do
    run1 $m "$o.$m" -e "_port=true" -W ../testes-jit/suite.lua -port "$1" && grep -q '^final OK' "$o.$m" ||
      { r=1; echo "FAILED testes/$1 [$m]"; tail -n 5 "$o.$m"; }
  done; return $r
}
export -f run1 case1 suite1
for w in $CASES; do
  case $w in *:) d=${w%:} ;; *) echo "case1 $d/$w.lua" ;; esac
done | runjobs
report cases $? "$(echo $CASES | tr ' ' '\n' | grep -vc :) files: $MODES"
printf 'suite1 %s.lua\n' $SUITE | runjobs
report suite $? "$(echo $SUITE | wc -w) files: $MODES"
[ $FAILS = 0 ]
