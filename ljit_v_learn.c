/*
** $Id: ljit_v_learn.c $
** The region compiler (ljit_v.h): versions of a region: what types to expect, and what
** failed checks teach
** See Copyright Notice in lua.h
*/


#define MAXINHERIT	16

/* the value in slot 's' of the live frame, or NULL.  A closure that lacks its function or an
   upvalue, since memory was refused as it was made, may be left in a dead slot: it is no
   example of one */
static const TValue *frameval (TR *R, int s) {
  const TValue *o = s < R->L->stack_last.p - R->base ? s2v(R->base + s) : NULL;
  if (o && ttisLclosure(o)) {
    const LClosure *cl = clLvalue(o);
    if (cl->p == NULL || (cl->nupvalues > 0 && cl->upvals[cl->nupvalues - 1] == NULL))
      return &G(R->L)->nilvalue;
  }
  return o;
}

void freever (struct JitState *js, TRVer *v) {
  while (v->guards != NULL) {
    TRGuard *g = v->guards;
    v->guards = g->next;
    free(g);
  }
  while (v->tpls != NULL) {
    VTpl *d = v->tpls;
    v->tpls = d->next;
    free(d);
  }
  if (v->code) luaJ_codefree(js, v->code, v->size);
  free(v->checks);
  free(v);
}

static TRSite siteof (const Instruction *pc, int part) {
  TRSite a; a.pc = pc; a.part = part; return a;
}

static int samesite (TRSite a, TRSite b) { return a.pc == b.pc && a.part == b.part; }

static int samecheck (const TRCheck *a, const TRCheck *b) {
  return samesite(a->at, b->at) && a->slot == b->slot && a->expected == b->expected &&
         a->ty == b->ty;
}

/* the check 'c' failed for a CALL: was it of a function that is new there? */
static int newcallee (lua_State *L, TRVer *v, const TRGuard *g, const TRCheck *c) {
  const Instruction *i = c->at.pc;
  const TValue *o;
  const void *q;
  TRCallee *f, *e = v->callee + v->ncallee;
  int n = 0;
  if (i != g->pc) return 0;
  o = s2v(L->ci->func.p + 1 + g->slot + GETARG_A(*i));
  if (ttisLclosure(o)) { q = clLvalue(o)->p; luaJ_keepfn(L, clLvalue(o)); }
  else if (ttislcf(o) && (c->ty == TY_CFN || c->at.part == AT_OPERAND)) q = val_(o).p;
  else return 0;
  for (f = v->callee; f < e; f++)
    if (f->at == i) {
      if (f->f == q) return f->n++ < 4;  /* (it was collected) */
      n++;
    }
  if (n == MAXCALLEE) return 0;
  v->ncallee++;
  f->at = i; f->f = q; f->isc = ttislcf(o);
  return 1;
}

/* (the version 'v' to be) check 'c' failed; 'tag': what it saw, or -1; 'now': just now.  A fact
   only gets weaker: by a type of the value or a kind of check that is new, or else by a level;
   so each ends (FAILED_ALL: at once, tier 1 does the instruction then).  0: it is at the last one */
static int learn (lua_State *L, TRVer *v, const TRGuard *g, const TRCheck *c,
                  int tag, int now) {
  int bit = c->expected;
  int iscall = GET_OPCODE(*c->at.pc) == OP_CALL || GET_OPCODE(*c->at.pc) == OP_TAILCALL;
  TRFact *f;
  int isnew;
  if (iscall && c->at.part == AT_VALUE) {
    if (!now) return 0;  /* (which function was that?) */
    if (newcallee(L, v, g, c)) return 1;
  }
  else if (iscall && now && c->at.part == AT_OPERAND) (void)newcallee(L, v, g, c);
  for (f = v->fact; f < v->fact + v->nfact && !samesite(f->at, c->at); f++) ;
  if (f == v->fact + v->nfact) { v->nfact++; f->at = c->at; }
  if (c->ty) f->types |= 1 << c->ty;
  if (tag >= 0) f->tag = 0x100u | (uint32_t)tag;
  if (bit == FAILED_ALL || bit == FAILED_TURNS) { f->level = LEVEL_T1; return 1; }
  isnew = (tag >= 0 && vnewtype(f, tag) && c->at.part == AT_VALUE) | !(f->failed & bit);
  f->failed |= bit;
  return isnew || (f->level < LEVEL_T1 && ++f->level);
}

/* the check that 'g' just met, for 'learn' */
static void notefailed (CallInfo *ci, const TRGuard *g) {
  TRVer *v = g->v;
  int i, k = (int)g->r->failed;
  const TRCheck *c = &v->checks[k];
  for (i = 0; i < v->nfailed && v->failed[i].check != k; i++) ;
  if (i == v->nfailed)  /* (at another exit?) */
    for (i = 0; i < v->nfailed && !samecheck(&v->checks[v->failed[i].check], c); i++) ;
  if (i == MAXFAILED) v->failed[--i].n = 0;  /* (the last one is the newest) */
  else if (i == v->nfailed) v->nfailed++;
  v->failed[i].check = k; v->failed[i].n++;
  v->failed[i].tag = c->slot < 0 ? -1 : rawtt(s2v(ci->func.p + 1 + c->slot));
}

/* the first version 'v' of region 'r' begins with what other regions of the function
   learned about its items: 'n' facts, at most */
static void inherit (TRVer *v, const JitT2Ref *r, int n) {
  const JitT2Proto *o = r->owner;
  const Instruction *code = o->p->code;
  const TRFact *f, *e;
  TRFact *q;
  int i;
  for (i = 0; i < o->n; i++) {
    if (o->r[i].ver == NULL) continue;
    for (f = o->r[i].ver->fact, e = f + o->r[i].ver->nfact; f < e; f++) {
      const Instruction *at = f->at.pc;
      if (f->at.part != AT_VALUE || (uintptr_t)at < (uintptr_t)(code + r->head) ||
          (uintptr_t)at > (uintptr_t)(code + r->end)) continue;  /* (or of an inlined function) */
      if (GET_OPCODE(*at) != OP_GETTABLE && GET_OPCODE(*at) != OP_GETI &&
          GET_OPCODE(*at) != OP_SETTABLE && GET_OPCODE(*at) != OP_SETI &&
          GET_OPCODE(*at) != OP_CLOSURE) continue;
      for (q = v->fact; q < v->fact + v->nfact && !samesite(q->at, f->at); q++) ;
      if (q == v->fact + v->nfact) {
        if (v->nfact == n) return;
        *q = *f; v->nfact++;
      }
      else { q->failed |= f->failed; if (q->level < f->level) q->level = f->level; }
    }
  }
}

/* a version of region 'r' to be: the first one, or with the facts of the one that the
   guard 'g' is in and what failed there (all of it: that saves versions).  NULL:
   nothing new */
TRVer *newver (lua_State *L, const JitT2Ref *r, const TRGuard *g) {
  int i, news = 0, n = g ? g->v->nfact + g->v->nfailed : MAXINHERIT;
  size_t nfact = (size_t)(n + VMAXFNS), nc = g ? (size_t)(g->v->ncallee + g->v->nfailed) : 0;
  TRVer *v = (TRVer *)calloc(1, sizeof(TRVer) + nfact * sizeof(TRFact) + nc * sizeof(TRCallee));
  if (v == NULL) return NULL;
  v->maxfact = (int)nfact; v->callee = (TRCallee *)(void *)(v->fact + nfact);
  if (g == NULL) { inherit(v, r, n); return v; }
  memcpy(v->fact, g->v->fact, (size_t)g->v->nfact * sizeof(TRFact));
  memcpy(v->callee, g->v->callee, (size_t)g->v->ncallee * sizeof(TRCallee));
  v->nfact = g->v->nfact; v->ncallee = g->v->ncallee;
  for (i = 0; i < g->v->nfailed; i++) {
    const TRCheck *c = &g->v->checks[g->v->failed[i].check];
    int now = samecheck(c, &g->v->checks[g->r->failed]);
    if (now || g->v->failed[i].n > 1)
      news |= learn(L, v, g, c, g->v->failed[i].tag, now);
  }
  if (news) return v;
  free(v);
  return NULL;
}

/* the facts of the version get what compiling it found out: which closures have to be made if it
   begins again, or which types it goes by */
void settle (TR *R) {
  TRVer *v = R->ver;
  int k;
  if (!R->again) {
    for (k = 0; k < v->nfact; k++) v->fact[k].types |= R->goesby[k];
    return;
  }
  for (k = 0; k < R->nmade; k++) {
    TRFact *f = &v->fact[v->nfact];
    if (v->nfact == v->maxfact) { R->nofns = 1; return; }
    f->at = siteof(R->made[k], AT_VALUE); f->level = LEVEL_ANY;
    v->nfact++;
  }
}

/* what failed checks have taught there, or NULL */
static const TRFact *vfactat (const VC *V, TRSite at) {
  const TRFact *f = V->R->ver->fact, *e = f + V->R->ver->nfact;
  for (; f < e; f++) if (samesite(f->at, at)) return f;
  return NULL;
}

/* the same for what instruction 'pc' does or gives */
const TRFact *vfact (const VC *V, const Instruction *pc) {
  return vfactat(V, siteof(pc, AT_VALUE));
}

/* and which checks of that failed (FAILED_*) */
int vfailed (const VC *V, const Instruction *pc) {
  const TRFact *f = vfact(V, pc);
  return f ? f->failed : 0;
}

/* the type to expect when 'ty' was seen: a number of either type if a check for
   that one failed before */
static int vexpect (const TRFact *f, int ty) {
  return ISNUMTY(ty) && f != NULL && (f->failed & 1 << ty) ? TY_MIX : ty;
}

/* the frame of slot 's' at the exit 'sn', and where that frame is */
static const VFrame *vslotof (const VC *V, int sn, int s, int *pc) {
  const VFrame *F = &V->frames[V->snaps[sn].frame];
  *pc = V->snaps[sn].pc;
  for (; F->parent >= 0 && s < VFUNC(F); F = &V->frames[F->parent]) *pc = F->callpc;
  return F;
}

/* the site of the check of slot 's' at the exit 'sn' */
static TRSite vslotsite (const VC *V, int sn, int s) {
  int pc;
  const VFrame *F = vslotof(V, sn, s, &pc);
  return siteof(F->code + pc, s - F->off);
}

/* did the check fail again although it was changed?  Then the instruction runs as in
   tier 1, or nothing is taken for granted */
static int vnolearn (const TRFact *f) {
  int isval = f->at.part == AT_VALUE;
  if (f->at.part == AT_OPERAND) return 0;  /* ('vnotany') */
  if (isval && f->level < LEVEL_T1) switch (GET_OPCODE(*f->at.pc)) {
    case OP_SETTABLE: case OP_SETI:  /* (VO_SET takes all but nil and NaN) */
    case OP_GETFIELD: case OP_GETTABUP: case OP_SELF:  /* ('vanyfield') */
    case OP_GETTABLE: case OP_GETI:  /* ('vitem' gives a TY_WAYS) */
    case OP_SETFIELD: case OP_SETTABUP:  /* (one of any type, 'vnamed') */
    case OP_TFORCALL: case OP_TFORPREP: return 0;  /* ('ventries') */
    case OP_CALL:
      if (GET_OPCODE(f->at.pc[1]) == OP_TFORPREP) return 0;  /* ('veach') */
      break;
    default: break;
  }
  if (f->level > LEVEL_SEEN) return 1;
  return (f->failed & FAILED_NUM) && !(isval &&  /* (table.remove, 'vlimit') */
         (GET_OPCODE(*f->at.pc) == OP_CALL || GET_OPCODE(*f->at.pc) == OP_FORPREP));
}

/* the type that a slot has if it is no nil, when it had the types 'seen' and one of the
   first three is the only one beside nil; or 0 */
static int voptseen (int seen) {
  int ty;
  for (ty = TY_TAB; ty > 0 && seen != (1 << ty | 1 << TY_NIL); ty--) ;
  return ty;
}

/* the types (a bit each) that tier 1 saw the instruction at 'pc' of 'p' give */
static int vtier1saw (const Proto *p, int pc) {
  uint32_t m = luaJ_t1saw(p, pc);
  int b, types = 0;
  for (b = 0; m >> b; b++)
    if (m >> b & 1) {
      TValue u;
      settt_(&u, cast_byte(b == 20 || (b >= 4 && b <= 8) ? ctb(b) : b));
      types |= 1 << (ttisnil(&u) ? TY_NIL : vtypeof(&u));
    }
  return types;
}

/* the types that the current instruction gave: those in 'now', of what is there, and as far as
   tier 1 and checks tell.  (Not that tier 1 saw numbers: what gave integers and floats most often
   gives one of them here.)  The next version will know them all */
static int vtypesat (VC *V, int now) {
  const TRFact *f = VFACT;
  now |= vtier1saw(VF->scan->p, V->pc) & ~(1 << TY_INT | 1 << TY_FLT);
  if (f == NULL) return now;
  V->R->goesby[f - V->R->ver->fact] |= now;
  return now | f->types;
}

/* the types that slot 's' had in tier 1 at the exit 'sn', if an instruction just before
   gives its value; or else 0 */
static int vslotsaw (const VC *V, int sn, int s) {
  int k, pc;
  const VFrame *F = vslotof(V, sn, s, &pc);
  s -= F->off;
  for (k = pc - 1; k >= 0 && k > pc - 6; k--) {
    Instruction i = F->code[k];
    OpCode op = GET_OPCODE(i);
    if (testAMode(op) && GETARG_A(i) == s)
      return op == OP_CLOSURE ? 1 << TY_FN : vtier1saw(F->scan->p, k);
    if (op == OP_CALL && s > GETARG_A(i)) return 0;
    if (op == OP_SELF && s == GETARG_A(i) + 1) return 0;
    if (op == OP_JMP || VISCMP(op) || op == OP_FORPREP || op == OP_FORLOOP || op == OP_TFORLOOP ||
        op == OP_TFORCALL || op == OP_LOADNIL) return 0;
  }
  return 0;
}

/* slot 's' of the region's function, of which 'at' asks, holds the function or an argument of
   a call that runs: the type that the version before expected of it.  Or 0 */
static int vtypebefore (const VC *V, TRSite at, int s) {
  const TR *R = V->R;
  const TRVer *v = R->ref->ver;
  int k;
  if (s < R->call || at.part != s) return 0;
  for (k = 0; k < v->ncheck; k++)
    if (v->checks[k].slot == s && samesite(v->checks[k].at, at)) return v->checks[k].ty;
  return 0;
}

/* the type of a slot whose check failed before, as 'g' has it; the slot has 'o' now.  '*ex' and
   '*opt': as in 'vslottype' */
static int vtaught (const TRFact *g, const TValue *o, const void **ex, int *opt) {
  TValue u;  /* (what was there when it failed) */
  int ty;
  if (vnolearn(g)) return 0;
  settt_(&u, cast_byte(g->tag));
  if ((ty = *opt = voptseen(g->types)) != 0) settt_(&u, vtags[ty]);
  *ex = (o && rawtt(o) == rawtt(&u) && iscollectable(o)) ? gcvalue(o) : NULL;
  if (ty) return TY_OPT;
  ty = vtypeof(&u);  /* (what failed may have been left there by others) */
  return ISNUMTY(ty) && (g->failed >> ty & 1) ? TY_MIX : ty;
}

/* the type that is expected of slot 's' at the start of era 'e', and the object: as a
   failed check has taught ('*f'), as before it, or else as seen; 0: none.  TY_OPT: '*opt'
   or nil */
static int vslottype (const VC *V, int e, int s, const void **ex, const TRFact **f, int *opt) {
  TR *R = V->R;
  const TValue *o = frameval(R, s);  /* (an inlined function's: what a call of it left there; no
                                        dead objects, see 'traversethread') */
  VR r;
  int ty, saw;
  if (V->frame > 0 && s == VFUNC(VF)) {  /* (it is in there as long as the frame is) */
    *f = NULL; *ex = VF->cl;
    return TY_FN;
  }
  if ((*f = vfactat(V, vslotsite(V, V->eras[e].snap, s))) != NULL) return vtaught(*f, o, ex, opt);
  for (; (r = V->eras[e].old[s]) == 0 && e != 0; e = V->eras[e].up) ;
  if (r == 0 || r == VDEAD || VI(r)->ty == TY_WAYS) {
    *ex = NULL;
    if ((ty = vtypebefore(V, vslotsite(V, V->eras[e].snap, s), s)) != 0) return ty;
    ty = vtypeof(o);
    if (ty != 0 && (iscollectable(o) || ttislcf(o))) *ex = val_(o).p;
  }
  else {
    ty = VI(r)->ty;
    *ex = ty == TY_CFN && ISK(r) ? KPTR(r) : V->example[r];
    if (ty == TY_OPT) {
      ty = o && ttisnil(o) ? TY_NIL : VI(VI(r)->a)->ty; *ex = V->example[VI(r)->a];
    }
  }
  if (ty == TY_MIX) ty = (o && ttisinteger(o)) ? TY_INT : TY_FLT;
  if ((saw = vslotsaw(V, V->eras[e].snap, s)) == 0) return ty;
  if (saw == (1 << TY_INT | 1 << TY_FLT)) return TY_MIX;
  if ((*opt = voptseen(saw)) != 0) {
    if (ty != *opt) *ex = NULL;
    return TY_OPT;
  }
  if (!(saw & 1 << ty)) {  /* (what is there now is of another place) */
    for (ty = 1; !(saw & 1 << ty); ty++) ;
    *ex = NULL;
  }
  return ty;
}

/* 'r', of any type, goes to a new spare slot at the end of block 'b' */
static int vtospare (VC *V, VR r, int b) {
  int k = vnewspare(V, 1);
  if (k) vputspare(V, r, k, b);
  return k;
}

/* what the check 'i' is about */
TRCheck vcheckof (const VC *V, const VIns *i) {
  const Instruction *q = V->frames[i->from >> 24].code + (i->from & 0xffffff);
  int ty = i->ty == TY_MIX ? FAILED_NUM : ISNUMTY(i->ty) ? 1 << i->ty : FAILED_OTHER;
  TRCheck c;
  c.at = siteof(q, AT_VALUE); c.slot = -1; c.expected = FAILED_OTHER; c.ty = 0;
  switch (i->op) {
    case VO_SLOT: case VO_SLOTN: case VO_SLOTIS:
      c.at = vslotsite(V, i->exit, i->k); c.slot = (short)i->k;
      c.expected = (unsigned char)(i->op == VO_SLOT ? ty : FAILED_NUM);
      if (i->op == VO_SLOT) c.ty = i->ty;
      break;
    case VO_TMP: case VO_TMPIS:
      if (VI(i->a)->ty == TY_WAYS) c.at.part = AT_OPERAND;
      c.slot = (short)VTMPAT(V, i);
      c.expected = (unsigned char)(i->op == VO_TMP && (i->k & 3) == 1 ? FAILED_NUM : ty);
      if (VI(i->a)->op == VO_GET && VI(i->a)->c) c.expected = FAILED_PLACE;  /* (a field) */
      break;
    case VO_ATIS: case VO_ATTAG: c.slot = (short)V->top; c.expected = FAILED_PLACE; break;
    case VO_ITEMN: c.expected = FAILED_NUM; break;
    case VO_TAG: case VO_ALL: c.expected = (unsigned char)ty; break;
    case VO_IS: if (i->ty == TY_CFN) c.ty = TY_CFN; break;  /* (is it that function?) */
    case VO_LEADS: c.expected = FAILED_NUM; break;  /* (the class changed: as it is now) */
    case VO_GROW: case VO_GETA: case VO_KEY: case VO_NEXT: case VO_MTOF: case VO_RUN:
      c.expected = FAILED_PLACE; break;
    case VO_LID:
      if (GET_OPCODE(*q) >= OP_GETTABUP && GET_OPCODE(*q) <= OP_SELF)
        c.expected = FAILED_EARLY;  /* (see 'vfixed') */
      break;
    case VO_LIBX:
      if (i->k == VL_TOI && (GET_OPCODE(*q) == OP_GETTABLE || GET_OPCODE(*q) == OP_SETTABLE)) {
        c.at.part = AT_OPERAND; c.expected = FAILED_KEY;
      }
      break;
    default: break;
  }
  return c;
}

/* how often a guard of region 'r' fails before the region gets a version for it: the more
   code was made for the region, the longer, to learn from several of them at once; the first
   versions soon, as short programs have no others */
static uint64_t worthwhile (lua_State *L, const JitT2Ref *r) {
  uint64_t n = luaJ_moment(luaJ_threshold(L, 1), (r->failed + 1) << 32 | (unsigned)(r->end + r->nver));
  uint64_t k = (uint64_t)(r->nver < 4 ? r->nver : 4);
  uint64_t bycode = (n * r->size * k) >> 16;
  return bycode > n / 8 ? bycode : n / 8;
}

/* the register that counts the turns of region 'r', a 'for' loop; or -1 */
int vturnsat (const JitT2Ref *r) {
  Instruction i = r->owner->p->code[r->end];
  return r->fun ? -1 : GET_OPCODE(i) == OP_FORLOOP ? GETARG_A(i) :
         GET_OPCODE(i) == OP_TFORLOOP ? GETARG_A(i) + 3 : -1;
}

/* does the loop of guard 'g' leave its region there again and again, a few turns after the
   last time?  Each entry looks at all items that are left, so that this has to end; but a
   table that grows makes it do so after 1, 1, 2, 4, 8.. turns, and is worth it, as are loops of
   few turns */
static int everyturn (CallInfo *ci, TRGuard *g) {
  lua_Unsigned now = l_castS2U(s2v(ci->func.p + 1 + vturnsat(g->r))->value_.i);
  lua_Unsigned d = now - g->turn;
  if (GET_OPCODE(g->r->owner->p->code[g->r->end]) == OP_FORLOOP) d = 0u - d;  /* (it falls) */
  g->turn = now;
  g->nturn = (d - 1u < 16u) ? g->nturn + 1 : 0;
  return g->nturn >= 1000;
}

/* may the loop of region 'r' end before its last turn, by a jump or a return? */
static int endsearly (const JitT2Ref *r) {
  const Instruction *code = r->owner->p->code;
  int pc;
  for (pc = r->head; pc < r->end; pc++) {
    OpCode op = GET_OPCODE(code[pc]);
    if (op == OP_RETURN || op == OP_RETURN0 || op == OP_RETURN1 || op == OP_TAILCALL ||
        (op == OP_JMP && luaJ_target(code, pc) > r->end)) return 1;
  }
  return 0;
}

/* the turns since guard 'g' of a counted loop failed last, by the counter in the loop's register,
   which falls; in another run of the loop at least those that were left then, if they came */
static lua_Unsigned turnssince (CallInfo *ci, TRGuard *g) {
  const JitT2Ref *r = g->r;
  const TValue *o = s2v(ci->func.p + 1 + vturnsat(r));
  lua_Unsigned last = g->turn;
  if (vturnsat(r) < 0 || GET_OPCODE(r->owner->p->code[r->end]) != OP_FORLOOP ||
      !ttisinteger(o)) return 0;  /* (a loop over floats has no counter) */
  g->turn = l_castS2U(ivalue(o));
  return last > g->turn ? last - g->turn : endsearly(r) ? 0 : last;
}

/* a check failed (all registers are in their slots); it goes on in tier 1.  When it keeps
   failing, the region gets a version for what was seen, which is entered from now on */
void luaJ_h_trdeopt (lua_State *L, CallInfo *ci, TRGuard *g) {
  JitT2Ref *r = g->r;
  int often = (g->v->checks[r->failed].expected == FAILED_TURNS);
  r->ndeopt++;
  VPROGRESS(ci, g);
  if (g->tried || (often && !everyturn(ci, g))) return;
  notefailed(ci, g);
  if (!often && !g->v->looksahead) g->nturn += turnssince(ci, g);
  if (++g->n < worthwhile(L, r) || g->n * 32 < r->nentry || r->state != T2S_ON ||
      r->size >= (size_t)LUAJ_MAXVERSIONS << 10) return;
  if (!often && g->nturn / 32 >= g->n) {  /* rare: what helps would slow all turns down */
    g->n = 0; g->nturn = 0;
    return;
  }
  g->tried = 1;
  if (!luaJ_t2_compile(L, ci, r, g) && r->full) {  /* (it was not tried) */
    g->tried = 0; g->n = 0;
  }
}

void luaJ_tr_free (struct JitState *js, JitT2Ref *r) {
  while (r->ver != NULL) {
    TRVer *v = r->ver;
    r->ver = v->next;
    freever(js, v);
  }
}
