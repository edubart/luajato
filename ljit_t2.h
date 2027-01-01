/*
** $Id: ljit_t2.h $
** Copy-and-patch JIT, tier 2: regions
** See Copyright Notice in lua.h
**
** Tier 2 is built inside the tier-1 compilation of a Proto.  Candidates
** (ljit_r_t2.c): every loop, with the loops inside it, and every function
** body but a main chunk's.  The tier-1 back-edge of a loop, and the
** prologue of a function, go through an out-of-line probe (t2_probe,
** ljit_s_t2.c) that enters the candidate's REGION: a second copy of its
** code, compiled (ljit_v.c) when the probe has run often enough
** (LUA_JIT_THRESHOLD), which keeps integers, floats and table pointers in
** machine registers.
**
** A region accepts nearly every opcode.  What it has no operation for runs its tier-1
** stencil, after all values that changed are in their slots; after it nothing is known
** any more.  Every way out of a region stores what changed (value and tag), makes the
** frames of inlined calls, and continues in the tier-1 code, or in the interpreter,
** at an instruction boundary.  Signals only set the trap, which back-edges poll.
**
** The types a region is compiled for come from the live frame, and from what tier 1
** saw; they are only a guess: each is checked where the code depends on it.  When
** checks keep failing, the region gets another VERSION, which knows what they saw (its
** facts) and is entered from then on; this run goes on in tier 1.  A fact only makes
** the place that failed less typed, so a chain of versions ends by itself; LUAJ_MAXVERSIONS
** limits its memory and the time to compile it.
** A candidate that cannot become a region loses its probe for good
** (luaJ_t2_unprobe).
**
** Calls of Lua functions are inlined when the callee is known (the value seen when
** compiling, guarded by its closure or Proto).  A region dies when a Proto it inlined is freed
** (luaJ_t2_depsfree): its entry is NULL from then on, which each way into
** its code looks at.
*/

#ifndef ljit_t2_h
#define ljit_t2_h

#include <stdint.h>

#include "lobject.h"
#include "lstate.h"

#include "ljit_limits.h"

/* region states */
#define T2S_NEW		0	/* not compiled yet */
#define T2S_ON		1	/* compiled and enabled */
#define T2S_OFF		2	/* rejected or disabled */

/* where tier-1 code was sent to a probe: the 'hole' references of an
   item (ljit.c) */
typedef struct JitT2Probe {
  unsigned char *code, *cold;  /* hot and image-based cold addresses, or
                                  NULL: no probe (or already removed) */
  uint32_t size;               /* hot bytes kept (tail jump stripped) */
  int st, hole;                /* its stencil */
  void *to;                    /* the address without the probe */
  void *at;                    /* the probe's, which it had first */
} JitT2Probe;

/* one candidate (C heap; the address is patched into its probe, so it
   never moves) */
#define PROBES	20000	/* how often a region is entered through its probe: to send the
				   tier-1 code there directly costs as much as many entries */
typedef struct JitT2Ref {
  void *entry;            /* region code entry, or NULL */
  int state;              /* T2S_* */
  int head, end;          /* first and last pc (loops: the back-edge) */
  int fun;                /* a function body, entered from its prologue
                             (with '...': after OP_VARARGPREP) */
  uint32_t nhot;          /* the probe counts it down to 0, then compiles; and
                             again from PROBES, then only calls from C come there */
  unsigned waited;        /* how many times the threshold it waited, less 1 */
  uint32_t nentry;        /* entries (counted by the region code) */
  uint32_t ndeopt;        /* type checks that failed */
  uint32_t nlack;         /* exits for a lack of room, up to T2_LACKS */
  struct JitT2Proto *owner;
  JitT2Probe probe;
  struct T2Dep *deps;     /* the Protos this region inlined */
  struct TRVer *ver;      /* its versions, the last one first; none is freed
                             before the Proto: a frame may return into it */
  int nver;
  unsigned full;          /* there was no room for its last version, see JitT2Stats; or 0 */
  size_t size;            /* bytes of their code */
  uint64_t failed;        /* the check that failed last, of its version (ljit_v.c) */
} JitT2Ref;

typedef struct JitT2Proto {
  Proto *p;
  int n;
  struct JitState *js;  /* (luaJ_t2_unprobe) */
  uint32_t work;        /* see LUAJ_MAXWORK */
  JitT2Ref r[1];  /* [n] */
} JitT2Proto;


struct JitState;
struct JitCtx;

/* what a region lacks: stack slots from the base of its frame on, CallInfos.
   Tier 1 makes what the calls that run need, as stock Lua does; after so many
   exits the exit makes it all: some of the calls may never run */
#define NEEDROOM(slots,cis)	(8 * (slots) + (cis))
#define T2_LACKS	1000

#define T2_FUNC	JIT_HIDDEN extern

#if !defined(ljit_s_t2_c)	/* compiler side (normal ABI) */

/* statistics of a state */
typedef struct JitT2Stats {
  unsigned long ncand, ncompiled, nrejected, nentry, ndeopt;
  unsigned long ninlcomp, ninlent;  /* regions with an inlined body: compiled,
                                       entries */
  size_t code;  /* bytes of all regions so far, less what LUAJ_HOTPAID says */
  int off;  /* LUA_JIT_TIER=1: no region is compiled */
  JitLimits max;
  void *mem;  /* kept from one compilation to the next (ljit_v.c), or NULL */
  /* no room for code is no verdict about what was to be compiled: */
  unsigned full;   /* 'nfree' when there was no room for what was compiled last, or 0 */
  unsigned nfree;  /* another number each time that code is freed, never 0 */
} JitT2Stats;

/* the functions whose code is in a version of a region; NULL: freed since then */
#define TR_MAXFN	40
typedef struct T2Fns { int n; const Proto *p[TR_MAXFN]; } T2Fns;

/* how a table that was not made (ljit_v_obj.c) is made after all, or a closure (ljit_v_fn.c) */
#define VMAXKEYS	8
#define VMAXUPS		VMAXKEYS
enum { VUP_SLOT, VUP_VALUE, VUP_OF };  /* 'at' of an upvalue: the variable in 'slot'; one of
                        its own with the value there; number 'i' of the closure there */
#define VNOTPL	(~0u)	/* (not in it) */
typedef struct VTpl {
  struct VTpl *next;    /* (all of a version) */
  int id;               /* what it was made for */
  unsigned na, nh;      /* sizes of its parts, as NEWTABLE has them */
  int top;              /* end of the slots in use */
  int mt;               /* slot of its metatable, or 0 */
  int n;                /* its fields: */
  struct { TString *key; lua_Integer i; int slot; unsigned at; } f[VMAXKEYS];
  const struct JitTpl *tpl;  /* that of its constructor, or NULL; with the
                                fields at offsets 'at' of its nodes: */
  int whole;            /* all are there */
  struct Proto *fn;     /* of a closure, whose upvalues 'f' has; or NULL */
  const T2Fns *fns;     /* one of these, or the region's own, has all that */
} VTpl;

/* ljit_v.c, for ljit_r_t2.c */
struct TRGuard;
T2_FUNC int luaJ_tr_compile (lua_State *L, CallInfo *ci, JitT2Ref *r,
                             const struct TRGuard *g);
T2_FUNC void luaJ_tr_free (struct JitState *js, JitT2Ref *r);
/* ljit_r_t2.c, for ljit_v.c */
T2_FUNC int luaJ_t2_compile (lua_State *L, CallInfo *ci, JitT2Ref *r, const struct TRGuard *g);
T2_FUNC const void *luaJ_t2_turnaddr (const Proto *p, int pc);
LUAJ_FUNC void luaJ_keepfn (lua_State *L, LClosure *cl);
LUAJ_FUNC LClosure *luaJ_keptfn (lua_State *L, const Proto *p);
T2_FUNC int luaJ_t2_hold (lua_State *L, const T2Fns *f);
T2_FUNC int luaJ_t2_adddeps (lua_State *L, JitT2Ref *r, T2Fns *f);

/* ljit_r_t2.c, for ljit.c */
T2_FUNC void *luaJ_t2_select (struct JitCtx *J);
T2_FUNC JitT2Ref *luaJ_t2_ref (void *t2, int pc);
T2_FUNC void luaJ_t2_free (struct JitState *js, void *t2);
T2_FUNC void luaJ_t2_printstats (const JitT2Stats *t);
T2_FUNC void luaJ_t2_depsfree (void *deps);
/* ljit.c, for tier 2 */
T2_FUNC JitT2Stats *luaJ_t2_stats (struct JitState *js);
T2_FUNC int luaJ_makeroom (lua_State *L);
T2_FUNC void luaJ_t2_relink (JitT2Ref *r, const void *to);
T2_FUNC void luaJ_t2_unprobe (JitT2Ref *r);
T2_FUNC void **luaJ_t2_depsof (lua_State *L, Proto *p);
T2_FUNC const JitT2Proto *luaJ_t2_of (const Proto *p);

/* -DLUAJ_STATS (make stats): what compiling costs, printed at exit.
   costof: the value of 'e', its time counted for tier 't'; costadd: one
   more piece of code, of 'n' bytes */
#if defined(LUAJ_STATS)
T2_FUNC int luaJ_costclock (int t);
T2_FUNC void luaJ_costadd (int t, size_t n);
T2_FUNC void luaJ_costprint (void);
#define costof(t,e)	__extension__ ({ int o_ = luaJ_costclock(t);  \
	__typeof__(e) r_ = (e); luaJ_costclock(o_); r_; })
#define costadd(t,n)	luaJ_costadd(t, n)
#else
#define costof(t,e)	(e)
#define costadd(t,n)	((void)0)
#endif
#endif

#endif
