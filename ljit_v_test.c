/*
** $Id: ljit_v_test.c $
** The region compiler (ljit_v.h): test builds only: what the compiler believes is checked
** when the code runs, and checks fail on purpose
** See Copyright Notice in lua.h
*/

#define ljit_v_test_c

#include "lprefix.h"

#include "lua.h"

#include "ljit.h"

#if defined(LUA_USE_JIT)

#include "ljit_v.h"


#if defined(LUAJ_T2CHECK)

/* The check 'g' failed.  Tier 1 has to bring the program on from there, or it hangs once the
   region gets no more versions: it did not if the frame is the same each time */
void vprogress (CallInfo *ci, TRGuard *g) {
  const Proto *p = clLvalue(s2v(ci->func.p))->p;
  uint64_t h = 0;
  int s;
  for (s = 0; s < p->maxstacksize; s++) {
    const TValue *o = s2v(ci->func.p + 1 + s);
    h = (h ^ (uint64_t)rawtt(o) ^ l_castS2U(val_(o).i)) * 0x100000001b3u;
  }
  if (h != g->frame) { g->frame = h; g->same = 0; return; }
  if (++g->same < 1u << 21) return;
  fprintf(stderr, "value compiler check: an exit of the region at pc %d (line %d) (operation %d) "
          "brings nothing on\n", g->r->head + 1, luaG_getfuncline(p, g->r->head),
          (int)GET_OPCODE(*g->pc));
  abort();
}

/*
** C code that is called where values may be in registers only (JIT_QUIET): it must not
** collect, raise, call hooks or Lua code, or move the stack.  Some of that shows at once, a
** raise at the next such call: this one has not come back.  Marks that count as true, too,
** show what puts back a 0 or 1: a full collection, and a hook.  (With assertions there is no
** mark for the collection: 'luaC_step' asserts that there is none, also where the collector is
** off, as in luaJ_f_calls.)  luaJ_h_pushpcall is not one of them, as it sets L->ci
*/
#define QUIETMARK	2
#if defined(LUAI_ASSERT)
#define QUIETGC	0
#else
#define QUIETGC	QUIETMARK
#endif
static _Thread_local struct { int line; StkId stack; CallInfo *ci; lu_byte hooks; } quiet;

void luaJ_mayact (const char *what) {
  int line = quiet.line;
  if (line == 0) return;
  quiet.line = 0;
  fprintf(stderr, "quiet call check: C code that is called at line %d of ljit_?_t%c*.c %s%s\n",
          line >> 8, line & 0xff, what, *what == 'r' ? "" : ", or has raised");
  abort();
}

void luaJ_h_quiet (lua_State *L, int line) {
  global_State *g = G(L);
  if (line) {
    luaJ_mayact("raises, or calls Lua code");
    quiet.line = line; quiet.stack = L->stack.p; quiet.ci = L->ci; quiet.hooks = L->allowhook;
    if (quiet.hooks) L->allowhook = QUIETMARK;
    g->gcemergency = QUIETGC;
    return;
  }
  if (g->gcemergency != QUIETGC) luaJ_mayact("does a full collection");
  if (quiet.hooks && L->allowhook != QUIETMARK) luaJ_mayact("calls a hook");
  if (L->stack.p != quiet.stack) luaJ_mayact("moves the stack");
  if (L->ci != quiet.ci) luaJ_mayact("leaves another frame");
  L->allowhook = quiet.hooks; g->gcemergency = 0; quiet.line = 0;
}

/* LUA_JIT_VCHECK=0: no VO_VERIFY, so that values get the same places as in other builds */
int vckoff (void) {
  static int off = -1;
  if (off < 0) {
    const char *s = getenv("LUA_JIT_VCHECK");
    off = s != NULL && *s == '0';
  }
  return off;
}

/* What VO_VERIFY leaves in slots: the operands of the operation, its value, and then
   what it is.  'what': op, type, 'how' and pc; 'k' its constant */
enum { VCA, VCB, VCC, VCVAL, VCWHAT, VCK, VCPROTO, VCN };

#define VCI(s,n)	l_castS2U(val_(s2v((s) + (n))).i)

/* where the tag of a loaded value is, beside 'how': an item's, or next to the value; that
   may be a nil, too (what VO_FIND found; the region then looks at the tag itself) */
enum { VCITEM = 8, VCFIELD = 16, VCMAYBE = 32 };

#define VCOP(w)		((int)((w) & 255))
#define VCTY(w)		((int)((w) >> 8 & 255))
#define VCHOW(w)	((int)((w) >> 16 & 255))
#define VCPC(w)		((int)((w) >> 24))

static l_noret vcheckfailed (StkId s, const char *what, uint64_t is, uint64_t want) {
  uint64_t w = VCI(s, VCWHAT);
  const Proto *p = (const Proto *)(uintptr_t)VCI(s, VCPROTO);
  fprintf(stderr, "value compiler check: %s is %llx, not %llx: operation %d, type %d, "
          "constant %lld, how %d, at pc %d, line %d\n", what, (unsigned long long)is,
          (unsigned long long)want, VCOP(w), VCTY(w), (long long)VCI(s, VCK),
          VCHOW(w), VCPC(w) + 1, luaG_getfuncline(p, VCPC(w)));
  abort();
}

/* the tag 't' in memory is that of type 'ty' */
static void vchecktag (StkId s, const char *what, int t, int ty) {
  if (VEITHER(ty)) t |= LUA_VNUMINT ^ LUA_VNUMFLT;
  if (t != vtags[ty]) vcheckfailed(s, what, (uint64_t)t, vtags[ty]);
}

/* has 'h' a key that the collector took?  Then its names are no longer all there, although
   the others are where they were */
static int vcheckdead (const Table *h) {
  unsigned j;
  for (j = 0; j < sizenode(h); j++)
    if (keyisdead(gnode(h, j))) return 1;
  return 0;
}

/* called by the region: does memory say the same? */
static int vcheckmem (lua_State *L, StkId s, int n) {
  uint64_t a = VCI(s, VCA), b = VCI(s, VCB),
           c = VCI(s, VCC), v = VCI(s, VCVAL),
           w = VCI(s, VCWHAT), is = 0;
  lua_Integer k = l_castU2S(VCI(s, VCK));
  const Table *h = (const Table *)(uintptr_t)a;
  int ty = VCTY(w), how = VCHOW(w);
  UNUSED(n);
  switch (VCOP(w)) {
    case VO_LOAD:
      if (ty == TY_BOOL) {
        is = *(const lu_byte *)(uintptr_t)(a + b + l_castS2U(k)) >> 4 & 1;
        break;
      }
      b = a + 8 * c + l_castS2U(k);
      if (how & VCITEM)  /* (values lie before the array's address, tags after it) */
        vchecktag(s, "an item's tag",
               *(const lu_byte *)(uintptr_t)(a + sizeof(unsigned) + (a - 8 - b) / 8), ty);
      else if (how & VCFIELD) {
        int t = *(const lu_byte *)(uintptr_t)(b + 8);
        if (!(how & VCMAYBE && novariant(t) == LUA_TNIL)) vchecktag(s, "a field's tag", t, ty);
      }
      memcpy(&is, (const void *)(uintptr_t)b, 8);
      break;
    case VO_PTR: memcpy(&is, (const void *)(uintptr_t)(a + l_castS2U(k)), 8); break;
    case VO_TAG:
      vchecktag(s, "a tag", *(const lu_byte *)(uintptr_t)(a + b + l_castS2U(k)), ty);
      return 1;
    case VO_LID:
      if (gnode(h, 0)->u.lid != (unsigned)k &&
          !luaJ_h_haslid(L, (Table *)(uintptr_t)a, (int)k) && !vcheckdead(h))
        vcheckfailed(s, "a layout", gnode(h, 0)->u.lid, l_castS2U(k));
      if (!luaJ_lidtrue(L, h)) vcheckfailed(s, "the keys of a layout", 0, l_castS2U(k));
      return 1;
    case VO_BOUND:
      if (b + l_castS2U(k) >= h->asize) vcheckfailed(s, "an index", b + l_castS2U(k), h->asize);
      return 1;
    case VO_ALL: {  /* items from b on, c steps of k >> 8 (as its stencil has them) */
      uint64_t i, u = b + l_castS2U((k & 255) - 128);
      for (i = 0; (int64_t)i <= (int64_t)c; i++, u += l_castS2U(k >> 8)) {
        if (u >= h->asize) vcheckfailed(s, "an index of a loop", u, h->asize);
        vchecktag(s, "the tag of a loop's item", *getArrTag(h, u), ty);
      }
      return 1;
    }
    default: return 1;
  }
  if (is != v) vcheckfailed(s, "a value", is, v);
  return 1;
}

/* 'r' stands for the operation 'op' at the end of the block: checked there */
VR vverify (VC *V, int op, int ty, int a, int b, int c, int k, int mem, VR r, int how) {
  int isval = op == VO_LOAD || op == VO_PTR;
  VR u;
  if (vckoff() || V->R->why || ty == TY_NIL || VI(r)->op == VO_NUM || VI(r)->ty == TY_NIL ||
      luaP_isIT(VF->code[V->pc]))  /* (that needs L->top, which the call does not keep) */
    return r;
  if (isval ? VI(r)->ty != ty
            : op != VO_TAG && op != VO_LID && op != VO_BOUND && op != VO_ALL) return r;
  if (how >= VCMOVED && op == VO_LOAD && ty != TY_BOOL) {
    if (mem < 3 && VI(a)->op == VO_PTR && VI(a)->k == (int)offsetof(Table, array))
      how |= VCITEM;
    else if (mem >= VK_FIELD0 || VISUP(mem))
      how |= VI(a)->op == VO_FIND ? VCFIELD | VCMAYBE : VCFIELD;
  }
  else if (how == VCLOADED) return r;
  for (u = V->chain[VO_VERIFY]; u; u = VI(u)->prev)  /* (once for each instruction) */
    if (VI(u)->a == a && VI(u)->b == b && VI(u)->c == c && VI(u)->block == V->st.block &&
        (VI(u)->k & 0xffff) == (op | ty << 8) && (intptr_t)V->example[u] == k &&
        V->pc == (VI(u)->from & 0xffffff)) return r;
  u = append(V, VO_VERIFY, 0, a, b, c, op | ty << 8 | how << 16, V->st.block);
  if (V->R->why) return r;
  VNEW(u)->d = isval ? r : 0; vexis(V, u, (void *)(intptr_t)k);
  VDECIDED(r);
  return r;
}

/* the integer 'v' into slot 's' */
static int vcheckput (TR *R, lua_Integer v, int s) {
  return kitem(R, stencilnamed("t2_imov_%d_k", ISCR), pooli(R, v)) &&
         storeslot(R, TY_INT, ISCR, s);
}

int vverifycode (VC *V, VR r) {
  TR *R = V->R;
  const VIns *i = VI(r);
  int to = V->top + V->nspill + V->nargs, op = i->k & 255, pc = i->from & 0xffffff, j, a, it;
  VR o[4];
  voperands(V, r, o);
  if ((op == VO_LOAD || op == VO_PTR) && VNOWHERE(i->d) && !ISK(i->d)) return 1;
  for (j = 0; j < 4; j++) {
    int flt = o[j] != 0 && VISFLT(o[j]);
    if (o[j] == 0) {
      if (!vcheckput(R, 0, to + j)) return 0;
    }
    else if ((a = flt ? vfltreg(V, o[j], 7) : vintreg(V, o[j], ISCR)) < 0 ||
             !storeslot(R, flt ? TY_FLT : TY_INT, a, to + j)) return 0;
  }
  if (!vcheckput(R, (lua_Integer)i->k | (lua_Integer)pc << 24,
              to + VCWHAT) ||
      !vcheckput(R, (int)(intptr_t)V->example[r], to + VCK) ||
      !vcheckput(R, (lua_Integer)ADDR(V->frames[i->from >> 24].scan->p), to + VCPROTO)) return 0;
  if ((it = slotitem(R, JIT_ST_tm_vfast_7, to)) < 0) return 0;
  R->items[it].a = VCN;
  R->items[it].pc0 = ADDR(vcheckmem);
  R->items[it].x0 = R->items[it].x1 = ref(K_ITEM, R->nitems);  /* (it never refuses) */
  return 1;
}

/*
** Is each read of memory safe?  The table of operations says what one needs (N_*) and what it
** says about memory (P_*).  When a read is made, 'vprove' looks for what in the state then says
** what it needs; 'vlintproof' looks if that comes before it in the code, and if its guard says
** so: a guard that was forgotten is found also where the order is right by chance.  (What a
** check says holds as long as the versions of memory do, which VO_VERIFY checks)
*/

/* a place in memory: of kind 'IN_*', in the object 'o'; 'at': the item, from 0 on, or the offset
   of the value; 'ty': its type, 0: not known */
enum { IN_ELSE, IN_ARRAY, IN_NODES, IN_UPVAL, IN_FOUND, IN_ENTRY };
typedef struct VAt { int in; VR o, index; uint64_t k, at; int ty; } VAt;

#define VNOW(u)	vdom(V, VI(u)->block, V->st.block)  /* does every way to here lead over 'u'? */

/* a value that was read as one of any type ('vtyped') may have been read before: its first name */
static VR vfirstname (const VC *V, VR o) {
  VR u, first = o;
  if (VI(o)->op == VO_TMP)
    for (u = V->chain[VO_TMP]; u; u = VI(u)->prev)
      if (VI(u)->a == VI(o)->a && VI(u)->k == VI(o)->k && VI(u)->ty == VI(o)->ty) first = u;
  return first;
}

/* a number that is the same for sums of the same values; where 'x' is, is 'y' */
static uint64_t vsum (const VC *V, VR r, VR x, uint64_t y) {
  const VIns *i = VI(r);
  uint64_t h = vfirstname(V, r) * 0x9e3779b97f4a7c15u;
  if (r == 0) return 0;
  if (r == x) return y;
  if (ISK(r)) return l_castS2U(KINT(r));
  if (i->ty == TY_INT) switch (i->op) {
    case VO_ADD: return vsum(V, i->a, x, y) + vsum(V, i->b, x, y);
    case VO_SUB: return vsum(V, i->a, x, y) - vsum(V, i->b, x, y);
    case VO_NEG: return 0 - vsum(V, i->a, x, y);
    default: break;
  }
  return (h ^ h >> 29) * 0xbf58476d1ce4e5b9u;
}

/* did the comparison 'u' go on by its way 'j' to come here? */
static int vcameby (const VC *V, VR u, int j) {
  int b = V->blocks[VI(u)->block].succ[j];
  return b != 0 && V->blocks[b].np == 1 && vdom(V, b, V->st.block);
}

/* what says that 'v' is the constant 'c' (0: one that is not 0) */
static VR vsaysis (const VC *V, VR v, uint64_t c) {
  VR u;
  int j;
  for (j = 0; j < 2; j++)
    for (u = V->chain[j ? VO_CMP : VO_IS]; u; u = VI(u)->prev) {
      const VIns *i = VI(u);
      uint64_t b = ISK(i->b) ? l_castS2U(KINT(i->b)) : 0;
      if (i->a == v && b != 0 && (c == 0 || b == c) &&
          (j ? i->k == VC_EQ && vcameby(V, u, 0) : i->k == 0 && VNOW(u))) return u;
    }
  return 0;
}

#define VIS0(r)	((r) == 0 || (ISK(r) && KINT(r) == 0))

/* what says that 'v' - 'less' is not 0 */
static VR vsaysnot0 (const VC *V, VR v, int less) {
  uint64_t x = vsum(V, v, 0, 0) - (uint64_t)less;
  VR u;
  if (less == 0 && ISK(v) && !VIS0(v)) return v;
  for (u = less ? 0 : V->chain[VO_NZ]; u; u = VI(u)->prev) if (VI(u)->a == v && VNOW(u)) return u;
  for (u = less ? 0 : V->chain[VO_IS]; u; u = VI(u)->prev)
    if (VI(u)->a == v && VI(u)->k && VIS0(VI(u)->b) && VNOW(u)) return u;
  for (u = V->chain[VO_CMP]; u; u = VI(u)->prev) {
    const VIns *i = VI(u);
    int first = VIS0(i->a) && vsum(V, i->b, 0, 0) == x;  /* 0 < x; else not x <= 0, or x == 0 */
    if ((first || (VIS0(i->b) && vsum(V, i->a, 0, 0) == x)) &&
        (i->k != VC_EQ && first ? i->k == VC_LT && vcameby(V, u, 0)
                                : i->k != VC_LT && vcameby(V, u, 1))) return u;
  }
  return less ? 0 : vsaysis(V, v, 0);
}

/* the place that 'r' reads, writes or says something of */
static VAt vplacein (const VC *V, VR r) {
  const VIns *i = VI(r), *x = VI(i->a);
  int item = !(i->op == VO_ITEMN || i->op == VO_ITEMT || i->op == VO_PUTNUM) || i->k < VFIELD;
  int k = item ? i->k : i->k - VFIELD;
  VAt P = {IN_ARRAY, vfirstname(V, i->a), i->b, 0, 0, i->ty};
  switch (i->op) {
    case VO_BOUND: case VO_GROW: P.ty = 0; break;
    case VO_ITEM: k = -1; P.ty = 0; break;
    case VO_RUN: case VO_RUNM: P.ty = k; k = 0; break;
    case VO_ALL: k = (k & 255) - 127 - 1; break;
    case VO_KEY: P.in = IN_NODES; P.at = (uint64_t)(k >> 8); P.ty = 0; return P;
    case VO_LID: P.in = IN_NODES; P.ty = 0; return P;
    case VO_ATIS: case VO_ATTAG: P.in = IN_FOUND; P.ty = k; return P;
    case VO_LOAD: case VO_STORE: case VO_TAG: case VO_STAG:
    case VO_ITEMN: case VO_ITEMT: case VO_PUTNUM: {  /* by an address */
      int num = i->op == VO_ITEMN || i->op == VO_ITEMT || i->op == VO_PUTNUM;
      int val = num ? i->op != VO_ITEMT || !item
                    : i->op == VO_STORE || (i->op == VO_LOAD && i->ty != TY_BOOL);
      if (num) P.ty = TY_MIX;
      P.in = x->op == VO_FIND ? IN_FOUND : x->ty == TY_POS || x->op == VO_NODE ? IN_ENTRY :
             x->op == VO_UPV ? IN_UPVAL : IN_ELSE;
      if (x->op == VO_PTR && !ISK(x->a)) {
        const VIns *y = VI(x->a);
        if (y->op == VO_PTR && VI(y->a)->ty != TY_TAB && !ISK(y->a)) P.in = IN_UPVAL;  /* (of a
                       function; a constant one is that of strings, the metatable) */
        else if (y->ty == TY_TAB) {
          P.in = x->k == (int)offsetof(Table, array) ? IN_ARRAY :
                 x->k == (int)offsetof(Table, node) ? IN_NODES : IN_ELSE;
          if (P.in != IN_ELSE) P.o = vfirstname(V, x->a);
        }
      }
      if (P.in == IN_ARRAY)
        k = !val ? k - (int)sizeof(unsigned) : num ? k - 1 : -(k / 8) - 1;
      else {
        if (!val) k -= k % (int)sizeof(Node) == (int)offsetof(Node, u.key_tt) && P.in != IN_UPVAL ?
                       (int)(offsetof(Node, u.key_tt) - offsetof(Node, u.key_val)) :
                       (int)offsetof(TValue, tt_);
        P.at = (uint64_t)k;
        return P;
      }
      break;
    }
    default: vmust(V, 0, r, "says something of memory that this check does not know");
  }
  P.k = (uint64_t)k; P.at = vsum(V, P.index, 0, 0) + P.k;
  return P;
}

/* is 'P' one of the items from 'at' on that 'u', a VO_ALL, checked for all turns of a loop? */
static int vofall (const VC *V, const VIns *u, uint64_t at, const VAt *P) {
  int l;
  if (P->at == at) return 1;
  for (l = VLOOP; l; l = V->loops[l].outer) {
    const VLoop *L = &V->loops[l];
    uint64_t by = vsum(V, P->index, L->index, 1) - vsum(V, P->index, L->index, 0);
    if (L->index && u->c == L->count &&
        vsum(V, P->index, L->index, vsum(V, L->init, 0, 0)) + P->k == at &&
        by * l_castS2U((lua_Integer)L->step) == l_castS2U((lua_Integer)(u->k >> 8))) return 1;
  }
  return 0;
}

/* is 'P' one of the items from 'at' on that 'u', a VO_RUN, counted?  In a loop over them, or
   where comparisons say that they are 1, 2 and so on */
static int vofrun (const VC *V, VR u, uint64_t at, const VAt *P) {
  int l, j;
  for (l = VLOOP; l; l = V->loops[l].outer)
    if (V->loops[l].run && vfirstname(V, V->loops[l].tab) == P->o &&
        vsum(V, V->loops[l].index, 0, 0) - 1 == P->at) return 1;
  for (j = 0; j < 64 && vsaysnot0(V, u, j); j++)
    if (P->at == at + (uint64_t)j) return 1;
  return 0;
}

/* does what 'u' said of the 'ty' at 'P' (0: any, but that it is there) still hold? */
static int vinforce (const VC *V, VR u, const VAt *P, int ty) {
  const VProof *Q = &V->proof[u];
  int put = VI(u)->op == VO_STAG || VI(u)->op == VO_PUTNUM;
  int kind = P->in == IN_UPVAL ? VK_UPTAG : ty && put ? VK_TAGS : VK_TAG(ty);
  VR m = V->st.v[VK_WORLD];
  int l = VLOOP;
  if (!VNOW(u)) return 0;
  if (ty && put) return V->st.v[kind] == u;
  if (ty) {
    VR now = V->st.v[kind];
    for (;; l = V->loops[l].outer) {
      if (now == Q->tags[kind - VK_TAGINT] || now == Q->before[kind - VK_TAGINT]) return 1;
      if (l == 0 || V->loops[l].mem || (V->loops[l].kill >> kind & 1)) return 0;
      now = V->loops[l].in.v[kind];  /* (nothing in 'l' changes it: a loop in there may count as
                                        one that does, as it did where it was built before) */
    }
  }
  while (m != Q->world && VI(m)->op == VO_STORE) m = VI(m)->mem;  /* (of a metatable) */
  return m == Q->world;
}

/* does 'u' say that 'P' is there or, if 'P' has a type, that this is there? */
static int vsays (const VC *V, VR u, const VAt *P) {
  VAt U = vplacein(V, u);
  uint64_t node = P->at / sizeof(Node);
  if (U.in != P->in || U.o != P->o || (P->ty && U.ty != P->ty)) return 0;
  if (!vinforce(V, u, P, P->ty) && !(U.ty && !P->ty && vinforce(V, u, P, U.ty))) return 0;
  switch (VI(u)->op) {
    case VO_ALL: return vofall(V, VI(u), U.at, P);
    case VO_RUN: case VO_RUNM: return vofrun(V, u, U.at, P);
    case VO_LID: return node < V->proof[u].nodes;
    case VO_ATIS: return vsaysnot0(V, u, 0) != 0;
    default: return U.at == P->at || (P->in == IN_NODES && !P->ty && U.at / sizeof(Node) == node);
  }
}

/* does the value 'o' that 'P' is in say by itself that it is there?  Then what says so, or 0 */
static VR vinitself (const VC *V, const VAt *P) {
  const Table *h = P->in == IN_ARRAY || P->in == IN_NODES ? (const Table *)V->example[P->o] : NULL;
  const VIns *x = VI(P->index);
  if (VISMADE(P->o) && h && P->index == 0 && vinforce(V, P->o, P, 0) &&  /* made with it */
      (P->in == IN_ARRAY ? P->at < h->asize : P->at / sizeof(Node) < sizenode(h))) return P->o;
  if (P->ty) return 0;
  switch (P->in) {
    case IN_UPVAL: case IN_FOUND: return P->o;
    case IN_ENTRY: return VI(P->o)->op == VO_NODE ? P->o : vsaysnot0(V, P->o, 0);
    case IN_NODES: return P->at < sizeof(Node) ? P->o : 0;  /* (each table has one) */
    default: return x->op == VO_NEXT && vfirstname(V, x->a) == P->o && P->k + 1 == 0 ?
                    vsaysnot0(V, P->index, 0) : 0;
  }
}

/* what older than 'r' says so: 'guard', if that does, else a value that 'guard' follows,
   else another; or 0 */
static VR vsaysof (const VC *V, const VAt *P, VR r, VR guard) {
  int op;
  VR u, by = vinitself(V, P);
  for (op = 0; op < VO_MAX; op++)
    if (vopinfo[op].memory & (P->ty ? P_TYPE : P_PLACE))
      for (u = V->chain[op]; u; u = VI(u)->prev)
        if (u < r && (u == guard || by == 0 || (u < guard && by > guard)) &&
            vsays(V, u, P)) by = u;
  return by;
}

/* what says that 'f' is a function of the Proto 'p' (NULL: which it is) */
static VR vsaysfn (const VC *V, VR f, const Proto *p) {
  VR u, by = V->proof[f].fn;
  if (VI(f)->op == VO_FUN || VISFNEW(f) || ISK(f)) return f;
  for (u = V->chain[VO_SELF]; u; u = VI(u)->prev) if (VI(u)->a == f && VNOW(u)) return u;
  for (u = V->chain[VO_PTR]; u; u = VI(u)->prev)
    if (VI(u)->a == f && VI(u)->k == (int)offsetof(LClosure, p)) {
      VR is = vsaysis(V, u, ADDR(p));
      if (is) return is;
    }
  return by && VNOW(by) && (VI(by)->op != VO_CMP || vcameby(V, by, 0)) ? by : 0;
}

/* the same, if 'f' is the function of the current frame, read again from its slot */
static VR vframefn (const VC *V, VR f) {
  int s = VFUNC(VF);
  VR r;
  if (V->frame == 0) return 0;
  r = V->st.s[s].raw;
  if (r != VDEAD && (r & VLAZY)) r = V->loops[r & 0xff].phiof[s];  /* (no loop changes it) */
  return r == f || vinslot(V, f, s) ? V->callee[V->frame] : 0;
}

/* the next frame, or a closure made here, takes 'f' for a function of 'p' */
void vprovefn (VC *V, VR f, const Proto *p) {
  VR by;
  if (V->R->why || f == 0) return;
  if ((by = vsaysfn(V, f, p)) == 0) by = vframefn(V, f);
  if (f < V->mark.nir) vkeep(V, &V->proof[f], sizeof(VProof));
  V->callee[V->nframes] = V->proof[f].fn = by;
  vmust(V, by != 0, f, "is maybe another function");
}

/* 'r' was just made */
void vmade (VC *V, VR r) {
  VProof *Q = &V->proof[r];
  const VIns *i = VI(r), *x = VI(i->a);
  const VState *st = &V->st;
  int l;
  VR at = V->st.block;
  memset(Q, 0, sizeof(*Q));
  Q->world = V->st.v[VK_WORLD];
  memcpy(Q->tags, &V->st.v[VK_TAGINT], sizeof(Q->tags));
  for (l = VLOOP; l && i->block != at; l = V->loops[l].outer) {
    st = &V->loops[l].in; at = V->loops[l].pre;
  }
  memcpy(Q->before, &st->v[VK_TAGINT], sizeof(Q->before));
  vmust(V, !(vopinfo[i->op].memory & (W_PLACE | W_ARRAY | W_ITEMS)) || V->told == r ||
           VISMADE(i->a) || (x->op == VO_PTR && VISMADE(x->a)) ||
           (i->op == VO_STAG && VI(r - 1)->op == VO_STORE && VI(r - 1)->a == i->a),
        r, "changes memory, which has no new version");
  if (i->op == VO_LID) Q->nodes = sizenode(vtable(V, i->a));
  if (V->R->why || !(vopinfo[i->op].memory & N_OBJECT)) return;
  if (x->op == VO_PTR && x->ty == TY_TAB && VI(x->a)->ty == TY_TAB &&
      x->k == (int)offsetof(Table, metatable)) {
    at = V->st.block; V->st.block = i->block;  /* (as is known where 'r' stands) */
    Q->obj = vsaysnot0(V, i->a, 0);
    V->st.block = at;
    vmust(V, Q->obj != 0, r, "looks into a metatable that may be none");
  }
}

/* what says that 'r', which 'guard' is to make safe, may read what it does */
void vprove (VC *V, VR r, VR guard) {
  const VIns *i = VI(r);
  int needs = vopinfo[i->op].memory;
  VProof *Q = &V->proof[r];
  if (V->R->why || !(needs & (N_PLACE | N_TYPE | N_UPVALS | N_VALUE))) return;
  if (r < V->mark.nir) vkeep(V, Q, sizeof(*Q));
  Q->guard = guard ? guard : VF->guard; Q->a = i->a; Q->early = 0;
  Q->here = guard && VI(guard)->op == VO_NOP && !VISCHK(i->op);  /* (a check may go early) */
  if (needs & N_UPVALS) {
    int ty = VI(i->a)->ty;
    VR fn;
    if (i->k < (int)UPVOFF(0) ||
        (ty != TY_FN && ty != TY_CCL && ty != TY_CFN && ty != TY_WAYS)) return;
    Q->by = vsaysfn(V, i->a, NULL);
    /* (newer than what the call checked: read again in the function, so never before that) */
    if ((fn = vframefn(V, i->a)) != 0 && (Q->by == 0 || i->a > fn)) Q->guard = Q->by = fn;
    else if (Q->by && Q->by == V->proof[i->a].fn && i->a > Q->by)  /* ('vnewfn') */
      Q->guard = Q->by;
  }
  else if ((needs & N_VALUE) && i->k) Q->by = vsaysnot0(V, VI(i->k)->b, 0);
  else {
    VAt P = vplacein(V, needs & N_VALUE ? i->a : r);
    if (P.in == IN_ELSE && (ISK(i->a) || i->k == (int)offsetof(Table, metatable))) return;
    if (!(needs & (N_TYPE | N_VALUE))) P.ty = 0;
    Q->by = vsaysof(V, &P, r, guard);
    if (P.in == IN_FOUND && (needs & N_TYPE) && (Q->by == 0 || guard == 0)) {  /* 'vfound' */
      Q->by = P.o; Q->early = 1;
    }
  }
  vmust(V, Q->by != 0, r, "reads what may not be there, or of another type");
}

/* is 'u' made before 'r', or is it that? */
static int vbefore (const VC *V, VR u, VR r) {
  int b = VI(u)->block, c = VI(r)->block;
  return u == r || ISK(u) || (b == c ? V->pos[u] < V->pos[r] : vdom(V, b, c));
}

/* is 'r' behind 'by' because of the guards that it and its operands name? */
static int vnames (const VC *V, VR r, VR by) {
  const VProof *Q = &V->proof[r];
  int here;
  if (r == 0 || ISK(r)) return 0;
  here = Q->here && VI(by)->block == VI(Q->guard)->block;
  return r == by || (Q->guard && (here || vbefore(V, by, Q->guard)) && vbefore(V, Q->guard, r)) ||
         (Q->a && vnames(V, Q->a, by)) || VI(r)->b == by;
}

/* is 'r' behind what makes it safe, by its guard or by an operand? */
static void vlintproof (VC *V, VR r) {
  const VProof *Q = &V->proof[r];
  const VIns *i = VI(r);
  int needs = vopinfo[i->op].memory, j, n;
  VR o[4];
  vmust(V, vbefore(V, Q->obj, r) && vbefore(V, Q->by, r), r, "comes before what makes it safe");
  vmust(V, i->ty != TY_POS || i->op == VO_NODE || i->op == VO_NEXT || i->op == VO_PHI ||
           i->op == VO_SLOT, r, "is no node of a table");
  if (Q->by && (VISCHK(i->op) || !VISEFF(i->op)) && !(needs & N_VALUE))
    /* (these stay where they are made) */
    vmust(V, vnames(V, r, Q->by), r, "has not the guard that it needs");
  if ((needs & N_PLACE) && Q->by == 0)
    vmust(V, ISK(i->a) || i->k == (int)offsetof(Table, metatable), r, "was not proved");
  for (n = voperands(V, r, o), j = 0; j < n; j++)
    vmust(V, !(o[j] && V->proof[o[j]].early && ISPTR(VI(o[j])->ty)) || i->op == VO_OPT ||
             i->op == VO_SOME || i->op == VO_PUT || i->op == VO_VERIFY,
          r, "uses what may be a nil");
}

/* the operand 'o' of 'r' is made before place 'p' of block 'b', on every way */
static void vlintuse (VC *V, VR r, VR o, int b, int p, const char *what) {
  int ob;
  if (o == 0 || ISK(o) || o >= VDEAD || VI(o)->op == VO_OBJ) return;
  ob = VI(o)->block;
  if (o >= V->nir || !vdom(V, ob, b) || (ob == b && V->pos[o] > p)) {
    fprintf(stderr, "value compiler check: %s: value %d (operation %d, block %d) is not made "
            "before value %d (operation %d, block %d), pc %d\n", what, o, VI(o)->op, ob,
            r, VI(r)->op, b, (VI(r)->from & 0xffffff) + 1);
    abort();
  }
}

/* the class whose method 'r' looks at, a constant, is that of an object known before: else
   it may be freed already */
static void vlintleads (VC *V, VR r) {
  VR u;
  for (u = V->chain[VO_IS]; u; u = VI(u)->prev)
    if (VI(u)->b == VI(r)->a && V->pos[u] < V->pos[r] &&
        vdom(V, VI(u)->block, VI(r)->block)) return;
  fprintf(stderr, "value compiler check: a method before its class, pc %d\n",
          (VI(r)->from & 0xffffff) + 1);
  abort();
}

/* does the table hold together?  Each operand is made before its use, and so is all that
   an exit needs */
int vlint (VC *V) {
  int b, j, n;
  VR r, o[4];
  for (b = 0; b < V->nblocks; b++) {
    const VBlock *B = &V->blocks[b];
    for (r = B->phi; r; r = VI(r)->next) {
      if (V->need[r] < 2) continue;
      vlintuse(V, r, VI(r)->a, B->pred[0], V->bpos[B->pred[0]], "first way");
      if (VI(r)->b) vlintuse(V, r, VI(r)->b, B->pred[1], V->bpos[B->pred[1]], "second way");
    }
    for (r = B->first; r; r = VI(r)->next) {
      if (V->need[r] < 2) continue;
      if (VI(r)->op == VO_LEADS) vlintleads(V, r);
      vlintproof(V, r);
      for (n = voperands(V, r, o), j = 0; j < n; j++) {
        vlintuse(V, r, o[j], b, V->pos[r], "operand");
        vmust(V, VI(o[j])->ty != TY_OBJ, r, "reads an object as if it was a table");
      }
      if (vexitof(VI(r))) {
        const VSnap *s = &V->snaps[VI(r)->exit];
        for (j = 0; j < s->n; j++) vlintuse(V, r, V->snapslots[s->at + j].v, b, V->pos[r], "exit");
      }
    }
  }
  return 1;
}

/* The places of values: integer registers, float ones, then slots.  'vlintregs' goes through
   the code as the CPU will and notes the value that each place has: what is read must still
   be where 'vregs' put it.  (It uses nothing of how 'vregs' came to its result) */
#define VPLACES(V)	(16 + (V)->top + (V)->nspill)

/* the index 'r' after its loop: one step further, as VO_LAST wants it */
#define VSTEPPED(r)	((r) | VLAZY)

static l_noret vplacefailed (VC *V, const char *what, VR o, VR is, VR r, int b) {
  fprintf(stderr, "value compiler check: %s: value %d (operation %d) should be at %d, where "
          "value %d is: for value %d (operation %d), block %d, pc %d\n", what, o, VI(o)->op,
          V->loc[o], is, r, VI(r)->op, b, (VI(r)->from & 0xffffff) + 1);
  abort();
}

/* the place of 'r', or -1: it needs none, or has one of its own */
static int vplaceof (VC *V, VR r) {
  int c = V->loc[r];
  if (VNOWHERE(r) || VI(r)->ty == TY_WAYS || VI(r)->ty == TY_OBJ || VISPUT(VI(r)->op) ||
      VI(r)->op == VO_FNEW) return -1;
  if (c == VNOLOC || c == VSPILL || (VI(r)->ty == TY_BOOL && c < 0 && -1 - c < V->top) ||
      (c >= 0 && (VISFLT(r) ? c > 6 : c == ISCR || c > (V->fewregs ? 6 : 7) ||
                                      (c == 6 && !V->R->usesci))))
    vplacefailed(V, "no such place", r, 0, r, VI(r)->block);
  return c < 0 ? 15 - c : VISFLT(r) ? 8 + c : c;
}

/* 'v' needs the scratch register 'scr' if it has none: may another value be there? */
void vlintscratch (const VC *V, VR v, int scr) {
  if (VHASREG(v) || scr == ISCR || V->fewregs >= (scr == 7 ? 1 : 2)) return;
  fprintf(stderr, "value compiler check: register %d is no scratch register\n", scr);
  abort();
}

/* The code of an instruction takes 'v': is that one of its operands, or its result?  Else
   'vregs' does not know of it, and another value may be there */
void vlintnamed (const VC *V, VR v) {
  VR o[4];
  int n = V->now ? voperands(V, V->now, o) : 0;
  if (V->now == 0 || v == V->now || VNOWHERE(v)) return;
  while (n > 0 && o[n - 1] != v) n--;
  vmust(V, n > 0, V->now, "reads what 'voperands' does not name");
}

/* 'r', in block 'b', reads 'o' (for exits: as 'vtoslot' does) */
static void vlintread (VC *V, const VR *has, VR r, VR o, int b, const char *what) {
  int at;
  if (o == 0 || o >= VDEAD) return;
  if (V->need[o] == 1 && VSUM(VI(o))) o = VI(o)->a;
  if (V->need[o] == 1 && VREST(VI(o))) {
    vlintread(V, has, r, VI(o)->c, b, what);
    o = VI(o)->d;
  }
  if ((at = vplaceof(V, o)) >= 0 && has[at] != o &&
      !(VI(r)->op == VO_LAST && has[at] == VSTEPPED(o))) vplacefailed(V, what, o, has[at], r, b);
}

static void vlintexit (VC *V, const VR *has, VR r, int sn, int b) {
  const VSnap *s = &V->snaps[sn];
  int j;
  for (j = 0; j < s->n; j++) vlintread(V, has, r, V->snapslots[s->at + j].v, b, "an exit");
}

/* the values of block 'to' that depend on the way get theirs, from 'b'.  'how': what code
   there is for that */
enum { VNOMOVE, VMOVED, VEARLY };  /* VEARLY: that for the next turn, seen from the way out */

static void vlintmoves (VC *V, VR *has, int b, int to, int how, int sure) {
  int second = V->blocks[to].pred[0] != b, at, phase;
  VR r, s;
  for (phase = !sure; phase < 2; phase++)
    for (r = V->blocks[to].phi; r; r = VI(r)->next) {
      s = second ? VI(r)->b : VI(r)->a;
      if ((s == 0 || s == r) && V->need[r] == 2 && V->blocks[b].term == VT_LOOP &&
          V->loops[V->blocks[to].loop].index == r && VI(V->blocks[b].last)->b != r)
        vplacefailed(V, "no step", r, s, r, b);
      if (V->need[r] < 2 || s == 0 || s == r || (at = vplaceof(V, r)) < 0) continue;
      if (phase) {
        if (how != VEARLY || VNOWHERE(s) || vplaceof(V, s) != at) has[at] = r;
      }
      else {
        vlintread(V, has, r, s, b, "a way");
        if (how == VNOMOVE && vplaceof(V, s) != at) vplacefailed(V, "no move", r, s, r, b);
        for (s = VI(r)->next; s; s = VI(s)->next)  /* (all are written) */
          if (V->need[s] >= 2 && vplaceof(V, s) == at) vplacefailed(V, "two", r, s, s, to);
      }
    }
}

/* block 'to' may begin with 'has', too: what differs is unknown there (0) */
static int vlintjoin (VC *V, VR *in, char *seen, const VR *has, int to) {
  int k, n = VPLACES(V), more = !seen[to];
  in += to * n;
  if (more) memcpy(in, has, (size_t)n * sizeof(VR));
  else for (k = 0; k < n; k++) if (in[k] && in[k] != has[k]) in[k] = 0, more = 1;
  seen[to] = 1;
  return more;
}

/* what 'r' overwrites beside its own place: slots of the frame, and a call the floats that
   'vfloats' does not name */
static void vlintloses (VC *V, VR *has, VR r) {
  const VIns *i = VI(r);
  int c = i->op == VO_LIB ? vlib[i->k].code : 0, at;
  if ((i->op == VO_PUT || i->op == VO_COPY || i->op == VO_EXTRA) && !(i->k & VSPARE) &&
      (i->k & (VTAGOF - 1)) < V->top) has[16 + (i->k & (VTAGOF - 1))] = 0;
  if (i->op == VO_FAST || i->op == VO_CHANGE || i->op == VO_NEW || c == C_STRINGS ||
      c == C_CALL || (c == C_MOD && !(ISK(i->b) && knum(V, i->b) >= 1 && ispow2f(knum(V, i->b)))))
    for (at = 8 + vfloats(V, r); at < 16; at++) has[at] = 0;
  if (VISFLT(r) && i->op >= VO_ADD && i->op <= VO_DIV && VHASREG(r) && !ISK(i->a) &&
      !ISK(i->b) && VHASREG(i->a) && VHASREG(i->b) && V->loc[i->b] == V->loc[r] &&
      V->loc[i->a] != V->loc[r] && V->end[i->a] <= V->pos[r])
    has[vplaceof(V, i->a)] = 0;  /* ('vfltbinop' writes there) */
}

/* block 'b', which begins with 'has' and has room for a copy after it.  'sure': 'has' is
   right for all ways.  Does it tell something new about the blocks that follow? */
static int vlintblock (VC *V, VR *in, char *seen, VR *has, int b, int sure) {
  const VBlock *B = &V->blocks[b];
  const VIns *last = VI(B->last);
  size_t size = (size_t)VPLACES(V) * sizeof(VR);
  VR r, o[4], *way = has + VPLACES(V), tested = vtested(V, B);
  int j, at, more = 0, loop = B->term == VT_LOOP, skip = 0;
  for (r = B->first; r; r = VI(r)->next) {
    if (V->need[r] < 2) continue;
    for (j = sure && !skip ? voperands(V, r, o) : 0; j-- > 0; )
      vlintread(V, has, r, o[j], b, "an operand");
    vlintloses(V, has, r);
    if (sure && vexitof(VI(r))) vlintexit(V, has, r, VI(r)->exit, b);
    if (r == tested) skip = 1;  /* (one item for all from here on) */
    if (!skip && !vnoreg(V, r) && (at = vplaceof(V, r)) >= 0) has[at] = r;
  }
  if (sure && VENDEXIT(V, b)) vlintexit(V, has, B->last, B->snap, b);
  if (B->term == VT_EXIT || B->term == VT_LAST) return 0;
  if (B->term == VT_T1) memset(has, 0, size);  /* (no value stays) */
  for (j = 0; j < 1 + (B->term != VT_FALL && B->succ[1] != 0); j++) {
    memcpy(way, has, size);
    if (loop && j) {
      if (vearly(V, b, B->succ[0])) vlintmoves(V, way, b, B->succ[0], VEARLY, sure);
      if ((at = vplaceof(V, last->a)) >= 0 && way[at] == last->a) way[at] = 0;
      if (last->b && (at = vplaceof(V, last->b)) >= 0 && way[at] == last->b)
        way[at] = VSTEPPED(last->b);
    }
    vlintmoves(V, way, b, B->succ[j],
               B->term == VT_FALL || (loop && !j) ? VMOVED : VNOMOVE, sure);
    more |= vlintjoin(V, in, seen, way, B->succ[j]);
  }
  return more;
}

/* Block 'b' gives spare slots the values of the next turn: no exit after that may need what was
   there before */
static void vlintspares (const VC *V, int b) {
  const VBlock *B = &V->blocks[b];
  VR put[VMAXSPARE] = {0}, r;
  int j;
  for (r = B->first; r; r = VI(r)->next) {
    int sn = vexitof(VI(r)) ? VI(r)->exit : r == B->last && VENDEXIT(V, b) ? B->snap : 0;
    if (VI(r)->op == VO_PUT && (VI(r)->k & VSPARE)) put[VI(r)->k & 0xff] = r;
    for (j = 0; sn && j < V->snaps[sn].n; j++) {
      VR v = V->snapslots[V->snaps[sn].at + j].v;
      vmust(V, v == 0 || v >= VDEAD || VI(v)->ty != TY_WAYS || put[VSPARED(VI(v))] <= v, v,
            "is overwritten before an exit that needs it");
    }
  }
}

/* is every value still where it is read? */
int vlintregs (VC *V) {
  size_t n = (size_t)VPLACES(V);
  VR *in = (VR *)tmem(V->R, (size_t)(V->nblocks + 2) * n * sizeof(VR)), *has;
  char *seen = (char *)tmem(V->R, (size_t)V->nblocks);
  int b, more, sure = 0;
  if (V->R->why) return 0;
  has = in + (size_t)V->nblocks * n;
  seen[0] = 1;
  do {
    for (b = more = 0; b < V->nblocks; b++) {
      if (!seen[b]) continue;
      memcpy(has, in + (size_t)b * n, n * sizeof(VR));
      more |= vlintblock(V, in, seen, has, b, sure);
    }
  } while (more || !sure++);
  for (b = 0; b < V->nblocks; b++) vlintspares(V, b);
  return 1;
}

#endif

#if defined(TR_CHECK)

/* unless 'ok', value 'r' 'what', and the compiler is wrong */
void vmust (const VC *V, int ok, VR r, const char *what) {
  if (ok) return;
  fprintf(stderr, "value compiler check: value %d %s, pc %d\n", r, what, V->pc + 1);
  abort();
}

/* the state has no old name of an object: one that is a table since then, on each way to here */
void vlintnames (const VC *V) {
  int s;
  for (s = 0; s < V->nobnames; s++) {
    VR r = V->st.s[s].raw, t = VOBNAME(r) ? OB(r)->real : 0;
    vmust(V, t == 0 || !vdom(V, VI(t)->block, V->st.block), r, "is an old name of a table");
  }
}

/* a sum of the tables as they are now: is it the same when all since then is undone? */
static uint64_t sumof (uint64_t h, const void *p, size_t n) {
  const char *b = (const char *)p;
  uint64_t w = 0;
  for (; n >= 8; b += 8, n -= 8) { memcpy(&w, b, 8); h = (h ^ w ^ h >> 29) * 0x9e3779b97f4a7c15u; }
  w = 0; memcpy(&w, b, n);
  return (h ^ w ^ h >> 29) * 0x9e3779b97f4a7c15u;
}

/* (without value 1: it is written to when there is no more room) */
uint64_t vlintsum (const VC *V) {
  size_t n = (size_t)V->nir;
  int l;
  VR r;
  uint64_t h = sumof(14695981039346656037u, V->ir + 2, (n - 2) * sizeof(VIns));
  h = sumof(h, V->blocks, (size_t)V->nblocks * sizeof(VBlock));
  h = sumof(h, V->objs, (size_t)V->nobjs * sizeof(VOb));
  h = sumof(h, V->example, n * sizeof(void *)); h = sumof(h, V->itemty, n);
  for (l = 1; l <= V->nloops; l++) {
    const VLoop *L = &V->loops[l];
    h = sumof(h, L, offsetof(VLoop, in)); h = sumof(h, L->phiof, sizeof(L->phiof));
    h = sumof(h, &L->nphi, sizeof(L->nphi));
  }
  for (r = V->chain[VO_NEW]; r; r = VI(r)->prev) h = sumof(h, vmodel(V, r), sizeof(VModel));
#if defined(LUAJ_T2CHECK)
  h = sumof(h, V->proof, n * sizeof(VProof));
#endif
  return sumof(h, &V->heads, sizeof(V->heads));
}


typedef struct Force {
  uint32_t n, period, hits, count;  /* (as tr_force and tr_hook need them) */
  const char *what;
  int kind, ver;
  struct Force *next;
} Force;

static Force *forced = NULL;  /* all of the process: code may be freed */

static void forcestats (void) {
  const Force *f;
  for (f = forced; f != NULL; f = f->next)
    fprintf(stderr, "[jit] force: %s to %c v%d: %u\n", f->what, "TIG"[f->kind],
            f->ver, f->hits);
}

static void offhook (lua_State *L, lua_Debug *ar) {
  UNUSED(ar); lua_sethook(L, NULL, 0, 0);
}

static uint64_t mixbits (uint64_t x) {
  x = (x ^ x >> 30) * 0xbf58476d1ce4e5b9u;
  x = (x ^ x >> 27) * 0x94d049bb133111ebu;
  return x ^ x >> 31;
}

/* 1 to 1023, small ones as likely as large ones */
static uint32_t forcenum (uint64_t h) {
  return 1 + ((uint32_t)(h >> 8) & ((1u << (h & 0xff) % 11) - 1));
}

unsigned luaJ_moment (unsigned n, uint64_t place) {
  static uint64_t count = 0;
  if (n <= INT_MAX) return n;
  return forcenum(mixbits(mixbits(n) + (place ? place : ++count))) - 1;
}

/* a stencil 'st' that counts for the exit 'x', before the item 't' */
static int forceitem (TR *R, int st, const Exit *x, const Item *t, uint64_t h) {
  Force *f = (Force *)calloc(1, sizeof(Force));
  int it;
  R->pc = t->srcpc; R->role = t->role;
  if (f == NULL || (it = newitem(R, st)) < 0) return -1;
  if (forced == NULL && luaJ_statson(R->L)) atexit(forcestats);
  f->next = forced; forced = f;
  /* a quarter of the checks fail again and again, but never each time: one that holds may
     lead back to itself (a hook costs time in proportion to the depth of the stack) */
  f->n = forcenum(h);
  f->period = (h >> 32 & 3) || st == JIT_ST_tr_hook ? 0 : 1 + forcenum(h >> 40);
  f->count = forcenum(h >> 20) / 8 + 1;
  f->what = luaJ_stencilname(st == JIT_ST_tr_exit ? st : t->st);
  f->kind = x->kind; f->ver = R->ref->nver + 1;
  R->items[it].pc0 = (uint64_t)(uintptr_t)offhook;
  R->items[it].pc1 = (uint64_t)(uintptr_t)f;
  return it;
}

/* the exit that can be forced before item 't', or a poll's */
static Ref *forceable (TR *R, Item *t, int *st) {
  const JitStencil *s;
  Ref *r, *res = NULL;
  int k;
  if (t->st == JIT_ST_t2_jmp) return NULL;
  if (t->st == JIT_ST_t2_pollj) t++;  /* (its exit is that jump) */
  s = luaJ_stencil(t->st);
  for (k = 0; k < s->nrel; k++) {
    int h = jit_strel(s)[k].id;
    const Exit *x;
    if (jit_strel(s)[k].target != JIT_T_HOLE || (r = holeref(t, h)) == NULL ||
        r->kind != K_EXIT) continue;
    x = &R->exits[r->v];
    if (x->kind == EX_INTERP) { if (!res) { res = r; *st = JIT_ST_tr_hook; } }
    else if ((h == JIT_HOLE_X0 || h == JIT_HOLE_X1) &&
             (t->t1 == NULL || x->pc == t->srcpc)) {
      res = r; *st = JIT_ST_tr_force;
    }
  }
  return res;
}

/* LUA_JIT_FORCE=SEED: checks fail on purpose ('force') and, if SEED is odd, the compiler takes
   some of its decisions by chance ('vchance').  With '-' after it: only what changes no sizes
   of memory */
static struct { int on, all; uint64_t seed; } forcing = {-1, 0, 0};

static int forces (void) {
  if (forcing.on < 0) {
    const char *s = getenv("LUA_JIT_FORCE");
    char *e = NULL;
    forcing.on = (s != NULL);
    if (s) { forcing.seed = strtoull(s, &e, 10); forcing.all = (*e != '-'); }
  }
  return forcing.on;
}

/* true for one of 'n' places: 'what' decides at 'pc' of 'frame' */
static int vchance (const VC *V, int frame, int pc, unsigned what, unsigned n) {
  const TR *R = V->R;
  if (!forces() || !forcing.all || !(forcing.seed & 1) || R->why) return 0;
  return (mixbits(mixbits(forcing.seed << 32 |
                          (uint32_t)V->frames[frame].scan->p->linedefined) +
                  ((uint64_t)pc << 32 | (uint64_t)R->ref->nver << 16 | (uint64_t)frame << 2 |
                   what)) >> 32) % n == 0;
}

/* Is the instruction at 'pc', just compiled, one of about 16 that are refused?  All that it did
   has to be undone, and it runs as in tier 1 then.  Not one that the compiler never refuses.
   'head': or the loop that begins there */
int vunlucky (const VC *V, int frame, int pc, int head) {
  const VFrame *F = &V->frames[frame];
  Instruction i = F->code[pc];
  OpCode op = GET_OPCODE(i);
  if (!head &&
      (op == OP_LFALSESKIP || op == OP_EXTRAARG || VISMMBIN(op) ||
       (frame == 0 && (op == OP_FORLOOP || op == OP_JMP || (op >= OP_RETURN && op <= OP_RETURN1) ||
                       V->tier1[pc - F->scan->head]))))
    return 0;
  return vchance(V, frame, pc, head != 0, 16);
}

/* does the loop that ends at 'pc' get its first turn compiled apart, needed or not? */
int vchancepeel (const VC *V, int pc) { return vchance(V, V->frame, pc, 2, 8); }

/* a new object is made a table before 'pc', needed or not: one of the state's.  Not one that
   can't be: that is no reason to refuse this instruction.  0: no room */
int vchancereal (VC *V, int pc) {
  int s;
  for (s = 0; s < V->nobnames; s++)
    if (VISOBJ(V->st.s[s].raw) && vchance(V, V->frame, pc + s, 3, 32)) {
      vreal(V, V->st.s[s].raw);
      if (V->R->why && V->cure != CURE_FULL) { vcut(V, VTHISINSTR); vforgive(V); }
      break;
    }
  return V->R->why == NULL;
}

/* a slot whose type is only a guess, and on which nothing depends yet, is expected to be of
   another type.  Not what a loop around here has for itself: no instruction asks for that */
void vchancetype (VC *V, int pc) {
  static const unsigned char other[] = {TY_INT, TY_FLT, TY_STR, TY_TAB, TY_BOOL, TY_NIL, TY_FN};
  int s;
  for (s = 0; s < V->top; s++) {
    VR r = V->st.s[s].raw;
    if (!VKNOWN(r) || !VGUESSED(r) || VI(r)->guess != 0 ||
        !vchance(V, V->frame, pc + s * 8, 3, 8) || vforslot(V, s)) continue;
    vwant(V, r, other[(forcing.seed + (unsigned)s + (unsigned)pc) % sizeof(other)]);
  }
}

int force (TR *R) {
  int it, k, n = R->nitems, *map;
  Item *old = R->items;
  if (!forces()) return 1;
  if ((map = (int *)tmem(R, (size_t)(n + 1) * sizeof(int))) == NULL) return 0;
  for (it = 0; it < R->nexits; it++) map[R->exits[it].item] = it + 1;
  R->items = NULL; R->nitems = R->maxitems = 0;
  for (it = 0; it < n; it++) {
    Item *t = &old[it];
    int st, x = map[it] - 1;
    /* (by the place, so that a seed does the same again) */
    uint64_t h = mixbits(mixbits(forcing.seed << 32 | (uint32_t)R->p->linedefined) +
                         ((uint64_t)R->head << 40 | (uint64_t)R->ref->nver << 20 |
                          (uint64_t)it));
    Ref *r = forceable(R, t, &st);
    map[it] = R->nitems;
    if (x >= 0 && forceitem(R, JIT_ST_tr_exit, &R->exits[x], t, h) < 0) break;
    /* (half of the checks, and fewer in later versions: they lead to more) */
    if (r != NULL && forcing.seed != 0 && (forcing.all || st != JIT_ST_tr_hook) &&
        (h >> 60) < (R->ref->nver > 2 ? 1u : 8u >> R->ref->nver)) {
      if ((k = forceitem(R, st, &R->exits[r->v], t, h)) < 0) break;
      R->items[k].x0 = *r;
    }
    if ((k = newitem(R, t->st)) < 0) break;
    R->items[k] = *t;
  }
  if (it < n) return fail(R, "out of memory");
  map[n] = R->nitems;
  for (it = 0; it < R->nitems; it++) {
    static const int holes[] = {JIT_HOLE_CONT, JIT_HOLE_TARGET, JIT_HOLE_SKIP,
      JIT_HOLE_X0, JIT_HOLE_X1, JIT_HOLE_X2, JIT_HOLE_XT, JIT_HOLE_POST};
    for (k = 0; k < 8; k++) {
      Ref *r = holeref(&R->items[it], holes[k]);
      if (r->kind == K_ITEM) *r = ref(K_ITEM, map[r->v]);
    }
  }
#define MAPPED(x)	((x) = (x) < 0 ? (x) : map[x])
  for (k = 0; k < R->nstubs; k++) MAPPED(R->stubs[k]);
  for (k = 0; k < R->nexits; k++) MAPPED(R->exits[k].item);
  return 1;
}

#endif


/* A build with -DVDUMP and VDUMP in the environment: what the region knows, its values, and its
   items */
#if defined(VDUMP)
static void vdumpfacts (const TR *R) {
  int k;
  for (k = 0; k < R->ver->nfact; k++) {
    const TRFact *f = &R->ver->fact[k];
    fprintf(stderr, "fact: op %d pc %d part %d tag %x failed %x level %d types %x\n", GET_OPCODE(*f->at.pc),
            (int)(f->at.pc - R->p->code) + 1, f->at.part, f->tag, f->failed, f->level, f->types);
  }
}

static void vdumpitems (const VC *V) {
  const TR *R = V->R;
  int k, b;
  for (k = 0; k < R->nitems && R->items[k].role < 2; k++) {
    const Item *t = &R->items[k];
    for (b = 0; b < V->nblocks + V->nloops; b++)
      if (R->stubs[b] == k) fprintf(stderr, " B%d:", b);
    fprintf(stderr, " %d %s a=%d", k, luaJ_stencilname(t->st), (int)t->a);
    if (t->target.kind != K_NEXT) fprintf(stderr, " -> %c%d", "?NBXIA"[t->target.kind], t->target.v);
    if (t->x0.kind) fprintf(stderr, " x%d", t->x0.v);
    fprintf(stderr, "\n");
  }
}

static void vdump (VC *V) {
  static const char *const N[] = {
#define OP(name,...)	#name,
#include "ljit_v_ops.h"
#undef OP
  };
  int b, j, ph; VR r;
  for (b = 0; b < V->nblocks; b++) {
    VBlock *B = &V->blocks[b];
    fprintf(stderr, "B%d era %d idom %d loop %d pred %d %d end %d\n", b, B->era, B->idom,
            B->loop, B->pred[0], B->pred[1], V->bpos[b]);
    for (ph = 0; ph < 2; ph++)
      for (r = ph ? B->first : B->phi; r; r = VI(r)->next) {
        const VIns *i = VI(r);
        if (V->need[r] == 0) continue;
        fprintf(stderr, "  %3d..%-3d %4d %c%-6s", V->pos[r], V->end[r], r,
                V->need[r] < 2 ? '?' : ' ', N[i->op]);
        for (j = 0; j < 3; j++) { VR o = j == 0 ? i->a : j == 1 ? i->b : i->c;
          if (o == 0) fprintf(stderr, " -");
          else if (ISK(o)) { if (VI(o)->ty == TY_FLT) fprintf(stderr, " %g", knum(V, o));
            else fprintf(stderr, " #%lld", (long long)KINT(o)); }
          else fprintf(stderr, " v%d", o); }
        fprintf(stderr, " k=%d d=%d ty=%d mem=%d", i->k, i->d, i->ty, i->mem);
        if (V->loc[r] != VNOLOC)
          fprintf(stderr, V->loc[r] >= 0 ? "  -> r%d" : "  -> m%d",
                  V->loc[r] >= 0 ? V->loc[r] : -1 - V->loc[r]);
        fprintf(stderr, " w%u\n", V->weight[r]);
      }
    fprintf(stderr, "  term %d -> %d %d snap %d\n", B->term, B->succ[0], B->succ[1], B->snap);
  }
  for (b = 1; b < V->nsnaps; b++) {
    fprintf(stderr, "snap %d pc %d:", b, V->snaps[b].pc + 1);
    for (j = 0; j < V->snaps[b].n; j++) {
      const VSlot *e = &V->snapslots[V->snaps[b].at + j];
      fprintf(stderr, " R%d=v%d", e->s, e->v);
    }
    fprintf(stderr, "\n");
  }
}
#endif

#endif
