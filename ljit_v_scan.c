/*
** $Id: ljit_v_scan.c $
** The region compiler (ljit_v.h): what the bytecode of a region reads, writes and jumps to
** See Copyright Notice in lua.h
*/


#define VSPAN(a,n)	((VSBIT(n) - 1) << (a))

/* the registers that 'i' reads */
static VSet vuses (Instruction i) {
  OpCode op = GET_OPCODE(i);
  int a = GETARG_A(i), b = getarg(i, POS_B, SIZE_B), c = getarg(i, POS_C, SIZE_C);
  VSet rc = GETARG_k(i) || c >= VSLOTS ? 0 : VSBIT(c);  /* (C may be no register) */
  switch (op) {
    case OP_CALL: case OP_TAILCALL: return b ? VSPAN(a, b) : VSFROM(a);
    case OP_RETURN: return b ? VSPAN(a, b - 1) : VSFROM(a);
    case OP_CONCAT: return VSPAN(a, b);
    case OP_SETLIST: return GETARG_vB(i) ? VSPAN(a, GETARG_vB(i) + 1) : VSFROM(a);
    case OP_FORPREP: case OP_FORLOOP: return VSPAN(a, 3);
    case OP_TFORPREP: case OP_TFORCALL: return VSPAN(a, 4);
    case OP_TFORLOOP: return VSBIT(a + 3);
    case OP_RETURN1: case OP_TBC: case OP_ERRNNIL: return VSBIT(a);
    case OP_GETVARG: case OP_GETTABLE: return VSBIT(b) | VSBIT(c);
    case OP_SETTABUP: return rc;
    case OP_SETTABLE: return VSBIT(a) | VSBIT(b) | rc;
    case OP_SETI: case OP_SETFIELD: return VSBIT(a) | rc;
    case OP_EQ: case OP_LT: case OP_LE: return VSBIT(a) | VSBIT(b);
    case OP_MOVE: case OP_GETI: case OP_GETFIELD: case OP_SELF: case OP_TESTSET:
    case OP_UNM: case OP_BNOT: case OP_NOT: case OP_LEN: return VSBIT(b);
    case OP_JMP: case OP_RETURN0: case OP_LOADI: case OP_LOADF: case OP_LOADK:
    case OP_LOADKX: case OP_LOADFALSE: case OP_LFALSESKIP: case OP_LOADTRUE:
    case OP_LOADNIL: case OP_GETUPVAL: case OP_GETTABUP: case OP_NEWTABLE:
    case OP_CLOSURE: case OP_CLOSE: case OP_VARARG: case OP_VARARGPREP:
    case OP_EXTRAARG: case OP_MMBIN: case OP_MMBINI: case OP_MMBINK: return 0;
    default: break;
  }
  if (op >= OP_ADDI && op <= OP_SHR) return VSBIT(b) | (op >= OP_ADD ? VSBIT(c) : 0);
  return testAMode(op) ? 0 : VSBIT(a);
}

/* the slots that have a new value, or none, after 'i' */
VSet vsets (Instruction i) {
  OpCode op = GET_OPCODE(i);
  int a = GETARG_A(i);
  switch (op) {
    case OP_CALL: case OP_TAILCALL: case OP_CONCAT: return VSFROM(a);
    case OP_VARARG: return GETARG_C(i) ? VSPAN(a, GETARG_C(i) - 1) : VSFROM(a);
    case OP_TFORPREP: return VSPAN(a + 2, 2);
    case OP_TFORCALL: return VSFROM(a + 2);
    case OP_TFORLOOP: return 0;
    case OP_LOADNIL: return VSPAN(a, GETARG_B(i) + 1);
    case OP_SELF: return VSPAN(a, 2);
    case OP_FORPREP: case OP_FORLOOP: return VSPAN(a, 3);
    default: return testAMode(op) ? VSBIT(a) : 0;
  }
}

/* does 'i', of 'p', read or change register 'r'?  (Yes, if 'p' has too many of them) */
int luaJ_touches (const Proto *p, Instruction i, int r) {
  return p->maxstacksize > VSLOTS || ((vuses(i) | vsets(i)) >> r & 1);
}

/* the ways on from 'pc' */
static int vsuccs (const Instruction *code, int pc, int *t) {
  OpCode op = GET_OPCODE(code[pc]);
  int to = luaJ_target(code, pc);
  if (VISLAST(op)) return 0;
  t[0] = pc + 1;
  if (op == OP_LFALSESKIP || VISCMP(op)) to = pc + 2;  /* (the JMP is next) */
  if (to < 0) return 1;
  if (op == OP_JMP || op == OP_TFORPREP || op == OP_LFALSESKIP) { t[0] = to; return 1; }
  t[1] = to;
  return 2;
}

/* Without debug information nobody knows how many variables there are, only how many there
   can be: what an instruction sets may be one.  A call, a new table, a closure and a loop
   stand above all of them.  Those at 'i' */
static int vatmost (Instruction i, int n) {
  int a = GETARG_A(i);
  switch (GET_OPCODE(i)) {
    case OP_CALL: case OP_TAILCALL: case OP_SELF: case OP_NEWTABLE: case OP_CLOSURE:
    case OP_CONCAT: case OP_FORPREP: case OP_TFORPREP: break;
    case OP_FORLOOP: a += 3; break;
    case OP_TFORCALL: a += 3 + GETARG_C(i); break;
    default: return n;
  }
  return a < n ? a : n;
}

/* and after the one at 'pc', with 'n' before it */
static int vnextmost (const Instruction *code, int pc, int n) {
  Instruction i = code[pc];
  int to = GETARG_A(i);
  n = vatmost(i, n);
  switch (GET_OPCODE(i)) {
    case OP_CALL: case OP_VARARG: to += GETARG_C(i) - 1; break;
    case OP_TFORCALL: return to + 3 + GETARG_C(i);
    case OP_TFORLOOP: return to + 3;  /* (up to its CLOSE) */
    case OP_TAILCALL: case OP_FORLOOP: return to;
    case OP_CONCAT: to++; break;
    case OP_TFORPREP: to += 3 + GETARG_C(code[luaJ_target(code, pc)]); break;
    default: for (to = n; vsets(i) >> to; to++) ;
  }
  return to > n ? to : n;
}

/* the parameters, and the table of the extra arguments */
#define VPARAMS(p)	((p)->numparams + (((p)->flag & (PF_VAHID | PF_VATAB)) != 0))

/* the number of variables at 'pc' */
static int vnlocal (const Proto *p, int pc) {
  int k, n = 0;
  if (p->sizelineinfo == 0) {
    for (k = 0, n = VPARAMS(p); k < pc; k++) n = vnextmost(p->code, k, n);
    return n;
  }
  for (k = 0; k < p->sizelocvars && p->locvars[k].startpc <= pc; k++)
    n += p->locvars[k].endpc > pc;
  return n;
}

/* the slots of the variables at 'pc', and those of a loop that ends there */
static VSet vlocals (const VScan *S, int pc) {
  const Proto *p = S->p;
  OpCode op = pc < p->sizecode ? GET_OPCODE(p->code[pc]) : OP_RETURN0;
  int n = (pc >= S->head && pc <= S->end + 1) ? S->nlocal[pc - S->head] : vnlocal(p, pc);
  if (op == OP_FORLOOP || op == OP_TFORCALL)
    n = GETARG_A(p->code[pc]) + (op == OP_FORLOOP ? 3 : 4);
  return VSBIT(n) - 1;
}

/* can the loop from 'pc' to 'e' be left in the middle? */
static int vleft (const Instruction *code, int pc, int e) {
  int h = pc, t[2], n;
  for (; pc < e; pc++) {
    if ((n = vsuccs(code, pc, t)) == 0) return 1;
    while (n-- > 0) if (t[n] < h || t[n] > e) return 1;
  }
  return 0;
}

/* the index of 'pc' in the arrays of the scan 'S' */
#define AT(pc)	((pc) - S->head)

/* Does the call at 'pc' call the running closure 'cl'?  That is a guess, by the upvalue
   that its function comes from */
static int vselfcall (const LClosure *cl, int pc) {
  const Instruction *code = cl->p->code;
  int a = GETARG_A(code[pc]), k = pc - 1;
  const TValue *o;
  while (k > 0 && !(vsets(code[k]) >> a & 1)) k--;
  if (k < 0 || GET_OPCODE(code[k]) != OP_GETUPVAL) return 0;
  o = cl->upvals[GETARG_B(code[k])]->v.p;
  return ttisLclosure(o) && clLvalue(o) == cl;
}

/* is it one in the place of a return that can be a turn of a loop? */
static int vselftail (const LClosure *cl, int pc) {
  Instruction i = cl->p->code[pc];
  if (GET_OPCODE(i) != OP_TAILCALL ||
      TESTARG_k(i)) return 0;  /* (it closes variables) */
  if (GETARG_B(i) == 0 && GET_OPCODE(cl->p->code[pc - 1]) == OP_CALL && vselfcall(cl, pc - 1))
    return 0;  /* (a real call left its arguments open) */
  return vselfcall(cl, pc);
}

/* the loop whose turns begin at 'head': a 'for', or another one.  Or -1 */
int vrowof (const VScan *S, int head, int isfor) {
  int k = S->row[AT(head)];
  while (k < S->nrows && S->rows[k].head == head && S->rows[k].isfor != isfor) k++;
  return k < S->nrows && S->rows[k].head == head ? k : -1;
}

/* does a loop that comes back begin at 'pc'? */
int vbegins (const VScan *S, int pc) {
  int k = S->row[AT(pc)];
  return k < S->nrows && S->rows[k].head == pc && S->rows[k].end != NOEND;
}

/* a loop more */
static void vaddrow (VScan *S, int head, int end, int isfor) {
  int k = S->nrows++;
  for (; k > 0 && (S->rows[k - 1].head > head ||
                   (S->rows[k - 1].head == head && S->rows[k - 1].end < end)); k--)
    S->rows[k] = S->rows[k - 1];
  memset(&S->rows[k], 0, sizeof(VRow));
  S->rows[k].head = head; S->rows[k].end = end; S->rows[k].isfor = isfor;
}

/* finds the loops: 1.  0: they are not nested */
static int vloops (VScan *S) {
  const Instruction *code = S->p->code;
  int pc, j, k, t[2];
  for (pc = S->end; pc >= S->head; pc--) {  /* (the last jump to a head is its loop's end) */
    OpCode op = GET_OPCODE(code[pc]);
    int isfor = (op == OP_FORLOOP || op == OP_TFORLOOP);
    for (j = vsuccs(code, pc, t); j-- > 0; ) {
      if (t[j] > pc || t[j] < S->head) continue;  /* (one around the region) */
      for (k = 0; k < S->nrows && (S->rows[k].head != t[j] || S->rows[k].isfor != isfor); k++) ;
      if (k == S->nrows) vaddrow(S, t[j], pc, isfor);
    }
  }
  for (pc = S->head; S->nrows && pc <= S->end; pc++) {  /* does a 'goto' enter one in the
                                                           middle? */
    if (GET_OPCODE(code[pc]) == OP_TFORPREP) continue;  /* (to its end) */
    for (j = vsuccs(code, pc, t); j-- > 0; )
      for (k = 0; t[j] > pc + 1 && k < S->nrows && S->rows[k].head < t[j]; k++)
        if (S->rows[k].head > pc && S->rows[k].end >= t[j]) return 0;
  }
  return 1;
}

/* finds those calls in the region's function: 'S->self' and 'S->again' */
static void vselfloop (VScan *S, const LClosure *cl) {
  const Proto *p = S->p;
  int pc, j, t[2];
  if ((p->flag & PF_VATAB) || (S->nrows > 0 && S->rows[0].head == S->head)) return;
  for (pc = S->end; pc >= S->head; pc--) {
    unsigned char on = (unsigned char)vselftail(cl, pc);
    S->self |= on;
    for (j = vsuccs(p->code, pc, t); j-- > 0; ) on |= t[j] <= pc || S->again[AT(t[j])];
    S->again[AT(pc)] = on;
  }
  if (S->self) vaddrow(S, S->head, S->end + 1, 0);
}

/* and each 'for' that has no end here; then 'row' */
static void vindex (VScan *S) {
  const Instruction *code = S->p->code;
  int pc, k, n;
  for (pc = S->head; pc <= S->end; pc++) {
    if (GET_OPCODE(code[pc]) != OP_FORPREP && GET_OPCODE(code[pc]) != OP_TFORPREP) continue;
    for (k = 0; k < S->nrows && (S->rows[k].head != pc + 1 || !S->rows[k].isfor); k++) ;
    if (k == S->nrows) vaddrow(S, pc + 1, NOEND, 1);
  }
  for (n = 0, pc = S->head; pc <= S->end + 1; pc++) {
    while (n < S->nrows && S->rows[n].head < pc) n++;
    S->row[AT(pc)] = n;
  }
}

/* the kind of memory of the fields 'key', a name or an object: one of its own, as long as
   there are any left */
int vfieldkind (VC *V, const void *key) {
  int n = 64 - VK_FIELD0, i = VK_FIELD0 + (int)(((uintptr_t)key >> 4) % (unsigned)n), j;
  for (j = 0; j < n; j++) {
    if (V->names[i].key == NULL) V->names[i].key = key;
    if (V->names[i].key == key) break;
    if (++i == 64) i = VK_FIELD0;
  }
  return i;
}

/* the kinds of memory that 'i' changes */
static uint64_t vstores (VC *V, const Proto *p, Instruction i) {
  switch (GET_OPCODE(i)) {
    case OP_SETTABLE: case OP_SETI: return 3 | VBIT(VK_NUM);
    case OP_SETUPVAL: return (uint64_t)7 << VK_UPV(1) | VBIT(VK_UPNUM);
    case OP_SETFIELD: case OP_SETTABUP:
      return VBIT(vfieldkind(V, tsvalue(&p->k[GETARG_B(i)])));
    default: return 0;
  }
}

/* what loops write, inner ones first.  0: they are not nested */
static int vwrites (VC *V, VScan *S) {
  const Instruction *code = S->p->code;
  int k, i, j;
  for (k = S->nrows - 1; k >= 0; k--) {
    VRow *w = &S->rows[k];
    int end = w->end;
    if (end > S->end) { end = S->end; w->set = VSBIT(S->p->numparams) - 1; }
    for (i = k + 1, j = w->head; j <= end; j++) {
      while (i < S->nrows && (S->rows[i].head < j || S->rows[i].end == NOEND)) i++;
      if (i < S->nrows && S->rows[i].head == j) {
        if (S->rows[i].end > end) return 0;
        w->set |= S->rows[i].set; w->kill |= S->rows[i].kill;
        j = S->rows[i].end;  /* (that instruction counts here, too: OP_FORLOOP) */
      }
      w->set |= vsets(code[j]); w->kill |= vstores(V, S->p, code[j]);
    }
  }
  return 1;
}

/* how many variables there are at each pc */
static void vcountlocals (VScan *S) {
  const Proto *p = S->p;
  int pc, j, n;
  if (p->sizelineinfo == 0) {
    for (n = vnlocal(p, S->head), pc = S->head; pc <= S->end + 1; pc++) {
      if (vbegins(S, pc))  /* (those at the start of a loop are there in all of it) */
        for (j = pc; j <= S->rows[S->row[AT(pc)]].end && j <= S->end; j++)
          n = vatmost(p->code[j], n);
      S->nlocal[AT(pc)] = (unsigned char)n;
      if (pc <= S->end) n = vnextmost(p->code, pc, n);
    }
    return;
  }
  for (j = 0; j < p->sizelocvars && p->locvars[j].startpc <= S->end + 1; j++) {
    int from = p->locvars[j].startpc, end = p->locvars[j].endpc;
    if (end <= S->head || end <= from) continue;
    S->nlocal[from < S->head ? 0 : AT(from)]++;
    if (end <= S->end + 1) S->nlocal[AT(end)]--;
  }
  for (pc = S->head + 1; pc <= S->end + 1; pc++)
    S->nlocal[AT(pc)] = (unsigned char)(S->nlocal[AT(pc)] + S->nlocal[AT(pc) - 1]);
}

/* the slots that are read from 'pc' on, or are variables that can be seen there (loops are
   no parts of expressions: at one around the region nothing else is read) */
static VSet vliveat (const VScan *S, int pc) {
  return pc >= S->head && pc <= S->end ? S->live[pc - S->head] : vlocals(S, pc);
}

/* the same, by what is known of the ways on from there */
static VSet vlivebefore (const VScan *S, int pc) {
  int t[2], j = vsuccs(S->p->code, pc, t);
  Instruction i = S->p->code[pc];
  OpCode op = GET_OPCODE(i);
  VSet u = 0, set = vsets(i);
  while (j-- > 0) {
    VSet w = vliveat(S, t[j]);
    if (op == OP_FORLOOP || op == OP_FORPREP) u |= w;
    else if (op == OP_TESTSET && t[j] == pc + 2)
      u |= w;  /* (it sets its slot only when it jumps) */
    else u |= w & ~set;
  }
  if ((op == OP_RETURN || op == OP_TAILCALL) && TESTARG_k(i))
    u |= vlocals(S, pc);  /* upvalues of others */
  return u | vuses(i);
}

/* the slots that are read later, or are variables that can be seen */
static void vliveness (VScan *S) {
  const Instruction *code = S->p->code;
  int pc, again;
  for (pc = S->head; pc <= S->end + 1; pc++) S->live[AT(pc)] = vlocals(S, pc);
  do {
    again = 0;
    for (pc = S->end; pc >= S->head; pc--) {
      VSet u = vlivebefore(S, pc), *live = &S->live[AT(pc)];
      OpCode op = GET_OPCODE(code[pc]);
      if (S->p->sizelineinfo == 0)  /* (what is taken for a variable later may be none here) */
        u &= vlocals(S, pc) | vuses(code[pc]);
      if (VISLAST(op) && op != OP_TAILCALL)
        *live = u;  /* (variables end here, but C functions called so still see them) */
      else if (u & ~*live) {
        *live |= u;
        again |= vbegins(S, pc);
      }
    }
  } while (again);
}

/* what the pcs 'h' to 'e' of 'p' do.  What cannot be compiled is found out only when a way
   leads there */
const VScan *vscan (VC *V, const Proto *p, int h, int e) {
  TR *R = V->R;
  VScan *S;
  size_t n = (size_t)(e - h) + 2, nrows = 1;  /* (and what comes after it) */
  int j;
  for (j = 0; j < V->nscans; j++)
    if (V->scans[j].p == p && V->scans[j].head == h && V->scans[j].end == e) return &V->scans[j];
  if (p->maxstacksize > VSLOTS - 4 ||
      (int)n > luaJ_t2_stats(G(R->L)->jit)->max.region + 1 || V->nscans >= VMAXFR) {
    R->why = "v:size"; return NULL;
  }
  S = &V->scans[V->nscans];
  S->p = p; S->head = h; S->end = e;
  S->live = (VSet *)tmem(R, n * sizeof(VSet));
  S->row = (int *)tmem(R, n * sizeof(int));
  S->nlocal = (unsigned char *)tmem(R, 2 * n);
  for (j = h; j <= e; j++) {
    OpCode op = GET_OPCODE(p->code[j]);
    nrows += (op == OP_JMP && GETARG_sJ(p->code[j]) < 0) || (op >= OP_FORLOOP && op <= OP_TFORLOOP);
  }
  S->rows = (VRow *)tmem(R, nrows * sizeof(VRow));
  if (!S->live || !S->row || !S->nlocal || !S->rows) return NULL;
  S->again = S->nlocal + n; S->self = S->nrows = 0;
  if (!vloops(S)) { R->why = "v:loops"; return NULL; }
  if (V->nscans == 0 && R->ref->fun) vselfloop(S, R->cl);
  vindex(S);
  if (!vwrites(V, S)) { R->why = "v:loops"; return NULL; }
  vcountlocals(S);
  vliveness(S);
  V->nscans++;
  return S;
}

/* 'on' is that of register 0: 1 for those in 'l' */
static void vmarks (unsigned char *on, VSet l) {
  uint64_t w = (uint64_t)l;
  for (;; w = (uint64_t)(l >>= 64), on += 64) {
    for (; w != 0; w &= w - 1) on[__builtin_ctzll(w)] = 1;
    if (l >> 64 == 0) return;
  }
}

/* 'on': the slots of all frames up to V->top that must have their values at 'pc' of the frame,
   in the state 'q'.  What is seen as a variable but has none ('VDEAD') is not read there */
static void vlive (const VC *V, const VState *q, int pc, unsigned char *on) {
  const VFrame *F = VF;
  int end = q->open && q->open != VOPENMEM ? VOPENEND(q->open) - F->off : F->scan->p->maxstacksize;
  int s;
  memset(on, 0, (size_t)V->top);
  vmarks(on + F->off, vliveat(F->scan, pc) & (VSBIT(end) - 1));
  if (pc < F->scan->head || pc > F->scan->end)
    for (s = F->off; s < F->off + end; s++) if (q->s[s].raw == VDEAD) on[s] = 0;
  for (; F->parent >= 0; F = &V->frames[F->parent]) {  /* and those around it, after the call */
    const VFrame *P = &V->frames[F->parent];
    int f = VFUNC(F);
    vmarks(on + P->off, (vliveat(P->scan, F->callpc + 1) | vlocals(P->scan, F->callpc)) &
                        ~VSFROM(f - P->off));
    if (F->result < f && q->s[F->result].raw == VDEAD) on[F->result] = 0;
    memset(on + f, 1, (size_t)(F->off - f));  /* (its function, and the extra arguments) */
    if (F->pcall == 1 && F->by != BY_PCALL)  /* what 'luaJ_h_pushpcall' finds before it */
      memset(on + VCFUNC(F), 1, (size_t)(f - VCFUNC(F)));
  }
}
