/*
** $Id: ljit_v.c $
** The region compiler (ljit_v.h): a region from its bytecode to its code
** See Copyright Notice in lua.h
*/

#define ljit_v_c

#include "lprefix.h"

#include "lua.h"

#include "ljit.h"

#if defined(LUA_USE_JIT)

#include "ljit_v.h"


#define TR_CHUNK	((size_t)8 << 20)

/* memory that lives as long as the compilation; 'tmem': zeroed.  In chunks, each twice as
   large as the one before, though one is enough for nearly all.  The largest stays for the
   next compilation: new pages from the system cost more than what is done there (and it
   gives none for what is not touched) */
static void *tmemraw (TR *R, size_t n) {
  char *m;
  n = (n + 16) & ~(size_t)15;  /* (never 0) */
  if (n > R->left) {
    TRChunk *c;
    size_t k = R->mem ? 2 * R->mem->size : TR_CHUNK;
    if (k < n) k = n;
    if ((c = (TRChunk *)malloc(sizeof(TRChunk) + k)) == NULL) {
      R->why = "out of memory"; return NULL;
    }
    luaJ_sparse(c, k);
    c->next = R->mem; c->size = k; R->mem = c;
    R->top = (char *)(c + 1); R->left = k;
  }
  m = R->top;
  R->top += n; R->left -= n;
#if defined(LUAJ_T2CHECK)
  memset(m, 0x44, n);  /* (what is read before it is set shows) */
#endif
  return m;
}

static void *tmem (TR *R, size_t n) {
  void *m = tmemraw(R, n);
  return m ? memset(m, 0, n) : NULL;
}

/* a function whose code is in the region: it lives as long as that */
static int usesfn (TR *R, const Proto *p) {
  T2Fns *F = &R->ver->fns;
  int k;
  for (k = 0; k < F->n; k++) if (F->p[k] == p) return 1;
  if (F->n == TR_MAXFN) return fail(R, "too many functions");
  F->p[F->n++] = p;
  return 1;
}

#define VMAXFACTS	200	/* what failed checks taught */

/* may an upvalue of the function be a slot of the region's frame?  Only if it makes
   closures over its variables: 'lua_upvaluejoin' gives a closure no variable that no
   closure has */
static int valiases (const Proto *p) {
  int k, j;
  for (k = 0; k < p->sizep; k++)
    for (j = 0; j < p->p[k]->sizeupvalues; j++)
      if (p->p[k]->upvalues[j].instack) return 1;
  return 0;
}

/* has it no other form here?  (OP_CLOSURE: where it makes its closure, ljit_v_fn.c) */
#define VNEEDST1(op)  \
	((op) == OP_LOADKX || (op) == OP_TBC || (op) == OP_CLOSURE)

/* Would an instruction of a loop run as in tier 1 in the region, though the loop has a
   region of its own where none does?  Then that is better.  (A call of a known function is as
   good: if the loop is short, the code around it is worth more.  So is a way out) */
static int vworse (VC *V) {
  TR *R = V->R;
  VR i;
  int k;
  for (i = V->chain[VO_T1]; i; i = VI(i)->prev) {
    int f = VI(i)->k >> 25, pc = VI(i)->k & 0x1ffffff;
    const VBlock *B = &V->blocks[VI(i)->block];
    if (B->loop == 0 || B->term == VT_LAST || VI(i)->ty) continue;
    R->ver->nt1++;
    for (; f >= 0; pc = V->frames[f].callpc, f = V->frames[f].parent) {
      const JitT2Proto *tp = luaJ_t2_of(V->frames[f].scan->p);
      for (k = 0; tp && k < tp->n; k++) {
        const JitT2Ref *r = &tp->r[k];
        if (r != R->ref && !r->fun && r->state == T2S_ON && r->head <= pc && pc <= r->end &&
            r->ver->nt1 == 0)
          return !fail(R, "v:worse");
      }
    }
  }
  return 0;
}

/* the compiler's tables, for values, blocks and so on.  (All as large as they may get: only
   what is used becomes real memory) */
static int vtables (VC *V) {
  TR *R = V->R;
#define NEW(field,T,n)	(V->field = (T *)tmemraw(R, (size_t)(n) * sizeof(T)))
  NEW(ir, VIns, VMAXIR); NEW(example, const void *, VMAXIR); NEW(itemty, unsigned char, VMAXIR);
  NEW(sib, VR, VMAXIR); NEW(consts, uint64_t, VMAXIR);
  NEW(blocks, VBlock, VMAXBL); NEW(eras, VEra, VMAXER); NEW(pend, VPend, VMAXPEND);
  NEW(loops, VLoop, LUAJ_MAXLOOPS + LUAJ_MAXDEPTH + 1);
  NEW(snaps, VSnap, VMAXSN); NEW(snapslots, VSlot, VMAXSE); NEW(objs, VOb, LUAJ_MAXOBJECTS);
#if defined(LUAJ_T2CHECK)
  NEW(proof, struct VProof, VMAXIR);
#endif
  NEW(log, char, VMAXLOG);
#undef NEW
  if (R->why) return 0;
  V->loops[0].a = -1; V->loops[0].run = 0;  /* (where the way is in no loop) */
  return 1;
}

/* the frame of the region's function, what its bytecode writes, and which instructions need
   tier 1 */
static int vfirstframe (VC *V) {
  TR *R = V->R;
  VFrame *F = &V->frames[0];
  int pc, end = R->end + VISCMP(GET_OPCODE(R->p->code[R->end]));  /* (with its jump) */
  V->top = R->p->maxstacksize; V->nframes = 1; V->alias = valiases(R->p);
  F->parent = F->back = -1; F->code = R->p->code; F->cl = R->cl;
  if (!(F->scan = vscan(V, R->p, R->head, end)) ||
      !(F->seen = (VSeen *)tmem(R, (size_t)(F->scan->nrows + 1) * sizeof(VSeen))) ||
      !(V->tier1 = (unsigned char *)tmem(R, (size_t)(end - R->head + 1)))) return 0;
  if (F->scan->self) V->written = VSBIT(R->p->numparams) - 1;
  for (pc = R->head; pc <= F->scan->end; pc++) {
    Instruction i = F->code[pc];
    if (GET_OPCODE(i) == OP_CLOSURE) V->alias = 2;
    if (GET_OPCODE(i) == OP_CLOSURE ? vfnist1(V, pc) : VNEEDST1(GET_OPCODE(i))) vsettier1(V, pc, 1);
    V->written |= GET_OPCODE(i) == OP_CALL ? VSFROM(GETARG_A(i)) :
                  GET_OPCODE(i) == OP_TFORPREP ? VSFROM(GETARG_A(i) + 2) :  /* (its first turn) */
                  vsets(i);
  }
  return 1;
}

/* the whole region: its code, or NULL */
static unsigned char *vregion (TR *R) {
  VC *V;
  int k;
  VDUMPS(vdumpfacts(R));
  if (R->ver->nfact + R->ver->ncallee > VMAXFACTS) { R->why = "v:facts"; return NULL; }
  if ((V = (VC *)tmem(R, sizeof(VC))) == NULL ||
      (R->goesby = (int *)tmem(R, (size_t)(R->ver->nfact + 1) * sizeof(int))) == NULL) return NULL;
  V->R = R; V->max = luaJ_t2_stats(G(R->L)->jit)->max.values;
  if (!vfirstframe(V) || !vtables(V)) return NULL;
  if (!vbuild(V) || !vneeds(V) || !vfnsmade(V) || vworse(V) || !vlint(V) || !vregs(V)) return NULL;
  VDUMPS(vdump(V));
  if (!vlintregs(V) || !vcode(V) || !force(R)) return NULL;
  R->pc = R->head;
  for (k = 0; k < V->nscans; k++)  /* (the region lives as long as they do) */
    if (V->scans[k].p != R->p && !usesfn(R, V->scans[k].p)) return NULL;
  VDUMPS(vdumpitems(V));
  return finish(R);
}

/* compile region 'r' for the live frame 'ci', whose registers are in their slots: the
   first version, or one for the guard 'g'.  0: there is none */
int luaJ_tr_compile (lua_State *L, CallInfo *ci, JitT2Ref *r, const TRGuard *g) {
  Proto *p = r->owner->p;
  TR R_, *R = &R_;
  unsigned char *code = NULL;
  void **kept = &luaJ_t2_stats(G(L)->jit)->mem;
  memset(R, 0, sizeof(*R));
  if ((R->ver = newver(L, r, g)) == NULL) return 0;
  R->L = L; R->p = p; R->ref = r; R->head = r->head; R->end = r->end;
  R->early = r->fun && g == NULL;
  R->call = g ? g->call : VFLD;  /* (none, in a first version) */
  R->base = ci->func.p + 1; R->cl = clLvalue(s2v(ci->func.p));
  if ((R->mem = (TRChunk *)*kept) != NULL) { R->mem->next = NULL; *kept = NULL; }
  if (!luaJ_counted(L, 2, p, r->head, r->fun ? "function" : "loop"))
    R->why = "LUA_JIT_COUNT";  /* (first: so the number of each compilation is the same) */
  else if (p->maxstacksize > 250) R->why = "too large";
  else if (r->owner->work >= LUAJ_MAXWORK)
    R->why = "too many regions";
  else {
    r->owner->work += (uint32_t)p->sizecode;
    do {
      if (R->mem) { R->top = (char *)(R->mem + 1); R->left = R->mem->size; }
      R->nofns |= (R->rounds++ == VMAXROUNDS); R->again = 0; R->why = NULL;
      R->nmade = 0;
      code = vregion(R);
      if (code || R->again) settle(R);
    } while (R->again);  /* (before it had any code) */
    if (code != NULL && !luaJ_t2_adddeps(L, r, &R->ver->fns)) code = NULL;
  }
  if (luaJ_statson(L)) {
    const char *what = r->fun ? "function" : "loop";
    int line = luaG_getfuncline(p, r->head);
    if (code == NULL)
      fprintf(stderr, "[jit] tier2: reject %s at pc %d (line %d): %s\n",
              what, r->head + 1, line, R->why ? R->why : "?");
    else
      fprintf(stderr, "[jit] tier2: compiled %s at pc %d-%d (line %d): "
              "%d bytes, %d inlined, version %d\n", what, r->head + 1,
              r->end + 1, line, (int)R->ver->size, R->ver->fns.n, r->nver + 1);
  }
  if (code == NULL) freever(G(L)->jit, R->ver);
  else {
    JitT2Stats *t = luaJ_t2_stats(G(L)->jit);
    R->ver->next = r->ver; r->ver = R->ver; r->nver++; r->size += R->ver->size;
    costadd(2, R->ver->size);
    t->code += R->ver->size;
    t->ncompiled++; t->ninlcomp += (R->ver->fns.n > 0);
    r->entry = code;
    if (r->nhot - 1 >= PROBES) luaJ_t2_relink(r, code);  /* (else the probe goes there) */
  }
  while (R->mem != NULL) {
    TRChunk *c = R->mem;
    R->mem = c->next;
    if (*kept == NULL) *kept = c;
    else free(c);
  }
  return code != NULL;
}


#include "ljit_v_learn.c"
#include "ljit_v_scan.c"
#include "ljit_v_ir.c"
#include "ljit_v_table.c"
#include "ljit_v_obj.c"
#include "ljit_v_fn.c"
#include "ljit_v_lib.c"
#include "ljit_v_call.c"
#include "ljit_v_loop.c"
#include "ljit_v_lower.c"
#include "ljit_v_regs.c"
#include "ljit_v_code.c"
#include "ljit_v_link.c"
#include "ljit_v_test.c"

#endif
