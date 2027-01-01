/*
** $Id: ljit_v_call.c $
** The region compiler (ljit_v.h): calls
** See Copyright Notice in lua.h
**
** A call of a Lua function that is known is inlined: 'vbuild' goes on in its code,
** in a frame ('VFrame') whose slots lie in that of the caller, as they do when it is
** called.  So arguments are where they are needed, and a return only gives names to
** its values and goes on after the call, where the ways meet.  An exit inside of it
** makes the frames ('vpush').  That the function is the expected one is a check like
** others: before a loop, if it is the same in all turns.
*/


#define VMAXSELF	25	/* the size of a region's function that is inlined into itself */

/* is what 'pc' gets called?  (Its arguments, without jumps, are above it) */
static int viscalled (const Proto *p, int pc) {
  int a = GETARG_A(p->code[pc]);
  OpCode op;
  do op = GET_OPCODE(p->code[++pc]);
  while (pc < p->sizecode - 1 &&
         (op == OP_EXTRAARG || (op != OP_JMP && GETARG_A(p->code[pc]) > a)));
  return (op == OP_CALL || op == OP_TAILCALL) && GETARG_A(p->code[pc]) == a;
}

/* does the function of the frame begin at 'pc' with a test of a constant, or return
   one to a test?  Then ways to it need not meet there */
static int vknown (VC *V, int pc) {
  const VFrame *F = VF, *P = &V->frames[F->parent];
  Instruction i = F->code[pc], t = P->code[F->callpc + 1];
  VR r;
  if (GET_OPCODE(i) != OP_RETURN1) return 0;
  r = V->st.s[F->off + GETARG_A(i)].raw;
  if (GET_OPCODE(t) == OP_TFORLOOP) return visnil(V, r);
  if (VISCMP(GET_OPCODE(P->code[F->callpc])))
    return VKNOWN(r) && vtruth(V, r) >= 0;
  if (F->want != 1 || GET_OPCODE(t) != OP_TEST || P->off + GETARG_A(t) != F->result) return 0;
  return VKNOWN(r) && ISK(r) && vtruth(V, r) >= 0;
}

/* where a way to 'pc' really goes: over tests whose result is known */
static int vthread (VC *V, int pc) {
  const VFrame *F = VF;
  if (pc <= F->scan->end && GET_OPCODE(F->code[pc]) == OP_TFORLOOP) {
    VR r = V->st.s[F->off + GETARG_A(F->code[pc]) + 3].raw;
    return pc + visnil(V, r);
  }
  while (pc >= F->scan->head && pc < F->scan->end && GET_OPCODE(F->code[pc]) == OP_TEST &&
         !vbegins(F->scan, pc)) {
    Instruction i = F->code[pc];
    VR r = V->st.s[F->off + GETARG_A(i)].raw;
    int to = pc + 2;
    if (!VKNOWN(r) || !ISK(r)) break;
    if (vtruth(V, r) == GETARG_k(i)) to += GETARG_sJ(F->code[pc + 1]);
    if (to <= pc) break;
    pc = to;
  }
  return pc;
}

/* the closure to which the metatable 'mt' leads by 'key', over one '__index' or two;
   'n': the nodes on the way.  (An example of a table made here has fields without
   a value: 'vexample') */
static const TValue *vmethodof (VC *V, const Table *mt, const TString *key, uint32_t *n) {
  const TValue *o = NULL;
  int d;
  for (d = 0; d < 2 && o == NULL && mt != NULL; d++) {
    o = nodeof(mt, VEVENT(V, TM_INDEX), &n[d]);
    if (o == NULL || !ttistable(o) || gcvalue(o) == NULL) return NULL;
    mt = hvalue(o)->metatable; o = nodeof(hvalue(o), key, &n[2]);
  }
  if (d < 2) n[1] = 0;
  return (o != NULL && ttisLclosure(o) && val_(o).gc != NULL) ? o : NULL;
}

/* the function 'key' of table 't': in it, or by its metatable, of the class that was
   seen.  That a layout has no such key is known here; 'any': of objects with any layout,
   each is asked for the key */
static VR vclassfn (VC *V, VR t, const TString *key, int any) {
  const Table *h = vtable(V, t);
  const TValue *o;
  uint32_t n[3];
  VR r, f, guard = 0;
  if (h == NULL || nodeof(h, key, n) != NULL) return vnamed(V, t, key, 0, 0);
  if ((o = vmethodof(V, h->metatable, key, n)) == NULL) return (VR)!fail(V->R, "v:method");
  f = vconstptr(V, clLvalue(o));
  if (any || !vlacks(V, t, key, &guard)) {
    r = vkname(V, key);
    vnewspare(V, 0);  /* (as in 'vfound') */
    guard = TAGGED(VO_ATTAG, TY_NIL, WORLD(VO_FIND, TY_TAB, t, r, 0), 0, TY_NIL);
  }
  r = vconstptr(V, h->metatable);
  guard = PURE(VO_IS, TY_INT, WORLDG(VO_PTR, TY_INT, t, 0, (int)offsetof(Table, metatable), guard),
               r, 0);
  guard = vemit(V, VO_LEADS, 0, r, vconstptr(V, key), f, 0,
                vfieldkind(V, key), guard);  /* (such a store may change it) */
  r = PUREG(VO_FUN, TY_FN, f, 0, 0, guard);
  vexis(V, r, clLvalue(o));
  return r;
}

/* does 't' inherit the function 'key' over more tables than 'vmethodof' looks at? */
static int vfarfn (VC *V, VR t, const TString *key) {
  const Table *h = vtable(V, t);
  uint32_t n[3];
  TValue k, o;
  if (h == NULL || nodeof(h, key, n) != NULL || vmethodof(V, h->metatable, key, n) != NULL)
    return 0;
  setgcovalue(V->R->L, &k, obj2gco((TString *)(uintptr_t)key));
  return vlookup(V, h, &k, &o) && ttisLclosure(&o);
}

/* the method 'key' of 't': by its layout; if that check failed, of its class with any
   layout; and if that failed too, or tier 1 saw several classes, whatever it has there */
static VR vmethod (VC *V, VR t, const TString *key) {
  const TRFact *f = vfact(V, VF->code + V->pc);
  int failed = f ? f->failed : 0, level = f ? f->level : LEVEL_SEEN;
  int onlyplace = f && f->types == 0 && level < LEVEL_T1 &&
                  (failed & (FAILED_OTHER | FAILED_PLACE)) == FAILED_PLACE;
  VR r;
  if (VI(t)->ty == TY_STR) return vstrself(V, key);
  if (!ISTAB(t)) return 1;
  if (failed == FAILED_NUM && level == LEVEL_SEEN) luaJ_t1forget(VF->scan->p, V->pc);
  if (luaJ_t1moved(VF->scan->p, V->pc)) return vanynamed(V, t, key);
  if ((level == LEVEL_SEEN && !(failed & FAILED_OTHER)) || onlyplace) {
    r = vclassfn(V, t, key, level > LEVEL_SEEN || (failed & FAILED_EARLY));
    if (V->R->why == NULL) return r;
  }
  if (level == LEVEL_SEEN && (failed == FAILED_OTHER || (failed == 0 && vfarfn(V, t, key)))) {
    vretry(V);
    r = vnamed(V, t, key, 0, 0);  /* (the class may have been made again) */
    if (V->R->why == NULL && VI(r)->ty == TY_FN) return r;
  }
  return vanynamed(V, t, key);
}

/* (code) */
static Item *vleads (VC *V, const VIns *i) {
  TR *R = V->R;
  const LClosure *cl = (const LClosure *)KPTR(i->c);
  const Table *mt = (const Table *)KPTR(i->a);
  const TString *key = (const TString *)KPTR(i->b);
  uint64_t k[7] = {ADDR(cl->p), ADDR(VEVENT(V, TM_INDEX)), ADDR(mt), seenat(R)};
  uint32_t n[3];
  Item *t;
  vmethodof(V, mt, key, n);
  if (n[1]) {  /* (see 'tr_leadsto2') */
    const TValue *o = nodeof(mt, VEVENT(V, TM_INDEX), n);
    Table *c = hvalue(o);
    int id = luaJ_givelid(R->L, c);
    if (id > 0 && luaJ_lidlacks(R->L, c, key) == id) {
      k[4] = ADDR(c); k[5] = ADDR(c->metatable); k[6] = (uint64_t)id;
    }
  }
  if (!(t = item(R, n[1] ? JIT_ST_tr_leadsto2 : JIT_ST_tr_leadsto1))) return NULL;
  bakenode(t, 1, n[0]); bakenode(t, 0, n[1]); bakenode(t, 2, n[2]);
  t->pc0 = (uint64_t)KINT(i->b); t->pc1 = ADDR(cl);
  return (t->kc = poolk(R, k, 7)) >= 0 ? t : NULL;
}

/* what the instruction at 'pc' reads if that is an upvalue, a global or a field of an
   upvalue; or NULL */
static const TValue *voutside (const VC *V, int pc) {
  const VFrame *F = VF;
  Instruction i = F->code[pc], up = i;  /* (up: the one that names the upvalue) */
  OpCode op = GET_OPCODE(i);
  const TValue *o;
  if (op == OP_GETFIELD) {
    if (pc == 0) return NULL;
    up = F->code[pc - 1];
    if (GET_OPCODE(up) != OP_GETUPVAL || GETARG_A(up) != GETARG_B(i)) return NULL;
  }
  else if (op != OP_GETUPVAL && op != OP_GETTABUP) return NULL;
  o = F->cl->upvals[GETARG_B(up)]->v.p;
  if (op == OP_GETUPVAL) return o;
  return ttistable(o) ? luaH_Hgetshortstr(hvalue(o), tsvalue(&F->scan->p->k[GETARG_C(i)])) :
                        NULL;
}

/* does the instruction at 'pc' read the function 'error' to call it?  The region leaves
   there, which is no failure */
static int viserror (const VC *V, int pc) {
  const TValue *o = voutside(V, pc);
  return o != NULL && ttislcf(o) && fvalue(o) == luaJ_error && viscalled(VF->scan->p, pc);
}

/* Is what is here below a 'pcall' reached in each turn of the loop around that, or in each call
   of the region, without a choice before it?  An error there would leave the region each
   time, which takes longer than the call, unless tier 1 has to call a metamethod for it */
static int valways (const VC *V) {
  VR l = VLOOP, b = V->st.block, first = l ? V->loops[l].first : 0;
  int f;
  if (!VF->pcall || (l && V->frames[V->loops[l].frame].pcall)) return 0;
  for (f = V->frame; V->frames[f].pcall; f = V->frames[f].parent)
    if (V->frames[f].mm) return 0;
  while (b != first && V->blocks[V->blocks[b].idom].term == VT_FALL) b = V->blocks[b].idom;
  return b == first;
}

/* Does the instruction at 'pc' read a global or a field of an upvalue that is there, but
   was never read here, though the region's function has been running?  Then this way was
   not taken yet: the region leaves there instead of having what follows */
static int vneverread (const VC *V, int pc) {
  lua_State *L = V->R->L;
  const TValue *o = V->frame == 0 && luaJ_threshold(L, 0) > 1 ? voutside(V, pc) : NULL;
  return o != NULL && !isempty(o) && GET_OPCODE(VF->code[pc]) != OP_GETUPVAL &&
         *(const uint32_t *)(uintptr_t)luaJ_t1hole(L, VF->scan->p, pc, JIT_HOLE_NCACHE) ==
         JIT_NONODE;
}

/* the check that 'fn' is the closure 'cl', if that is the one that runs in the region, or else
   one of the same Proto; or 'guard' if that is known */
static VR visproto (VC *V, VR fn, const LClosure *cl, VR guard) {
  if (cl == V->R->cl) return PUREG(VO_SELF, 0, fn, 0, 0, guard);
  if (VI(fn)->op == VO_FUN || VISFNEW(fn)) return guard;
  return PUREG(VO_IS, TY_INT, PUREG(VO_PTR, TY_INT, fn, 0, (int)offsetof(LClosure, p), guard),
               vconstptr(V, cl->p), 0, guard);
}

/* there is room for the frames of this era: known before the loops, or else only
   where a call comes (the last ones of a recursion make none) */
static void vframeroom (VC *V) {
  PUREG(VO_FROOM, 0, 0, 0, 0, VLOOP ? 0 : vhere(V, V->st.block));
}

/* that is for the slots before 'end', and in this era for 'depth' frames */
static void vframes (VC *V, int end, int depth) {
  VEra *e = &V->eras[VERA(&V->st)];
  if (end > V->room) V->room = end;
  if (depth > e->depth) e->depth = depth;
}

/* Is it known what the CALL at 'pc' calls: a compiled function, in '*q' (1), or the
   function of the region, which is entered at its start (2)?  With checks of that, and
   that there is room for its frame */
static int vdirect (VC *V, int pc, const Proto **q) {
  TR *R = V->R;
  Instruction i = VF->code[pc];
  int a = GETARG_A(i), b = GETARG_B(i), kind = 1;
  VR fn = V->st.s[VF->off + a].raw;
  const LClosure *cl;
  const TRFact *f = vfact(V, VF->code + pc);
  if ((f != NULL && vnolearn(f)) || b == 0 || !VKNOWN(fn) || VI(fn)->ty != TY_FN ||
      (cl = (const LClosure *)V->example[fn]) == NULL || VF->depth >= LUAJ_MAXDEPTH ||
      R->ver->fns.n == TR_MAXFN || luaJ_t2_depsof(R->L, cl->p) == NULL) return 0;
  *q = cl->p;
  (void)visproto(V, fn, cl, 0);
  if (cl == R->cl && R->ref->fun && R->head == 0 && !isvararg(cl->p) &&
      b > cl->p->numparams && (V->frame == 0 || VF->self)) kind = 2;  /* (it copies the caller) */
  else if (cl->p != R->p) usesfn(R, cl->p);  /* (the region lives as long) */
  vframeroom(V);
  vframes(V, VF->off + a + b + cl->p->maxstacksize, VF->depth + 1);
  return kind;
}

/* the slots of the frame from 'to' on begin to be used */
int vtop (VC *V, int to) {
  if (to > VFLD - 4) return fail(V->R, "v:frames");
  if (to > V->top) V->top = to;
  return 1;
}

/* how many extra arguments the inlined function of 'F' got */
#define VEXTRAS(F)	((F)->nextra - 1 - (F)->scan->p->numparams)

/* the extra argument 'n' of an inlined function */
static VR vextra (VC *V, lua_Integer n) {
  const VFrame *F = VF;
  int extra = VEXTRAS(F);
  return l_castS2U(n) - 1u < (lua_Unsigned)extra ? RDSLOT(F->off - 2 - extra + (int)n)
                                                : vconstbits(V, TY_NIL, 0);
}

/* the extra argument 'key', an integer from 1 on, or their number if it is a string that
   begins with 'c', '#', or that is "n"; 0: neither */
static VR vgetextra (VC *V, VR key, int c) {
  const VFrame *F = VF;
  int k;
  const CallInfo *ci = V->R->L->ci;
  const TValue *o = s2v(V->R->base - 2);  /* (the last one, as an example) */
  if (V->R->why || (F->nextra == 0 && V->frame > 0)) return 0;
  if (VI(key)->ty == TY_STR) {
    const TString *s = (const TString *)V->example[key];
    if (!ISK(key) || getstr(s)[0] != c || (c == 'n' && tsslen(s) != 1)) return 0;
    return F->nextra ? vconstint(V, VEXTRAS(F)) :
                   PURE(VO_NEXTRA, TY_INT, 0, 0, 0);
  }
  if (VI(key)->ty != TY_INT || (ISK(key) && KINT(key) < 1)) return 0;
  if (F->nextra) return ISK(key) ? vextra(V, KINT(key)) : 0;
  if ((k = vnewspare(V, 1)) == 0) return 0;
  if (!ISK(key)) PURE(VO_GE, 0, key, vconstint(V, 1), 0);
  append(V, VO_EXTRA, 0, key, 0, 0, VSPARE | k, V->st.block);
  if (ISK(key) && KINT(key) <= ci->u.l.nextraargs)
    o = s2v(V->R->base - 2 - ci->u.l.nextraargs + (int)KINT(key));
  return vspare(V, k, o);
}

/* 'select(n, ...)': the OP_VARARG at 'pc' and the call after it are done.  0: that is something
   else */
static int vselect (VC *V, int pc) {
  const VFrame *F = VF;
  const Instruction *i = F->code + pc;
  OpCode op = GET_OPCODE(i[1]);
  int a = GETARG_A(*i), want = op == OP_CALL ? GETARG_C(i[1]) - 1 : -1, to = F->off + a - 2, j;
  VR fn, n, r[8];
  if (GETARG_C(*i) != 0 || GETARG_k(*i) || (op != OP_CALL && op != OP_TAILCALL) ||
      GETARG_A(i[1]) != a - 2) return 0;
  fn = RD(a - 2); n = RD(a - 1);
  if (VI(fn)->ty != TY_CFN || (lua_CFunction)V->example[fn] != luaJ_libfn('b', "select")) return 0;
  if (VI(n)->ty == TY_INT && ISK(n) && F->nextra) {  /* it is known how many there are */
    lua_Integer k = KINT(n), left;
    if (k < 0) k += VEXTRAS(F) + 1;
    if (k < 1) return 0;  /* (an error) */
    n = vconstint(V, k);
    left = k > VEXTRAS(F) ? 0 : VEXTRAS(F) - k + 1;
    if (want < 0) want = left > 8 ? 9 : (int)left;
  }
  else if (want < 0 && VI(n)->ty == TY_STR) want = 1;
  else if (want == 0) return 0;  /* ('n' may be an error) */
  if (want < 0 || want > 8) return 0;
  for (j = 0; j < want; j++) {
    if (j > 0 && VI(n)->ty == TY_STR) r[j] = vconstbits(V, TY_NIL, 0);
    else if ((r[j] = vgetextra(V, j ? vaddk(V, n, j) : n, '#')) == 0) return 0;
  }
  (void)vconstfn(V, fn);
  vccall(V, a);
  if (GETARG_C(i[1]) == 0 || op == OP_TAILCALL)
    if (!vopened(V, F->off, to, want)) return 0;
  for (j = 0; j < want; j++) WRSLOT(to + j, r[j]);
  return 1;
}

/* OP_VARARG in an inlined function */
static int vvarargs (VC *V, Instruction i) {
  const VFrame *F = VF;
  int k, to = F->off + GETARG_A(i), n = GETARG_C(i) - 1;
  if (F->nextra == 0) return fail(V->R, "v:vararg");
  if (n < 0) {
    n = VEXTRAS(F);
    if (!vopened(V, F->off, to, n)) return 0;
  }
  for (k = 0; k < n; k++) WRSLOT(to + k, vextra(V, k + 1));
  return V->R->why == NULL;
}

/* a frame for a function (one seen: 'cl') with its R[0] in slot 'off' */
static int vframe (VC *V, const LClosure *cl, int off) {
  VFrame *F = &V->frames[V->nframes];
  const Proto *p = cl->p;
  int k, old = V->top;
  if (V->nframes >= VMAXFR || !vtop(V, off + p->maxstacksize)) return fail(V->R, "v:frames");
  if (luaJ_t2_depsof(V->R->L, cl->p) == NULL)  /* (compiles it) */
    return fail(V->R, "v:callee");
  if ((F->scan = vscan(V, p, 0, p->sizecode - 1)) == NULL ||
      (F->seen = (VSeen *)tmem(V->R, (size_t)(F->scan->nrows + 1) * sizeof(VSeen))) == NULL)
    return 0;
  F->code = p->code; F->off = off; F->cl = cl;
  for (k = old; k < V->top; k++) WRSLOT(k, VDEAD);
  V->nframes++;
  return 1;
}

/* is the method 'key' of table 'h' one of 'p'? */
static int vhasmethod (VC *V, const Table *h, const TValue *key, const Proto *p) {
  TValue o;
  return vlookup(V, h, key, &o) && ttisLclosure(&o) && val_(&o).gc != NULL &&
         clLvalue(&o)->p == p;
}

/* An object for 't', whose method 'key' is one of 'p', instead of the one seen there,
   which may be of another class: from the array where it is, or any that was seen */
static void voneof (VC *V, VR t, VR key, const Proto *p) {
  const VIns *i = VI(t);
  TValue k, o;
  int j, n = 0;
  GCObject *name = vseenobj(V, key);
  if (name == NULL || V->example[t] == NULL || VISMADE(t)) return;
  setgcovalue(V->R->L, &k, name);
  if (vhasmethod(V, vtable(V, t), &k, p)) return;
  vexis(V, t, NULL);
  for (j = 1; j <= 16 && i->op == VO_LOAD && VI(i->a)->op == VO_PTR; j++) {
    setnilvalue(&o);
    if (vseen(V, VI(i->a)->a, j, &o) == TY_TAB && vhasmethod(V, hvalue(&o), &k, p)) {
      vexis(V, t, hvalue(&o)); return;
    }
  }
  for (j = V->nir - 1; j > 1 && n < 32; j--) {
    const Table *h = vtable(V, (VR)j);
    if (VI(j)->ty != TY_TAB || h == NULL || h->tt != LUA_VTABLE) continue;
    n++;
    if (vhasmethod(V, h, &k, p)) { vexis(V, t, V->example[j]); return; }
  }
}

/* From which instructions of 'p' does it return without an effect, whatever is not known:
   only constants, moves, reads and comparisons, no loop, and its arguments stay as they are?
   NULL: it can't from the first one */
static unsigned char *vshortway (VC *V, const Proto *p) {
  unsigned char *way = (unsigned char *)tmem(V->R, (size_t)p->sizecode + 2);
  int k;
  if (way == NULL) return NULL;
  for (k = p->sizecode - 1; k >= 0; k--) {
    Instruction i = p->code[k];
    OpCode op = GET_OPCODE(i);
    if (op == OP_RETURN0 || op == OP_RETURN1) way[k] = 1;
    else if (op == OP_JMP) way[k] = GETARG_sJ(i) >= 0 && way[k + 1 + GETARG_sJ(i)];
    else if (op == OP_TEST || (op >= OP_EQ && op <= OP_GEI)) way[k] = way[k + 1] | way[k + 2];
    else way[k] = op <= OP_GETFIELD && op != OP_LOADKX && op != OP_LFALSESKIP &&
                  op != OP_SETUPVAL && way[k + 1] &&
                  GETARG_A(i) >= p->numparams;
  }
  return way[0] ? way : NULL;
}

/* The CALL of the function of this frame is made after all: again from there, where it
   is refused.  Its arguments are where they were: parameters, which 'vshortway' lets nobody set */
static void vnoway (VC *V) {
  const VFrame *F = VF;
  VFrame *P = &V->frames[F->parent];
  VPend *p = vpend(V, F->parent, F->callpc, 0);
  int k, func = VFUNC(F);
  if (p == NULL) return;
  for (k = func; k < V->top; k++)
    if (k - func >= F->nargs) p->st.s[k] = NAMED(VDEAD);
  if (GETARG_B(P->code[F->callpc]) == 0)
    p->st.open = (VR)VOPENTO(func + F->nargs);
  p->st.alt = VREAL;
}

/* what is known of the function: nothing; which it is, from a comparison; or that it has to
   be the last one of several, which the region checks */
enum { CALLEE_ANY, CALLEE_KNOWN, CALLEE_LAST };

/* What a call asks for.  'vcall' and 'vevcall' fill it in, 'venter' does it */
typedef struct VCall {
  int pc;              /* of the instruction */
  VR fn;               /* the function */
  int a, b;            /* that is in register a, and b - 1 arguments after it */
  int tail, mm, cm, pcall, by, res, want;  /* see 'VFrame' */
  int known;           /* CALLEE_... */
} VCall;

/* why the function 'p' can't be inlined where 'C' calls it, or NULL */
static const char *vnoinline (const VC *V, const VCall *C, const Proto *p) {
  const VFrame *F = VF;
  int k, size = p->sizecode, va = isvararg(p);
  if (C->b < 1 || (C->tail && V->frame == 0)) return "v:tail call";
  if (F->way) return "v:effect";  /* (it may not begin one) */
  if ((p->flag & PF_VATAB) || F->depth + !C->tail + (C->pcall == 1) > LUAJ_MAXDEPTH ||
      (va && (C->mm || C->b + C->cm > VSETBITS - 2 || p->numparams > VSETBITS - 3)))  /* 'vopened' */
    return "v:callee";
  for (k = 1; k < V->nframes; k++) size += V->frames[k].scan->p->sizecode;
  if (size > luaJ_t2_stats(G(V->R->L)->jit)->max.inl) return "v:size";
  if (C->pcall && (p->sizep > 0 || va || (F->pcall && C->pcall == 1 && !C->tail)))
    return "v:pcall";  /* (its slots move: 'luaJ_h_pushpcall') */
  return NULL;
}

/* how many of the frames around this place have the function 'p' */
static int vlevels (const VC *V, const Proto *p) {
  int f, n = 0;
  for (f = V->frame; f >= 0; f = V->frames[f].parent) n += (V->frames[f].scan->p == p);
  return n;
}

/* the call 'C' is one too many of a recursion: in the frame 'N' only the short ways
   through 'p' are inlined, and then the CALL may still be made ('vnoway') */
static int vshortcall (VC *V, const VCall *C, const Proto *p, VFrame *N) {
  if (C->want < 0 || C->tail || C->known || C->mm || C->cm || C->pcall || isvararg(p) ||
      C->b - 1 > p->numparams ||  /* (its registers would be there) */
      (N->way = vshortway(V, p)) == NULL)
    return fail(V->R, "v:recursion");
  N->nargs = C->b;
  return 1;
}

/* the slots of the new frame 'N' of the function 'fn', which gets 'n' arguments: they are
   there, or in 'args'.  One with '...' begins after them, as OP_VARARGPREP does it */
static void vparams (VC *V, const VFrame *N, VR fn, const VR *args, int n) {
  int k, np = N->cl->p->numparams, off = N->off - N->nextra, end;
  if (args) {
    for (k = 0; k < n; k++) WRSLOT(off + k, args[k]);
    WRSLOT(off - 1, fn);
  }
  for (k = n; k < np; k++) WRSLOT(off + k, vconstbits(V, TY_NIL, 0));
  end = N->off + np;
  if (N->nextra) {
    for (k = 0; k < np; k++) {
      WRSLOT(N->off + k, RDSLOT(off + k));
      WRSLOT(off + k, vconstbits(V, TY_NIL, 0));
    }
    WRSLOT(N->off - 1, fn); WRSLOT(end++, vconstbits(V, TY_NIL, 0));
  }
  /* ('self' of a '__call' may have moved the last one above all slots) */
  for (k = end; k < V->top || k < off + n; k++) WRSLOT(k, VDEAD);
}

/* the call 'C' is inlined: the walk goes on in the function */
static int venter (VC *V, const VCall *C) {
  TR *R = V->R;
  const VFrame *F = VF;
  VFrame *N = &V->frames[V->nframes];
  const LClosure *cl = (const LClosure *)V->example[C->fn];
  int n = C->b - 1 + C->cm, moved = C->tail || C->cm, k, levels, va = 0;
  int off = C->tail ? F->off - F->nextra : F->off + C->a + 1;  /* (in the place of this one) */
  const VIns *get = VI(VI(C->fn)->a);
  const char *why;
  VR args[256];
  if (R->why) return 0;
  if (VI(C->fn)->ty != TY_FN || cl == NULL) return fail(R, "v:function");
  if ((why = vnoinline(V, C, cl->p)) != NULL) return fail(R, why);
  N->way = NULL;
  levels = vlevels(V, cl->p);
  if (levels > (cl->p == R->p && R->ref->fun && cl->p->sizecode <= VMAXSELF &&
                !isvararg(cl->p) ? 2 : 0) && !vshortcall(V, C, cl->p, N)) return 0;
  if (VI(C->fn)->op == VO_TMP && get->op == VO_GET && get->c)
    voneof(V, get->a, get->c, cl->p);
  N->guard = C->known ? vhere(V, V->st.block) : F->guard;
  N->self = (cl == R->cl);
  if (C->known != CALLEE_KNOWN || N->self) {
    VR is = visproto(V, C->fn, cl, N->guard);  /* (maybe that of an earlier call, in a loop) */
    if (vdom(V, VI(N->guard)->block, VI(is)->block))
      N->guard = is;
  }
  vprovefn(V, C->fn, cl->p);
  for (k = 0; moved && k < n; k++) args[k] = RDANY(C->a + !C->cm + k);
  if (isvararg(cl->p)) va = 1 + (n > cl->p->numparams ? n : cl->p->numparams);
  vframeroom(V);
  if (R->why || !vframe(V, cl, off + va)) return 0;
  N->nextra = va; N->tail = C->tail; N->mm = C->mm; N->cm = C->cm; N->pcall = C->pcall;
  N->by = C->by;
  N->result = C->res; N->want = C->want;
  N->back = N->parent = V->frame; N->backpc = N->callpc = C->pc;
  N->depth = F->depth + 1 + (C->pcall == 1);
  if (C->tail) { N->parent = F->parent; N->callpc = F->callpc; N->depth = F->depth; }
  vframes(V, F->off + C->a + 1 + n + va + cl->p->maxstacksize, N->depth);
  V->level |= (levels > 0);
  V->mm |= N->mm;  /* (it counts as a C call) */
  vparams(V, N, C->fn, moved ? args : NULL, n);
  V->frame = V->nframes - 1;
  return R->why == NULL;
}

/* The call 'C' in the place of a return, if it is one of the region's function by itself: the
   loop 'self' goes on with its next turn */
static int vselfturn (VC *V, const VCall *C) {
  const VFrame *F = VF;
  const Proto *p = F->scan->p;
  int k;
  VR args[VSLOTS];
  if (V->frame > 0 || !F->scan->self || VI(C->fn)->ty != TY_FN || V->example[C->fn] != F->cl)
    return 0;
  for (k = 0; k < p->numparams; k++)
    args[k] = k < C->b - 1 ? RDANY(C->a + 1 + k) : vconstbits(V, TY_NIL, 0);
  visproto(V, C->fn, F->cl, 0);
  if (V->R->why) return 0;
  append(V, VO_TAILED, 0, 0, 0, 0, 0, V->st.block);
  memcpy(V->st.s, args, (size_t)k * sizeof(VR));
  for (k += (isvararg(p) != 0); k < p->maxstacksize; k++) WRSLOT(k, VDEAD);
  V->st.snap = V->st.open = 0;
  vgoto(V, F->scan->end + 1, 0);
  return V->R->why == NULL;
}

/* 'return f(a, b, ...)' in the function f (a, b, ...) of the region: the OP_VARARG at 'pc'
   and the call after it.  0: that is something else */
static int vpasson (VC *V, int pc) {
  const Instruction *i = VF->code + pc;
  VCall C = {.pc = pc + 1, .a = GETARG_A(i[1]), .b = GETARG_A(*i) - GETARG_A(i[1]), .tail = 1};
  if (V->frame > 0 || GETARG_C(*i) != 0 || GET_OPCODE(i[1]) != OP_TAILCALL ||
      C.b != VF->scan->p->numparams + 1) return 0;
  C.fn = RD(C.a);
  return vselfturn(V, &C);
}

/* The functions like 'fn' that the CALL at 'pc' found, to 'c': of Lua functions one of each
   Proto.  '*isnew': none of them is that of 'fn', which was seen now */
static int vcallees (VC *V, int pc, VR fn, void **c, int *isnew) {
  const TRCallee *f = V->R->ver->callee, *e = f + V->R->ver->ncallee;
  const void *ex = V->example[fn];
  int n = 0, isc = VI(fn)->ty == TY_CFN;
  *isnew = 1;
  if (VI(fn)->op == VO_FUN || VISFNEW(fn) || ISK(fn)) return 0;  /* (it is one function) */
  if (ex != NULL && !isc) ex = ((const LClosure *)ex)->p;
  for (; f < e; f++) {
    if (f->at != VF->code + pc || f->isc != isc) continue;
    c[n] = isc ? (void *)(uintptr_t)f->f
               : (void *)luaJ_keptfn(V->R->L, (const Proto *)f->f);
    if (c[n] == NULL) continue;  /* (no closure of it is left) */
    if (ex == NULL || ex == f->f) *isnew = 0;
    n++;
  }
  return n;
}

/* The way comes back to the CALL at 'pc' for the next function ('vchoose').  Its value is like that
   one from before the mark on, as a VO_T1 goes by that, too */
static void vnextfn (VC *V, int pc) {
  void *c[MAXCALLEE];
  int isnew;
  VR fn = V->st.s[VF->off + GETARG_A(VF->code[pc])].raw;
  int n = vcallees(V, pc, fn, c, &isnew);
  vmust(V, n >= V->alt, fn, "is not the function that the way came back for");
  if (n >= V->alt) vexis(V, fn, c[V->alt - 1]);
}

/* what tells which function 'fn' is: its Proto, or the C function itself */
static VR vwhich (VC *V, VR fn) {
  return VI(fn)->ty == TY_CFN ? fn : PURE(VO_PTR, TY_INT, fn, 0, (int)offsetof(LClosure, p));
}

/* the function at the CALL at 'pc' is 'fn' from here on, in its register, too: a second read
   of that must not give another value, of which something else is known */
static VR vsetfn (VC *V, int pc, VR fn) {
  WR(GETARG_A(VF->code[pc]), fn);
  return fn;
}

/* The CALL at 'pc' found functions of several Protos, or several C functions.  Each gets a
   way of its own: when 'vbuild' is through one, it comes back to the CALL for the next.  What
   is known of '*to' on this one, which then is a constant if it is a C function: CALLEE_... */
static int vchoose (VC *V, int pc, VR *to) {
  void *c[MAXCALLEE];
  int n, isnew, k, isc = VI(*to)->ty == TY_CFN;
  const TRFact *f = vfact(V, VF->code + pc);
  VR fn = *to, is = 0;
  VPend *next = NULL;
  if (V->alt == VREAL) return fail(V->R, "v:call");
  n = vcallees(V, pc, fn, c, &isnew);
  k = V->alt ? V->alt - 1 : isnew ? -1 : 0;  /* (-1: that of 'fn' as it is) */
  if (n == 0 && V->example[fn] &&
      (f == NULL || (isc && !(f->types & 1 << TY_CFN)))) return CALLEE_ANY;
  if (k >= 0) vexis(V, fn, c[k]);
  if (V->example[fn] == NULL) {  /* the region leaves there and learns which it is */
    V->st.snap = vsnap(V, pc, &V->st);
    PUREG(VO_IS, TY_CFN, vwhich(V, fn), vconstint(V, 0), 0, vhere(V, V->st.block));
    vexit(V, pc, EX_T1);
    return CALLEE_LAST;
  }
  if (isc) {
    is = vconstbits(V, TY_CFN, ADDR(V->example[fn]));
    vexis(V, is, V->example[fn]);  /* ('vispcall') */
  }
  if (n == 0 || k == n - 1) {  /* the check is here, not before a loop: 'newcallee' */
    V->st.snap = vsnap(V, pc, &V->st);
    if (isc) PUREG(VO_IS, TY_CFN, fn, is, 0, vhere(V, V->st.block));
  }
  else {
    VWays w;
    vsetfn(V, pc, fn);  /* (it may have been in its slot only) */
    vbranch(V, VC_EQ, vwhich(V, fn), isc ? is : vconstptr(V, ((LClosure *)V->example[fn])->p),
            &w);
    if (!vbothways(V, &w)) return 0;
    vtakeway(V, &w, 0);
    if ((next = vpend(V, V->frame, pc, 0)) == NULL) return 0;
    next->st.alt = (VR)(k + 2);
    vtakeway(V, &w, 1);
  }
  if (isc) *to = vsetfn(V, pc, is);
  return next ? CALLEE_KNOWN : CALLEE_LAST;
}

/* The function of the CALL at 'pc'.  If that found a Lua function once, and a C function
   once, each kind has a way */
static VR vfnkind (VC *V, int pc) {
  int a = GETARG_A(VF->code[pc]);
  VR fn = RDANY(a);
  const TRFact *f = vfactat(V, siteof(VF->code + pc, AT_OPERAND));
  VWays w;
  if (VI(fn)->ty != TY_WAYS || V->R->why) return RD(a);
  V->st.snap = vsnap(V, pc, &V->st);  /* (for 'newcallee') */
  if (f == NULL || f->level > LEVEL_SEEN) return RD(a);
  vbranch(V, VC_EQ, PURE(VO_TMPI, TY_INT, fn, 0, 0), vconstint(V, LUA_VLCF), &w);
  if (!vbothways(V, &w)) return 1;
  vtakeway(V, &w, 0);
  vsetfn(V, pc, vtyped(V, fn, TY_FN));
  if (vpend(V, V->frame, pc, 0) == NULL) return 1;
  vtakeway(V, &w, 1);
  return vsetfn(V, pc, vtyped(V, fn, TY_CFN));
}

/* the call 'C' of a C function becomes 'Q', of the function that it calls: is that one inlined? */
static int vinner (VC *V, VCall *C, VCall *Q) {
  if (Q->tail) {  /* (a C function's frame does not take the place of this one) */
    Q->tail = 0; Q->want = -1; Q->res = VF->off + C->a;
  }
  if (Q->known) Q->known = CALLEE_LAST;  /* (it was the C function) */
  if ((C->tail || C->want < 0 || Q->by == BY_TOSTRING) &&
      vnoinline(V, Q, ((const LClosure *)V->example[Q->fn])->p) != NULL) return 0;
  if (!vtop(V, VF->off + Q->a + 2)) return 0;
  (void)vconstfn(V, C->fn);
  vframes(V, VF->off + C->a + (Q->by == BY_XPCALL ? 5 : 3) + LUA_MINSTACK, 0);
  V->mm = 1;
  *C = *Q;
  return 1;
}

/* 'pcall(f, ...)' or 'xpcall(f, h, ...)', the call 'C': it becomes one of f, if that is a Lua
   function, and h goes below that.  0: it is none */
static int vispcall (VC *V, VCall *C) {
  VCall Q = *C;
  lua_CFunction cf = (lua_CFunction)V->example[C->fn];
  int x = (VI(C->fn)->ty == TY_CFN && cf == luaJ_libfn('b', "xpcall"));
  VR h = 0;
  if (VI(C->fn)->ty != TY_CFN || (cf != luaJ_pcall && !x) || C->b < 2 + x || C->mm || C->pcall)
    return 0;
  if (x) {
    h = RD(C->a + 2);
    if (VI(h)->ty != TY_FN && VI(h)->ty != TY_CFN && VI(h)->ty != TY_CCL) return 0;
    VDECIDED(h);  /* (else an error) */
  }
  Q.fn = RD(C->a + 1);
  if (VI(Q.fn)->ty != TY_FN || V->example[Q.fn] == NULL) return 0;
  Q.a += 1 + x; Q.b -= 1 + x; Q.pcall = 1; Q.by = x ? BY_XPCALL : BY_PCALL;
  if (!vinner(V, C, &Q)) return 0;
  if (x) {
    WR(C->a - 2, C->fn);  /* ('xpcall' holds f, also after a tail call: 'vlive') */
    WR(C->a - 1, h); WR(C->a, C->fn);  /* ('C' is the call of f now) */
  }
  return 1;
}

static VR vmetafield (VC *V, VR x, const TString *key);

/* 'tostring(x)', the call 'C': it becomes one of the '__tostring' of x, if that is a Lua function
   that can be inlined.  0: it is something else, or 'why' is set */
static int visstrcall (VC *V, VCall *C) {
  VR x, f;
  VCall Q = *C;
  if (VI(C->fn)->ty != TY_CFN || C->b != 2 || C->mm || C->pcall ||
      (lua_CFunction)V->example[C->fn] != luaJ_libfn('b', "tostring")) return 0;
  x = RD(C->a + 1);
  if (V->R->why || (f = vmetafield(V, x, luaJ_name(V->R->L, NM_TOSTRING))) == 0 ||
      VI(f)->ty != TY_FN || V->example[f] == NULL) return 0;
  Q.pcall = 1; Q.by = BY_TOSTRING; Q.fn = f; Q.a++;
  if (!vinner(V, C, &Q)) return 0;
  WR(C->a - 1, x);  /* ('tostring' holds it: 'vlive') */
  WR(C->a, f); WR(C->a + 1, x);  /* ('C' is the call of f now) */
  return 1;
}

/* the call at 'pc'; if it is one of a Lua function, the walk goes on in that */
static int vcall (VC *V, int pc) {
  const VFrame *F = VF;
  Instruction i = F->code[pc];
  VCall C = {.pc = pc, .a = GETARG_A(i), .b = GETARG_B(i), .want = GETARG_C(i) - 1,
             .pcall = F->pcall ? 2 : 0};
  if (V->nframes >= VMAXFR) return fail(V->R, "v:frames");
  if (GET_OPCODE(i) == OP_TFORCALL) {
    WR(C.a + 5, RDOPT(C.a + 3)); WR(C.a + 4, RDOPT(C.a + 1)); WR(C.a + 3, RD(C.a));
    C.a += 3; C.b = 3; C.want++; C.mm = 1;
  }
  C.res = F->off + C.a;
  if (GET_OPCODE(i) == OP_TAILCALL) {  /* (it returns where this function does) */
    C.tail = 1; C.mm = F->mm; C.want = F->want; C.res = F->result; C.pcall = F->pcall;
    C.by = F->by;
  }
  C.fn = C.mm ? RD(C.a) : vfnkind(V, pc);
  if (V->R->why) return 0;
  if (!C.mm && (VI(C.fn)->ty == TY_FN || VI(C.fn)->ty == TY_CFN)) {
    C.known = vchoose(V, pc, &C.fn);
    if (V->R->why || V->st.dead) return V->st.dead;
  }
  if (C.b == 0) C.b = vtakeopen(V, C.a);
  if (C.tail && !isvararg(F->scan->p) && vselfturn(V, &C)) return 1;
  if (V->R->why) return 0;
  if (!vispcall(V, &C) && !visstrcall(V, &C)) {
    int ty = VI(C.fn)->ty;
    if (V->R->why) return 0;
    if (ty == TY_CFN || ty == TY_CCL) return vlibcall(V, pc, C.b - 1);
    if ((!C.mm || C.tail || GET_OPCODE(i) == OP_TFORCALL) && (ty == TY_TAB || VISOBJ(C.fn))) {
      VR m = vevent(V, C.fn, TM_CALL);
      if (m) { C.fn = m; C.cm = 1; }
    }
  }
  return venter(V, &C);
}

/* the field 'key', a metamethod, of the metatable of 'x', a table that has one; or 0 */
static VR vmetafield (VC *V, VR x, const TString *key) {
  const Table *h = NULL, *mt;
  uint32_t nc;
  VR m = 0, guard = 0;
  if (VISOBJ(x)) mt = (m = vobmeta(V, x)) != 0 ? vtable(V, m) : NULL;
  else mt = VI(x)->ty == TY_TAB && (h = vtable(V, x)) != NULL ? h->metatable : NULL;
  if (mt == NULL || nodeof(mt, key, &nc) == NULL) return 0;
  if (h) {
    m = METAOF(x);
    vexis(V, m, mt);
    guard = PURE(VO_IS, TY_INT, m, vconstint(V, 0), 1);
  }
  return vnamed(V, m, key, 0, guard);
}
VR vevent (VC *V, VR x, TMS e) { return vmetafield(V, x, VEVENT(V, e)); }

/* a check that table 't' has a layout without 'key', as the one seen; or 0, if that is too
   large for a layout, or has it with nil.  '*guard': as in 'vlayout' */
int vlacks (VC *V, VR t, const TString *key, VR *guard) {
  Table *h = vtable(V, t);
  int id = h ? luaJ_givelid(V->R->L, h) : 0;
  if (h && isdummy(h)) return vlayout(V, t, guard);  /* (no keys at all) */
  if (id == 0 || luaJ_lidlacks(V->R->L, h, key) != id) return 0;
  *guard = WORLDG(VO_LID, 0, t, 0, id, *guard);
  return 1;
}

/* checks that table 'x' has no metamethod 'e'; or 0 */
static int vnoevent (VC *V, VR x, TMS e) {
  const Table *h = vtable(V, x);
  VR m, guard;
  if (h == NULL) return 0;
  m = METAOF(x);
  vexis(V, m, h->metatable);
  guard = PURE(VO_IS, TY_INT, m, vconstint(V, 0), h->metatable != NULL);
  return h->metatable == NULL || vlacks(V, m, VEVENT(V, e), &guard);
}

/* the metamethod 'fn' is called by the instruction at 'pc' with 'x', 'y' and, if that
   sets something, 'z'; a result is for register 'res'.  If it is a Lua function the
   walk goes on in that */
static int vevcall (VC *V, int pc, VR fn, VR x, VR y, VR z, int res) {
  const VFrame *F = VF;
  int cat = GET_OPCODE(F->code[pc]) == OP_CONCAT;
  int a = cat ? res + 2 : F->scan->p->maxstacksize;  /* ('luaV_finishOp' looks at that place) */
  VCall C = {.pc = pc, .fn = fn, .a = a, .b = 3 + (z != 0), .mm = 1,
             .pcall = F->pcall ? 2 : 0, .res = F->off + res, .want = (z == 0)};
  if (fn == 0) return fail(V->R, "v:operand");
  if (V->R->why || V->nframes >= VMAXFR || !vtop(V, F->off + C.a + 4))
    return fail(V->R, "v:frames");
  WR(C.a, fn); WR(C.a + 1, x); WR(C.a + 2, y); WR(C.a + 3, z ? z : VDEAD);
  return venter(V, &C);
}

/* the metamethod for 'x' and 'y', one of which is a table; or 0 */
static VR vbinevent (VC *V, VR x, VR y, TMS e) {
  VR guard = 0;
  VDECIDED(x);
  if (ISNUM(x)) {  /* (numbers have none) */
    VR g = vconstptr(V, &G(V->R->L)->mt[LUA_TNUMBER]);
    PURE(VO_IS, TY_INT, WORLD(VO_PTR, TY_INT, g, 0, 0), vconstint(V, 0), 0);
    x = y;
  }
  else if (e == TM_CONCAT && VI(x)->ty == TY_STR) {  /* (for operators strings have some) */
    if (!vlacks(V, vmetaof(V, LUA_TSTRING), VEVENT(V, e), &guard)) return 0;
    x = y;
  }
  return vevent(V, x, e);
}

/* the operator before the MMBIN at 'pc', whose operands are no numbers */
static int vopcall (VC *V, int pc) {
  const VFrame *F = VF;
  Instruction i = F->code[pc];
  VR x = RD(GETARG_A(i)), y;
  if (GET_OPCODE(i) == OP_MMBIN) y = RD(GETARG_B(i));
  else {
    y = GET_OPCODE(i) == OP_MMBINI ? vconstint(V, GETARG_sB(i))
                                   : vconstval(V, &F->scan->p->k[GETARG_B(i)]);
    if (GETARG_k(i)) VSWAP(x, y);
  }
  if (V->R->why) return 0;
  return vevcall(V, pc, vbinevent(V, x, y, (TMS)GETARG_C(i)), x, y, 0,
                 GETARG_A(F->code[pc - 1]));
}

/* the '__index' function, or with 'v' the '__newindex' function, that table '*t' leads to for
   'key', which it does not have; or 0.  '*t': the table that it is called with */
static VR vindexer (VC *V, VR *t, const TString *key, VR v) {
  const Table *h = vtable(V, *t);
  TMS e = v ? TM_NEWINDEX : TM_INDEX;
  const TValue *o;
  uint32_t nc;
  VR m;
  int n = 0;
  if (VISOBJ(*t) && (m = vobmeta(V, *t)) != 0) {
    VR x = vobvalue(V, *t, key, 0);
    if (x != 0 && !visnil(V, x)) return 0;
    return ((h = vtable(V, m)) != NULL &&
            (o = nodeof(h, VEVENT(V, e), &nc)) != NULL && ttisLclosure(o)) ?
           vevent(V, *t, e) : 0;
  }
  if (VI(*t)->ty != TY_TAB) return 0;
  for (;; n++) {
    if (h == NULL || h->metatable == NULL || nodeof(h, key, &nc) != NULL || n > VMAXINDEX ||
        (o = nodeof(h->metatable, VEVENT(V, e), &nc)) == NULL) return 0;
    if (ttisLclosure(o)) break;
    h = VTABOF(o);
  }
  for (;; n--) {
    VR guard = 0;
    if (!vlacks(V, *t, key, &guard)) return 0;
    m = vevent(V, *t, e);
    if (n == 0 || m == 0 || V->R->why) return m;
    *t = m;
  }
}

/* is the event 'e' of the table 't' that was seen a Lua function? */
int visindexed (const VC *V, VR t, TMS e) {
  const Table *h = VI(t)->ty == TY_TAB ? vtable(V, t) : NULL;
  const TValue *o;
  uint32_t nc;
  return h && h->metatable && (o = nodeof(h->metatable, VEVENT(V, e), &nc)) != NULL &&
         ttisLclosure(o);
}

/* did the table 'h' that was seen have nothing at 'key'?  (Not for a key whose value then
   is not known, in a table that has such keys) */
static int vwasabsent (VC *V, const Table *h, VR key) {
  GCObject *obj = vseenobj(V, key);
  TValue k, o;
  int n = isdummy(h) ? 0 : (int)sizenode(h), i;
  setnilvalue(&k); setnilvalue(&o);
  if (obj) { setgcovalue(V->R->L, &k, obj); }
  else if (VI(key)->ty == TY_INT && ISK(key)) { setivalue(&k, KINT(key)); }
  else {
    if (h->asize > 0 && !tagisempty(*getArrTag(h, 0))) return 0;
    for (i = 0; i < n; i++)
      if (i == 64 || (!isempty(gval(gnode(h, i))) &&
          (VI(key)->ty != TY_INT || keyisinteger(gnode(h, i))))) return 0;
    return 1;
  }
  vrawget(h, &k, &o);
  return ttisnil(&o);
}

/* The read of t[key] at 'pc', or the store of 'v' there, where '__index' or '__newindex' is a
   function and the key was absent, or was that once: the call, and the other way if a check
   failed.  -1: it is none of these */
int vkeycall (VC *V, int pc, VR t, VR key, VR v, int res) {
  const TRFact *f = VFACT;
  Table *h;
  TMS e = v ? TM_NEWINDEX : TM_INDEX;
  int learned = f && (f->failed & (FAILED_ABSENT | FAILED_OTHER | FAILED_PLACE)), is;
  VR k = key, r, m, guard = 0, stored;
  VWays w;
  TValue o;
  if (VISOBJ(t)) {
    if (ISK(key) || (m = vobmeta(V, t)) == 0 || (h = vtable(V, m)) == NULL ||
        nodeof(h, VEVENT(V, e), (uint32_t *)&is) == NULL) return -1;
    t = vreal(V, t);
  }
  if (V->R->why || !ISTAB(t)) return 0;
  if (!visindexed(V, t, e))
    return f && (f->failed & FAILED_ABSENT) ? fail(V->R, "v:__index") : -1;
  h = vtable(V, t);
  if (VISMADE(t) && !ISK(key)) learned = 1;  /* (it will have some) */
  if (!learned && !vwasabsent(V, h, key)) return -1;
  if (!learned && h->asize == 0 && isdummy(h)) {  /* it has nothing at all */
    if (!vlayout(V, t, &guard)) return 0;
    PURE(VO_IS, 0, ARRAYOF(t), vconstint(V, 0), 0);
  }
  else {
    GCObject *s = VI(k)->ty == TY_STR ? vseenobj(V, k) : NULL;
    if (VI(k)->ty != TY_INT && (s == NULL || s->tt != LUA_VSHRSTR)) k = vways(V, k);
    is = vsuchitem(V, t, 0, &o);
    if ((is = vonetype(vtypesat(V, 1 << TY_NIL | 1 << is))) < TY_OPT) is = TY_WAYS;
    r = vany(V, t, 0, k, VRAW, learned ? is : TY_NIL);
    if (V->R->why) return 0;
    if (learned) {
      vbranchnil(V, r, &w);
      if (!vbothways(V, &w)) return 0;
      vtakeway(V, &w, 1);
      stored = v && VISOBJ(v) ? vreal(V, v) : v;
      if (v == 0) WR(res, VI(r)->ty == TY_OPT ? vsettle(V, r, 1) : r);
      else if (VI(k)->ty != TY_INT) vsetany(V, t, 0, k, 0, stored);
      else {
        lua_Integer n;
        VR b = vbase(V, k, &n);
        if (n > (1 << 27) || n < -(1 << 27)) return fail(V->R, "v:index");
        vsetany(V, t, b, 0, (int)n, stored);
      }
      vgoto(V, pc + 1, 0);
      vtakeway(V, &w, 0);
      V->st.snap = 0;
      if (f && f->level > LEVEL_SEEN) {  /* (tables of several classes) */
        vexit(V, pc, EX_T1);
        return pc + 1;
      }
    }
  }
  (void)VISOBJ(key);  /* (it was made with 't', or 'v' with one of them: the new names) */
  if (v) (void)VISOBJ(v);
  return vevcall(V, pc, vevent(V, t, e), t, key, v, res);
}

/* the metamethod of a comparison returns 'r': its way goes on where that leads */
static int vcompared (VC *V, VR r) {
  int k, f = V->frame, at = V->pc, ok;
  for (k = VFUNC(VF); k < V->top; k++) WRSLOT(k, VDEAD);
  if (V->R->why) return 0;
  V->pc = VF->callpc; V->frame = VF->parent;
  ok = vtest(V, V->pc, r, vkbool(V, 1), VC_EQ);
  V->frame = f; V->pc = at;
  return ok;
}

/* the return at 'pc' of an inlined function.  (Its variables are no upvalues and not
   to be closed: that needs OP_CLOSURE or OP_TBC, or an iterator with more) */
static int vreturn (VC *V, int pc) {
  const VFrame *F = VF;
  Instruction i = F->code[pc];
  OpCode op = GET_OPCODE(i);
  int a = GETARG_A(i), n = (op == OP_RETURN0) ? 0 : (op == OP_RETURN1) ? 1 : GETARG_B(i) - 1;
  int k, f = V->frame, at = V->pc, func = VFUNC(F), to = F->result, want = F->want;
  if (n < 0) n = vtakeopen(V, a);
  if (F->pcall == 1 && F->by == BY_TOSTRING) {
    VR r = n > 0 ? RD(a) : 0;
    if (r) { vwant(V, r, TY_STR); VDECIDED(r); }  /* (else an error) */
    if (r == 0 || VI(r)->ty != TY_STR) return fail(V->R, "v:string");
    n = 1;
  }
  else if (F->pcall == 1 && want != 0) { WRSLOT(to++, vkbool(V, 1)); want -= want > 0; }
  if (want < 0) {
    want = n;
    if (!vopened(V, V->frames[F->parent].off, to, n)) return 0;
  }
  if (VISCMP(GET_OPCODE(V->frames[F->parent].code[F->callpc])))
    return vcompared(V, n > 0 ? RDOPT(a) : vkbool(V, 0));
  for (k = 0; k < want; k++)  /* (each goes further down) */
    WRSLOT(to + k, k < n ? RDANY(a + k) : vconstbits(V, TY_NIL, 0));
  k = to + k > func ? to + k : func;
  for (; k < V->top; k++) WRSLOT(k, VDEAD);
  if (V->R->why) return 0;
  V->pc = F->callpc; V->frame = F->parent;
  vgoto(V, V->pc + 1, 0);
  V->frame = f; V->pc = at;
  return V->R->why == NULL;
}

/* (code) the frames of inlined functions up to 'f' */
static int vpushto (VC *V, int f, int end) {
  const VFrame *F = &V->frames[f], *P;
  const Proto *p;
  Item *t;
  if (f == 0) return 1;
  P = &V->frames[F->parent]; p = P->scan->p;
  if (!vpushto(V, F->parent, end) || !(t = item(V->R, JIT_ST_tr_push))) return 0;
  t->rb = SLOTS(F->off - P->off);
  t->a = SLOTS(F->scan->p->maxstacksize);
  t->cs = (uint32_t)(F->want + 1) | (F->tail ? (uint32_t)CIST_TAIL : 0) |
          ((uint32_t)F->cm << CIST_CCMT);
  t->pc0 = ADDR(p->code + F->callpc + 1);
  t->pc1 = ADDR(GET_OPCODE(p->code[F->callpc]) == OP_TAILCALL ?  /* ('visstrcall') */
                luaJ_pcaddr(p, F->callpc + 1) : luaJ_postaddr(p, F->callpc));
  if (F->mm) {  /* as 'mmframe' does it */
    t->st = JIT_ST_tr_pushmm;
    t->bn[0].off = t->cs;
    t->cs = (uint32_t)((const char *)luaJ_pcaddr(p, F->callpc + 1) - (const char *)p->jit_entry);
    t->pc1 = ADDR(luaJ_h_mmpost);
  }
  else if (F->pcall == 1) {  /* and that of 'pcall'; 'to': the innermost one */
    t->st = JIT_ST_tr_pushpc;
    t->bn[0].off = 0;
    t->bn[0].lsz = (uint32_t)(16 * (end - F->off + 1) + 4 * F->by + 2 * F->cm + F->tail);
    t->cs = (uint32_t)(F->want + 1) | (uint32_t)CIST_C;
  }
  else if (F->nextra) {
    t->st = JIT_ST_tr_pushva;
    t->bn[0].off = (uint32_t)VEXTRAS(F);
  }
  return 1;
}

static int vpush (VC *V, int f, int open) {
  int end = V->frames[f].off + V->frames[f].scan->p->maxstacksize;
  return vpushto(V, f, open > end ? open : end);  /* (open results may lie above it) */
}

/* (code) at the entry or in an era, with the exit 'sn': there is room for 'depth'
   frames and for values in memory */
static int vroom (VC *V, int depth, int sn) {
  TR *R = V->R;
  int more = V->nspill + V->nargs + VERIFYROOM + V->maxob;
  int size = V->top + more + 4;  /* (it pushes 4 values) */
  Ref room;
  Item *t;
  if (size < V->room) size = V->room;
  if (depth == 0 && more == 0) return 1;
  if (!(t = item(R, !depth ? JIT_ST_tr_roomn_1 :
                    stencilnamed(V->mm ? "tr_roomc_%d" : "tr_room_%d", depth)))) return 0;
  t->a = SLOTS(size); t->pc1 = ADDR(&R->ref->entry);
  t->x1 = room = vexitref(V, sn, EX_INTERP);
  if (!room.kind) return 0;
  R->exits[room.v].room = NEEDROOM(size + 1, depth);
  if (V->nspill ||  /* (tier 1 never makes it) */
      V->level) R->ref->nlack = T2_LACKS;  /* (the last call of a recursion lacks it) */
  return 1;
}
