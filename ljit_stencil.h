/*
** $Id: ljit_stencil.h $
** Copy-and-patch JIT: stencil ABI, holes and operand macros
** See Copyright Notice in lua.h
**
** Included ONLY by stencil sources ljit_s_<fam>.c, which are compiled
** with the fixed STENCIL_CFLAGS of the makefile (never with user CFLAGS)
** and turned into machine-code templates by ljitgen.lua.  Besides
** it only ljit_t2regs.h and the machines' headers name '_JIT_*' symbols.
**
** FAMILY AUTHOR GUIDE
** ------------------
** Files: ljit_s_<fam>.c holds stencils (compiled ONLY with the makefile's
** STENCIL_CFLAGS, -O2, single fragment); ljit_r_<fam>.c holds the
** family's normal-ABI helpers and, if it has variants, its selector
** (ljit.c 'familyof' maps opcodes to selectors).  The makefile picks
** up both kinds of files by wildcard.
**
** Add a stencil: 'JIT_STENCIL(OPNAME) { ...; JIT_NEXT(); }' in your
** ljit_s_<fam>.c.  'jit_st_<OPNAME>' is the opcode's default stencil:
** nothing else to register.  Opcodes without one compile to the per-pc
** exit stub (exit to the interpreter before that pc), so each opcode can
** land alone.  Variants: 'JIT_STENCIL(OPNAME__tag)'; pick them in
** 'luaJ_select_<fam>(J, pc)' (ljit_r_<fam>.c), which returns JIT_ST_<name>
** (enum generated in ljit_stencils.h) or JIT_ST_NONE for the default;
** it may set J->pcinfo[pc].post to a POST companion (e.g. CALL__post),
** laid out right after the main stencil (JIT_GOTO(POST) falls into it).
** A selector decides from the bytecode alone (operands, constants,
** neighbouring instructions), never from guesses about run-time types.
** Every generated stencil must be selectable: gate.sh runs
** testes-jit/stencilrefs.lua.
** Helper: 'LUAJ_HELPER void luaJ_h_foo (...) [LUAJ_COLD];' declared in
** ljit_emit.h, defined in ljit_r_<fam>.c.  Stencils may call only
** luaJ_h_* and Lua core internals 'luaX_*' (luaV_finishget, luaD_precall,
** luaH_*, ...), never the lua_* API; ljitgen fails the build otherwise,
** and on any unknown relocation or '_JIT_' symbol.
**
** Layout: ljitgen keeps only the hot trace (GCC's fall-through path from
** the entry: put the likely case first) in the main part, ending in a
** strippable jump; every other block goes to the cold part.  A stencil
** whose speed depends on that split is declared with
** 'JIT_STENCIL_STRAIGHT(name)' (re-layout must succeed).
**
** Holes (values the emitter patches per pc, see the declarations below):
**   JIT_RA/RB/RC, JIT_vRA/vRB/vRC   slots R[A], R[B], R[C] (vB/vC in ivABC)
**   JIT_U32(A|B|C|BX|AX|K|CALLST|NPARAMS|FSIZE)  small unsigned
**   JIT_S32(SB|SC|SBX|KB_HASH|KC_HASH)   signed 32 bits
**   JIT_U64(PC0|PC1)                &code[pc], &code[pc+1]
**   JIT_U64(T2REF)                  tier-2 region of a back-edge (ljit_t2.h)
**   JIT_U64(TPL)                    template of a constructor (ljit_emit.h)
**   JIT_KB/KC/KBX/KAX               &K[B], &K[C], &K[Bx], &K[Ax of next]
**   JIT_GOTO(h) / JIT_ADDR(h), h in:
**     CONT   next instruction (pc+1; pc+2 after an arithmetic op, which
**            skips its MMBIN*, or after an EXTRAARG user)
**     SKIP   pc+2;  TARGET  branch target (JMP, FOR*, TFOR*; for
**            compare/test: the target of the fused JMP; for arithmetic:
**            the out-of-line MMBIN* stencil at pc+1 = the slow path)
**     X0/X1/X2  exit to the interpreter before pc/pc+1/pc+2 (J_INTERP)
**     XT     exit before TARGET;  POST  companion
**   JIT_EXIT(J_*) returns to the driver (lvm.c).  Fused pairs: compare/
**   test + JMP, arithmetic + MMBIN*: the consumed pc keeps its own
**   standalone stencil out of line (its pcmap entry), selected as usual.
**
** Compilers: GCC (14 or newer) and clang on Linux, MinGW GCC on Windows (check.sh,
** CC=clang check.sh, port.sh windows).  Tail calls of helpers that take more
** arguments than a stencil: JIT_TAILHELPER(luaJ_h_foo)(L, ci, base, ...),
** and in the helper JIT_CONTINUE (ljit_emit.h).
**
** Rules that matter most (full list: invariants I1-I20 in ljit.h):
** - JIT_SAVEPC() (savedpc = PC1) before anything that can raise, run the
**   GC, call out, yield or hook (I1).
** - L->top at GC points as in lvm.c: JIT_SAVESTATE() for Protect-style
**   calls; ra+1 for NEWTABLE/CLOSURE; ... (I2, I3).
** - After a helper that can reallocate the stack (calls, metamethods,
**   GC with finalizers): JIT_RELOADBASE() and JIT_POLL(X1) (I4, I5).
** - Slot writes are value+tag (setobj*, set*value), never a 16-byte
**   StackValue struct copy (I10).
** - Exits only at instruction boundaries: never exit after a side effect
**   through X0 (I7).  Never run with hooks (L->hookmask) on (I6).
** - No static data, no string literals, no address constants (GCC would
**   emit absolute relocations); lua_assert works in test builds.
**
** Build and look: 'make' (or 'make JIT=0' for the plain interpreter);
** 'objdump -dr ljit_s_<fam>.o' shows each stencil and its holes;
** ljit_stencils.h lists stencils and helpers.  Test one opcode in seconds:
**   LUA_JIT_THRESHOLD=0 timeout 10 ./lua t.lua
** and add LUA_JIT_STRESS=exit to re-enter through the pcmap after every
** instruction.  Then the upstream suite (about 3 s):
**   cd testes && ulimit -S -s 1100 &&
**     : | timeout 120 ../lua -e "_port=true" -W all.lua
** under LUA_JIT_THRESHOLD=0, with and without LUA_JIT_STRESS=exit, and
** in a test-mode build (make TESTS="-DLUA_USER_H='\"ltests.h\"' -Og -g").
*/

#ifndef ljit_stencil_h
#define ljit_stencil_h

#if !defined(LUA_CORE)
#define LUA_CORE
#endif

#include "lprefix.h"

#include <stdint.h>

#include "lua.h"

#include "ldebug.h"
#include "ldo.h"
#include "lfunc.h"
#include "lgc.h"
#include "lobject.h"
#include "lopcodes.h"
#include "lstate.h"
#include "lstring.h"
#include "ltable.h"
#include "ltm.h"
#include "lvm.h"

#include "ljit_emit.h"

#if !defined(LUA_USE_JIT)
#error "stencils need LUA_USE_JIT (they share the core's -D flags)"
#endif


/*
** {======================================================
** Signature and control transfer
** =======================================================
*/

/* tail call of helper 'f' with more arguments than a stencil has.  clang's
   musttail does not take it, and GCC 14 has none: they make it one at -O2, and
   ljitgen, which reads '.ljit.tail', fails if they did not */
#if defined(JIT_INFILE) && !__has_attribute(musttail)
#define JIT_TAILHELPER(f)	return f
#elif defined(__clang__) || !__has_attribute(musttail)
#define JIT_TAILHELPER(f)  \
	return __extension__ ({ JIT_NOTE(".ljit.tail", tail_, #f); f; })
#else
#define JIT_TAILHELPER(f)	JIT_MUSTTAIL return f
#endif

/* tier 1: three registers (JIT_PN, of the backend) */
#define JIT_PARAMS	lua_State *L, CallInfo *ci, StkId base
#define JIT_ARGS	L, ci, base
#define JIT_CI	ci	/* (tier 2 has a value in its register) */

typedef JIT_PN uintptr_t (*JitFn) (JIT_PARAMS);

/* define the stencil 'jit_st_<name>' with the parameters P */
#if defined(JIT_INFILE)  /* (in the program: ljit_gen.h) */
#define JIT_DEFINE(name,P)  \
	static JIT_INPROGRAM JIT_PN uintptr_t jit_st_##name P;  \
	static const JitSource jit_src_##name __attribute__((used, section("ljit_list"),  \
	  aligned(8))) = { (JitCont)(void (*)(void))jit_st_##name, #name };  \
	static JIT_PN uintptr_t jit_st_##name P
/* no option of the compiler may add anything to a stencil */
#define JIT_INPROGRAM	__attribute__((section("ljit_text"), noipa, no_stack_protector,  \
	no_instrument_function, no_profile_instrument_function, no_sanitize("all"),  \
	no_sanitize("coverage"), patchable_function_entry(0), aligned(1)))
#else
#define JIT_DEFINE(name,P)	JIT_PN uintptr_t jit_st_##name P
#endif
#define JIT_STENCIL(name)	JIT_DEFINE(name, (JIT_PARAMS))

/*
** define a "straight" stencil: like every stencil, only its hot trace
** stays in the main part, but ljitgen fails the build if it cannot
** re-lay it out (e.g. the table fast paths); ljitgen reads
** '.ljit.straight' (names, maybe with zeros between them).
*/
#if defined(JIT_INFILE)
#define JIT_NOTE(sec,var,text)	struct lua_State
#else
#define JIT_NOTE(sec,var,text)  \
	static const char var[] __attribute__((used, section(sec),  \
	                                       aligned(1))) = text
#endif
#define JIT_STENCIL_STRAIGHT(name)  \
	JIT_NOTE(".ljit.straight", jit_straight_##name, #name);  \
	JIT_STENCIL(name)

/* 'gnode(t, lmod(h, sizenode(t)))' without an extension of the index */
#define MAINPOS(t,h)	(gnode(t, (size_t)(h) & (JIT_BIT((t)->lsizenode) - 1)))
/* the same if 'h' is a hole: from a register one instruction masks it */
#if !defined(MAINPOSK)
#define MAINPOSK(t,h)  \
  __extension__ ({ size_t k_ = (size_t)JIT_S32(h); __asm__ ("" : "+r" (k_)); MAINPOS(t, k_); })
#endif

/* continue at the next instruction (CONT) / at code hole 'h' */
#define JIT_NEXT()	JIT_MUSTTAIL return _JIT_CONT(JIT_ARGS)
#define JIT_GOTO(h)	JIT_MUSTTAIL return _JIT_##h(JIT_ARGS)
/* continue at a computed native address (e.g. a callee's jit_entry) */
#define JIT_JUMP(addr)	JIT_MUSTTAIL return ((JitFn)(addr))(JIT_ARGS)

/* leave compiled code: return to the driver with a J_* tag (ljit.h) */
#define JIT_EXIT(tag)	return ((uintptr_t)ci | (uintptr_t)(tag))

/* would 'luaC_checkGC' act? */
#if defined(HARDMEMTESTS)
#define JIT_GCDUE(g)	(gcrunning(g) || (g)->GCdebt <= 0)
#else
#define JIT_GCDUE(g)	((g)->GCdebt <= 0)
#endif

#define jit_likely(x)	__builtin_expect(!!(x), 1)
#define jit_unlikely(x)	__builtin_expect(!!(x), 0)

/* }====================================================== */


/*
** {======================================================
** Holes
** =======================================================
*/

/* value holes: the symbol's address IS the value; weak, so that GCC
   cannot assume it is non-zero */
#define JIT_DECL_HOLE(h)	extern char _JIT_##h[] __attribute__((weak))
/* code holes: continuations with the stencil signature */
#define JIT_DECL_CODE(h)	extern JIT_PN uintptr_t _JIT_##h (JIT_PARAMS)
/* data holes: objects in the function's RW data block, PC-relative */
#define JIT_DECL_DATA(h,T)  \
	extern T _JIT_##h __attribute__((JIT_DATAATTR))

/* code: continuations with the stencil signature */
JIT_DECL_CODE(CONT); JIT_DECL_CODE(SKIP); JIT_DECL_CODE(TARGET);
JIT_DECL_CODE(X0); JIT_DECL_CODE(X1); JIT_DECL_CODE(X2); JIT_DECL_CODE(XT);
JIT_DECL_CODE(POST);
/* slot byte offsets (A*sizeof(StackValue) etc.) */
JIT_DECL_HOLE(RA); JIT_DECL_HOLE(RB); JIT_DECL_HOLE(RC);
/* raw operands (B and C are vB/vC for ivABC opcodes) */
JIT_DECL_HOLE(A); JIT_DECL_HOLE(B); JIT_DECL_HOLE(C);
JIT_DECL_HOLE(BX); JIT_DECL_HOLE(AX); JIT_DECL_HOLE(K);
/* call-related: C as callstatus, numparams and maxstacksize as slot byte
   offsets */
JIT_DECL_HOLE(CALLST); JIT_DECL_HOLE(NPARAMS); JIT_DECL_HOLE(FSIZE);
/* tier 2: what is added to an integer key: a number in [0, 255] plus 127 */
JIT_DECL_HOLE(KO);
/* tier 2: a displacement, beside SC, or a hash */
JIT_DECL_HOLE(KI);
/* signed operands */
JIT_DECL_HOLE(SB); JIT_DECL_HOLE(SC); JIT_DECL_HOLE(SBX);
/* the hash of K[B] or K[C] (0: not a short string) */
JIT_DECL_HOLE(KB_HASH); JIT_DECL_HOLE(KC_HASH);
/* savedpc values: &code[pc], &code[pc+1] (+1 more after an EXTRAARG) */
JIT_DECL_HOLE(PC0); JIT_DECL_HOLE(PC1);
/* data: copies of K[B], K[C], K[Bx], K[Ax of the EXTRAARG] */
JIT_DECL_DATA(KB, TValue); JIT_DECL_DATA(KC, TValue);
JIT_DECL_DATA(KBX, TValue); JIT_DECL_DATA(KAX, TValue);
/* byte offset of upvals[B] in the running LClosure (JIT_UPVAL) */
JIT_DECL_HOLE(UVB);
/* tier 2: the JitT2Ref of the region a back-edge enters (ljit_t2.h) */
JIT_DECL_HOLE(T2REF);
JIT_DECL_HOLE(TPL);
/* tier 2: the address of 'luaJ_changes' */
JIT_DECL_HOLE(CHANGES);
/* per-pc u32 slots (JIT_NCACHE_N of them, JIT_NONODE at first),
   e.g. the node index where a constant key was last found */
typedef uint32_t JitNCache[JIT_NCACHE_N];
JIT_DECL_DATA(NCACHE, JitNCache);


/*
** Values of holes; the backend (ljit_<machine>.h) defines:
**   JIT_U32(h)     a value in [0, 2^31)
**   JIT_S32(h)     any int32, sign-extended
**   JIT_U64(h)     an address (PC0, PC1, T2REF, TPL, CHANGES), of at most 48 bits
**   JIT_ADDR(h)    address of code hole 'h' as a value
**   JIT_DADDR(h)   address of data hole 'h' as a value
**   JIT_FNADDR(f)  address of external function 'f' as a value
**   JIT_V64(h)     any 64-bit value (PC0 of tier 2's constants)
**   JIT_PLUS(p,h)  pointer 'p' + a byte offset in [0, 4096)
**   JIT_PLUSOPAQUE(p,h)  the same, but GCC cannot see what it computes
**   JIT_DATA(h)    data hole 'h' as an lvalue
**   JIT_DATAATTR   attributes of data holes
**   JIT_ISNZ(m)    is the field 'm' in memory not zero?
*/

/* stack slot whose byte offset from 'base' is the value of hole 'h' */
#define JIT_SLOT(h)	((StkId)JIT_PLUS(base, h))
/* the same slot, computed opaquely: use it on slow paths only, so that GCC
   does not keep the slot address in a register on the hot path (where
   loads and stores may contain the offset) */
#define JIT_SLOWSLOT(h)	((StkId)JIT_PLUSOPAQUE(base, h))

/* }====================================================== */


/*
** {======================================================
** Operand and protocol macros
** =======================================================
*/

/* registers and constants of the current instruction */
#define JIT_RA		JIT_SLOT(RA)
#define JIT_RB		JIT_SLOT(RB)
#define JIT_RC		JIT_SLOT(RC)
#define JIT_vRA		s2v(JIT_RA)
#define JIT_vRB		s2v(JIT_RB)
#define JIT_vRC		s2v(JIT_RC)
#define JIT_KB		(&JIT_DATA(KB))
#define JIT_KC		(&JIT_DATA(KC))
#define JIT_KBX		(&JIT_DATA(KBX))
#define JIT_KAX		(&JIT_DATA(KAX))

/* savedpc for anything that can raise, call out, run the GC or hooks
   (invariant I1); PC1 already accounts for EXTRAARG */
#define JIT_SAVEPC()	(ci->u.l.savedpc = (const Instruction *)JIT_U64(PC1))
/* 'savestate' of lvm.c */
#define JIT_SAVESTATE()	(JIT_SAVEPC(), L->top.p = ci->top.p)
/* the running Lua closure (base = ci->func.p + 1 always, I4) and its
   upvalue B (one load fewer than through 'ci', no index register) */
#define JIT_CL()	clLvalue(s2v(base - 1))
#define JIT_UPVAL()	(*(UpVal **)JIT_PLUS(JIT_CL(), UVB))
/* (tier 2) the integer 'i' plus the constant of hole KO, wrapping around */
#if !defined(JIT_PLUSIDX)
#define JIT_PLUSIDX(i,h)  \
	((uint64_t)(uintptr_t)JIT_PLUS((char *)((uintptr_t)(i) - 128), h))
#endif
#define JIT_KEYPLUS(i)	l_castU2S(JIT_PLUSIDX(i, KO) + 1u)
/* reload 'base' after any helper that can move the stack (I4) */
#define JIT_RELOADBASE()	(base = ci->func.p + 1)

/*
** Poll the trap (I5): when set with no hooks, clear it and go on; with
** hooks, leave through exit hole 'xh' (an exit before an instruction
** that has not been started: X0 before any side effect, X1/X2/XT after).
*/
#define JIT_POLL(xh)  \
	{ if (jit_unlikely(JIT_ISNZ(JIT_CI->u.l.trap))) {  \
	    if (jit_likely(L->hookmask == 0)) JIT_CI->u.l.trap = 0;  \
	    else JIT_GOTO(xh); } }

/* (optional, of the backend) */
#if !defined(JIT_SETU32)
#define JIT_SETU32(m,h)	((m) = (l_uint32)JIT_U32(h))
#endif
#if !defined(JIT_EQ8)
#define JIT_EQ8(m,h)	((m) == JIT_U32(h))
#endif
#if !defined(JIT_OPAQUE)  /* GCC cannot see what the pointer 'p' is (JIT_MAGIC) */
#define JIT_OPAQUE(p)
#endif
#if !defined(JIT_SQRT)
#define JIT_SQRT(f)	__builtin_sqrt(f)
#endif
#if !defined(JIT_EQ32)
#define JIT_EQ32(m,h)	((m) == JIT_U32(h))
#endif
#if !defined(JIT_LESSU32)  /* 'm' of 64 bits less a hole, in one instruction */
#define JIT_LESSU32(m,h)	(m) -= (l_mem)JIT_U32(h);
#endif
#if !defined(JIT_SAME)  /* are two integers equal? */
#define JIT_SAME(a,b)	((a) == (b))
#endif
#if !defined(JIT_SET8)
#define JIT_SET8(m,h)	(m) = (lu_byte)JIT_U32(h);
#endif
#if !defined(JIT_DISP)  /* JIT_S32 that becomes part of an instruction */
#define JIT_DISP(h)	JIT_S32(h)
#endif
#if !defined(JIT_PLUSS32)
#define JIT_PLUSS32(i,h)	intop(+, i, (int64_t)JIT_S32(h))
#endif
#if !defined(JIT_SHIFTK)
#define JIT_SHIFTK(ins,o,x,h)	((x) o JIT_U32(h))
#endif
#if !defined(JIT_BIT)
#define JIT_BIT(n)	((size_t)1 << (n))
#endif
#if !defined(JIT_CTZ)  /* zero bits below the ones of 'x' (not 0), and above (64 for 0) */
#define JIT_CTZ(x)	__builtin_ctzll(x)
#define JIT_CLZ(x)	__builtin_clzg(x, 64)
#endif
#if defined(JIT_I2D)
#undef cast_num
#define cast_num(i)	JIT_I2D(i)
#endif

/* may calls be done without 'luaD_precall'?  (With HARDSTACKTESTS it moves the
   stack at every call) */
#if defined(HARDSTACKTESTS)
#define JIT_CALLSOK	0
#else
#define JIT_CALLSOK	1
#endif

/* }====================================================== */


/*
** In test builds (LUAI_ASSERT) assertions inside stencils call a helper
** with the source line (no string constants: they would need absolute
** relocations), so that relocations stay simple.
*/
#if defined(LUAI_ASSERT)
#undef lua_assert
#define lua_assert(c)	((c) ? (void)0 : luaJ_h_assertfail(__LINE__))
#endif


/*
** Value tag (low byte) and key tag of a node in one load, for one compare.
** The load goes to a register (the 'asm'): a compare of memory with a 16-bit
** constant stops the decoders of Intel CPUs for 3 cycles.
*/
_Static_assert(offsetof(struct NodeKey, key_tt) ==
               offsetof(struct NodeKey, tt_) + 1, "Node tag layout");
static inline __attribute__((always_inline))
uint32_t jit_kvtags (const Node *n) {
  typedef uint16_t __attribute__((may_alias)) u16a;
  uint32_t x = *(const u16a *)(const void *)&n->u.tt_;
  __asm__("" : "+r"(x));
  return x;
}
/* tag 'tt' for the value 'v' of a node whose key is a short string: stored
   together with the key's, or the next 'jit_kvtags' waits until the store is in
   the cache (CPUs do not forward a store to a wider load) */
static inline __attribute__((always_inline))
void jit_setkvtags (TValue *v, uint32_t tt) {
  typedef uint16_t __attribute__((may_alias)) u16a;
  tt += ctb(LUA_VSHRSTR) << 8;
  __asm__("" : "+r"(tt));
  *(u16a *)(void *)&v->tt_ = (uint16_t)tt;
}


/* Used by arithmetic stencils and the numeric for loop. */
#define JIT_FITS32(m,n)	jit_likely((l_castS2U((m) | (n)) >> 32) == 0)

/* 'u' % ((sizenode(h) - 1) | 1), without a division: a product with 2^64 / m
   ('luaJ_modk') has the rest in its low half, as a fraction of 2^64 (Lemire,
   Kaser and Kurz: exact for 32 bits) */
static inline __attribute__((always_inline))
unsigned jit_hashmod (const Table *h, unsigned u) {
  const uint64_t *k = ((const uint64_t (*)[2])JIT_FNADDR(luaJ_modk))[h->lsizenode];
  return (unsigned)(((unsigned __int128)(k[0] * u) * k[1]) >> 64);
}


/* is the float of integer 'i' the same number, for sure ('l_intfitsf', lvm.c)? */
#define JIT_EXACT(i)	(l_castS2U(i) + (1ull << 53) <= (1ull << 54))
/* is 'o' a number that is the same as the float '*n'?  Large integers count as none */
static inline __attribute__((always_inline))
int jit_exact (const TValue *o, lua_Number *n) {
  if (ttisfloat(o)) { *n = fltvalue(o); return 1; }
  if (!ttisinteger(o) || !JIT_EXACT(ivalue(o))) return 0;
  *n = cast_num(ivalue(o));
  return 1;
}

/* is 'n' an integer '*i' ('luaV_flttointeger' with F2Ieq)?  (JIT_F2I gives an
   integer that is not 'n' when it is out of range) */
static inline __attribute__((always_inline))
int jit_ftoi (lua_Number n, lua_Integer *i) {
#if defined(JIT_F2I)
  *i = JIT_F2I(n);
#else
  if (!(n >= (lua_Number)LUA_MININTEGER && n < -(lua_Number)LUA_MININTEGER)) return 0;
  *i = (lua_Integer)n;
#endif
  return cast_num(*i) == n;
}


#if !defined(JIT_INFILE)
/* layout fingerprint of this configuration (see ljit_emit.h): names and
   values, one after the other (ljitgen reads them) */
#define JIT_FP_FIELD(name,expr)	char n_##name[sizeof(#name)]; int64_t v_##name;
#define JIT_FP_VALUE(name,expr)	#name, (int64_t)(expr),
static const struct __attribute__((packed)) {
  JIT_FINGERPRINT(JIT_FP_FIELD)
} jit_fingerprint_ __attribute__((used, section(".ljit.fp"))) = {
  JIT_FINGERPRINT(JIT_FP_VALUE)
};
#endif

/* 'luaC_barrierback(L, h, v)' of a value with tag 'vt', in line, and on */
#define JIT_BARRIERNEXT(h,vt,vv)  \
  { if (((vt) & BIT_ISCOLLECTABLE) && jit_unlikely(isblack(h)) &&  \
        jit_unlikely(iswhite((vv).gc))) {  \
      if (getage(h) != G_TOUCHED2) {  /* not in a gray list? */  \
        (h)->gclist = G(L)->grayagain; G(L)->grayagain = obj2gco(h);  \
      }  \
      resetbits((h)->marked, bitmask(BLACKBIT) | WHITEBITS);  \
      if (isold(h)) setage(h, G_TOUCHED1);  \
    }  \
    JIT_NEXT(); }

#endif
