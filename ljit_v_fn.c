/*
** $Id: ljit_v_fn.c $
** The region compiler (ljit_v.h): closures that are not made
** See Copyright Notice in lua.h
**
** The closure of an OP_CLOSURE is a value without code (VO_FNEW): which function it
** is, and where its upvalues are ('VFn').  A call of it is inlined as that of any other
** function that is known.  A variable of a frame that is still there is read and
** written in the slot of that frame; when the frame has returned, only a value that
** never changes is known ('vforgood').  Exits make the closures that their slots have
** ('luaJ_h_real'), with upvalues that are open as long as those frames are there.
**   Where anything else needs the closure, as a store, a call that is not inlined or two
** ways that meet, its OP_CLOSURE is done as in tier 1, and the region is compiled again.
*/


#define FNOF(r)	(&V->fns[VI(r)->k])

/* may the closure that the instruction at 'pc' of frame 'f' puts into a register never be
   needed as one?  By what reads it first: not if that stores it, or returns it from the
   region */
static int vfncalled (const VC *V, int f, int pc) {
  const VFrame *F = &V->frames[f];
  int a = GETARG_A(F->code[pc]);
  while (++pc <= F->scan->end) {
    Instruction i = F->code[pc];
    OpCode op = GET_OPCODE(i);
    if (!(vuses(i) >> a & 1)) {
      if (vsets(i) >> a & 1) return 0;
    }
    else if (op == OP_MOVE) a = GETARG_A(i);
    else if (op != OP_RETURN1 && op != OP_RETURN) return op == OP_CALL || op == OP_TAILCALL || op == OP_TFORPREP;
    else return F->parent >= 0 && !F->mm && vfncalled(V, F->parent, F->callpc);
  }
  return 0;
}

/* the OP_CLOSURE at 'pc' of the current frame has to make its closure */
static int vfnist1 (const VC *V, int pc) {
  return V->R->nofns || vfact(V, VF->code + pc) != NULL || !vfncalled(V, V->frame, pc);
}

/* so it is from now on for that of 'r': the region begins again */
static void vfnreal (VC *V, VR r) {
  TR *R = V->R;
  TRVer *v = R->ver;
  if (vfact(V, FNOF(r)->pc) == NULL) {
    if (v->nfact < v->maxfact) {
      TRFact *f = &v->fact[v->nfact++];
      f->at = siteof(FNOF(r)->pc, AT_VALUE);
      f->failed = FAILED_AGAIN;
    }
    else R->nofns = 1;
  }
  R->again = 1;
  vfull(V, "v:closure");
}

/* is frame 'f' there, seen from the current one? */
static int vthere (const VC *V, int f) {
  int g;
  for (g = V->frame; g >= 0; g = V->frames[g].parent) if (g == f) return 1;
  return luaJ_mutated("t2.fn.there");
}

/* The variable that is upvalue 'j' of 'q', which OP_CLOSURE at 'pc' makes: the value that
   it has after this function, or 0.  Nobody else may have the variable, and nothing may
   see it before the function returns */
static VR vforgood (VC *V, int pc, const Proto *q, int j) {
  const Proto *p = VF->scan->p;
  OpCode next = GET_OPCODE(VF->code[pc + 1]);
  int s = q->upvalues[j].idx, k, l;
  VR v;
  if (V->frame == 0 || s == GETARG_A(VF->code[pc]) ||  /* (itself) */
      (next != OP_RETURN && next != OP_RETURN1 && next != OP_TAILCALL)) return 0;
  for (k = 0; k < p->sizep; k++)
    for (l = 0; l < p->p[k]->sizeupvalues; l++)
      if (p->p[k] != q && p->p[k]->upvalues[l].instack && p->p[k]->upvalues[l].idx == s) return 0;
  for (k = 0; k < q->sizep; k++)
    for (l = 0; l < q->p[k]->sizeupvalues; l++)
      if (!q->p[k]->upvalues[l].instack && q->p[k]->upvalues[l].idx == j) return 0;
  for (k = 0; k < q->sizecode; k++)
    if (GET_OPCODE(q->code[k]) == OP_SETUPVAL && GETARG_B(q->code[k]) == j) return 0;
  v = RDSLOT(VF->off + s);
  if (VISOBJ(v)) v = vreal(V, v);
  VDECIDED(v);
  return VI(v)->ty == TY_MIX || VI(v)->ty == TY_POS || VI(v)->ty > TY_NIL ? 0 : v;
}

/* the closure of the OP_CLOSURE at 'pc' */
VR vnewfn (VC *V, int pc) {
  const VFrame *F = VF;
  Proto *q = F->scan->p->p[GETARG_Bx(F->code[pc])];
  VFn *f = &V->fns[V->nfns];
  VR of = V->frame == 0 || F->self ? 0 : RDSLOT(VFUNC(F)), r;
  int j, n = q->sizeupvalues;
  LClosure *cl;  /* an example.  Its own variables are nil there */
  UpVal *none;
  if (vfnist1(V, pc) || V->nfns == VMAXFNS || n > VMAXUPS)
    return (VR)!fail(V->R, "v:closure");
  if ((cl = (LClosure *)tmem(V->R, (size_t)sizeLclosure(n))) == NULL ||
      (none = (UpVal *)tmem(V->R, sizeof(UpVal))) == NULL) return 1;
  none->v.p = &none->u.value; setnilvalue(none->v.p);
  cl->p = q; cl->nupvalues = cast_byte(n);
  for (j = 0; j < n; j++) {
    int at = q->upvalues[j].idx;
    f->up[j].frame = -1; f->up[j].at = at; f->up[j].v = of;
    f->up[j].guard = F->guard;
    cl->upvals[j] = none;
    if (q->upvalues[j].instack) {
      f->up[j].frame = V->frame; f->up[j].at = at + F->off;
      f->up[j].v = vforgood(V, pc, q, j);
      if (at + F->off >= VSETBITS) return (VR)!fail(V->R, "v:closure");
    }
    else {
      cl->upvals[j] = F->cl->upvals[at];
      if (of && VISFNEW(of)) f->up[j] = FNOF(of)->up[at];
      if (f->up[j].frame >= 0 && !vthere(V, f->up[j].frame))
        return (VR)!fail(V->R, "v:closure");
    }
  }
  if (V->R->why) return 1;
  f->pc = &F->code[pc]; f->p = q; f->n = n;
  r = append(V, VO_FNEW, TY_FN, 0, 0, 0, V->nfns++, V->st.block);
  V->example[r] = cl;
  return r;
}

/* does 'r' have a variable of the current frame from slot 's' on? */
static int vfnhas (const VC *V, VR r, int s) {
  int j;
  if (r == 0 || r == VDEAD || (r & VLAZY) || !VISFNEW(r)) return 0;
  for (j = 0; j < FNOF(r)->n; j++)
    if ((FNOF(r)->up[j].frame == V->frame && FNOF(r)->up[j].at >= s) ||
        vfnhas(V, FNOF(r)->up[j].v, s)) return 1;
  return 0;
}

/* the variables from slot 's' on end at the OP_CLOSE at 'pc': who has one of them after
   that gets real */
static void vfnsclosed (VC *V, int pc, int s) {
  VHeld h;
  int k;
  if (V->nfns == 0) return;
  vheld(V, &V->st, pc + 1, &h);
  for (k = 0; k < V->nobnames; k++)
    if (h.on[k] && vfnhas(V, V->st.s[k], s) && !luaJ_mutated("t2.fn.close")) {
      vfnreal(V, V->st.s[k]); return;
    }
}

/* 'r' goes on after the loop 'L': does it have a value of a turn, as the loop's index?
   ('vafter' only changes those in slots) */
void vfnafter (VC *V, const VLoop *L, VR r) {
  int j;
  if ((r & VLAZY) || r < L->nir || !VISFNEW(r)) return;
  for (j = 0; j < FNOF(r)->n; j++)
    if (FNOF(r)->up[j].frame >= 0 && !vthere(V, FNOF(r)->up[j].frame) &&
        !luaJ_mutated("t2.fn.after")) { vfnreal(V, r); return; }
}

/* are all closures only needed by exits? */
static int vfnsmade (VC *V) {
  VR r;
  for (r = V->chain[VO_FNEW]; r; r = VI(r)->prev) if (V->need[r] >= 2) vfnreal(V, r);
  return !V->R->again && V->R->why == NULL;
}

/* closure 'r' in the current exit, after what it needs */
static void vsnapfn (VC *V, VState *q, VR r, unsigned char *done) {
  const VFn *f = FNOF(r);
  VR v[VMAXUPS];
  int j;
  if (done[LUAJ_MAXOBJECTS + VI(r)->k]) return;
  done[LUAJ_MAXOBJECTS + VI(r)->k] = 1;
  for (j = 0; j < f->n; j++) {
    int there = f->up[j].frame >= 0 && vthere(V, f->up[j].frame);
    v[j] = there ? 0 : f->up[j].v;
    if (v[j]) vsnapob(V, q, v[j], done);
    else if (!there && f->up[j].frame >= 0) { vfnreal(V, r); return; }
  }
  if (V->nsnapslots >= VMAXSE - VMAXUPS - 2) { vfull(V, "v:exits"); return; }
  V->snapslots[V->nsnapslots].s = VS_OBJ; V->snapslots[V->nsnapslots++].v = r;
  for (j = 0; j < f->n; j++)
    if (v[j]) { V->snapslots[V->nsnapslots].s = (VR)j; V->snapslots[V->nsnapslots++].v = v[j]; }
}

/* the code that makes closure 'r' in slot 's'; the 'n' values 'e' are in those after it
   (see 'vobmake') */
static int vfnmake (VC *V, VR r, int s, const VSlot *e, int n, int top) {
  const VFn *f = FNOF(r);
  VTpl y;
  int j, k = 0;
  memset(&y, 0, sizeof(y));
  y.fn = f->p; y.top = top; y.n = f->n; y.id = -1 - s;
  for (j = 0; j < f->n; j++) {
    int isnew = (k < n && e[k].s == j);
    y.f[j].slot = isnew ? s + ++k : f->up[j].frame < 0 ? -1 : f->up[j].at;
    y.f[j].at = f->up[j].frame < 0 ? VUP_OF : isnew ? VUP_VALUE : VUP_SLOT;
    y.f[j].i = f->up[j].at;
  }
  return vtplitem(V, s, &y);
}
