/*
** $Id: ljit_v_table.c $
** The region compiler (ljit_v.h): arrays, fields and upvalues
** See Copyright Notice in lua.h
**
** Each access has three steps:
**   1. where: the PLACE of an item ('vitemat'), a field ('vfieldplace': as in the table
**      that was seen, with a check that this one is laid out like it) or an upvalue;
**   2. what: a check that the value there has the type that was seen ('vitemchk' for all
**      items of a loop at once or for one, 'vcheckat' for the others);
**   3. 'vreadat' or 'vwriteat', which need that check: it is the place's 'guard'.
** What had other layouts is searched by its name ('vfound'), and what had several types
** goes by way of a slot, with its tag ('vany', 'vsetany').
**   Memory is of several kinds (VK_*), and the state has a version of each: a load of
** the same place in the same version is the same value.  A store makes a new version
** of the kinds that it may change ('vwrite', 'vwriteat').
*/


#define UPAT(op,ty,a,k)	vemit(V, op, ty, a, 0, 0, k, VK_UPAT, 0)
#define VTMP	VSPARE	/* the first of these */

static VR vload (VC *V, int ty, VR a, VR b, int k, int mem, VR guard) {
  VR neg = b && ty != TY_BOOL ? PURE(VO_NEG, TY_INT, b, 0, 0) : 0;
  return vemit(V, VO_LOAD, ty, a, b, neg, k, mem, guard);
}

/* the loops around here change this, too: those that did not know it begin again.
   'which': 0: these kinds of memory; 1: these slots of the region's function */
static void vchanges (VC *V, int which, VSet m) {
  int l;
  for (l = VLOOP; l; l = V->loops[l].outer) {
    const VLoop *L = &V->loops[l];
    VRow *w = &V->frames[L->frame].scan->rows[L->row];
    if (L->mem || (m & ~(which ? L->up : L->kill)) == 0) continue;
    if (which) w->up |= m;
    else w->kill |= (uint64_t)m;
    (void)vagain(V, l);
  }
}

/* one that changes something: here, and no exit from before it is good after it */
static VR veffect (VC *V, int op, int ty, VR a, VR b, VR c, int k) {
  VR r;
  VCHECKSUM(V->told = (VR)V->nir);
  r = append(V, op, ty, a, b, c, k, V->st.block);
  vstored(V, r, V->st.snap);
  V->st.snap = 0;
  return r;
}

/* memory of these kinds has changed: its version is 'r' now */
static void vchangedby (VC *V, uint64_t kinds, VR r) {
  int k;
  vchanges(V, 0, kinds);
  for (k = 0; k < 64; k++) if (kinds >> k & 1) V->st.v[k] = r;
}

/* the kinds that tell of a tag of type 'ty' (0: any; TY_MIX: a number) in a table, when it
   becomes 'to' */
static uint64_t vtagkinds (int ty, int to) {
  int num = ISNUMTY(ty) || ty == TY_MIX, tonum = ISNUMTY(to) || to == TY_MIX;
  uint64_t m = VBIT(VK_TAGS);
  if (ty == 0) m |= VBIT(VK_TAGINT) | VBIT(VK_TAGFLT) | VBIT(VK_NUM) | VBIT(VK_OTHER);
  else if (ty != TY_NIL && !num) m |= VBIT(VK_OTHER);
  if (num) {
    if (ty != TY_FLT && to != TY_INT) m |= VBIT(VK_TAG(TY_INT));
    if (ty != TY_INT && to != TY_FLT) m |= VBIT(VK_TAG(TY_FLT));
    if (!tonum) m |= VBIT(VK_NUM) | VBIT(VK_OTHER);
  }
  return m;
}

/* An operation that changes memory.  'mem': the kind of the place that it writes to (W_PLACE:
   'vwriteat' knows what else that changes), or -1: 'vopinfo' says what it changes */
static VR vwrite (VC *V, int op, int ty, VR a, VR b, VR c, VR d, int k, int mem) {
  VR sn = VHASX(op) ? vsnapnow(V) : 0;  /* (after it there is another one) */
  VR r = veffect(V, op, ty, a, b, c, k);
  uint64_t kinds = mem >= 0 ? VBIT(mem) : VBIT(VK_ARR);
  if (vopinfo[op].memory & W_ITEMS)
    kinds |= vtagkinds(0, 0) | VBIT(VK_ITEM(TY_INT)) | VBIT(VK_ITEM(TY_FLT)) |
             VBIT(VK_ITEM(TY_TAB)) | VBIT(VK_KEYS);
  if (op == VO_SET && c) kinds |= VFROM(VK_FIELD0) | VBIT(VK_WORLD);  /* (it may move the nodes) */
  vmust(V, (mem >= 0) == !!(vopinfo[op].memory & W_PLACE), r, "changes other memory");
  VNEW(r)->d = d; VNEW(r)->exit = sn;
  if (mem >= 0) VNEW(r)->mem = V->st.v[mem];
  vchangedby(V, kinds, r);
  return r;
}

/* the kind of memory of a 'ty' at 'P' */
static int vplacemem (const VPlace *P, int ty) {
  return P->kind == VP_ITEM ? ty == TY_MIX ? VK_NUM : VK_ITEM(ty) :
         P->kind == VP_UPV ? ty == TY_MIX ? VK_UPNUM : VK_UPV(ty) :
         P->kind == VP_ANY ? VK_FIELD0 : P->kind;
}

/* where VO_ITEMN and VO_PUTNUM have the number at 'P' */
#define VNUMAT(P)	((P)->kind == VP_ITEM ? -(P)->off / 8 : VFIELD + (P)->off)

static VPlace vitemat (VR arr, VR b, lua_Integer k, const TValue *seen) {
  VPlace P = {arr, b, (int)-k * 8, (int)(k - 1) + (int)sizeof(unsigned), VP_ITEM, seen, 0};
  return P;
}

/* the value at a + off; 'kind': that of its memory, or VP_UPV */
static VPlace vfieldat (VR a, int off, int kind, const TValue *seen) {
  VPlace P = {a, 0, off, off + (int)offsetof(TValue, tt_), kind, seen, 0};
  return P;
}

static VR vputop (VC *V, int op, int ty, const VPlace *P, VR c, VR d, int k, int mem) {
  VR r;
  if (mem >= 0) r = vwrite(V, op, ty, P->base, P->index, c, d, k, mem);
  else {
    r = append(V, op, ty, P->base, P->index, c, k, V->st.block);
    VNEW(r)->d = d;
  }
  vprove(V, r, P->guard);
  return r;
}

/* The stores that put 'v' at 'P', where a 'ty' is; 0: any, or nothing yet.  'mem' -1: no
   exit has to know of them */
static VR vputat (VC *V, const VPlace *P, VR v, int ty, int mem) {
  int to = VI(v)->ty;
  if (to == TY_MIX) return vputop(V, VO_PUTNUM, to, P, VI(v)->b, VI(v)->a, VNUMAT(P), mem);
  if (to == TY_WAYS) return vputop(V, VO_PUTNUM, to, P, v, 0, VNUMAT(P), mem);
  if (to == TY_NIL || to == TY_BOOL) return vputop(V, VO_STAG, to, P, v, 0, P->tagoff, mem);
  vputop(V, VO_STORE, to, P, v, P->index ? PURE(VO_NEG, TY_INT, P->index, 0, 0) : 0, P->off, mem);
  if (to == ty && to != TY_STR) return 0;  /* (strings have two tags) */
  return vputop(V, VO_STAG, to, P, v, 0, P->tagoff, -1);
}

/* 'v' becomes the value at 'P', where one of type 'ty' is (0: any) */
static void vwriteat (VC *V, const VPlace *P, VR v, int ty) {
  int to = VI(v)->ty, up = (P->kind == VP_UPV), item = (P->kind == VP_ITEM);
  uint64_t more = 0;
  VR r = vputat(V, P, v, ty, vplacemem(P, to));
  if (to != ty || to == TY_MIX) vchangedby(V, up ? VBIT(VK_UPTAG) : vtagkinds(ty, to), r);
  if (up || item) {  /* a number may also be read as one of its type, and the reverse */
    if (to == TY_MIX) more = VBIT(vplacemem(P, TY_INT)) | VBIT(vplacemem(P, TY_FLT));
    else if (ISNUMTY(to) || up) more = VBIT(vplacemem(P, TY_MIX));
  }
  else if (ty == 0 || (ty == TY_NIL) != (to == TY_NIL)) more = VBIT(VK_KEYS);
  if (P->kind == VP_ANY) more |= VFROM(VK_FIELD0);
  if (more) vchangedby(V, more, vmarker(V));
}

/* the type of the value at 'P', '*ty' being that of the one seen there: what was stored
   last, or else checked (0: any, that is not).  That is its guard then */
static void vcheckat (VC *V, VPlace *P, int *ty) {
  int up = P->kind == VP_UPV;
  VR r = V->st.v[up ? VK_UPTAG : VK_TAGS];
  const VIns *i = VI(r);
  if (i->op == VO_STAG && i->a == P->base && i->b == P->index && i->k == P->tagoff) {
    *ty = i->ty; P->guard = r;
  }
  else if (*ty)
    P->guard = vemit(V, VO_TAG, *ty, P->base, P->index, 0, P->tagoff,
                     up ? VK_UPTAG : VK_TAG(*ty), P->guard);
}

/* 'a' gets the object 'b': what the collector has to know; and more (VB_*) */
static void vbarrier (VC *V, VR a, VR b, int k) {
  int ty = VI(k == VB_WATCH ? a : b)->ty;
  if (ISPTR(ty) && ty != TY_CFN && ty != TY_LUD)
    append(V, VO_BARR, 0, a, b, 0, k, V->st.block);
}

/* 't' has the keys of the table that was seen, at the same nodes, and no others.
   '*guard': what 't' needs, and then this check */
static int vlayout (VC *V, VR t, VR *guard) {
  Table *h = vtable(V, t);
  int id = 0;
  if (ISFRESH(t)) return 1;
  if (h == NULL || (!isdummy(h) && (id = luaJ_givelid(V->R->L, h)) == 0))
    return fail(V->R, "v:layout");
  if (id) *guard = WORLDG(VO_LID, 0, t, 0, id, *guard);
  else *guard = PURE(VO_IS, 0, WORLDG(VO_PTR, TY_INT, t, 0, (int)offsetof(Table, node), *guard),
                     vconstptr(V, h->node), 0);
  return 1;
}

/* the metatable of 't', or 0 if there is none; '*guard': the check for that */
static VR vmeta (VC *V, VR t, VR *guard) {
  Table *h = vtable(V, t);
  VR m;
  *guard = 0;
  if (ISFRESH(t) && VI(t)->d == V->st.v[VK_WORLD]) return VI(t)->c;  /* (as it was
                                              set on this way, and in this turn) */
  m = METAOF(t);
  if (h == NULL || h->metatable == NULL) *guard = PURE(VO_IS, 0, m, vconstint(V, 0), 0);
  else { *guard = PURE(VO_NZ, 0, m, 0, 0); vexis(V, m, h->metatable); }
  return h && h->metatable ? m : 0;
}

/* the field 'key' of the table that was seen.  One that is absent is so in all tables of
   that layout; but not when the collector made a key dead (it had no value) */
static const TValue *vseenkey (VC *V, Table *h, const TString *key) {
  const TValue *o = luaH_Hgetshortstr(h, (TString *)(uintptr_t)key);
  unsigned i;
  if (isabstkey(o) && !isdummy(h))
    for (i = 0; i < sizenode(h); i++)
      if (keyisdead(gnode(h, i))) V->R->why = "v:dead key";
  return o;
}

/* the metatable 'm' (0: none) has no metamethod 'e'.  One with too many keys for a layout
   says so by its 'flags', where any new key clears that */
static void vhasnt (VC *V, VR m, TMS e, VR guard) {
  Table *h = vtable(V, m);
  if (m && h && e <= TM_EQ && !isdummy(h) && luaJ_givelid(V->R->L, h) == 0) {
    if (gfasttm(G(V->R->L), h, e) != NULL) V->R->why = "v:metamethod";  /* (it sets them) */
    else {
      VR f = vemit(V, VO_BYTE, TY_INT, m, vconstint(V, (int)offsetof(Table, flags)), 0, 0,
                   VK_TAGS, guard);
      PURE(VO_NZ, 0, vintarith(V, VO_BAND, f, vconstint(V, 1 << e)), 0, 0);
    }
  }
  else if (m && vlayout(V, m, &guard) && !isabstkey(vseenkey(V, vtable(V, m), VEVENT(V, e))))
    V->R->why = "v:metamethod";
}

static void vnometa (VC *V, VR t, TMS e) {  /* and 't' */
  VR guard, m;
  if (V->raw) return;
  m = vmeta(V, t, &guard);
  vhasnt(V, m, e, guard);
}

/* the number of either type at 'P', from memory */
static VR vloadnum (VC *V, const VPlace *P) {
  int mem = vplacemem(P, TY_MIX), k = VNUMAT(P);
  VR r = vemit(V, VO_ITEMN, TY_FLT, P->base, P->index, 0, k, mem, P->guard);
  VR tag = vemit(V, VO_ITEMT, TY_INT, P->base, P->index, 0,
                 P->kind == VP_ITEM ? P->tagoff : k, mem, P->guard);
  if (VI(tag)->d && VI(tag)->d != r) VOLD(r)->exact = 1;
  else VOLD(tag)->d = r;  /* (who needs the tag needs the integer) */
  return PURE(VO_NUM, TY_MIX, r, tag, 0);
}

/* the same, which may just have been written */
static VR vnumberat (VC *V, const VPlace *P) {
  VR m = P->kind == VP_ITEM ? 0 : V->st.v[vplacemem(P, TY_MIX)];
  for (; VI(m)->op == VO_STORE || VI(m)->op == VO_PUTNUM; m = VI(m)->mem) {
    const VIns *i = VI(m);
    int put = (i->op == VO_PUTNUM);
    if (i->b != 0) break;
    if (i->k - (put ? VFIELD : 0) != P->off) continue;
    if (i->a != P->base || (!put && !ISNUM(i->c))) break;
    return put ? PURE(VO_NUM, TY_MIX, i->d, i->c, 0) : i->c;
  }
  return vloadnum(V, P);
}

/* the value of type 'ty' at 'P', whose tag was checked: 'P->guard' */
static VR vreadat (VC *V, const VPlace *P, int ty) {
  const TValue *o = P->seen;
  VR r;
  if (ty == TY_NIL) return vconstbits(V, TY_NIL, 0);
  if (ty == TY_MIX) return vnumberat(V, P);
  r = vload(V, ty, P->base, P->index, ty == TY_BOOL ? P->tagoff : P->off, vplacemem(P, ty),
            P->guard);
  if (o && V->example[r] == NULL && vtypeof(o) == ty) vexof(V, r, o);
  return r;
}

/* a counted loop around where 'x' is the index, or that plus ('*sub' -1: minus)
   something that it does not change ('*inv'), or 0 */
static int vinduct (VC *V, VR x, VR *inv, int *sub) {
  const VIns *i = VI(x);
  int l;
  *inv = 0; *sub = 1;
  for (l = VLOOP; l; l = V->loops[l].outer) {
    const VLoop *L = &V->loops[l];
    if (L->a < 0 || L->left) continue;
    if (L->index == 0) continue;
    if (L->index == x) return l;
    if ((i->op != VO_ADD && i->op != VO_SUB) || ISK(i->b)) continue;
    if (i->a == L->index && i->op == VO_ADD && vdom(V, VI(i->b)->block, L->pre)) {
      *inv = i->b; return l;
    }
    if (i->b == L->index && vdom(V, VI(i->a)->block, L->pre)) {
      if (i->op == VO_SUB) *sub = -1;
      *inv = i->a; return l;
    }
  }
  return 0;
}

/* does a loop from the current one to 'l' change memory of kind 'mem'? */
static int vkills (const VC *V, int l, int mem) {
  int j;
  for (j = VLOOP; j; j = V->loops[j].outer) {
    if (V->loops[j].kill >> mem & 1) return 1;
    if (j == l) break;
  }
  return 0;
}

/* what is index + k in the first turn of 'L', see 'vinduct', is the result plus 'kf' */
static VR vfirst (VC *V, const VLoop *L, VR inv, int sub, lua_Integer k, int *kf) {
  VR from = inv == 0 ? L->init : vintarith(V, sub > 0 ? VO_ADD : VO_SUB, inv, L->init);
  from = vbase(V, vaddk(V, from, k), &k);
  if (k > 128 || k < -127) { from = vaddk(V, from, k); k = 0; }
  *kf = (int)k;
  return from;
}

/* the item 'P' of table 't' exists and has type '*pty': its guard */
static void vitemchk (VC *V, VR t, VPlace *P, int *pty) {
  VR inv, b = P->index;
  lua_Integer k = -P->off / 8;
  int ty = *pty, sub, l = b ? vinduct(V, b, &inv, &sub) : 0;
  VR in;
  if (VFAILED & FAILED_EARLY) l = 0;
  if (l && vdom(V, VI(t)->block, V->loops[l].pre) &&
      !vkills(V, l, VK_TAG(ty))) {  /* all of the loop at once */
    VLoop *L = &V->loops[l];
    VState st = V->st;
    VR from;
    int kf;
    const VFrame *F = &V->frames[L->frame];
    if (L->run == ty && L->tab == t && inv == 0 && k == 0 &&  /* counted, and as they were */
        F->seen[L->row].at.tver == L->in.v[VK_TAG(ty)]) {
      P->guard = vhere(V, L->first); return;
    }
    V->st = L->in;
    from = vfirst(V, L, inv, sub, k, &kf);
    P->guard = vemit(V, VO_ALL, ty, t, from, L->count, VALLK(kf, sub * L->step), VK_TAG(ty), 0);
    V->st = st;
    return;
  }
  P->guard = in = WORLD(VO_BOUND, 0, t, b, (int)k - 1);
  vcheckat(V, P, pty);
  if (!vdom(V, VI(in)->block, VI(P->guard)->block)) P->guard = in;  /* (the later one) */
}

static VR vanyfield (VC *V, VR t, VR i);
static void vsetany (VC *V, VR t, VR b, VR name, int k, VR v);

/* (that of an example, 'vreal', has the tag of its type, but maybe no object) */
static void vrawcopy (TValue *o, const TValue *from) {
  o->value_ = from->value_; settt_(o, rawtt(from));
}

/* what table 'h' has at 'k' */
static void vrawget (const Table *h, const TValue *k, TValue *o) {
  Table *t = (Table *)(uintptr_t)h;
  if (ttisshrstring(k)) vrawcopy(o, luaH_Hgetshortstr(t, tsvalue(k)));
  else luaH_get(t, k, o);
}

/* did a value of any type have several types at this instruction? */
static int vseveral (VC *V) {
  const TRFact *f = vfactat(V, siteof(VF->code + V->pc, AT_OPERAND));
  return f && f->level > LEVEL_SEEN;
}

/* 'r' as a value of any type, in a spare slot */
static VR vways (VC *V, VR r) {
  int ty;
  if (VI(r)->ty == TY_WAYS) return r;
  VDECIDED(r);
  if (VISOBJ(r)) r = vreal(V, r);
  ty = VI(r)->ty;
  return vanyin(V, vtospare(V, r, V->st.block), ty < TY_OPT ? ty : TY_NIL, V->st.block);
}

/* the object seen as 'r', or NULL.  (A C function has none, only its address) */
static GCObject *vseenobj (VC *V, VR r) {
  int ty = VI(r)->ty == TY_WAYS ? V->itemty[r] : VI(r)->ty;
  return ISPTR(ty) && ty != TY_LUD && ty != TY_CFN ? (GCObject *)V->example[r] : NULL;
}

/* t[i], where i is a string or an object; 'v': the value to be stored, or 0 */
static VR vkeyed (VC *V, VR t, VR i, VR v) {
  const TRFact *f = VFACT;
  Table *h = vtable(V, t);
  int ty = VI(i)->ty;
  GCObject *obj;
  VR r;
  VPlace P;
  TValue key, o;
  if (!ISPTR(ty) || ty == TY_LUD || ty == TY_CFN) i = vways(V, i);
  obj = VI(i)->ty != TY_WAYS ? vseenobj(V, i) : NULL;
  setnilvalue(&o);  /* (absent, or not known) */
  if (h && obj) {
    setgcovalue(V->R->L, &key, obj);
    if (ttisshrstring(&key) && ISK(i)) return vnamed(V, t, tsvalue(&key), v, 0);
    vrawget(h, &key, &o);
  }
  ty = vtypeof(&o);
  if (f || h == NULL || obj == NULL || ttislngstring(&key) || ty == 0 ||
      (v ? VI(v)->ty != ty || ty > TY_FLT : ty == TY_NIL)) {
    if (v == 0) return vanyfield(V, t, i);
    vsetany(V, t, 0, i, 0, v);
    return 0;
  }
  P = vfieldat(WORLD(VO_FIND, TY_TAB, t, i, 0), 0, VP_ANY, &o);
  vcheckat(V, &P, &ty);
  if (V->R->why) return 1;
  if (v == 0) {  /* (it stays here) */
    if (ty == TY_NIL) return vconstbits(V, TY_NIL, 0);
    r = append(V, VO_LOAD, ty, P.base, 0, 0, ty == TY_BOOL ? P.tagoff : 0, V->st.block);
    vprove(V, r, P.guard);
    vexof(V, r, &o);
    return r;
  }
  vwriteat(V, &P, v, ty);
  return 0;
}

/* the item of a table that was seen */
static int vseen (VC *V, VR t, lua_Integer k, TValue *o) {
  Table *h = vtable(V, t);
  if (h == NULL || h->asize == 0) return 0;
  if (l_castS2U(k) - 1u >= h->asize || tagisempty(*getArrTag(h, k - 1))) k = 1;
  if (tagisempty(*getArrTag(h, k - 1))) return 0;
  farr2val(h, k - 1, *getArrTag(h, k - 1), o);
  return vtypeof(o);
}

int vistab (VC *V, VR r) {
  if (VI(r)->ty != TY_TAB) vwant(V, r, TY_TAB);
  return VI(r)->ty == TY_TAB || fail(V->R, "v:no table");
}

/* what is in slot 'at' (as k >> 2 of a VO_TMP), a 'ty', left there by 'g': read in 'block' */
VR vtmp (VC *V, VR g, int at, int ty, VR sn, int block) {
  VR r = appendx(V, VO_TMP, ty == TY_MIX ? TY_FLT : ty, g, 0, 0,
                 at << 2 | (ty == TY_MIX), block, sn);
  if (ty == TY_NIL) return vconstbits(V, TY_NIL, 0);
  if (ty != TY_MIX) return r;
  g = append(V, VO_TMPI, TY_INT, g, 0, 0, at << 2, block);
  return append(V, VO_NUM, TY_MIX, r, g, 0, 0, block);
}

/* the memory that tells what field 'key' of a table and all that it leads to is */
static uint64_t vlookups (VC *V, const TString *key) {
  const uint64_t ups = VBIT(VK_UPNUM) | VBIT(VK_UPTAG) | VBIT(VK_UPAT) | (uint64_t)7 << VK_UPV(1);
  return ((VBIT(VK_FIELD0) - 1) & ~ups) | VBIT(vfieldkind(V, key)) |
         VBIT(vfieldkind(V, VEVENT(V, TM_INDEX)));
}

/* the item b + k of 't' of type 'ty', or that with the key 'name', wherever it is: by
   way of a slot */
static VR vany (VC *V, VR t, VR b, VR name, int k, int ty) {
  const TString *key = name && ISK(name) && VI(name)->ty == TY_STR ?
                       (const TString *)V->example[name] : NULL;
  int at = key && strisshr(key) ?  /* (a long one may be there twice) */
           vearliest(V, VO_GET, t, name, 0, vlookups(V, key), 0) : V->st.block;
  VR sn = (at == V->st.block) ? vsnapnow(V) : V->blocks[at].snap;
  VR g = appendx(V, VO_GET, 0, t, b, name, k, at, sn), r;
  vnewspare(V, 0);
  if (ty == TY_WAYS) {  /* (it stays, so in a slot of its own) */
    int to = vnewspare(V, 1);
    if (to == 0) return 1;
    VNEW(g)->d = (VR)to;
    return vanyin(V, to, 0, V->st.block);  /* (here: checks of its type stay on their ways) */
  }
  if (ty >= TY_OPT) {  /* that, or a nil */
    r = appendx(V, VO_TMP, ty -= TY_OPT, g, 0, 0, 2, at, sn);
    g = appendx(V, VO_TMPIS, TY_INT, g, 0, 0, ty, at, sn);
    return append(V, VO_OPT, TY_OPT, r, g, 0, 0, at);
  }
  return vtmp(V, g, 0, ty, sn, at);
}

/* that item becomes 'v', by way of a slot, too */
static void vsetany (VC *V, VR t, VR b, VR name, int k, VR v) {
  int mix = VI(v)->ty == TY_MIX;
  (void)vsnapnow(V);  /* (it may make values, and they come before the VO_PUT) */
  vnewspare(V, 0);
  append(V, VO_PUT, 0, mix ? VI(v)->a : v, 0, 0, VTMP, V->st.block);
  if (mix) append(V, VO_PUT, 0, VI(v)->b, 0, 0, VTAGOF | VTMP, V->st.block);
  vwrite(V, VO_SET, 0, t, b, name, 0, k, -1);
}

/* the item b + k of 't' becomes 'v'; 'ty': what was there, TY_NIL: that or nil, or
   it may be the item after the last one */
static void vputitem (VC *V, VR t, VR b, lua_Integer k, VR v, int ty) {
  int vt = VI(v)->ty;
  VPlace P;
  if ((VFAILED & FAILED_PLACE) || VLEVEL > LEVEL_SEEN) {
    vsetany(V, t, b, 0, (int)k, v);
    return;
  }
  if (ty == TY_NIL) {
    vnometa(V, t, TM_NEWINDEX);
    if (vt == TY_NIL) { WORLD(VO_BOUND, 0, t, b, (int)k - 1); ty = 0; }
    else {
      vislike(V, t, vt);
      vwrite(V, VO_GROW, ISNUM(v) ? TY_MIX : vt, t, b, 0, 0, (int)k - 1, -1);
      if (ISNUM(v)) ty = TY_MIX;
      else if (vt != TY_TAB && vt != TY_STR && vt != TY_BOOL) ty = 0;  /* (variants) */
    }
    P = vitemat(ARRAYOF(t), b, k, NULL);
  }
  else {
    P = vitemat(ARRAYOF(t), b, k, NULL);
    vitemchk(V, t, &P, &ty);
    if (ty == TY_NIL) vnometa(V, t, TM_NEWINDEX);
  }                                                   /* (a nil was just stored) */
  if (V->R->why) return;
  vbarrier(V, t, v, VB_TABLE);
  vwriteat(V, &P, v, ty);
}

/* does table 't' have no item at the index 'b' + 'k' of the next turn of the region's
   loop?  Then its turns append items */
static int vappends (const VC *V, VR t, VR b, lua_Integer k) {
  const VLoop *L = &V->loops[VLOOP];
  const Table *h = vtable(V, t);
  const TValue *o = s2v(V->R->base + (L->a < 0 ? 0 : L->a));
  if (V->frame || !VLOOP || L->outer || L->a < 0 || L->index != b || h == NULL ||
      !ttisinteger(o) || ivalue(o) <= 0 || !ttisinteger(o + 1) || !ttisinteger(o + 2)) return 0;
  k = intop(+, k - 1, intop(+, ivalue(o + 1), ivalue(o + 2)));
  return l_castS2U(k) >= h->asize || tagisempty(*getArrTag(h, k));
}

/* '*o' is a value of type 'ty' (0: any but nil) that the table which was seen as 't' has
   anywhere, or nil.  Its type, or 0 */
static int vsuchitem (VC *V, VR t, int ty, TValue *o) {
  const Table *h = vtable(V, t);
  int i, is, n = h == NULL || isdummy(h) ? 0 : (int)sizenode(h);
  for (i = 1; h != NULL && i <= 64 && i <= (int)h->asize; i++)
    if ((is = vseen(V, t, i, o)) != 0 && (is == ty || ty == 0)) return is;
  for (i = 0; i < 64 && i < n; i++) {
    vrawcopy(o, gval(gnode(h, i)));
    if ((is = vtypeof(o)) != TY_NIL && (is == ty || ty == 0)) return is;
  }
  setnilvalue(o);
  return 0;
}

/* the type to read a value as that had the types 'seen': the one, TY_MIX, TY_OPT + the
   one, or TY_WAYS; 0: none was seen */
static int vonetype (int seen) {
  int some = seen & ~(1 << TY_NIL | 1 << TY_POS), ty;
  if (some == 0) return seen ? TY_NIL : 0;
  if (seen == (1 << TY_INT | 1 << TY_FLT)) return TY_MIX;
  for (ty = 1; some != 1 << ty; ty++) if (ty == TY_NIL) return TY_WAYS;
  return some == seen ? ty : ty <= TY_TAB ? TY_OPT + ty : TY_WAYS;
}

/* the type that the item b + k of 't' has, or 'store': had, as far as is known (0: not);
   '*o': it, or one like it */
static int vitemtype (VC *V, VR t, VR b, lua_Integer k, int store, TValue *o) {
  const TRFact *f = VFACT;
  VR inv;
  int ty, sub;
  setnilvalue(o);
  if (f && f->tag) ty = vtagtype((int)f->tag);
  else if ((ty = vseen(V, t, b ? 1 : k, o)) == 0) {
    ty = V->itemty[t];
    if (ty == 0 && !store) ty = vsuchitem(V, t, 0, o);
  }
  else if (store && f == NULL && vappends(V, t, b, k)) ty = 0;
  if (store && ty == 0 && V->read.t == t && V->read.b == b && V->read.k == k)
    ty = V->read.ty;
  ty = vexpect(f, ty);
  if (f && (f->failed & FAILED_FLT) && ty == TY_MIX)
    vislike(V, t, TY_MIX);  /* (integers among floats are anywhere; a float among integers
                               often is only the first item) */
  else if (ISNUMTY(ty) && V->itemty[t] == TY_MIX) ty = TY_MIX;
  if (!store && ty == 0 && f == NULL) {
    ty = vonetype(vtier1saw(VF->scan->p, V->pc));
    if (ty >= TY_NIL) ty = 0;
    if (ty == 0 && b && vinduct(V, b, &inv, &sub))
      ty = TY_FLT;  /* (a table that a loop goes through will have items) */
  }
  return ty;
}

/* the item b + k of 't', which had several types, now 'ty': 'is' by 'vonetype'; '*o': one */
static VR vmanyitem (VC *V, VR t, VR b, lua_Integer k, int is, int ty, TValue *o) {
  VR r = vany(V, t, b, 0, (int)k, is);
  if (is == TY_WAYS) vislike(V, r, ty);
  else if (vtypeof(o) != (ty = is - TY_OPT)) vsuchitem(V, t, ty, o);
  if (vtypeof(o) == ty) vexof(V, is == TY_WAYS ? r : VI(r)->a, o);
  return r;
}

/* the item b + k of 't', of which '*o' is one, as a 'ty' ('vitemtype') */
static VR vgetitem (VC *V, VR t, VR b, lua_Integer k, int ty, TValue *o) {
  const TRFact *f = VFACT;
  int is, seen, failed = f ? f->failed : 0, level = f ? f->level : LEVEL_SEEN;
  VPlace P;
  VR sn;
  if ((failed & FAILED_TYPE) || level > LEVEL_SEEN) {  /* 'types': those that were seen */
    if (ty == TY_MIX && f->tag == 0 && !(f->types & 1 << TY_FLT) &&
        (is = vonetype(vtier1saw(VF->scan->p, V->pc))) > TY_OPT && is < TY_WAYS)
      ty = is - TY_OPT;  /* (it was the nil that failed) */
    seen = vtypesat(V, ty == 0 ? 0 : ty == TY_MIX ? 1 << TY_INT | 1 << TY_FLT : 1 << ty);
    is = vonetype(seen);
    if (level > LEVEL_SEEN && is < TY_OPT) is = TY_WAYS;
    if (is >= TY_OPT) return vmanyitem(V, t, b, k, is, ty, o);
    if (is) ty = is;
  }
  if (ISNUMTY(ty) && (failed & (FAILED_TYPE | FAILED_PLACE)) == FAILED_OTHER) {
    sn = vsnapnow(V);
    return appendx(V, VO_GETA, ty, t, b, 0, (int)k, V->st.block, sn);
  }
  if (ty == 0 || ty == TY_NIL || (failed & FAILED_TYPE) ||
      (!ttisnil(o) && vtable(V, t)->asize == 0))  /* (in the hash part) */
    return vany(V, t, b, 0, (int)k, ty ? ty : TY_FLT);
  P = vitemat(ARRAYOF(t), b, k, o);
  vitemchk(V, t, &P, &ty);
  if (ty == TY_NIL) vnometa(V, t, TM_INDEX);
  return V->R->why ? 1 : vreadat(V, &P, ty);
}

/* may the key 'i', a number or a value of any type, be a float without an integer value? */
static int vfltkey (VC *V, VR i) {
  const TRFact *f = vfactat(V, siteof(VF->code + V->pc, AT_OPERAND));
  lua_Integer n;
  if (VI(i)->ty == TY_INT) return 0;
  if (ISK(i)) return !luaV_flttointeger(knum(V, i), &n, F2Ieq);
  return f != NULL && (f->failed & FAILED_KEY) != 0;
}

/* t[i], or 'v' is stored there */
static VR vitem (VC *V, VR t, VR i, VR v) {
  TValue o;
  lua_Integer k;
  VR b, r;
  int ty;
  if (!ISTAB(t)) return 1;
  if (ISNUM(i) && !vfltkey(V, i)) i = vtoint(V, i);
  if (V->R->why) return 1;
  if (VI(i)->ty != TY_INT) return vkeyed(V, t, i, v);
  b = vbase(V, i, &k);
  if (k > (1 << 27) || k < -(1 << 27)) { V->R->why = "v:index"; return 1; }
  if (v && VI(v)->ty == TY_WAYS) { vsetany(V, t, b, 0, (int)k, v); return 0; }
  ty = vitemtype(V, t, b, k, v != 0, &o);
  if (v) {
    if (ty == 0 || (VFAILED & FAILED_TYPE) || (k == 1 && b && VI(b)->op == VO_LEN))
      ty = TY_NIL;  /* (it was not there once, or never is) */
    else if (ISNUM(v) && ISNUMTY(ty) && VI(v)->ty != ty) ty = TY_MIX;
    vputitem(V, t, b, k, v, ty);
    return 0;
  }
  r = vgetitem(V, t, b, k, ty, &o);
  if (V->R->why || VI(r)->ty >= TY_OPT) return r;  /* (or it had several types) */
  V->read.t = t; V->read.b = b; V->read.k = k; V->read.ty = VI(r)->ty;
  if (V->example[r] == NULL)
    vexof(V, r, &o);  /* (what was just stored there has its own) */
  return r;
}

/* item 'i' of 't', which is there, and nil after that */
static VR vtake (VC *V, VR t, VR i) {
  lua_Integer k;
  VR r = vitem(V, t, i, 0), b = vbase(V, i, &k);
  if (V->R->why || visnil(V, r)) return (VR)!fail(V->R, "v:item type");
  if (VI(r)->ty > TY_NIL) vsetany(V, t, b, 0, (int)k, vconstbits(V, TY_NIL, 0));
  else vputitem(V, t, b, k, vconstbits(V, TY_NIL, 0), VI(r)->ty);
  return r;
}

/* field 'key' of what does not have it, by its metatable 'm' (0: none), which
   'guard' says is there */
static VR vinheritm (VC *V, VR m, const TString *key, VR guard) {
  const TString *ix = VEVENT(V, TM_INDEX);
  if (m && vlayout(V, m, &guard) && !isabstkey(vseenkey(V, vtable(V, m), ix))) {
    m = vnamed(V, m, ix, 0, guard);
    if (V->R->why || VI(m)->ty != TY_TAB || V->deep == VMAXINDEX) {
      if (V->R->why == NULL) V->R->why = "v:__index";
      return 1;
    }
    if (V->again > 0) { V->again--; vexis(V, m, V->like); }
    V->deep++;
    m = vnamed(V, m, key, 0, 0);
    V->deep--;
    return m;
  }
  return vconstbits(V, TY_NIL, 0);
}

/* field 'key' of 't', a 'ty' (TY_OPT + ty: or nil, that is not inherited either), which
   may be in another node each time.  A check that fails leaves the value in the slot VTMP */
static VR vfound (VC *V, VR t, VR key, int ty) {
  int opt = ty >= TY_OPT;
  VR node = WORLD(VO_FIND, TY_TAB, t, key, 0), is = 0, r;
  VPlace P = vfieldat(node, 0, vfieldkind(V, V->example[key]), NULL);
  vnewspare(V, 0);
  if (opt) is = TAGGED(VO_ATIS, TY_INT, node, t, ty -= TY_OPT);
  else {
    P.guard = vemit(V, VO_ATTAG, ty, node, 0, 0, ty, VK_TAG(ty), 0);
  }
  r = vreadat(V, &P, ty);
  if (!opt && ty == TY_TAB) {
    if (r < P.guard || !vdom(V, VI(P.guard)->block, VI(r)->block)) {
      /* loaded before this check, maybe as nil: what is read from it stays behind it */
      VR q = append(V, VO_SOME, TY_TAB, r, 0, 0, 0, V->st.block);
      if (VI(r)->ty == ty) vexis(V, q, V->example[r]);
      r = q;
    }
    vprove(V, r, P.guard);  /* (it may have been loaded as maybe nil, but behind this check) */
  }
  return opt ? append(V, VO_OPT, TY_OPT, r, is, 0, 0, V->st.block) : r;
}

/* the table '*o', or NULL: it is none, or not known */
#define VTABOF(o)	(ttistable(o) && gcvalue(o) != NULL ? hvalue(o) : NULL)

/* what 'key' of 'h' is, there or by its metatables ('*o'); 0: not known */
static int vlookup (VC *V, const Table *h, const TValue *key, TValue *o) {
  int i;
  for (i = 0; h != NULL && i < VMAXINDEX; i++) {
    const TValue *ix;
    setnilvalue(o);
    vrawget(h, key, o);
    if (!ttisnil(o) || h->metatable == NULL) return 1;
    ix = luaH_Hgetshortstr(h->metatable, VEVENT(V, TM_INDEX));
    if (ttisnil(ix)) return 1;
    h = VTABOF(ix);
  }
  return 0;
}

/* the types that fields named 'key' had in this region so far, with those of 'types' */
static int vnametypes (VC *V, const void *key, int types) {
  return V->names[vfieldkind(V, key)].types |= types;
}

/* the types that the field 'key' of 't' has now, a set; '*o': its value in the table
   that was seen, or one like it.  '*has': that table, or what it inherits from, was looked
   at (1), and has the field by its metatable (2) */
static int vfieldtypes (VC *V, VR t, VR key, TValue *o, int *has) {
  const Table *h = vtable(V, t);
  GCObject *ob = vseenobj(V, key);
  int seen = 0, i;
  TValue k;
  setnilvalue(o);
  *has = 0;
  if (h && ob) {
    setgcovalue(V->R->L, &k, ob);
    if ((*has = vlookup(V, h, &k, o)) != 0) seen |= 1 << (ttisnil(o) ? TY_NIL : vtypeof(o));
    if (*has && !ttisnil(o) && ttisshrstring(&k) &&
        isempty(luaH_Hgetshortstr((Table *)(uintptr_t)h, tsvalue(&k)))) *has = 2;
  }
  if (h && !ISK(key) && ttisnil(o)) {  /* what others have there it may have later */
    for (i = 0; i < 64 && i < (int)sizenode(h) && isempty(gval(gnode(h, i))); i++) ;
    if (i < 64 && i < (int)sizenode(h)) {
      vrawcopy(o, gval(gnode(h, i)));
      seen |= 1 << vtypeof(o) | 1 << TY_NIL;
    }
  }
  return seen;
}

/* 'r', which may have several types, is probably one like '*o' */
static VR vanylike (VC *V, VR r, const TValue *o) {
  vexof(V, VI(r)->ty == TY_OPT ? VI(r)->a : r, o);
  if (VI(r)->ty == TY_WAYS) vislike(V, r, vtypeof(o));
  return r;
}

/* field 'key', a string or an object, of tables of more than one layout, or what their
   metatables lead to */
static VR vanyfield (VC *V, VR t, VR key) {
  const TRFact *f = VFACT;
  TValue o;
  int seen, ty, has;
  VR r;
  if (!ISTAB(t)) return 1;
  seen = vtypesat(V, vfieldtypes(V, t, key, &o, &has));
  if (ISK(key) && (ty = vnametypes(V, V->example[key], seen)) && seen == 0)
    seen = vtypesat(V, ty);
  if ((seen & ~(1 << TY_NIL | 1 << TY_POS)) == (1 << TY_INT | 1 << TY_FLT) &&
      f && f->tag && novariant(f->tag) != LUA_TNIL)
    ty = TY_MIX;  /* (only an example had a nil: maybe one for another way) */
  else if ((ty = vonetype(seen)) == 0) ty = TY_FLT;  /* (it will tell) */
  if (seen != 0 && ISK(key) && strisshr((const TString *)V->example[key]) &&
      !(seen >> TY_POS & 1) &&
      ty != TY_NIL && ty != TY_WAYS &&
      (V->example[t] ? has == 1 :
       ty != TY_FN && ty != TY_CFN))  /* (methods are inherited, most often) */
    r = vfound(V, t, key, ty);
  else
    r = vany(V, t, 0, key, 0, ty);
  return vanylike(V, r, &o);
}

/* the same for the field of this instruction, once its layout did not tell */
static VR vanynamed (VC *V, VR t, const TString *key) {
  vretry(V);
  return vanyfield(V, t, vkname(V, key));
}

/* rawget(t, key) of tables of more than one layout, or where 'key' is no string */
static VR vrawany (VC *V, VR t, VR key) {
  const Table *h = vtable(V, t);
  GCObject *ob = vseenobj(V, key);
  TValue o, k;
  int seen, ty;
  VR r;
  setnilvalue(&o);
  if (h && ob) {
    setgcovalue(V->R->L, &k, ob);
    vrawget(h, &k, &o);
    seen = 1 << (ttisnil(&o) ? TY_NIL : vtypeof(&o));
  }
  else seen = vtier1saw(VF->scan->p, V->pc);
  if (VFACT != NULL) seen = vtypesat(V, seen);  /* (only then: one type is much faster) */
  if ((ty = vonetype(seen)) == 0) ty = TY_NIL;  /* (it will tell) */
  r = vany(V, t, 0, VI(key)->ty == TY_STR || VI(key)->ty == TY_INT ? key :
           vways(V, key), VRAW, ty);
  return vanylike(V, r, &o);
}

/* Is field 'key' of 't' read or stored at the place that was seen?  If there were other
   layouts ('f') the key may still be there ('vnamed', VO_KEY), unless that failed, too
   (or did for three keys of 't': its 'moved' counts them), or tier 1 saw it at several
   places (in an inlined function: maybe for other callers); 'any': or else ('f->failed') */
static int vfixed (VC *V, VR t, const TString *key, const TRFact *f, int any) {
  Table *h = vtable(V, t);
  const TValue *o;
  if (h == NULL || ISFRESH(t)) return h != NULL;
  /* what fails here will for its other keys */
  if (f && (f->failed & (FAILED_PLACE | FAILED_EARLY)) &&
      (VI(t)->moved == 0 || ((f->failed & FAILED_PLACE) && VI(t)->moved < 3)))
    VOLD(t)->moved++;
  if ((f && (f->failed & any)) || VI(t)->moved > 2 ||
      (V->frame == 0 && luaJ_t1moved(VF->scan->p, V->pc))) return 0;
  if (!VI(t)->moved) return 1;
  o = vseenkey(V, h, key);
  return V->R->why == NULL && !isempty(o);
}

/* after how many tables that lead on by '__index' does 'h' have 'key'?  Or -1 */
static int vinherits (const VC *V, const Table *h, const TString *key) {
  int n;
  for (n = 0; h != NULL && n < VMAXINDEX; n++) {  /* (NULL: not known) */
    const TValue *o = luaH_Hgetshortstr((Table *)(uintptr_t)h, (TString *)(uintptr_t)key);
    if (!isempty(o)) return n;
    o = fasttm(V->R->L, h->metatable, TM_INDEX);
    if (o == NULL) return -1;
    h = VTABOF(o);
  }
  return -1;
}

/* A layout of the table 't' in register 'b', or of one that it inherits 'key' from, was not as
   in the example, which is that of one way (VO_PHI), or that of the first turn of a loop that
   makes 't' (VO_NEW).  The table that is there now is a better one; but a new table keeps its
   own: as many like it follow as lead to 'key' from the one that is there */
static void vallturns (VC *V, VR t, const TString *key, int b) {
  const TValue *o = frameval(V->R, VF->off + b);
  int isnew = VI(t)->op == VO_NEW, n;
  if ((!isnew && VI(t)->op != VO_PHI) || VI(t)->ty != TY_TAB || !(VFAILED & FAILED_EARLY) ||
      vtypeof(o) != TY_TAB) return;
  if ((n = vinherits(V, hvalue(o), key)) <= 0) return;  /* (a field of its own: no better
                                                           example is needed) */
  if (!isnew) vexis(V, t, hvalue(o));
  V->like = (Table *)V->example[t];
  V->again = n - vinherits(V, V->like, key);
}

/* field 'key' by the layout that was seen, unless that failed twice, or that one does not
   tell (a dead key) */
static VR vgetfield (VC *V, VR t, const TString *key) {
  if (V->R->why || !ISTAB(t)) return 1;
  if (vfixed(V, t, key, VFACT, FAILED_PLACE | FAILED_OTHER) &&
      (VLEVEL == LEVEL_SEEN || ISFRESH(t))) {
    VR r = vnamed(V, t, key, 0, 0);
    if (V->R->why == NULL) return r;
  }
  return vanynamed(V, t, key);
}

/* field 'key' of 't' becomes 'v': at its place, or by its name if that failed.
   (Names of metamethods: tier 1, if so) */
static void vsetfield (VC *V, VR t, const TString *key, VR v) {
  const TRFact *f = VFACT;
  if (V->R->why || !ISTAB(t)) return;
  if (VISEVENT(key) || vfixed(V, t, key, f, FAILED_PLACE)) {
    (void)vnamed(V, t, key, v, 0);
    return;
  }
  if (VISOBJ(v)) v = vreal(V, v);
  if (V->R->why == NULL) vsetany(V, t, 0, vkname(V, key), 0, v);
}

static VR vinherit (VC *V, VR t, const TString *key) {
  VR guard, m = vmeta(V, t, &guard);
  return vinheritm(V, m, key, guard);
}

/* '*P': the place of field 'key' in 't', by the table that was seen, and a check that it is
   that; the absent key as 'P->seen': 't' does not have it.  'guard': what 't' needs */
static int vfieldplace (VC *V, VR t, const TString *key, VR guard, VPlace *P) {
  Table *h = vtable(V, t);
  const TValue *o;
  if (h != NULL && !isabstkey(o = vseenkey(V, h, key)) && !ISFRESH(t) &&
      (const char *)o - (const char *)h->node < 1 << 24 &&  /* ('nodenc') */
      (VI(t)->moved || (VFAILED & FAILED_EARLY) || luaJ_givelid(V->R->L, h) == 0))
    guard = WORLDG(VO_KEY, 0, t, vkname(V, key), (int)BARE(nodenc(h, o)), guard);
  else if (!vlayout(V, t, &guard)) return 0;
  else o = vseenkey(V, h, key);
  if (V->R->why) return 0;
  *P = vfieldat(0, 0, vfieldkind(V, key), o);
  P->guard = guard;
  if (!isabstkey(o)) {
    P->base = WORLDG(VO_PTR, TY_TAB, t, 0, (int)offsetof(Table, node), guard);
    P->off = (int)((const char *)o - (const char *)h->node);
    P->tagoff = P->off + (int)offsetof(TValue, tt_);
  }
  return 1;
}

/* 'v' becomes the field at 'P' of 't', where a 'ty' is (0: any) */
static void vputfield (VC *V, VR t, const VPlace *P, VR v, int ty) {
  if (ty == TY_NIL || ty == 0)
    vnometa(V, t, TM_NEWINDEX);
  if (!ISNUMTY(ty) && ty != TY_MIX && ty != TY_STR && ty != TY_BOOL)  /* a method, or none,
                                                                         was there */
    vbarrier(V, t, 0, VB_WATCH);
  vbarrier(V, t, v, VB_TABLE);
  if (ty != TY_MIX || P->off >= VFIELD / 2) v = vonlyflt(V, v);
  vwriteat(V, P, v, ty);
}

/* The type to expect of field 'key' of 't', which has nil in the table that was seen.  If that is
   the model of a table made here, the nil is what it was made with, and what was stored there
   since then is not known, but its type is probably that of the other fields of this name */
static int vstoredty (VC *V, VR t, const TString *key) {
  const Table *h = vtable(V, t);
  int ty;
  VR r;
  if (ISFRESH(t)) return TY_NIL;
  for (r = V->chain[VO_NEW]; r && V->example[r] != h; r = VI(r)->prev) ;
  ty = r ? vonetype(vnametypes(V, key, 0) & ~(1 << TY_NIL)) : 0;
  return ty != 0 && ty < TY_OPT ? ty : TY_NIL;
}

/* field 'key' of table 't': loaded, or 'v' is stored.  'guard': what 't' needs */
VR vnamed (VC *V, VR t, const TString *key, VR v, VR guard) {
  const TRFact *f = VFACT;
  const int nums = 1 << TY_INT | 1 << TY_FLT;
  int ty, seen, meta = VISEVENT(key);
  VPlace P;
  if (!ISTAB(t)) return 1;
  if (v && meta) V->R->why = "v:metamethod";
  if (V->R->why) return 1;
  if (v && VI(v)->ty == TY_WAYS) {
    vsetany(V, t, 0, vkname(V, key), 0, v);
    return 0;
  }
  if (!vfieldplace(V, t, key, guard, &P)) return 1;
  ty = ttisnil(P.seen) ? TY_NIL : vtypeof(P.seen);
  if (ty == 0 || (ty == TY_NIL && meta) || (v && isabstkey(P.seen))) {
    V->R->why = "v:field"; return 1;
  }
  if (isabstkey(P.seen)) return vinherit(V, t, key);
  seen = f && ISNUMTY(ty) && (f->failed & FAILED_INT) ? nums : 1 << ty;
  seen = vnametypes(V, key, seen);  /* (integers at first, and then floats: most often in
                                       the fields of this name everywhere) */
  if (ty == TY_NIL && !meta) ty = vstoredty(V, t, key);
  if (!ISFRESH(t)) {
    if (v && f && ((f->failed & FAILED_OTHER) || f->level > LEVEL_SEEN))
      ty = 0;  /* (it was another each time) */
    else if (P.off < VFIELD / 2)
      ty = (v && VI(v)->ty == TY_MIX && ISNUMTY(ty)) ? TY_MIX :
           vexpect(f, ty);
    if (ISNUMTY(ty) && (seen & nums) == nums && P.off < VFIELD / 2) ty = TY_MIX;
    vcheckat(V, &P, &ty);
    if (v && (ty == 0 || ty == TY_NIL))  /* the key may be dead */
      P.guard = vemit(V, VO_TAG, TY_STR, P.base, 0, 0, P.off + (int)offsetof(Node, u.key_tt),
                      VK_TAGS, P.guard);
  }
  if (v) {
    (void)vnametypes(V, key, VI(v)->ty == TY_MIX ? nums : 1 << VI(v)->ty);
    vputfield(V, t, &P, v, ty);
    return 0;
  }
  if (ty != TY_NIL) return vreadat(V, &P, ty);
  if (!meta) return vinherit(V, t, key);
  V->R->why = "v:field"; return 1;  /* (metamethods are not inherited) */
}

/* field 'key' of table 't', which the table that was seen has, without metamethods */
static VR vrawnamed (VC *V, VR t, const TString *key) {
  VPlace P;
  int ty;
  if (!vfieldplace(V, t, key, 0, &P)) return 1;
  ty = vtypeof(P.seen);
  if (!ISFRESH(t)) {
    if (P.off < VFIELD / 2) ty = vexpect(VFACT, ty);
    vcheckat(V, &P, &ty);
  }
  return vreadat(V, &P, ty);
}

/* is 's' one of the three slots that a 'for' loop around here has for itself?  2: the one of a
   counter's index, which is a variable, too */
int vforslot (const VC *V, int s) {
  int l;
  for (l = VLOOP; l; l = V->loops[l].outer) {
    const VLoop *L = &V->loops[l];
    if (L->own < 0 || s < L->own || s > L->own + 2) continue;
    if (s < L->own + 2) return 1;
    return GET_OPCODE(V->frames[L->frame].code[L->head - 1]) == OP_FORPREP ? 2 : 1;
  }
  return 0;
}

/* the slot of the region's function that upvalue 'n' is, now at 'o', or -1.  When a check
   of that failed: as where the closure is made (each turn of a loop may make one, and
   that of the turn before has its own variables).  What a loop around here or the call that
   led here has in that slot for itself is none: the variable was there before, or comes later */
static int vupslot (const VC *V, int n, const TValue *o) {
  const Proto *p = V->frames[0].scan->p, *q = VF->scan->p;
  const TValue *base = s2v(V->R->base);
  const VFrame *F = VF;
  int i = 0, s = ((uintptr_t)o >= (uintptr_t)base &&  /* ('o' may be anywhere) */
                  (uintptr_t)o < (uintptr_t)s2v(V->R->base + p->maxstacksize)) ?
                (int)((const StackValue *)o - V->R->base) : -1;
  if ((VFAILED & FAILED_OTHER) && q->upvalues[n].instack)
    for (; i < p->sizep; i++) if (p->p[i] == q) { s = q->upvalues[n].idx; break; }
  if (vforslot(V, s) == 1) return -1;
  while (F->parent > 0) F = &V->frames[F->parent];
  return V->frame > 0 && s >= VCFUNC(F) ? -1 : s;
}

/* the variable in slot 's' of a frame around this one is read, or 'v' is stored */
static VR vslotvar (VC *V, int s, VR v) {
  if (v == 0) return RDSLOT(s);
  vchanges(V, 1, VSBIT(s));
  V->written |= VSBIT(s);
  WRSLOT(s, v); V->st.snap = 0;
  return 0;
}

/* upvalue 'n': its value, or 'v' is stored.  (Two may be the same variable.)  That
   may be a slot of the region's function (of an inlined function, or by
   'debug.upvaluejoin'), which then is read and written itself */
static VR vupval (VC *V, int n, VR v) {
  const TValue *o = VF->cl->upvals[n]->v.p;
  int ty = vtypeof(o);
  VR a, r = 0, fn = V->frame == 0 || VF->self ? 0 : RDSLOT(VFUNC(VF));
  VR guard = 0;  /* (that of this frame) */
  int at = n;
  VPlace P;
  if (fn != 0 && VISFNEW(fn)) {
    const VFn *f = &V->fns[VI(fn)->k];
    if (f->up[n].frame >= 0) {
      if (vthere(V, f->up[n].frame)) return vslotvar(V, f->up[n].at, v);
      if (f->up[n].v == 0) vfnreal(V, fn);  /* (else it is never set) */
      return f->up[n].v;
    }
    fn = f->up[n].v; at = f->up[n].at;
    guard = f->up[n].guard;
  }
  if (fn == 0) a = UPAT(VO_UPV, TY_TAB, 0, at);
  else {
    a = vemit(V, VO_PTR, TY_TAB, fn, 0, 0, (int)UPVOFF(at), VK_UPAT, guard);
    a = UPAT(VO_PTR, TY_TAB, a, (int)offsetof(UpVal, v.p));
  }
  if (V->alias) {
    int s = vupslot(V, n, o);
    if (s >= 0) {
      UPAT(VO_UPS, 0, a, s);
      return vslotvar(V, s, v);
    }
    UPAT(VO_NUPS, 0, a, 0);
  }
  ty = (v && VI(v)->ty == TY_MIX && ISNUMTY(ty)) ? TY_MIX :
       vexpect(VFACT, ty);
  if (v && ty != TY_MIX) v = vonlyflt(V, v);
  if (ty == 0 || (v && V->frame > 0 && ISPTR(VI(v)->ty))) {  /* (the barrier) */
    V->R->why = "v:upvalue"; return 1;
  }
  P = vfieldat(a, 0, VP_UPV, o);
  vcheckat(V, &P, &ty);
  if (v) {
    vbarrier(V, 0, v, n);
    vwriteat(V, &P, v, ty);
  }
  else {
    r = vreadat(V, &P, ty);
    if (VI(r)->ty == TY_INT && VI(r)->op == VO_LOAD) vexis(V, r, o);
  }
  return r;
}
