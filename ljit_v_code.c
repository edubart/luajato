/*
** $Id: ljit_v_code.c $
** The region compiler (ljit_v.h): from values to items of code
** See Copyright Notice in lua.h
*/


#define VT1PC(k)	((k) & 0x1ffffff)
#define VT1FR(k)	((k) >> 25)

#define VABOUT	4096.0		/* an index, a length or a byte, for 'vabout' */

/* the slot in memory where 'v' lives.  One that is in a register or nowhere has none: that
   refuses the region */
int vmemof (VC *V, VR v) {
  vlintnamed(V, v);
  if (VHASSLOT(v)) return -1 - V->loc[v];
  vmust(V, 0, v, "is not in memory");
  V->R->why = "v:not in memory";
  return 0;
}

/* load what lives in memory, or store it there: pointers as integers, for the
   slots above the frame are no part of it */
int vget (VC *V, VR v, int d) {
  TR *R = V->R;
  return slotitem(R, stencilnamed(VISFLT(v) ? "t2_lmf_%d" : "t2_lmi_%d", d), vmemof(V, v)) >= 0 ? d : -1;
}

/* the number in register 'd' to slot 's', in the era 'e' */
static int vputslot (VC *V, int ty, int d, int s, int e) {
  int k = s - V->top;
  if (k < 0 || k >= 64 || !(V->eras[e].bare >> k & 1)) return storeslot(V->R, ty, d, s);
  return slotitem(V->R, stencilnamed(ty == TY_FLT ? "t2_smf_%d" : "t2_smi_%d", d), s) >= 0;
}

/* what an earlier call left in such slots may be the tag of an object, and the
   collector looks at them when they are in the frame of a later one */
static int vbare (VC *V, int e) {
  uint64_t m = V->eras[e].bare;
  int k;
  for (k = 0; m != 0; k++, m >>= 1)
    if ((m & 1) && slotitem(V->R, JIT_ST_tr_nil, V->top + k) < 0) return 0;
  return 1;
}

static int vput (VC *V, VR v, int d) {
  return vputslot(V, VISFLT(v) ? TY_FLT : TY_INT, d, vmemof(V, v), V->blocks[VI(v)->block].era);
}

/* the integer or pointer 'v' in a register: its own, or 'scr' */
int vintreg (VC *V, VR v, int scr) {
  TR *R = V->R;
  vlintnamed(V, v);
  if (ISK(v)) return kitem(R, stencilnamed("t2_imov_%d_k", scr), pooli(R, KINT(v))) ? scr : -1;
  if (VHASREG(v)) return V->loc[v];
  return vget(V, v, scr);
}

int vfltreg (VC *V, VR v, int scr) {
  TR *R = V->R;
  vlintnamed(V, v);
  if (ISK(v)) return kitem(R, stencilnamed("t2_fmov_%d_k", scr), poolf(R, knum(V, v))) ? scr : -1;
  if (VHASREG(v)) return V->loc[v];
  return vget(V, v, scr);
}

/* a new exit with 'sn', or NULL */
static Exit *newexit (VC *V, int sn, int kind) {
  TR *R = V->R;
  Exit *x;
  GROW(R, R->exits, R->nexits, R->maxexits, Exit, NULL)
  x = &R->exits[R->nexits];
  memset(x, 0, sizeof(*x));
  x->kind = kind; x->pc = V->snaps[sn].pc; x->item = -1;
  x->snap = sn; x->check = -1;
  return x;
}

/* the exit with 'sn'; K_NONE: it fails */
Ref vexitref (VC *V, int sn, int kind) {
  TR *R = V->R;
  Exit *x;
  if (kind == EX_GUARD && V->snaps[sn].x >= 0) return ref(K_EXIT, V->snaps[sn].x);
  if ((x = newexit(V, sn, kind)) == NULL) return ref(K_NONE, 0);
  x->pushed = R->pop;
  if (kind == EX_GUARD) V->snaps[sn].x = R->nexits;
  return ref(K_EXIT, R->nexits++);
}

/* the way out with 'sn' for a check or a way that failed: it says which one it was */
Ref vfailref (VC *V, int sn, TRCheck c) {
  TR *R = V->R;
  TRVer *v = R->ver;
  int k;
  Exit *x;
  for (k = R->nexits - 1; k >= 0 && k > R->nexits - 8; k--)
    if (R->exits[k].check >= 0 && R->exits[k].snap == sn &&
        samecheck(&v->checks[R->exits[k].check], &c)) return ref(K_EXIT, k);
  if (v->ncheck == v->maxcheck) {  /* (they stay with the version) */
    TRCheck *more = (TRCheck *)realloc(v->checks, 2u * (unsigned)v->ncheck * sizeof(*more) +
                                                  16 * sizeof(*more));
    if (more == NULL) { R->why = "out of memory"; return ref(K_NONE, 0); }
    v->checks = more; v->maxcheck = 2 * v->ncheck + 16;
  }
  v->checks[v->ncheck] = c;
  x = newexit(V, sn, EX_GUARD);
  if (x == NULL) return ref(K_NONE, 0);
  x->check = v->ncheck++;
  return ref(K_EXIT, R->nexits++);
}

/* a template for slot 's' and a tag */
static int vtagitem (TR *R, int st, int s, int tag) {
  int it = slotitem(R, st, s);
  if (it < 0) return 0;
  R->items[it].bn[0].off = (uint32_t)tag;
  return 1;
}

/* 'v', no number, to slot 'slot'.  (A boolean is all in its tag) */
static int vothertoslot (VC *V, VR v, int slot) {
  TR *R = V->R;
  int d, ty = VI(v)->ty, k = VNOWHERE(v), tag = vtags[ty];
  uint64_t c = k && ISK(v) ? V->consts[VI(v)->k] : 0;
  if (ty == TY_NIL) return slotitem(R, JIT_ST_tr_nil, slot) >= 0;
  if (k && ty == TY_STR) tag = ctb(((const GCObject *)(uintptr_t)c)->tt);
  if (k && ty == TY_BOOL) tag = LUA_VFALSE | (int)c << 4;
  if (!k && (d = vintreg(V, v, ISCR)) < 0) return 0;
  if ((d = slotitem(R, k ? JIT_ST_tm_vputk : stencilnamed(ty == TY_STR ? "tm_vputs_%d" :
                    ty == TY_BOOL ? "tm_vputb_%d" : "tm_vputp_%d", d), slot)) < 0) return 0;
  R->items[d].bn[0].off = (uint32_t)tag;
  R->items[d].pc0 = c;
  return 1;
}

/* 'v', an integer that only exits need, to slot 'slot': it is made there ('VSUM',
   'VREST') */
static int vsumtoslot (VC *V, VR v, int slot) {
  TR *R = V->R;
  int d, sum = VSUM(VI(v)), rest;
  VR w = sum ? VI(v)->a : v;
  if ((rest = V->need[w] == 1) != 0) {
    if ((d = vintreg(V, VI(w)->c, ISCR)) < 0 || !movereg(R, TY_INT, ISCR, d)) return 0;
    w = VI(w)->d;
  }
  if ((d = slotitem(R, VHASREG(w) ?
                       stencilnamed(rest ? "tm_vrest_5_%d" : "t2_sts_%d", V->loc[w]) :
                       rest ? JIT_ST_tm_vrest_5_m : JIT_ST_t2_sts_m, slot)) < 0) return 0;
  if (!VHASREG(w)) R->items[d].rb = SLOTS(vmemof(V, w));
  R->items[d].ko = (uint32_t)((sum ? KINT(VI(v)->b) : 0) + 127);
  return 1;
}

/* value 'v' to slot 'slot' */
int vtoslot (VC *V, VR v, int slot) {
  TR *R = V->R;
  int d, ty = VI(v)->ty;
  if (slot & VSPARE) slot = (slot & (VTAGOF | VISOF)) | (V->top + (slot & 0xff));
  if (ty == TY_WAYS) {
    if ((d = slotitem(R, JIT_ST_t2_movemem, slot)) < 0) return 0;
    R->items[d].rb = SLOTS(vmemof(V, v));
    return 1;
  }
  if (slot & (VTAGOF | VISOF)) {
    if (ISK(v) ? !kitem(R, stencilnamed("t2_imov_%d_k", d = ISCR), pooli(R, KINT(v))) :
        (d = vintreg(V, v, ISCR)) < 0) return 0;
    return slotitem(R, stencilnamed(slot & VISOF ? "tm_vnil_%d" : "tm_vint_%d", d),
                    slot & (VTAGOF - 1)) >= 0;
  }
  if (!ISNUM(v)) return vothertoslot(V, v, slot);
  if (VNOWHERE(v)) {
    if ((d = slotitem(R, VISFLT(v) ? JIT_ST_tr_setf : JIT_ST_tr_seti, slot)) < 0)
      return 0;
    R->items[d].pc0 = R->items[d].pc1 = ISK(v) ? V->consts[VI(v)->k] : 0;
  }
  else if (V->need[v] == 1) return vsumtoslot(V, v, slot);
  else if ((d = VISFLT(v) ? vfltreg(V, v, 7) : vintreg(V, v, ISCR)) < 0 ||
           !storeslot(R, ty, d, slot)) return 0;
  return 1;
}

/* is 'v' made by exits? */
#define VSUNK(v)	(VOBNAME(v) || VISFNEW(v))

/* An exit's list 'e' has values for slots, then, from its first VS_OBJ on, the objects to make,
   each with the values of its fields.  These wait in slots of their own: which one of them
   entry 'j' has, or -1 */
static int vobat (const VSlot *e, int j) {
  int k = 0, n = 0;
  while (e[k].s != VS_OBJ) k++;
  if (j < k) return -1;
  for (; k < j; k++) n += e[k].s == VS_OBJ || !(e[k].s & VTAGOF);
  return n;
}

/* entry 'j' has an object, which is made by now: it gets it.  They wait from slot 'area' on */
static int vobcopy (VC *V, const VSlot *e, int j, int area) {
  int k = 0, at = vobat(e, j);
  Item *t;
  while (e[k].s != VS_OBJ || e[k].v != e[j].v) k++;
  if (!(t = item(V->R, JIT_ST_t2_movemem))) return 0;
  t->ra = SLOTS(at < 0 ? e[j].s : area + at);
  t->rb = SLOTS(area + vobat(e, k));
  return 1;
}

/* the values of the exit 's' go to their slots, and its objects are made ('first': the
   place of the first one in its list) */
static int vexitvalues (VC *V, const VSnap *s, int first) {
  const VSlot *e = &V->snapslots[s->at];
  int j, k, area = V->top + V->nspill, at = area;
  for (j = 0; j < s->n; j++) {
    int slot = e[j].s;
    if (slot == VS_OBJ) slot = at++;
    else if (j > first) slot = slot & VTAGOF ? VTAGOF + at - 1 : at++;  /* a field */
    if (!VSUNK(e[j].v)) { if (!vtoslot(V, e[j].v, slot)) return 0; }
    else if (j >= first && slotitem(V->R, JIT_ST_tr_nil, slot) < 0) return 0;  /* (not yet) */
  }
  if (first == s->n) return 1;
  for (j = first; j < s->n; j = k) {  /* the objects, those in fields first ... */
    for (k = j + 1; k < s->n && e[k].s != VS_OBJ; k++)
      if (VSUNK(e[k].v) && !vobcopy(V, e, k, area)) return 0;
    if (!(VOBNAME(e[j].v) ? vobmake : vfnmake)(V, e[j].v, area + vobat(e, j), &e[j + 1],
                                            k - j - 1, at)) return 0;
  }
  for (j = 0; j < first; j++)  /* ... and the slots that have them */
    if (VSUNK(e[j].v) && !vobcopy(V, e, j, area)) return 0;
  return 1;
}

/* the exit of a check counts, and may lead to a region that begins there */
static int vdeoptcode (VC *V, const VSnap *s, const Instruction *u) {
  TR *R = V->R;
  Item *t;
  const VFrame *F;
  TRGuard *g = (TRGuard *)calloc(1, sizeof(TRGuard));
  if (g == NULL) return fail(R, "out of memory");
  g->r = R->ref; g->v = R->ver; g->next = R->ver->guards; R->ver->guards = g;
  g->pc = u;
  for (F = &V->frames[s->frame]; F->parent > 0; F = &V->frames[F->parent]) ;
  g->call = F->parent < 0 ? VFLD : VFUNC(F) - (F->pcall == 1);
  g->slot = V->frames[s->frame].off;
  if (!(t = item(R, JIT_ST_tr_deopt))) return 0;
  t->pc1 = ADDR(g);
  t->target = ref(K_ITEM, R->nitems);
  return 1;
}

/* the exit 'x', which goes on at 'u', makes room for frames and for values in memory */
static int vmoreroom (VC *V, const Exit *x, const Instruction *u) {
  TR *R = V->R;
  Item *t = item(R, JIT_ST_tr_moreroom);
  if (t == NULL) return 0;
  t->pc0 = ADDR(u + 1); t->pc1 = ADDR(R->ref);
  t->a = (uint32_t)luaP_isIT(*u); t->cs = (uint32_t)x->room;
  t->x0 = t->cont = ref(K_ITEM, R->nitems);
  return 1;
}

/* a collection that may be due at the exit 'x', which goes on at 'u' */
static int vexitgc (VC *V, const Exit *x, const VSnap *s, const Instruction *u) {
  TR *R = V->R;
  Item *t = item(R, JIT_ST_tr_gcstep);
  if (t == NULL) return 0;
  t->pc0 = ADDR(u + 1); t->a = (uint32_t)luaP_isIT(*u);
  if (x->due && !t->a) {
    const VScan *S = V->frames[s->frame].scan;  /* (dead ones may hold what it waits for) */
    VSet l = vliveat(S, s->pc) | vlocals(S, s->pc) | 1;
    for (t->a = 1; l != 0; l >>= 1) t->a++;  /* its registers in use */
  }
  t->x0 = t->cont = ref(K_ITEM, R->nitems);
  if (x->kind == EX_INTERP) return 1;
  t->cont = ref(K_ITEM, R->nitems + 1);  /* (a hook, or another reason to go on there) */
  if (!(t = item(R, JIT_ST_exit))) return 0;
  t->pc0 = ADDR(u);
  return 1;
}

/* the code of the exit 'x': the state of tier 1 or of the interpreter, and there */
static int vexitcode (VC *V, Exit *x) {
  TR *R = V->R;
  const VSnap *s = &V->snaps[x->snap];
  const VFrame *F = &V->frames[s->frame];
  const Instruction *u = F->scan->p->code + s->pc;
  int first = 0;  /* object */
  Item *t;
  x->item = R->nitems;
  R->pc = R->head;
  if (x->check >= 0) {  /* it says which check it was; the rest is shared */
    Ref on = vexitref(V, x->snap, EX_GUARD);
    if (!on.kind || !(t = item(R, JIT_ST_tr_why))) return 0;
    t->pc0 = (uint64_t)x->check; t->pc1 = ADDR(&R->ref->failed); t->target = on;
    return 1;
  }
  while (first < s->n && V->snapslots[s->at + first].s != VS_OBJ) first++;
  if (!vexitvalues(V, s, first)) return 0;
  if (R->usesci && newitem(R, JIT_ST_tr_ci) < 0) return 0;
  lua_assert(x->kind != EX_GUARD || !x->pushed);  /* ('ci' is that of the region) */
  if (x->kind == EX_GUARD && !vdeoptcode(V, s, u)) return 0;
  if (!x->pushed && !vpush(V, s->frame, VOPENEND(s->open))) return 0;
  if (s->open && slotitem(R, JIT_ST_tr_settop, VOPENEND(s->open) - F->off) < 0) return 0;
  if (F->pcall) {  /* the rest of it, in C and with a handler */
    if (!(t = item(R, JIT_ST_tr_pcrest))) return 0;
    t->pc0 = ADDR(u);
    return 1;
  }
  if (x->room && !vmoreroom(V, x, u)) return 0;
  if ((first < s->n || x->due) && !vexitgc(V, x, s, u)) return 0;
  if (!(t = item(R, x->kind == EX_INTERP ? JIT_ST_exit : JIT_ST_t2_jmp))) return 0;
  t->target.kind = K_ABS;
  t->pc0 = x->kind == EX_INTERP ? ADDR(u) : x->kind == EX_T1 && s->frame == 0 && s->pc < R->head ?
             ADDR(luaJ_t2_turnaddr(R->p, s->pc)) : ADDR(luaJ_pcaddr(F->scan->p, s->pc));
  return 1;
}

/* a direct call of 'q', the instruction at 'u' */
static void vcallitem (Item *t, const Instruction *u, const Proto *q) {
  t->ra = SLOTS(GETARG_A(*u)); t->rb = SLOTS(GETARG_B(*u));
  t->a = SLOTS(q->maxstacksize); t->cs = (uint32_t)GETARG_C(*u);
  t->pc0 = ADDR(u + 1); t->pc1 = ADDR(q->jit_entry);
}

/* the frames of inlined functions from 'F' on that 'vpush' has made go away */
static int vpop (VC *V, const VFrame *F) {
  Item *t;
  V->R->pop = 0;
  for (; F->parent >= 0; F = &V->frames[F->parent]) {
    if (!(t = item(V->R, JIT_ST_tr_pop))) return 0;
    t->rb = SLOTS(F->off - V->frames[F->parent].off);
  }
  return V->R->why == NULL;
}

/* the instruction k (VT1PC, VT1FR) as in tier 1; 'to': where a comparison goes; 'kind': a
   direct call of 'q', or (2) of the region's own function */
static int vtier1code (VC *V, int k, int to, int open, int kind, const Proto *q) {
  TR *R = V->R;
  const VFrame *F = &V->frames[VT1FR(k)];
  const Proto *p = F->scan->p;
  int pc = VT1PC(k), it, n;  /* 'n': the instruction after it */
  const JitPcInfo *pi = &luaJ_t1select(p)[pc];
  int post = pi->post, st = !kind ? pi->st : kind == 2 ? JIT_ST_tr_callself : JIT_ST_tr_call;
  OpCode op = GET_OPCODE(F->code[pc]);
  Item *t;
  n = VISCMP(op) ? pc + 2 : to >= 0 ? pc + 1 : VISLAST(op) ? pc :
      luaJ_t1target(p, pc, op == OP_TFORPREP ? JIT_HOLE_TARGET : JIT_HOLE_CONT);
  R->pc = pc;
  if (open && slotitem(R, JIT_ST_tr_settop, VOPENEND(open)) < 0) return 0;
  if (R->usesci && newitem(R, JIT_ST_tr_ci) < 0) return 0;
  V->frame = VT1FR(k);
  if (!vpush(V, V->frame, 0) || (it = newitem(R, st)) < 0) return 0;
  R->pop = V->frame;  /* (exits and items have the frames) */
#define ATPC(pc,kind)	vexitref(V, vempty(V, pc), kind)
  t = &R->items[it];
  if (kind) vcallitem(t, F->code + pc, q);
  else { t->t1 = p; t->t1pc = pc; }
  if (op >= OP_RETURN && op <= OP_RETURN1 && V->loops[0].slow)
    t->pc0 = ADDR(p->code);  /* for 'luaJ_h_rethook': no RETURN, so a hook comes too late */
  t->x0 = ATPC(pc, EX_INTERP);
  t->x1 = ATPC(n == pc + 2 ? pc + 1 : n, EX_INTERP);
  t->x2 = ATPC(VISCMP(op) ? pc + 2 : n, EX_INTERP);
  t->cont = t->skip = t->target = t->xt = ref(K_ITEM, it + 1);
  if (to >= 0) {
    t->target = ref(K_STUB, to);
    t->xt = ATPC(luaJ_t1target(p, pc, JIT_HOLE_TARGET), EX_INTERP);
  }
  else if (op >= OP_ADDI && op <= OP_SHR)
    t->target = ATPC(pc + 1, EX_T1);  /* (its metamethod) */
  if (kind == 2) t->target = ref(K_ITEM, 0);
  if (post != JIT_ST_NONE) {
    if (newitem(R, post) < 0) return 0;
    t = &R->items[it + 1];
    t->t1 = p; t->t1pc = pc; t->x1 = ATPC(pc + 1, EX_INTERP);
    t[-1].post = ref(K_ITEM, it + 1); t[-1].cont = ref(K_ITEM, it + 2);
  }
  if (op >= OP_SETTABUP && op <= OP_SETFIELD) {  /* a table may have grown, and the calls
                                       that collect in tier 1 may be compiled here */
    if (!(t = item(R, JIT_ST_tr_gcstep))) return 0;
    t->pc0 = ADDR(F->code + pc + 1); t->a = 0;
    t->x0 = ATPC(pc + 1, EX_INTERP); t->cont = ref(K_ITEM, R->nitems);
  }
  return vpop(V, F);
}

/* About how large the integer 'r' is, or infinite where nothing tells.  Only a guess, to
   choose between templates that are right for all values: an index counts as small
   wherever its loop starts, for (x + dx) % w with dx from -1 on is common */
static double vabout (VC *V, VR r, int depth) {
  const VIns *i = VI(r);
  double a, b;
  int l;
  if (depth == 0) return HUGE_VAL;
  switch (i->op) {
    case VO_K: return KINT(r) < 0 ? HUGE_VAL : cast_num(KINT(r));
    case VO_BYTE: case VO_LEN: return VABOUT;
    case VO_MOD: return vabout(V, i->b, depth - 1);
    case VO_PHI:
      for (l = 1; l <= V->nloops; l++) if (V->loops[l].index == r) return VABOUT;
      if (VI(i->a)->op == VO_SLOT) return vabout(V, i->b, depth - 1);  /* (mostly a loop that had begun) */
      break;
    case VO_ADD:
      if (ISK(i->b) && KINT(i->b) < 0) return vabout(V, i->a, depth - 1);  /* (mostly as i - 1) */
      break;
    case VO_MUL: case VO_BAND: case VO_BOR: case VO_BXOR: break;
    default: return HUGE_VAL;
  }
  a = vabout(V, i->a, depth - 1); b = vabout(V, i->b, depth - 1);
  if (i->op == VO_MUL) return a * b;
  if (i->op == VO_BAND) return a < b ? a : b;
  return a + b;
}

/* the remainder by a constant 'i' in register 'd' */
static int vmodk (VC *V, const VIns *i, int d) {
  return idivk(V->R, vabout(V, i->a, 6) < 4294967296.0 ? 2 : 1, d, KINT(i->b));
}

/* the integer operation 'i' in register 'd' */
static int vintbinop (VC *V, const VIns *i, int d) {
  static const char *const names[] = {"add", "sub", "mul", "", "mod", "idiv", "band",
    "bor", "bxor", "shl", "shr"};
  TR *R = V->R;
  const char *op = names[i->op <= VO_SHR ? i->op - VO_ADD : 0];
  int shift = (i->op == VO_SHL || i->op == VO_SHR) && i->b;
  int a, b;
  if ((i->op == VO_ADD || i->op == VO_LAST) && ISK(i->b) &&
      KINT(i->b) == (int)KINT(i->b)) {
    Item *t;
    if ((a = vintreg(V, i->a, ISCR)) < 0 ||
        !(t = item(R, stencilnamed("t2_iop_add_%d_%d_k", d, a)))) return 0;
    t->a = (uint32_t)KINT(i->b);
    return 1;
  }
  if (!shift && (i->op == VO_NEG || i->op == VO_SHL || i->op == VO_SHR || ISK(i->b))) {
    if ((a = vintreg(V, i->a, d)) < 0 || !movereg(R, TY_INT, d, a)) return 0;
    if (i->op == VO_NEG) return newitem(R, stencilnamed("t2_ineg_%d", d)) >= 0;
    if (i->op == VO_SHL) return shiftk(R, "shl", d, i->k);
    if (i->op == VO_SHR) return shiftk(R, "shr", d, i->k);
    if (i->op == VO_MOD) return vmodk(V, i, d);
    if (i->op == VO_IDIV) return idivk(R, 0, d, KINT(i->b));
    return kitem(R, stencilnamed("t2_iop_%s_%d_k", op, d), pooli(R, KINT(i->b)));
  }
  b = VHASREG(i->b) ? V->loc[i->b] : -1;
  if ((b == d && i->a != i->b) || (b < 0 && shift && d != ISCR)) {
    if (i->op == VO_SUB || i->op == VO_MOD || i->op == VO_IDIV || shift)
      return vintbinop(V, i, ISCR) && movereg(R, TY_INT, d, ISCR);
    if ((a = vintreg(V, i->a, ISCR)) < 0) return 0;
    return newitem(R, stencilnamed("t2_iop_%s_%d_%d", op, d, a)) >= 0;
  }
  if ((a = vintreg(V, i->a, d)) < 0 || !movereg(R, TY_INT, d, a)) return 0;
  if (b < 0) return slotitem(R, stencilnamed("t2_iop_%s_%d_m", op, d), vmemof(V, i->b)) >= 0;
  return newitem(R, stencilnamed("t2_iop_%s_%d_%d", op, d, b)) >= 0;
}

/* Fd := Fa op the second operand of 'i' */
static int vfltbinop (VC *V, const VIns *i, int d, int a) {
  static const char *const names[] = {"add", "sub", "mul", "div", "", "idiv"};
  const char *op = names[i->op - VO_ADD];
  TR *R = V->R;
  int b = V->loc[i->b];
  if (ISK(i->b)) {
    lua_Number n = knum(V, i->b);
    if (i->op == VO_MUL && n == 2)
      return newitem(R, stencilnamed("t2_fop_add_%d_%d_%d", d, a, a)) >= 0;
    if (i->op == VO_DIV && ispow2f(n)) { op = "mul"; n = 1 / n; }
    return kitem(R, stencilnamed("t2_fop_%s_%d_%d_k", op, d, a), poolf(R, n));
  }
  if (!VHASREG(i->b))
    return slotitem(R, stencilnamed("t2_fop_%s_%d_%d_m", op, d, a), vmemof(V, i->b)) >= 0;
  if (b == d && a != d && (a == 7 || V->end[i->a] <= V->pos[i - V->ir]))  /* (two moves less) */
    return newitem(R, stencilnamed("t2_fop_%s_%d_%d_%d", op, a, a, b)) >= 0 &&
           movereg(R, TY_FLT, d, a);
  return newitem(R, stencilnamed("t2_fop_%s_%d_%d_%d", op, d, a, b)) >= 0;
}

static int vfltop (VC *V, const VIns *i, int d) {
  TR *R = V->R;
  int a;
  if (i->op == VO_I2F)
    return (a = vintreg(V, i->a, ISCR)) >= 0 &&
           newitem(R, stencilnamed("t2_fcvt_%d_%d", d, a)) >= 0;
  if (i->op == VO_NEG)
    return (a = vfltreg(V, i->a, d)) >= 0 && movereg(R, TY_FLT, d, a) &&
           newitem(R, stencilnamed("t2_fneg_%d", d)) >= 0;
  if ((a = vfltreg(V, i->a, 7)) < 0) return 0;
  if (i->op == VO_IDIV)  /* (its templates work there) */
    return movereg(R, TY_FLT, 7, a) && vfltbinop(V, i, 7, 7) && movereg(R, TY_FLT, d, 7);
  return vfltbinop(V, i, d, a);
}

/* the integer or pointer 'v' in register 'd' */
int vinreg (VC *V, VR v, int d) {
  int s = vintreg(V, v, d);
  return s >= 0 && movereg(V->R, TY_INT, d, s);
}

/* the slot of 'i' */
static int vslotin (VC *V, const VIns *i) {
  if (i->op == VO_TMP || i->op == VO_TMPI || i->op == VO_TMPIS || i->op == VO_MTOF)
    return VTMPAT(V, i);
  return i->k > 0 && (i->k & VSPARE) ? V->top + (i->k & 0xff) : i->k;
}

/* an item for 'i', with its result in register 'd': 'name' and 'holes' are those of a row
   of 'ljit_v_ops.h', which says what they mean.  NULL: failed */
Item *vtemplate (VC *V, const VIns *i, int d, const char *name, int holes) {
  TR *R = V->R;
  char buf[48], *s = buf;
  uint64_t h = 0;  /* of the name, as in 'stencilnamed' */
  int fixed = holes & (H_A5 | H_B5 | H_C5);
  int used = (fixed || (holes & H_IN5)) ? 1 << ISCR : 0;  /* scratch registers */
  int tag = holes & H_KTAG ? i->k : i->ty;
  Item *t;
  if (fixed && !vinreg(V, fixed == H_A5 ? i->a : fixed == H_B5 ? i->b : i->c, ISCR))
    return NULL;
#define ADDC(c)	(*s = (char)(c), h = JIT_ADDHASH(h, *s), s++)
  for (; *name; name++) {
    int c, r;
    VR v;
    if (*name != '%') { ADDC(*name); continue; }
    switch (c = *++name) {
      case 'r': ADDC('0' + d); continue;
      case 't': ADDC(i->ty == TY_FLT ? 'f' : 'i'); continue;
      case 'e': if (VEITHER(tag)) ADDC('e'); continue;
      case 'a': v = i->a; break;
      case 'b': case 'B': v = i->b; break;
      case 'c': case 'C': v = i->c; break;
      default: v = i->d; break;  /* d, D */
    }
    r = !(used & 1 << ISCR) ? ISCR : !(used & 1 << 7) ? 7 : 6;
    if (name[1] >= '0' && name[1] <= '9') r = *++name - '0';
    if (v == 0 && c < 'a') { ADDC('k'); continue; }
    if (VISFLT(v)) c = vfltreg(V, v, 7);
    else {
      if (!VHASREG(v)) used |= 1 << r;
      vlintscratch(V, v, r);
      c = vintreg(V, v, r);
    }
    if (c < 0) return NULL;
    ADDC('0' + c);
  }
#undef ADDC
  *s = '\0';
  if (!(t = item(R, luaJ_findstencil(buf, h)))) return NULL;
  if (holes & H_K) t->a = (uint32_t)i->k;
  if (holes & H_SLOT) t->ra = SLOTS(vslotin(V, i));
  if (holes & H_MEMA) t->ra = SLOTS(vmemof(V, i->a));
  if (holes & H_MEMB) t->rb = SLOTS(vmemof(V, i->b));
  if (holes & (H_TAG | H_KTAG)) t->bn[0].off = vtags[tag];
  if (holes & H_WHY) t->x0 = vcheckref(V, i);
  if (holes & H_T1) t->x0 = vexitref(V, i->exit, EX_T1);
  return t;
}

/* item (k < VFIELD) or field k at an address: its value and tag */
static void vnumat (Item *t, int k) {
  t->a = (uint32_t)(k >= VFIELD ? k - VFIELD : -k * 8);
  t->ko = (uint32_t)(k >= VFIELD ? k - VFIELD + (int)offsetof(TValue, tt_) :
                     k - 1 + (int)sizeof(unsigned));
}

/* what is in slot 'k', if it has the type of 'r' */
static int vslotcode (VC *V, VR r, int d, int k) {
  TR *R = V->R;
  int ty = VI(r)->ty;
  if (ty <= TY_TAB) {
    if (slotitem(R, stencilnamed("t2_ld%c_%d", "?ift"[ty], d), k) < 0) return 0;
  }
  else if (!vtagitem(R, VEITHER(ty) ? JIT_ST_tm_vise : JIT_ST_tm_vis, k, vtags[ty])) return 0;
  if (!exititem(R, R->nitems - 1, vcheckref(V, VI(r)))) return 0;
  if (ty <= TY_TAB || ty == TY_NIL) return 1;
  if (ty == TY_BOOL)
    return slotitem(R, JIT_ST_tm_vbool_5, k) >= 0 && movereg(R, TY_INT, d, ISCR);
  return slotitem(R, stencilnamed("t2_lmi_%d", d), k) >= 0;
}

/* VO_STAG */
static int vstagcode (VC *V, const VIns *i) {
  int tag = i->ty == TY_NIL ? LUA_VNIL : vtags[i->ty], c;
  Item *t;
  if (i->ty == TY_BOOL || i->ty == TY_STR) {
    if (!ISK(i->c))  /* from the value */
      return (c = vintreg(V, i->c, ISCR)) >= 0 &&
             newitem(V->R, stencilnamed("tm_vtagof%c_5_%d", i->ty == TY_STR ? 's' : 'b', c)) >= 0 &&
             vtemplate(V, i, 0, "tm_vputb_5_%B_%a", H_K | H_IN5) != NULL;
    tag = i->ty == TY_STR ? ctb(((const GCObject *)V->example[i->c])->tt) :
          KINT(i->c) ? LUA_VTRUE : LUA_VFALSE;
  }
  if (!(t = vtemplate(V, i, 0, "tm_vputt_%B7_%a", H_K))) return 0;
  t->bn[0].off = (uint32_t)tag;
  return 1;
}

static int vbarrcode (VC *V, const VIns *i) {
  Item *t;
  if (i->k == VB_WATCH) return vtemplate(V, i, 0, "tm_vwatch_%a", 0) != NULL;
  if (i->k == VB_TABLE)  /* (register 7 is only for values in memory) */
    return vtemplate(V, i, 0, ISK(i->b) ? "tm_vbarr_%b_%a7" : "tm_vbarr_%b7_%a", 0) != NULL;
  if (!(t = vtemplate(V, i, 0, "tm_vbaru_%b", 0))) return 0;
  t->uvb = UPVOFF(i->k);
  return 1;
}

/* VO_ALL */
static int vallcode (VC *V, const VIns *i) {
  TR *R = V->R;
  int first = i->k == VALLK(1, 1) && i->b == 0;  /* from the first one on */
  int known = ISK(i->c);
  static const char *const names[3][2] = {  /* [][known] */
    {"tm_vall%e_5_%a7_%c", "tm_vall%e_5_%a7_k"}, {"tm_vall%e1_5_%a7_%c", "tm_vall%e_5_%a7_k"},
    {"tm_vall%e0_%a7_%c", "tm_vall%e0_%a7_k"}};
  TRCheck c = vcheckof(V, i);
  Item *t;
  if (!first && !(i->b ? vinreg(V, i->b, ISCR) :
                         kitem(R, stencilnamed("t2_imov_%d_k", ISCR), pooli(R, 0)))) return 0;
  t = vtemplate(V, i, 0, names[first ? 2 : i->k >> 8 == 1][known], H_IN5);
  if (t == NULL) return 0;
  if (known) t->kc = pooli(R, KINT(i->c));
  t->ko = (uint32_t)(i->k & 255); t->a = (uint32_t)(i->k >> 8);
  t->pc1 = vtags[i->ty] * (uint64_t)0x0101010101010101u;
  t->x0 = vcheckref(V, i);
  c.expected = FAILED_EARLY;
  t->x1 = vfailref(V, i->exit, c);
  return 1;
}

/* is 'i' of an instruction that 'vkeycall' can do, for a table like the one that was seen? */
static int vfnindex (const VC *V, const VIns *i) {
  OpCode op = GET_OPCODE(V->frames[i->from >> 24].code[i->from & 0xffffff]);
  if (op != OP_GETTABLE && op != OP_GETI && op != OP_SETTABLE && op != OP_SETI) return 0;
  return visindexed(V, i->a, i->op == VO_GET ? TM_INDEX : TM_NEWINDEX);
}

/* VO_GET and VO_SET of an item or, with a key c, of what that finds */
static int vanycode (VC *V, const VIns *i) {
  int get = i->op == VO_GET, ty = i->c ? VI(i->c)->ty : TY_NIL;
  int k = get && ty == TY_STR && ISK(i->c) &&
          strisshr((const TString *)V->example[i->c]);  /* (a long one: tier 1) */
  static const char *const names[3][5] = {
    {"tm_vset_%B7_%a", "", "tm_vsetw_%a7", "tm_vsets_5_%a7", "tm_vsetv_5_%a7"},
    {"tm_vget_%B7_%a", "tm_vgetf_5_%a7", "tm_vgetw_%a7", "tm_vgets_5_%a7", "tm_vgetv_5_%a7"},
    {"", "tm_vgetfr_5_%a7", "tm_vgetwr_%a7", "tm_vgetsr_5_%a7", "tm_vgetir_5_%a7"}};
  int how = !i->c ? 0 : k ? 1 : ty == TY_WAYS ? 2 : ty == TY_STR ? 3 : 4;
  int raw = i->c && i->k == VRAW, absent = !raw && vfnindex(V, i);
  TRCheck c = vcheckof(V, i);
  Item *t = vtemplate(V, i, 0, raw && !get ? "tm_vsetwr_%a7" : names[get + raw][how],
                      how >= 3 ? H_C5 : 0);
  if (t == NULL) return 0;
  if (!i->c) t->a = (uint32_t)(i->k - 1);
  else if (ty == TY_WAYS) t->rb = SLOTS(vmemof(V, i->c));
  else if (k) t->pc0 = l_castS2U(KINT(i->c));
  t->ra = SLOTS(V->top + (int)i->d);
  c.expected = absent ? FAILED_ABSENT : get && i->c ? FAILED_ALL : FAILED_TURNS;
  *(get ? &t->x0 : &t->x1) = c.expected != FAILED_TURNS ||  /* (a metamethod or a new key) */
                             (V->R->ver->looksahead && vturnsat(V->R->ref) >= 0) ?
                             vfailref(V, i->exit, c) : vexitref(V, i->exit, EX_T1);
  return 1;
}

/* VO_FIND */
static Item *vfindcode (VC *V, const VIns *i) {
  int str = VI(i->b)->ty == TY_STR;
  const TString *s = str && ISK(i->b) ? (const TString *)V->example[i->b] : NULL;
  int k = s && s->tt == LUA_VSHRSTR;
  Item *t = vtemplate(V, i, 0, k ? "tm_vfindk_5_%a7" : str ? "tm_vfind_5_%a7" :
                      "tm_vfindp_5_%a7", k ? 0 : H_B5);
  if (t == NULL) return NULL;
  if (k) { t->pc0 = ADDR(s); t->ko = s->hash; }
  else if (!str) t->bn[0].off = vtags[VI(i->b)->ty];
  t->pc1 = ADDR(&G(V->R->L)->nilvalue);
  return t;
}

/* VO_COPY */
static int vcopycode (VC *V, const VIns *i) {
  Item *t = vtemplate(V, i, 0, i->a ? "tm_vgetn_5" : "t2_movemem", i->a ? H_A5 | H_SLOT : H_SLOT);
  if (t == NULL) return 0;
  if (i->a) {  /* the value or the key of a node */
    t->a = i->d ? (uint32_t)offsetof(Node, u.key_val) : 0;
    t->ko = i->d ? (uint32_t)offsetof(Node, u.key_tt) : (uint32_t)offsetof(TValue, tt_);
  }
  else t->rb = SLOTS(i->d & VSPARE ? V->top + V->nspill + (i->d & 0xff) : i->d);
  return 1;
}

/* VO_ROOM */
static int vroomcode (VC *V, const VIns *i) {
  const VFrame *F = &V->frames[V->snaps[i->exit].frame];  /* the exit's */
  Ref x = vexitref(V, i->exit, EX_T1);
  Item *t;
  if (!x.kind || !(t = item(V->R, stencilnamed("t2_room_%d", i->k + 1)))) return 0;
  V->R->exits[x.v].room = NEEDROOM(V->calltop + LUA_MINSTACK - F->off, i->k - F->depth + 1);
  t->a = SLOTS(V->calltop + LUA_MINSTACK); t->x0 = x;
  return 1;
}

/* may object 'r' come to the end of block 'to' without being made? */
static int vunmade (VC *V, VR r, int to) {
  int b = VI(r)->block, k;
  VR t;
  for (k = 0; k <= to; k++) V->blocks[k].on = 0;
  for (t = V->chain[VO_NEW]; t; t = VI(t)->prev)
    if (VI(t)->k == VI(r)->k && V->need[t])
      V->blocks[VI(t)->block].on = 2;
  for (V->blocks[b].on |= 1; b < to; b++) {
    const VBlock *B = &V->blocks[b];
    if (B->on != 1) continue;
    if (B->term == VT_LAST) return 1;
    for (k = 0; k < 2; k++)
      if (B->succ[k] > b && B->succ[k] <= to) V->blocks[B->succ[k]].on |= 1;
  }
  return V->blocks[to].on == 1;
}

/* VO_LITTER: the tables that are not made, and the strings.  Loops that count their turns
   count just one byte for each: only an error or a yield can end them early, and
   collections cost more than they do */
static int vlittercode (VC *V, const VIns *i) {
  int n = 0, from = i->k < 0 ? 0 : i->k, to = i->k < 0 ? V->nblocks - 1 : i->block;
  VR r;
  Item *it;
#define EACH(r,op)	(r = V->chain[op]; r; r = VI(r)->prev)
#define INSIDE(r)	(VI(r)->block >= from && VI(r)->block <= to)
  for EACH(r, VO_OBJ) n += INSIDE(r) && vunmade(V, r, to);
  for EACH(r, VO_FNEW) n += INSIDE(r);
  for EACH(r, VO_NOP) n += VI(r)->k && INSIDE(r);
  for EACH(r, VO_FAST) n += VI(r)->ty == TY_STR && V->need[r] < 2 && INSIDE(r);
#undef EACH
#undef INSIDE
  if (n == 0) return 1;
  if ((it = item(V->R, JIT_ST_tr_litter)) == NULL) return 0;
  it->a = (uint32_t)n * (i->moved ? 1 : (uint32_t)sizeof(Table));
  it->x0 = vexitref(V, i->exit, EX_INTERP);
  if (it->x0.kind) V->R->exits[it->x0.v].due = 1;
  return 1;
}

/* the checks that compare: VO_IS and VO_GE */
static int viscode (VC *V, const VIns *i) {
  static const char *const names[3][3] = {  /* [][a constant: none, a, b] */
    {"t2_icmp_lt_%a_%b", "t2_icmp_lt_k_%b", "t2_icmp_lt_%a_k"},
    {"t2_icmp_neq_%a_%b", "t2_icmp_neq_k_%b", "t2_icmp_neq_%a_k"},
    {"t2_icmp_eq_%a_%b", "t2_icmp_eq_k_%b", "t2_icmp_eq_%a_k"}};
  int k = ISK(i->a) ? 1 : ISK(i->b) ? 2 : 0;
  Item *t = vtemplate(V, i, 0, names[i->op == VO_GE ? 0 : 1 + (i->k != 0)][k], 0);
  if (t == NULL) return 0;
  if (k) t->kc = pooli(V->R, KINT(k == 1 ? i->a : i->b));
  t->target = vcheckref(V, i);
  return 1;
}

#define USE(nm,h)	\
	do { if (!(t = vtemplate(V, i, d, nm, holes = (h)))) return 0; } while (0)

/* the code of 'r', which has no value: by its row in 'ljit_v_ops.h', unless there is a case
   for it here */
static int veffectcode (VC *V, VR r) {
  const VIns *i = VI(r);
  Item *t;
  int op = i->op, d = 0, holes;
  switch (op) {
#if defined(LUAJ_T2CHECK)
    case VO_VERIFY: return vverifycode(V, r);
#endif
    case VO_STAG: return vstagcode(V, i);
    case VO_BARR: return vbarrcode(V, i);
    case VO_ARG: return vargcode(V, i, i->k);
    case VO_ALL: return vallcode(V, i);
    case VO_GET: case VO_SET: return vanycode(V, i);
    case VO_COPY: return vcopycode(V, i);
    case VO_ROOM: return vroomcode(V, i);
    case VO_FROOM: return vroom(V, V->eras[V->blocks[i->block].era].depth, i->exit);
    case VO_LITTER: return vlittercode(V, i);
    case VO_IS: case VO_GE: return viscode(V, i);
    case VO_PUT: return vtoslot(V, i->a, i->k);
    case VO_T1: {
      const VBlock *B = &V->blocks[i->block];
      return vtier1code(V, i->k, B->term == VT_T1 ? B->succ[1] : -1, i->c, i->ty,
                     (const Proto *)V->example[r]);
    }
    case VO_NODUE: USE("tr_nodue", 0); t->x0 = vexitref(V, i->exit, EX_INTERP); return 1;
    case VO_LEADS: if (!(t = vleads(V, i))) return 0; t->x0 = vcheckref(V, i); return 1;
    case VO_KEY:
      USE("tm_vkey_%a", H_WHY);
      t->a = (uint32_t)i->k >> 8; t->bn[0].off = (uint32_t)i->k & 255;
      t->pc0 = (uint64_t)KINT(i->b);
      return 1;
    case VO_UPS: case VO_NUPS:
      USE(op == VO_UPS ? "tm_vups_%a" : "tm_vnups_%a", H_WHY);
      t->rb = SLOTS(op == VO_UPS ? i->k : V->frames[0].scan->p->maxstacksize);
      return 1;
    case VO_FIT: USE(i->b ? "tm_vfitf_%a_%b" : "tm_vfiti_%a", H_WHY); return 1;
    case VO_ATTAG:
      USE(i->k == TY_NIL ? "tm_vatnil_%a" : "tm_vattag%e_%a", H_KTAG | H_WHY);
      t->ra = SLOTS(V->top);
      return 1;
    case VO_GROW:
      USE("tm_grow_%B7_%a", H_K | H_TAG | H_WHY);
      t->bn[0].off &= 0x0f; t->x1 = vexitref(V, i->exit, EX_T1);
      return 1;
    case VO_PUTNUM:
      if (i->ty == TY_WAYS) { USE("tm_vputa_5", H_A5); t->ra = SLOTS(vmemof(V, i->c)); }
      else USE("tm_vputn_5_%d_%B_%a", H_C5);
      vnumat(t, i->k);
      return 1;
    default:
      if (vopinfo[op].st == NULL) return fail(V->R, "v:operation");
      USE(vopinfo[op].st, vopinfo[op].holes);
      return 1;
  }
}

/* the code of 'r', a value: the same */
static int vvaluecode (VC *V, VR r) {
  TR *R = V->R;
  const VIns *i = VI(r);
  Item *t;
  int op = i->op, mem = V->loc[r] < 0 && V->loc[r] != VNOLOC, a, b, k;
  int d = !mem ? V->loc[r] : VISFLT(r) ? 7 : ISCR;  /* where the result goes first */
  int holes;
  const char *name;
  if (op == VO_TMP && (i->k & 3)) op = (i->k & 3) == 1 ? VO_SLOTN : VO_SLOTV;
  name = vopinfo[op].st; holes = vopinfo[op].holes;
  switch (op) {
    case VO_ANY: return 1;  /* (these two are in spare slots) */
    case VO_SLOTA:
      USE("t2_movemem", 0); t->ra = SLOTS(V->top + (int)i->d); t->rb = SLOTS(i->k); return 1;
    case VO_SLOT: case VO_TMP:
      k = vslotin(V, i);
      if (!vslotcode(V, r, d, k)) return 0;
      if (i->ty == TY_NIL || (mem && vmemof(V, r) == k)) return 1;  /* (it stays there) */
      break;
    case VO_SLOTIS:
      USE("tm_vslotis_5", H_SLOT | H_WHY | H_OUT);
      t->bn[0].off = vtags[i->c];
      break;
    case VO_ANYEQ:
      k = VI(i->b)->ty == TY_INT;
      USE(k ? "tm_vanyeqi_5" : "tm_vanyeq_5", H_MEMA | H_OUT);
      if (!k) t->bn[0].off = ctb(((const TString *)V->example[i->b])->tt);
      t->pc0 = V->consts[VI(i->b)->k];
      break;
    case VO_FIX:  /* (it changes its operand) */
      if ((a = vfltreg(V, i->a, 7)) < 0 || (b = vintreg(V, i->b, ISCR)) < 0 ||
          !movereg(R, TY_FLT, k = (a == d) ? d : 7, a) ||
          !(t = item(R, stencilnamed("tm_vfix_%d_%d", k, b)))) return 0;
      t->x0 = vcheckref(V, i);
      if (!movereg(R, TY_FLT, d, k)) return 0;
      break;
    case VO_ADD: case VO_SUB: case VO_MUL: case VO_DIV: case VO_MOD: case VO_IDIV:
    case VO_BAND: case VO_BOR: case VO_BXOR: case VO_SHL: case VO_SHR: case VO_NEG:
    case VO_I2F: case VO_LAST:
      if (!(VISFLT(r) ? vfltop(V, i, d) : vintbinop(V, i, d))) return 0;
      break;
    case VO_LIB: case VO_LIBX: if (!vlibcode(V, r, d)) return 0; break;
    case VO_FAST: case VO_CHANGE: if (!vfastcode(V, r, d)) return 0; break;
    case VO_RAND: if (!vrandcode(V, i, d)) return 0; break;
    case VO_NEW: if (!vnewcode(V, r, d)) return 0; break;
    case VO_SOME: if (!vinreg(V, i->a, d)) return 0; break;
    case VO_FUN:
      if (!kitem(R, stencilnamed("t2_imov_%d_k", d), pooli(R, KINT(i->a)))) return 0;
      break;
    case VO_UPV: USE("tm_vupv_%r", 0); t->uvb = UPVOFF(i->k); break;
    case VO_BYTE:
      k = ISK(i->b);
      USE(k ? "tm_vbyte_5_%r_k" : "tm_vbyte_5_%r_%b7", H_K | H_A5);
      if (k) t->a = (uint32_t)(i->k + KINT(i->b));
      break;
    case VO_LOAD:
      if (i->ty == TY_BOOL) USE("tm_vgetb_5_%B7_%a", H_K | H_OUT);
      else USE(name, holes);
      break;
    case VO_ITEMT:
      if (i->d && VI(i->d)->next == r && VI(i->d)->exact && V->need[i->d] >= 2) {
        if (!movereg(R, TY_INT, d, ISCR)) return 0;  /* (that has just loaded it) */
        break;
      }
      USE("tm_vgett_5_%B7_%a", H_K | H_OUT);
      if (i->k >= VFIELD) t->a = (uint32_t)(i->k - VFIELD + (int)offsetof(TValue, tt_));
      break;
    case VO_ITEMN:
      if (i->exact) USE("tm_vnum_5_%r_%B7_%a", H_WHY);
      else USE("tm_vnumf_%r_%B7_%a", 0);
      vnumat(t, i->k);
      break;
    case VO_GETA:
      USE(VISFLT(r) ? "tm_vgetaf_%B7_%a" : "tm_vgetai_5_%B7_%a", H_WHY | H_OUT);
      t->a = (uint32_t)(i->k - 1);
      break;
    case VO_ATIS:
      USE("tm_vatis_5_%b7", H_A5 | H_KTAG | H_WHY | H_OUT);
      t->ra = SLOTS(V->top); t->pc0 = ADDR(V->example[VI(i->a)->b]);
      break;
    case VO_FIND: if (!vfindcode(V, i)) return 0; holes = H_OUT; break;
    case VO_NEXT:
      USE(i->ty == TY_POS ? "tm_vnexth_5_%a7" : "tm_vnexta_5_%a7", H_B5 | H_WHY | H_OUT);
      break;
    case VO_NEXTK:
      USE("tm_vnextk_5_%a7", H_T1 | H_OUT);
      t->ra = SLOTS(vmemof(V, i->b)); t->rb = SLOTS(V->top + (int)i->k);
      break;
    default:
      if (name == NULL) return fail(R, "v:operation");
      USE(name, holes);
      break;
  }
  if ((holes & H_OUT) && !movereg(R, i->ty, d, VISFLT(r) ? 7 : ISCR)) return 0;
  return !mem || vput(V, r, d);
}
#undef USE

/* a value that depends on the way to a block, and where it is before that: a register,
   32 + a float one, 64 + a slot, or -1: a constant */
typedef struct VMove { VR v, src; int to, from; } VMove;

#define PLACE(r)  \
	(ISK(r) ? -1 : !VHASREG(r) ? 64 + vmemof(V, r) : V->loc[r] + (VISFLT(r) ? 32 : 0))
#define PLACETY(p)	((p) >= 32 ? TY_FLT : TY_INT)

/* the move 'm' to a block of 'era' */
static int vmovecode (VC *V, const VMove *m, int era) {
  TR *R = V->R;
  int from = m->from, f = VISFLT(m->v), reg = m->to & 31;
  if (m->to < 64) {
    if (from >= 0 && from < 64) return movereg(R, PLACETY(from), reg, from & 31);
    return (f ? vfltreg(V, m->src, reg) : vintreg(V, m->src, reg)) >= 0;
  }
  if (from >= 64) {
    Item *t = item(R, f ? JIT_ST_t2_movemem_f : JIT_ST_t2_movemem_i);
    if (t == NULL) return 0;
    t->ra = SLOTS(m->to - 64); t->rb = SLOTS(from - 64);
    return 1;
  }
  if (from < 0) {  /* (no circle is open yet, as each is closed before the next) */
    from = f ? 32 + 7 : ISCR;
    if ((f ? vfltreg(V, m->src, 7) : vintreg(V, m->src, ISCR)) < 0) return 0;
  }
  return vputslot(V, PLACETY(from), from & 31, m->to - 64, era);
}

/* only circles are left: what one of the 'n' moves would overwrite goes to a scratch
   register.  Returns that move (one to a register before one to a slot), or -1 */
static int vopencircle (VC *V, VMove *m, int n) {
  TR *R = V->R;
  int k = n - 1, j, d, f;
  while (k > 0 && m[k].to >= 64) k--;
  d = m[k].to;
  for (j = 0; m[j].from != d; j++) ;
  f = VISFLT(m[j].src);
  if (d >= 64) {
    if (slotitem(R, f ? JIT_ST_t2_lmf_7 : JIT_ST_t2_lmi_5, d - 64) < 0) return -1;
  }
  else if (!movereg(R, PLACETY(d), f ? 7 : ISCR, d & 31)) return -1;
  for (j = 0; j < n; j++)
    if (m[j].from == d) m[j].from = f ? 32 + 7 : ISCR;
  return k;
}

/* the values of block 'to' that depend on the way: all at once, from 'b' */
static int vmoves (VC *V, int b, int to) {
  VMove m[2 * VNAMES];
  int n = 0, k, j, way = V->blocks[to].pred[0] != b;
  VR r;
  for (r = V->blocks[to].phi; r; r = VI(r)->next) {
    VR s = way ? VI(r)->b : VI(r)->a;
    if (V->need[r] < 2 || s == 0 || PLACE(s) == PLACE(r)) continue;
    if (n == 2 * VNAMES) return fail(V->R, "v:moves");
    m[n].v = r; m[n].src = s; m[n].to = PLACE(r); m[n++].from = PLACE(s);
  }
  while (n > 0) {
    for (k = 0; k < n; k++) {  /* one whose place no other needs */
      for (j = 0; j < n; j++)
        if (j != k && m[j].from == m[k].to) break;
      if (j == n) break;
    }
    if (k == n && (k = vopencircle(V, m, n)) < 0) return 0;
    if (!vmovecode(V, &m[k], V->blocks[to].era)) return 0;
    m[k] = m[--n];
  }
  return 1;
}

/* may the moves to the next turn, from 'b', come before the test for the end? */
static int vearly (VC *V, int b, int to) {
  int p = V->bpos[b];
  VR r, u;
  for (r = V->blocks[to].phi; r; r = VI(r)->next) {
    if (V->need[r] < 2 || VI(r)->b == 0 || V->loc[VI(r)->b] == V->loc[r]) continue;
    for (u = 1; u < V->nir; u++)
      if (V->loc[u] == V->loc[r] && VISFLT(u) == VISFLT(r) && V->pos[u] < p &&
          V->end[u] > p) return 0;
  }
  return 1;
}

/* the comparison 'i' at the end of 'B' */
static int vcmpcode (VC *V, const VBlock *B, const VIns *i) {
  static const char *const names[] = {"nlt", "nle", "neq", "lt", "le", "eq"};
  TR *R = V->R;
  const char *c = names[i->k + 3 * B->likely];
  int a, b, it;
  if (VISFLT(i->a)) {
    if ((a = vfltreg(V, i->a, 7)) < 0 || !movereg(R, TY_FLT, 7, a)) return 0;
    if (ISK(i->b)) it = kitem(R, stencilnamed("t2_fcmp_%s_7_k", c), poolf(R, knum(V, i->b)));
    else if (VHASREG(i->b)) it = newitem(R, stencilnamed("t2_fcmp_%s_7_%d", c, V->loc[i->b])) >= 0;
    else it = slotitem(R, stencilnamed("t2_fcmp_%s_7_m", c), vmemof(V, i->b)) >= 0;
  }
  else if (ISK(i->a)) {
    if ((b = vintreg(V, i->b, ISCR)) < 0) return 0;
    it = kitem(R, stencilnamed("t2_icmp_%s_k_%d", c, b), pooli(R, KINT(i->a)));
  }
  else {
    if ((a = vintreg(V, i->a, ISCR)) < 0) return 0;
    if (ISK(i->b)) it = kitem(R, stencilnamed("t2_icmp_%s_%d_k", c, a), pooli(R, KINT(i->b)));
    else {
      vlintscratch(V, i->b, 7);
      if ((b = vintreg(V, i->b, 7)) < 0) return 0;
      it = newitem(R, stencilnamed("t2_icmp_%s_%d_%d", c, a, b)) >= 0;
    }
  }
  if (!it) return 0;
  R->items[R->nitems - 1].target = ref(K_STUB, B->succ[!B->likely]);
  return 1;
}

/* add 'k' to 'v' where it lives */
static int vstep (VC *V, VR v, int k) {
  TR *R = V->R;
  int d = V->loc[v], it = VHASREG(v) ? newitem(R, stencilnamed("t2_iop_add_%d_%d_k", d, d)) :
                          slotitem(R, JIT_ST_t2_iincm, vmemof(V, v));
  if (it < 0) return 0;
  R->items[it].a = (uint32_t)k;
  return 1;
}

/* the check that block 'B' ends with, together with the load of the boolean that it
   is about and the comparison of that; that load, if the check is elsewhere; or 0 */
static VR vtested (VC *V, const VBlock *B) {
  const VIns *c = VI(B->last), *i, *j;
  VR r, tag = 0, load = 0;
  if (B->term != VT_CMP || c->k != VC_EQ || !ISK(c->b) || VI(c->a)->op != VO_LOAD ||
      VI(c->a)->ty != TY_BOOL || V->end[c->a] > V->pos[B->last]) return 0;
  for (r = B->first; r != B->last; r = VI(r)->next)
    if (V->need[r] >= 2 && VI(r)->op != VO_NOP) { tag = load; load = r; }
  i = VI(load); j = VI(tag);
  if (load != c->a) return 0;
  return tag && j->op == VO_TAG && j->a == i->a && j->b == i->b && j->k == i->k ? tag : load;
}

/* 'i' is what 'vtested' gave for 'B': the load, the check and the comparison in one */
static int vtestedcode (VC *V, const VBlock *B, const VIns *i) {
  static const char *const names[2][2] = {
    {"tm_vtstc_n_%B7_%a", "tm_vtstc_y_%B7_%a"}, {"tm_vtstb_n_%B7_%a", "tm_vtstb_y_%B7_%a"}};
  int is = KINT(VI(B->last)->b) == B->likely, tag = i->op == VO_TAG;
  Item *t = vtemplate(V, i, 0, names[tag][is], tag ? H_K | H_WHY : H_K);
  if (t == NULL) return 0;
  t->target = ref(K_STUB, B->succ[!B->likely]);
  return 1;
}

/* block 'b' ends a counted loop: the next turn, if there is one */
static int vloopcode (VC *V, int b) {
  TR *R = V->R;
  const VBlock *B = &V->blocks[b];
  const VIns *i = VI(B->last);
  int to = B->succ[0], early = vearly(V, b, to), it, poll = newitem(R, JIT_ST_t2_poll);
  int l = V->blocks[to].loop, regs = VHASREG(i->a) && (i->b == 0 || VHASREG(i->b));
  Ref out = vexitref(V, B->snap, EX_INTERP);
  if (poll < 0 || (early && !vmoves(V, b, to))) return 0;
  if (regs && poll == R->nitems - 1 && !V->loops[l].slow) {
    R->nitems = poll; poll = -1;  /* the count looks for hooks, once in many turns */
  }
  else if (!exititem(R, poll, out)) return 0;
  if (regs) {
    const char *p = poll < 0 ? "p" : "";
    it = newitem(R, i->b ? stencilnamed("tm_vloop%s_%d_%d", p, V->loc[i->a], V->loc[i->b])
                         : stencilnamed("tm_vcount%s_%d", p, V->loc[i->a]));
    if (it < 0 || (poll < 0 && !exititem(R, it, out))) return 0;
    R->items[it].a = (uint32_t)i->k;
  }
  else {
    if (i->b && !vstep(V, i->b, i->k)) return 0;
    it = VHASREG(i->a) ? newitem(R, stencilnamed("tm_vcount_%d", V->loc[i->a]))
                       : slotitem(R, JIT_ST_tm_vcount_m, vmemof(V, i->a));
    if (it < 0) return 0;
  }
  R->items[it].target = ref(K_STUB, early ? to : V->nblocks + l);  /* (or by 'vloopmoves') */
  return 1;
}

/* the jump back from block 'b', the end of any other loop */
static int vbackcode (VC *V, int b) {
  TR *R = V->R;
  const VBlock *B = &V->blocks[b];
  int to = B->succ[0], it = newitem(R, JIT_ST_t2_poll);
  if (it < 0 || !vmoves(V, b, to)) return 0;
  if (it == R->nitems - 1) {  /* (the jump back is part of it) */
    R->items[it].st = JIT_ST_t2_pollj; R->items[it].target = ref(K_STUB, to);
    return jump(R, vexitref(V, B->snap, EX_INTERP));
  }
  R->items[it].x0 = vexitref(V, B->snap, EX_INTERP);
  return jump(R, ref(K_STUB, to));
}

/* block 'b'; '*next': the one that comes after it */
static int vblockcode (VC *V, int b, int *next) {
  TR *R = V->R;
  const VBlock *B = &V->blocks[b];
  const VEra *E = &V->eras[B->era];
  int to = B->succ[0];
  VR r, tested = vtested(V, B);
  *next = -1;
  R->stubs[b] = R->nitems;
  if (E->block == b && ((E->call && !vroom(V, 0, E->snap)) ||
                        !vbare(V, B->era))) return 0;
  for (r = B->first; r && r != tested; r = VI(r)->next) {
    int op = VI(r)->op;
    VCODEOF(V, r);
    if (V->need[r] < 2 || op >= VO_CMP || op == VO_NOP) continue;
    if (op == VO_ALL || op == VO_RUN || op == VO_RUNM) R->ver->looksahead = 1;
    if (!(vopinfo[op].what & V_VAL ? vvaluecode : veffectcode)(V, r)) return 0;
  }
  VCODEOF(V, 0);
  switch (B->term) {
    case VT_EXIT: {
      const VSnap *s = &V->snaps[B->snap];
      TRCheck way = {siteof(V->frames[s->frame].code + s->pc, AT_WAY), -1, FAILED_OTHER, 0};
      return jump(R, B->kind != EX_GUARD ? vexitref(V, B->snap, B->kind)
                                         : vfailref(V, B->snap, way));
    }
    case VT_T1: *next = to; return 1;
    case VT_LAST: return 1;
    case VT_CMP:
      *next = B->succ[B->likely];
      return tested ? vtestedcode(V, B, VI(tested)) : vcmpcode(V, B, VI(B->last));
    case VT_LOOP: *next = B->succ[1]; return vloopcode(V, b);
    default:
      if (to <= b) return vbackcode(V, b);
      if (!vmoves(V, b, to)) return 0;
      if (R->stubs[to] >= 0) return jump(R, ref(K_STUB, to));
      *next = to;
      return 1;
  }
}

/* the moves to the next turn of the loops where they could not come before the test for
   the end ('vloopcode') */
static int vloopmoves (VC *V) {
  TR *R = V->R;
  int k;
  for (k = 1; k <= V->nloops; k++) {
    const VLoop *L = &V->loops[k];
    const VIns *i;
    int back = 0;
    VR r;
    R->stubs[V->nblocks + k] = R->nitems;
    if (L->a < 0 || !L->last || vearly(V, L->last, L->first)) continue;
    i = VI(V->blocks[L->last].last);  /* (it has stepped the index) */
    for (r = V->blocks[L->first].phi; r; r = VI(r)->next)
      if (i->b && V->need[r] >= 2 && VI(r)->b == i->b) back = i->k;
    if ((back && !vstep(V, i->b, -back)) || !vmoves(V, L->last, L->first) ||
        (back && !vstep(V, i->b, back)) || !jump(R, ref(K_STUB, L->first))) return 0;
  }
  return 1;
}

/* what jumps to a jump goes where that leads */
static void vjumps (TR *R) {
  int k;
  for (k = 0; k < R->nstubs; k++) {
    int *s = &R->stubs[k], turns = 0;
    while (*s >= 0 && *s < R->nitems && R->items[*s].st == JIT_ST_t2_jmp &&
           R->items[*s].target.kind == K_STUB && turns++ < 20)
      *s = R->stubs[R->items[*s].target.v];
  }
  for (k = 0; k < R->nitems; k++) {
    Ref *t = &R->items[k].target;
    if (t->kind == K_STUB && R->items[R->stubs[t->v]].st == JIT_ST_t2_jmp)
      *t = R->items[R->stubs[t->v]].target;
  }
}

/* all blocks, then the exits that they use */
int vcode (VC *V) {
  TR *R = V->R;
  int b, k, next = 0, all = V->nblocks + V->nloops + 1;
  R->role = R->pop = 0; R->pc = R->head;
  VCODEOF(V, 0);
  if ((R->stubs = (int *)tmemraw(R, (size_t)all * sizeof(int))) == NULL) return 0;
  R->nstubs = all;
  for (k = 0; k < all; k++) R->stubs[k] = -1;
  if ((b = newitem(R, JIT_ST_t2_count)) < 0) return 0;
  R->items[b].pc1 = ADDR(&R->ref->nentry);
  if (!vroom(V, 0, 1)) return 0;
  for (k = 0; k < V->nblocks; ) {  /* the likely way first */
    if (next < 0 || R->stubs[next] >= 0) {
      if (R->stubs[k] >= 0 || (V->blocks[k].np == 0 && k > 0)) { k++; continue; }
      next = k; R->role = 1;
    }
    b = next;
    if (!vblockcode(V, b, &next)) return 0;
    if (next >= 0 && R->stubs[next] >= 0 && !jump(R, ref(K_STUB, next))) return 0;
  }
  if (!vloopmoves(V)) return 0;
  vjumps(R);
  R->role = 2;
  for (k = 0; k < R->nexits; k++) {
    Exit x = R->exits[k];
    if (!vexitcode(V, &x)) return 0;
    R->exits[k].item = x.item;
  }
  return R->why == NULL;
}
