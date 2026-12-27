/*
** $Id: ljit_gen.h $
** Copy-and-patch JIT: the stencils of a program that has them as C functions
** (miniqlua.h), made ready when the first state with a JIT is created
** See Copyright Notice in lua.h
**
** Included by ljit.c, in the place of ljit_stencils.h's tables; does what ljitgen.lua
** does for the build.  The stencils are functions in the section 'ljit_text', and
** 'ljit_list' has their names.  Their holes are found in three ways:
** - an 'asm' that has one notes the place in the section 'ljit_holes' (JIT_HOLEHERE);
** - a jump, a call or an address that is PC-relative: by where it leads.  The code
**   and data holes are places in the section 'ljit_marks', MARKSIZE bytes each;
** - (x86-64) JIT_MAGIC: a constant that no code has, in a displacement.
** What the machine's header provides ('#if defined(ljit_c)'):
**   jit_arch_decode(p, x): the instruction at 'p' (JitIns), or 0: unknown
**   jit_arch_brsize(x,lng), jit_arch_brfits(x,d), jit_arch_brencode(to,x,lng,d):
**     size, reach and code of a branch
*/

#ifndef ljit_gen_h
#define ljit_gen_h

typedef struct JitSource { JitCont code; const char *name; } JitSource;
typedef struct JitHoleNote {
  int32_t place;  /* from here */
  int16_t hole;
  uint8_t kind;
  int8_t addend;
} JitHoleNote;

extern JIT_HIDDEN const JitSource __start_ljit_list[], __stop_ljit_list[];
extern JIT_HIDDEN const JitHoleNote __start_ljit_holes[], __stop_ljit_holes[];
extern JIT_HIDDEN const unsigned char __start_ljit_text[], __stop_ljit_text[],
                                      __start_ljit_marks[], __stop_ljit_marks[];

#define MARKSIZE	256
#define GEN_MAXINS	1200
#define GEN_MAXABS	250  /* C functions and constants */

static const char *jit_stencil_names[JIT_MAXSTENCILS];
static uint64_t jit_namehash[JIT_MAXSTENCILS];
#define JIT_NAMEBITS	15
static uint16_t jit_byname[1 << JIT_NAMEBITS];
static JitStencil *jit_stencils;
static unsigned char *gen_code;
static JitReloc *gen_rel;
LUAI_DDEF const unsigned char *luaJ_stcode;
LUAI_DDEF const JitReloc *luaJ_strel;
static void *jit_helper_addr[GEN_MAXABS + 1];
static int jit_nhelpers;
#define JIT_NHELPERS	jit_nhelpers
#define jit_stname(i)	(jit_stencil_names[i])

/* an instruction of the new code */
typedef struct GenIns {
  JitIns x;
  int to;        /* a branch: the instruction there, or -1 */
  int at;        /* place in the code */
  uint8_t lng, cold;
} GenIns;

typedef struct Gen {
  GenIns i[GEN_MAXINS];
  int n;
  const unsigned char *todo[GEN_MAXINS];  /* where the cold part goes on */
  int ntodo;
} Gen;


static int gen_find (const Gen *g, const unsigned char *p) {
  int k;
  for (k = 0; k < g->n; k++) if (g->i[k].x.src == p) return k;
  return -1;
}

static int gen_inside (const unsigned char *p) {
  return p >= __start_ljit_text && p < __stop_ljit_text;
}

/* the code hole at 'p', or -1 */
static int gen_hole (const unsigned char *p) {
  if (p < __start_ljit_marks || p >= __stop_ljit_marks) return -1;
  return (int)((p - __start_ljit_marks) / MARKSIZE);
}

/* where a jump to 'p' ends: jumps to jumps are not needed */
static const unsigned char *gen_thread (const unsigned char *p) {
  JitIns x;
  int k;
  for (k = 0; k < 20 && gen_inside(p) && jit_arch_decode(p, &x) && x.br == 1; k++) p = x.dst;
  return p;
}

/* does the block at 'p' call, have a frame, or leave? */
static int gen_slow (const unsigned char *p) {
  JitIns x;
  if (!gen_inside(p)) return 0;
  for (;; p += x.len) {
    if (!jit_arch_decode(p, &x) || x.slow) return 1;
    if (x.br == 1) {
      int h = gen_hole(gen_thread(x.dst));
      return (h >= JIT_HOLE_X0 && h <= JIT_HOLE_XT) || (h < 0 && !gen_inside(x.dst));
    }
    if (x.br || x.term) return 0;
  }
}

/* the code from 'p' on, as it runs, until a jump away */
static int gen_trace (Gen *g, const unsigned char *p, int cold) {
  int slow = 0;  /* this block is */
  for (;;) {
    GenIns *i = &g->i[g->n];
    if (g->n + 1 >= GEN_MAXINS) return 0;
    p = gen_thread(p);
    if (!gen_inside(p) || gen_find(g, p) >= 0) break;
    if (!jit_arch_decode(p, &i->x) || i->x.bad) return 0;
    i->cold = (uint8_t)cold;
    g->n++;
    slow |= i->x.slow;
    p += i->x.len;
    if (i->x.term) return 1;
    if (i->x.br == 2) {
      const unsigned char *d = i->x.dst = gen_thread(i->x.dst);
      if (!cold && !slow && gen_slow(gen_thread(p))) {  /* the rare case goes away */
        const unsigned char *next = gen_thread(p);
        if (!gen_inside(d) || gen_slow(d) || gen_find(g, d) >= 0) { p = next; cold = 2; break; }
        jit_arch_brinvert(&i->x);
        i->x.dst = next; p = d; d = next;
      }
      if (gen_inside(d)) {
        if (g->ntodo >= GEN_MAXINS) return 0;
        g->todo[g->ntodo++] = d;
      }
      slow = 0;
    }
  }
  /* a jump to 'p' */
  memset(&g->i[g->n].x, 0, sizeof(JitIns));
  g->i[g->n].x.br = 1; g->i[g->n].x.dst = p;
  g->i[g->n].cold = (cold == 1);
  if (cold == 2) {
    if (g->ntodo >= GEN_MAXINS) return 0;
    if (gen_inside(p)) g->todo[g->ntodo++] = p;
  }
  g->n++;
  return 1;
}


static int gen_addrel (JitStencil *s, JitReloc *r, int at, int kind, int target, int id, int64_t add) {
  if (s->nrel == 255 || at > 0xffff || add != (int16_t)add) return 0;
  r += s->nrel++;
  r->offset = (uint16_t)at; r->kind = (uint8_t)kind; r->target = (uint8_t)target;
  r->id = (int16_t)id; r->addend = (int16_t)add;
  return 1;
}

/* a relocation of kind 'kind' at 'at' that leads to 'p' + 'bias' */
static int gen_leads (JitStencil *s, JitReloc *r, int at, int kind, const unsigned char *p, int bias) {
  int h = gen_hole(p);
  if (h >= 0)
    return gen_addrel(s, r, at, kind, JIT_T_HOLE, h,
                      bias + (p - __start_ljit_marks) - (h * MARKSIZE + 128));
  for (h = 0; h < jit_nhelpers && jit_helper_addr[h] != (const void *)p; h++) ;
  if (h == jit_nhelpers) {
    if (h == GEN_MAXABS) return 0;
    jit_helper_addr[jit_nhelpers++] = (void *)(uintptr_t)p;
  }
  return gen_addrel(s, r, at, kind, JIT_T_HELPER, h, bias);
}

/* the first note at 'p' or behind */
static const JitHoleNote *gen_note (const unsigned char *p) {
  const JitHoleNote *a = __start_ljit_holes, *b = __stop_ljit_holes;
  while (a < b) {
    const JitHoleNote *m = a + (b - a) / 2;
    if ((const unsigned char *)m + m->place < p) a = m + 1;
    else b = m;
  }
  return a;
}

static int gen_relcmp (const void *a, const void *b) {
  const JitReloc *x = (const JitReloc *)a, *y = (const JitReloc *)b;
  int i = x->target == JIT_T_HOLE ? x->id : 999, j = y->target == JIT_T_HOLE ? y->id : 999;
  return i != j ? i - j : (int)x->offset - (int)y->offset;
}

/* stencil 's' from the function at 'p': code to 'to', relocations to 'r' */
static int gen_stencil (Gen *g, JitStencil *s, const unsigned char *p, unsigned char *to, JitReloc *r) {
  int k, grew, size;
  g->n = g->ntodo = 0;
  s->nrel = 0; s->tail_hole = -1;
  if (!gen_trace(g, jit_arch_entry(p), 0)) return 0;
  for (k = 0; k < g->ntodo; k++)
    if (gen_find(g, g->todo[k]) < 0 && !gen_trace(g, g->todo[k], 1)) return 0;
  for (k = 0; k < g->n; k++) {
    GenIns *i = &g->i[k];
    i->lng = 0; i->to = -1;
    if (i->x.br) {
      if (gen_inside(i->x.dst) && (i->to = gen_find(g, i->x.dst)) < 0) return 0;
      if (i->to < 0 || g->i[i->to].cold != i->cold) i->lng = 1;
    }
  }
  do {  /* branches that do not reach grow */
    for (size = k = 0; k < g->n; k++) {
      GenIns *i = &g->i[k];
      if (i->cold && k > 0 && !g->i[k - 1].cold) s->size = (uint16_t)size;
      i->at = size;
      size += i->x.br ? jit_arch_brsize(&i->x, i->lng) : i->x.len;
    }
    for (grew = k = 0; k < g->n; k++) {
      GenIns *i = &g->i[k];
      if (i->x.br && !i->lng && !jit_arch_brfits(&i->x, g->i[i->to].at - i->at))
        i->lng = 1, grew = 1;
    }
  } while (grew);
  if (!g->i[g->n - 1].cold) s->size = (uint16_t)size;
  s->csize = (uint16_t)(size - s->size);
  for (k = 0; k < g->n; k++) {
    const GenIns *i = &g->i[k];
    unsigned char *c = to + i->at;
    int e;
    if (i->x.br) {
      int here = i->to >= 0 && g->i[i->to].cold == i->cold;
      int kind = 0, bias = 0;
      int at = i->at + jit_arch_brencode(c, &i->x, i->lng, here ? g->i[i->to].at - i->at : 0, &kind, &bias);
      if (here) continue;
      if (i->to >= 0) { if (!gen_addrel(s, r, at, kind, JIT_T_LOCAL, bias, g->i[i->to].at)) return 0; }
      else {
        if (!gen_leads(s, r, at, kind, i->x.dst, bias)) return 0;
        if (i->x.br == 1 && gen_hole(i->x.dst) >= 0 &&
            i->at + jit_arch_brsize(&i->x, 1) == s->size)
          s->tail_hole = (int8_t)gen_hole(i->x.dst);
      }
      continue;
    }
    memcpy(c, i->x.src, i->x.len);
    if (i->x.dst != NULL) {  /* a call or an address */
      if (gen_inside(i->x.dst) ||
          !gen_leads(s, r, i->at + i->x.relat, i->x.relkind, i->x.dst, i->x.bias)) return 0;
      if (i->x.call && gen_hole(i->x.dst) >= 0) return 0;  /* (not a tail call) */
    }
    for (e = 0; e < 2; e++)
      if (i->x.mhole[e] && !gen_addrel(s, r, i->at + i->x.mat[e], i->x.mkind[e], JIT_T_HOLE,
                                       i->x.mhole[e] - 1, i->x.madd[e])) return 0;
    if (i->x.imm) {  /* (it can have a hole) */
      const JitHoleNote *n = gen_note(i->x.src);
      for (; n < __stop_ljit_holes; n++) {
        ptrdiff_t d = (const unsigned char *)n + n->place - i->x.src;
        if (d >= i->x.len) break;
        if (!gen_addrel(s, r, i->at + (int)d, n->kind, JIT_T_HOLE, n->hole, n->addend)) return 0;
      }
    }
  }
  qsort(r, s->nrel, sizeof(*r), gen_relcmp);
  return 1;
}


static uint64_t gen_hash (const char *s) {
  uint64_t h = 0;
  while (*s != '\0') h = JIT_ADDHASH(h, *s++);
  return h;
}

static void gen_name (int i, const char *name) {
  uint64_t hash = gen_hash(name);
  uint32_t h = (uint32_t)hash * 2654435761u >> (32 - JIT_NAMEBITS);
  while (jit_byname[h] != 0) h = (h + 1) & ((1u << JIT_NAMEBITS) - 1);
  jit_byname[h] = (uint16_t)(i + 1);
  jit_namehash[i] = hash; jit_stencil_names[i] = name;
}

int luaJ_findstencil (const char *name, uint64_t hash) {
  int i;
  uint32_t h = (uint32_t)hash * 2654435761u >> (32 - JIT_NAMEBITS);
  (void)name;
  for (; (i = jit_byname[h]) != 0; h = (h + 1) & ((1u << JIT_NAMEBITS) - 1))
    if (jit_namehash[i - 1] == hash) return i - 1;
  return JIT_ST_NONE;
}

/* all stencils; 0 if one is not as it must be */
static int gen_all (void) {
  static const char *const known[] = { JIT_ST_LIST };
  static const unsigned char *code[JIT_MAXSTENCILS];
  int n = (int)(sizeof(known) / sizeof(known[0])), k, bad = 0;
  const JitSource *s;
  size_t nc = 0, nr = 0, text = (size_t)(__stop_ljit_text - __start_ljit_text);
  Gen *g = (Gen *)malloc(sizeof(Gen));
  jit_stencils = (JitStencil *)calloc(JIT_MAXSTENCILS, sizeof(JitStencil));
  gen_code = (unsigned char *)malloc(2 * text);
  gen_rel = (JitReloc *)malloc(65536 * sizeof(JitReloc));
  if (g == NULL || jit_stencils == NULL || gen_code == NULL || gen_rel == NULL) return 0;
  luaJ_stcode = gen_code; luaJ_strel = gen_rel;
  for (k = 0; k < n; k++) gen_name(k, known[k]);
  for (s = __start_ljit_list; s < __stop_ljit_list; s++) {
    k = luaJ_findstencil(s->name, gen_hash(s->name));
    if (k < 0) {
      if (n == JIT_MAXSTENCILS) return 0;
      gen_name(k = n++, s->name);
    }
    code[k] = (const unsigned char *)(uintptr_t)s->code;
  }
  for (k = 0; k < n; k++) {
    JitStencil *st = &jit_stencils[k];
    if (nr > 65536 - 256) return 0;
    st->code = (uint32_t)nc; st->rel = (uint16_t)nr;
    if (code[k] == NULL || !gen_stencil(g, st, code[k], gen_code + nc, gen_rel + nr)) {
      if (getenv("LUA_JIT_GEN")) fprintf(stderr, "[jit] bad stencil %s\n", jit_stencil_names[k]);
      bad++; continue;
    }
    nc += (size_t)st->size + st->csize; nr += st->nrel;
  }
  free(g);
  if (getenv("LUA_JIT_GENDUMP")) for (k = 0; k < n; k++) {
    const JitStencil *st = &jit_stencils[k];
    int j;
    printf("%s %d %d %d %d ", jit_stencil_names[k], st->size, st->csize, st->nrel, st->tail_hole);
    for (j = 0; j < st->size + st->csize; j++) printf("%02x", gen_code[st->code + (unsigned)j]);
    for (j = 0; j < st->nrel; j++) { const JitReloc *R = &gen_rel[st->rel + j];
      printf(" %d:%d:%d:%d:%d", R->offset, R->kind, R->target, R->id, R->addend); }
    printf("\n");
  }
  if (getenv("LUA_JIT_GEN"))
    fprintf(stderr, "[jit] %d stencils, %d bad, %lu bytes, %lu relocations, %d addresses\n",
            n, bad, (unsigned long)nc, (unsigned long)nr, jit_nhelpers);
  return bad == 0;
}

/* (states of several threads: the first one does it) */
static int gen_ready (void) {
  static int state = 0;  /* 1: at work, 2: ready, 3: no JIT */
  int s = 0;
  if (__atomic_load_n(&state, __ATOMIC_ACQUIRE) < 2) {
    if (__atomic_compare_exchange_n(&state, &s, 1, 0, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
      __atomic_store_n(&state, gen_all() ? 2 : 3, __ATOMIC_RELEASE);
    else while (__atomic_load_n(&state, __ATOMIC_ACQUIRE) < 2) ;
  }
  return state == 2;
}

#endif
