/*
** $Id: ljit_v.h $
** Copy-and-patch JIT, tier 2: the region compiler
** See Copyright Notice in lua.h
**
** It compiles a region: a loop, or a function's body, with the Lua functions that it
** can inline.
**
** The data: one flat table 'ir' of numbered values, checks and stores.  Each has
** an operation, a type and operands, which are numbers of others.  A slot of Lua
** is only a name: the state maps it to the number of its value.
** The algorithm: 'vscan' looks at the bytecode of a function (loops, what they
** write, what is read later).  'vbuild' goes over it once, and at a call of a Lua
** function over that one's code ('VFrame', ljit_v_call.c), and makes each value by
** 'vemit', which folds it, finds an equal one that was made before, or else puts it
** before the outermost loop that changes nothing of it.  'vneeds' goes back over the table:
** what is used, how long and how often.  'vregs' gives registers, and 'vcode'
** writes the code.
** What makes this simple:
** - memory is of some kinds ('VK_*'), each with a version, which a store of that kind
**   changes: a loaded value, or a check of a type, a size or a layout, holds as long
**   as the version is the same.  Most stores find a value of the same type, and so
**   change no type: then checks hold in the whole region, and go before its loops.
** - the slots in memory keep what they had at the region's entry; an exit stores
**   what changed ('VSnap').  It may go back to an earlier instruction, up to the
**   last store: so many checks share one exit.
** - a value whose type changes in the first turn of a loop, as a sum from 0 on:
**   the table is cut back to the loop's start, and the first turn comes apart.
**
** An example, from bytecode to machine code:
**	for i = 1, n do s = s + t[i] end
** where t is in slot 0 and s in slot 2; slot 3 counts the turns that are left, slot 4 has the
** step, slot 5 i.  A turn is GETTABLE, ADD (with its MMBIN), FORLOOP.  When s and the items are
** floats, the table of values is (a build with -DVDUMP prints it, see 'vdump'):
**	block 0, before the loop:
**	 v3  SLOT  3        what slots have; that it has this type is a check, too
**	 v4  SLOT  4
**	 v5  SLOT  5
**	 v7  IS    v4 1     a check: the step is 1
**	 v10 SLOT  2
**	 v12 SLOT  0
**	 v13 PTR   v12 +16  the address of its array
**	 v14 ALL   v12 v5 v3   a check: the items for all turns are there, and floats
**	 v23 ...            the address of the last of them (items lie downwards)
**	block 1, a turn:
**	 v8  PHI   v3       the turns that are left
**	 v11 PHI   v10 v17  s: v10 at first, then v17
**	 v16 LOAD  v23 v8   t[i], at v23 + 8 * v8
**	 v17 ADD   v11 v16
**	 v19 LOOP  v8       one less; another turn?
**	and at its end the exit 'R2 = v17'.
** - 'vscan' has said that the loop writes slots 2, 3, 5 and 6 and no table.  'vopen' begins it
**   with a PHI for each of these that lives on, as its value will depend on the turn.
** - 'vinstr' comes to GETTABLE.  'vlower' reads its slots from the state (t is not there yet, so
**   'vread' makes v12) and calls 'vitem', which asks 'vemit' for the array's address, for the
**   check, and for the load.  The type is a guess, from the item that is there now.  'vemit' puts
**   v13 and v14 before the loop, since nothing in it changes what they depend on.
** - ADD: 'varith' makes v17, and the state has it for slot 2.  Nothing is stored.
** - FORLOOP: 'vclose' gives each PHI its value from the end of the turn.  If that has another
**   type than the one before the loop, all from the loop's start on is made again, with the
**   first turn apart ('vreopen').
** - 'vneeds' finds that i itself is only asked for by exits: they make it from v8.
** - 'vregs' gives v8 the integer register 0, v11 and v17 the float register 0, v16 the float
**   register 1, v23 the integer register 3.
** - 'vcode' picks the templates of a turn, and 'finish' copies them and fills their holes:
**	tm_vgetf_1_0_3	F1 = [I3 + 8 * I0]	(rows of ljit_v_ops.h name the templates)
**	t2_fop_add_0_0_1	F0 = F0 + F1
**	t2_poll	leave if a hook or a signal is there
**	tm_vcount_0	I0 = I0 - 1, and back if it is not 0
** - If the check v14 fails, the region is left before the loop, by the exit that has the slots as
**   they are there.  'luaJ_h_trdeopt' counts that; soon a new version begins with what it taught
**   ('TRFact').
**
** Names in all files: V is the compiler (VC), R the region and its code (TR), F a function
** (VFrame), S what 'vscan' knows of one, B a block, L a loop, 'pc' an instruction of Lua, 'sn' an
** exit's state (VSnap), 'ty' a TY_* type.  VR is the number of a value, or of a block, loop, slot
** or exit; the names of operations begin with VO_, and are listed in ljit_v_ops.h.
**
** The files (ljit_v.c includes the others):
** ljit_v.c         a region from its bytecode to its code
** ljit_v_learn.c   versions of a region: what types to expect, and what failed checks teach
** ljit_v_scan.c    what the bytecode of a region reads, writes and jumps to
** ljit_v_ir.c      the table of values: how one is made, folded, found again and placed
** ljit_v_table.c   arrays, fields and upvalues
** ljit_v_obj.c     tables that are not made
** ljit_v_fn.c      closures that are not made
** ljit_v_lib.c     library functions
** ljit_v_call.c    calls
** ljit_v_loop.c    loops, and where ways meet
** ljit_v_lower.c   from bytecode to values
** ljit_v_regs.c    what values are needed, and their registers
** ljit_v_code.c    from values to items of code
** ljit_v_link.c    items of code, and their machine code
** ljit_v_ops.h     the operations of the table
** ljit_v_test.c    test builds only: what the compiler believes is checked when the
**                  code runs, and checks fail on purpose
*/

#ifndef ljit_v_h
#define ljit_v_h

#include <math.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "ldebug.h"
#include "lfunc.h"
#include "lobject.h"
#include "lopcodes.h"
#include "lstate.h"
#include "lstring.h"
#include "ltable.h"
#include "ltm.h"
#include "lvm.h"

#include "ljit_emit.h"
#include "ljit_stencils.h"
#include "ljit_t2.h"

/* ljit_v.c includes the files of the compiler: they are one object, and all in them is static */
#define V_FUNC	static

#if defined(LUAJ_T2CHECK) || defined(LUAI_ASSERT)
#define TR_CHECK
#endif

/* types of values: an integer, a float, a table, an integer or a float (VO_NUM); a pointer
   or, of a boolean, 0 or 1 in an integer register; nil is nowhere */
enum { TY_INT = 1, TY_FLT, TY_TAB, TY_MIX, TY_STR, TY_FN, TY_CFN, TY_CCL, TY_UD, TY_LUD, TY_TH,
  TY_POS, TY_BOOL, TY_NIL,  /* TY_POS: a node of a table; the slot has nil */
  TY_OPT,  /* one of the first three types, or nil (VO_OPT) */
  TY_OBJ,  /* a table that is not made (ljit_v_obj.c) */
  TY_WAYS = TY_OPT + TY_TAB + 1 };  /* another one on each way that led here (VO_ANY), or
               each time (VO_SLOTA); TY_OPT + a type: a field's in 'vanyfield' */

/* their tags; those from VEITHER on: with bit 4, which both variants may have */
static const unsigned char vtags[] = {0, LUA_VNUMINT, LUA_VNUMFLT, ctb(LUA_VTABLE), LUA_VNUMFLT,
  ctb(LUA_VLNGSTR), ctb(LUA_VLCL), LUA_VLCF, ctb(LUA_VCCL), ctb(LUA_VUSERDATA),
  LUA_VLIGHTUSERDATA, ctb(LUA_VTHREAD), LUA_VNIL, LUA_VTRUE, LUA_VEMPTY};

#define VEITHER(ty)	((ty) == TY_MIX || (ty) == TY_STR || (ty) >= TY_BOOL)

#define ISCR	5	/* the scratch register of integers: for the items of one
			   instruction, up to a call */

/* where a check is, and so what a failed one teaches: the same in all versions and
   regions.  part: the register of that function before the instruction 'pc' (-1: the
   function itself), or: */
#define AT_VALUE	(-2)	/* what the instruction does or gives */
#define AT_OPERAND	(-3)	/* the type of its operand that had several */
#define AT_WAY		(-4)	/* no check: a rare way to there */
typedef struct TRSite { const Instruction *pc; int part; } TRSite;

/* a check: 'failed' of a fact gets the bit of what it expected, or its 'level' is LEVEL_T1 if
   that is FAILED_ALL */
#define FAILED_ALL	0
#define FAILED_OTHER	1	/* no number; or it has no type */
#define FAILED_INT	(1 << TY_INT)
#define FAILED_FLT	(1 << TY_FLT)
#define FAILED_NUM	8	/* a number of either type, or one of several types */
#define FAILED_TYPE	(FAILED_OTHER | FAILED_NUM)
#define FAILED_ABSENT	16	/* an item, where '__index' or '__newindex' is a function */
#define FAILED_KEY	16	/* AT_OPERAND: that is a key, a float without an integer value */
#define FAILED_PLACE	32	/* a field where it was seen; an item that exists */
#define FAILED_TURNS	64	/* in many turns of a loop in a row; then as FAILED_ALL */
#define FAILED_EARLY	128	/* all items of a loop, before it; a layout */
/* how often such a check taught nothing new.  From LEVEL_ANY on nothing is taken for granted;
   what can't do without that is as LEVEL_T1: as in tier 1 ('vnolearn') */
enum { LEVEL_SEEN, LEVEL_ANY, LEVEL_T1 };
typedef struct TRCheck {
  TRSite at;
  short slot;          /* in the region's frame: what is there then had another type;
                          or -1 */
  unsigned char expected;  /* the bit */
  unsigned char ty;    /* of a slot: the type that it did not have, or 0 */
} TRCheck;

/* What checks at one site have taught.  They are only read while a version is compiled from
   them, so that it comes out the same when it is begun again; 'settle' adds what that found */
typedef struct TRFact {
  TRSite at;
  int failed;          /* the bits above */
  int level;
  uint32_t tag;        /* 0x100 and the tag that was there last, or 0 */
  int types;           /* the types that it had, or that a slot did not have */
} TRFact;

/* a function that the CALL 'at' has met */
typedef struct TRCallee {
  const Instruction *at;
  const void *f;       /* of a Lua function its Proto, or, with 'isc', a C function (only
                          compared) */
  int isc;
  int n;               /* how often it was new again */
} TRCallee;

#define MAXCALLEE	4	/* functions to choose among at a CALL */
#define MAXFAILED	12
#define MAXSEEN	32	/* (the last one is for all others: NEVERSEEN) */

/* one compiled version of a region */
typedef struct TRVer {
  struct TRVer *next;
  unsigned char *code;
  size_t size;
  struct TRGuard *guards;
  struct VTpl *tpls;
  TRCheck *checks; int ncheck, maxcheck;  /* those of its exits */
  int nseen;
  uint64_t seen[MAXSEEN];  /* 'luaJ_changes' when all that leads to a
                                   method was looked at */
  int nfailed;
  struct { int check, tag, n; } failed[MAXFAILED];  /* which ones, with what tag last,
                                   and how often */
  int nt1;             /* instructions of loops that run as in tier 1 */
  int looksahead;      /* it has a VO_ALL, VO_RUN or VO_RUNM */
  TRCallee *callee; int ncallee;  /* behind 'fact' */
  int nfact, maxfact;
  TRFact fact[1];      /* [maxfact]: what it was compiled with, and for the next one the types
                          that it went by */
} TRVer;

/* a way out where the region may learn */
typedef struct TRGuard {
  struct TRGuard *next;
  JitT2Ref *r;
  TRVer *v;
  const Instruction *pc;  /* where tier 1 goes on */
  int slot;            /* R[0] of the function of 'pc', in the region's frame */
  int call;            /* the slots of the region's function from here on belong to a call */
  int tried;
  uint32_t n;          /* failures */
  lua_Unsigned turn;   /* the turn of the region's loop that failed last, by its counter */
  lua_Unsigned nturn;  /* turns between all failures; of FAILED_TURNS: how many in a row */
#if defined(LUAJ_T2CHECK)
  uint64_t frame; uint32_t same;  /* 'vprogress' */
#endif
} TRGuard;

/* code references: 'v' is a stub (of a block), an exit or an item; K_NONE: not set, or it failed */
enum { K_NONE, K_NEXT, K_STUB, K_EXIT, K_ITEM, K_ABS };
#define UNSET	0x5EED5EEDu  /* a number of an item that is not set (or happens to be that) */

typedef struct Ref { unsigned kind : 3, v : 29; } Ref;

/* values of holes: a pointer, a number of slots, upvalue 'n' of a closure */
#define ADDR(p)		((uint64_t)(uintptr_t)(p))

#define SLOTS(n)	((uint32_t)(n) * (uint32_t)sizeof(StackValue))
#define UPVOFF(n)  \
  ((uint32_t)(offsetof(LClosure, upvals) + (size_t)(n) * sizeof(UpVal *)))

/* one copy of a template, and the values of its holes */
typedef struct Item {
  int st;
  Ref cont, target, x0, skip, xt, post, x1, x2;
  uint32_t ra, rb, a;
  uint32_t uvb, cs;    /* uvb: UPVOFF */
  uint32_t ko;
  int kc;              /* index in the pool, or -1 */
  uint64_t pc0, pc1;
  const Proto *t1;     /* the other values are those of tier 1 at 't1pc' of it */
  int t1pc;
  struct { uint32_t off, lsz; } bn[3];  /* holes B and C, A and K, BX and AX: nodes, or a
                          tag in B; where they are not set, the values above */
  uint32_t off, size, coff;  /* its place in the code; 'coff': of its cold part */
  int srcpc;           /* the instruction it is for */
  int role;            /* 0 in line, 1 begins a chain of blocks, 2 exit */
} Item;

typedef struct Exit {
  int kind, pc;
  int snap;            /* its 'VSnap' */
  int pushed, item;
  int room;            /* for a lack of CallInfos or stack slots, maybe (NEEDROOM) */
  int check;           /* that comes here, of the version's, or -1 */
  int due;             /* a collection may be due */
} Exit;

/* What exits teach.  EX_GUARD: 'learn' gets the check, or the way, that failed.  EX_T1, on in
   tier 1, and EX_INTERP, in the interpreter: nothing, as the region is over, or the
   instruction there does what it seldom does (a table grows, an error, a hook).  All of them
   have to bring the program on ('vprogress') */
enum { EX_T1, EX_INTERP, EX_GUARD };
#define TR_MAXFN	40
typedef struct TRChunk { struct TRChunk *next; size_t size; } TRChunk;

#define VMAXFNS	16	/* closures that are not made */

typedef struct TR {
  lua_State *L;
  Proto *p; LClosure *cl; StkId base;  /* the running function, and its frame */
  JitT2Ref *ref; TRVer *ver;
  int head, end;
  const Proto *fn[TR_MAXFN]; int nfn;  /* functions whose code is in the region */
  int early;           /* the function has just begun: earlier calls, or others, have left what
                          is in the slots after its arguments */
  int call;            /* from this slot on they are those of a call that runs (TRGuard) */
  int again, rounds;   /* once more, with closures or tables made ('vfnreal'); how often so far */
  int *goesby;         /* of each fact: the types that 'vtypesat' told */
  const Instruction *made[VMAXFNS]; int nmade;  /* the OP_CLOSURE of such closures */
  int nofns;           /* no closure is a value */
  int notabs;          /* no new table is one: the program asks how much memory is in use */
  int steps;           /* instructions compiled so far, see VMAXSTEPS */
  int usesci;          /* a value is in the register of 'ci' */
  int pc, role, pop;   /* of the items emitted now; the frame pushed */
  Item *items; int nitems, maxitems;
  Exit *exits; int nexits, maxexits;
  int *stubs; int nstubs;  /* the first item of each block, or -1 */
  uint64_t *pool; int npool, maxpool;  /* constants, before the code */
  TRChunk *mem;        /* chunks to free, the largest first */
  char *top; size_t left;  /* free space of the last one */
  const char *why;     /* it fails for this reason, or NULL */
} TR;

#define fail(R,msg)	((R)->why = (msg), 0)
#define GROW(R,arr,n,max,T,none)  \
  { if ((n) >= (max)) {  \
      int k_ = (max) ? 2 * (max) : 128;  \
      T *a_ = (T *)tmemraw(R, (size_t)k_ * sizeof(T));  \
      if (a_ == NULL) return none;  \
      if (max) memcpy(a_, (arr), (size_t)(max) * sizeof(T));  \
      (arr) = a_; (max) = k_; } }

/*
** The node of a key: its offset << 8 | lsizenode of the table, as in the inline
** caches; or 0: there is none.  0 there is node 0 of a table with one node; that is
** ONENODE here, a bit that no node has, which 'BARE' takes off
*/
#define ONENODE	(1u << 8)

#define BARE(nc)	((nc) & ~ONENODE)
typedef unsigned short VR;  /* the number of a value */
__extension__ typedef unsigned __int128 VSet;  /* of slots of a frame */
#define VSETBITS	128
#define VSLOTS	124	/* of a frame */
#define VFLD	188	/* names below: slots of all frames; from it on: fields of objects */
#define VNAMES	284
#define VMAXFR	64	/* frames */
#define VMAXROUNDS	4	/* until all closures of a version are made */
#define VMAXSTEPS	16	/* times the largest region: instructions compiled, those of
				   loops that begin again counted each time */

/* the sizes of the tables, by that of 'ir' */
#define VMAXIR	(V->max)
#define VMAXBL	(V->max / 4)
#define VMAXPEND	(V->max / 40)
#define VMAXSN	(V->max / 5)
#define VMAXER	(V->max / 20)
#define VMAXSE	(V->max + V->max / 2)
#define VMAXLOG	(V->max * 100)
#define VMAXSPARE	64	/* slots of VO_ANY */
#define VDEAD	0xffff	/* a slot that is not read any more */
#define VLAZY	0x8000	/* | loop: its value there, not asked for yet */
#define VKNOWN(r)	((r) != 0 && !((r) & VLAZY))	/* has the slot a value by now? */
#define VSWAP(x,y)	do { VR t_ = (x); (x) = (y); (y) = t_; } while (0)
#define VOPENTO(s)	((s) + 1)	/* open values end before slot s (which can be 0) */
#define VOPENEND(o)	((o) - 1)
#define VOPENMEM	0xffff	/* the end of open values is only in L->top */

enum {
#define OP(name,...)	VO_##name,
#include "ljit_v_ops.h"
#undef OP
  VO_MAX };

/* what an operation is, which of its operands are values, and its template ('ljit_v_ops.h') */
enum { V_DO, V_VAL = 1, V_CHK = 2, V_PUT = 4, V_EXIT = 8, V_PART = 16, V_LONG = 32 };
enum { U_AB = 3, U_AC = 5, U_ABC = 7, U_ACD = 13, U_ABCD = 15 };
enum { H_K = 1, H_SLOT = 2, H_TAG = 4, H_KTAG = 8, H_MEMA = 16, H_MEMB = 32, H_WHY = 64,
  H_T1 = 128, H_A5 = 256, H_B5 = 512, H_C5 = 1024, H_IN5 = 2048,
  H_OUT = 4096 };
enum { N_OBJECT = 1, N_PLACE = 2, N_TYPE = 4, N_UPVALS = 8, N_VALUE = 16,  /* needs */
  P_PLACE = 32, P_TYPE = 64,  /* says */
  M_OBJ = N_OBJECT, M_PTR = N_OBJECT | N_UPVALS, M_AT = N_PLACE, M_READ = N_PLACE | N_TYPE,
  M_SOME = N_VALUE, M_THERE = N_OBJECT | P_PLACE, M_ITEMS = M_THERE | P_TYPE,
  M_TAG = N_PLACE | P_PLACE | P_TYPE, M_TYPE = P_TYPE,
  W_PLACE = 128, W_ARRAY = 256, W_ITEMS = 512, W_OTHER = 1024 };  /* changes */
static const struct { const char *st; unsigned char what, uses; short holes, memory; }
  vopinfo[] = {
#define OPINFO(what,uses,memory,st,holes,...)	{st, what, uses, holes, memory},
#define OP(name,...)	OPINFO(__VA_ARGS__, NULL, 0, 0)
#include "ljit_v_ops.h"
#undef OP
};

#define VISEFF(op)	(vopinfo[op].memory & (W_PLACE | W_ARRAY | W_ITEMS | W_OTHER))
#define VISCHK(op)	(vopinfo[op].what & V_CHK)
#define VHASX(op)	(vopinfo[op].what & (V_CHK | V_EXIT))  /* with an exit */
enum { VC_LT, VC_LE, VC_EQ };
enum { VT_FALL, VT_CMP, VT_LOOP, VT_EXIT, VT_T1, VT_LAST };

enum { VG_DECIDED = 1, VG_LEARNED };  /* something depends on it; or it is no guess */

typedef struct VIns {
  unsigned char op, ty;
  unsigned char exact; /* a float that stands for an integer has to be the same: a check
                          (2: with what its exit needs) */
  unsigned char guess; /* of a type that is guessed (VGUESSED): 0: still open, or VG_* */
  unsigned char moved; /* of a table: so many of its keys were not where they were seen
                          (VO_LITTER: the loop counts its turns) */
  VR a, b, c, d;       /* operands: see ljit_v_ops.h */
  VR exit;             /* where a check goes that fails ('VSnap') */
  VR mem;              /* of what depends on memory: the store or marker before it */
  VR prev, next;       /* one with this operation; in its block */
  VR block;
  int k;
  int from;            /* of a check: see 'vcheckof' */
} VIns;

typedef struct VBlock {
  VR idom, far, loop;  /* far: another block that dominates it, half the way up or so */
  VR depth, deep;      /* depth: of idom; deep: loops around it, one less where not each
                          turn comes */
  VR era;
  VR phi, last, first; /* its instructions */
  VR snap;             /* of what is put here later; VT_EXIT: its exit */
  VR store, ahead;     /* its first store, and what is just before that, or 0 */
  VR osnap;            /* the exit that is good there, or 0 */
  VR succ[2], pred[2];
  unsigned char term, kind;  /* kind: of the exit */
  unsigned char np, likely;  /* number of 'pred'; which of 'succ' comes next */
  unsigned char on;    /* 'vunmade': 1: the object comes there, 2: it is made there */
  int kept;            /* 'vblock' */
} VBlock;

/* What a name has: its value, or 0: it is still in its slot, VDEAD: none, or VLAZY | a loop: what
   that had at its start.  A type of its own, as only 'vread' makes a value of all that */
typedef struct VName { VR raw; } VName;
#define NAMED(r)	((VName){r})

typedef struct VState {
  VName s[VNAMES];
  VR v[64];            /* versions of kinds of memory */
  VR block, snap;      /* snap: an exit that is good from here on, or 0 */
  VR open;             /* VOPENTO(s): what an open call or '...' left ends before slot s, and
                          the next instruction takes it; 0: nothing is open; or VOPENMEM */
#define VREAL	255
  VR alt;              /* the way leads to a CALL: 1 + the function that it has there, of those
                          that 'vchoose' knows; VREAL: that is called, not inlined; else 0 */
  int dead;            /* this way has ended: what ends a block sets it, and nothing is put there
                          any more; a state from before that, or of another way, goes on */
} VState;

/* From one VO_T1 to the next, or two ways that met: only here do values stay in
   registers.  All slots are in memory at its start (a name that is 0 still is) and
   do not change there before its end */
typedef struct VEra {
  VR block, snap, up;  /* its first block and exit; the one before it */
  VR from;             /* its values begin here */
  int call, depth;     /* after a VO_T1; how many frames are in each other */
  uint64_t bare;       /* its slots of 'vspills' that get values without a tag */
  VR old[VFLD];        /* what slots had before (0: see 'up'), VDEAD: new ones */
} VEra;

/* how much of all tables is used, and what grows with them: all that is so far of the region.
   What goes back to an earlier place ('vcut') gets these back at once: a new table needs its
   size here */
#define VSIZES  \
	int nir, nblocks, nsnaps, nsnapslots, nconsts, npend, nframes, nfns; \
	int nloops;  /* (0: the last instruction of the region's function) */ \
	int neras;  /* (the last one) */ \
	int nobjs, nobnames;  /* objects; names */ \
	int room;  /* the slots that stock Lua would ask for */ \
	int tmp;  /* spare slots after the frames: one of VO_GET, and of VO_ANY */ \
	int nlog;  /* bytes of 'log' */
typedef struct VSizes { VSIZES } VSizes;

/* where the lists of values begin */
#define VHEADS  \
	VR chain[VO_MAX + 32];  /* the last value of each operation; constants: by their bits */ \
	VR same[256];  /* the last one with these bits of its operation and operands: see 'sib' */
typedef struct VHeads { VHEADS } VHeads;

typedef struct VLoop {
  int row;             /* in 'VScan.rows' of its function */
  int head, end, a;    /* pcs; a: of a counted loop: its slots, else -1 */
  int own;             /* the first of the three slots that a 'for' has for itself, else -1:
                          see 'vforslot' */
  int run;             /* over 'ipairs': the type of the items, else 0 */
  int left;            /* it may end before the last turn */
  int slow;            /* a turn may take long: it has a loop or a V_LONG.  (Loop 0: the
                          same of the whole region) */
  int mem;             /* with a VO_T1: each turn begins with all in memory */
  VR pre, first, last, outer;  /* blocks */
  VR index, counter, init, count, tab;  /* tab: over 'ipairs': the table */
  VR mark;             /* the version of the memory that it writes, at its start */
  int step;
  int frame;           /* its frame */
  uint64_t kill;
  VSet set, up;        /* it writes: slots of its frame, of the region's
                              function by upvalues, kinds of memory */
  VState in;
  VR phiof[VNAMES]; VName start[VNAMES];  /* start: of its turns */
  VR slots[VNAMES]; int nphi;
  VSizes was; VHeads heads;  /* before it */
  uint64_t sum;        /* (check build) of all tables then: 'vcut' */
} VLoop;

typedef struct VSnap { int frame, pc, at, n; int x, open; } VSnap;
typedef struct VSlot { VR s, v; } VSlot;
typedef struct VPend { int frame, pc, cold; VState st; } VPend;

/* the ways after a test: what both begin with, and their blocks; to[1]: where it is true.
   0: that way is never taken.  'vtakeway' leads into one of them */
typedef struct VWays { VState st; int to[2]; } VWays;

/* a loop of the bytecode */
typedef struct VRow {
  VSet set, up; uint64_t kill;  /* see 'VLoop' */
  int head, end;       /* its first instruction, or that of the turns of a 'for'; the last one:
                          other jumps back go to that jump.  NOEND: a 'for' of which that is not
                          in the region, as each turn leaves it */
  int isfor;           /* it is one with a counter or an iterator */
} VRow;

#define NOEND	(-1)

/* what 'vscan' finds out about the pcs head to end of a function: [pc - head] */
typedef struct VScan {
  const Proto *p; int head, end;
  VSet *live;          /* registers that are read later */
  unsigned char *nlocal;  /* 'vnlocal' */
  VRow *rows; int nrows;  /* its loops in the order of their heads, outer ones first (but one
                             without an end last) */
  int *row;            /* the first one from here, or 'nrows' ('vrowof') */
  int self;            /* 1: calls of itself in the place of a return are one more loop, over all
                          of it; it ends at 'end' + 1, where no instruction is */
  unsigned char *again;  /* does a way lead from here to such a call? */
} VScan;

typedef struct VObField {  /* its key (NULL: the integer 'i'; VMT: its metatable) */
  const TString *key; lua_Integer i;
  VR name;             /* its value is that of this name */
} VObField;

typedef struct VOb {   /* an object */
  const JitTpl *tpl;   /* of its constructor */
  int bare;            /* a key of that had nil from the start, or an item came late: the others
                          may be at other places.  For all ways; so never together with: */
  int emptied;         /* on some way a key of that may have got nil, and keeps its place */
  int n, loop;         /* n: of keys; loop: it stands for those of all turns */
  VR from;             /* of which it is a copy */
  VR real;             /* the table that was made of it last, see 'vstillob' */
  VObField f[VMAXKEYS];
} VOb;

typedef struct VFn {   /* a closure that is not made (ljit_v_fn.c) */
  const Instruction *pc;  /* its OP_CLOSURE */
  Proto *p;
  int n;
  struct {
    int frame;         /* it is the variable in slot 'at' while this frame is there; or
                          -1: upvalue 'at' of the closure 'v' (0: the region's) */
    int at;
    VR v;              /* the value of that variable after that, or 0: not known */
    VR guard;          /* the check that 'v' is a closure with these upvalues */
  } up[VMAXUPS];
} VFn;

typedef struct VHeld { unsigned char on[VNAMES]; unsigned short n[LUAJ_MAXOBJECTS]; } VHeld;

/* the first turn of a loop, compiled apart from the others */
enum {
  PEEL_NONE, PEEL_NOW,  /* it is wanted, or being compiled */
  PEEL_DONE,
  PEEL_CALL  /* the first call of a generic loop, before its first turn */
};

/* where 'vbuild' is with a loop: 'vcut' puts it back ('vloopat') */
typedef struct VLoopAt {
  VR count, ver, tver; /* over 'ipairs': its count, all tags and those of the type of
                          its items at the last step */
  VR world, nodes;     /* over 'next': the version of VK_KEYS then, and where the nodes of
                          the table are */
  unsigned char run;   /* over 'ipairs': the type of its items */
  unsigned char each;  /* over 'ipairs': 1: the items have any type ('veach') */
  unsigned char peel;  /* PEEL_* */
} VLoopAt;

/* what 'vbuild' knows of a loop of a frame */
typedef struct VSeen {
  VLoopAt at;
  unsigned char *want; /* what was learnt for the next try: [slot]: what else than its type at
                          the start it has to hold ('vjoin'); NULL: nothing */
} VSeen;

/* a function whose code is in the region: 0: its own; others: inlined at a call */
typedef struct VFrame {
  const VScan *scan;
  const Instruction *code;
  int off;             /* the slot of its R[0] */
  int parent, callpc;  /* the frame, and the call there, to which it returns */
  int back, backpc;    /* after its code 'vbuild' goes on after this: the same, but
                          for a tail call */
  int depth, tail;     /* tail: it was entered by a tail call */
  int mm;              /* called by an instruction that is no call */
  int cm;              /* a '__call' of what is called, which is its first argument */
  int pcall;           /* 1: 'pcall' calls it, 2: something in what that calls */
  int by;              /* then: which C function that really is (BY_...) */
  int self;            /* its function is the region's own closure */
  int result, want;    /* the slot for its results, and how many, or -1: all */
  int nextra;          /* of one with '...': so many slots before it have its function
                          and arguments, as the call left them */
  const LClosure *cl;  /* one that was seen there */
  VR guard;            /* the check that it is this function, or what is in the block after the
                          choice of it among several, or 0 */
  unsigned char *way;  /* only its ways to a return without an effect are inlined: where
                          they go on ('vshortway'); or NULL */
  int nargs;           /* then: slots of the call: they stay as they are, see 'vnoway' */
  struct VSeen *seen;  /* [row] */
} VFrame;

/* What helps when an instruction has failed: only this tells it, and the later ones win */
typedef enum VCure {
  CURE_NONE,           /* nothing; but in an inlined function, the call to it as in tier 1 */
  CURE_T1,             /* this instruction is as in tier 1 */
  CURE_LOOP,           /* a loop around it begins again: 'redo' */
  CURE_FULL            /* nothing: no more room in one of the tables */
} VCure;

/* the compiler of one region.  [nir]: as long as 'ir', and so on */
typedef struct VC {
  TR *R;

  /* the table of values */
  union { VSizes size; struct { VSIZES }; };  /* (V->size.nir is V->nir) */

  VIns *ir; int max;   /* max: the room for them */
  uint64_t *consts;    /* constants */
  const void *const *example;  /* [nir] of a pointer: the object that was seen there; of a
                          number in an outer variable: the variable.  Set by 'vexis' */
  unsigned char *itemty;  /* [nir] of a table: the type of an item that was stored; of
                          VO_LEN: it may look for the length */
  union { VHeads heads; struct { VHEADS }; };
  VR *sib;             /* [nir] the one before with the same bits */

  /* What was there before the last mark (the start of a loop, or of an instruction that may be
     refused) changes only by way of 'vkeep', 'vold' and 'vblock': 'vcut' puts it back */
  char *log;
  VSizes mark;
  int marks;           /* how many there were */

  /* where they are, and the exits */
  VBlock *blocks;
  VLoop *loops;
  VEra *eras;
  VSnap *snaps;
  VSlot *snapslots;

  /* the functions, and tables and closures that are not made */
  VScan scans[VMAXFR]; int nscans;
  VFrame frames[VMAXFR];
  int top;             /* the slots of all frames */
  int level;           /* is a function inlined in itself? */
  int mm;              /* is a metamethod inlined? */
  int calltop;         /* where the arguments of all calls of C functions end */
  int nargs;           /* the most of a VO_FAST */
  int alias;           /* 'valiases' */
  VOb *objs;           /* objects */
  VFn fns[VMAXFNS];    /* closures */
  int maxob;           /* the most slots that an exit needs to make objects */

  /* where 'vbuild' is, and what it knows there */
  int frame, pc;
  VState st;
  VPend *pend;         /* ways to later instructions */
  uint64_t ways;       /* the bits of the pcs of these, modulo 64 */
  VSet written;        /* slots */
  unsigned char *tier1;  /* [pc - head] of the region's function: is a VO_T1 */
  struct { VR t, b; lua_Integer k; int ty; } read;  /* the item that was read last */
  struct { const void *key; int types; } names[64];  /* by their kinds of memory:
                          'vfieldkind', 'vnametypes' */
  int deep;            /* 'vnamed' in itself */
  int again;           /* so many tables that follow are like 'like': 'vallturns' */
  Table *like;
  int alt;             /* 'st.alt' where this instruction began */
  VCure cure;          /* how the instruction in work goes on when 'R->why' says that it failed */
  struct {
    int loop;          /* the one that begins again (CURE_LOOP) */
    int apart;         /* the loop whose first turn is to come apart then, or 0 */
    VR bad;            /* an object that has to be a table before it ('vobclose'), or 0 */
  } redo;
  int raw;             /* 'vitem' is for 'rawget' or 'rawset': no metamethod counts */

  /* registers and code: of 'vneeds', 'vregs' and what comes after */
  unsigned char *need; /* [nir] 1: only in exits; 2: in the code */
  int *pos, *end;      /* [nir] where it is made, and used last */
  int *turn;           /* [nir] where a turn of its loop uses it last (of a phi) */
  int *bpos;           /* [nblocks] the end of a block */
  unsigned *weight;    /* [nir] how often it is used */
  VR *iv;              /* [nir] of a load or store: the index whose count it may take
                          ('vlasts') */
  VR *hint;            /* [nir] a value that would like the same register */
  short *loc;          /* [nir] its register, or the slot in memory -1 - loc, or none */
  int usesflt;         /* a float is in a register */
#if defined(TR_CHECK)
  VR told;             /* the last change of memory that 'veffect' made */
#endif
#if defined(LUAJ_T2CHECK)
  VR now;              /* the instruction whose code is made, or 0: 'vlintnamed' */
  struct VProof *proof;  /* [nir] see 'vprove' */
  VR callee[VMAXFR];  /* [nframes] what says which function that of a frame is */
#endif
  int nspill, fewregs;  /* fewregs: register 7 (2: and 6) is for values in memory */
} VC;

/*
** Short names, where 'V' is the compiler.  Instructions of Lua:
*/
#define VF	(&V->frames[V->frame])  /* the frame of the instruction that is compiled */
#define VERA(q)	(V->blocks[(q)->block].era)  /* that of the state 'q' */
#define VTHISERA(r)	(ISK(r) || V->blocks[VI(r)->block].era == VERA(&V->st))
#define VLOOP	(V->blocks[V->st.block].loop)  /* the innermost loop there, or 0.  So what goes
                             before a loop 'L' has 'L->in' for the state, and nothing else */
/* in 'loops': where that instruction begins, for when it is refused */
#define VTHISINSTR	(V->frame == 0 ? 0 : LUAJ_MAXLOOPS + VF->depth)
/* where the program is when 'vbuild' is at 'pc': after the loop 'self' at its start */
#define VAT(S,pc)	((S)->self && (pc) == (S)->end + 1 ? (S)->head : (pc))
#define VFUNC(F)	((F)->off - (F)->nextra - 1)  /* the slot of its function: before its R[0]
				   are its extra arguments */
/* the slot of what is called there: that, or before it the C function with its handler */
#define VCFUNC(F)	(VFUNC(F) - ((F)->pcall != 1 ? 0 : (F)->by == BY_XPCALL ? 2 : 1))
#define VISMMBIN(op)	((op) >= OP_MMBIN && (op) <= OP_MMBINK)
#define VISCMP(op)	((op) >= OP_EQ && (op) <= OP_TESTSET)
#define VISLAST(op)	((op) >= OP_TAILCALL && (op) <= OP_RETURN1)
#define VSBIT(s)	((VSet)1 << (s))
#define VSFROM(a)	(~(VSet)0 << (a))  /* register a and all after it */
#define VFROM(k)	(~(uint64_t)0 << (k))  /* kinds of memory */
#define VBIT(s)	((uint64_t)1 << (s))
#define VMAXINDEX	16	/* tables that follow each other by '__index' */

/*
** What a value is
*/
#define VI(r)	((const VIns *)&V->ir[r])  /* (it stays as it was made, but for: */
#define VNEW(r)	vnew(V, r)  /* one that 'append' just made: only here it gets its other fields.
			   (Not what 'vemit' gives: that may be older, and somebody else's) */
#define VOLD(r)	vold(V, r)  /* its place in lists; what the next turn has for a phi; that it
			   has to be 'exact', or its type decided something; what is known of a
			   new table now; and what the passes after 'vbuild' decide) */
#define ISK(r)	(VI(r)->op == VO_K)
#define KINT(r)	((lua_Integer)V->consts[VI(r)->k])
#define KPTR(r)	((void *)(uintptr_t)KINT(r))
#define ISNUMTY(ty)	((ty) == TY_INT || (ty) == TY_FLT)
#define ISPTR(ty)	((ty) == TY_TAB || ((ty) >= TY_STR && (ty) < TY_BOOL))
#define ISNUM(r)	(VI(r)->ty <= TY_FLT || VI(r)->ty == TY_MIX)
#define VISFLT(r)	(VI(r)->ty == TY_FLT)
#define ISTAB(r)	vistab(V, r)

/* may the value 'r' be nil?  Then a metamethod may count, and the key may be none */
#define VMAYNIL(r)	(VI(r)->ty == TY_NIL ||  \
	VI(r)->ty == TY_WAYS || VI(r)->ty == TY_OPT)

/* The type of a slot after a VO_T1 is a guess, from what an earlier turn left there, and
   so may be that of a VO_TMP.  Until something depends on it, an operation that wants
   another one may set it */
#define VGUESSED(r)	(VI(r)->op == VO_SLOT || VI(r)->op == VO_TMP)
#define VDECIDED(r)	((void)(VGUESSED(r) && VI(r)->guess != VG_DECIDED &&  \
			        (VOLD(r)->guess = VG_DECIDED)))

/* objects: tables that are not made.  'vreal' makes one, and gives its new name to all of the
   state, but not to the variables of C.  So VISOBJ, which has to be asked before any use of an
   object, looks up what the variable 'r' is now, and sets it to that: an old name is never used.
   VOBNAME: is 'r' the name of an object?  In a state that is not the current one, or after it */
#define VOBNAME(r)	(VKNOWN(r) && VI(r)->ty == TY_OBJ)
#define VISOBJ(r)	(VOBNAME(r) && vstillob(V, &(r)))
#define OB(r)	((const VOb *)&V->objs[VI(r)->k])
static const char vmt = 0;
#define VMT	((const TString *)&vmt)  /* the 'key' of its metatable */

/* a table made by 'vcopylist' */
#define VISCOPY(r)	(VI(r)->op == VO_FAST && VI(r)->ty == TY_TAB)
/* a table made here: its example is a model, that of all others is an object of the program */
#define VISMADE(r)	(VI(r)->op == VO_NEW || VISCOPY(r))

/* What is known of the type of a table made here: the compiler's own, and the only tables that
   it may write to ('vmodel') */
typedef struct VModel {
  Table *live;  /* the one in its slot when this was compiled, or NULL: see 'vtable' */
  const JitTpl *tpl;  /* VO_NEW: the template of its code */
  Table t;  /* the example */
} VModel;

/*
** Slots, and their values in the current state
*/
#define VNEXT(s)	((s) + 1 == V->top ? VFLD : (s) + 1)  /* the name after 's' that is used */
/* reading them, RDSLOT and RDANY as they are: maybe of any type (TY_WAYS).  RDOPT gives that one
   type, and RD also asks that it is no nil; both may make a check for it.  RDSLOT takes a slot,
   the others a register of the frame */
#define RDSLOT(s)	vread(V, &V->st, s)
#define RDANY(a)	RDSLOT(VF->off + (a))
#define RDOPT(a)	vnotany(V, VF->off + (a))
#define RD(a)	vsome(V, RDOPT(a))
/* writing them: a slot, or a register of the frame */
#define WRSLOT(name,r)	((void)(V->st.s[name] = NAMED(r)))
#define WR(a,r)	WRSLOT(VF->off + (a), r)

/* what a slot gets, instead of a value: */
#define VTAGOF	0x1000	/* | slot: the tag of the number stored there before as a float */
#define VISOF	0x2000	/* | slot: 0 if the value stored there before is a nil */
#define VSPARE	0x4000	/* | that of the slots after the frames */
#define VS_OBJ	0xffff	/* (in an exit) what follows is an object to make */

/* of a value of two parts: what the second one is for its slot */
#define VRAW	1	/* k of a VO_GET or VO_SET by a key: without metatables */
#define VPAIR(r)	(VI(r)->ty == TY_MIX ? VTAGOF : VI(r)->ty == TY_OPT ? VISOF : 0)

/* the spare slot of 'i', a VO_ANY or VO_SLOTA; the slot that the VO_TMP 'i' reads */
#define VSPARED(i)	((i)->op == VO_ANY ? (i)->k : (int)(i)->d)
#define VTMPAT(V,i)	\
	((V)->top + (VI((i)->a)->ty == TY_WAYS ? VSPARED(VI((i)->a)) :  \
	             (i)->op != VO_TMPIS && (i)->k >> 2 ? (V)->nspill + ((i)->k >> 2) - 1 : 0))

/*
** Memory, by kinds: a store changes the version of its kind, and a load names the
** version that it reads
*/
enum {
  VK_WORLD = 6,        /* after items and upvalues, three of each: integers, floats, all
                          else.  Addresses, sizes, layouts and metatables */
  VK_TAGINT, VK_TAGFLT,  /* tags of items and fields, by what they say.  One that changes
                          changes the kind of what it was, and VK_TAGS */
  VK_NUM,              /* items that are numbers of either type */
  VK_TAGS,             /* any tag; the lengths of tables */
  VK_ARR,              /* addresses of arrays */
  VK_OTHER,            /* tags of other types, and of numbers of either type */
  VK_KEYS,             /* which nodes of tables have values */
  VK_UPNUM,            /* upvalues that are numbers of either type */
  VK_UPTAG,            /* tags of upvalues */
  VK_UPAT,             /* where upvalues are: nothing in an era changes it */
  VK_FIELD0            /* fields, by name ('vfieldkind') */
};
#define VK_ITEM(ty)	(((ty) > TY_FLT ? TY_TAB : (ty)) - 1)
#define VK_UPV(ty)	(3 + VK_ITEM(ty))
#define VK_TAG(ty)	((ty) == TY_INT ? VK_TAGINT : (ty) == TY_FLT ? VK_TAGFLT :  \
	 (ty) == TY_NIL ? VK_TAGS : VK_OTHER)
#define VISUP(m)	((m) == VK_UPNUM || ((m) >= VK_UPV(TY_INT) && (m) <= VK_UPV(TY_TAB)))

/* a place in memory that has a value of Lua: an item, a field, an upvalue */
typedef struct VPlace {
  VR base, index;
  int off;             /* the value is at base + 8 * -index + off */
  int tagoff;          /* its tag at base + index + tagoff */
  int kind;            /* VP_*; of the others the kind of their memory (VK_*) */
  const TValue *seen;  /* what was there, or NULL */
  VR guard;            /* the check that what is there may be read, or 0 */
} VPlace;

enum { VP_ITEM = -1, VP_UPV = -2, VP_ANY = -3 };  /* ANY: a field, by any name */

#define VFIELD	(1 << 28)  /* k of a VO_ITEMN and so on: a field, and its offset (indices are
			      smaller) */
#define VALLK(k,step)	((step) * 256 + (k) + 127)	/* of a VO_ALL: -127 <= k <= 128 */

/*
** Making values: 'vemit', where a value or check that needs an earlier check to be safe
** names it as its 'guard': it is not put before that
*/
#define PUREG(op,ty,a,b,k,guard)	vemit(V, op, ty, a, b, 0, k, -1, guard)
#define PURE(op,ty,a,b,k)	PUREG(op, ty, a, b, k, 0)  /* it never changes */

/* what is so as long as no table changes its layout, size or metatable; or a tag */
#define WORLDG(op,ty,a,b,k,guard)	vemit(V, op, ty, a, b, 0, k, VK_WORLD, guard)
#define WORLD(op,ty,a,b,k)	WORLDG(op, ty, a, b, k, 0)
#define TAGGED(op,ty,a,b,k)	vemit(V, op, ty, a, b, 0, k, VK_TAGS, 0)
#define ARRAYOF(t)  \
	vemit(V, VO_PTR, TY_TAB, t, 0, 0, (int)offsetof(Table, array), VK_ARR, 0)
#define METAOF(t)	WORLD(VO_PTR, TY_TAB, t, 0, (int)offsetof(Table, metatable))

#define vkbool(V,b)	vconstbits(V, TY_BOOL, (uint64_t)(b))
#define VEVENT(V,e)	(G((V)->R->L)->tmname[e])  /* its name */
#define VISEVENT(key)	(getshrstr(key)[0] == '_' && getshrstr(key)[1] == '_')

/* the value 'v' of any type is no nil (a check) */
#define vnotnil(V,v)	PURE(VO_NZ, 0, PURE(VO_TMPI, TY_INT, v, 0, 0), 0, 0)

/* 'r' is what 'vemit' gives, and 'how' it came by that: the same operation before, a store,
   a new one before a loop, or here.  Test builds check it in the region (ljit_v_test.c) */
enum { VCSAME = 1, VCSTORED, VCMOVED, VCLOADED };

/* rows of 'vlib' (ljit_v_lib.c); from VL_NAMED on they have names */
enum { VL_MOD, VL_POW, VL_TOI, VL_LTTAG, VL_LEN, VL_CHARS, VL_CHAR, VL_EQ, VL_LESS, VL_TABEQ,
       VL_SAME, VL_HIDDEN, VL_JOIN, VL_CALL, VL_CALLS, VL_FORMATS, VL_FINDS, VL_SURE,
       VL_NAMED, VL_FLOOR = VL_NAMED, VL_CEIL, VL_IMIN, VL_FMIN, VL_FMAX };
/* k of a VO_BARR: the number of an upvalue, or: */
enum { VB_TABLE = -1, VB_WATCH = -2 };

/*
** Where a value is in the code: 'loc'
*/
#define VNOLOC	(-1000)
#define VSPILL	(-999)	/* in memory, still without a slot */
#define VHASREG(r)	(V->loc[r] >= 0)
#define INMEM(r)	((r) && !VHASREG(r))
#define VHASSLOT(r)	(V->loc[r] < 0 && V->loc[r] > VSPILL)	/* see 'vmemof' */

/* no register or memory holds it */
#define VNOWHERE(r)	(ISK(r) || (VI(r)->ty == TY_NIL && VI(r)->op <= VO_PHI))

/* x + k in an exit is made there (t2_sts) */
#define VSUM(i)  \
	((i)->op == VO_ADD && (i)->ty == TY_INT && ISK((i)->b) &&  \
	 KINT((i)->b) >= -127 && KINT((i)->b) <= 128)

#define vcheckref(V,i)	vfailref(V, (i)->exit, vcheckof(V, i))


/* ljit_v_learn.c */
V_FUNC void freever (struct JitState *js, TRVer *v);
V_FUNC TRVer *newver (lua_State *L, const JitT2Ref *r, const TRGuard *g);
V_FUNC void settle (TR *R);
V_FUNC const TRFact *vfact (const VC *V, const Instruction *pc);
V_FUNC int vfailed (const VC *V, const Instruction *pc);
#define VFACT	vfact(V, VF->code + V->pc)  /* of the current instruction */
#define VFAILED	vfailed(V, VF->code + V->pc)
#define VLEVEL	(VFACT ? VFACT->level : LEVEL_SEEN)
V_FUNC TRCheck vcheckof (const VC *V, const VIns *i);
V_FUNC int vturnsat (const JitT2Ref *r);


/* ljit_v_scan.c */
V_FUNC VSet vsets (Instruction i);
V_FUNC int vfieldkind (VC *V, const void *key);
V_FUNC const VScan *vscan (VC *V, const Proto *p, int h, int e);
V_FUNC int vforslot (const VC *V, int s);
V_FUNC int vrowof (const VScan *S, int head, int isfor);
V_FUNC int vbegins (const VScan *S, int pc);


/* ljit_v_ir.c */
V_FUNC VR vconstbits (VC *V, int ty, uint64_t b);
V_FUNC int vtypeof (const TValue *o);
V_FUNC int vnewtype (TRFact *f, int tag);
V_FUNC VIns *vnew (VC *V, VR r);
V_FUNC VIns *vold (VC *V, VR r);
V_FUNC int vnewspare (VC *V, int n);
V_FUNC VR vread (VC *V, VState *q, int s);
V_FUNC VR vnotany (VC *V, int s);
V_FUNC VR vsnapnow (VC *V);
V_FUNC VR vemit (VC *V, int op, int ty, int a, int b, int c, int k, int mem,
                VR guard);
V_FUNC VR vhere (VC *V, int b);
V_FUNC VR vsome (VC *V, VR r);
V_FUNC VR vfloatof (VC *V, VR r, VState *q, int pc, VR *tag);


/* ljit_v_table.c */
V_FUNC int vistab (VC *V, VR r);
V_FUNC VR vtmp (VC *V, VR g, int at, int ty, VR sn, int block);
V_FUNC VR vtyped (VC *V, VR any, int ty);
V_FUNC VR vnamed (VC *V, VR t, const TString *key, VR v, VR guard);


/* ljit_v_obj.c */
V_FUNC VR vobvalue (VC *V, VR r, const TString *key, lua_Integer i);
/* the metatable of object 'r', or 0 */
#define vobmeta(V,r)	vobvalue(V, r, VMT, 0)
V_FUNC int vstillob (const VC *V, VR *r);
V_FUNC VR vreal (VC *V, VR r);
V_FUNC void vsnapobs (VC *V, VState *q, int at);


/* ljit_v_fn.c */
#define VISFNEW(r)	(VI(r)->op == VO_FNEW)
V_FUNC int vfnist1 (const VC *V, int pc);
V_FUNC int vfnsmade (VC *V);
V_FUNC void vfnsclosed (VC *V, int pc, int s);
V_FUNC void vfnreal (VC *V, VR r);
V_FUNC void vfnafter (VC *V, const VLoop *L, VR r);
V_FUNC int vthere (const VC *V, int f);
V_FUNC VR vnewfn (VC *V, int pc);
V_FUNC void vsnapfn (VC *V, VState *q, VR r, unsigned char *done);
V_FUNC int vfnmake (VC *V, VR r, int s, const VSlot *e, int n, int top);


/* ljit_v_lib.c */
V_FUNC int vfloats (const VC *V, VR r);
V_FUNC int vsubis (VC *V, VR *x, VR *y);


/* ljit_v_call.c */
V_FUNC int vtop (VC *V, int to);
V_FUNC VR vevent (VC *V, VR x, TMS e);
V_FUNC int visindexed (const VC *V, VR t, TMS e);
V_FUNC int vkeycall (VC *V, int pc, VR t, VR key, VR v, int res);
V_FUNC int vlacks (VC *V, VR t, const TString *key, VR *guard);


/* ljit_v_loop.c */
V_FUNC VPend *vpend (VC *V, int frame, int pc, int cold);
V_FUNC VLoopAt *vloopat (VC *V, VSeen *seen);
V_FUNC int ventries (VC *V, VR t, int *ty, TValue *o);
V_FUNC VR vspare (VC *V, int k, const TValue *o);
V_FUNC VR vcopied (VC *V, VR q, int from, const TValue *o);
V_FUNC int vunseen (const VC *V, int pc);
V_FUNC VR vnextkey (VC *V, VR t, VR q, int *k);


/* ljit_v_lower.c */
V_FUNC void vexit (VC *V, int pc, int kind);
V_FUNC int vtruth (VC *V, VR r);
V_FUNC int visnil (VC *V, VR r);
V_FUNC void vgoto (VC *V, int pc, int cold);
V_FUNC void vbranch (VC *V, int cond, VR a, VR b, VWays *w);
V_FUNC void vbranchnil (VC *V, VR r, VWays *w);
V_FUNC int vtakeway (VC *V, const VWays *w, int is);
V_FUNC int vbothways (const VC *V, const VWays *w);
V_FUNC VR vmarker (VC *V);
V_FUNC void vstoreall (VC *V, VState *q, int pc, int all);
V_FUNC int vnewera (VC *V, int b, int pc, int call, VSet set);
V_FUNC void vsettier1 (VC *V, int pc, int how);
V_FUNC int vtier1 (VC *V, int pc);
V_FUNC void vputspare (VC *V, VR r, int k, int b);
V_FUNC VR vputany (VC *V, VR u, VR v, const VState *x, const VState *y, int j);
V_FUNC int vtest (VC *V, int pc, VR x, VR y, int cond);
V_FUNC VR voperandc (VC *V, Instruction i);
V_FUNC int vclassed (const VC *V, VR t);
V_FUNC unsigned char veach (VC *V, int pc, int end, VR t);
V_FUNC int vsimple (Instruction i);
V_FUNC int vbuild (VC *V);


/* ljit_v_regs.c */
V_FUNC int vneeds (VC *V);
V_FUNC int vregs (VC *V);


/* ljit_v_code.c */
V_FUNC int vget (VC *V, VR v, int d);
V_FUNC int vintreg (VC *V, VR v, int scr);
V_FUNC int vfltreg (VC *V, VR v, int scr);
V_FUNC int vinreg (VC *V, VR v, int d);
V_FUNC Item *vtemplate (VC *V, const VIns *i, int d, const char *name, int holes);
V_FUNC Ref vexitref (VC *V, int sn, int kind);
V_FUNC Ref vfailref (VC *V, int sn, TRCheck c);
V_FUNC int vmemof (VC *V, VR v);
V_FUNC int vtoslot (VC *V, VR v, int slot);
V_FUNC int vcode (VC *V);


/* ljit_v_link.c */
V_FUNC int stencilnamed (const char *fmt, ...);
V_FUNC Ref ref (int kind, int v);
V_FUNC int newitem (TR *R, int st);
V_FUNC int poolk (TR *R, const uint64_t *k, int n);
V_FUNC int poolf (TR *R, lua_Number x);
V_FUNC int pooli (TR *R, lua_Integer x);
V_FUNC int kitem (TR *R, int st, int k);
V_FUNC Item *item (TR *R, int st);
V_FUNC int slotitem (TR *R, int st, int slot);
V_FUNC int exititem (TR *R, int it, Ref x);
V_FUNC int jump (TR *R, Ref to);
V_FUNC int storeslot (TR *R, int ty, int reg, int slot);
V_FUNC int movereg (TR *R, int ty, int d, int s);
V_FUNC int ispow2f (lua_Number x);
V_FUNC int shiftk (TR *R, const char *op, int d, lua_Integer n);
V_FUNC int idivk (TR *R, int mod, int d, lua_Integer c);
V_FUNC uint32_t nodenc (const Table *t, const TValue *v);
V_FUNC const TValue *nodeof (const Table *t, const void *k, uint32_t *nc);
V_FUNC void bakenode (Item *t, int k, uint32_t nc);
V_FUNC uint64_t seenat (TR *R);
V_FUNC unsigned char *finish (TR *R);


/* test builds: what the compiler believes is checked when the code runs (vverify),
   its tables are looked at (vlint), checks fail on purpose (force), and there may be
   fewer registers; VDUMP prints them */
#if defined(TR_CHECK)
V_FUNC int force (TR *R);
V_FUNC int vunlucky (const VC *V, int frame, int pc, int head);
V_FUNC int vchancepeel (const VC *V, int pc);
V_FUNC void vchancetype (VC *V, int pc);
V_FUNC int vchancereal (VC *V, int pc);
V_FUNC void vmust (const VC *V, int ok, VR r, const char *what);
V_FUNC uint64_t vlintsum (const VC *V);
V_FUNC int vofslot (const VC *V, VR r, int s);
V_FUNC void vlintnames (const VC *V);
#define VCHECKSUM(x)	x
#else
#define force(R)	1
#define vunlucky(V,f,pc,head)	0
#define vchancepeel(V,pc)	0
#define vchancetype(V,pc)	((void)0)
#define vchancereal(V,pc)	1
#define vmust(V,ok,r,what)	((void)0)  /* the compiler stops unless 'ok': value 'r' 'what' */
#define VCHECKSUM(x)	((void)0)
#define vlintnames(V)	((void)0)
#endif
#if defined(LUAJ_T2CHECK)
V_FUNC int vckoff (void);
V_FUNC void vprogress (CallInfo *ci, TRGuard *g);
#define VPROGRESS(ci,g)	vprogress(ci, g)
V_FUNC VR vverify (VC *V, int op, int ty, int a, int b, int c, int k, int mem, VR r, int how);
V_FUNC int vverifycode (VC *V, VR r);
V_FUNC int vlint (VC *V);
V_FUNC int vlintregs (VC *V);
V_FUNC void vlintscratch (const VC *V, VR v, int scr);
V_FUNC void vlintnamed (const VC *V, VR v);
#define VCODEOF(V,r)	((V)->now = (r))
#define VERIFY(r,how)	vverify(V, op, ty, a, b, c, k, mem, r, how)
typedef struct VProof {  /* of a value, see 'vprove' */
  VR by, obj;          /* what says that it is safe, and that 'a' is an object; or 0 */
  VR guard, a;         /* the guard and 'a' that it was made with */
  int here;            /* the guard is one of 'vhere': it stands for all of its block */
  VR world, tags[VK_UPTAG - VK_TAGINT + 1];  /* the versions of memory then, ... */
  VR before[VK_UPTAG - VK_TAGINT + 1];  /* ... and where it stands, maybe before loops */
  VR fn;               /* what says which function this value is */
  unsigned nodes;      /* of a VO_LID: those of such a table */
  int early;           /* its type is not known yet */
} VProof;

V_FUNC void vmade (VC *V, VR r);
V_FUNC void vprovefn (VC *V, VR f, const Proto *p);
V_FUNC void vprove (VC *V, VR r, VR guard);
#define VERIFYROOM	(vckoff() ? 0 : 8)	/* slots above the frames for it */
#else
#define VPROGRESS(ci,g)	((void)0)
#define vlint(V)	1
#define vlintregs(V)	1
#define vlintscratch(V,v,scr)	((void)0)
#define vlintnamed(V,v)	((void)0)
#define VCODEOF(V,r)	((void)0)
#define vmade(V,r)	((void)0)
#define vprovefn(V,f,p)	((void)0)
#define vprove(V,r,guard)	((void)0)
#define VERIFY(r,how)	((void)(how), r)
#define VERIFYROOM	0
#endif
#if defined(VDUMP)
static void vdumpfacts (const TR *R);
static void vdump (VC *V);
static void vdumpitems (const VC *V);
#define VDUMPS(e)	(getenv("VDUMP") ? (e) : (void)0)
#else
#define VDUMPS(e)	((void)0)
#endif

#endif
