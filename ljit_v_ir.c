/*
** $Id: ljit_v_ir.c $
** The region compiler (ljit_v.h): the table of values: how one is made, folded, found again
** and placed
** See Copyright Notice in lua.h
*/


/* is the integer 'i' exact as a float, as all others up to it? */
static int fitsf (lua_Integer i) {
  const lua_Unsigned m = (lua_Unsigned)1 << 53;
  return m + l_castS2U(i) <= 2 * m;
}

static lua_Number knum (VC *V, VR r) {
  lua_Number x; memcpy(&x, &V->consts[VI(r)->k], sizeof(x)); return x;
}

static int vdom (const VC *V, int a, int b) {
  while (b > a) b = V->blocks[b].far >= a ? V->blocks[b].far : V->blocks[b].idom;  /* (less) */
  return a == b;
}

/* the region cannot be compiled, nor if one instruction is left to tier 1: mostly a table
   has no more room */
static int vfull (VC *V, const char *why) {
  V->cure = CURE_FULL;
  return fail(V->R, why);
}

/* the instruction in work is refused, for the reason 'why' or one that is known */
static int vrefuse (VC *V, const char *why) {
  if (why) V->R->why = why;
  if (V->cure < CURE_T1) V->cure = CURE_T1;
  return -1;
}

/* the instruction in work found that loop 'l' has to begin again */
static int vagain (VC *V, int l) {
  if (V->cure <= CURE_LOOP) { V->cure = CURE_LOOP; V->redo.loop = l; V->R->why = "v:again"; }
  return -1;
}

/* what was wrong is dealt with.  (Never that a table is full: the log may lack something then) */
static void vforgive (VC *V) {
  vmust(V, V->cure != CURE_FULL, 0, "is maybe not in the log");
  V->R->why = NULL; V->cure = CURE_NONE; memset(&V->redo, 0, sizeof(V->redo));
}

/* another try at the instruction in work, unless that can't help */
static void vretry (VC *V) { if (V->cure < CURE_LOOP) V->R->why = NULL; }

/* the 'n' bytes at 'p' are about to change: 'vcut' puts them back */
static inline __attribute__((always_inline)) void vkeep (VC *V, void *p, size_t n) {
  const size_t what[2] = {(size_t)p, n};
  size_t all = ((n + 7) & ~(size_t)7) + sizeof(what);
  if (V->nlog + (int)all > VMAXLOG) { vfull(V, "v:log"); return; }
  memcpy(V->log + V->nlog, p, n);
  V->nlog += (int)all;
  memcpy(V->log + V->nlog - sizeof(what), what, sizeof(what));
}

/* all is as it was when the log had 'n' bytes */
static void vundo (VC *V, int n) {
  while (V->nlog > n) {
    size_t what[2];
    memcpy(what, V->log + V->nlog - sizeof(what), sizeof(what));
    V->nlog -= (int)(((what[1] + 7) & ~(size_t)7) + sizeof(what));
    memcpy((void *)what[0], V->log + V->nlog, what[1]);
  }
}

/* to write into value 'r', or into block 'b', which may be older than the last mark */
VIns *vold (VC *V, VR r) {
  if (r < V->mark.nir) vkeep(V, &V->ir[r], sizeof(VIns));
  return &V->ir[r];
}

static VBlock *vblock (VC *V, int b) {
  VBlock *B = &V->blocks[b];
  if (b < V->mark.nblocks && B->kept != V->marks) {  /* (once is enough) */
    vkeep(V, B, sizeof(*B));
    B->kept = V->marks;
  }
  return B;
}

static int newblock (VC *V, int idom, int loop) {
  VBlock *b = &V->blocks[V->nblocks], *d = &V->blocks[idom], *f;
  if (V->nblocks >= VMAXBL - 1) return vfull(V, "v:blocks");
  memset(b, 0, sizeof(*b));
  b->idom = (VR)idom; b->loop = (VR)loop; b->era = d->era;
  b->depth = (VR)(V->nblocks > 0 ? d->depth + 1 : 0);
  f = &V->blocks[d->far];
  /* two of the same length are followed by one of both and one more */
  b->far = (d->depth - f->depth == f->depth - V->blocks[f->far].depth) ? f->far : (VR)idom;
  return V->nblocks++;
}

static void vfall (VC *V, int b, int to) {
  VBlock *B = vblock(V, b), *T = vblock(V, to);
  B->term = VT_FALL; B->succ[0] = (VR)to;
  T->pred[T->np++] = (VR)b;
}

/* the three that write there: 'append', and these two */
#define EXAMPLE(r)	(((const void **)(uintptr_t)V->example)[r])

/* has 'o', an example for the value 'r', its type?  (light userdata and C functions don't say) */
static int vexfits (const VC *V, VR r, const void *o) {
  int ty = VI(r)->ty;
  TValue u;
  if (o == NULL || (ty != TY_TAB && ty != TY_STR && ty != TY_FN)) return 1;
  settt_(&u, ctb(((const GCObject *)o)->tt));
  return vtypeof(&u) == ty;
}

/* the object 'o' is an example of the value 'r'.  A table that is made here keeps its model
   (a load may give back what was stored, and that may be such a table).  All who read an example
   take it for an object of the value's type, so none of another type gets in, whatever the
   caller believed; the check build tells of it */
static void vexis (VC *V, VR r, const void *o) {
  int fits = VISMADE(r) || vexfits(V, r, o);
  vmust(V, fits, r, "has an example of another type");
  if (VISMADE(r)) return;
  if (r < V->mark.nir) vkeep(V, &EXAMPLE(r), sizeof(o));
  EXAMPLE(r) = fits ? o : NULL;
}

/* the object 'o', if it is one, is an example of the value 'r'.  Not if that has another
   type: what the region stored at a place comes back as it is, also where the object that
   is there now makes another type expected (the check of that fails then) */
static void vexof (VC *V, VR r, const TValue *o) {
  int ty = VI(r)->ty;
  if (o && (iscollectable(o) || ttislcf(o)) && (ty == vtypeof(o) || ty >= TY_OPT))
    vexis(V, r, val_(o).p);
}

/* 'itemty' of 'r' */
static void vislike (VC *V, VR r, int ty) {
  if (r < V->mark.nir) vkeep(V, &V->itemty[r], 1);
  V->itemty[r] = (unsigned char)ty;
}

/* 'm' is the model of the table 'r', which was just made here */
static void vismodel (VC *V, VR r, const VModel *m) { EXAMPLE(r) = &m->t; }

/* the model of 'r', a table that was made here (VISMADE) */
static VModel *vmodel (const VC *V, VR r) {
  vmust(V, VISMADE(r), r, "has no model");
  return (VModel *)(void *)((char *)(uintptr_t)V->example[r] - offsetof(VModel, t));
}

static void vwant (VC *V, VR r, int ty) {
  if (VGUESSED(r) && VI(r)->guess == 0) {
    VOLD(r)->ty = (unsigned char)ty; vexis(V, r, NULL);
  }
}

#define VKHASH(b)	(((b) ^ (b) >> 32) * 0x9e3779b97f4a7c15u >> 59)

#define VHASH(op,a,b,k)  \
	((unsigned char)(((unsigned)(op) * 31 + (unsigned)(a) * 7 + (unsigned)(b) * 13 +  \
	                  (unsigned)(k)) * 2654435761u >> 24))

/* the chain of value 'r' */
static VR *vchain (VC *V, VR r) {
  uint64_t b = VI(r)->op == VO_K ? V->consts[VI(r)->k] : 0;
  return &V->chain[VI(r)->op == VO_K ? VO_MAX + VKHASH(b) : VI(r)->op];
}

/* what is before 'r' in its block 'B', or 0.  (If there was no room for 'r': the last one) */
static VR vprevious (const VC *V, const VBlock *B, VR r) {
  VR p = 0, x;
  for (x = B->first; x && x != r; x = VI(x)->next) p = x;
  return p;
}

static VR append (VC *V, int op, int ty, int a, int b, int c, int k, int block) {
  VIns *i = &V->ir[V->nir];
  VR *ch;
  if (V->nir >= VMAXIR - 1) return (VR)!vfull(V, "v:values");
  memset(i, 0, sizeof(*i));
  i->op = (unsigned char)op; i->ty = (unsigned char)ty;
  i->a = (VR)a; i->b = (VR)b; i->c = (VR)c; i->k = k; i->block = (VR)block;
  i->from = V->frame << 24 | V->pc;
  vmust(V, !V->st.dead || block != V->st.block || op == VO_K || V->mark.nir == 0 || V->R->why,
        (VR)V->nir, "goes where the way has ended");
  if (op > VO_SLOT && op != VO_PUT) {
    VDECIDED(i->a); VDECIDED(i->b);
    if (vopinfo[op].uses & 4) VDECIDED(i->c);  /* (else it may be a slot or a type) */
  }
  ch = vchain(V, (VR)V->nir); i->prev = *ch; *ch = (VR)V->nir;
  ch = &V->same[VHASH(op, a, b, k)];
  V->sib[V->nir] = *ch; *ch = (VR)V->nir;
  EXAMPLE(V->nir) = NULL; V->itemty[V->nir] = 0;
  if (op == VO_PHI) { i->next = V->blocks[block].phi; vblock(V, block)->phi = (VR)V->nir; }
  else if (op != VO_K && op != VO_OBJ) {
    VBlock *B = vblock(V, block);
    VR at = B->last;
    if (at && VI(at)->op == VO_CMP) {  /* (a slot: before the end) */
      i->next = at; at = vprevious(V, B, at);
    }
    else B->last = (VR)V->nir;
    if (at) VOLD(at)->next = (VR)V->nir;
    else B->first = (VR)V->nir;
  }
  V->nir++;
  vmade(V, (VR)(V->nir - 1));
  return (VR)(V->nir - 1);
}

/* to write into 'r', the last one that was made.  (1: there was no room) */
VIns *vnew (VC *V, VR r) {
  vmust(V, r == V->nir - 1 || V->R->why, r, "is not new");
  return &V->ir[r];
}

/* the same for one with an exit */
static VR appendx (VC *V, int op, int ty, int a, int b, int c, int k, int block, VR exit) {
  VR r = append(V, op, ty, a, b, c, k, block);
  VNEW(r)->exit = exit;
  return r;
}

/* 'r' is a store, to a table or a slot: 'snap' is the exit that was good up to it, or 0.
   (It begins with its VO_ARG: nothing else may come between) */
static void vstored (VC *V, VR r, VR snap) {
  VBlock *B = vblock(V, VI(r)->block);
  if (B->store) return;
  do { B->store = r; B->ahead = r = vprevious(V, B, r); } while (r && VI(r)->op == VO_ARG);
  B->osnap = snap;
}

VR vconstbits (VC *V, int ty, uint64_t b) {
  VR r;
  for (r = V->chain[VO_MAX + VKHASH(b)]; r; r = VI(r)->prev)
    if (V->consts[VI(r)->k] == b && VI(r)->ty == ty) return r;
  V->consts[V->nconsts] = b;
  return append(V, VO_K, ty, 0, 0, 0, V->nconsts++, 0);
}

/* the string 'key' */
static VR vkname (VC *V, const TString *key) {
  VR r = vconstbits(V, TY_STR, ADDR(key));
  vexis(V, r, key);
  return r;
}

static VR vconstint (VC *V, lua_Integer i) { return vconstbits(V, TY_INT, (uint64_t)i); }

static VR vconstptr (VC *V, const void *p) { return vconstbits(V, TY_INT, ADDR(p)); }

static VR vconstflt (VC *V, lua_Number x) {
  uint64_t b; memcpy(&b, &x, 8); return vconstbits(V, TY_FLT, b);
}

/* the type of a value */
int vtypeof (const TValue *o) {
  int ty;
  for (ty = TY_NIL; o && ty > 0; ty--)
    if (vtags[ty] == (VEITHER(ty) ? rawtt(o) | 0x10 : rawtt(o)) && ty != TY_MIX)
      return ty;
  return 0;
}

/* the same of a value with this tag, which may be that of an absent key */
static int vtagtype (int tag) {
  TValue u;
  settt_(&u, cast_byte(tag));
  return isabstkey(&u) ? TY_NIL : vtypeof(&u);
}

/* a field that is read had a value with this tag: a type that was not seen there?
   (TY_POS in 'types': nil, but inherited) */
int vnewtype (TRFact *f, int tag) {
  int is = 1 << (cast_byte(tag) == LUA_VABSTKEY ? TY_POS : vtagtype(tag));
  if (f->types & is) return 0;
  f->types |= is;
  return 1;
}

/* a constant; an object must not die before the region */
static VR vconstval (VC *V, const TValue *o) {
  int ty = vtypeof(o);
  VR r = vconstbits(V, ty, ty == TY_NIL ? 0 : ty == TY_BOOL ? (uint64_t)ttistrue(o) :
                       l_castS2U(val_(o).i));
  if (iscollectable(o)) vexis(V, r, gcvalue(o));
  return r;
}

/* the type that 'r' has if it is not nil, or 0: it may not be in a VO_OPT */
static int voptty (const VC *V, VR r) {
  if (VI(r)->ty == TY_OPT) r = VI(r)->a;
  return VI(r)->ty <= TY_TAB ? VI(r)->ty : 0;
}

/* 'r', of type 'ty' or nil, or a VO_OPT: its value, and in 'is' if there is one */
static VR voptof (VC *V, VR r, int ty, VR *is) {
  VDECIDED(r);
  if (VI(r)->ty == TY_OPT) { *is = VI(r)->b; return VI(r)->a; }
  *is = vconstint(V, VI(r)->ty != TY_NIL);
  return VI(r)->ty == TY_NIL ? vconstbits(V, ty, 0) : r;
}

/* 'r' as one of the two that meet in a value for 'ty', as 'vjoin' gives it, but for TY_WAYS:
   its value, and in 'tag' what says of which type that is (TY_MIX), or if there is one
   (TY_OPT + a type), or 0.  'q', 'pc': see 'vfloatof' */
static VR vpartof (VC *V, VR r, int ty, VState *q, int pc, VR *tag) {
  *tag = 0;
  return ty == TY_MIX ? vfloatof(V, r, q, pc, tag) : ty > TY_OPT ? voptof(V, r, ty - TY_OPT, tag) : r;
}

/* a value for 'ty' at the start of block 'blk', of the parts 'u' with 'tu' and 'v' with 'tv', like
   'ex'.  At that of a loop 'v' and 'tv' are 0 until its turn ends: 'vtonext' */
static VR vphiof (VC *V, int ty, VR u, VR tu, VR v, VR tv, const void *ex, int blk) {
  int one = ty == TY_MIX ? TY_FLT : ty > TY_OPT ? ty - TY_OPT : ty;
  if (u != v) { u = append(V, VO_PHI, one, u, v, 0, 0, blk); vexis(V, u, ex); }
  if (one == ty) return u;
  if (tu != tv) tu = append(V, VO_PHI, TY_INT, tu, tv, 0, 0, blk);
  return append(V, ty == TY_MIX ? VO_NUM : VO_OPT, ty == TY_MIX ? TY_MIX : TY_OPT, u, tu, 0, 0, blk);
}

/* the current way is one where the VO_OPT 'r' has a value ('is'), or has none */
static VR vsettle (VC *V, VR r, int is) {
  VR v = VI(r)->a;
  int s;
  if (!is) v = append(V, VO_NONE, TY_NIL, r, 0, 0, 0, V->st.block);
  else if (VI(v)->ty == TY_TAB) {  /* (its loads must not go before the test) */
    v = PUREG(VO_SOME, TY_TAB, v, 0, r, vhere(V, V->st.block));
    vexis(V, v, V->example[VI(r)->a]);
  }
  for (s = 0; s < V->top; s++) {
    VR q = V->st.s[s].raw;
    if (q == r || (q != VDEAD && (q & VLAZY) && V->loops[q & 0xff].phiof[s] == r))
      WRSLOT(s, v);
  }
  return is ? v : vconstbits(V, TY_NIL, 0);
}

/* the value of any type that 'r' is, or was before 'vsettle' or a check gave it one; or 0 */
static VR vanyof (const VC *V, VR r) {
  if (VI(r)->op == VO_NUM) {
    VR f = VI(r)->a, t = VI(r)->b;
    if (VI(f)->op != VO_TMP || VI(t)->op != VO_TMPI || VI(f)->a != VI(t)->a) return 0;
    r = VI(f)->a;
  }
  else if (VI(r)->op == VO_TMP) {
    if (VI(r)->k & 1) return 0;  /* (the float of a number of either type is another value) */
    r = VI(r)->a;
  }
  return VI(r)->ty == TY_WAYS ? r : 0;
}

#if defined(TR_CHECK)
/* does what 'r' was made of come from slot 's', too?  (Then it is no other value) */
int vofslot (const VC *V, VR r, int s) {
  VR any = vanyof(V, r);
  return VI(any ? any : r)->k == s && VI(any ? any : r)->op == VO_SLOTA;
}
#endif

/* is 'r' of a loop that is over for code in the loop 'l' (0: in none)? */
static int vpassed (const VC *V, VR r, int l) {
  int own = V->blocks[VI(r)->block].loop;
  while (l && l != own) l = V->loops[l].outer;
  return l != own;
}

/* where two ways meet that 'vsettle' parted: what 'u' and 'v' were before, or 0.  Only of a
   table: its VO_SOME says of which VO_OPT it is.  Another value itself says nothing: it may have
   come from a constant, or from another VO_OPT of the same value.  Nor is it one that the turns of
   a loop began with, after that loop: its spare slot may have the one for the next turn */
static VR vunsettle (const VC *V, VR u, VR v, int l) {
  VR r;
  if (!VKNOWN(u) || !VKNOWN(v)) return 0;
  if ((r = vanyof(V, u)) != 0 && r == vanyof(V, v)) return vpassed(V, r, l) ? 0 : r;
  if (VI(u)->op == VO_NONE) VSWAP(u, v);
  return VI(v)->op == VO_NONE && VI(u)->op == VO_SOME && VI(u)->k == VI(v)->a ? VI(v)->a : 0;
}

/* is 'r' in slot 's' of the memory, as in the whole era? */
static int vinslot (const VC *V, VR r, int s) {
  if (VI(r)->op == VO_NUM)
    return VI(VI(r)->a)->op == VO_SLOTN && VI(VI(r)->a)->k == s &&
           VI(VI(r)->b)->op == VO_SLOTI && VI(VI(r)->b)->k == s;
  if (VI(r)->op == VO_OPT) r = VI(r)->b;  /* (a VO_SLOTV has this one with it) */
  return (VI(r)->op == VO_SLOT || VI(r)->op == VO_SLOTIS ||
          VI(r)->op == VO_SLOTA) &&
         VI(r)->k == s;
}

/* What a slot has to hold: a type, or, a step up from that, TY_MIX: an integer or a
   float; TY_OPT + a type: that or nil; TY_WAYS: anything */
static int vrange (const VC *V, VR r) {
  return VI(r)->ty == TY_OPT ? TY_OPT + voptty(V, r) : VI(r)->ty;
}

/* the least one for both 'a' and 'b' (0: nothing) */
static int vjoin (int a, int b) {
  int x = a >= TY_OPT ? a - TY_OPT : a == TY_NIL ? 0 : a;
  int y = b >= TY_OPT ? b - TY_OPT : b == TY_NIL ? 0 : b;  /* (without the nil) */
  if (a == b || b == 0) return a;
  if (a == 0) return b;
  if ((ISNUMTY(a) || a == TY_MIX) && (ISNUMTY(b) || b == TY_MIX)) return TY_MIX;
  if ((x == 0 || y == 0 || x == y) &&
      x <= TY_TAB && y <= TY_TAB) return TY_OPT + (x ? x : y);
  return TY_WAYS;
}

/* a table that was made here, and since then nothing changed any type or layout */
#define ISFRESH(t)	(VI(t)->op == VO_NEW && VI(t)->mem == V->st.v[VK_TAGS])

/* the table that was seen as 't', or NULL: of one that is made here, and was changed, the
   one in its slot when this was compiled ('vseenlive'), or else what it was made from */
static Table *vtable (const VC *V, VR t) {
  if (VI(t)->op == VO_NEW && !ISFRESH(t) && vmodel(V, t)->live) return vmodel(V, t)->live;
  return (Table *)(uintptr_t)V->example[t];
}

/* the object now in slot 's' is an example of its value 'r', if there is no better one:
   the frame is in the middle of the region, where most slots have what they will have.
   (That object is only a guess: what is made from it is checked) */
static VR vseenlive (VC *V, VR r, int s) {
  const TValue *o = frameval(V->R, s);
  if (V->R->early || s >= V->R->p->maxstacksize || ISK(r) || !ISPTR(VI(r)->ty)) return r;
  if (VI(r)->op == VO_NEW) {
    VModel *m = vmodel(V, r);
    if (o && ttistable(o)) { vkeep(V, &m->live, sizeof(m->live)); m->live = hvalue(o); }
  }
  else if (V->example[r] == NULL || (VI(r)->op == VO_PHI && VI(VI(r)->a)->op == VO_NEW))
    vexof(V, r, o);
  return r;
}

/* the value of any type that is in spare slot 'k' from the start of 'block', or from here on;
   it is probably a 'like' (0: that is not known) */
static VR vanyin (VC *V, int k, int like, int block) {
  VR r = append(V, VO_ANY, TY_WAYS, 0, 0, 0, k, block);
  vislike(V, r, like);
  return r;
}

/* the value that slot 's' has at the start of each turn of 'L'.  Its next one comes
   in 'vclose' */
static VR vloopphi (VC *V, VLoop *L, int s) {
  const VFrame *F = &V->frames[L->frame];
  const unsigned char *want = F->seen[L->row].want;
  VR in = vread(V, &L->in, s), r, x, tag;
  int ty = vjoin(vrange(V, in), want && s < VFLD ? want[s] : 0);
  if (ty == TY_WAYS)
    r = vanyin(V, vtospare(V, in, L->pre), VI(in)->ty == TY_WAYS ? V->itemty[in] : TY_NIL,
               L->first);
  else {
    int f = V->frame;
    V->frame = L->frame;
    x = vpartof(V, in, ty, &L->in, L->head, &tag);
    V->frame = f;
    r = vphiof(V, ty, x, tag, 0, 0, V->example[in], L->first);
  }
  vexis(V, r, V->example[in]);
  return r;
}

/* the first of 'n' new spare slots, or 0: there are too many.  (Slot 0 is that of a VO_GET) */
int vnewspare (VC *V, int n) {
  int k = V->tmp ? V->tmp : 1;
  if (k + n > VMAXSPARE) return fail(V->R, "v:types");
  V->tmp = k + n;
  return k;
}

/* the value that slot 's' has in the memory of era 'e': found again, or made at its start */
static VR vslot (VC *V, int e, int s) {
  static const unsigned char ops[] = {VO_SLOT, VO_NUM, VO_OPT, VO_SLOTA};
  int b = V->eras[e].block, j, ty, opt;
  const TRFact *f;
  const void *ex;
  VR r, is;
  for (j = 0; j < 4; j++)
    for (r = V->chain[ops[j]]; r >= V->eras[e].from; r = VI(r)->prev)
      if (vinslot(V, r, s) && V->blocks[VI(r)->block].era == e) return r;
  ty = vslottype(V, e, s, &ex, &f, &opt);
  if (ty == 0) {  /* it had several */
    const TValue *o = frameval(V->R, s);
    int k;
    if (f == NULL) V->R->why = "v:slot type";
    if (f == NULL || (k = vnewspare(V, 1)) == 0) return 1;
    r = append(V, VO_SLOTA, TY_WAYS, 0, 0, 0, s, b);
    VNEW(r)->d = (VR)k;
    vislike(V, r, vtypeof(o));  /* (a guess) */
    vexof(V, r, o);
    return r;
  }
  if (ty == TY_OPT) {
    is = appendx(V, VO_SLOTIS, TY_INT, 0, 0, opt, s, b, V->eras[e].snap);
    r = append(V, VO_SLOTV, opt, 0, 0, 0, s, b);
    vexis(V, r, ex);
    return append(V, VO_OPT, TY_OPT, r, is, 0, 0, b);
  }
  r = appendx(V, ty == TY_MIX ? VO_SLOTN : VO_SLOT, ty == TY_MIX ? TY_FLT : ty, 0, 0, 0, s, b,
              V->eras[e].snap);
  vexis(V, r, ex);
  if (f != NULL) VNEW(r)->guess = VG_LEARNED;
  if (ty != TY_MIX) return r;
  is = append(V, VO_SLOTI, TY_INT, 0, 0, 0, s, b);
  return append(V, VO_NUM, TY_MIX, r, is, 0, 0, b);
}

/* the value of slot 's' in the state 'q'.  Those of a loop are made here, when
   they are asked for the first time */
VR vread (VC *V, VState *q, int s) {
  VR r = q->s[s].raw;
  if (r == VDEAD) return (VR)!vfull(V, "v:dead");
  if (r & VLAZY) {
    VLoop *L = &V->loops[r & 0xff];
    if (L->phiof[s] == 0) {
      VR p = vloopphi(V, L, s);
      vkeep(V, &L->phiof[s], sizeof(VR)); vkeep(V, &L->nphi, sizeof(int));
      L->phiof[s] = p;
      L->slots[L->nphi++] = (VR)s;
    }
    return vseenlive(V, L->phiof[s], s);
  }
  if (r == 0) r = vslot(V, VERA(q), s);
  return VI(r)->op == VO_NONE ? vconstbits(V, TY_NIL, 0) : vseenlive(V, r, s);
}

/* 'any', of any type, is a 'ty' from here on (a check) */
VR vtyped (VC *V, VR any, int ty) {
  VR sn = vsnapnow(V), r;
  int j = V->nir;
  r = vtmp(V, any, 0, ty, sn, V->st.block);
  if (V->R->why) return 1;
  if (ty == V->itemty[any] && ISPTR(ty)) vexis(V, r, V->example[any]);
  for (j = 0; j < V->top; j++) if (V->st.s[j].raw == any) WRSLOT(j, r);
  return r;
}

/* the same in the state now, but for one of any type: that has the type that it had when a
   check failed here, or that a test of 'type' asked for */
VR vnotany (VC *V, int s) {
  VR r = RDSLOT(s);
  const TRFact *f;
  int ty = V->itemty[r];
  if (VI(r)->ty != TY_WAYS || V->R->why) return r;
  if ((f = vfactat(V, siteof(VF->code + V->pc, AT_OPERAND))) != NULL)
    ty = f->level > LEVEL_SEEN ? 0 : vexpect(f, vtagtype((int)f->tag));
  else if (ty == 0) ty = TY_FLT;  /* (it will tell) */
  if (ty == 0) { V->R->why = "v:any"; return 1; }
  return vtyped(V, r, ty);
}

/* the exit that is being made has the value 'v' for 's': a slot, or a key of what comes after */
void vsnapput (VC *V, int s, VR v) {
  VSlot *e = &V->snapslots[V->nsnapslots];
  if (V->nsnapslots >= VMAXSE) { vfull(V, "v:exits"); return; }
  e->s = (VR)s; e->v = v;
  V->nsnapslots++;
}

/* the slots in 'on' have in 'q' what they must have after an exit */
static void vsnapslots (VC *V, VState *q, const unsigned char *on) {
  int s;
  for (s = 0; s < V->top; s++) {
    VR r = q->s[s].raw;
    if (!on[s] || r == 0) continue;
    if (r == VDEAD) { vfull(V, "v:dead"); continue; }
    r = vread(V, q, s);
    if (vinslot(V, r, s)) continue;
    vsnapput(V, s, VPAIR(r) ? VI(r)->a : r);
    if (VPAIR(r)) vsnapput(V, VPAIR(r) | s, VI(r)->b);
  }
}

/* an exit to 'pc' of the frame with the slots of 'q' */
static VR vsnap (VC *V, int pc, VState *q) {
  int at = V->nsnapslots, n = V->nsnaps, open = q->open == VOPENMEM ? 0 : q->open;
  unsigned char on[VFLD];
  if (n >= VMAXSN - 1) return !vfull(V, "v:exits");
  vlive(V, q, pc, on);
  vsnapslots(V, q, on);
  if (V->nobjs || V->nfns) vsnapobs(V, q, at);
  if (V->nsnaps != n) return vsnap(V, pc, q);  /* (a value of a loop was made, whose check
                                              has an exit of its own in between) */
  V->snaps[n].frame = V->frame; V->snaps[n].pc = pc;
  V->snaps[n].at = at; V->snaps[n].n = V->nsnapslots - at;
  V->snaps[n].x = -1; V->snaps[n].open = open;
  V->nsnaps++;
  return (VR)n;
}

VR vsnapnow (VC *V) {
  if (V->st.snap == 0) V->st.snap = vsnap(V, V->pc, &V->st);
  return V->st.snap;
}

/* 'n' values from slot 'to' of the state on are open, in a frame from 'off' on, which has at
   most VSLOTS slots with them */
static int vopened (VC *V, int off, int to, int n) {
  if (to + n - off > VSLOTS) return fail(V->R, "v:frames");
  V->st.open = (VR)VOPENTO(to + n);
  return vtop(V, to + n);
}

/* how many are open from register 'a' on; they are taken */
static int vtakeopen (VC *V, int a) {
  int n = VOPENEND(V->st.open) - (VF->off + a);
  V->st.open = 0;
  return n;
}

/* an exit to 'pc' where all is in its slot */
static VR vempty (VC *V, int pc) {
  VState q;
  memset(&q, 0, sizeof(q));
  return vsnap(V, pc, &q);
}

/* something in block 'b', as a guard: for what is only so on the way that leads there */
VR vhere (VC *V, int b) {
  VR r;
  for (r = V->chain[VO_NOP]; r; r = VI(r)->prev) if (VI(r)->block == b) return r;
  return append(V, VO_NOP, 0, 0, 0, 0, 0, b);
}

/* does store 's' surely change nothing of what 'op' reads for 'a', 'b' and 'k'?  (The same
   index, or the same kind of field, but another constant.  Those of what a VO_FIND gave
   count from there) */
static int vapart (const VC *V, const VIns *s, int op, int a, int b, int k) {
  return s->b == b && s->k != k && (vopinfo[op].what & V_PART) && VI(a)->op != VO_FIND;
}

/* may each turn of 'L' leave before what comes next in block 'blk'? */
static int vmayleave (const VC *V, const VLoop *L, int blk) {
  VR r;
  if (blk != L->first) return 1;
  for (r = V->blocks[blk].first; r; r = VI(r)->next) if (VHASX(VI(r)->op)) return 1;
  return 0;
}

/* the block for a new value or check that reads the kinds 'mem' of memory: before the outermost
   loop that changes nothing of it */
static int vearliest (VC *V, int op, int a, int b, int c, uint64_t mem, VR guard) {
  int blk = V->st.block, l, from = 0, k;
  VR o[5];
  /* the blocks of all these and 'pre' come before here on each way: so of two of them the
     one with the lower number comes before the other */
  o[0] = (VR)a; o[1] = (VR)b; o[2] = (VR)c; o[3] = guard; o[4] = VF->guard;
  for (k = 0; k < 5; k++) if (VI(o[k])->block > from) from = VI(o[k])->block;
  lua_assert(from > blk || vdom(V, from, blk));
  for (l = VLOOP; l; l = V->loops[l].outer) {
    int pre = V->loops[l].pre;
    if (from > pre ||
        (op == VO_LEN && vmayleave(V, &V->loops[l], blk)) ||  /* (it writes the table's hint) */
        (op == VO_GET && blk != V->loops[l].first) ||  /* (long, and maybe not in each turn) */
        (V->loops[l].kill & mem) || V->loops[l].mem) break;
    blk = pre;
  }
  return blk;
}

/* A value that is given by its operation and its operands: one that was made
   before, or a new one at its earliest place; not before 'guard', a check that makes it
   safe (or 0).  'mem': its kind of memory, or -1 (it never changes) */
VR vemit (VC *V, int op, int ty, int a, int b, int c, int k, int mem, VR guard) {
  int blk = V->st.block, isc = VISCHK(op);
  int to = vearliest(V, op, a, b, c, mem < 0 ? 0 : VBIT(mem), guard);
  int sk = (op != VO_LOAD && k >= VFIELD) ? k - VFIELD : k;  /* (as a store has it) */
  int early, most = LUAJ_MAXSEEN;
  VBlock *B = &V->blocks[blk];
  VR r, m = 0, last, snap = 0, from = V->eras[B->era].from;
  if (V->R->why) return 1;
  if (mem >= 0) m = V->st.v[mem];
  for (;;) {
    for (r = V->same[VHASH(op, a, b, k)]; r >= from && --most > 0; r = V->sib[r]) {
      const VIns *i = VI(r);
      if (i->op == op && i->a == a && i->b == b && i->k == k && i->ty == ty && i->c == c &&
          i->mem == m && V->blocks[i->block].era == B->era && vdom(V, i->block, blk) &&
          /* (what follows a check may go as far up as that could: not over this one) */
          (!isc || i->block <= to))
        return VERIFY(r, VCSAME);
    }
    if (mem < 0 || m == 0 || VI(m)->op != VO_STORE) break;
    if (((op == VO_LOAD && ty != TY_BOOL) || op == VO_PTR) &&  /* (a boolean is loaded by its tag) */
        VI(m)->a == a && VI(m)->b == b && VI(m)->k == sk)
      return VERIFY(VI(m)->c, VCSTORED);  /* what was stored there */
    if (--most <= 0 || !vapart(V, VI(m), op, a, b, sk)) break;
    m = VI(m)->mem;
  }
  blk = to;
#define EARLY(x)	(ISK(x) || VI(x)->block != blk || (x) < B->store)
  /* a check goes before the first store: then all share one exit.  (Not what that
     store or a later one made of the world: 'm'; nor what needs a check behind it) */
  early = isc && op != VO_LEN &&  /* (the hint again) */
          blk == V->st.block && B->osnap && EARLY(a) && EARLY(b) && EARLY(c) &&
          EARLY(m) && (EARLY(guard) || VI(guard)->op == VO_NOP ||
                       (VISCHK(VI(guard)->op) && VI(guard)->exit == B->osnap));
  if (early) snap = B->osnap;
  else if (isc) snap = (blk == V->st.block) ? vsnapnow(V) : V->blocks[blk].snap;
  last = B->last;
  r = appendx(V, op, ty, a, b, c, k, blk, snap);
  VNEW(r)->mem = m;
  if (op == VO_LOAD || op == VO_ITEMN) VNEW(r)->d = guard;  /* ('vcarry') */
  vprove(V, r, guard);
  if (early && V->R->why == NULL) {  /* (full: there is no 'r') */
    vmust(V, VI(last)->next == r, r, "is not the last of its block");
    VOLD(last)->next = 0; B->last = last;  /* ('appendx' kept 'B', too) */
    VNEW(r)->next = B->store;
    if (B->ahead) VOLD(B->ahead)->next = r; else B->first = r;
    B->ahead = r;
    return r;
  }
  return VERIFY(r, blk == V->st.block ? VCLOADED : VCMOVED);
}

/* 'r' as another integer (0: none) plus the constant '*k' */
static VR vbase (VC *V, VR r, lua_Integer *k) {
  if (ISK(r)) { *k = KINT(r); return 0; }
  if (VI(r)->op == VO_ADD && ISK(VI(r)->b)) { *k = KINT(VI(r)->b); return VI(r)->a; }
  *k = 0;
  return r;
}

static VR vaddk (VC *V, VR a, lua_Integer k) {
  lua_Integer ka;
  a = vbase(V, a, &ka);
  k = intop(+, k, ka);
  return a == 0 ? vconstint(V, k) : k == 0 ? a : PURE(VO_ADD, TY_INT, a, vconstint(V, k), 0);
}

/* is 'r' the next value of a variable of the innermost loop, from the one 'x' that it had? */
static int vnextval (const VC *V, VR r, VR x) {
  int s;
  if (VLOOP == 0) return 0;
  for (s = 0; s < V->top; s++)
    if (V->st.s[s].raw == r && V->loops[VLOOP].phiof[s] == x) return 1;
  return 0;
}

static VR vintarith (VC *V, int op, VR a, VR b) {
  lua_Integer ka, kb;
  VR x, y;
  if (op == VO_ADD || op == VO_SUB) {  /* constants last */
    x = vbase(V, a, &ka); y = vbase(V, b, &kb);
    if (x && y && x != y && VI(x)->op == VO_PHI && VI(y)->op == VO_PHI &&
        VI(x)->block == VI(y)->block) {  /* (it is made anyway, and seldom part of an index) */
      if (ka && vnextval(V, a, x)) { x = a; ka = 0; }
      if (kb && vnextval(V, b, y)) { y = b; kb = 0; }
    }
    ka = (op == VO_ADD) ? intop(+, ka, kb) : intop(-, ka, kb);
    if (y == 0) return x == 0 ? vconstint(V, ka) : vaddk(V, x, ka);
    if (x == 0) {
      if (op == VO_ADD) return vaddk(V, y, ka);
      return vaddk(V, PURE(VO_NEG, TY_INT, y, 0, 0), ka);
    }
    if (op == VO_ADD && x < y) VSWAP(x, y);
    return vaddk(V, PURE(op, TY_INT, x, y, 0), ka);
  }
  if (ISK(a) && ISK(b)) {
    ka = KINT(a); kb = KINT(b);
    switch (op) {
      case VO_MUL: return vconstint(V, intop(*, ka, kb));
      case VO_BAND: return vconstint(V, intop(&, ka, kb));
      case VO_BOR: return vconstint(V, intop(|, ka, kb));
      case VO_BXOR: return vconstint(V, intop(^, ka, kb));
      default: break;
    }
  }
  if (op == VO_SHL || op == VO_SHR) {  /* (by a constant: 0 to 63) */
    if (!ISK(b)) return PURE(op, TY_INT, a, b, 0);
    if ((kb = KINT(b)) < 0) { op = op == VO_SHL ? VO_SHR : VO_SHL; kb = intop(-, 0, kb); }
    if (l_castS2U(kb) > 63) return vconstint(V, 0);
    return PURE(op, TY_INT, a, 0, (int)kb);
  }
  if (op == VO_MOD || op == VO_IDIV) {
    if (ISK(b) && KINT(b) <= 0) { V->R->why = "v:divisor"; return 1; }
    if (!ISK(b)) PURE(VO_NZ, 0, b, 0, 0);
  }
  else if (ISK(a) || (a < b && !ISK(b))) VSWAP(a, b);
  if (op == VO_MUL && ISK(b) && KINT(b) == 1) return a;
  return PURE(op, TY_INT, a, b, 0);
}

/* 'r', which is no nil where it is used now (a check) */
VR vsome (VC *V, VR r) {
  if (VI(r)->ty != TY_OPT) return r;
  PURE(VO_IS, TY_INT, VI(r)->b, vconstint(V, 1), 0);
  return vsettle(V, r, 1);
}

static VR vtoflt (VC *V, VR r) {
  if (VI(r)->ty == TY_FLT) return r;
  if (VI(r)->ty == TY_MIX) return VI(r)->a;
  if (ISK(r)) return vconstflt(V, cast_num(KINT(r)));
  return PURE(VO_I2F, TY_FLT, r, 0, 0);
}

/* the same, for what an integer that is no float would change */
static VR vtoexact (VC *V, VR r) {
  int mix = VI(r)->ty == TY_MIX;
  r = vtoflt(V, r);
  if (mix && !ISK(r)) VOLD(r)->exact = 1;
  return r;
}

/* a number as an integer of the same value (a check) */
static VR vtoint (VC *V, VR r) {
  lua_Integer n;
  if (VI(r)->ty == TY_INT) return r;
  if (ISK(r)) {
    if (luaV_flttointeger(knum(V, r), &n, F2Ieq)) return vconstint(V, n);
    V->R->why = "v:no integer"; return 1;
  }
  if (VI(r)->op == VO_IDIV && VI(r)->ty == TY_FLT && ISK(VI(r)->b) && knum(V, VI(r)->b) == 1)
    return vemit(V, VO_LIBX, TY_INT, VI(r)->a, 0, 0, VL_FLOOR, -1, 0);
  return vemit(V, VO_LIBX, TY_INT, vtoexact(V, r), 0, 0, VL_TOI, -1, 0);
}

/* a number as a float of the same value, and in 'tag' if it is an integer.  A check
   for that goes to the end of the way 'q', which is at 'pc' */
VR vfloatof (VC *V, VR r, VState *q, int pc, VR *tag) {
  VState st;
  int at = V->pc;
  if (VI(r)->ty == TY_MIX) *tag = VI(r)->b;
  else *tag = vconstint(V, VI(r)->ty == TY_INT ? LUA_VNUMINT : LUA_VNUMFLT);
  if (VI(r)->ty != TY_INT) return vtoflt(V, r);
  if (ISK(r)) {
    if (!fitsf(KINT(r))) V->R->why = "v:types";
    return vtoflt(V, r);
  }
  st = V->st; V->st = *q; V->pc = pc;
  PURE(VO_FIT, TY_INT, r, 0, 0);
  r = vtoflt(V, r);
  *q = V->st; V->pc = at;
  if (q != &V->st) V->st = st;
  return r;
}

/* a number of either type is a float here (a check) */
static VR vonlyflt (VC *V, VR r) {
  if (VI(r)->ty != TY_MIX) return r;
  PURE(VO_IS, TY_INT, VI(r)->b, vconstint(V, LUA_VNUMFLT), 0);
  return VI(r)->a;
}

/* The number 'r' as a constant, or itself.  One in an outer variable, which no loop
   here changes ('local BASE = 1000' before the function), becomes one as a divisor
   ('want'), after a check before the loops; then it is one elsewhere, too */
static VR vouter (VC *V, VR r, int want) {
  const TValue *o = (const TValue *)V->example[r];
  VR k;
  if (ISK(r) || VI(r)->ty != TY_INT || o == NULL) return r;
  for (k = V->chain[VO_IS]; k; k = VI(k)->prev)
    if (VI(k)->a == r && VI(k)->k == 0 && vdom(V, VI(k)->block, V->st.block)) return VI(k)->b;
  if (!want || !VLOOP || V->blocks[VI(r)->block].loop || !ttisinteger(o) || ivalue(o) <= 0 ||
      (VFAILED & FAILED_OTHER)) return r;
  k = vconstint(V, ivalue(o));
  PURE(VO_IS, TY_INT, r, k, 0);
  return k;
}

/* are both numbers? */
static int vnumbers (VC *V, VR a, VR b) {
  if (!ISNUM(a)) vwant(V, a, ISNUM(b) && VI(b)->ty == TY_INT ? TY_INT : TY_FLT);
  if (!ISNUM(b)) vwant(V, b, ISNUM(a) && VI(a)->ty == TY_INT ? TY_INT : TY_FLT);
  VDECIDED(a); VDECIDED(b);
  return ISNUM(a) && ISNUM(b);
}

/* the largest that the number 'r' may be, but for its sign, where it is an integer and is
   made of few items: a VO_ITEMN has none above this (with VO_FIT for what 'vcarrynum'
   takes for one) */
#define VMAXITEM	0x1p50
static double vlargest (VC *V, VR r, int depth) {
  const VIns *i = VI(r);
  double a, b;
  if (ISK(r)) return l_mathop(fabs)(knum(V, r));
  if (i->op == VO_ITEMN) {
    VOLD(r)->exact = 1;
    return VMAXITEM;
  }
  if (depth == 0 || i->op < VO_ADD || i->op > VO_MUL) return HUGE_VAL;
  a = vlargest(V, i->a, depth - 1); b = vlargest(V, i->b, depth - 1);
  return i->op == VO_MUL ? a * b : a + b;
}

static VR varith (VC *V, int op, VR a, VR b);

/* the same where the result may be an integer or a float: as floats, only where the float is
   the same number.  (Or'ed, the tags are that of an integer if both are) */
static VR vmixarith (VC *V, int op, VR a, VR b) {
  VR ta, tb, f;
  a = vfloatof(V, a, &V->st, V->pc, &ta);
  b = vfloatof(V, b, &V->st, V->pc, &tb);
  if (V->R->why) return 1;
  f = varith(V, op, a, b);
  if (ta == vconstint(V, LUA_VNUMINT)) ta = tb;
  else if (tb != vconstint(V, LUA_VNUMINT) && ta != tb) ta = vintarith(V, VO_BOR, ta, tb);
  if (op == VO_MOD || op == VO_IDIV ||  /* (a NaN or -0.0) */
      (op == VO_MUL && !(ISK(a) && knum(V, a) > 0) && !(ISK(b) && knum(V, b) > 0)))
    f = PURE(VO_FIX, TY_FLT, f, ta, 0);
  else if (vlargest(V, f, 4) >= 0x1p53)  /* (2^53 + 1 would be that, too) */
    PURE(VO_FIT, TY_FLT, f, ta, 0);
  return PURE(VO_NUM, TY_MIX, f, ta, 0);
}

/* 'a op b' of two numbers */
static VR varith (VC *V, int op, VR a, VR b) {
  if (V->R->why) return 1;
  if (!vnumbers(V, a, b)) { V->R->why = "v:operand"; return 1; }
  a = vouter(V, a, 0);
  b = vouter(V, b, op == VO_DIV || op == VO_MOD || op == VO_IDIV);
  if (VI(a)->ty == TY_INT && VI(b)->ty == TY_INT && op != VO_DIV)
    return vintarith(V, op, a, b);
  if (op > VO_IDIV) {
    a = vtoint(V, a); b = vtoint(V, b);
    return V->R->why ? 1 : vintarith(V, op, a, b);
  }
  if (op != VO_DIV && VI(a)->ty != TY_FLT && VI(b)->ty != TY_FLT)
    return vmixarith(V, op, a, b);
  a = vtoflt(V, a); b = vtoflt(V, b);
  if (op == VO_MOD) return PURE(VO_LIB, TY_FLT, a, b, VL_MOD);
  if ((op == VO_ADD || op == VO_MUL) && ISK(a) && knum(V, a) == knum(V, a))
    VSWAP(a, b);  /* (else the order counts: the sign of a NaN) */
  return PURE(op, TY_FLT, a, b, 0);
}
