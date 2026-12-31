/*
** $Id: ljit_v_lower.c $
** The region compiler (ljit_v.h): from bytecode to values
** See Copyright Notice in lua.h
*/


void vexit (VC *V, int pc, int kind) {
  VBlock *b = vblock(V, V->st.block);
  VR x = vsnap(V, pc, &V->st);
  b->term = VT_EXIT; b->kind = (unsigned char)kind; b->snap = x;
  V->st.dead = 1;
}

/* what a test of 'r' gives: 0, 1, or -1: not known */
int vtruth (VC *V, VR r) {
  int ty = VI(r)->ty;
  VDECIDED(r);
  if (ty == TY_OPT || ty == TY_WAYS) return -1;
  if (ty == TY_BOOL) return ISK(r) ? (int)KINT(r) : -1;
  return ty != TY_NIL;
}

int visnil (VC *V, VR r) {
  if (!VKNOWN(r)) return 0;
  VDECIDED(r);
  return VI(r)->ty == TY_NIL;
}

/* 'to', where the instruction at 'pc' goes; or if that is back, but not as the end of
   the loop there, the end of it */
static int vahead (const VC *V, int to, int pc) {
  const VScan *S = VF->scan;
  int end = (to > pc || to < S->head) ? pc : S->rows[vrowof(S, to, 0)].end;
  return end == pc ? to : end;
}

/* the current way goes to 'pc', further on */
void vgoto (VC *V, int pc, int cold) {
  const VScan *S = VF->scan;
  VHeld h;
  int s, self = VAT(S, pc) != pc;
  if (!self) pc = vthread(V, pc);
  if (pc < S->head || pc > S->end + self) { vexit(V, pc, EX_T1); return; }
  if (V->frame > 0 && !self && vknown(V, pc) && vreturn(V, pc)) return;
  vheld(V, &V->st, VAT(S, pc), &h);
  /* values of loops that it leaves */
  for (s = V->nloops ? 0 : V->nobnames; s < V->nobnames; s = VNEXT(s)) {
    VR r = V->st.s[s];
    if (r == VDEAD || !(r & VLAZY) || !vleaves(V, r & 0xff, pc)) continue;
    V->st.s[s] = h.on[s] ? RDSLOT(s) : VDEAD;
  }
  vpend(V, V->frame, pc, cold);
}

/* two ways lead on from the end of block 'b', which is a 'term' */
static int vfork (VC *V, int b, int term) {
  int k;
  vblock(V, b)->term = (unsigned char)term;
  for (k = 0; k < 2; k++) {
    int to = newblock(V, b, V->blocks[b].loop);
    vblock(V, b)->succ[k] = (VR)to;
    if (to == 0) return 0;
    vblock(V, to)->pred[0] = (VR)b; vblock(V, to)->np = 1;
  }
  return 1;
}

/* both ways after the comparison of 'a' and 'b' by 'cond' */
void vbranch (VC *V, int cond, VR a, VR b, VWays *w) {
  int at = V->st.block, res = -1;
  if (cond == VC_EQ && a == b && VI(a)->ty != TY_FLT) res = 1;
  else if (ISK(a) && ISK(b) && VI(a)->ty != TY_FLT) {
    lua_Integer x = KINT(a), y = KINT(b);
    res = cond == VC_LT ? x < y : cond == VC_LE ? x <= y : x == y;
  }
  w->to[0] = w->to[1] = 0;
  if (res >= 0) {
    w->to[res] = newblock(V, at, VLOOP);
    vfall(V, at, w->to[res]);
  }
  else {
    append(V, VO_CMP, 0, a, b, 0, cond, at);
    if (vfork(V, at, VT_CMP)) {
      w->to[1] = V->blocks[at].succ[0]; w->to[0] = V->blocks[at].succ[1];
    }
  }
  w->st = V->st;
}

/* the same for 'r', which may be nil: is it none? */
void vbranchnil (VC *V, VR r, VWays *w) {
  if (VI(r)->ty == TY_OPT) vbranch(V, VC_EQ, VI(r)->b, vconstint(V, 1), w);
  else {
    vbranch(V, VC_EQ, PURE(VO_TMPI, TY_INT, r, 0, 0), vconstint(V, LUA_VNIL), w);
    { int none = w->to[1]; w->to[1] = w->to[0]; w->to[0] = none; }
  }
}

/* on in the way where that is true ('is' 1), or in the other one; what became of the state
   since then is that of the way before.  Its block; 0: it is never taken */
int vtakeway (VC *V, const VWays *w, int is) {
  if (w->to[is] == 0) return 0;
  V->st = w->st; V->st.block = (VR)w->to[is];
  return w->to[is];
}

/* are there both?  (For a test that is never decided here: the caller has no answer then) */
int vbothways (const VC *V, const VWays *w) {
  int both = w->to[0] != 0 && w->to[1] != 0;
  UNUSED(V);
  vmust(V, both || V->R->why, 0, "is a test with one way");
  return both;
}

VR vmarker (VC *V) { return append(V, VO_NOP, 0, 0, 0, 0, 0, V->st.block); }

/* all values that 'pc' needs go to their slots, at the end of the block of 'q'; 'all':
   objects that no code reads again too, as they are not collected before that */
void vstoreall (VC *V, VState *q, int pc, int all) {
  VSet set = 0;  /* slots below VSETBITS that have another value now */
  unsigned char on[VFLD];
  int s;
  vlive(V, q, pc, on);
  for (s = 0; s < V->top; s++)  /* (first: it may leave) */
    if (on[s] && VOBNAME(q->s[s])) vrealinstate(V, q, q->s[s]);
  for (s = 0; s < V->top; s++) {
    VR r = q->s[s];
    int any = VKNOWN(r) && VI(r)->op == VO_SLOT && VI(r)->guess == 0;
    if (r == 0 || r == VDEAD) continue;
    if (!on[s] && !(all && VKNOWN(r) && (any || (ISPTR(VI(r)->ty) && !VISFNEW(r))))) continue;
    if (any && VI(r)->k < VSETBITS && !(set >> VI(r)->k & 1) &&
        V->blocks[VI(r)->block].era == VERA(q)) {
      if (VI(r)->k == s) continue;
      r = append(V, VO_COPY, 0, 0, 0, 0, s, q->block);
      vstored(V, r, q->snap);
      VNEW(r)->d = (VR)VI(q->s[s])->k;
      if (s < VSETBITS) set |= VSBIT(s);
      continue;
    }
    r = vread(V, q, s);
    if (VISFNEW(r)) {  /* and all that come after */
      for (vfnreal(V, r); s < V->top; s++)
        if (on[s] && VKNOWN(q->s[s]) && VISFNEW(q->s[s])) vfnreal(V, q->s[s]);
      return;
    }
    if (vinslot(V, r, s)) continue;
    if (VPAIR(r)) {
      vstored(V, append(V, VO_PUT, 0, VI(r)->a, 0, 0, s, q->block), q->snap);
      append(V, VO_PUT, 0, VI(r)->b, 0, 0, VPAIR(r) | s, q->block);
    }
    else vstored(V, append(V, VO_PUT, 0, r, 0, 0, s, q->block), q->snap);
    vmust(V, s >= VSETBITS || (V->written >> s & 1) || ISK(r) || vofslot(V, r, s), r,
          "goes to a slot that nobody writes");  /* (a constant, as an iterator: it is there) */
    if (s < VSETBITS) set |= VSBIT(s);
  }
}

/* an era begins in block 'b', at 'pc'; slots of 'set' have new values.  (Never in an inlined
   metamethod: 'V->written' does not have the slots of its frame.  And in no loop that has
   values in registers: a turn of it began with those of another era) */
int vnewera (VC *V, int b, int pc, int call, VSet set) {
  VEra *E;
  VState *q = &V->st;
  unsigned char on[VFLD];
  int s;
  VR mk;
  if (b == 0 || V->neras >= VMAXER - 1) return vfull(V, "v:eras");
  for (s = V->blocks[b].loop; s; s = V->loops[s].outer)
    vmust(V, V->loops[s].mem, 0, "is before an era that ends in a loop with registers");
  E = &V->eras[++V->neras];
  E->up = VERA(q); E->from = (VR)V->nir; E->call = call; E->depth = VF->depth;
  for (s = 0; s < V->top; s++) {
    int isnew = s >= VF->off && s < VF->off + VSLOTS && (set >> (s - VF->off) & 1);
    E->old[s] = isnew ? VDEAD : q->s[s];
    if (isnew) q->s[s] = 0;
  }
  vlive(V, q, pc, on);
  for (s = 0; s < V->top; s++) q->s[s] = on[s] ? 0 : VDEAD;
  for (; s < VFLD; s++) E->old[s] = VDEAD;
  memset(&q->s[VFLD], 0, (VNAMES - VFLD) * sizeof(VR));  /* (no objects) */
  vblock(V, b)->era = (VR)V->neras;
  E->block = q->block = (VR)b;
  E->snap = q->snap = vblock(V, b)->snap = vempty(V, pc);
  if (q->open != VOPENMEM) V->snaps[E->snap].open = q->open;  /* (two ways that meet) */
  mk = vmarker(V);
  for (s = 0; s < 64; s++) q->v[s] = mk;
  return V->R->why == NULL;
}

/* the instruction at 'pc' takes open values, up to L->top */
static int vtakes (Instruction i) {
  switch (GET_OPCODE(i)) {
    case OP_CALL: case OP_TAILCALL: case OP_RETURN: return GETARG_B(i) == 0;
    case OP_SETLIST: return GETARG_vB(i) == 0;
    default: return 0;
  }
}

#define VISEND(op)	((op) == OP_FORLOOP || (op) == OP_JMP)

/* 'pc' becomes a VO_T1, or with 'how' 0 something in the function that it calls; what
   only ends a loop makes all of that go by way of the slots */
void vsettier1 (VC *V, int pc, int how) {
  const VScan *S = V->frames[0].scan;
  VRow *w;
  if (how) V->tier1[pc - S->head] |= !VISEND(GET_OPCODE(S->p->code[pc]));
  if (how && GET_OPCODE(S->p->code[pc]) == OP_TFORCALL) V->tier1[pc + 1 - S->head] |= 1;
  for (w = S->rows; w < S->rows + S->nrows && w->head <= pc; w++) {  /* (loops around it
                                                                        change all) */
    int e = w->end;
    if (e < pc) continue;
    w->kill = ~(uint64_t)0;
    if (e <= S->end && GET_OPCODE(S->p->code[e]) == OP_TFORLOOP)
      { V->tier1[e - S->head] |= 2; V->tier1[e - 1 - S->head] |= 2; }  /* (see 'visfn') */
  }
}

/* is the C function 'f' expected in 'r', maybe with 'ex'? */
static int viscfn (const VC *V, VR r, const void *ex, lua_CFunction f) {
  if (r) ex = ISK(r) ? KPTR(r) : V->example[r];
  return (r == 0 || VI(r)->ty == TY_CFN) && ADDR(ex) == ADDR(f);
}

/* is 'o' a table with a Lua function as '__call'? */
static int viscallable (const VC *V, const TValue *o) {
  uint32_t nc;
  const Table *mt = o != NULL && ttistable(o) ? hvalue(o)->metatable : NULL;
  return mt != NULL && (o = nodeof(mt, VEVENT(V, TM_CALL), &nc)) != NULL && ttisLclosure(o);
}

/* is 'r', the iterator of a loop, called as a Lua function, or as a table? */
static int viterates (VC *V, VR r) {
  TValue o;
  if (VISOBJ(r)) return 1;  /* ('vcall' sees) */
  if (V->example[r] == NULL || VI(r)->ty == TY_FN) return V->example[r] != NULL;
  if (VI(r)->ty != TY_TAB) return 0;
  sethvalue(V->R->L, &o, (Table *)(uintptr_t)V->example[r]);
  return viscallable(V, &o);
}

/* is a Lua function, a table that calls one, or the iterator of 'pairs' or 'ipairs', expected in
   register 'a' of the region's function? */
static int visfn (VC *V, int a) {
  VR r = V->st.s[a];
  const void *ex = NULL;
  const TRFact *f;
  int ty, opt;
  if (r == VDEAD) return 0;
  ty = r == 0 ? vslottype(V, VERA(&V->st), a, &ex, &f, &opt) : VI(r = RD(a))->ty;
  if (ty == TY_TAB) return r ? viterates(V, r) : viscallable(V, frameval(V->R, a));
  return ty == TY_FN || (ty == TY_CFN && (viscfn(V, r, ex, luaJ_next) ||
                                               viscfn(V, r, ex, luaJ_ipairsaux)));
}

/* a VO_T1 of 'kind' for the instruction at 'pc', at the end of the current block */
static VR vputt1 (VC *V, int pc, int kind) {
  vstoreall(V, &V->st, pc, 1);
  return append(V, VO_T1, kind, 0, 0,
                vtakes(VF->code[pc]) && V->st.open != VOPENMEM ? V->st.open : 0,
                V->frame << 25 | pc, V->st.block);
}

/* The two ways on from the VO_T1 at 'pc', to '*n' and to where it jumps: that is done, and
   the other's block returned, or 0.  At OP_TFORLOOP they change places */
static int vt1fork (VC *V, int pc, int *n) {
  Instruction i = VF->code[pc];
  int b = V->st.block, loop = (GET_OPCODE(i) == OP_TFORLOOP);
  int t = luaJ_t1target(VF->scan->p, pc, JIT_HOLE_TARGET);
  VState st = V->st;
  if (!vfork(V, b, VT_T1)) return 0;
  if (loop) { int x = *n; *n = t; t = x; }
  else t = vahead(V, t, pc);
  if (!vnewera(V, V->blocks[b].succ[!loop], t, 1, vsets(i))) return 0;
  vgoto(V, t, 0);
  V->st = st;
  return V->blocks[b].succ[loop];
}

/* the instruction at 'pc' as in tier 1.  After OP_TFORLOOP the way is that to the
   next turn.  In an inlined function: one after which it goes on in one place */
int vtier1 (VC *V, int pc) {
  TR *R = V->R;
  Instruction i = VF->code[pc];
  OpCode op = GET_OPCODE(i);
  int b = V->st.block, n, loop = (op == OP_TFORLOOP);
  int two = VISCMP(op) || loop || op == OP_FORPREP;
  int open = (op == OP_CALL || op == OP_VARARG) && GETARG_C(i) == 0;
  int c, kind;
  const Proto *q = NULL;
  if (VF->pcall)
    return fail(R, "v:pcall");  /* (it may raise an error; nothing else does) */
  if (op == OP_TFORPREP && luaJ_target(VF->code, pc) >= V->frames[0].scan->end)
    return vfull(V, "v:loops");  /* (a 'break' of it ends the region) */
  kind = op == OP_CALL ? vdirect(V, pc, &q) : 0;
  if (kind == 2) {  /* (it stores the function) */
    if (V->nobjs) vsnapnow(V);  /* (an argument that becomes a table now needs an exit) */
    V->st.s[VF->off + GETARG_A(i)] = VDEAD;
  }
  vexis(V, vputt1(V, pc, kind), q);
  V->st.open = 0;
  n = VISCMP(op) ? pc + 2 : two ? pc + 1 :
      luaJ_t1target(VF->scan->p, pc, op == OP_TFORPREP ? JIT_HOLE_TARGET : JIT_HOLE_CONT);
  if ((c = two ? vt1fork(V, pc, &n) : newblock(V, b, VLOOP)) == 0) return 0;
  if (!two) vfall(V, b, c);
  if (!vnewera(V, c, n, !open, vsets(i))) return 0;
  if (open) V->st.open = VOPENMEM;
  if (op == OP_CALL && GET_OPCODE(VF->code[pc + 1]) == OP_TFORPREP)
    /* nothing to be closed (there is the variable of the last loop now) */
    V->eras[VERA(&V->st)].old[VF->off + GETARG_A(i) + 3] = vconstbits(V, TY_NIL, 0);
  if (op == OP_TFORPREP) {  /* and the calls of the iterator for the first turn */
    vsettier1(V, n, 1);
    return vtier1(V, n) && vtier1(V, n + 1);
  }
  if (loop || op == OP_FORPREP) return R->why == NULL;
  if (two || n != pc + 1) vgoto(V, n, 0);
  return R->why == NULL;
}

/* the type that 'r' has where it is no nil, as far as that can be guessed; or 0 */
static int vlikely (const VC *V, VR r) {
  int ty = VI(r)->ty;
  if (ty == TY_OPT) ty = VI(VI(r)->a)->ty;
  if (ty == TY_WAYS) ty = V->itemty[r];
  return ty == TY_NIL ? 0 : ty == TY_OBJ ? TY_TAB : ty == TY_MIX ? TY_FLT : ty;
}

/* spare slot 'k' becomes the value 'r', of any type, at the end of block 'b' */
void vputspare (VC *V, VR r, int k, int b) {
  int two = VPAIR(r);
  append(V, VO_PUT, 0, two ? VI(r)->a : r, 0, 0, VSPARE | k, b);
  if (two) append(V, VO_PUT, 0, VI(r)->b, 0, 0, VSPARE | two | k, b);
}

/* values of different types meet in block 'j', from the states 'x' and 'y': both ways
   put them into a slot above the frames */
VR vputany (VC *V, VR u, VR v, const VState *x, const VState *y, int j) {
  int w, k = vtospare(V, u, x->block);
  vputspare(V, v, k, y->block);
  if ((w = vlikely(V, u)) == 0) w = vlikely(V, v);
  return vanyin(V, k, w, j);
}

/* the return or tail call at 'pc' of the region's function, as in tier 1 */
static int vlast (VC *V, int pc) {
  VBlock *B = vblock(V, V->st.block);
  (void)vputt1(V, pc, 0);
  B->term = VT_LAST; B->snap = vempty(V, pc); V->st.dead = 1;
  return V->R->why == NULL;
}

/* both ways after the comparison at 'pc', which is that of 'x' and 'y' by 'cond'; or
   where 'x' is no boolean, what a test of it gives */
int vtest (VC *V, int pc, VR x, VR y, int cond) {
  const VFrame *F = VF;
  Instruction i = F->code[pc];
  int k = GETARG_k(i), to = luaJ_target(F->code, pc), w;
  VR v = x, opt = VI(x)->ty == TY_OPT ? x : 0;
  int none = VI(y)->ty == TY_NIL;
  VWays W;
  if (opt) { x = VI(opt)->b; y = vconstint(V, !none); }
  else if (VI(x)->ty == TY_WAYS) {  /* by its tag: 'y' is nil or a boolean, or 0: is it true? */
    VR tag = PURE(VO_TMPI, TY_INT, x, 0, 0);
    if (y == 0) { x = vconstint(V, LUA_VFALSE); y = tag; cond = VC_LT; }
    else {
      y = vconstint(V, VI(y)->ty == TY_NIL ? LUA_VNIL : KINT(y) ? LUA_VTRUE : LUA_VFALSE);
      x = tag;
    }
  }
  else if (cond == VC_EQ && VI(y)->ty == TY_BOOL && (w = vtruth(V, x)) >= 0) x = vkbool(V, w);
  vbranch(V, cond, x, y, &W);
  for (w = 0; w < 2; w++) {
    int b = vtakeway(V, &W, !w), t = (w ? !k : k) ? to : pc + 2;
    if (b == 0) continue;
    if (opt) v = vsettle(V, opt, w == none);
    if (GET_OPCODE(i) == OP_TESTSET && w != k)  /* (it may jump to the next one) */
      V->st.s[F->off + GETARG_A(i)] = VI(v)->ty == TY_BOOL ? vkbool(V, !w) : v;
    if (t == pc + 2) V->blocks[V->blocks[b].pred[0]].likely = (unsigned char)w;
    vgoto(V, vahead(V, t, pc), 0);
  }
  return V->R->why == NULL;
}

/* a string that is known to be a short one: of these, each is equal only to itself.
   (Not of others with so few characters: 'lua_pushexternalstring') */
static int vshort (const VC *V, VR r) {
  return ISK(r) ? ((const TString *)V->example[r])->tt == LUA_VSHRSTR
                : VI(r)->op == VO_LIBX && VI(r)->k == VL_CHAR;
}

/* `type(v) == "name"`, also of a variable that holds that type 'x' of a TY_WAYS: the
   number of the type or -1.  Where they are equal 'v' is expected to have that type */
static int vtypename (VC *V, VR x, const TString *name) {
  static const unsigned char tys[] = {TY_NIL, TY_BOOL, 0, TY_FLT, TY_STR, TY_TAB, TY_FN,
                                      TY_UD, TY_TH};
  int k;
  if (VI(x)->op != VO_LOAD || !ISK(VI(x)->a) ||
      KINT(VI(x)->a) != (lua_Integer)ADDR(&luaJ_name(V->R->L, 0))) return -1;
  for (k = LUA_NUMTYPES - 1; k >= 0 && name != luaJ_name(V->R->L, k); k--) ;
  if (k >= 0 && luaJ_name(V->R->L, LUA_TLIGHTUSERDATA) != name) {
    VR v = VI(VI(VI(x)->b)->a)->a;  /* (its tag & 15 is the index) */
    if (V->itemty[v] != tys[k] && !(k == LUA_TNUMBER && V->itemty[v] == TY_INT)) {
      vislike(V, v, tys[k]); vexis(V, v, NULL);
    }
    return k;
  }
  return -1;
}

/* 'x > 1' and 'x >= 1' are done as '1 < x' and '1 <= x' */
#define VTURNED(op)	((op) == OP_GTI || (op) == OP_GEI)

/* the second operand of the comparison 'i'; 'any': of any type, if need be */
static VR vright (VC *V, Instruction i, int any) {
  int b = GETARG_B(i);
  switch (GET_OPCODE(i)) {
    case OP_EQ: case OP_LT: case OP_LE: return any ? RDANY(b) : RDOPT(b);
    case OP_EQK: return vconstval(V, &VF->scan->p->k[b]);
    default: return vconstint(V, GETARG_sB(i));
  }
}

/* The test, or '==', at 'pc' of 'x', where the type of that, or what it says, need not
   be known.  -1: it has to */
static int vcmpany (VC *V, int pc, VR x) {
  Instruction i = VF->code[pc];
  OpCode op = GET_OPCODE(i);
  int k;
  VR y;
  if (op == OP_TEST || op == OP_TESTSET)
    return VI(x)->ty == TY_WAYS ? vtest(V, pc, x, 0, VC_EQ) : -1;
  y = vright(V, i, 1);
  if (op == OP_EQK || op == OP_EQI) {
    if (VI(x)->ty == TY_WAYS) {
      if (VI(y)->ty >= TY_BOOL) return vtest(V, pc, x, y, VC_EQ);
      if (VI(y)->ty == TY_STR ? vshort(V, y) : op == OP_EQI)
        return vtest(V, pc, PURE(VO_ANYEQ, TY_BOOL, x, y, 0), vkbool(V, 1), VC_EQ);
    }
    else if (VI(y)->ty == TY_STR && (k = vtypename(V, x, (const TString *)V->example[y])) >= 0)
      return vtest(V, pc, VI(x)->b, vconstint(V, k), VC_EQ);
  }
  if (VI(x)->ty != TY_WAYS && VI(y)->ty != TY_WAYS) return -1;
  /* (no type is taken for granted: that costs little, and a new version much) */
  x = vways(V, x); y = vways(V, y);
  return vtest(V, pc, WORLD(VO_SAME, TY_BOOL, x, y, 0), vkbool(V, 1), VC_EQ);
}

/* 'x == y', where 'x' may be nil and 'y' is none, or may be nil, too: the way where 'x'
   is nil ends here.  -1: on with '*x', which is none */
static int vcmpnil (VC *V, int pc, VR *x, VR y) {
  VWays w;
  vbranch(V, VC_EQ, VI(*x)->b, vconstint(V, 1), &w);
  if (vtakeway(V, &w, 0)) {
    (void)vsettle(V, *x, 0);
    if (!(VI(y)->ty == TY_OPT ? vtest(V, pc, y, vconstbits(V, TY_NIL, 0), VC_EQ) :
                                vtest(V, pc, vkbool(V, 0), vkbool(V, 1), VC_EQ))) return 0;
  }
  if (!vtakeway(V, &w, 1)) return 1;
  V->st.snap = 0;
  *x = vsettle(V, *x, 1);
  return -1;
}

/* 'x == y', where one or both may be nil */
static int vcmpopt (VC *V, int pc, VR *x, VR *y) {
  int done, turned = (VI(*y)->ty == TY_OPT);
  if (turned) VSWAP(*x, *y);
  if (VI(*x)->ty == TY_OPT && visnil(V, *y)) return vtest(V, pc, *x, *y, VC_EQ);
  if (VI(*x)->ty == TY_OPT && (done = vcmpnil(V, pc, x, *y)) >= 0) return done;
  if (VI(*y)->ty == TY_OPT && (done = vcmpnil(V, pc, y, *x)) >= 0) return done;
  if (turned) VSWAP(*x, *y);  /* ('__eq') */
  return -1;
}

/* 'x == y', where one or both are objects of the region: such a one is the same as no
   other value.  Then '*x' and '*y' are booleans to compare instead */
static void vcmpobj (VC *V, VR *x, VR *y) {
  if (*x != *y) {
    if (VISOBJ(*x) && vobevent(V, *x, TM_EQ)) *x = vreal(V, *x);
    if (VISOBJ(*y) && vobevent(V, *y, TM_EQ)) *y = vreal(V, *y);
    if (V->R->why) return;
  }
  if (VISOBJ(*x) && VISOBJ(*y)) { *y = vkbool(V, *x == *y); *x = vkbool(V, 1); }
  else if ((VISOBJ(*x) && VI(*y)->ty == TY_TAB) || (VISOBJ(*y) && VI(*x)->ty == TY_TAB)) {
    vnometa(V, VISOBJ(*x) ? *y : *x, TM_EQ);
    *x = vkbool(V, 0); *y = vkbool(V, 1);
  }
}

/* the comparison by 'op' of two strings becomes '*x == *y' */
static void vcmpstr (VC *V, OpCode op, VR *x, VR *y) {
  int le = (op == OP_LE);  /* x <= y: not y < x */
  if (op != OP_LT && !le) {
    if (ISK(*x)) VSWAP(*x, *y);
    if (ISK(*y) && vshort(V, *y) && vsubis(V, x, y)) return;
    if (*x == *y || (vshort(V, *x) && vshort(V, *y))) return;
    *x = PURE(VO_LIB, TY_BOOL, *x, *y, VL_EQ);
  }
  else *x = WORLD(VO_LIB, TY_BOOL, le ? *y : *x, le ? *x : *y, VL_LESS);  /* (the locale) */
  *y = vkbool(V, !le);
}

/* 'x == y' for two tables: maybe by '__eq' */
static int vcmptab (VC *V, int pc, VR x, VR y) {
  TR *R = V->R;
  VR fn = 0;
  VWays w;
  if (vfact(V, VF->code + pc) == NULL) {
    fn = vevent(V, x, TM_EQ);
    if (fn == 0 && R->why == NULL && vnoevent(V, x, TM_EQ)) {
      fn = vevent(V, y, TM_EQ);
      if (fn == 0 && R->why == NULL && vnoevent(V, y, TM_EQ))
        return vtest(V, pc, x, y, VC_EQ);
    }
  }
  if (fn == 0 || R->why) {  /* (tables of several classes) */
    vretry(V);
    x = WORLD(VO_LIB, TY_INT, x, y, VL_TABEQ);
    PURE(VO_IS, TY_INT, x, vconstint(V, 2), 1);
    return vtest(V, pc, x, vconstint(V, 1), VC_EQ);
  }
  vbranch(V, VC_EQ, x, y, &w);
  if (vtakeway(V, &w, 1) && !vtest(V, pc, vkbool(V, 1), vkbool(V, 1), VC_EQ)) return 0;
  if (!vtakeway(V, &w, 0)) return V->R->why == NULL;
  V->st.snap = 0;
  return vevcall(V, pc, fn, x, y, 0, VF->scan->p->maxstacksize);
}

/* 'x < y' or 'x <= y' at 'pc' by a metamethod.  With nil it is an error or, more likely,
   a field seen too early: the region leaves there and learns its type.  (Not where one is
   a constant: programs gain and lose by what else is inlined then) */
static int vcmpevent (VC *V, int pc, VR x, VR y, int cond) {
  Instruction i = VF->code[pc];
  if (GET_OPCODE(i) < OP_LTI && (VI(x)->ty == TY_NIL || VI(y)->ty == TY_NIL)) {
    vexit(V, pc, EX_T1);
    return 1;
  }
  if (GET_OPCODE(i) >= OP_LTI && GETARG_C(i)) y = vtoflt(V, y);
  if (!ISNUM(x) && VI(x)->ty != TY_TAB && !VISOBJ(x)) return fail(V->R, "v:compare");
  if (V->R->why) return 0;
  if (VTURNED(GET_OPCODE(i))) VSWAP(x, y);
  return vevcall(V, pc, vbinevent(V, x, y, cond == VC_LT ? TM_LT : TM_LE), x, y, 0,
                 VF->scan->p->maxstacksize);
}

/* the comparison or test at 'pc' */
static int vcompare (VC *V, int pc) {
  TR *R = V->R;
  Instruction i = VF->code[pc];
  OpCode op = GET_OPCODE(i);
  int reg = op == OP_TESTSET ? GETARG_B(i) : GETARG_A(i), done, cond;
  int eq = (op == OP_EQ || op == OP_EQK || op == OP_EQI);
  int test = (op == OP_TEST || op == OP_TESTSET);
  VR x = RDANY(reg), y;
  if ((eq || test) && (done = vcmpany(V, pc, x)) >= 0) return done;
  x = RDOPT(reg);
  if (test) return vtest(V, pc, x, vkbool(V, 1), VC_EQ);
  y = vright(V, i, 0);
  if (eq && (done = vcmpopt(V, pc, &x, &y)) >= 0) return done;
  x = vsome(V, x); y = vsome(V, y);
  if (!eq) (void)vnumbers(V, x, y);
  VDECIDED(x); VDECIDED(y);
  if (R->why) return 0;
  cond = eq ? VC_EQ : op == OP_LT || op == OP_LTI || op == OP_GTI ? VC_LT : VC_LE;
  if (eq && (VISOBJ(x) || VISOBJ(y))) vcmpobj(V, &x, &y);
  if (R->why) return 0;
  if (ISNUM(x) && ISNUM(y)) {
    if (VI(x)->ty != VI(y)->ty || VI(x)->ty == TY_MIX) {  /* as floats */
      VR tag;
      x = vfloatof(V, x, &V->st, pc, &tag); y = vfloatof(V, y, &V->st, pc, &tag);
      if (R->why) return 0;
      if (!ISK(x)) VOLD(x)->exact = 1;  /* (as in 'vexacts') */
      if (!ISK(y)) VOLD(y)->exact = 1;
    }
    if (VTURNED(op)) VSWAP(x, y);
  }
  else if (VI(x)->ty == TY_STR && VI(y)->ty == TY_STR) {
    vcmpstr(V, op, &x, &y); cond = VC_EQ;
  }
  else if (!eq) return vcmpevent(V, pc, x, y, cond);
  else if (VI(x)->ty != VI(y)->ty) { x = vkbool(V, 0); y = vkbool(V, 1); }
  else if (VI(x)->ty == TY_NIL) y = x;
  else if (x != y && VI(x)->ty == TY_TAB) return vcmptab(V, pc, x, y);
  else if (x != y && VI(x)->ty == TY_UD) return fail(R, "v:compare");  /* ('__eq') */
  return vtest(V, pc, x, y, cond);
}

/* operand C of a store */
VR voperandc (VC *V, Instruction i) {
  int c = GETARG_C(i);
  VR v = GETARG_k(i) ? vconstval(V, &VF->scan->p->k[c]) : RDANY(c);
  return VI(v)->ty == TY_WAYS ? v : vsome(V, v);  /* (any type: 'vsetany') */
}

/* register 'a' as a key */
static VR vkeyof (VC *V, int a) {
  VR r = RDANY(a);
  return VI(r)->ty == TY_WAYS && (vseveral(V) || vfltkey(V, r)) ? r : RD(a);
}

/* the table 't' seen has a class: an '__index' */
int vclassed (const VC *V, VR t) {
  const Table *h = vtable(V, t);
  return h != NULL && fasttm(V->R->L, h->metatable, TM_INDEX) != NULL;
}

/* Does a loop over 'ipairs' look at each item, not at the number of those of one type?
   So if there are none yet, the loop has a VO_T1, or a check of that failed, at its call
   'pc' or its end; but for a table that has a class not if that was before (VO_RUN, not
   VO_RUNM) */
unsigned char veach (VC *V, int pc, int end, VR t) {
  const Instruction *code = VF->code;
  int all = vclassed(V, t) ? ~FAILED_PLACE : ~0;
  TValue o;
  return vseen(V, t, 1, &o) == 0 || ((vfailed(V, code + pc) | vfailed(V, code + end)) & all) ||
         VF->scan->rows[vrowof(VF->scan, end + 2 - GETARG_Bx(code[end + 1]), 1)].kill ==
         ~(uint64_t)0;
}

/* The SETFIELD at 'pc' may be that of a constructor whose table has all its keys from
   the start: can the value be stored there?  It is no nil then ('luaJ_h_nilfield') */
static int vnotnew (VC *V, int pc) {
  Instruction i = VF->code[pc];
  VR v;
  if (luaJ_t1select(VF->scan->p)[pc].tpl == NULL || GETARG_k(i)) return 1;
  v = voperandc(V, i); VDECIDED(v);
  if (VI(v)->ty == TY_WAYS && vfact(V, VF->code + pc) == NULL) {
    vnotnil(V, v);
    return 1;
  }
  return !VMAYNIL(v);
}

/* the table 'r' in register 'b'; without an example what the register holds now is one */
static VR vliketable (VC *V, VR r, int b) {
  const TValue *o = frameval(V->R, VF->off + b);
  if (V->R->why == NULL && VI(r)->ty == TY_TAB && V->example[r] == NULL && !V->R->early)
    vexof(V, r, o);
  return r;
}

/* the store at 'pc'.  0: it is none */
static int vstore (VC *V, int pc) {
  Instruction i = VF->code[pc];
  const TValue *k = VF->scan->p->k;
  int a = GETARG_A(i), b = getarg(i, POS_B, SIZE_B);
  switch (GET_OPCODE(i)) {
    case OP_SETUPVAL: vupval(V, b, RD(a)); return 1;
    case OP_SETTABLE: vitem(V, RD(a), vkeyof(V, b), voperandc(V, i)); return 1;
    case OP_SETI: vitem(V, RD(a), vconstint(V, b), voperandc(V, i)); return 1;
    case OP_SETFIELD:
      if (!vnotnew(V, pc)) return !fail(V->R, "v:nil field");
      vsetfield(V, RD(a), tsvalue(&k[b]), voperandc(V, i)); return 1;
    case OP_SETTABUP:
      vsetfield(V, vupval(V, a, 0), tsvalue(&k[b]), voperandc(V, i)); return 1;
    default: return 0;
  }
}

/* the arithmetic of the instruction 'i' */
static VR varithop (VC *V, Instruction i) {
  static const unsigned char ops[] = {VO_ADD, VO_SUB, VO_MUL, VO_MOD, 0, VO_DIV,
    VO_IDIV, VO_BAND, VO_BOR, VO_BXOR, VO_SHL, VO_SHR};  /* (0: '^') */
  OpCode op = GET_OPCODE(i);
  int b = getarg(i, POS_B, SIZE_B), c = getarg(i, POS_C, SIZE_C);
  const Proto *p = VF->scan->p;
  const TValue *k = c < p->sizek ? &p->k[c] : NULL;  /* (no constants: 'p->k' is NULL) */
  VR r;
  switch (op) {
    case OP_UNM:
      r = vonlyflt(V, RD(b));
      if (!vnumbers(V, r, r)) return (VR)fail(V->R, "v:operand");
      return VI(r)->ty == TY_INT ? vintarith(V, VO_SUB, vconstint(V, 0), r)
                                 : PURE(VO_NEG, TY_FLT, r, 0, 0);
    case OP_ADDI: return varith(V, VO_ADD, RD(b), vconstint(V, GETARG_sC(i)));
    case OP_SHRI: return varith(V, VO_SHR, RD(b), vconstint(V, GETARG_sC(i)));
    case OP_SHLI: return varith(V, VO_SHL, vconstint(V, GETARG_sC(i)), RD(b));
    case OP_BNOT: return varith(V, VO_BXOR, RD(b), vconstint(V, -1));
    case OP_POWK: return vpow(V, RD(b), vconstval(V, k));
    case OP_POW: return vpow(V, RD(b), RD(c));
    default: break;
  }
  if (op >= OP_ADDK && op <= OP_BXORK)
    return varith(V, ops[op - OP_ADDK], RD(b), vconstval(V, k));
  if (op >= OP_ADD && op <= OP_SHR) return varith(V, ops[op - OP_ADD], RD(b), RD(c));
  return (VR)fail(V->R, "v:instruction");
}

/* one instruction */
static int vlower (VC *V, int pc) {
  TR *R = V->R;
  Instruction i = VF->code[pc];
  const TValue *k = VF->scan->p->k;
  VR *ra = &V->st.s[VF->off];
  VR t;
  int a = GETARG_A(i), b = getarg(i, POS_B, SIZE_B), c = getarg(i, POS_C, SIZE_C);
  VR r = 0;
  if (V->nobjs || GET_OPCODE(i) == OP_NEWTABLE) {
    int x = vlowobj(V, pc);
    if (x >= 0) return x;
  }
  if (vstore(V, pc)) return R->why == NULL;
  switch (GET_OPCODE(i)) {
    case OP_CLOSE:
      vfnsclosed(V, pc, VF->off + a);
      WORLD(VO_CLOSED, 0, 0, 0, VF->off + a); return R->why == NULL;
    case OP_MOVE: r = RDANY(b); break;
    case OP_LOADI: r = vconstint(V, GETARG_sBx(i)); break;
    case OP_LOADF: r = vconstflt(V, cast_num(GETARG_sBx(i))); break;
    case OP_LOADK: r = vconstval(V, &k[GETARG_Bx(i)]); break;
    case OP_LOADFALSE: r = vkbool(V, 0); break;
    case OP_LOADTRUE: r = vkbool(V, 1); break;
    case OP_LFALSESKIP:
      ra[a] = vkbool(V, 0);
      vgoto(V, pc + 2, 0);
      return R->why == NULL;
    case OP_LOADNIL:
      r = vconstbits(V, TY_NIL, 0);
      while (b-- > 0) ra[a + b + 1] = r;
      break;
    case OP_NOT:
      r = RDOPT(b); VDECIDED(r);
      r = VI(r)->ty == TY_OPT ? PURE(VO_BXOR, TY_BOOL, VI(r)->b, vconstint(V, 1), 0) :
          VI(r)->ty != TY_BOOL ? vkbool(V, VI(r)->ty == TY_NIL) :
          ISK(r) ? vkbool(V, !KINT(r)) : PURE(VO_BXOR, TY_BOOL, r, vconstint(V, 1), 0);
      break;
    case OP_GETUPVAL: r = vupval(V, b, 0); break;
    case OP_GETTABLE: r = vitem(V, RD(b), vkeyof(V, c), 0); break;
    case OP_GETI: r = vitem(V, RD(b), vconstint(V, c), 0); break;
    case OP_GETFIELD:
      t = RD(b);
      vallturns(V, t, tsvalue(&k[c]), b);
      r = vgetfield(V, vliketable(V, t, b), tsvalue(&k[c]));
      V->again = 0;
      break;
    case OP_VARARG: return vvarargs(V, i);
    case OP_GETVARG:
      if ((r = vgetextra(V, RD(c), 'n')) == 0) return fail(R, "v:vararg");
      break;
    case OP_SELF:
      t = RD(b); VDECIDED(t);
      r = vmethod(V, vliketable(V, t, b), tsvalue(&k[c]));
      if (R->why) return 0;
      ra[a + 1] = t; break;
    case OP_GETTABUP: r = vgetfield(V, vupval(V, b, 0), tsvalue(&k[c])); break;
    case OP_CLOSURE: r = vnewfn(V, pc); break;
    case OP_LEN:
      r = RD(b);
      if (VI(r)->ty == TY_STR) r = vstrlen(V, r);
      else if (!ISTAB(r)) return 0;
      else r = TAGGED(VO_LEN, TY_INT, r, 0, 0);
      break;
    case OP_CONCAT: r = vconcat(V, a, b); break;
    default: r = varithop(V, i);
  }
  if (R->why) return 0;
  ra[a] = r;
  return 1;
}

/* can this be a VO_T1 in an inlined function?  It goes on in one place, and leaves
   nothing behind that a return of the function has to end */
int vsimple (Instruction i) {
  OpCode op = GET_OPCODE(i);
  switch (op) {
    case OP_CALL: return GETARG_B(i) != 0 && GETARG_C(i) != 0;
    case OP_VARARG: return GETARG_C(i) != 0;
    case OP_SETLIST: return GETARG_vB(i) != 0;
    case OP_JMP: case OP_CLOSE: case OP_TBC: case OP_CLOSURE: case OP_VARARGPREP: return 0;
    default: return !VISCMP(op) && !VISLAST(op) && !VISMMBIN(op) &&
                    !(op >= OP_FORLOOP && op <= OP_TFORLOOP);
  }
}

/* the loop 'row', which has no counter, begins at 'pc' */
static int vloophead (VC *V, int row, int pc) {
  int b = V->st.block;
  if ((V->blocks[b].snap || b == 0) && (V->nblocks > 1 || pc != VF->scan->head || V->frame > 0)) {
    if ((V->st.block = (VR)newblock(V, b, VLOOP)) == 0) return 0;  /* (what is put before it has
                                                                its exit) */
    vfall(V, b, V->st.block);
  }
  return vopen(V, row, -1, 0);
}

/* is the loop 'row' open? */
static int visopen (const VC *V, int row) {
  int l = VLOOP;
  while (l && (V->loops[l].row != row || V->loops[l].frame != V->frame)) l = V->loops[l].outer;
  return l != 0;
}

/* is the instruction at 'pc' of the region's function to be done as in tier 1? */
static int vist1 (VC *V, int pc) {
  Instruction i = VF->code[pc];
  int t1 = V->tier1[pc - VF->scan->head];
  return (t1 & 1) || (t1 == 2 && !visfn(V, GETARG_A(i))) ||
         (vtakes(i) && V->st.open == VOPENMEM && GET_OPCODE(i) < OP_TAILCALL);
}

/* so it is */
static int vast1 (VC *V, int pc) {
  Instruction i = VF->code[pc];
  OpCode op = GET_OPCODE(i);
  if (!vtier1(V, pc)) return -1;
  if (op == OP_TFORLOOP) return vback(V, pc, vrowof(VF->scan, luaJ_target(VF->code, pc), 1), -1, 0);
  if ((op == OP_FORPREP || op == OP_TFORPREP) &&
      !vopen(V, vrowof(VF->scan, pc + 1, 1), op == OP_FORPREP ? GETARG_A(i) : -1, 0)) return -1;
  return pc + 1;
}

/* The call at 'pc' of a C function that gives a generic loop its iterator: 'pairs' or
   'ipairs', or else tier 1 does it */
static int vforcall (VC *V, int pc) {
  int p = vpairs(V, GETARG_A(VF->code[pc]), GETARG_B(VF->code[pc]));
  if (p != 0) return p > 0 ? pc + 1 : vrefuse(V, NULL);
  if (!vipairs(V, pc)) return vrefuse(V, NULL);
  return pc + (VF->seen[vrowof(VF->scan, pc + 2, 1)].at.each ? 1 : 2);
}

/* the TFORPREP at 'pc': on with the first turn of 'next' or 'ipairs', or with the call
   of a Lua function at the loop's end */
static int vforin (VC *V, int pc) {
  Instruction i = VF->code[pc];
  int a = GETARG_A(i), call;
  VR c, *ra = &V->st.s[VF->off + a];
  if (VI(RD(a))->ty == TY_CFN) {
    if (RD(a) == vconstbits(V, TY_CFN, ADDR(luaJ_ipairsaux))) return vlistturn(V, pc, a, 1);
    return vnextturn(V, pc, a, 1);
  }
  if ((V->frame == 0 && !visfn(V, a)) || !viterates(V, RD(a)) ||
      vtruth(V, c = RD(a + 3)) != 0) return vrefuse(V, "v:iterator");
  ra[3] = RD(a + 2); ra[2] = c;
  if (V->R->why) return vrefuse(V, NULL);
  if ((call = pc + 1 + GETARG_Bx(i)) > VF->scan->end) {  /* ('break' always ends its turn) */
    vgoto(V, call, 0);
    return pc + 1;
  }
  vloopat(V, &VF->seen[vrowof(VF->scan, pc + 1, 1)])->peel = PEEL_CALL;
  return call;
}

/* the FORLOOP at 'pc', or a TFORCALL of 'next' or 'ipairs' */
static int vnextloop (VC *V, int pc) {
  Instruction i = VF->code[pc];
  int a = GETARG_A(i), p = 0, turn = (GET_OPCODE(i) == OP_FORLOOP);
  if (!turn) {
    const VSeen *seen = &VF->seen[vrowof(VF->scan, luaJ_target(VF->code, pc + 1), 1)];
    if (viscfn(V, RD(a), NULL, luaJ_next)) p = vnextturn(V, pc, a, 0);
    else if (!seen->at.each && (V->loops[VLOOP].run || seen->at.peel == PEEL_NOW)) turn = 1;
    else p = vlistturn(V, pc, a, 0);
  }
  if (turn) p = vturn(V, pc);
  if (p > VF->scan->end && !V->st.dead) vexit(V, p, EX_T1);
  return p;
}

/* the TFORLOOP at 'pc', after the call of a Lua function: on until that gives nil.  (No way
   whose value is known as nil comes here) */
static int vwhile (VC *V, int pc) {
  int s = GETARG_A(VF->code[pc]) + 3;
  VR r = RDOPT(s);
  if (visnil(V, r)) return vrefuse(V, "v:iterator");
  if (VI(r)->ty == TY_OPT || VI(r)->ty == TY_WAYS) {
    VWays w;
    vbranchnil(V, r, &w);
    if (vtakeway(V, &w, 0)) vgoto(V, pc + 1, 0);
    if (!vtakeway(V, &w, 1)) return V->R->why ? -1 : pc + 1;
    if (VI(r)->ty == TY_OPT) V->st.s[VF->off + s] = vsettle(V, r, 1);
  }
  return vback(V, pc, vrowof(VF->scan, luaJ_target(VF->code, pc), 1), -1, 0);
}

/* the call or tail call at 'pc' */
static int vcallat (VC *V, int pc) {
  int f = V->frame;
  if (V->st.open != VOPENMEM && vcall(V, pc))
    return V->frame == f ? pc + 1 : VF->nextra > 0;  /* (done: OP_VARARGPREP) */
  if (V->frame > 0 || GET_OPCODE(VF->code[pc]) == OP_CALL) return vrefuse(V, NULL);
  if (V->cure >= CURE_LOOP) return -1;
  vcut(V, 0); vforgive(V);
  return vlast(V, pc) ? pc + 1 : -1;
}

/* The read or store of a field at 'pc' (in GETTABLE: with a key that is known) where
   '__index' or '__newindex' is a function: its call.  -1: it is none */
static int vfieldcall (VC *V, int pc) {
  Instruction i = VF->code[pc];
  OpCode op = GET_OPCODE(i);
  int set = (op == OP_SETFIELD || op == OP_SETTABUP), a = GETARG_A(i);
  int at = set ? a : GETARG_B(i), k = set ? GETARG_B(i) : GETARG_C(i);
  VR key = op == OP_GETTABLE ? RDANY(k) : vkname(V, tsvalue(&VF->scan->p->k[k]));
  VR t, h, v, fn;
  if (!ISK(key) || VI(key)->ty != TY_STR || !vshort(V, key))
    return vkeycall(V, pc, RD(at), vkeyof(V, k), 0, a);
  t = h = (op == OP_GETTABUP || op == OP_SETTABUP) ? vupval(V, at, 0) : RD(at);
  v = set ? voperandc(V, i) : 0;
  if (V->R->why) return 0;
  if ((fn = vindexer(V, &h, (const TString *)V->example[key], v)) == 0) return -1;
  if (op == OP_SELF) V->st.s[VF->off + a + 1] = t;
  return vevcall(V, pc, fn, h, key, v, a);
}

/* may 'r' have a metamethod?  A table without a metatable may be a wrong guess, too */
static int vhasmeta (const VC *V, VR r) {
  const Table *h = vtable(V, r);
  return VISOBJ(r) || (VI(r)->ty == TY_TAB && h != NULL && h->metatable != NULL);
}

/* the call of the metamethod of the instruction at 'pc', if it is one that calls Lua
   code and has one: 1, or 0: refused.  -1: it is none */
static int vmetacall (VC *V, int pc) {
  Instruction i = VF->code[pc], mm;
  VR x, y;
  TMS e;
  switch (GET_OPCODE(i)) {
    case OP_GETFIELD: case OP_SELF: case OP_SETFIELD: case OP_GETTABUP: case OP_SETTABUP:
    case OP_GETTABLE: return vfieldcall(V, pc);
    case OP_GETI:
      return vkeycall(V, pc, RD(GETARG_B(i)), vconstint(V, GETARG_C(i)), 0, GETARG_A(i));
    case OP_SETTABLE: case OP_SETI:
      y = GET_OPCODE(i) == OP_SETI ? vconstint(V, GETARG_B(i)) : vkeyof(V, GETARG_B(i));
      if (ISK(y) && VI(y)->ty == TY_STR) return -1;
      return vkeycall(V, pc, RD(GETARG_A(i)), y, voperandc(V, i), VF->scan->p->maxstacksize);
    case OP_UNM: case OP_BNOT: case OP_LEN:
      e = GET_OPCODE(i) == OP_LEN ? TM_LEN : GET_OPCODE(i) == OP_UNM ? TM_UNM : TM_BNOT;
      x = RD(GETARG_B(i));
      if (!vhasmeta(V, x) || ((y = vevent(V, x, e)) == 0 && e == TM_LEN)) return -1;
      return vevcall(V, pc, y, x, x, 0, GETARG_A(i));
    case OP_CONCAT: {
      int a = GETARG_A(i);
      if (GETARG_B(i) != 2) return -1;
      x = RD(a); y = RD(a + 1);
      if (!vhasmeta(V, x) && !vhasmeta(V, y)) return -1;
      return vevcall(V, pc, vbinevent(V, x, y, TM_CONCAT), x, y, 0, a);
    }
    default:
      mm = pc < VF->scan->end ? VF->code[pc + 1] : 0;
      if (!VISMMBIN(GET_OPCODE(mm))) return -1;
      x = RD(GETARG_A(mm)); y = GET_OPCODE(mm) == OP_MMBIN ? RD(GETARG_B(mm)) : x;
      if (!vhasmeta(V, x) && !vhasmeta(V, y)) return -1;
      return vopcall(V, pc + 1);
  }
}

/* Is an operand of the instruction at 'pc', in an inlined function, known to be nil?  That
   is an error or, more likely, a way that these arguments never take: the function of
   another call.  (Without this the whole outer call would be done as in tier 1) */
static int vnilop (VC *V, int pc) {
  Instruction i = VF->code[pc], mm = pc < VF->scan->end ? VF->code[pc + 1] : 0;
  OpCode op = GET_OPCODE(i), m = GET_OPCODE(mm);
  VR x, y;
  if (V->frame == 0) return 0;
  if (VISMMBIN(m)) {
    x = RDANY(GETARG_A(mm)); y = m == OP_MMBIN ? RDANY(GETARG_B(mm)) : x;
  }
  else if (op == OP_GETTABLE || op == OP_GETI || op == OP_GETFIELD || op == OP_SELF ||
           op == OP_UNM || op == OP_LEN) x = y = RDANY(GETARG_B(i));
  else return 0;
  if (V->R->why) return 0;
  if (VI(x)->ty == TY_TAB || VI(y)->ty == TY_TAB) return 0;  /* (it may have a metamethod) */
  return (VI(x)->ty == TY_NIL && !(VGUESSED(x) && VI(x)->guess == 0)) ||
         (VI(y)->ty == TY_NIL && !(VGUESSED(y) && VI(y)->guess == 0));
}

/* The instruction at 'pc', where a way leads; where to go on, which is 0 in a function
   that is inlined there; or -1 */
static int vinstr (VC *V, int pc) {
  VFrame *F = VF;
  Instruction i = F->code[pc];
  OpCode op = GET_OPCODE(i);
  const TRFact *fact;
  const VScan *S = F->scan;
  int p, row = S->row[pc - S->head];
  for (; row < S->nrows && S->rows[row].head == pc; row++) {  /* the loops that begin here */
    int end = S->rows[row].end;
    if (end == NOEND || visopen(V, row) || F->seen[row].at.peel == PEEL_NOW ||
        (end > S->end ? V->frame > 0  /* ('vselfturn') */
                      : GET_OPCODE(F->code[end]) == OP_FORLOOP)) continue;
    vremember(V, &V->loops[VTHISINSTR]);  /* (it may find no room for its values) */
    if (!vloophead(V, row, pc)) return -1;
    if (V->frame > 0 && vunlucky(V, V->frame, pc, 1)) { V->R->why = "v:unlucky"; return -1; }
  }
  V->alt = V->st.alt; V->st.alt = 0;
  if (V->alt && V->alt != VREAL) vnextfn(V, pc);
  /* (for when it is refused later) */
  vremember(V, &V->loops[VTHISINSTR]);
  vchancetype(V, pc);
  if (op != OP_JMP && !vchancereal(V, pc)) return -1;
  if (op != OP_JMP) vsnapnow(V);  /* (early: before there are values between instructions) */
  if (viserror(V, pc) && valways(V)) return vrefuse(V, "v:error");
  if ((p = viserror(V, pc) || vnilop(V, pc)) || vneverread(V, pc)) {  /* (the last learns) */
    vexit(V, pc, p ? EX_T1 : EX_GUARD);
    return pc + 1;
  }
  if (V->frame == 0 && vist1(V, pc)) return vast1(V, pc);
  if ((fact = vfact(V, F->code + pc)) != NULL && vnolearn(fact) &&
      !(V->frame == 0 && VISEND(op) && (VLOOP == 0 || V->loops[VLOOP].mem))) {
    if (op == OP_FORLOOP) { V->R->why = "v:failed"; return -1; }
    return vrefuse(V, "v:failed");
  }
  switch (op) {
    case OP_JMP:
      p = vahead(V, luaJ_target(F->code, pc), pc);
      if (p <= pc && p >= S->head) return vback(V, pc, vrowof(S, p, 0), -1, 0);
      vgoto(V, p, 0);
      return pc + 1;
    case OP_LT: case OP_LE: case OP_EQ: case OP_EQK: case OP_EQI: case OP_LTI:
    case OP_LEI: case OP_GTI: case OP_GEI: case OP_TEST: case OP_TESTSET:
      p = V->frame;
      if (!vcompare(V, pc)) return vrefuse(V, NULL);
      return V->frame == p ? pc + 1 : 0;
    case OP_FORPREP:
      if (!vforprep(V, pc)) return vrefuse(V, NULL);
      if (V->st.dead) return pc + 1;
      return vopen(V, vrowof(S, pc + 1, 1), GETARG_A(i), 0) ? pc + 1 : -1;
    case OP_TFORPREP: return vforin(V, pc);
    case OP_TFORLOOP: return vwhile(V, pc);
    case OP_TFORCALL:
      if (VI(RD(GETARG_A(i)))->ty != TY_CFN) return vcall(V, pc) ? 0 : vrefuse(V, NULL);
      return vnextloop(V, pc);
    case OP_FORLOOP: return vnextloop(V, pc);
    case OP_RETURN: case OP_RETURN0: case OP_RETURN1:
      return (V->frame == 0 ? vlast(V, pc) : vreturn(V, pc)) ? pc + 1 : -1;
    case OP_CALL: case OP_TAILCALL:
      if (GET_OPCODE(F->code[pc + 1]) == OP_TFORPREP &&
          VI(RD(GETARG_A(i)))->ty == TY_CFN) return vforcall(V, pc);
      return vcallat(V, pc);
    case OP_MMBIN: case OP_MMBINI: case OP_MMBINK: case OP_EXTRAARG: return pc + 1;
    case OP_VARARG:
      if (vpasson(V, pc) || vselect(V, pc)) return pc + 2;  /* (the call is done, too) */
      break;
    default:
      if ((p = vmetacall(V, pc)) >= 0)
        return p == 0 || V->R->why ? vrefuse(V, NULL) : V->st.dead ? pc + 1 : 0;
  }
  return vlower(V, pc) ? pc + 1 : vrefuse(V, NULL);
}

/* The region begins in a loop with a counter, or in one of 'next' or 'ipairs': that is
   opened.  Others are opened at their first instruction */
static int vbegin (VC *V) {
  TR *R = V->R;
  const VScan *S = VF->scan;
  const Instruction *end = &S->p->code[S->end];
  int a = GETARG_A(*end), row = vrowof(S, S->head, 1), isnext;
  const TRFact *o;
  if (row < 0 || S->rows[row].end != S->end) return 1;
  if (GET_OPCODE(*end) == OP_FORLOOP) return vopen(V, row, a, 0);
  if (GET_OPCODE(*end) != OP_TFORLOOP || ttisLclosure(frameval(R, a)) ||
      viscallable(V, frameval(R, a))) return 1;
  isnext = ttislcf(frameval(R, a)) && fvalue(frameval(R, a)) == luaJ_next;
  o = vfact(V, end - 1);
  vremember(V, &V->loops[0]);
  V->pc = S->end - 1;  /* (what fails here is about that) */
  if (S->rows[row].kill != ~(uint64_t)0 && !(o != NULL && vnolearn(o)) &&
      (isnext ? vinpairs(V, row, a) : vinlist(V, row, a, GETARG_C(end[-1])))) return 1;
  if (V->cure == CURE_FULL) return 0;
  vforgive(V);
  vcut(V, 0);
  if (!visfn(V, a) || isnext || (o != NULL && vnolearn(o))) vsettier1(V, S->end, 1);
  return vopen(V, row, -1, 0);
}

/* no way leads to 'pc': if a loop ends there, it did not come to that */
static void vunreached (VC *V, int pc) {
  const VScan *S = VF->scan;
  int row;
  for (row = 0; row < S->nrows; row++)
    if (S->rows[row].end == pc) vloopat(V, &VF->seen[row])->peel = PEEL_NONE;
}

/* slots are read, and their types checked, before the first effect of an era */
static void vslotsfirst (VC *V) {
  int s;
  for (s = 0; s <= V->neras; s++) {
    VBlock *B = &V->blocks[V->eras[s].block];
    int effects = 0;
    VR r, next, prev = 0, at = 0;
    for (r = B->first; r; r = next) {
      int op = VI(r)->op;
      next = VI(r)->next;
      if (VISEFF(op) || (op >= VO_PUT && op <= VO_T1)) effects = 1;
      else if (effects && op >= VO_SLOT && op <= VO_SLOTI) {
        VOLD(prev)->next = next;
        if (next == 0) B->last = prev;
        if (at) { VOLD(r)->next = VI(at)->next; VOLD(at)->next = r; }
        else { VOLD(r)->next = B->first; B->first = r; }
        at = r;
        continue;
      }
      prev = r;
    }
  }
}

/* All instructions from the region's first on, in their order; those of an inlined
   function where it is called */
int vbuild (VC *V) {
  TR *R = V->R;
  const JitLimits *max = &luaJ_t2_stats(G(R->L)->jit)->max;
  int pc = VF->scan->head, at, s, f;
  V->nir = 2; V->nsnaps = 1; V->nblocks = 0;  /* (1: given after a failure) */
  memset(&V->eras[0], 0, sizeof(VEra)); V->eras[0].snap = V->eras[0].from = 1;
  memset(V->ir, 0, 2 * sizeof(VIns)); vexis(V, 0, NULL); vexis(V, 1, NULL);
  for (s = V->top; s < VFLD; s++) V->st.s[s] = VDEAD;
  V->nobnames = VFLD;
  (void)newblock(V, 0, 0);
  (void)vsnap(V, pc, &V->st);  /* (number 1: at the entry) */
  V->st.snap = vblock(V, 0)->snap = 1;
  (void)appendx(V, VO_LITTER, 0, 0, 0, 0, -1, 0, 1);
  if (!vbegin(V)) return 0;
  for (;;) {
    at = VAT(VF->scan, pc);
    if (pc > VF->scan->end && at == pc) {
      if (!V->st.dead) return fail(R, "v:end");
      if (V->frame == 0) break;
      pc = VF->backpc; V->frame = VF->back;  /* (all its returns were seen) */
      pc += (vway(V, pc) == NULL);  /* (else on with the next way to the call) */
      continue;
    }
    if (R->steps++ >= VMAXSTEPS * (max->region + max->inl))
      return fail(R, "v:steps");
    V->pc = at;
    if (V->frame == 0) R->pc = at;
    if (!varrive(V, pc)) return 0;
    if (V->st.dead) { vunreached(V, pc++); continue; }
    vlintnames(V);
    if (VF->way && !VF->way[pc]) { vnoway(V); pc++; continue; }  /* (more than that) */
    f = V->frame;
    if (at == pc) {
      s = vinstr(V, pc);
      if (vunlucky(V, f, pc, 0)) s = vrefuse(V, "v:unlucky");
    }
    else {  /* 'vselfturn' leads here */
      s = vback(V, at, 0, -1, 0);
      pc = at;
    }
    /* whatever fails says why; what it returns then may be a value that is none */
    vmust(V, R->why ? s < 0 || V->cure == CURE_FULL : s >= 0 && V->cure == CURE_NONE, 0,
          "is maybe such a one, or nobody said why");
    if (R->why) s = vcured(V, f, pc);
    if ((pc = s) < 0) return 0;
    if (pc > VF->scan->head && vway(V, pc - 1) != NULL) {
      if (!V->st.dead && vpend(V, V->frame, pc, 0) == NULL) return 0;  /* (the next way to it) */
      pc--;
    }
  }
  if (V->npend > 0) return fail(R, "v:way");  /* (nothing was made where that one leads) */
  V->mark.nir = V->mark.nblocks = 0;  /* (nothing is undone from here on) */
  vslotsfirst(V);
  return 1;
}
