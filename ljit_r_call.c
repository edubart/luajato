/*
** $Id: ljit_r_call.c $
** Copy-and-patch JIT: CALL family selector and helpers (normal ABI)
** See Copyright Notice in lua.h
*/

#define ljit_r_call_c
#define LUA_CORE

#include "lprefix.h"

#include "lua.h"
#include "lauxlib.h"

#include "ljit.h"

#if defined(LUA_USE_JIT)

#include "lapi.h"
#include "ldebug.h"
#include "ldo.h"
#include "lfunc.h"
#include "lgc.h"
#include "lobject.h"
#include "lopcodes.h"
#include "lstate.h"
#include "ltable.h"
#include "ltm.h"
#include "lvm.h"

#include "ljit_emit.h"
#include "ljit_stencils.h"


/*
** The frame of a C function called at 'func' with arguments up to L->top, as
** 'precallC' makes it; or NULL, with nothing done, when that would run a hook,
** allocate a CallInfo or grow the stack.
*/
l_sinline CallInfo *cframe (lua_State *L, StkId func, int nresults) {
  CallInfo *ci = L->ci->next;
#if defined(HARDSTACKTESTS)
  return NULL;  /* precall moves the stack at every call */
#endif
  if (L->hookmask != 0 || ci == NULL || L->stack_last.p - L->top.p <= LUA_MINSTACK)
    return NULL;
  ci->func.p = func;
  ci->callstatus = cast_uint(nresults + 1) | CIST_C;
  ci->top.p = L->top.p + LUA_MINSTACK;
  L->ci = ci;
  return ci;
}

/*
** Call 'coroutine.yield' (at 'func', arguments up to L->top) without its
** 'longjmp', which costs more than the rest of a switch: leave the state
** that 'precallC' and 'lua_yieldk' leave; the caller returns J_DONE, so
** that 'luaV_execute' returns, and so do 'unroll' and 'resume' (ldo.c),
** to 'lua_resume'.  There must be no other C function to jump over: the
** number of C calls must be the one that 'lua_resume' left in 'base_ci'.
** That is of this 'lua_resume' if the thread runs in one: with a handler
** and yieldable ('luaD_pcall' makes a handler too, but not yieldable).
** Else do nothing and return 0.
*/
static int coyield (lua_State *L, StkId func, int nresults) {
  int n = cast_int(L->top.p - func) - 1;
  CallInfo *ci;
  if (L->errorJmp == NULL || !yieldable(L) ||
      cast_int(getCcalls(L)) != L->base_ci.u2.nres ||
      (ci = cframe(L, func, nresults)) == NULL)
    return 0;
  ci->u.c.k = NULL;
#if defined(luai_userstateyield)  /* defined by the user (else in ldo.c) */
  lua_unlock(L);  /* as in 'lua_yieldk' */
  luai_userstateyield(L, n);
  lua_lock(L);
#endif
  ci->u2.nyield = n;
  L->status = LUA_YIELD;
  return 1;
}


/*
** The call of TFORCALL: 'luaD_call', but the fast version of a C function that
** has one ('next').
*/
void luaJ_h_tforcall (lua_State *L, StkId func, int nresults) {
  const TValue *f = s2v(func);
  if (!ttislcf(f) || getCcalls(L) + 1 >= LUAI_MAXCCALLS ||
      !luaJ_libcall(L, L->ci, func, fvalue(f), nresults))
    luaD_call(L, func, nresults);
}


/*
** 'pcall' (lbaselib.c) in its frame, without the C API; in a coroutine it
** takes the usual way, which needs no handler.
*/
static void callfirst (lua_State *L, void *ud) {
  luaD_callnoyield(L, L->ci->func.p + 2, LUA_MULTRET);
  UNUSED(ud);
}

/* 'pcall' in its frame, with the function in place: calls 'f'.  'x': or 'xpcall' */
static int protect (lua_State *L, Pfunc f, void *ud, int x) {
  StkId func = L->ci->func.p;
  if (l_unlikely(luaD_pcall(L, f, ud, savestack(L, func + (x ? 4 : 2)),
                            x ? savestack(L, func + 2) : 0) != LUA_OK)) {
    setbfvalue(s2v(L->top.p));  /* false and the message, as 'finishpcall' */
    setobjs2s(L, L->top.p + 1, L->top.p - 1);
    L->top.p += 2;
    return 2;
  }
  adjustresults(L, LUA_MULTRET);
  return cast_int(L->top.p - (L->ci->func.p + (x ? 3 : 1)));
}

static int fastpcall (lua_State *L) {
  StkId func = L->ci->func.p + 1, o = L->top.p;
  int n;
  if (yieldable(L) || o <= func)
    return luaJ_pcall(L);
  lua_lock(L);
  for (L->top.p++; o > func; o--) setobjs2s(L, o, o - 1);
  setbtvalue(s2v(func));  /* first result if no errors */
  n = protect(L, callfirst, NULL, 0);
  lua_unlock(L);
  return n;
}


/*
** An inlined 'pcall' that its region leaves.  It called the function where the
** arguments were ('vcall', ljit_v_call.c); now that one moves to where 'pcall'
** has it, with all it called (n / 16 slots; n % 2: it did a tail call; n / 2 % 2: of an
** object with one '__call', never over more of them; n / 4 % 4: BY_...), and both get
** their frames.  What the C function holds is before the function that runs, which may be
** another one by now and have set its parameters: at 'cf' the argument of 'tostring', or the
** function of 'xpcall', and then its handler.  'base': its R[0] in the region; 'fsize': of
** its frame, in bytes.  There are no pointers to these slots: a function that needs its
** upvalues closed is not inlined.
*/
void luaJ_h_pushpcall (lua_State *L, CallInfo *ci, StkId base, int n,
                       l_uint32 fsize) {
  CallInfo *nci = ci->next, *fci = nci->next;
  int by = n / 4 % 4, up = 1 + (by == BY_XPCALL);
  StkId func = base - 1, cf = func - up;  /* (that of the C function) */
  memmove(func + up, func, cast_sizet(n / 16) * sizeof(StackValue));
  func += up;
  if (by == BY_XPCALL) { setobjs2s(L, cf + 2, cf + 1); }
  if (by != BY_PCALL) { setobjs2s(L, cf + 1, cf); }
  if (by != BY_TOSTRING) { setbtvalue(s2v(func - 1)); }  /* first result if no errors */
  setfvalue(s2v(cf), by == BY_PCALL ? luaJ_pcall :
                     luaJ_libfn('b', by == BY_XPCALL ? "xpcall" : "tostring"));
  nci->func.p = cf;  /* (its callstatus: 'tr_pushpc') */
  nci->u.c.k = NULL; nci->u.c.old_errfunc = 0; nci->u.c.ctx = by;  /* ('luaJ_h_pcallrest') */
  nci->top.p = func + 1 + LUA_MINSTACK;
  fci->func.p = func;
  fci->callstatus = cast_uint((by == BY_TOSTRING ? 1 : LUA_MULTRET) + 1) | CIST_FRESH |
                    (n % 2 ? CIST_TAIL : 0) |
                    (cast_uint(n / 2 % 2) << CIST_CCMT);
  fci->top.p = (StkId)((char *)(func + 1) + fsize);
  *(CallInfo *volatile *)&L->ci = fci;
  if (L->hookmask != 0) fci->u.l.trap = 1;  /* (as in 'TR_PUSH') */
}

/* the rest of what 'pcall' called, from the frame 'ci' on ('luaV_execute' leaves
   the first one, which is CIST_FRESH).  'inc': C calls that this counts as */
typedef struct Rest { CallInfo *ci; l_uint32 inc; } Rest;
static void callrest (lua_State *L, void *ud) {
  const Rest r = *(const Rest *)ud;
  L->ci = r.ci;
  L->nCcalls += r.inc;
  luaJ_testtop(L, r.ci);
  luaV_execute(L, r.ci);
}

/* that, under 'pci', which is made as 'pcall' or 'xpcall' has it (in a coroutine: as
   'lua_pcallk' does); returns the number of results */
static __attribute__((noinline))  /* (its 'r' must not live in a tail call) */
int runrest (lua_State *L, CallInfo *pci, CallInfo *ci, l_uint32 mm) {
  Rest r;
  int yields = yieldable(L), x = (pci->u.c.ctx == BY_XPCALL);
  r.ci = ci;
  r.inc = (yields ? 1 : nyci) + mm;
  L->ci = pci;
  if (!yields) return protect(L, callrest, &r, x);
  pci->u.c.k = luaJ_finishpcall;
  pci->u.c.ctx = x ? 2 : 0;  /* (what 'finishpcall' leaves out) */
  pci->u2.funcidx = cast_int(savestack(L, pci->func.p + (x ? 4 : 2)));
  pci->u.c.old_errfunc = L->errfunc;
  L->errfunc = x ? savestack(L, pci->func.p + 2) : 0;
  setoah(pci, L->allowhook);
  pci->callstatus |= CIST_YPCALL;
  callrest(L, &r);
  pci->callstatus &= ~CIST_YPCALL;
  L->errfunc = pci->u.c.old_errfunc;
  adjustresults(L, LUA_MULTRET);
  return cast_int(L->top.p - (pci->func.p + (x ? 3 : 1)));
}

/* the same under 'pci', which is as 'tostring' has it when it calls a '__tostring' */
static __attribute__((noinline))
int strrest (lua_State *L, CallInfo *pci, CallInfo *ci, l_uint32 mm) {
  Rest r;
  r.ci = ci; r.inc = nyci + mm;
  callrest(L, &r);
  lua_assert(L->ci == pci); UNUSED(pci);
  lua_unlock(L);
  if (!lua_isstring(L, -1))  /* (as 'luaL_tolstring') */
    luaL_error(L, "'__tostring' must return a string");
  lua_tolstring(L, -1, NULL);  /* (it may be a number) */
  lua_lock(L);
  return 1;
}

/*
** The end of a helper that is TAIL-called: the function of 'ci' has returned, its results are
** from its 'func' on.  Leave the driver for a fresh frame, else go on in the caller as
** JIT_RETURNTO does: after its CALL, or (it is not compiled, or a hook was set) in the
** interpreter.  POST takes the result slot + 1 (CALL__post).
*/
#define GOBACK(self)  { \
  JitCont back; \
  if (ci->callstatus & CIST_FRESH) return (uintptr_t)ci | J_DONE; \
  base = ci->func.p + 1; ci = ci->previous; \
  if (l_unlikely(L->hookmask)) luaJ_mmreturned(L, ci); \
  else if ((back = (JitCont)ci->u.l.jitret) != NULL) \
    { JIT_CONTINUE(back, self, ci, base, NULL, 0, 0); } \
  return (uintptr_t)ci | J_CONT; }


/*
** The region was left there: 'ci' is the innermost frame, its savedpc set.  The
** rest runs as that C function runs it, and compiled code goes on after the call.
** Metamethods in between count already ('mmframe'), but not after an error.
*/
JIT_PN uintptr_t luaJ_h_pcallrest (lua_State *L, CallInfo *ci, StkId base, StkId ra,
                            int n, void *post) {
  CallInfo *pci = ci->previous;
  l_uint32 mm = 0, old;
  JitCont k;
  UNUSED(ra); UNUSED(post);
  for (; isLua(pci); pci = pci->previous)
    mm += (pci->u.l.jitret == (void *)luaJ_h_mmpost);
  old = L->nCcalls -= mm;
  n = (pci->u.c.ctx == BY_TOSTRING ? strrest : runrest)(L, pci, ci, mm);
  L->nCcalls = old;
  luaD_poscall(L, pci, n);
  ci = pci->previous;
  if (luaJ_trapped(L, ci)) {
    Instruction i = ci->u.l.savedpc[-1];
    if (GET_OPCODE(i) != OP_TAILCALL) return (uintptr_t)ci | J_INTERP;
    if (TESTARG_k(i)) luaF_closeupval(L, ci->func.p + 1);
    if (GETARG_C(i)) ci->func.p -= ci->u.l.nextraargs + GETARG_C(i);
    luaD_poscall(L, ci, cast_int(L->top.p - pci->func.p));  /* no hook sees another instruction */
    GOBACK(luaJ_h_pcallrest)
  }
  base = pci->func.p + 1;  /* (its results are from 'func' on) */
  if (GET_OPCODE(ci->u.l.savedpc[-1]) == OP_TAILCALL)
    base = ci->func.p + 1;  /* (there is nothing after such a call but the next instruction) */
  k = (JitCont)ci->u.l.jitret;
  { JIT_CONTINUE(k, luaJ_h_pcallrest, ci, base, NULL, 0, NULL); }
}


/*
** The C function at 'func' with the arguments up to L->top, its fast version
** (ljit_r_lib.c) if it has one: where its results are, the last below L->top;
** or NULL, with nothing done, when it needs 'luaD_precall'.
*/
l_sinline StkId callc (lua_State *L, CallInfo *ci, StkId func, int nresults) {
  CallInfo *nci;
  lua_CFunction f;
  int n;
  if (ttislcf(s2v(func))) {
    f = fvalue(s2v(func));
    if (luaJ_libcall(L, ci, func, f, nresults)) return func;
  }
  else if (ttisCclosure(s2v(func))) f = clCvalue(s2v(func))->f;
  else return NULL;
  if ((nci = cframe(L, func, nresults)) == NULL) return NULL;
  lua_unlock(L);
  n = (f == luaJ_pcall) ? fastpcall(L) : (*f)(L);
  lua_lock(L);
  api_checknelems(L, n);
  if (L->hookmask != 0 || (nci->callstatus & CIST_TBC))
    luaD_poscall(L, nci, n);
  else {
    luaJ_moveres(L, nci->func.p, n, nresults);
    L->ci = ci;
  }
  return nci->func.p;
}


/*
** Slow path of OP_CALL (C functions, __call, uncompiled callees, stack
** or CallInfo growth), TAIL-called by the CALL stencils with their own
** signature (JIT_PN: L, ci, base in registers), so that the
** stencils' fast path needs no stack frame.  L->top and savedpc are
** already set.  A C function is done: poll the trap and continue at the
** CALL's POST companion 'post' with base = R[A] + 1 (CALL__post).
** A Lua function (called through '__call') continues at its prologue;
** without code yet, return to the driver (J_CALL) with the new frame.
*/
JIT_PN uintptr_t luaJ_h_callslow (lua_State *L, CallInfo *ci, StkId base, StkId ra,
                           int nresults, void *post) {
  JitCont k;
  StkId res;
  if (ttislcf(s2v(ra)) && fvalue(s2v(ra)) == luaJ_yield && coyield(L, ra, nresults))
    return (uintptr_t)ci | J_DONE;
  if ((res = callc(L, ci, ra, nresults)) == NULL) {
    ptrdiff_t ra_ = savestack(L, ra);
    CallInfo *nci = luaD_precall(L, ra, nresults);
    if (nci != NULL) {  /* Lua function */
      k = (JitCont)ci_func(nci)->p->jit_entry;
      if (k == NULL) return (uintptr_t)nci | J_CALL;
      { JIT_CONTINUE(k, luaJ_h_callslow, nci, nci->func.p + 1, NULL, 0, NULL); }
    }
    res = restorestack(L, ra_);
  }
  /* C function: done */
  k = (JitCont)post;
  /* 'updatetrap' (lvm.c OP_CALL); with hooks, the interpreter goes on at
     the next instruction (savedpc, set by the CALL: J_INTERP as the exit
     stub X1 would do) */
  if (luaJ_trapped(L, ci))
    return (uintptr_t)ci | J_INTERP;
  /* POST takes the callee's base: R[A] + 1 (see CALL__post) */
  base = res + 1;
  { JIT_CONTINUE(k, luaJ_h_callslow, ci, base, NULL, 0, NULL); }
}


/*
** OP_TAILCALL (lvm.c) slow path, TAIL-called by the TAILCALL stencils
** (JIT_PN, see 'luaJ_h_callslow'); savedpc and L->top already set,
** 'b' is the number of arguments + 1, 'nparams1' is C; upvalues are closed.
** A Lua callee
** (its frame replaced 'ci') continues at its prologue (or the driver
** runs it: J_CALL); after a C function the caller is finished and control
** goes back to its caller, as JIT_RETURNTO does.
*/
JIT_PN uintptr_t luaJ_h_tailslow (lua_State *L, CallInfo *ci, StkId base, StkId ra,
                           int b, int nparams1) {
  int n;
  StkId res;
  /* delta is virtual 'func' - real 'func' (vararg functions) */
  int delta = (nparams1) ? ci->u.l.nextraargs + nparams1 : 0;
  lua_assert(L->tbclist.p < ci->func.p + 1);  /* no pending tbc variables */
  if ((res = callc(L, ci, ra, LUA_MULTRET)) != NULL)
    n = cast_int(L->top.p - res);
  else if ((n = luaD_pretailcall(L, ci, ra, b, delta)) < 0) {  /* Lua function? */
    JitCont entry = (JitCont)ci_func(ci)->p->jit_entry;
    base = ci->func.p + 1;
    if (entry != NULL)
      { JIT_CONTINUE(entry, luaJ_h_tailslow, ci, base, NULL, 0, 0); }
    return (uintptr_t)ci | J_CALL;
  }
  ci->func.p -= delta;  /* restore 'func' (if vararg) */
  if (l_likely(L->hookmask == 0)) {  /* finish caller */
    luaJ_moveres(L, ci->func.p, n, get_nresults(ci->callstatus));
    L->ci = ci->previous;
  }
  else luaD_poscall(L, ci, n);
  GOBACK(luaJ_h_tailslow)
}


/*
** OP_RETURN (lvm.c), savedpc already set; 'n' is B - 1.
*/
static void doreturn (lua_State *L, CallInfo *ci, StkId ra, int n,
                      int nparams1, int k) {
  if (n < 0)  /* not fixed? */
    n = cast_int(L->top.p - ra);  /* get what is available */
  if (k) {  /* may there be open upvalues? */
    ptrdiff_t ra_ = savestack(L, ra);
    ci->u2.nres = n;  /* save number of returns */
    if (L->top.p < ci->top.p)
      L->top.p = ci->top.p;
    luaF_close(L, ci->func.p + 1, CLOSEKTOP, 1);
    ra = restorestack(L, ra_);  /* 'updatestack' */
  }
  if (nparams1)  /* vararg function? */
    ci->func.p -= ci->u.l.nextraargs + nparams1;
  L->top.p = ra + n;  /* set call for 'luaD_poscall' */
  luaD_poscall(L, ci, n);
}


/*
** Hook path of the returns (ljit_s_call.c, RET_WITHHOOK), TAIL-called
** with the stencil signature, savedpc already set: lvm.c's 'luaD_poscall'
** with 'n' results (it runs the return hook), then its label 'ret':
** leave the driver for a fresh frame, else go on in the caller in the
** interpreter (J_CONT with hooks on: trap = 1).
** In a region with loops or library calls 'savedpc' is not after a RETURN ('vtier1code'):
** the hook came from a signal since the region looked for hooks last, and variables that
** are not used any more are not stored.  So it counts as one that came after the return.
*/
JIT_PN uintptr_t luaJ_h_rethook (lua_State *L, CallInfo *ci, StkId base, StkId ra,
                          int n, int nparams1) {
  OpCode op = GET_OPCODE(ci->u.l.savedpc[-1]);
  int late = (op < OP_RETURN || op > OP_RETURN1);
  lu_byte allow = L->allowhook;
  UNUSED(base);
  if (late) L->allowhook = 0;  /* (a signal may set the hook again meanwhile) */
  doreturn(L, ci, ra, n, nparams1, 0);
  if (late) L->allowhook = allow;
  if (ci->callstatus & CIST_FRESH)
    return (uintptr_t)ci | (uintptr_t)J_DONE;
  luaJ_mmreturned(L, ci->previous);
  return (uintptr_t)ci->previous | (uintptr_t)J_CONT;
}


/*
** OP_RETURN with something to close, TAIL-called too.  A hook may have run in
** 'luaD_poscall', or have been set by a '__close' (call_tail_hook.lua).
*/
JIT_PN uintptr_t luaJ_h_retclose (lua_State *L, CallInfo *ci, StkId base, StkId ra,
                           int n, int nparams1) {
  doreturn(L, ci, ra, n, nparams1, 1);
  GOBACK(luaJ_h_retclose)
}


/*
** OP_VARARGPREP (lvm.c), savedpc already set.
*/
void luaJ_h_varargprep (lua_State *L, CallInfo *ci) {
  luaT_adjustvarargs(L, ci, ci_func(ci)->p);
  if (l_unlikely(ci->u.l.trap)) {  /* previous "Protect" updated trap */
    luaD_hookcall(L, ci);
    L->oldpc = 1;  /* next opcode will be seen as a "new" line */
  }
}


/*
** Stencil for the instruction at 'pc' (an opcode this family owns), or
** JIT_ST_NONE for the default 'jit_st_<OPNAME>' (or the exit stub).
*/
int luaJ_select_call (JitCtx *J, int pc) {
  Instruction i = luaJ_instr(J, pc);
  switch (GET_OPCODE(i)) {
    case OP_CALL:
      J->pcinfo[pc].post = JIT_ST_CALL__post;
      return (GETARG_B(i) == 0) ? JIT_ST_CALL__b0 : JIT_ST_CALL;
    case OP_VARARGPREP:  /* (hid: hidden varargs, no vararg table) */
      return (J->p->flag & PF_VATAB) ? JIT_ST_NONE : JIT_ST_VARARGPREP__hid;
    case OP_VARARG:
      return GETARG_k(i) ? JIT_ST_NONE : JIT_ST_VARARG__hid;
    case OP_TAILCALL:
      if (GETARG_B(i) == 0) return GETARG_C(i) || GETARG_k(i) ? JIT_ST_TAILCALL__b0
                                                            : JIT_ST_TAILCALL__v;
      switch (GETARG_C(i) || GETARG_k(i) ? 0 : GETARG_B(i)) {
        case 1: return JIT_ST_TAILCALL__1;
        case 2: return JIT_ST_TAILCALL__2;
        case 3: return JIT_ST_TAILCALL__3;
        case 4: return JIT_ST_TAILCALL__4;
        default: return JIT_ST_TAILCALL;
      }
    case OP_RETURN:
      switch (GETARG_B(i) + (GETARG_C(i) ? 1000 : 0) + (GETARG_k(i) ? 2000 : 0)) {
        case 3: return JIT_ST_RETURN__2;
        case 4: return JIT_ST_RETURN__3;
        case 1002: return JIT_ST_RETURN__va1;
        case 2001: return JIT_ST_RETURN__k0;
        case 2002: return JIT_ST_RETURN__k1;
        default: return GETARG_k(i) ? JIT_ST_NONE : JIT_ST_RETURN__simple;
      }
    default:
      return JIT_ST_NONE;
  }
}

#endif
