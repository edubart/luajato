/*
** $Id: ljit.c $
** Copy-and-patch JIT: knobs, code arena, compile driver (selection,
** two-pass layout, patching, pcmap), entry and exit protocol
** See Copyright Notice in lua.h
*/

#define _GNU_SOURCE

#define ljit_c
#define LUA_CORE

#include "lprefix.h"

#include "lua.h"

#include "ljit.h"

#if defined(LUA_USE_JIT)

#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "ldebug.h"
#include "ldo.h"
#include "lfunc.h"
#include "lgc.h"
#include "lobject.h"
#include "lopcodes.h"
#include "lopnames.h"
#include "lstate.h"
#include "lstring.h"
#include "ltable.h"
#include "lvm.h"

#include "ljit_emit.h"
#include "ljit_os.h"
#include "ljit_t2.h"
#define JIT_STENCIL_TABLES
#include "ljit_stencils.h"

_Static_assert(LUA_FLOORN2I == F2Ieq, "the JIT needs another LUA_FLOORN2I (build with JIT=0)");

/* trampoline into compiled code (backend) */
#if !defined(luaJ_enter_asm)
extern JIT_HIDDEN JIT_ENTERABI uintptr_t luaJ_enter_asm (lua_State *L,
                        CallInfo *ci, StkId base, const void *target);
#endif


/* the stencils were compiled for this very layout (ljit_emit.h) */
#define JIT_FPV(n,v)	JIT_FPV_##n = (v),
enum { JIT_FP_LIST(JIT_FPV) JIT_FPV_dummy_ };
#define JIT_FPCHK(n,e)  /* fails: stencils built for another layout */ \
  typedef char jit_fp_mismatch_##n[((long)(e) == (long)JIT_FPV_##n) ? 1 : -1];
JIT_FINGERPRINT(JIT_FPCHK)


/*
** {======================================================
** State and knobs
** =======================================================
*/

/* one arena per state, all of them near the executable */
#define ARENA_CODE	(js->maxcode)	/* code part */
#define ARENA_SIZE	((ARENA_CODE + ARENA_CODE / 3 + 0xffffff) & ~(size_t)0xffffff)
				/* and data part (RW); of 16 MB each, see 'mapnear' */
#define ARENA_OWN	(2 * ARENA_PAGE + ARENA_CODE / 16)	/* before it: pages with one piece
				   of code each, but for the first two */
#define ARENA_MANY	((size_t)12 << 20)	/* the code part when there are many */
#define MAXREACH	((size_t)JIT_ARCH_NEAR - ((size_t)16 << 20))
/* the largest LUAJ_MAXCODE: calls and jumps reach all of twice ARENA_SIZE */
#define MAXMAXCODE	(JIT_ARCH_CALLRANGE < ((int64_t)1 << 30) ? 32 : 512)
#define ARENA_SHIFT	((size_t)4 << 20)	/* see 'mapnear' */
#define ARENA_PAGE	jit_os_pagesize()
/* Allocation unit of both parts.  64 bytes (a cache line, and the
   fetch and decoded-instruction windows of current x86 cores): every
   compiled function's code, and its cold part, starts on a line boundary,
   so that a function's hot code keeps its alignment when unrelated code
   (other stencils, other functions) changes size.  Without it single
   programs moved by up to 8.5% between builds with identical hot code. */
#define CODE_ALIGN	64
#define alignup(n)	(((n) + CODE_ALIGN - 1) & ~(size_t)(CODE_ALIGN - 1))
#define pageup(n)	(((n) + ARENA_PAGE - 1) & ~(ARENA_PAGE - 1))
/* the start of the data part: a byte for each unit of the arena, 1 if used */
#define ARENA_MAP	(ARENA_SIZE / CODE_ALIGN)

/* Much code was made: the program may go on loading functions that run once, or has more of
   them than the caches hold.  Then new functions wait longer ('luaJ_initproto'), and one that
   gets hot by calls has to do so twice ('toorare') */
#define MUCHCODE(js)	((js)->made >= LUAJ_MUCHCODE && (js)->threshold > 1)
#define LATER(js)	(8 * (js)->threshold)	/* calls and turns more */
#define NRECENT	512

typedef struct JitState {
  JitHint hint;     /* first (ljit.h) */
  JitLibEntry libtab[JIT_LIBTAB + JIT_LIBPAD];  /* second: luaJ_libtab */
  int on;           /* 0: code cannot be made executable any more */
  int threshold, t2region, t2guard;  /* LUA_JIT_THRESHOLD */
  int stress;       /* LUA_JIT_STRESS=exit */
  int stats;        /* LUA_JIT_STATS */
  int left;         /* LUA_JIT_COUNT: what is left of it, or -1 */
  const char *dump; /* LUA_JIT_DUMP: directory for code dumps, or NULL */
  short st[NUM_OPCODES];  /* default stencil of each opcode, 'jit_st_<OPNAME>' */
  unsigned char *arena;  /* NULL until the first compilation */
  size_t maxcode;
  size_t used[3];   /* 'heapalloc': units of each part before the first free one */
  size_t fresh;     /* pages of ARENA_OWN from here on were never used: RW */
  unsigned nwant;   /* how often one was wanted */
  size_t given;     /* bytes of code since 'luaJ_makeroom' ran last */
  size_t made;      /* bytes of tier-1 code so far, less what is freed and had 'paid' */
  unsigned nrare;   /* how often a function got hot by calls since then */
  const Proto *recent[NRECENT];  /* the last ones, by their addresses */
  void *helpers[JIT_NHELPERS + 1];
  int own;          /* 'luaJ_own' was made */
  JitT2Stats t2;
} JitState;

/* compiled code of one Proto */
typedef struct JitProto {
  unsigned char *code;
  uint32_t codesize;
  uint32_t dataoff, datasize;   /* arena block */
  unsigned char *data;
  JitPcInfo *pi;                /* [sizecode] selected stencils */
  uint32_t *pcmap;              /* [sizecode] offsets into 'code' */
  uint32_t *saw;                /* [sizecode] types of results ('t1_saw') */
  uint32_t start;               /* a call from C: pc 0, or its probe */
  uint32_t *postmap;            /* [sizecode] of the CALLs' return points */
  void *t2;                     /* tier-2 regions (ljit_r_t2.c) or NULL */
  void *t2deps;                 /* tier-2 regions that inlined this Proto
                                   (ljit_v.c) or NULL */
  JitTpl *tpls;                 /* templates of its constructors */
} JitProto;

JitT2Stats *luaJ_t2_stats (JitState *js) { return &js->t2; }


static int envint (const char *name, int def) {
  const char *s = getenv(name);
  return (s != NULL && *s != '\0') ? atoi(s) : def;
}


#define jit_stname(i)	(jit_stencil_nblob + jit_stencil_noff[i])

/* the stencil of a name, by the generated hash table 'jit_byname' (numbers + 1;
   one that finds its place taken is in the next free one).  hash: by 'JIT_ADDHASH',
   another one for each stencil */
int luaJ_findstencil (const char *name, uint64_t hash) {
  int i;
  uint32_t h = (uint32_t)hash * 2654435761u >> (32 - JIT_NAMEBITS);
  (void)name;
  for (; (i = jit_byname[h]) != 0; h = (h + 1) & ((1u << JIT_NAMEBITS) - 1))
    if (jit_namehash[i - 1] == hash) {  /* (64 bits: no other name has them) */
      lua_assert(strcmp(jit_stname(i - 1), name) == 0);
      return i - 1;
    }
  return JIT_ST_NONE;
}


/* tier 2 compiles for a loop or a function, or for a failing guard, that ran
   this often (in tier-1 code) */
unsigned luaJ_threshold (lua_State *L, int guard) {
  JitState *js = G(L)->jit;
  return (unsigned)(guard ? js->t2guard : js->t2region);
}

/* a limit from the environment, or as it was given to the build */
static int limit (const char *name, int def, int min, int max) {
  int n = envint(name, def);
  return n < min ? min : n > max ? max : n;
}


void luaJ_initstate (lua_State *L) {
  global_State *g = G(L);
  JitState *js;
  int op;
  g->jit = NULL;
  if (envint("LUA_JIT", 1) == 0)
    return;
  js = (JitState *)calloc(1, sizeof(JitState));
  if (js == NULL)
    return;  /* JIT off */
  js->on = 1; js->hint.changes = 1; js->t2.nfree = 1;
  luaJ_libinit(js->libtab);
  js->threshold = limit("LUA_JIT_THRESHOLD", LUAJ_HOT1, LUAJ_MINHOT, INT_MAX);
  js->t2region = limit("LUA_JIT_THRESHOLD", LUAJ_HOT2, LUAJ_MINHOT, INT_MAX);
  js->t2guard = limit("LUA_JIT_THRESHOLD", LUAJ_HOTFAIL, LUAJ_MINHOT, INT_MAX);
  js->maxcode = (size_t)limit("LUA_JIT_MAXCODE", LUAJ_MAXCODE, 1, MAXMAXCODE) << 20;
  js->t2.max.region = limit("LUA_JIT_MAXREGION", LUAJ_MAXREGION, 0, 0xffff);
  js->t2.max.inl = limit("LUA_JIT_MAXINLINE", LUAJ_MAXINLINE, 0, 0xffff);
  js->t2.max.values = limit("LUA_JIT_MAXVALUES", LUAJ_MAXVALUES, 400, 32000);
  {
    const char *s = getenv("LUA_JIT_STRESS");
    js->stress = (s != NULL && strcmp(s, "exit") == 0);
  }
  js->t2.off = (envint("LUA_JIT_TIER", 2) < 2);
  js->stats = envint("LUA_JIT_STATS", 0);
  js->left = limit("LUA_JIT_COUNT", -1, -1, INT_MAX);
  js->dump = getenv("LUA_JIT_DUMP");
  if (js->dump != NULL && *js->dump == '\0') js->dump = NULL;
  for (op = 0; op < NUM_OPCODES; op++) {
    const char *s = opnames[op];
    uint64_t h = 0;
    while (*s != '\0') h = JIT_ADDHASH(h, *s++);
    js->st[op] = (short)luaJ_findstencil(opnames[op], h);
  }
  g->jit = js;
}


void luaJ_closestate (lua_State *L) {
  JitState *js = G(L)->jit;
  if (js == NULL) return;
#if defined(LUAJ_T2CHECK)
  luaJ_mayact("raises");
#endif
  if (js->stats) luaJ_t2_printstats(&js->t2);
#if defined(LUAJ_STATS)
  luaJ_costprint();
#endif
  if (js->arena != NULL) jit_os_unmap(js->arena, ARENA_SIZE);
  free(js->t2.mem);
  free(js->hint.lids);
  free(js);
  G(L)->jit = NULL;
}


/* what has the key 'at', an address in the JIT's state, in 't': a table, or NULL */
static Table *tableof (const void *at, Table *t) {
  TValue k, v;
  setpvalue(&k, (void *)(uintptr_t)at);
  return (t != NULL && luaH_get(t, &k, &v) == LUA_VTABLE) ? hvalue(&v) : NULL;
}

/* The JIT's own table in the registry, or NULL.  It is made with the first Proto, before
   any program runs: a new key in the registry could disturb one that traverses it */
Table *luaJ_own (lua_State *L) {
  return tableof(G(L)->jit, hvalue(&G(L)->l_registry));
}

static void newown (lua_State *L, void *ud) {
  JitState *js = (JitState *)ud;
  Table *reg = hvalue(&G(L)->l_registry);
  TValue k, v;
  sethvalue(L, &v, luaH_new(L));
  setpvalue(&k, js);
  luaH_set(L, reg, &k, &v);
  luaC_barrierback(L, obj2gco(reg), &v);
  js->own = 1;
}


void luaJ_initproto (lua_State *L, Proto *p) {
  JitState *js = G(L)->jit;
  if (js != NULL && !js->own) {
    lu_byte stop = G(L)->gcstopem;
    G(L)->gcstopem = 1;  /* (nothing refers to 'p' yet) */
    JIT_NEWKEYS(L, (void)luaD_rawrunprotected(L, newown, js))
    G(L)->gcstopem = stop;
  }
  p->jit = NULL;
  p->jit_entry = NULL;
  p->jithot = (js == NULL || !js->on) ? JIT_HOT_NEVER
            : (int)luaJ_moment((unsigned)(js->threshold + (MUCHCODE(js) ? LATER(js) : 0)), 0);
}

/* }====================================================== */


/*
** {======================================================
** Arena: one reservation, near the executable's text if calls have to
** reach the helpers from there, code part and data part.  W^X: the
** pages of a piece of code are RW until it is written, then RX.  In the first
** part, ARENA_OWN, each piece has pages of its own: that takes one system call,
** and if it fails no other code is lost.  But many pages with little code are
** slow to run, so the rest shares them.
** (With two mappings of the same memory nothing would change its
** protection, but it would be shared: after a 'fork' parent and child would
** write into each other's code.)
** =======================================================
*/

/* Not a multiple of 16 MB from the text: Intel's branch predictor knows a
   branch by the low 24 bits of its address, so jumps of compiled code and of
   the C functions it calls threw each other out (up to 20% of the time). */
static unsigned char *mapnear (JitState *js, uintptr_t reach) {
  uintptr_t a = ((uintptr_t)&luaV_execute & ~(((uintptr_t)2 << 20) - 1)) + ARENA_SHIFT;
  uintptr_t d;
  int above;
  if (JIT_ARCH_NEAR == 0)
    return (unsigned char *)jit_os_map(NULL, ARENA_SIZE);
  for (above = 0; above < 2; above++) {  /* (brk grows above) */
    for (d = ARENA_SIZE; d + ARENA_SIZE <= reach; d += ARENA_SIZE) {
      uintptr_t h = above ? a + d : a - d - ARENA_SIZE;
      void *p;
      if (!above && a < d + ARENA_SIZE) break;
      p = jit_os_map((void *)h, ARENA_SIZE);
      if (p != NULL) return (unsigned char *)p;
    }
  }
  return NULL;
}


/* a divisor m = (2^k - 1) | 1 and 2^64 / m, rounded up, or 0 when m is 1 (see
   'jit_hashmod') */
#define MODK(k)	{ (k) < 2 ? 0 : UINT64_MAX / (((uint64_t)1 << (k)) - ((k) > 1)) + 1,  \
	          (((uint64_t)1 << (k)) - 1) | 1 }
#define MODK4(k)	MODK(k), MODK(k + 1), MODK(k + 2), MODK(k + 3)
const uint64_t luaJ_modk[32][2] = { MODK4(0), MODK4(4), MODK4(8), MODK4(12),
  MODK4(16), MODK4(20), MODK4(24), MODK4(28) };


/* does a call from anywhere in the arena reach 'p'? */
static int reachable (JitState *js, const void *p) {
#if defined(LUAJ_T2CHECK)
  if (p == (const void *)luaJ_modk) return 0;  /* (its copy is tried, too) */
#endif
  int64_t d1 = (int64_t)((uintptr_t)p - (uintptr_t)js->arena);
  int64_t d2 = (int64_t)((uintptr_t)p - (uintptr_t)(js->arena + ARENA_SIZE));
  int64_t lim = JIT_ARCH_CALLRANGE - ((int64_t)1 << 20);
  return (d1 > -lim && d1 < lim && d2 > -lim && d2 < lim);
}


#define JIT_STR(x)	#x
#define JIT_SYM(prefix,n)	JIT_STR(prefix) n  /* (macOS: "_name") */
#define JIT_HADDR(n)  \
	extern char jit_hsym_##n[] __asm__(JIT_SYM(__USER_LABEL_PREFIX__, #n));
JIT_HELPER_LIST(JIT_HADDR)
#define JIT_HENTRY(n)	(void *)jit_hsym_##n,
static void *const jit_helper_addr[JIT_NHELPERS + 1] = {
  JIT_HELPER_LIST(JIT_HENTRY) NULL
};


static int arenainit (JitState *js) {
  size_t off;
  int i;
  js->arena = mapnear(js, 4 * ARENA_SIZE < MAXREACH ? 4 * ARENA_SIZE : MAXREACH);
  if (js->arena == NULL && JIT_ARCH_NEAR != 0) {
    if (ARENA_CODE > ARENA_MANY) ARENA_CODE = ARENA_MANY;
    js->arena = mapnear(js, MAXREACH);
  }
  if (js->arena == NULL)
    return 0;
  if (JIT_OS_COMMITS &&
      (!jit_os_protect(js->arena, 2 * ARENA_PAGE, JIT_OS_RW) ||
       !jit_os_protect(js->arena + ARENA_CODE, ARENA_MAP, JIT_OS_RW)))
    goto fail;
  js->fresh = 2 * ARENA_PAGE;
  /* first code page: rodata blob and veneers for far helpers */
  memcpy(js->arena, jit_rodata, sizeof(jit_rodata));
  off = (sizeof(jit_rodata) + 15) & ~(size_t)15;
  for (i = 0; i < JIT_NHELPERS; i++) {
    void *h = jit_helper_addr[i];
    if (reachable(js, h))
      js->helpers[i] = h;
    else {  /* e.g. a libc function: go through a veneer; or data: a copy */
      int data = (h == (void *)luaJ_modk);
      size_t n = data ? sizeof(luaJ_modk) : JIT_ARCH_VENEERSIZE;
      if (off + n > ARENA_PAGE) goto fail;
      if (data) memcpy(js->arena + off, h, n);
      else jit_arch_veneer(js->arena + off, h);
      js->helpers[i] = js->arena + off;
      off += (n + 15) & ~(size_t)15;
    }
  }
  if (jit_arch_flush(js->arena, off) &&
      jit_os_protect(js->arena, ARENA_PAGE, JIT_OS_RX))
    return 1;
 fail:
  jit_os_unmap(js->arena, ARENA_SIZE);
  js->arena = NULL;
  return 0;
}


/* 'p' has 'n' bytes from 'malloc', many pages, of which few are used: each costs
   only itself */
void luaJ_sparse (void *p, size_t n) {
  size_t page = jit_os_pagesize();
  char *from = (char *)p + (0 - (uintptr_t)p) % page;
  jit_os_nohuge(from, (n - (size_t)(from - (char *)p)) / page * page);
}


#define HEAPPART(off)	((off) < ARENA_OWN ? 0 : (off) < ARENA_CODE ? 1 : 2)

/* allocate 'size' bytes (rounded up to CODE_ALIGN) between two offsets in the
   arena: the first place that is large enough; returns its offset, or 0 when
   there is none */
static uint32_t heapalloc (JitState *js, size_t from, size_t to, size_t size) {
  unsigned char *map = js->arena + ARENA_CODE;
  size_t *used = &js->used[HEAPPART(from)];
  unsigned char *p = map + from / CODE_ALIGN, *end = map + to / CODE_ALIGN;
  size_t n = alignup(size) / CODE_ALIGN;
  int first = 1;
  if (p < map + *used) p = (map + *used < end) ? map + *used : end;
  while ((p = (unsigned char *)memchr(p, 0, (size_t)(end - p))) != NULL &&
         (size_t)(end - p) >= n) {
    unsigned char *q = (unsigned char *)memchr(p, 1, n);
    if (first) *used = (size_t)(p - map) + (q == NULL ? n : 0);
    first = 0;
    if (q == NULL) {
      memset(p, 1, n);
      return (uint32_t)((size_t)(p - map) * CODE_ALIGN);
    }
    p = q;
  }
  js->t2.full = (to != ARENA_OWN) ? js->t2.nfree : 0;  /* (code finds room after it) */
  return 0;
}


static void heapfree (JitState *js, uint32_t off, size_t size) {
  size_t *used = &js->used[HEAPPART(off)];
  if (*used > off / CODE_ALIGN) *used = off / CODE_ALIGN;
  memset(js->arena + ARENA_CODE + off / CODE_ALIGN, 0,
         alignup(size) / CODE_ALIGN);
}


static int setprot (JitState *js, uint32_t off, size_t size, int prot) {
  uintptr_t s = (uintptr_t)(js->arena + off) & ~(uintptr_t)(ARENA_PAGE - 1);
  uintptr_t e = (uintptr_t)(js->arena + off + size + ARENA_PAGE - 1) &
                ~(uintptr_t)(ARENA_PAGE - 1);
  return jit_os_protect((void *)s, e - s, prot);
}

/* Make pages with code that is in use writable.  First the second page, which has none, shows
   that the system still makes such pages executable again: a program can enter a sandbox
   that refuses it (PR_SET_MDWE, seccomp).  Then what is compiled stays in use, and
   nothing more is compiled */
static int opencode (JitState *js, uint32_t off, size_t size) {
  unsigned char *p = js->arena + ARENA_PAGE;
  if (!js->on || !jit_os_protect(p, ARENA_PAGE, JIT_OS_RW)) return 0;
  if (!jit_os_protect(p, ARENA_PAGE, JIT_OS_RX)) {
    js->on = 0;
    return 0;
  }
  return setprot(js, off, size, JIT_OS_RW);
}

/* }====================================================== */


/*
** {======================================================
** Compile driver
** =======================================================
*/

/* opcode classes the emitter special-cases */
#define isarith(op)	((op) >= OP_ADDI && (op) <= OP_SHR)  /* + MMBIN* */
#define ismmbin(op)	((op) >= OP_MMBIN && (op) <= OP_MMBINK)
#define iscmp(op)	((op) >= OP_EQ && (op) <= OP_TESTSET)  /* + JMP */
#define usesextra(i)	(GET_OPCODE(i) == OP_LOADKX || \
	GET_OPCODE(i) == OP_NEWTABLE || \
	(GET_OPCODE(i) == OP_SETLIST && GETARG_k(i)))

/* per-pc flags (JitPcInfo.flags) */
#define PF_CONSUMED	1	/* fused into pc-1: out-of-line standalone */
#define PF_DEAD		2	/* EXTRAARG: never entered */

/* (the first ones in ljitgen.lua) */
#define iscodehole(h)	((h) <= JIT_HOLE_POST)

/* items of the code stream */
enum { I_ENTRY, I_MAIN, I_POST, I_OOL, I_XSTUB, I_XCSTUB, I_SAW };

typedef struct Item {
  int st;      /* stencil */
  int pc;      /* instruction whose operands value the holes */
  int role;    /* I_* */
  uint32_t off, size;
  uint32_t coff;  /* offset of the stencil's cold part */
} Item;

typedef struct Comp {
  JitCtx J;
  JitState *js;
  Item *items;
  int nitems;
  int *first;    /* [n] item index of pcmap[pc] */
  int *postit;   /* [n] item index of POST of pc, or -1 */
  int *xstub;    /* [n] item index of exit stub before pc, or -1 */
  int *xcstub;   /* [n] item index of J_CONT exit stub before pc, or -1 */
  int *sawit;    /* [n] item index of t1_saw of pc, or -1 */
  int *probe;    /* [n] item index of the t2_probe of a back-edge pc, or
                    -1 (NULL: no tier-2 candidates) */
  size_t ksize;  /* bytes of the constant pool in the data block */
  size_t hotend, coldend;  /* ends of the hot and of the cold parts of the code */
} Comp;


/* does tier 1 note the types of what this instruction gives (R[A])?  The regions
   go by them ('vslotsaw') */
static int saws (Instruction i) {
  switch (GET_OPCODE(i)) {
    case OP_CALL: return GETARG_C(i) != 1;
    case OP_GETTABLE: case OP_GETI: case OP_GETFIELD: case OP_GETTABUP: return 1;
    default: return 0;
  }
}

/* the most items of a function with 'n' instructions: for each its stencil, POST, 't1_saw',
   probe and two stubs; the entry */
#define MAXITEMS(n)	(6 * (size_t)(n) + 1)

static int additem (Comp *C, int st, int pc, int role) {
  lua_assert((size_t)C->nitems < MAXITEMS(C->J.sizecode));
  C->items[C->nitems].st = st;
  C->items[C->nitems].pc = pc;
  C->items[C->nitems].role = role;
  return C->nitems++;
}


typedef int (*Selector) (JitCtx *J, int pc);

static Selector familyof (OpCode op) {
  switch (op) {
    case OP_CALL: case OP_TAILCALL: case OP_RETURN: case OP_RETURN0:
    case OP_RETURN1: case OP_VARARGPREP: case OP_VARARG: case OP_GETVARG:
      return luaJ_select_call;
    case OP_GETTABUP: case OP_GETTABLE: case OP_GETI: case OP_GETFIELD:
    case OP_SETTABUP: case OP_SETTABLE: case OP_SETI: case OP_SETFIELD:
    case OP_NEWTABLE: case OP_SELF: case OP_LEN: case OP_SETLIST:
      return luaJ_select_table;
    default:
      if (iscmp(op)) return luaJ_select_cmp;
      return NULL;  /* the others have no variants */
  }
}


/* where the instruction at 'pc' may jump to (a comparison: with the JMP after it), or -1 */
int luaJ_target (const Instruction *code, int pc) {
  Instruction i = code[pc];
  switch (GET_OPCODE(i)) {
    case OP_JMP: return pc + 1 + GETARG_sJ(i);
    case OP_FORPREP: return pc + 2 + GETARG_Bx(i);
    case OP_FORLOOP: case OP_TFORLOOP: return pc + 1 - GETARG_Bx(i);
    case OP_TFORPREP: return pc + 1 + GETARG_Bx(i);
    default: return iscmp(GET_OPCODE(i)) ? pc + 2 + GETARG_sJ(code[pc + 1]) : -1;
  }
}


/* selection order: family selector, 'jit_st_<OPNAME>', exit stub */
static int selectst (Comp *C, int pc) {
  OpCode op = GET_OPCODE(C->J.code[pc]);
  Selector sel = familyof(op);
  int st = JIT_ST_NONE;
  if (sel != NULL)
    st = sel(&C->J, pc);
  else if (op == OP_JMP)
    st = luaJ_target(C->J.code, pc) <= pc ? JIT_ST_JMP__back : JIT_ST_JMP;
  if (st == JIT_ST_NONE)
    st = C->js->st[op];
  if (st == JIT_ST_NONE)
    st = JIT_ST_exit;
  return st;
}


/* structural validation (invariant I20), also of code that never runs */
static int validate (const Proto *p) {
  int pc, n = p->sizecode;
  for (pc = 0; pc < n; pc++) {
    Instruction i = p->code[pc];
    OpCode op = GET_OPCODE(i);
    OpCode next = (pc + 1 < n) ? GET_OPCODE(p->code[pc + 1])
                                 : cast(OpCode, NUM_OPCODES);
    if ((int)op >= NUM_OPCODES) return 0;
    if ((op == OP_JMP || op == OP_FORPREP || op == OP_FORLOOP || op == OP_TFORLOOP) &&
        (unsigned)luaJ_target(p->code, pc) >= (unsigned)n) return 0;
    if (isarith(op) && !ismmbin(next)) return 0;
    if (iscmp(op) && next != OP_JMP) return 0;
    if (usesextra(i) && next != OP_EXTRAARG) return 0;
    if (op == OP_TFORPREP) {
      int t = luaJ_target(p->code, pc);
      if (t + 1 >= n || GET_OPCODE(p->code[t]) != OP_TFORCALL ||
          GET_OPCODE(p->code[t + 1]) != OP_TFORLOOP)
        return 0;
    }
  }
  return 1;
}


/* the pc that code hole 'h' of the instruction at 'pc' leads to (-1: none) */
int luaJ_t1target (const Proto *p, int pc, int h) {
  Instruction i = p->code[pc];
  switch (h) {
    case JIT_HOLE_CONT:
      return isarith(GET_OPCODE(i)) ? pc + 2 : pc + 1 + usesextra(i);
    case JIT_HOLE_SKIP: return pc + 2 + usesextra(i);
    case JIT_HOLE_TARGET: case JIT_HOLE_XT:  /* (arithmetic: MMBIN*, the slow path) */
      return isarith(GET_OPCODE(i)) ? pc + 1 : luaJ_target(p->code, pc);
    case JIT_HOLE_X0: return pc;
    case JIT_HOLE_X1: return pc + 1;
    case JIT_HOLE_X2: return pc + 2;
    default: return -1;
  }
}


/* the tier-2 candidate whose back-edge goes through TARGET of item 'it'
   (a compare's: through its JMP), or -1 */
static int probeof (Comp *C, const Item *it) {
  int pc = it->pc;
  if (C->probe == NULL || it->st == JIT_ST_t2_probe) return -1;
  if (it->role == I_OOL) pc--;
  else if (it->role != I_MAIN || iscmp(GET_OPCODE(C->J.code[pc]))) return -1;
  return (C->probe[pc] >= 0 && pc < C->J.sizecode - 1) ? pc : -1;
}


/* is 'it' what goes to the code of the function, which may be a tier-2
   candidate as a whole: the prologue, or OP_VARARGPREP? */
static int isprologue (Comp *C, const Item *it) {
  return isvararg(C->J.p) ? it->role == I_MAIN && it->pc == 0
                          : it->role == I_ENTRY;
}


/* the exit to the interpreter before 'pc' (to the driver: 'exit__cont'), made if there is none */
static int exitof (Comp *C, int cont, int pc) {
  int *it = &(cont ? C->xcstub : C->xstub)[pc];
  if (*it < 0) *it = additem(C, cont ? JIT_ST_exit__cont : JIT_ST_exit, pc,
                             cont ? I_XCSTUB : I_XSTUB);
  return *it;
}


/* the item that code hole 'h' of item 'it' leads to */
static int leadsto (Comp *C, const Item *it, int h) {
  const Proto *p = C->J.p;
  int pc = it->pc, n = p->sizecode, t;
  if (h == JIT_HOLE_CONT && isprologue(C, it) && C->probe != NULL &&
      C->probe[n - 1] >= 0) return C->probe[n - 1];
  if (it->role == I_ENTRY) return C->first[0];  /* prologue: falls into pc 0 */
  if (it->st == JIT_ST_t2_probe && pc == n - 1) return C->first[isvararg(p) != 0];
  if (it->role == I_XCSTUB) return C->first[pc];  /* exit__cont with hooks: the code of pc */
  if (it->role == I_MAIN && h == JIT_HOLE_TARGET &&
      iscmp(GET_OPCODE(p->code[pc])) && luaJ_target(p->code, pc) <= pc)
    return C->first[pc + 1];  /* a backward jump: its own stencil polls the trap */
  if (h == JIT_HOLE_TARGET && (t = probeof(C, it)) >= 0) return C->probe[t];
  if (h == JIT_HOLE_CONT && (it->role == I_MAIN || it->role == I_POST) &&
      C->sawit[pc] >= 0) return C->sawit[pc];
  if (h == JIT_HOLE_POST) return C->postit[pc] >= 0 ? C->postit[pc] : exitof(C, 0, pc);
  t = luaJ_t1target(p, pc, h);
  if (t < 0 || t >= n)  /* no target, or never executed (e.g. after the last RETURN) */
    return exitof(C, 0, pc);
  if (h == JIT_HOLE_X0 || h == JIT_HOLE_X1 || h == JIT_HOLE_X2 || h == JIT_HOLE_XT)
    return exitof(C, 0, t);
  return C->js->stress ? exitof(C, 1, t) : C->first[t];  /* (stress: return to the driver) */
}


/* make the exits that some item leads to */
static void needexits (Comp *C) {
  int it, r, n = C->nitems;  /* (exits need no others) */
  for (it = 0; it < n; it++) {
    const JitStencil *s = &jit_stencils[C->items[it].st];
    for (r = 0; r < s->nrel; r++) {
      const JitReloc *R = &jit_strel(s)[r];
      if (R->target != JIT_T_HOLE || !iscodehole(R->id)) break;
      (void)leadsto(C, &C->items[it], R->id);
    }
  }
}


static TValue *kslot (JitProto *jp, const Proto *p, int idx) {
  if (idx < 0 || idx >= p->sizek) idx = p->sizek;  /* dummy */
  return (TValue *)jp->data + idx;
}

static int64_t khash (const Proto *p, int idx) {
  if (idx < p->sizek && ttisshrstring(&p->k[idx]))
    return (int32_t)tsvalue(&p->k[idx])->hash;
  return 0;
}


/* value of value/data hole 'h' for the instruction at 'pc' */
static inline uint64_t valuehole (Comp *C, JitProto *jp, int pc, int h) {
  const Proto *p = C->J.p;
  Instruction i = p->code[pc];
  int n = p->sizecode;
  int ivabc = (getOpMode(GET_OPCODE(i)) == ivABC);
  int b = ivabc ? getarg(i, POS_vB, SIZE_vB) : getarg(i, POS_B, SIZE_B);
  int c = ivabc ? getarg(i, POS_vC, SIZE_vC) : getarg(i, POS_C, SIZE_C);
  int bx = getarg(i, POS_Bx, SIZE_Bx);
  int ax = (pc + 1 < n) ? getarg(p->code[pc + 1], POS_Ax, SIZE_Ax) : 0;
  switch (h) {
    case JIT_HOLE_RA: return (uint64_t)GETARG_A(i) * sizeof(StackValue);
    case JIT_HOLE_RB: return (uint64_t)b * sizeof(StackValue);
    case JIT_HOLE_RC: return (uint64_t)c * sizeof(StackValue);
    case JIT_HOLE_A: return (uint64_t)GETARG_A(i);
    case JIT_HOLE_B: return (uint64_t)b;
    case JIT_HOLE_C: return (uint64_t)c;
    case JIT_HOLE_BX: return (uint64_t)bx;
    case JIT_HOLE_AX: return (uint64_t)ax;
    case JIT_HOLE_K: return (uint64_t)getarg(i, POS_k, 1);
    case JIT_HOLE_CALLST: return (uint64_t)c;
    case JIT_HOLE_NPARAMS: return (uint64_t)p->numparams * sizeof(StackValue);
    case JIT_HOLE_FSIZE: return (uint64_t)p->maxstacksize * sizeof(StackValue);
    case JIT_HOLE_UVB:
      return (uint64_t)(offsetof(LClosure, upvals) + (size_t)b * sizeof(UpVal *));
    case JIT_HOLE_SB: return (uint64_t)(int64_t)sC2int(getarg(i, POS_B, SIZE_B));
    case JIT_HOLE_SC: return (uint64_t)(int64_t)sC2int(getarg(i, POS_C, SIZE_C));
    case JIT_HOLE_SBX: return (uint64_t)(int64_t)(bx - OFFSET_sBx);
    case JIT_HOLE_KB_HASH: return (uint64_t)khash(p, b);
    case JIT_HOLE_KC_HASH: return (uint64_t)khash(p, c);
    case JIT_HOLE_PC0: return (uint64_t)(uintptr_t)(p->code + pc);
    case JIT_HOLE_PC1: return (uint64_t)(uintptr_t)(p->code + pc + 1 +
                                                       usesextra(i));
    case JIT_HOLE_KB: return (uint64_t)(uintptr_t)kslot(jp, p, b);
    case JIT_HOLE_KC: return (uint64_t)(uintptr_t)kslot(jp, p, c);
    case JIT_HOLE_KBX: return (uint64_t)(uintptr_t)kslot(jp, p, bx);
    case JIT_HOLE_KAX: return (uint64_t)(uintptr_t)kslot(jp, p, ax);
    case JIT_HOLE_T2REF:
      return (uint64_t)(uintptr_t)luaJ_t2_ref(C->J.t2, pc);
    case JIT_HOLE_TPL:
      if (saws(i)) return (uint64_t)(uintptr_t)(jp->saw + pc);  /* ('t1_saw') */
      return (uint64_t)(uintptr_t)C->J.pcinfo[pc].tpl;
    case JIT_HOLE_NCACHE:
      return (uint64_t)(uintptr_t)(jp->data + C->ksize) +
             (uint64_t)pc * JIT_NCACHE_N * sizeof(uint32_t);
    default: lua_assert(0); return 0;
  }
}


/* the stencil of item 'it' ends in a jump to the next item? */
static int strippable (Comp *C, int it) {
  const JitStencil *s = &jit_stencils[C->items[it].st];
  return s->tail_hole >= 0 && it + 1 < C->nitems &&
         probeof(C, &C->items[it]) < 0 &&  /* (its TARGET jumps are patched later: keep them all) */
         leadsto(C, &C->items[it], s->tail_hole) == it + 1;
}


/* patch relocation 'R' of stencil 's', whose main part was copied at
   'code' and whose cold part (if any) at 'cold' + s->size (image-based
   offsets); 'hv' is the value of its hole (when R is a hole reference) */
static inline __attribute__((always_inline))
int patchreloc (const JitState *js, const JitStencil *s, unsigned char *code,
                unsigned char *cold, const JitReloc *R, uint64_t hv) {
  unsigned char *P = (R->offset < s->size ? code : cold) + R->offset;
  uint64_t v;
  switch (R->target) {
    case JIT_T_LOCAL:
      v = (uint64_t)(uintptr_t)(((uint32_t)R->addend < s->size ? code : cold)
                                + R->addend);
      return jit_arch_patch(P, R->kind, v + (uint64_t)(int64_t)R->id);
    case JIT_T_HOLE: v = hv; break;
    case JIT_T_HELPER:  /* where a call goes (maybe a veneer), or the address */
      v = (uint64_t)(uintptr_t)(JIT_ARCH_ISCALL(R->kind) ? js->helpers[R->id]
                                                         : jit_helper_addr[R->id]);
      break;
    case JIT_T_SELF: v = (uint64_t)(uintptr_t)code; break;
    case JIT_T_RODATA: v = (uint64_t)(uintptr_t)js->arena; break;
    default: return 0;
  }
  v += (uint64_t)(int64_t)R->addend;
  return jit_arch_patch(P, R->kind, v);
}

int luaJ_patchreloc (lua_State *L, const JitStencil *s, unsigned char *code,
                     unsigned char *cold, const JitReloc *R, uint64_t hv) {
  return patchreloc(G(L)->jit, s, code, cold, R, hv);
}


static int patchitem (Comp *C, JitProto *jp, int it) {
  Item *item = &C->items[it];
  const JitStencil *s = &jit_stencils[item->st];
  unsigned char *code = jp->code + item->off;
  unsigned char *cold = jp->code + item->coff - s->size;  /* image-based */
  uint64_t v = 0;
  int r, h = -1;  /* 'v': of hole 'h' */
  memcpy(code, jit_stcode(s), item->size);
  if (s->csize) memcpy(cold + s->size, jit_stcode(s) + s->size, s->csize);
  for (r = 0; r < s->nrel; r++) {
    const JitReloc *R = &jit_strel(s)[r];
    if (R->offset >= item->size && R->offset < s->size)
      continue;  /* in the stripped tail jump */
    if (R->target == JIT_T_HOLE && R->id != h) {
      h = R->id;
      if (iscodehole(h)) {
        int ti = leadsto(C, item, h);
        lua_assert(ti >= 0 && ti < C->nitems);
        v = (uint64_t)(uintptr_t)(jp->code + C->items[ti].off);
      }
      else
        v = valuehole(C, jp, item->pc, h);
    }
    if (!patchreloc(C->js, s, code, cold, R, v))
      return 0;
  }
  return 1;
}


/*
** LUA_JIT_DUMP=dir: write the code of each compiled prototype to
** 'dir/<pid>-<n>.bin' and its item list (offset, size, pc, stencil) to
** 'dir/<pid>-<n>.txt' (look: objdump -D -b binary -mi386:x86-64 <n>.bin),
** with the addresses testes-jit/dumpcheck.lua needs to check every
** branch: code, data block, arena (rodata and veneer page), helpers.
** 'n' counts across all states of the process.
*/
static unsigned long ljit_dumpseq = 0;

static void dumpcode (Comp *C, JitProto *jp, size_t codesize) {
  JitState *js = C->js;
  const Proto *p = C->J.p;
  char name[512];
  FILE *f;
  int it;
  unsigned long seq = ljit_dumpseq++;
  snprintf(name, sizeof(name), "%s/%ld-%lu.bin", js->dump, (long)getpid(), seq);
  if ((f = fopen(name, "wb")) == NULL) return;
  fwrite(jp->code, 1, codesize, f);
  fclose(f);
  snprintf(name, sizeof(name), "%s/%ld-%lu.txt", js->dump, (long)getpid(), seq);
  if ((f = fopen(name, "w")) == NULL) return;
  fprintf(f, "%s:%d code %p size %lu data %p size %lu arena %p page %lu\n",
          p->source ? getstr(p->source) : "?", p->linedefined,
          (void *)jp->code, (unsigned long)codesize, (void *)jp->data,
          (unsigned long)jp->datasize, (void *)js->arena,
          (unsigned long)ARENA_PAGE);
  for (it = 0; it < JIT_NHELPERS; it++)
    fprintf(f, "helper %p %p\n", js->helpers[it], jit_helper_addr[it]);
  for (it = 0; it < C->nitems; it++) {
    const Item *item = &C->items[it];
    const JitStencil *s = &jit_stencils[item->st];
    fprintf(f, "%6x %4u cold %6x %4u  pc %3d %-8s %s\n", item->off,
            item->size, item->coff, s->csize, item->pc,
            opnames[GET_OPCODE(p->code[item->pc])],
            jit_stname(item->st));
  }
  for (it = 0; it < p->sizecode; it++)
    fprintf(f, "pcmap %d %x\n", it, (unsigned)jp->pcmap[it]);
  fclose(f);
}


/*
** Tier-2 probes: the back-edge of each region candidate keeps its tier-1
** stencil, but its TARGET holes (a compare: those of its JMP) resolve to
** an out-of-line t2_probe item of the candidate's last pc (whose own
** TARGET is the loop head), which enters (or compiles) the region.  Only
** one that comes there often is worth new code: then luaJ_t2_relink
** patches those holes to it (or, without a region, to the loop head).
*/
static int t2probes (Comp *C) {
  JitT2Proto *tp = (JitT2Proto *)C->J.t2;
  int n = C->J.sizecode, i, pc;
  C->probe = (int *)malloc(sizeof(int) * (size_t)n);
  if (C->probe == NULL) return 0;
  for (pc = 0; pc < n; pc++) C->probe[pc] = -1;
  for (i = 0; i < tp->n; i++) {
    int e = tp->r[i].end;
    if (C->first[e] < 0 || C->J.pcinfo[e].st == JIT_ST_exit) continue;
    C->probe[e] = additem(C, JIT_ST_t2_probe, e, I_OOL);
  }
  return 1;
}

/* (after pass 2) where the probed items are, for luaJ_t2_unprobe */
static void t2probed (Comp *C, JitProto *jp) {
  int it;
  for (it = 0; it < C->nitems; it++) {
    const Item *item = &C->items[it];
    int pc;
    JitT2Probe *pr;
    if (!isprologue(C, item)) pc = probeof(C, item);
    else pc = C->probe[C->J.sizecode - 1] >= 0 ? C->J.sizecode - 1 : -1;
    if (pc < 0) continue;
    pr = &luaJ_t2_ref(C->J.t2, pc)->probe;
    pr->to = jp->code + C->items[leadsto(C, &C->items[C->probe[pc]], JIT_HOLE_TARGET)].off;
    pr->at = jp->code + C->items[C->probe[pc]].off;
    pr->code = jp->code + item->off;
    pr->cold = jp->code + item->coff - jit_stencils[item->st].size;
    pr->size = item->size;
    pr->st = item->st;
    pr->hole = isprologue(C, item) ? JIT_HOLE_CONT : JIT_HOLE_TARGET;
  }
}


/* did the code of a function run so often that making it paid? */
static int paid (const JitState *js, const JitT2Proto *tp) {
  int i;
  for (i = 0; tp != NULL && i < tp->n; i++) {
    const JitT2Ref *r = &tp->r[i];
    if (r->state != T2S_NEW || r->waited ||
        r->nhot + (unsigned)(LUAJ_PAYS * js->threshold) <= (unsigned)js->t2region) return 1;
  }
  return 0;
}

static void freejp (JitState *js, JitProto *jp) {
  if (jp->codesize && paid(js, (const JitT2Proto *)jp->t2))
    js->made -= jp->codesize < js->made ? jp->codesize : js->made;
  if (jp->codesize) luaJ_codefree(js, jp->code, jp->codesize);
  if (jp->datasize) heapfree(js, jp->dataoff, jp->datasize);
  luaJ_t2_free(js, jp->t2);
  while (jp->tpls != NULL) {
    JitTpl *next = jp->tpls->next;
    free(jp->tpls);
    jp->tpls = next;
  }
  free(jp->pi);
  free(jp->pcmap);
  free(jp->postmap);
  free(jp);
}


/* the types that tier 1 saw the instruction at 'pc' give, as 't1_saw' notes them; 0:
   it notes none, or did not run it */
uint32_t luaJ_t1saw (const Proto *p, int pc) {
  return p->jit != NULL ? p->jit->saw[pc] : 0;
}

/* the places that tier 1 keeps for the instruction at 'pc' (see 'makedata') */
#define cachesof(p,pc)	((p)->jit->saw + ((pc) - (p)->sizecode) * JIT_NCACHE_N)

/* did tier 1 find the field or method of the instruction at 'pc' at more than one place?
   (Its second cache is used then: T_CACHE3, of a store T_CACHE1) */
int luaJ_t1moved (const Proto *p, int pc) {
  OpCode op = GET_OPCODE(p->code[pc]);
  if (p->jit == NULL || (op != OP_SETFIELD && op != OP_GETFIELD && op != OP_SELF)) return 0;
  return cachesof(p, pc)[op == OP_SETFIELD ? 1 : 3] != JIT_NONODE;
}

/* the class that the method of the SELF at 'pc' is in changed: no place counts any more */
void luaJ_t1forget (const Proto *p, int pc) {
  int k;
  for (k = 0; p->jit != NULL && k < JIT_NCACHE_N; k++) cachesof(p, pc)[k] = JIT_NONODE;
}

/* the template of each instruction, and what the code of tier 2 needs */
static void selectall (Comp *C) {
  Proto *p = C->J.p;
  int pc, n = p->sizecode, *from = C->first + 5 * n;  /* (J.from) */
  for (pc = 0; pc < n; pc++) from[pc] = n;
  for (pc = 0; pc < n; pc++) {
    int t = luaJ_t1target(p, pc, JIT_HOLE_TARGET);
    C->J.pcinfo[pc].post = JIT_ST_NONE;
    if (t >= 0 && (t <= pc || from[t] > pc)) from[t] = (t > pc) ? pc : -1;
    if (usesextra(p->code[pc])) C->J.pcinfo[pc + 1].flags |= PF_DEAD;
  }
  for (pc = 0; pc < n; pc++) {
    OpCode op = GET_OPCODE(p->code[pc]);
    if (C->J.pcinfo[pc].flags & PF_DEAD) continue;
    C->J.pcinfo[pc].st = (short)selectst(C, pc);
    if ((isarith(op) || iscmp(op)) && C->J.pcinfo[pc].st != JIT_ST_exit)
      C->J.pcinfo[pc + 1].flags |= PF_CONSUMED;  /* MMBIN*, JMP */
  }
}

/* the items in their order: the entry, the instructions, those that others consume, stubs */
static int layout (Comp *C) {
  const Proto *p = C->J.p;
  int pc, it, n = p->sizecode;
  additem(C, JIT_ST_entry, 0, I_ENTRY);
  for (pc = 0; pc < n; pc++) {
    JitPcInfo *pi = &C->J.pcinfo[pc];
    if (pi->flags & (PF_DEAD | PF_CONSUMED)) continue;
    C->first[pc] = it = additem(C, pi->st, pc, I_MAIN);
    if (pi->st == JIT_ST_exit) C->xstub[pc] = it;
    if (pi->post != JIT_ST_NONE) C->postit[pc] = additem(C, pi->post, pc, I_POST);
    if (saws(p->code[pc])) C->sawit[pc] = additem(C, JIT_ST_t1_saw, pc, I_SAW);
  }
  for (pc = 0; pc < n; pc++) {
    JitPcInfo *pi = &C->J.pcinfo[pc];
    if (!(pi->flags & PF_CONSUMED)) continue;
    C->first[pc] = it = additem(C, pi->st, pc, I_OOL);
    if (pi->st == JIT_ST_exit) C->xstub[pc] = it;
  }
  if (C->J.t2 != NULL && !t2probes(C)) return 0;
  needexits(C);
  for (pc = 0; pc < n; pc++) {  /* EXTRAARG: re-enter at its owner */
    if (C->J.pcinfo[pc].flags & PF_DEAD) C->first[pc] = C->first[pc - 1];
    lua_assert(C->first[pc] >= 0);
  }
  return 1;
}

/* the place of each item: the hot parts, then the cold ones on their own line */
static void placeall (Comp *C) {
  size_t size = 0;
  int it;
  for (it = 0; it < C->nitems; it++) {
    const JitStencil *s = &jit_stencils[C->items[it].st];
    C->items[it].off = (uint32_t)size;
    C->items[it].size = s->size - (strippable(C, it) ? JIT_ARCH_JUMPSIZE : 0u);
    size += C->items[it].size;
  }
  C->hotend = size;
  size = alignup(size);
  for (it = 0; it < C->nitems; it++) {
    C->items[it].coff = (uint32_t)size;
    size += jit_stencils[C->items[it].st].csize;
  }
  C->coldend = size;
}

/* the data block: the constants (and a nil), the places in the caches, and what 't1_saw' notes */
static int makedata (Comp *C, JitProto *jp) {
  JitState *js = C->js;
  const Proto *p = C->J.p;
  size_t n = (size_t)p->sizecode, ksize = ((size_t)p->sizek + 1) * sizeof(TValue);
  size_t size = alignup(ksize + n * (JIT_NCACHE_N + 1) * sizeof(uint32_t)), k;
  uint32_t *nc;
  if (size > UINT32_MAX / 2) return 0;
  jp->dataoff = heapalloc(js, ARENA_CODE + ARENA_MAP, ARENA_SIZE, size);
  if (jp->dataoff == 0) return 0;
  jp->datasize = (uint32_t)size;
  if (JIT_OS_COMMITS && !setprot(js, jp->dataoff, size, JIT_OS_RW)) return 0;
  jp->data = js->arena + jp->dataoff;
  if (p->sizek > 0)  /* p->k may be NULL */
    memcpy(jp->data, p->k, (size_t)p->sizek * sizeof(TValue));
  setnilvalue((TValue *)jp->data + p->sizek);
  C->ksize = ksize;
  nc = (uint32_t *)(void *)(jp->data + ksize);
  for (k = 0; k < n * JIT_NCACHE_N; k++) nc[k] = JIT_NONODE;
  jp->saw = nc + n * JIT_NCACHE_N;
  memset(jp->saw, 0, n * sizeof(uint32_t));
  return 1;
}

/* copy and patch */
static int makecode (Comp *C, JitProto *jp) {
  size_t size = alignup(C->coldend);
  int it, ok = 1;
  jp->code = luaJ_codealloc(C->J.L, size, 1);
  if (jp->code == NULL) return 0;
  jp->codesize = (uint32_t)size;
  for (it = 0; it < C->nitems && ok; it++)
    ok = patchitem(C, jp, it);
  /* fill the gap before the cold parts and the tail */
  memset(jp->code + C->hotend, JIT_ARCH_PAD, C->items[0].coff - C->hotend);
  memset(jp->code + C->coldend, JIT_ARCH_PAD, size - C->coldend);
  return luaJ_codeseal(C->js, jp->code, size) && ok;
}

/* where the code of each instruction is, where calls return to, and where the function starts */
static void makemaps (Comp *C, JitProto *jp) {
  int pc, it, n = C->J.sizecode;
  for (pc = 0; pc < n; pc++) {
    jp->pcmap[pc] = C->items[C->first[pc]].off;
    if (C->postit[pc] >= 0) jp->postmap[pc] = C->items[C->postit[pc]].off;
  }
  jp->start = jp->pcmap[0];
  if (C->probe == NULL) return;
  t2probed(C, jp);
  it = C->probe[n - 1];
  if (it >= 0 && !isvararg(C->J.p)) jp->start = C->items[it].off;
}

static int compile (lua_State *L, JitState *js, Proto *p) {
  size_t n = (size_t)p->sizecode, k;
  int ok = 0;
  JitProto *jp;
  Comp C;
  if (p->sizecode <= 0 || !validate(p))
    return 0;
  memset(&C, 0, sizeof(C));
  C.js = C.J.js = js;
  C.J.L = L; C.J.p = p; C.J.code = p->code; C.J.sizecode = p->sizecode;
  C.items = (Item *)malloc(MAXITEMS(n) * sizeof(Item));
  C.first = (int *)malloc(6 * n * sizeof(int));
  jp = (JitProto *)calloc(1, sizeof(JitProto));
  if (!C.items || !C.first || !jp) goto done;
  jp->pi = (JitPcInfo *)calloc(n, sizeof(JitPcInfo));
  jp->pcmap = (uint32_t *)malloc(n * sizeof(uint32_t));
  jp->postmap = (uint32_t *)calloc(n, sizeof(uint32_t));
  if (!jp->pi || !jp->pcmap || !jp->postmap) goto done;
  C.J.pcinfo = jp->pi;
  C.postit = C.first + n; C.xstub = C.first + 2 * n; C.xcstub = C.first + 3 * n;
  C.sawit = C.first + 4 * n; C.J.from = C.first + 5 * n;
  for (k = 0; k < 5 * n; k++) C.first[k] = -1;
  selectall(&C);
  jp->tpls = C.J.tpls;
  jp->t2 = C.J.t2 = luaJ_t2_select(&C.J);  /* tier-2 back-edges */
  if (!layout(&C)) goto done;
  placeall(&C);
  if (C.coldend > UINT32_MAX / 2 || !makedata(&C, jp) || !makecode(&C, jp)) goto done;
  makemaps(&C, jp);
  if (js->dump) dumpcode(&C, jp, C.coldend);
  p->jit = jp;
  p->jit_entry = jp->code + C.items[0].off;
  jp = NULL;
  ok = 1;
 done:
  if (jp != NULL) freejp(js, jp);
  free(C.items);
  free(C.first);
  free(C.probe);
  return ok;
}


/* Is the innermost loop around 'pc', or 'p' if there is none, longer than LUAJ_MAXBODY, and
   has each turn or call to run more than an eighth of that?  Counted are the instructions that
   no jump within it passes over, up to the first way out.  Or has it a way out for every four
   instructions of LUAJ_MAXBODY, each after a test that none of the others passes over?  Then
   many are tried each time (in a tree of tests only few) */
static int longbody (const Proto *p, int pc) {
  int n = p->sizecode - 1, end = pc, from, far, t = -1, run = 0, out = 0, left = 0;
  if (n < LUAJ_MAXBODY) return 0;
  while (end < n && ((t = luaJ_target(p->code, end)) < 0 || t > pc)) end++;
  from = far = end < n ? t : 0;
  for (pc = from; pc < end; pc++) {
    OpCode op = GET_OPCODE(p->code[pc]);
    t = luaJ_target(p->code, pc);
    run += (!left && pc >= far);
    if ((op >= OP_RETURN && op <= OP_RETURN1) || t > end || (t >= 0 && t < from)) {
      left = 1;
      if (GET_OPCODE(p->code[pc + 1]) == OP_JMP) pc++;  /* (over an 'else', never run) */
      out += (pc + 1 >= far);
    }
    else if (t > far) far = t;
  }
  return end - from > LUAJ_MAXBODY && (run > LUAJ_MAXBODY / 8 || out > LUAJ_MAXBODY / 4);
}


/*
** Compile 'p', which got hot at 'pc', if it is not compiled yet.  Never throws,
** never runs the GC, never allocates through lua_Alloc.  On failure the prototype
** is never tried again, unless there was only no room for it or for an arena, or
** what got hot is too long: a small loop in it may be next.
*/
static int compileproto (lua_State *L, Proto *p, ptrdiff_t pc) {
  JitState *js = G(L)->jit;
  if (p->jit != NULL) return 1;
  if (js == NULL || !js->on) { p->jithot = JIT_HOT_NEVER; return 0; }
  js->t2.full = 0;
  if (js->threshold > 1 && longbody(p, cast_int(pc))) {
    p->jithot = 16381 - 1;  /* (a prime number: or it could be the same place each time) */
    return 0;
  }
  if (js->arena == NULL) {
    unsigned n = ++js->nwant;  /* (looking for room 128 times takes long) */
    if (((n & (n - 1)) != 0 && n % 64 != 0) || !costof(1, arenainit(js))) {
      p->jithot = JIT_HOT_ROOM;  /* (another state may have ended) */
      return 0;
    }
  }
  if (!luaJ_counted(L, 1, p, 0, "function") ||
      !costof(1, compile(L, js, p))) {  /* (other code may be freed) */
    p->jithot = js->t2.full ? JIT_HOT_ROOM : JIT_HOT_NEVER;
    return 0;
  }
  costadd(1, p->jit->codesize);
  p->jithot = 0;
  return 1;
}


/* What was compiled last found no room.  The collector does not know how much code the
   functions have that nobody uses any more: a full collection (as in an emergency, so
   no finalizer runs), if a quarter of the room was given out since the last one.  All
   values have to be in the slots of L->ci.  0: it makes no sense to try again */
int luaJ_makeroom (lua_State *L) {
  JitState *js = G(L)->jit;
  ptrdiff_t top = savestack(L, L->top.p);
  if (js == NULL || !js->t2.full || js->given < ARENA_CODE / 4 || G(L)->gcstp) return 0;
  js->given = 0;
  if (L->top.p < L->ci->top.p) L->top.p = L->ci->top.p;
  luaC_fullgc(L, 1);
  L->top.p = restorestack(L, top);
  return 1;
}

static int compilehot (lua_State *L, CallInfo *ci, Proto *p) {
  ptrdiff_t pc = ci->u.l.savedpc - p->code;
  return compileproto(L, p, pc) || (luaJ_makeroom(L) && compileproto(L, p, pc));
}


/* One closure of each Proto that a call in a region found (up to NFNS): its upvalues
   show what those of others will be.  They are in a table with weak values, which
   'luaJ_own' has, as it has the function of 'luaJ_t2_hold' */
#define NFNS	64
#define HELD(js)	(&(js)->t2)

/* the function at L->top gets a Proto that only returns */
static Proto *newreturn (lua_State *L) {
  LClosure *cl = luaF_newLclosure(L, 0);
  Proto *p;
  setclLvalue2s(L, L->top.p, cl);
  L->top.p++;
  p = cl->p = luaF_newproto(L);
  luaC_objbarrier(L, cl, p);
  p->maxstacksize = 2;
  p->code = luaM_newvector(L, 1, Instruction);
  p->sizecode = 1;
  p->code[0] = CREATE_ABCk(OP_RETURN0, 0, 1, 0, 0);
  return p;
}

/* A function whose Proto has room for TR_MAXFN others inside of it: a Proto must not be the
   value of a table, where a program could find it */
static void newholder (lua_State *L, Table *own) {
  Proto *p = newreturn(L), *none = newreturn(L);
  TValue k;
  int i;
  p->p = luaM_newvector(L, TR_MAXFN, Proto *);
  for (i = 0; i < TR_MAXFN; i++) p->p[i] = none;
  p->sizep = TR_MAXFN;
  luaC_objbarrier(L, p, none);
  setpvalue(&k, HELD(G(L)->jit));
  L->top.p--;
  luaH_set(L, own, &k, s2v(L->top.p - 1));
  luaC_barrierback(L, obj2gco(own), s2v(L->top.p - 1));
}

static void newfns (lua_State *L, void *ud) {
  JitState *js = (JitState *)ud;
  Table *own = luaJ_own(L), *mt, *t;
  TValue k, v;
  newholder(L, own);
  t = luaH_new(L);
  sethvalue2s(L, L->top.p - 1, t);
  luaH_resize(L, t, NFNS, 0);
  t->metatable = mt = luaH_new(L);
  luaC_objbarrier(L, t, mt);
  setsvalue(L, &k, G(L)->tmname[TM_MODE]);
  setsvalue(L, &v, G(L)->tmname[TM_DIV]);  /* (a mode with a 'v', never collected) */
  luaH_set(L, mt, &k, &v);
  invalidateTMcache(mt);
  setpvalue(&k, js);  /* (last: without its mode it would keep them for ever) */
  luaH_set(L, own, &k, s2v(L->top.p - 1));
  luaC_barrierback(L, obj2gco(own), s2v(L->top.p - 1));
}

#define FNAT(p)		((lua_Integer)((uintptr_t)(p) / 64 % NFNS) + 1)
/* 'cl' is one of them; NULL: make the table (nothing is above the frame) */
void luaJ_keepfn (lua_State *L, LClosure *cl) {
  JitState *js = G(L)->jit;
  Table *own = luaJ_own(L), *t = tableof(js, own);
  TValue v;
  if (cl == NULL && own != NULL && t == NULL) {
    ptrdiff_t top = savestack(L, L->top.p);
    if (L->top.p < L->ci->top.p) L->top.p = L->ci->top.p;
    (void)luaD_rawrunprotected(L, newfns, js);
    L->top.p = restorestack(L, top);
  }
  if (cl == NULL || t == NULL) return;
  setclLvalue(L, &v, cl);
  luaH_setint(L, t, FNAT(cl->p), &v);
  luaC_barrierback(L, obj2gco(t), &v);
}

/* that of 'p', or NULL */
LClosure *luaJ_keptfn (lua_State *L, const Proto *p) {
  Table *t = tableof(G(L)->jit, luaJ_own(L));
  TValue v;
  if (t == NULL || luaH_getint(t, FNAT(p), &v) != ctb(LUA_VLCL)) return NULL;
  return clLvalue(&v)->p == p ? clLvalue(&v) : NULL;
}


/* is it such a Proto?  (One from the parser with others inside has more code) */
#define ISHOLDER(p)	((p)->sizecode == 1 && (p)->sizep == TR_MAXFN)

/* An exit is about to make what a region left unmade, and that may collect.  Of the functions
   'f' it needs constants, templates and Protos until all is made, and nobody else may have
   these any more: they stay, in a Proto, until the next time.  (Up to there those that it
   needs were alive: a region collects nowhere else while it has something unmade.  Others may
   be dead by now, or freed.)  'f' is NULL: is there that Proto? */
int luaJ_t2_hold (lua_State *L, const T2Fns *f) {
  Table *own = luaJ_own(L);
  Proto *holder;
  TValue at, v;
  int k;
  setpvalue(&at, HELD(G(L)->jit));
  if (own == NULL || luaH_get(own, &at, &v) != LUA_VLCL || !ISHOLDER(clLvalue(&v)->p)) return 0;
  holder = clLvalue(&v)->p;
  for (k = 0; f != NULL && k < f->n; k++) {
    Proto *p = (Proto *)(uintptr_t)f->p[k];
    if (p == NULL || isdead(G(L), obj2gco(p))) continue;
    if (ISHOLDER(p)) continue;  /* (a program called it: none may be inside of itself) */
    holder->p[k] = p;
    luaC_objbarrier(L, holder, p);
  }
  return 1;
}


void luaJ_freeproto_ (lua_State *L, Proto *p) {
  JitState *js = G(L)->jit;
  JitProto *jp = p->jit;
  JitTpl *t;
  p->jit = NULL;
  p->jit_entry = NULL;
  if (js == NULL) return;
  luaJ_t2_depsfree(jp->t2deps);  /* regions that inlined 'p' die with it */
  for (t = jp->tpls; t != NULL && !(G(L)->gcstp & GCSTPCLS); t = t->next) {
    TValue at;  /* the names that 'morekeys' keeps for it */
    Table *own = luaJ_own(L);
    setpvalue(&at, t);
    if (t->base != t && own != NULL)
      (void)luaH_pset(own, &at, &G(L)->nilvalue);
  }
  freejp(js, jp);
}


/* the region candidates of 'p', or NULL */
const JitT2Proto *luaJ_t2_of (const Proto *p) {
  return p->jit ? (const JitT2Proto *)p->jit->t2 : NULL;
}


/* tier 2: the list head of the regions that inline 'p', which is
   compiled now if it is not yet (its JIT data must exist so that freeing
   'p' reaches luaJ_t2_depsfree); NULL if it cannot be compiled */
void **luaJ_t2_depsof (lua_State *L, Proto *p) {
  if (p->jit == NULL && !compileproto(L, p, 0)) return NULL;
  return &p->jit->t2deps;
}

/* }====================================================== */


/*
** {======================================================
** Entry and exit (driver side, see luaV_execute)
** =======================================================
*/

/* has 'p' got hot by calls, but not twice before NRECENT others or so did? */
static int toorare (JitState *js, Proto *p) {
  const Proto **o;
  if (js == NULL || !js->on || p->jit != NULL || !MUCHCODE(js)) return 0;
  if (js->nrare++ % NRECENT == 0) memset(js->recent, 0, sizeof(js->recent));
  o = &js->recent[(uintptr_t)p / 64 % NRECENT];
  if (*o == p) { *o = NULL; return 0; }
  if (*o == NULL) *o = p;
  p->jithot = js->threshold;
  return 1;
}

/* the interpreter is about to run 'ci' at 'savedpc' (a call, a return
   into it or a resume) and either its prototype is compiled or its
   hotness counter underflowed: compile if needed; can we enter compiled
   code there now? */
int luaJ_hotentry (lua_State *L, CallInfo *ci) {
  Proto *p = ci_func(ci)->p;
  if (L->hookmask != 0)  /* compiled code never runs with hooks on */
    return 0;
  return (p->jit_entry != NULL || (!toorare(G(L)->jit, p) && compilehot(L, ci, p)));
}


/* back-edge counter underflow in the interpreter ('savedpc' is the jump
   target): compile if needed; can we enter compiled code there now? */
int luaJ_backedge (lua_State *L, CallInfo *ci) {
  Proto *p = ci_func(ci)->p;
  if (p->jit == NULL && !compilehot(L, ci, p))
    return 0;
  p->jithot = 0;
  return (L->hookmask == 0 && ci->u.l.trap == 0);
}


uintptr_t luaJ_run (lua_State *L, CallInfo *ci) {
  Proto *p = ci_func(ci)->p;
  JitProto *jp = p->jit;
  ptrdiff_t pc = ci->u.l.savedpc - p->code;
  lua_assert(jp != NULL);  /* (a signal may just have set a hook) */
  lua_assert(0 <= pc && pc < p->sizecode);
  return luaJ_enter_asm(L, ci, ci->func.p + 1, jp->code +
           ((pc == 0 && (ci->callstatus & CIST_FRESH)) ? jp->start
                                                       : jp->pcmap[pc]));
}


/* The interpreter goes on in 'ci', which may have run compiled code, at 'savedpc'.  If that
   is inside of table constructors, their keys without a value get out of the way: the
   interpreter would leave those that are nil in their places, which changes the order of
   'next' (cases/t2_order.lua) */
void luaJ_halfmade (lua_State *L, CallInfo *ci) {
  const Proto *p = ci_func(ci)->p;
  const JitTpl *t = p->jit != NULL ? p->jit->tpls : NULL;
  int pc = cast_int(ci->u.l.savedpc - p->code);
  for (; t != NULL; t = t->next) {
    const TValue *o = s2v(ci->func.p + 1 + t->reg);
    if (t->pc < pc && pc <= t->last && ttistable(o))
      luaJ_tplplaces(L, hvalue(o), t, NULL);
  }
}


/* compiled code exited (J_INTERP) before the instruction at savedpc */
void luaJ_interp (lua_State *L, CallInfo *ci) {
  Proto *p = ci_func(ci)->p;
  luaJ_halfmade(L, ci);
  luaJ_testtop(L, ci);
  if (p->jit != NULL) p->jithot = 0;
}


/*
** Tier-2 emitter support (ljit_v.c): stencils, code blocks in the
** arena (RW until sealed) and relocation patching.
*/
const JitStencil *luaJ_stencil (int st) {
  return &jit_stencils[st];
}

unsigned char *luaJ_codealloc (lua_State *L, size_t size, int tier) {
  JitState *js = G(L)->jit;
  size_t room = pageup(size), spread;
  uint32_t off = js->on ? heapalloc(js, 2 * ARENA_PAGE, ARENA_OWN, room) : 0;
  int ok = 1;
  if (off == 0) {  /* (regions leave some room: what gets no code from tier 1 runs in
                      the interpreter) */
    room = size;
    off = js->on ? heapalloc(js, ARENA_OWN, ARENA_CODE / 8 * (tier == 2 ? 7 : 8), room) : 0;
    if (off == 0) return NULL;
    ok = opencode(js, off, room);
  }
  else {
    if (JIT_OS_COMMITS || off < js->fresh) ok = setprot(js, off, room, JIT_OS_RW);
    if (js->fresh < off + room) js->fresh = off + room;
  }
  if (!ok) {
    heapfree(js, off, room);
    return NULL;
  }
  js->given += room;
  if (tier == 1) js->made += size;
  /* not all at the start of their pages: they would share a few sets of the cache */
  spread = off / ARENA_PAGE * 11 % ((room - size) / CODE_ALIGN + 1);
  return js->arena + off + spread * CODE_ALIGN;
}

int luaJ_codeseal (struct JitState *js, unsigned char *code, size_t size) {
  int flushed = jit_arch_flush(code, size);
  if (!setprot(js, (uint32_t)(code - js->arena), size, JIT_OS_RX) || !flushed) {
    js->on = 0;  /* cannot make code executable any more */
    return 0;
  }
  return 1;
}

void luaJ_codefree (struct JitState *js, unsigned char *code, size_t size) {
  size_t off = (size_t)(code - js->arena);
  js->t2.nfree += 2;  /* (never 0) */
  if (off < ARENA_OWN) { off &= ~(ARENA_PAGE - 1); size = pageup(size); }
  heapfree(js, (uint32_t)off, size);
}

/* LUA_JIT_DUMP: append the address range of a region to 'dir/regions.txt',
   so that profilers can attribute samples to it (bench/profile.sh) */
void luaJ_dumpregion (lua_State *L, const void *code, size_t size,
                      const Proto *p, int pc) {
  JitState *js = G(L)->jit;
  char name[512];
  FILE *f;
  if (js->dump == NULL) return;
  snprintf(name, sizeof(name), "%s/regions.txt", js->dump);
  if ((f = fopen(name, "a")) == NULL) return;
  fprintf(f, "t2 %p %lu %s:%d pc %d\n", code, (unsigned long)size,
          p->source ? getstr(p->source) : "?", p->linedefined, pc);
  fclose(f);
}

/* the back-edge or prologue of the candidate 'r' goes to 'to' directly from now
   on, not through its probe (see t2probes) */
void luaJ_t2_relink (JitT2Ref *r, const void *to) {
  JitState *js = r->owner->js;
  JitT2Probe *pr = &r->probe;
  const JitStencil *s;
  size_t size;
  uint32_t off;
  int i;
  if (pr->code == NULL) return;
  s = &jit_stencils[pr->st];
  off = (uint32_t)(pr->code - js->arena);
  size = (size_t)(pr->cold + s->size + s->csize - pr->code);
  if (!opencode(js, off, size))
    return;  /* (as it was; a dead region leaves by itself: tr_room) */
  for (i = 0; i < s->nrel; i++) {
    const JitReloc *R = &jit_strel(s)[i];
    unsigned char *P = (R->offset < s->size ? pr->code : pr->cold) + R->offset;
    if (R->target != JIT_T_HOLE || R->id != pr->hole ||
        (R->offset >= pr->size && R->offset < s->size))
      continue;
    if (!jit_arch_patch(P, R->kind, (uint64_t)(uintptr_t)to +
                                    (uint64_t)(int64_t)R->addend))
      lua_assert(0);  /* (it was patched once with a target as near) */
    else if (P + 4 == (const unsigned char *)to && P + 4 == pr->code + pr->size)
      jit_arch_nopjump(P);  /* a prologue falls into pc 0 again */
  }
  luaJ_codeseal(js, pr->code, size);
}


/* tier 2 gives the candidate 'r' up: to the loop head or pc 0 */
void luaJ_t2_unprobe (JitT2Ref *r) {
  r->entry = NULL; r->state = T2S_OFF;
  luaJ_t2_relink(r, r->probe.to);
  r->probe.code = NULL;
}


/* generic (tier-1) code address of 'pc' of compiled 'p' */
const void *luaJ_pcaddr (const Proto *p, int pc) {
  return p->jit->code + p->jit->pcmap[pc];
}

const void *luaJ_postaddr (const Proto *p, int pc) {
  return p->jit->code + p->jit->postmap[pc];
}

/* tier-1 items inside a region (see ljit_emit.h) */
const JitPcInfo *luaJ_t1select (const Proto *p) { return p->jit->pi; }

uint64_t luaJ_t1hole (lua_State *L, const Proto *p, int pc, int h) {
  Comp C;
  memset(&C, 0, sizeof(C));
  C.js = G(L)->jit;
  C.J.L = L; C.J.p = (Proto *)(uintptr_t)p;  /* (only read) */
  C.J.code = p->code; C.J.sizecode = p->sizecode;
  C.J.js = C.js; C.J.pcinfo = p->jit->pi;
  C.ksize = ((size_t)p->sizek + 1) * sizeof(TValue);
  return valuehole(&C, p->jit, pc, h);
}

const char *luaJ_stencilname (int st) { return jit_stname(st); }

int luaJ_statson (lua_State *L) {
  return G(L)->jit->stats;
}

/* may 'tier' compile 'p' at 'pc'?  Only so often as LUA_JIT_COUNT says, which counts what
   the highest tier compiles; the last one is named before it can do any harm */
int luaJ_counted (lua_State *L, int tier, const Proto *p, int pc, const char *what) {
  JitState *js = G(L)->jit;
  char src[LUA_IDSIZE];
  if (js->left < 0 || tier != 2 - js->t2.off) return 1;
  if (js->left == 0) return 0;
  if (--js->left == 0) {
    if (p->source) luaO_chunkid(src, getstr(p->source), tsslen(p->source));
    else strcpy(src, "?");
    fprintf(stderr, "[jit] last: %s at %s:%d, function at line %d\n", what, src,
            luaG_getfuncline(p, pc), p->linedefined);
  }
  return 1;
}


#if defined(LUAI_ASSERT) || defined(LUAJ_T2CHECK)
/* failed 'lua_assert' inside a stencil */
l_noret luaJ_h_assertfail (int line) {
  fprintf(stderr, "lua: JIT stencil assertion failed (stencil line %d)\n",
          line);
  abort();
}
#endif

/* }====================================================== */

#endif
