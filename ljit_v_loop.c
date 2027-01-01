/*
** $Id: ljit_v_loop.c $
** The region compiler (ljit_v.h): loops, and where ways meet
** See Copyright Notice in lua.h
*/


/* two ways meet: the state after it, in 'x' */
static int vmeet (VC *V, VState *x, VState *y, int pc) {
  int a = x->block, b = y->block, j, s;
  VState q;
  VHeld h;
  VR mk = 0;
  if (VERA(x) != VERA(y)) { q = *y; vstoreall(V, x, pc, 0); vstoreall(V, &q, pc, 0); }
  else if (V->nobjs && !vobmeet(V, x, y, pc)) return 0;
  q = *x;
  vheld(V, x, pc, &h);
  while (a != b)
    if (V->blocks[a].depth >= V->blocks[b].depth) a = V->blocks[a].idom; else b = V->blocks[b].idom;
  if ((j = newblock(V, a, V->blocks[x->block].loop)) == 0) return 0;
  vfall(V, x->block, j); vfall(V, y->block, j);
  if (VERA(x) != VERA(y)) return vnewera(V, j, pc, 0, 0);
  for (s = 0; s < V->nobnames; s = VNEXT(s)) {
    VR u = q.s[s].raw, v = y->s[s].raw;
    if (u == v) continue;
    if (!h.on[s]) { x->s[s] = NAMED(VDEAD); continue; }
    if (s < VFLD) {
      x->s[s] = NAMED(vunsettle(V, u, v, V->blocks[j].loop));
      if (x->s[s].raw != 0) continue;
    }
    u = vread(V, &q, s); v = vread(V, y, s);
    VDECIDED(u); VDECIDED(v);
    if (u != v) {
      int ty = vjoin(vrange(V, u), vrange(V, v));
      if (ty == TY_WAYS || (ty > TY_OPT && s >= VFLD)) u = vputany(V, u, v, &q, y, j);
      else {
        VR tu, tv, has = VI(u)->ty == TY_NIL ? v : u;
        u = vpartof(V, u, ty, &q, pc, &tu); v = vpartof(V, v, ty, y, pc, &tv);
        u = vphiof(V, ty, u, tu, v, tv, V->example[VI(has)->ty == TY_OPT ? VI(has)->a : has], j);
      }
      if (V->R->why) return 0;
    }
    x->s[s] = NAMED(u);
  }
  x->block = (VR)j; x->snap = 0;
  V->st.block = (VR)j;
  for (s = 0; s < 64; s++) if (x->v[s] != y->v[s]) {
    if (mk == 0) mk = vmarker(V);
    x->v[s] = mk;
  }
  return V->R->why == NULL;
}

/* do they have different types where 'pc' needs them? */
static int vclash (VC *V, VState *x, VState *y, int pc) {
  VHeld h;
  int s;
  if (VERA(x) != VERA(y)) return 0;  /* (they meet in memory) */
  vheld(V, x, pc, &h);
  for (s = 0; s < V->top; s++)
    if (h.on[s] && x->s[s].raw != y->s[s].raw) {
      int t = VI(vread(V, x, s))->ty, u = VI(vread(V, y, s))->ty;
      if ((t == TY_OBJ ? TY_TAB : t) != (u == TY_OBJ ? TY_TAB : u) &&
          !VPAIR(vread(V, x, s))) return 1;
    }
  return 0;
}

/* is an object in 'y', new in this turn of the loop, a table in 'x', as only that way has given
   it away?  (Not by a loop that ends here: 'y' had no turn, and that is the rare way.)  Then the
   region is left there.  Only in short loops, as the rest of that turn is slow, and at no place
   once one was not rare */
static int vescaped (VC *V, const VState *x, VState *y, int pc) {
  VHeld h;
  int s;
  for (s = 0; s < V->R->ver->nfact; s++) if (V->R->ver->fact[s].at.part == AT_WAY) return 0;
  if (VLOOP == 0 || V->loops[VLOOP].end - V->loops[VLOOP].head > 64 || VERA(x) != VERA(y) ||
      (pc > 0 && GET_OPCODE(VF->code[pc - 1]) == OP_FORLOOP)) return 0;
  for (s = 0; s < V->nobnames; s++) {
    VR r = y->s[s].raw;
    if (x->s[s].raw == 0 || !VOBNAME(r) || OB(r)->real != x->s[s].raw) continue;
    while (OB(r)->from) r = OB(r)->from;
    if (V->blocks[VI(r)->block].loop != VLOOP) continue;
    vheld(V, y, pc, &h);
    if (h.on[s]) return 1;
  }
  return 0;
}

/* the current way goes on at 'pc' of 'frame', when 'vbuild' arrives there; or NULL */
VPend *vpend (VC *V, int frame, int pc, int cold) {
  VPend *p = &V->pend[V->npend];
  if (V->npend >= VMAXPEND) { vfull(V, "v:ways"); return NULL; }
  V->npend++; V->ways |= VBIT(pc & 63);
  p->frame = frame; p->pc = pc; p->cold = cold; p->st = V->st;
  V->st.dead = 1;
  return p;
}

/* The last way that still leads to 'pc' of the current frame, or NULL */
static VPend *vway (const VC *V, int pc) {
  int i = V->npend;
  if (!(V->ways >> (pc & 63) & 1)) return NULL;  /* (most have none) */
  while (--i >= 0 && (V->pend[i].pc != pc || V->pend[i].frame != V->frame)) ;
  return i >= 0 ? &V->pend[i] : NULL;
}

/* is loop 'l' left on a way to 'pc' of the frame? */
static int vleaves (const VC *V, int l, int pc) {
  const VLoop *L = &V->loops[l];
  return L->frame > V->frame || (L->frame == V->frame && L->end < pc);
}

/* the current way goes on at 'pc', in a block of the innermost loop there: another one if it
   left a loop, or if 'other' */
static int vwayon (VC *V, int pc, int other) {
  int b = V->st.block, l = VLOOP;
  while (l && vleaves(V, l, pc)) l = V->loops[l].outer;
  if (l == VLOOP && !other) return 1;
  if ((V->st.block = (VR)newblock(V, b, l)) == 0) return 0;
  vfall(V, b, V->st.block);
  return 1;
}

/* All ways to 'pc'.  Those with other open values, or another function to call ('vchoose'),
   wait: 'vbuild' comes back for them when the instruction is done for this one */
static int varrive (VC *V, int pc) {
  int i, pass, at = VAT(VF->scan, pc);
  VPend *last = vway(V, pc);
  if (!V->st.dead && !vwayon(V, pc, 0)) return 0;
  if (last == NULL) return 1;
  if (last->st.alt) last->cold = -1;
  for (pass = -1; pass < 2; pass++)  /* (first the usual ones) */
    for (i = 0; i < V->npend; i++) {
      VPend *p = &V->pend[i];
      if (p->pc != pc || p->frame != V->frame || p->cold > pass) continue;
      if (!V->st.dead && (V->st.alt != p->st.alt || (V->st.open != p->st.open &&
          V->st.open != VOPENMEM && p->st.open != VOPENMEM))) continue;
      p->pc = -1;
      if (V->st.dead) {
        V->st = p->st;
        if (!vwayon(V, pc, V->st.block != V->nblocks - 1)) return 0;
      }
      else if (V->st.open != p->st.open || (p->cold && vclash(V, &V->st, &p->st, at) &&
               !vfactat(V, siteof(VF->code + at, AT_WAY)))) {
        VState st = V->st;
        V->st = p->st;  /* (open values, in slots or not: there is no place for both) */
        vexit(V, at, st.open != p->st.open ? EX_T1 : EX_GUARD); V->st = st;
      }
      else if (vescaped(V, &V->st, &p->st, at) || vescaped(V, &p->st, &V->st, at)) {
        VState st = V->st;
        if (vescaped(V, &st, &p->st, at)) {
          vexit(V, at, EX_GUARD); V->st = p->st;
          if (!vwayon(V, pc, 1)) return 0;
        }
        else { V->st = p->st; vexit(V, at, EX_GUARD); V->st = st; }
      }
      else if (!vmeet(V, &V->st, &p->st, at)) return 0;
    }
  while (V->npend > 0 && V->pend[V->npend - 1].pc < 0) V->npend--;
  if (V->npend == 0) V->ways = 0;
  return V->R->why == NULL;
}

/* a mark: the state and the sizes, for 'vcut' */
static void vremember (VC *V, VLoop *L) {
  L->in = V->st; L->pre = V->st.block; L->outer = VLOOP; L->was = V->mark = V->size;
  L->heads = V->heads;
  V->marks++;
  VCHECKSUM(L->sum = V->marks % 16 == 0 ? vlintsum(V) : 0);  /* (it takes long) */
}

/* the step of the counted loop from 'head' on, in slot 'a': as the constant of the
   source, if it is one */
static VR vconststep (VC *V, int head, int a) {
  VR st = RD(a);
  Instruction i = VF->code[head - 2];  /* (before OP_FORPREP) */
  if (!ISK(st) && GET_OPCODE(i) == OP_LOADI && GETARG_A(i) == a + 1 &&
      GET_OPCODE(VF->code[head - 3]) != OP_JMP &&  /* (else: 'down and -1 or 1') */
      VI(st)->ty == TY_INT) {
    VR k = vconstint(V, GETARG_sBx(i));
    PURE(VO_IS, TY_INT, st, k, 0);
    st = k;
  }
  return st;
}

/* to write where a loop is */
VLoopAt *vloopat (VC *V, VSeen *seen) {
  vkeep(V, &seen->at, sizeof(seen->at));
  return &seen->at;
}

/* a loop over 'ipairs' has 'count' items of type 'ty' from now on */
static void vitems (VC *V, VSeen *seen, VR count, int ty) {
  VLoopAt *at = vloopat(V, seen);
  at->count = count; at->ver = V->st.v[VK_TAGS]; at->tver = V->st.v[VK_TAG(ty)];
}

/* the nodes of the table that a loop goes through are at 'nodes' now (0: it has items) */
static void vnodesat (VC *V, VSeen *seen, VR nodes) {
  VLoopAt *at = vloopat(V, seen);
  at->world = V->st.v[VK_KEYS]; at->nodes = nodes;
}

/* a slot of an 'ipairs' loop, which holds a 'ty': what the check of an instruction there has
   taught ('vnotany') is not about it */
static VR vlistslot (VC *V, int a, int ty) {
  VR r = RDANY(a);
  return VI(r)->ty == TY_WAYS ? vtyped(V, r, ty) : RD(a);
}
#define vlisttab(V,a)	vlistslot(V, (a) + 1, TY_TAB)
#define vlistindex(V,a)	vlistslot(V, (a) + 3, TY_INT)

/* the variables of a loop over 'ipairs': 'i' and that item (maybe not asked for),
   which the loop 'row' gets next */
static void vlistvars (VC *V, int row, int a, VR i) {
  const VSeen *seen = &VF->seen[row];
  int head = VF->scan->rows[row].head;
  int pc = head + GETARG_Bx(VF->code[head - 1]);  /* its TFORCALL, by the TFORPREP */
  int ty = seen->at.run, at = V->pc;
  int check = V->st.v[VK_TAG(ty)] != seen->at.tver;
  VR t, b, snap = V->st.snap;
  VPlace P;
  lua_Integer k;
  TValue o;
  if (check || snap == 0) {
    WR(a + 3, vaddk(V, i, -1));  /* (an exit asks for the item again) */
    WR(a + 4, VDEAD);
    V->pc = pc; V->st.snap = 0;
  }
  t = vlisttab(V, a); b = vbase(V, i, &k);
  if (vseen(V, t, 1, &o) != ty) { V->R->why = "v:item type"; return; }
  P = vitemat(ARRAYOF(t), b, k, &o);
  P.guard = vhere(V, V->st.block);  /* (item 1, a constant, is there only in this turn) */
  if (check) {
    vsnapnow(V);
    vitemchk(V, t, &P, &ty);
    if (ty != seen->at.run) V->R->why = "v:item type";
  }
  V->pc = at;
  V->st.snap = check ? 0 : snap;  /* (that is over: what then leaves the loop must come
                                     further) */
  WR(a + 3, i);
  WR(a + 4, GETARG_C(VF->code[pc]) == 1 ? VDEAD :  /* (one variable) */
                             vreadat(V, &P, ty));
}

/* how many items of 't' from 'i' + 1 on have type 'ty', up to where 'ipairs' ends */
static VR vrun (VC *V, VR t, VR i, int ty) {
  return TAGGED(vclassed(V, t) ? VO_RUNM : VO_RUN, TY_INT, t, i, ty);
}

/* such a loop, of the TFORCALL at 'pc', has ended with item 'i': the other slots stay
   as they are.  Where tags changed in it, that was not seen before it.  After a multiple of
   LUAJ_RUN there may be more: tier 1 takes the next one, and the loop is entered again */
static void vlistend (VC *V, int pc, int a, VR i, const VSeen *seen) {
  if (i) {
    VWays w;
    vbranch(V, VC_EQ, vintarith(V, VO_BAND, i, vconstint(V, LUAJ_RUN - 1)), vconstint(V, 0), &w);
    if (vtakeway(V, &w, 1)) {
      WR(a + 3, i); WR(a + 4, VDEAD);
      vexit(V, pc, EX_T1);
    }
    if (!vtakeway(V, &w, 0)) return;
  }
  if (i && V->st.v[VK_TAGS] != seen->at.ver) {
    WR(a + 3, i); WR(a + 4, VDEAD);
    V->st.snap = vsnap(V, pc, &V->st);
    PURE(VO_IS, TY_INT, vrun(V, vlisttab(V, a), i, seen->at.run), vconstint(V, 0), 0);
  }
  WR(a + 3, vconstbits(V, TY_NIL, 0)); WR(a + 4, vconstbits(V, TY_NIL, 0));
}

/* what the loop 'L' with a counter, in register 'a', starts with */
static int vlimits (VC *V, VLoop *L, int a, int run) {
  VR st;
  if (run) {
    VSeen *seen = &VF->seen[L->row];
    L->run = vloopat(V, seen)->run = (unsigned char)run; L->tab = vlisttab(V, a); L->step = 1;
    L->count = seen->at.count; L->init = vlistindex(V, a);
    return 1;
  }
  st = vconststep(V, L->head, a + 1);
  if (V->R->why) return 0;
  L->count = RD(a); L->init = RD(a + 2);
  if (VI(L->count)->ty != TY_INT || VI(L->init)->ty != TY_INT || VI(st)->ty != TY_INT)
    return fail(V->R, "v:float loop");
  L->step = ISK(st) && KINT(st) == (short)KINT(st) ? (int)KINT(st) : 0;
  WRSLOT(L->a + 1, st);
  /* (the integer that it is, not a value of any type: the index with a variable step gets its
     next one after the exit at the end of the turn, in the same place) */
  if (L->step == 0) WRSLOT(L->a + 2, L->init);
  return 1;
}

/* the counter and the index of 'L' in each turn */
static void vcounters (VC *V, VLoop *L, int a) {
  L->counter = append(V, VO_PHI, TY_INT, L->count, 0, 0, 0, L->first);
  if (!L->run && L->step == 0) RD(a + 2);  /* (a phi as the others are) */
  else L->index = append(V, VO_PHI, TY_INT, L->init, 0, 0, 0, L->first);
  if (L->run) {
    L->phiof[L->a + 3] = L->index; WRSLOT(L->a + 3, L->index);
    vlistvars(V, L->row, a, L->index);
  }
  else { L->phiof[L->a] = L->counter; if (L->index) L->phiof[L->a + 2] = L->index; }
}

static int vback (VC *V, int pc, int row, int a, int run);

/* both ways of the test whether a 'for' loop that counts in floats goes on with 'x', or has a
   first turn */
static void vfltgoes (VC *V, VR x, VR lim, VR step, int first, VWays *w) {
  if (ISK(step) && knum(V, step) < 0) VSWAP(x, lim);
  else if (!ISK(step)) {  /* up to its limit, or both times -1: down from -x to -lim */
    VR one = vconstflt(V, 1), sign = PURE(VO_MUL, TY_FLT, step, vconstflt(V, HUGE_VAL), 0);
    sign = first ? PURE(VO_LIB, TY_FLT, one, sign, VL_FMIN)  /* (1 if the step is a NaN) */
                 : PURE(VO_LIB, TY_FLT, sign, one, VL_FMIN);  /* (-1 if it is 0 by now) */
    sign = PURE(VO_LIB, TY_FLT, vconstflt(V, -1), sign, VL_FMAX);
    x = PURE(VO_MUL, TY_FLT, x, sign, 0); lim = PURE(VO_MUL, TY_FLT, lim, sign, 0);
  }
  vbranch(V, VC_LE, x, lim, w);
}

/* the start of such a loop at 'pc': the way without a turn */
static int vfltprep (VC *V, int pc) {
  int a = GETARG_A(VF->code[pc]);
  VR x = RD(a), lim = RD(a + 1), step = RD(a + 2);
  VWays w;
  if (!vnumbers(V, x, lim) || !ISNUM(step)) return fail(V->R, "v:for");
  x = vtoflt(V, x); lim = vtoflt(V, lim); step = vtoflt(V, step);
  if (V->R->why || (ISK(step) && knum(V, step) == 0)) return fail(V->R, "v:step");
  vsnapnow(V);
  if (!ISK(step)) {
    vbranch(V, VC_EQ, step, vconstflt(V, 0), &w);
    if (vtakeway(V, &w, 1)) vexit(V, pc, EX_T1);  /* (an error) */
    if (!vtakeway(V, &w, 0)) return 0;
  }
  vfltgoes(V, x, lim, step, 1, &w);
  if (vtakeway(V, &w, 0)) {
    WR(a, VDEAD); WR(a + 1, VDEAD); WR(a + 2, VDEAD);
    vgoto(V, luaJ_target(VF->code, pc), 1);
  }
  if (!vtakeway(V, &w, 1)) return V->R->why == NULL;
  WR(a, lim); WR(a + 1, step); WR(a + 2, x);
  return V->R->why == NULL;
}

/* its end of a turn: it goes on as a loop without a counter */
static int vfltturn (VC *V, int pc, int row) {
  int a = GETARG_A(VF->code[pc]);
  VR lim = RD(a), step = RD(a + 1), x = RD(a + 2);
  VWays w;
  if (V->R->why) return -1;
  if (VI(lim)->ty != TY_FLT || VI(x)->ty != TY_FLT) { V->R->why = "v:float loop"; return -1; }
  x = varith(V, VO_ADD, x, step);
  vfltgoes(V, x, lim, step, 0, &w);
  if (vtakeway(V, &w, 0)) {
    WR(a, VDEAD); WR(a + 1, VDEAD); WR(a + 2, VDEAD);
    vgoto(V, pc + 1, 0);
  }
  if (!vtakeway(V, &w, 1)) return V->R->why ? -1 : pc + 1;
  WR(a + 2, x);
  return vback(V, pc, row, -1, 0);
}

/* the loop 'row' begins with the current state; 'a': its slots, if it
   is a counted one, or one over 'ipairs' whose items have the type 'run'.  The
   exit of what is put before it is in the block */
static int vopen (VC *V, int row, int a, int run) {
  TR *R = V->R;
  VLoop *L;
  const VRow *S = &VF->scan->rows[row];
  int s, l, pre = V->st.block, off = VF->off, head = S->head;
  int k = S->isfor ? GETARG_A(VF->code[head - 1]) : -1;  /* (its OP_FORPREP or OP_TFORPREP) */
  VSet set = S->set, up = S->up;
  VHeld h;
  unsigned char w[VNAMES];
  VR mk;
  /* (in a copy of the region's function that is inlined there is no VO_T1 in a loop, though
     they share 'S'; and no era may end in a loop around it that has values in registers) */
  int mem = (V->frame == 0 && S->kill == ~(uint64_t)0);
  if (V->nloops >= LUAJ_MAXLOOPS - 1) return vfull(V, "v:loops");
  if (mem && run) vlistvars(V, row, a, vlistindex(V, a));
  if (mem) { a = -1; run = 0; }
  if (V->blocks[pre].snap == 0) {
    if (V->st.snap == 0) V->st.snap = vsnap(V, head, &V->st);
    vblock(V, pre)->snap = V->st.snap;
  }
  else if (V->st.snap == 0) V->st.snap = V->blocks[pre].snap;  /* (a new item is no value yet) */
  if (run) { VR t = vlisttab(V, a); if (VISOBJ(t)) vreal(V, t); vlistindex(V, a); }
  else if (a >= 0) { RD(a); RD(a + 1); RD(a + 2); }
  if (!mem && k >= 0 && GET_OPCODE(VF->code[head - 1]) == OP_FORPREP &&
      VI(RD(k + 1))->ty == TY_FLT) {
    a = -1;  /* ('vfltturn'; its limit and step stay) */
    set &= ~(VSBIT(k) | VSBIT(k + 1));
    if (off + k + 1 < VSETBITS) up &= ~(VSBIT(off + k) | VSBIT(off + k + 1));
  }
  l = V->nloops + 1; L = &V->loops[l];
  L->mem = mem;
  L->row = row; L->head = head; L->end = S->end;
  L->a = a < 0 ? -1 : off + a; L->own = k < 0 ? -1 : off + k; L->frame = V->frame;
  L->pre = (VR)pre; L->outer = VLOOP; L->nphi = 0; L->last = 0;
  L->left = vleft(VF->code, L->head, L->end);
  L->set = set; L->up = up; L->kill = S->kill;
  memset(L->phiof, 0, sizeof(L->phiof));
  L->run = 0; L->index = 0;
  if (a >= 0 && !vlimits(V, L, a, run)) return 0;
  if (a >= 0) {  /* (its step or its list; 'up' may be of a copy of the function in other slots) */
    set &= ~VSBIT(a + 1);
    if (off + a + 1 < VSETBITS) L->up &= ~VSBIT(off + a + 1);
  }
  if (!L->mem) vobwritten(V, l, set, &h, w);
  vremember(V, L);
  L->in.snap = V->blocks[pre].snap;
  V->nloops = l;
  if (L->mem) vstoreall(V, &V->st, head, 0);
  if ((L->first = (VR)newblock(V, pre, l)) == 0) return 0;
  vfall(V, pre, L->first);
  if (L->mem) return vnewera(V, L->first, head, 0, 0);
  V->st.block = L->first; V->st.snap = 0;
  mk = L->mark = L->kill ? vmarker(V) : 0;
  vobopen(V, l, &h, w);
  memcpy(L->start, V->st.s, sizeof(L->start));
  for (s = 0; s < 64; s++) if (L->kill >> s & 1) V->st.v[s] = mk;
  if (a >= 0) vcounters(V, L, a);
  return R->why == NULL;
}

/* All is again as it was where loop 'l' began, or an instruction (VTHISINSTR), or a call (0):
   what came since then is cut off the tables, and what it changed before that is undone.
   (What was learnt for the next try is in 'seen') */
static void vcut (VC *V, int l) {
  const VLoop *L = &V->loops[l];
  vmust(V, V->cure != CURE_FULL, 0, "is maybe not in the log");
  vundo(V, L->was.nlog);
  V->heads = L->heads;
  V->size = V->mark = L->was; V->st = L->in;
  memset(&V->st.s[V->nobnames], 0, (size_t)(VNAMES - V->nobnames) * sizeof(VR));
  VCHECKSUM(vmust(V, L->sum == 0 || L->sum == vlintsum(V), 0, "changed in a part that was cut off"));
}

/* value 'r' becomes one of the start of the loop 'L': 'a', then 'b' */
static void vtophi (VC *V, const VLoop *L, VR r, VR a, VR b) {
  VIns *i = VOLD(r);
  VBlock *B = vblock(V, i->block), *F;
  VR p = 0, x;
  vmust(V, VI(a)->ty == i->ty || V->R->why, r, "starts with one of another type");
  for (x = V->chain[i->op]; x != r; x = VI(x)->prev) p = x;
  if (p) VOLD(p)->prev = i->prev; else V->chain[i->op] = i->prev;
  p = vprevious(V, B, r);
  if (p) VOLD(p)->next = i->next; else B->first = i->next;
  if (B->last == r) B->last = p;
  if (B->ahead == r) B->ahead = p;
  for (p = 0, x = V->chain[VO_PHI]; x > r; x = VI(x)->prev) p = x;  /* (in order) */
  i->prev = x;
  if (p) VOLD(p)->prev = r; else V->chain[VO_PHI] = r;
  F = vblock(V, L->first);
  for (p = 0, x = F->phi; x > r; x = VI(x)->next) p = x;
  i->next = x;
  if (p) VOLD(p)->next = r; else F->phi = r;
  i->op = VO_PHI; i->a = a; i->b = b; i->c = i->d = 0; i->k = 0; i->mem = 0;
  i->block = L->first;
}

/* has the loop 'L' as many numbers of type 'ty' as registers? */
static int vmanyphis (VC *V, const VLoop *L, int ty) {
  int n = 0;
  VR r;
  for (r = V->blocks[L->first].phi; r != 0; r = VI(r)->next) n += (VI(r)->ty == ty);
  return n >= 6;
}

/* A number that the last store of kind 'm' in each turn of the loop 'l' leaves where the
   next turn loads it (the same place, or the next item): it is loaded before the loop, and
   then a value of the loop.  Only if every turn comes to that store (else a marker is the
   last version), and what makes the load safe was checked before the loop */
static void vcarry (VC *V, int l, int m) {
  VLoop *L = &V->loops[l];
  const VIns *S = VI(V->st.v[m]), *i;
  int ty = S->ty, sub = 0, k = S->k;
  VR r, inv = 0, b = S->b, from;
  if (S->op != VO_STORE || !ISNUMTY(ty) || !vdom(V, VI(S->a)->block, L->pre) ||
      (L->kill >> (VISUP(m) ? VK_UPTAG : VK_TAG(ty)) & 1)) return;
  if (!vdom(V, VI(b)->block, L->pre)) {
    if (vinduct(V, b, &inv, &sub) != l) return;
    k += 8 * sub * L->step;
  }
  for (r = V->chain[VO_LOAD]; r >= L->was.nir; r = i->prev) {
    i = VI(r);
    if (i->a == S->a && i->b == b && i->mem == L->mark && i->ty == ty &&
        i->k == k) break;
  }
  if (r < L->was.nir || i->d == 0 || !vdom(V, VI(i->d)->block, L->pre)) return;
  if (vmanyphis(V, L, ty)) return;
  {
    VState st = V->st;
    V->st = L->in;
    if (sub) { b = vfirst(V, L, inv, sub, -k / 8, &k); k *= -8; }
    from = vload(V, ty, S->a, b, k, m, i->d);
    V->st = st;
    if (VI(from)->ty != ty) return;  /* (stored there before the loop: its check fails) */
    vtophi(V, L, r, from, S->c);
  }
}

/* The same for one that may be an integer or a float: its item, or a field that holds
   'c' (a float then) or (d, c) as in VO_NUM.  (An item that gets nil or a string by another
   name: that changes VK_OTHER, so the check behind the load, 'vitemchk', is in the loop) */
static void vcarrynum (VC *V, int l, int m, VR poll) {
  VLoop *L = &V->loops[l];
  const VIns *S = VI(V->st.v[m]);
  int put = (S->op == VO_PUTNUM), item = m == VK_NUM || m == VK_ITEM(TY_FLT), sub = 0;
  int k = put ? S->k : item ? S->k / -8 : S->k + VFIELD;
  VR r, t, inv = 0, b = S->b, v = put ? S->d : S->c, x;
  VR to = put ? S->c : vconstint(V, LUA_VNUMFLT);
  VState st;
  int pc = V->pc;
  VPlace P;
  if (!(put ? S->ty == TY_MIX : S->op == VO_STORE && S->ty == TY_FLT) ||
      (item ? !put && V->st.v[VK_ITEM(TY_INT)] > V->st.v[m] : m < VK_FIELD0) ||
      !vdom(V, VI(S->a)->block, L->pre)) return;
  if (!vdom(V, VI(b)->block, L->pre)) {
    if (vinduct(V, b, &inv, &sub) != l) return;
    k -= sub * L->step;
  }
  for (t = V->chain[VO_ITEMT]; t >= L->was.nir; t = VI(t)->prev) {
    const VIns *i = VI(r = VI(t)->d);
    if (i->a == S->a && i->b == b && i->mem == L->mark && i->k == k) break;
  }
  if (t < L->was.nir || VI(r)->d == 0 || !vdom(V, VI(VI(r)->d)->block, L->pre) ||
      vmanyphis(V, L, TY_FLT) || vmanyphis(V, L, TY_INT)) return;
  V->st.snap = poll;
  if (put)  /* (as an item: see 'vlargest') */
    PURE(VO_FIT, TY_FLT, v, to, 0);
  st = V->st; V->st = L->in;
  V->pc = L->head;  /* (that learns if this fails, by an integer that is no float) */
  if (sub) b = vfirst(V, L, inv, sub, k, &k);
  P = item ? vitemat(S->a, b, k, NULL) : vfieldat(S->a, k - VFIELD, m, NULL);
  P.guard = VI(r)->d;  /* (behind that check) */
  x = vloadnum(V, &P);
  V->st = st; V->pc = pc;
  if (V->R->why) return;
  vtophi(V, L, r, VI(x)->a, v);
  vtophi(V, L, t, VI(x)->b, to);
}

/* the value 'v' of slot 's' does not fit into 'p', the one at the start of the turns of
   'L'.  What may be so only in the first turn, as a sum that starts from the integer 0:
   that turn comes apart.  Else, or if that did not help, the slot is to hold more */
static void vwiden (VC *V, const VLoop *L, int s, VR p, VR v) {
  VFrame *F = &V->frames[L->frame];
  VSeen *seen = &F->seen[L->row];
  int has = vrange(V, p), ty = vjoin(has, vrange(V, v)), k, j;
  if (seen->at.peel != PEEL_DONE &&
      (s >= VFLD || ty != TY_MIX || (has == TY_INT && VI(v)->ty == TY_FLT)))
    V->redo.apart = (int)(L - V->loops);
  else if (s < VFLD) {
    if (seen->want == NULL &&
        (seen->want = (unsigned char *)tmem(V->R, VFLD)) == NULL) return;
    seen->want[s] = (unsigned char)ty;
  }
  else {  /* of an object: that is a table before the loop */
    for (k = 0; k < V->nobnames; k++) {
      VR r = L->start[k].raw;
      if (!VOBNAME(r)) continue;
      for (j = 0; j < OB(r)->n; j++)
        if (OB(r)->f[j].name == s) V->redo.bad = OB(r)->loop == L - V->loops ? OB(r)->from : r;
    }
    if (V->redo.bad == 0) V->R->why = "v:types in loop";
  }
}

/* the next turn of the current loop has 'v' for its value 'p', which can hold it */
static void vtonext (VC *V, VR p, VR v, int pc, VR poll) {
  VR tag, snap = V->st.snap;
  if (VI(p)->ty == TY_WAYS) {
    if (vanyof(V, v) != p) vputspare(V, v, VI(p)->k, V->st.block);
    return;
  }
  V->st.snap = poll;
  v = vpartof(V, v, vrange(V, p), &V->st, pc, &tag);
  V->st.snap = snap;
  if (tag) { VOLD(VI(p)->b)->b = tag; p = VI(p)->a; }
  VOLD(p)->b = v;
}

/* The spare slots of the values of any type get their next ones at the end of a turn, one
   after the other.  A slot whose next value is in such a place gets a copy before that: 1
   if there was one.  An exit from there on needs the copies, too */
static int vcopies (VC *V, const VLoop *L) {
  int i, j, res = 0;
  for (i = 0; i < L->nphi; i++) {
    int s = L->slots[i];
    VR p = L->phiof[s], v = V->st.s[s].raw, u;
    if (VI(p)->ty != TY_WAYS || !VKNOWN(v) || VISOBJ(v) ||
        (u = vanyof(V, v)) == 0 || u == p) continue;
    for (j = 0; j < L->nphi && L->phiof[L->slots[j]] != u; j++) ;
    if (j == L->nphi) continue;
    j = vtospare(V, v, V->st.block);
    WRSLOT(s, vanyin(V, j, V->itemty[p], V->st.block)); res = 1;
  }
  return res;
}

/* The same for fields of objects, which an exit at the end of the turn needs ('vobclose'
   then gives them those of the next one).  They were asked for before */
static int vfieldcopies (VC *V, const VLoop *L) {
  int s, res = 0;
  for (s = VFLD; s < V->nobnames; s++) {
    VR v = V->st.s[s].raw;
    if (v == (VLAZY | VLOOP)) v = L->phiof[s];
    if (!VKNOWN(v) || VI(v)->op != VO_ANY || VI(v)->block != L->first) continue;
    res = vtospare(V, v, V->st.block);
    WRSLOT(s, vanyin(V, res, V->itemty[v], V->st.block));
  }
  return res;
}

/* the values at the end of a turn become those of the next one's start: 1; or -1 if one
   does not fit */
static int vnextvals (VC *V, const VLoop *L, int pc, VR poll) {
  int i, s, again = 0;
  for (i = 0; i < L->nphi; i++) {
    VR p = L->phiof[s = L->slots[i]], v = V->st.s[s].raw == VDEAD ? p : RDSLOT(s);
    if (VISOBJ(v)) { vreal(V, v); v = RDSLOT(s); }
    VDECIDED(v);
    if (vjoin(vrange(V, p), vrange(V, v)) != vrange(V, p)) {
      vwiden(V, L, s, p, v); again = 1;
    }
  }
  if (V->R->why) return 0;
  if (again) return -1;
  vcopies(V, L);
  for (i = 0; i < L->nphi; i++) {
    VR p = L->phiof[s = L->slots[i]];
    vtonext(V, p, V->st.s[s].raw == VDEAD ? p : RDSLOT(s), pc, poll);
  }
  return V->R->why == NULL;
}

/* the slots of the counted loop 'L' itself */
#define VOWN(L,s)	((s) >= (L)->a + ((L)->run ? 3 : 0) && \
			 (s) < (L)->a + ((L)->run ? 5 : 3))

/* the way out of the counted loop 'L', whose last block is 'b' */
static int vafter (VC *V, const VLoop *L, int b) {
  int s = newblock(V, b, L->outer);
  if (s == 0) return 0;
  vblock(V, b)->succ[1] = (VR)s; vblock(V, b)->likely = 1;
  vblock(V, s)->pred[0] = (VR)b; vblock(V, s)->np = 1;
  V->st.block = (VR)s; V->st.snap = 0;
  for (s = 0; s < V->nobnames; s++) {
    lua_Integer k;
    VR v = V->st.s[s].raw;
    if (VOWN(L, s)) { WRSLOT(s, VDEAD); continue; }
    if (v < V->nir && VI(v)->ty == TY_INT && L->index &&
        vbase(V, v, &k) == L->index)
      WRSLOT(s, PURE(VO_LAST, TY_INT, L->index, vconstint(V, intop(-, k, L->step)), 0));
  }
  if (L->kill) {  /* (what was stored may be the index, too) */
    VR mk = vmarker(V);
    for (s = 0; s < 64; s++) if (L->kill >> s & 1) V->st.v[s] = mk;
  }
  return 1;
}

/* the end of the turn of the current loop, at 'pc'.  -1: a value does not fit into that
   of its start, or an object ('redo.bad') has to be a table before it: 'vreopen' */
static int vclose (VC *V, int pc) {
  TR *R = V->R;
  VLoop *L = &V->loops[VLOOP];
  int i, s, to = L->run ? pc + 2 : pc + 1, b;
  VR poll, r;
  if (L->mem) {
    if (V->nobjs && V->st.snap == 0) V->st.snap = vsnap(V, L->head, &V->st);
    vstoreall(V, &V->st, L->head, 0); poll = vempty(V, L->head);
    vkeep(V, &L->nphi, sizeof(int)); L->nphi = 0;
  }
  else {  /* (a new one: with the values that the next turn begins with) */
    poll = vsnap(V, L->a >= 0 ? pc : L->head, &V->st);
    if (vcopies(V, L) | vfieldcopies(V, L)) poll = vsnap(V, L->a >= 0 ? pc : L->head, &V->st);
  }
  if (V->nobjs && !L->mem && (i = vobclose(V, L)) <= 0) return i;
  if (L->a >= 0) {  /* values that go on after it */
    VHeld h;
    vheld(V, &V->st, to, &h);
    for (s = 0; s < V->nobnames; s++) {
      if (V->st.s[s].raw != VDEAD && (V->st.s[s].raw & 0x80ff) == (VLAZY | VLOOP))
        WRSLOT(s, h.on[s] && !VOWN(L, s) ? RDSLOT(s) : VDEAD);
      if (h.on[s]) vfnafter(V, L, V->st.s[s].raw);
    }
  }
  if (L->a >= 0 && L->index == 0) {  /* its step is no constant */
    s = L->a + 2;
    WRSLOT(s, vintarith(V, VO_ADD, L->phiof[s], V->st.s[s - 1].raw));
  }
  if (R->why) return 0;
  if ((i = vnextvals(V, L, pc, poll)) <= 0) return i;
  if (!L->mem) {
    for (i = 0; i < 64; i++) if (L->kill >> i & 1) {
      vcarry(V, VLOOP, i); vcarrynum(V, VLOOP, i, poll);
    }
    if (R->why) return 0;
  }
  b = V->st.block;
  vblock(V, b)->snap = poll;
  r = appendx(V, VO_LITTER, 0, 0, 0, 0, L->first, b, poll);
  VNEW(r)->moved = L->a >= 0 && !L->left;  /* ('vlittercode') */
  vkeep(V, &L->last, sizeof(VR)); L->last = (VR)(V->nblocks - 1);
  vblock(V, b)->succ[0] = L->first; vblock(V, L->first)->pred[1] = (VR)b; vblock(V, L->first)->np = 2;
  if (L->a >= 0) {
    append(V, VO_LOOP, 0, L->counter, L->index, 0, L->step, b);
    vblock(V, b)->term = VT_LOOP;
    if (!vafter(V, L, b)) return 0;
  }
  else {
    vblock(V, b)->term = VT_FALL;
    V->st.dead = 1;
  }
  if (L->run)  /* (its last index, by what was so before it: the loop may need none) */
    vlistend(V, pc, L->a - VF->off, vintarith(V, VO_ADD, L->init, L->count),
             &VF->seen[L->row]);
  return R->why == NULL;
}

/* the float limit 'lim' of the loop from 'pc' on, which counts in integers, as one of them.  It
   is beyond them all, as 'math.huge' is, if a check of this instruction failed before.  Or 0 */
static VR vlimit (VC *V, int pc, VR lim, int down) {
  const lua_Number most = -(lua_Number)LUA_MININTEGER;
  VR end = vconstint(V, down ? LUA_MININTEGER : LUA_MAXINTEGER);
  if (ISK(lim)) {
    lua_Number f = knum(V, lim);
    if (down ? f < -most : f >= most) return end;
    if (!(f >= -1e15 && f <= 1e15)) return 0;
    return vconstint(V, (lua_Integer)(down ? l_mathop(ceil)(f) : l_floor(f)));
  }
  if (VFACT != NULL && !vfactat(V, siteof(VF->code + pc, AT_WAY))) {
    VR m = vconstflt(V, down ? -most : most);
    VWays w;
    vbranch(V, VC_LE, down ? lim : m, down ? m : lim, &w);
    if (vtakeway(V, &w, 0)) vexit(V, pc, EX_GUARD);
    return vtakeway(V, &w, 1) ? end : 0;
  }
  return PURE(VO_LIBX, TY_INT, vtoexact(V, lim), 0, down ? VL_CEIL : VL_FLOOR);
}

/* the start of a counted loop at 'pc': its count, and the way without a turn */
static int vforprep (VC *V, int pc) {
  Instruction i = VF->code[pc];
  int a = GETARG_A(i), s = VF->off + a, yes;
  VR init = RD(a), lim = RD(a + 1), step = RD(a + 2), by = step, c;
  VWays w;
  int down;
  if (V->R->why) return 0;
  if (VI(init)->ty == TY_FLT || VI(step)->ty == TY_FLT) return vfltprep(V, pc);
  vnumbers(V, init, lim);
  if (VI(step)->ty != TY_INT || VI(init)->ty != TY_INT || !ISNUM(lim))
    return fail(V->R, "v:for");
  if (ISK(step)) down = (KINT(step) < 0);
  else {  /* as the last one was, which is still there */
    const TValue *o = frameval(V->R, s + 1);
    down = (o != NULL && ttisinteger(o) && ivalue(o) < 0);
  }
  if (down) by = vintarith(V, VO_SUB, vconstint(V, 0), step);
  if (!ISK(by)) PURE(VO_GE, 0, by, vconstint(V, 1), 0);
  else if (KINT(by) <= 0) return fail(V->R, "v:step");
  vsnapnow(V);
  if (VI(lim)->ty != TY_INT && (lim = vlimit(V, pc, lim, down)) == 0) return fail(V->R, "v:for");
  vbranch(V, VC_LE, down ? lim : init, down ? init : lim, &w);
  if (vtakeway(V, &w, 0)) {
    WRSLOT(s, VDEAD); WRSLOT(s + 1, VDEAD); WRSLOT(s + 2, VDEAD);
    vgoto(V, luaJ_target(VF->code, pc), 1);
  }
  if ((yes = vtakeway(V, &w, 1)) == 0) return V->R->why == NULL;
  vblock(V, yes)->snap = V->st.snap;  /* (again from here) */
  c = vintarith(V, VO_SUB, down ? init : lim, down ? lim : init);
  if (!ISK(by) || KINT(by) != 1) {
    if (!ISK(c)) PURE(VO_GE, 0, c, vconstint(V, 0), 0);
    else if (KINT(c) < 0)
      return fail(V->R, "v:for");  /* (more than 2^63 - 1 steps of 1) */
    if (ISK(c) && ISK(by)) c = vconstint(V, KINT(c) / KINT(by));
    else c = vintarith(V, VO_IDIV, c, by);
  }
  WRSLOT(s, c); WRSLOT(s + 1, step); WRSLOT(s + 2, init);
  return V->R->why == NULL;
}

/* the call at 'pc' of 'ipairs' and the TFORPREP after it: the count of its items of
   one type, and the way without a turn; or see 'vlistturn' */
static int vipairs (VC *V, int pc) {
  TR *R = V->R;
  const VFrame *F = VF;
  Instruction i = F->code[pc];
  int a = GETARG_A(i), end = pc + 2 + GETARG_Bx(F->code[pc + 1]), ty, yes;
  VR f = vconstfn(V, RD(a)), t = RD(a + 1), n;
  int row = vrowof(F->scan, pc + 2, 1);
  VSeen *seen = &F->seen[row];
  TValue o;
  VWays w;
  if (VISOBJ(t)) t = vreal(V, t);
  if (R->why || !ISTAB(t)) return 0;
  if (f != vconstbits(V, TY_CFN, ADDR(luaJ_ipairs)) || GETARG_B(i) != 2 ||
      GETARG_C(F->code[end]) > 2 ||
      GETARG_A(F->code[end]) != a)  /* (for ... in f, ipairs(t)) */
    return fail(R, "v:iterator");
  vccall(V, a + 6);
  WR(a, vconstbits(V, TY_CFN, ADDR(luaJ_ipairsaux)));
  if ((vloopat(V, seen)->each = veach(V, pc, end, t)) != 0) {
    WR(a + 2, vconstint(V, 0)); WR(a + 3, vconstbits(V, TY_NIL, 0));
    return 1;
  }
  ty = vseen(V, t, 1, &o);
  n = vrun(V, t, vconstint(V, 0), ty);
  WR(a + 2, vconstbits(V, TY_NIL, 0));
  vbranch(V, VC_LT, vconstint(V, 0), n, &w);
  if (vtakeway(V, &w, 0)) {
    vlistend(V, end, a, 0, seen);
    vgoto(V, end + 2, 1);
  }
  if ((yes = vtakeway(V, &w, 1)) == 0) return R->why == NULL;
  vblock(V, yes)->snap = V->st.snap;  /* (again from here) */
  vitems(V, seen, vaddk(V, n, -1), ty);
  WR(a + 3, vconstint(V, 1));
  return R->why == NULL && vopen(V, row, a, ty);
}

/* The region begins in a loop over 'ipairs'.  This turn's item is checked here, also if it
   is no variable: a check in the turn would leave to the call that gets it, which leads
   here again.  (The loop's own slot of the table is another value than the one that the
   program reads, see 'L->tab') */
static int vinlist (VC *V, int row, int a, int nvars) {
  TR *R = V->R;
  VR t = RD(a + 1), i = RD(a + 3), guard;
  TValue o;
  int ty;
  if (R->why || !ISTAB(t)) return 0;
  if (!ttislcf(frameval(R, a)) || fvalue(frameval(R, a)) != luaJ_ipairsaux ||
      VI(i)->ty != TY_INT || nvars > 2) return fail(R, "v:iterator");
  WRSLOT(a, vconstfn(V, RD(a)));
  vccall(V, a + 6);
  if ((vloopat(V, &VF->seen[row])->each = veach(V, V->pc, V->pc, t)) != 0)
    return visnil(V, RD(a + 2)) || fail(R, "v:iterator");  /* (to be closed) */
  ty = vseen(V, t, 1, &o);
  if (nvars == 2) guard = WORLD(VO_ITEM, 0, t, i, a + 4);
  else guard = WORLD(VO_BOUND, 0, t, i, -1);
  vemit(V, VO_TAG, ty, ARRAYOF(t), i, 0, -1 + (int)sizeof(unsigned), VK_TAG(ty), guard);
  vitems(V, &VF->seen[row], vrun(V, t, i, ty), ty);
  return vopen(V, row, a, ty);
}

/* the outermost loop from 'l' on that begins after the object 'bad' was there: that has to be
   a table before each of them.  One after the other would take a time that doubles (or worse)
   with each loop around */
static int vfirstloop (VC *V, int l, VR bad) {
  int o;
  while ((o = V->loops[l].outer) != 0 && bad < V->loops[o].was.nir) l = o;
  return l;
}

/* Loop 'l' once more, from its start: 'seen', or what it changes, is not as it was then.
   'peel': PEEL_NOW: with its first turn apart; -1: as it was.  'bad': an object that has to be
   a table before it, or 0.  Its pc, or -1 */
static int vreopen (VC *V, int l, int peel, VR bad) {
  const VLoop L = V->loops[l];
  VFrame *F = &V->frames[L.frame];
  int a = L.a < 0 ? -1 : L.a - F->off;
  VSeen *seen = &F->seen[L.row];
  vforgive(V);
  V->frame = L.frame; vcut(V, l); V->pc = L.head;
  if (bad) vreal(V, bad);
  if (peel >= 0) vloopat(V, seen)->peel = (unsigned char)peel;
  if (peel != PEEL_NOW) return vopen(V, L.row, a, L.run) ? L.head : -1;
  if (L.run) vlistvars(V, L.row, a, vlistindex(V, a));
  return V->R->why == NULL ? L.head : -1;
}

/* the end of a turn, at 'pc', of the loop 'row'; 'a' and 'run' as for 'vopen'.  Its new pc,
   or -1 */
static int vback (VC *V, int pc, int row, int a, int run) {
  const VRow *S = &VF->scan->rows[row];
  VSeen *seen = &VF->seen[row];
  int res;
  if (seen->at.peel == PEEL_NOW || seen->at.peel == PEEL_CALL) {  /* here the loop begins */
    vloopat(V, seen)->peel = seen->at.peel == PEEL_NOW ? PEEL_DONE : PEEL_NONE;
    if (a < 0) {
      int b = newblock(V, V->st.block, VLOOP);
      if (b == 0) return -1;
      vfall(V, V->st.block, b); V->st.block = (VR)b; V->st.snap = 0;
    }
    return vopen(V, row, a, run) ? S->head : -1;
  }
  vmust(V, VLOOP && V->loops[VLOOP].row == row && V->loops[VLOOP].frame == V->frame, 0,
        "is maybe in another loop than the one that ends");
  if (seen->at.peel == PEEL_NONE && !V->loops[VLOOP].mem && vchancepeel(V, pc)) {
    V->redo.apart = VLOOP;
    return vagain(V, VLOOP);
  }
  if ((res = vclose(V, pc)) < 0)
    return vagain(V, V->redo.bad ? vfirstloop(V, VLOOP, V->redo.bad) : VLOOP);
  vloopat(V, seen)->peel = PEEL_NONE;
  return res ? S->end + 1 : -1;
}

/* the end of a turn of a counted loop, at 'pc': its new pc, or -1 */
static int vturn (VC *V, int pc) {
  TR *R = V->R;
  const VFrame *F = VF;
  Instruction i = F->code[pc];
  int run = (GET_OPCODE(i) == OP_TFORCALL), a = GETARG_A(i), last = pc + run, no;
  int head = luaJ_target(F->code, last), row = vrowof(F->scan, head, 1);
  VSeen *seen = &F->seen[row];
  const VLoop *L = &V->loops[VLOOP];
  int mem = VLOOP && L->mem && L->row == row && L->frame == V->frame;
  if (!run && VI(RD(a + 1))->ty == TY_FLT) return vfltturn(V, pc, row);
  if (seen->at.peel == PEEL_NOW || mem) {  /* here is what VO_LOOP does otherwise */
    VR iv = run ? vlistindex(V, a) : RD(a + 2);
    VR c = !run ? RD(a) : VTHISERA(seen->at.count) ? seen->at.count :
           vrun(V, vlisttab(V, a), iv, seen->at.run);  /* (tier 1 may have changed the list) */
    VR step = run ? vconstint(V, 1) : mem ? RD(a + 1) : vconststep(V, head, a + 1);
    VWays w;
    if (R->why) return -1;
    if (VI(c)->ty != TY_INT || VI(iv)->ty != TY_INT || VI(step)->ty != TY_INT) {
      R->why = "v:float loop"; return -1;
    }
    vbranch(V, VC_EQ, c, vconstint(V, 0), &w);
    if (vtakeway(V, &w, 1)) {
      if (run) vlistend(V, pc, a, iv, seen);
      else { WR(a, VDEAD); WR(a + 1, VDEAD); WR(a + 2, VDEAD); }
      vgoto(V, last + 1, 0);
    }
    if ((no = vtakeway(V, &w, 0)) == 0) {
      vloopat(V, seen)->peel = PEEL_NONE;
      return last + 1;
    }
    V->st.snap = 0;
    if (run)  /* (the new item is no value yet) */
      vblock(V, no)->snap = vsnap(V, pc, &V->st);
    c = vaddk(V, c, -1);
    if (run) vloopat(V, seen)->count = c; else WR(a, c);
    WR(a + (run ? 3 : 2), vintarith(V, VO_ADD, iv, step));
    if (R->why) return -1;
  }
  return vback(V, pc, row, a, run ? seen->at.run : 0);
}

/* what a loop over 'next' finds in table 't': the types of its keys and values, and
   the first ones; TY_WAYS: several.  Tables with both parts are refused */
int ventries (VC *V, VR t, int *ty, TValue *o) {
  const Table *h = vtable(V, t);
  unsigned i, n;
  if (VFACT) ty[0] = ty[1] = TY_WAYS;  /* (others had other types) */
  else ty[0] = ty[1] = 0;
  setnilvalue(&o[0]); setnilvalue(&o[1]);
  if (h == NULL) { ty[0] = ty[1] = TY_WAYS; return V->R->why == NULL; }
  if (V->R->why) return 0;
  n = h->asize < 1000 ? h->asize : 1000;
  for (i = 0; i < n + sizenode(h) && i < 2000; i++) {
    TValue x[2];
    int j;
    if (i < n) {
      if (tagisempty(*getArrTag(h, i))) continue;
      setivalue(&x[0], i + 1);
      farr2val(h, i, *getArrTag(h, i), &x[1]);
    }
    else {
      const Node *d = gnode(h, i - n);
      if (isempty(gval(d))) continue;
      x[0].value_ = keyval(d); settt_(&x[0], keytt(d));
      x[1] = *gval(d);
    }
    for (j = 0; j < 2; j++) {
      int y = vtypeof(&x[j]);
      if (ty[j] == 0) ty[j] = y;
      if (ttisnil(&o[j])) o[j] = x[j];
      if (y != ty[j]) ty[j] = TY_WAYS;
    }
  }
  if (ty[0] == 0) ty[0] = ty[1] = TY_WAYS;  /* (it is empty) */
  return 1;
}

#define VHASHED(t)	(V->example[t] == NULL || vtable(V, t)->asize == 0)
#define VNODES(t)	WORLD(VO_PTR, TY_INT, t, 0, (int)offsetof(Table, node))

/* what the spare slot k has got, like 'o' if that is not nil */
VR vspare (VC *V, int k, const TValue *o) {
  return vanyin(V, k, ttisnil(o) ? 0 : vtypeof(o), V->st.block);
}

/* the value of node 'q', or its key ('from' 1), or what is in a slot of a call that was made
   (VSPARE | its number); of any type, like 'o' */
VR vcopied (VC *V, VR q, int from, const TValue *o) {
  VR r;
  int k = vnewspare(V, 1);
  if (k == 0) return 1;
  r = append(V, VO_COPY, 0, q, 0, 0, VSPARE | k, V->st.block);
  VNEW(r)->d = (VR)from;
  return vspare(V, k, o);
}

/* Another turn of the generic loop with its TFORCALL at 'call', in register 'a'?  Not if
   'x' is 'y': that way leaves it, with nothing in its slots, but maybe one to be closed
   ('keep').  The block of the other way */
static int vmore (VC *V, VR x, VR y, int a, int call, int first, int keep) {
  int no;
  VWays w;
  vbranch(V, VC_EQ, x, y, &w);
  if (!vbothways(V, &w)) return 0;
  vtakeway(V, &w, 1);
  if (!keep) WR(a + 2, vconstbits(V, TY_NIL, 0));
  WR(a + 3, vconstbits(V, TY_NIL, 0)); WR(a + 4, vconstbits(V, TY_NIL, 0));
  vgoto(V, call + 2, first);
  no = vtakeway(V, &w, 0);
  vblock(V, no)->snap = V->st.snap;
  return no;
}

/* on with the turn for which 'vmore' found something: the first, or the next one */
static int vonturn (VC *V, int head, int call, int first) {
  int n = GETARG_C(VF->code[call]), a = VF->off + GETARG_A(VF->code[call]) + 2;
  if (V->R->why) return -1;
  for (; n > 2; n--) WRSLOT(a + n, vconstbits(V, TY_NIL, 0));  /* (the iterator gives two) */
  if (first) { V->st.snap = 0; return head; }  /* (what is before the loop leaves there) */
  return vback(V, call + 1, vrowof(VF->scan, head, 1), -1, 0);
}

/* the entry of 't' after that with the key 'q'; that is in spare slot '*k' then, its value
   in the next.  For tables with both parts, or if slots have all values */
VR vnextkey (VC *V, VR t, VR q, int *k) {
  VR sn = vsnapnow(V);
  if (V->R->why || (*k = vnewspare(V, 2)) == 0) return 0;
  return appendx(V, VO_NEXTK, TY_INT, t, q, 0, *k, V->st.block, sn);
}

/* the key and the value of node 'q', which are of type 'ty' as 'o' was */
static VR vnodekey (VC *V, VR q, int ty, const TValue *o, VR guard) {
  VPlace P = {q, 0, (int)offsetof(Node, u.key_val), (int)offsetof(Node, u.key_tt),
              VK_KEYS, o, 0};
  if (ty == TY_WAYS) return vcopied(V, q, 1, o);
  P.guard = vemit(V, VO_TAG, ty, q, 0, 0, P.tagoff, VK_KEYS, guard);
  return vreadat(V, &P, ty);
}

static VR vnodevalue (VC *V, VR q, int ty, const TValue *o, VR guard) {
  VR v;
  if (ty == TY_WAYS) return vcopied(V, q, 0, o);
  guard = vemit(V, VO_TAG, ty, q, 0, 0, (int)offsetof(TValue, tt_), VK_TAG(ty), guard);
  v = append(V, VO_LOAD, ty, q, 0, 0, ty == TY_BOOL ? (int)offsetof(TValue, tt_) : 0,
             V->st.block);  /* (stores to fields do not know it) */
  vprove(V, v, guard);
  vexof(V, v, o);
  return v;
}

/* item 'q' of 't', the same */
static VR vitemof (VC *V, VR t, VR q, int ty, const TValue *o, VR guard) {
  VPlace P;
  if (ty == TY_WAYS) {
    VR v = vany(V, t, q, 0, 0, TY_WAYS);
    vislike(V, v, vtypeof(o));
    return v;
  }
  P = vitemat(ARRAYOF(t), q, 0, o);
  P.guard = vemit(V, VO_TAG, ty, P.base, q, 0, P.tagoff, VK_TAG(ty), guard);
  return vreadat(V, &P, ty);
}

/* a way to the next entry in a loop over 'next' with the slots from 'a' on: from the
   TFORCALL at 'pc' or, before the first one, the TFORPREP; where to go on, or -1.  Slot
   a + 2, which has nil, remembers the node */
static int vnextturn (VC *V, int pc, int a, int first) {
  TR *R = V->R;
  const VFrame *F = VF;
  int call = first ? pc + 1 + GETARG_Bx(F->code[pc]) : pc;
  int head = call + 2 - GETARG_Bx(F->code[call + 1]), n = GETARG_C(F->code[call]);
  int no, ty[2], hash, same, whole, k = 0;
  int row = vrowof(F->scan, head, 1);
  VSeen *seen = &F->seen[row];
  uint64_t kill = F->scan->rows[row].kill;
  VR t = RD(a + 1), q, v = VDEAD, guard;
  TValue o[2];
  if (R->why || !ISTAB(t) || !ventries(V, t, ty, o)) return vrefuse(V, NULL);
  hash = VHASHED(t);
  same = (ty[0] != TY_WAYS && ty[0] != TY_FLT && ty[0] != TY_BOOL);  /* VO_IS compares keys? */
  whole = (kill == ~(uint64_t)0 ||
           ((vfailed(V, &F->code[call]) | vfailed(V, &F->code[V->pc])) & FAILED_PLACE) ||
           (hash && !same && (kill >> VK_KEYS & 1)) ||
           (V->example[t] && !hash && !isdummy(vtable(V, t))));
  if (first) {
    if (vconstfn(V, RD(a)) != vconstbits(V, TY_CFN, ADDR(luaJ_next)) ||
        !visnil(V, RD(a + 2)) || !visnil(V, RD(a + 3)) || n > 2)
      return vrefuse(V, "v:iterator");
    WR(a, vconstfn(V, RD(a)));
    vccall(V, a + 6);
    if (!whole) vnodesat(V, seen, hash ? VNODES(t) : 0);
  }
  else if (whole) {
    if (vconstfn(V, RD(a)) != vconstbits(V, TY_CFN, ADDR(luaJ_next)))
      return vrefuse(V, "v:iterator");
  }
  else if (hash && seen->at.world != V->st.v[VK_KEYS]) {
    /* are its nodes where they were?  And is the key in its node?  (A new key moves another
       one that is in its place) */
    guard = WORLD(VO_IS, TY_INT, VNODES(t), seen->at.nodes, 0);
    if (!same || VI(RD(a + 2))->ty != TY_POS || VI(RD(a + 3))->ty != ty[0])
      return vrefuse(V, "v:pairs");
    guard = PUREG(VO_NZ, 0, RD(a + 2), 0, 0, guard);
    PURE(VO_IS, ty[0], vnodekey(V, RD(a + 2), ty[0], &o[0], guard), RD(a + 3), 0);
  }
  q = whole ? vways(V, RDANY(a + 3)) : first ? vconstint(V, 0) : RD(a + (hash ? 2 : 3));
  if (!first && !whole && VI(q)->ty != (hash ? TY_POS : TY_INT))
    return vrefuse(V, "v:pairs");
  if (whole) q = vnextkey(V, t, q, &k);
  else q = vemit(V, VO_NEXT, hash ? TY_POS : TY_INT, t, q, 0, 0,
                 hash && !first ? VK_KEYS : VK_TAGS, 0);
  if (q == 0) return -1;
  no = vmore(V, q, vconstint(V, 0), a, call, first, whole && !first);
  guard = vhere(V, no);  /* (there is an entry only here) */
  if (whole) {
    if (first) WR(a + 2, vconstbits(V, TY_NIL, 0));
    WR(a + 3, vspare(V, k, &o[0]));
    if (n > 1) v = vspare(V, k + 1, &o[1]);
  }
  else if (hash) {
    if (n > 1) v = vnodevalue(V, q, ty[1], &o[1], guard);
    WR(a + 3, vnodekey(V, q, ty[0], &o[0], guard));
    WR(a + 2, q);
  }
  else {
    if (n > 1) v = vitemof(V, t, q, ty[1], &o[1], guard);
    WR(a + 2, vconstbits(V, TY_NIL, 0));
    WR(a + 3, q);
  }
  WR(a + 4, v);
  return vonturn(V, head, call, first);
}

/* the same for a loop over 'ipairs' whose items may have any type ('veach') */
static int vlistturn (VC *V, int pc, int a, int first) {
  const VFrame *F = VF;
  int call = first ? pc + 1 + GETARG_Bx(F->code[pc]) : pc;
  int head = call + 2 - GETARG_Bx(F->code[call + 1]);
  VR t = RD(a + 1), q = RD(a + (first ? 2 : 3)), v;
  TValue o;
  if (!ISTAB(t)) return vrefuse(V, NULL);
  if (VI(q)->ty != TY_INT || (first && !visnil(V, RD(a + 3))) ||
      vconstfn(V, RD(a)) != vconstbits(V, TY_CFN, ADDR(luaJ_ipairsaux)))
    return vrefuse(V, "v:iterator");
  q = vintarith(V, VO_ADD, q, vconstint(V, 1));
  setnilvalue(&o);
  vseen(V, t, 1, &o);
  v = ISK(q) ? vany(V, t, 0, 0, (int)KINT(q), TY_WAYS) : vany(V, t, q, 0, 0, TY_WAYS);
  if (V->R->why) return -1;
  vislike(V, v, vtypeof(&o));
  vmore(V, PURE(VO_TMPI, TY_INT, v, 0, 0), vconstint(V, LUA_VNIL), a, call, first, !first);
  if (first) WR(a + 2, vconstbits(V, TY_NIL, 0));  /* (or else it may be one to be closed) */
  WR(a + 3, q);
  WR(a + 4, GETARG_C(F->code[call]) > 1 ? v : VDEAD);
  return vonturn(V, head, call, first);
}

/* the call of 'pairs' before a loop; 0: it is another function */
static int vpairs (VC *V, int a, int b) {
  VR f = RD(a), t;
  const Table *h;
  TValue o;
  if (V->R->why || VI(f)->ty != TY_CFN ||
      (ISK(f) ? (uint64_t)KINT(f) : ADDR(V->example[f])) != ADDR(luaJ_pairs)) return 0;
  vconstfn(V, f);
  t = RD(a + 1);
  if (V->R->why || !ISTAB(t)) return -1;
  h = vtable(V, t);
  if (b != 2 || (h != NULL && h->metatable != NULL && !tagisempty(luaH_getshortstr(
                     h->metatable, luaJ_name(V->R->L, NM_PAIRS), &o)))) {
    V->R->why = "v:pairs"; return -1;
  }
  vccall(V, a + 6);
  WORLD(VO_NOPAIRS, 0, t, 0, 0);
  WR(a, vconstbits(V, TY_CFN, ADDR(luaJ_next)));
  WR(a + 2, vconstbits(V, TY_NIL, 0)); WR(a + 3, vconstbits(V, TY_NIL, 0));
  return V->R->why == NULL ? 1 : -1;
}

/* the region begins in a loop over 'next' */
static int vinpairs (VC *V, int row, int a) {
  VR t = RD(a + 1);
  TValue o[2];
  int ty[2];
  if (V->R->why || !ISTAB(t) || !ventries(V, t, ty, o)) return 0;
  if (!visnil(V, RD(a + 2))) return fail(V->R, "v:iterator");  /* (to be closed) */
  WRSLOT(a, vconstfn(V, RD(a)));
  vccall(V, a + 6);
  if (VHASHED(t)) WRSLOT(a + 2, WORLD(VO_NODE, TY_POS, t, 0, a + 3));
  else if (VI(RD(a + 3))->ty == TY_INT)  /* (the key 0 is not before the first one) */
    PURE(VO_IS, TY_INT, RD(a + 3), vconstint(V, 0), 1);
  vnodesat(V, &VF->seen[row], VNODES(t));
  return V->R->why == NULL;
}

/* Did tier 1 never see what the call at 'pc' gives?  Then this way was not taken yet, and
   what it would make unknown where it meets others stays known */
int vunseen (const VC *V, int pc) {
  Instruction i = VF->code[pc];
  return GET_OPCODE(i) == OP_CALL && GETARG_C(i) != 1 && luaJ_t1saw(VF->scan->p, pc) == 0 &&
         luaJ_threshold(V->R->L, 0) > 1 && vfact(V, &VF->code[pc]) == NULL &&
         vfactat(V, siteof(&VF->code[pc], AT_WAY)) == NULL;  /* (one that yields was taken) */
}

/* can the instruction at 'pc' of an inlined function alone be a VO_T1? */
static int valone (const VC *V, int pc) {
  int l, g;
  if (vbegins(VF->scan, pc)) return 0;  /* (a loop that was not begun) */
  for (l = VLOOP; l; l = V->loops[l].outer)
    if (V->loops[l].frame > 0 && V->loops[l].frame <= V->frame) return 0;
  for (g = V->frame; g > 0; g = V->frames[g].parent)
    if (V->frames[g].mm || V->frames[g].pcall || V->frames[g].way) return 0;
  return vsimple(VF->code[pc]);
}

/* Does the refused instruction at 'pc' index or call a number, a boolean or nil that has no
   metatable, or call a table without one?  Only an error comes after that: the type, or that
   there is no metatable, was a guess ('it will tell') that a check proves wrong, so this is no
   reason against the region.  (There may be no more room for what it reads: CURE_FULL) */
static int vraises (VC *V, int pc) {
  Instruction i = VF->code[pc];
  const char *why = V->R->why;
  int ty, s = GETARG_A(i);
  VR r, guard;
  switch (GET_OPCODE(i)) {
    case OP_GETFIELD: case OP_GETTABLE: case OP_GETI: case OP_SELF: s = GETARG_B(i); break;
    case OP_SETFIELD: case OP_SETTABLE: case OP_SETI: case OP_CALL: break;
    default: return 0;
  }
  vforgive(V);
  ty = VI(r = RD(s))->ty;
  if (V->R->why == NULL && ty == TY_TAB && GET_OPCODE(i) == OP_CALL &&
      vmeta(V, r, &guard) == 0 && V->R->why == NULL) return 1;
  ty = ISNUMTY(ty) || ty == TY_MIX ? LUA_TNUMBER : ty == TY_BOOL ? LUA_TBOOLEAN :
       ty == TY_NIL ? LUA_TNIL : LUA_TNONE;
  if (V->R->why == NULL && ty != LUA_TNONE && G(V->R->L)->mt[ty] == NULL) return 1;
  if (V->cure == CURE_FULL) return 0;
  vcut(V, VTHISINSTR); vforgive(V);
  return vrefuse(V, why) > 0;
}

/* The instruction at 'pc' was refused: it is a VO_T1; or else the call to its
   function, as when it is in a loop of that, below a 'pcall' ('vtier1'), or in a metamethod:
   what is called may yield, and that makes such a frame CIST_FRESH.  Where to go on, or -1 */
static int vrefused (VC *V, int pc) {
  int l, g, q, p = -1, out = -1, f = V->frame;
  int real = f == 0 && V->alt == VREAL;  /* (its short way is in) */
  if (V->cure == CURE_FULL || (f == 0 && V->cure == CURE_NONE)) return -1;
  vcut(V, VTHISINSTR);  /* (first: it may have ended a loop, or begun one) */
  if (V->cure == CURE_T1 && vunseen(V, pc)) out = EX_GUARD;
  else if (V->cure == CURE_T1 && f == 0 && vraises(V, pc)) out = EX_T1;
  else if (f == 0 && VF->scan->self && !VF->scan->again[pc - VF->scan->head])
    out = EX_T1;  /* a last call of many: the rest is not worth a loop whose values are in slots */
  if (V->cure == CURE_FULL) return -1;
  if (out >= 0) {
    vforgive(V);
    vexit(V, pc, out);
    return pc + 1;
  }
  if (luaJ_statson(V->R->L))
    fprintf(stderr, "[jit] tier2: as in tier 1: op %d, line %d: %s\n",
            (int)GET_OPCODE(VF->code[pc]), luaG_getfuncline(VF->scan->p, pc),
            V->R->why ? V->R->why : "-");
  while (V->frame > 0 && !valone(V, pc)) { pc = VF->callpc; V->frame = VF->parent; }
  if (V->frame == 0 && VISMMBIN(GET_OPCODE(VF->code[pc]))) pc--;  /* (the operator) */
  for (g = V->frame, q = pc; g > 0; g = V->frames[g].parent) q = V->frames[g].callpc;
  vforgive(V); V->pc = pc; V->R->pc = q;
  vsettier1(V, q, V->frame == 0 && !real);
  for (l = VLOOP; l; l = V->loops[l].outer)
    if (V->loops[l].frame == 0 && !V->loops[l].mem) p = l;
  if (p < 0) {
    vcut(V, VTHISINSTR);
    if (V->frame == 0 && !real) return pc;
    return vtier1(V, pc) ? pc + 1 : -1;
  }
  return vreopen(V, p, PEEL_NONE, 0);  /* loops around it: once more */
}

/* The instruction at 'pc' of frame 'f' has failed: where to go on, or -1 */
static int vcured (VC *V, int f, int pc) {
  if (V->cure == CURE_LOOP) {
    int l = V->redo.loop, peel = V->redo.apart == l ? PEEL_NOW : -1, s = vreopen(V, l, peel, V->redo.bad);
    if (s >= 0 || V->cure == CURE_FULL) return s;
    f = V->frame; V->cure = CURE_NONE;  /* that loop has failed at its start */
    if (f > 0) { pc = VF->callpc; f = VF->parent; V->cure = CURE_T1; }
  }
  V->frame = f;
  return vrefused(V, pc);
}
