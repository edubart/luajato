/*
** $Id: ljit_v_link.c $
** The region compiler (ljit_v.h): items of code, and their machine code
** See Copyright Notice in lua.h
*/


int stencilnamed (const char *fmt, ...) {
  char buf[64], *b = buf;
  uint64_t h = 0;  /* (its hash) */
  va_list ap;
#define ADDC(c)	(*b = (char)(c), h = JIT_ADDHASH(h, *b), b++)
  va_start(ap, fmt);
  for (; *fmt; fmt++) {
    lua_assert(b < buf + sizeof(buf) - 32);
    if (*fmt != '%') ADDC(*fmt);
    else if (*++fmt == 'c') ADDC(va_arg(ap, int));
    else if (*fmt == 's') {
      const char *t = va_arg(ap, const char *);
      while (*t) { ADDC(*t); t++; }
    }
    else {
      int d = va_arg(ap, int);
      lua_assert(*fmt == 'd' && -10 < d && d < 100);
      if (d < 0) { ADDC('-'); d = -d; }
      if (d > 9) { ADDC('0' + d / 10); d %= 10; }
      ADDC('0' + d);
    }
  }
  va_end(ap);
  *b = '\0';
#if defined(VDUMP)
  if (luaJ_findstencil(buf, h) < 0) fprintf(stderr, "no stencil %s\n", buf);
#endif
#undef ADDC
  return luaJ_findstencil(buf, h);
}

Ref ref (int kind, int v) {
  Ref r; r.kind = (unsigned)kind & 7; r.v = (unsigned)v & 0x1fffffff; return r;
}

/* a new item with the stencil 'st': its index, or -1.  Who makes it sets what the holes of that
   stencil ask for: an exit or a number that nobody has set refuses the region ('holevalue') */
int newitem (TR *R, int st) {
  static const Item none = {.cont = {K_NEXT, 0}, .skip = {K_NEXT, 0}, .target = {K_NEXT, 0},
    .ra = UNSET, .rb = UNSET, .a = UNSET, .uvb = UNSET, .cs = UNSET, .pc0 = UNSET, .pc1 = UNSET,
    .kc = -1, .ko = 127, .bn = {{UNSET, UNSET}, {UNSET, UNSET}, {UNSET, UNSET}}};
  Item *it;
  if (st < 0) { R->why = "missing stencil"; return -1; }
  GROW(R, R->items, R->nitems, R->maxitems, Item, -1)
  it = &R->items[R->nitems];
  *it = none;
  it->st = st;
  it->srcpc = R->pc; it->role = R->role;
  return R->nitems++;
}

/* the index in the pool of the 'n' constants 'k', one after the other */
int poolk (TR *R, const uint64_t *k, int n) {
  int i;
  for (i = 0; i + n <= R->npool; i++)
    if (memcmp(&R->pool[i], k, (size_t)n * sizeof(uint64_t)) == 0) return i;
  GROW(R, R->pool, R->npool + n - 1, R->maxpool, uint64_t, -1)
  memcpy(&R->pool[R->npool], k, (size_t)n * sizeof(uint64_t));
  R->npool += n;
  return R->npool - n;
}

int poolf (TR *R, lua_Number x) {
  uint64_t b; memcpy(&b, &x, 8); return poolk(R, &b, 1);
}

int pooli (TR *R, lua_Integer x) {
  uint64_t b = (uint64_t)x; return poolk(R, &b, 1);
}

/* an item with the constant 'k' of the pool; done? */
int kitem (TR *R, int st, int k) {
  int it = newitem(R, st);
  if (it >= 0) R->items[it].kc = k;
  return it >= 0;
}

/* the same as an address, for more holes; or NULL */
Item *item (TR *R, int st) {
  int it = newitem(R, st);
  return it < 0 ? NULL : &R->items[it];
}

int slotitem (TR *R, int st, int slot) {
  int it = newitem(R, st);
  if (it >= 0) R->items[it].ra = SLOTS(slot);
  return it;
}

/* item 'it' leaves through X0 to 'x' */
int exititem (TR *R, int it, Ref x) {
  if (it < 0) return 0;
  R->items[it].x0 = x;
  return 1;
}

int jump (TR *R, Ref to) {
  Item *t = item(R, JIT_ST_t2_jmp);
  if (t == NULL) return 0;
  t->target = to;
  return 1;
}

int storeslot (TR *R, int ty, int reg, int slot) {
  return slotitem(R, stencilnamed("t2_st%c_%d", "?ift"[ty], reg), slot) >= 0;
}

/* register 'd' := register 's', of type 'ty' */
int movereg (TR *R, int ty, int d, int s) {
  return d == s || newitem(R, stencilnamed(ty == TY_FLT ? "t2_fmov_%d_%d"
                                                 : "t2_imov_%d_%d", d, s)) >= 0;
}

/* is 'x' a power of 2 (or 0, or an infinity)?  A product with 1/x is then the
   same as a division by it, also for NaNs and the sign of 0 */
int ispow2f (lua_Number x) {
  uint64_t b; memcpy(&b, &x, 8);
  return (b & (((uint64_t)1 << 52) - 1)) == 0;
}

/* shift Id by the constant 'n', 0 to 63 */
int shiftk (TR *R, const char *op, int d, lua_Integer n) {
  Item *t = item(R, stencilnamed("t2_i%s_%d", op, d));
  if (t != NULL) t->a = (uint32_t)n;
  return t != NULL;
}

/*
** Id = Id % c or Id // c ('mod') for a constant c > 0: a mask or a shift
** when it is a power of 2, else a product (t2_imodk).  With 2^s < c < 2^(s+1),
** N = 2^(64+s) and m = N / c rounded to the nearest, floor(n / c) is
** floor((n * m + floor(m / 2)) / N) for all n: m is N / c + d with |d| <= 1/2, and
** more than 2^63 (and less than 2^64), so what is added to n * N / c, that is
** n * d + floor(m / 2), is not negative and less than N / c.  'mod' 2: the value is
** probably below 2^32.
** For n and c below 2^32, n % c is floor((n * w mod 2^64) * c / 2^64) with w = ceil(2^64 / c):
** w*c exceeds 2^64 by e < c, which adds n*e / 2^64 < 1 to the remainder (t2_imods).
*/
int idivk (TR *R, int mod, int d, lua_Integer c) {
  int s = 63 - __builtin_clzll((unsigned long long)c);
  if ((c & (c - 1)) == 0)
    return mod ? kitem(R, stencilnamed("t2_iop_band_%d_k", d), pooli(R, c - 1))
               : shiftk(R, "sar", d, s);
  else {
    int small = (mod == 2 && c >> 32 == 0);
    uint64_t k[4];
    Item *it;
    k[0] = (uint64_t)((((unsigned __int128)1 << (64 + s)) + (uint64_t)c / 2) / (uint64_t)c);
    k[1] = k[0] / 2; k[2] = (uint64_t)c;
    if (small) k[3] = ~(uint64_t)0 / (uint64_t)c + 1;
    it = item(R, stencilnamed(small ? "t2_imods_%d" : mod ? "t2_imodk_%d" : "t2_idivk_%d", d));
    if (it != NULL) { it->kc = poolk(R, k, mod ? 3 + small : 2); it->a = (uint32_t)s; }
    return it != NULL;
  }
}

uint32_t nodenc (const Table *t, const TValue *v) {
  uint32_t nc = (uint32_t)((const char *)v - (const char *)t->node) << 8 |
                t->lsizenode;
  return nc ? nc : ONENODE;
}

/* the value of the string 'k' in 't', or NULL; '*nc': its node, as in the
   inline caches */
const TValue *nodeof (const Table *t, const void *k, uint32_t *nc) {
  const TValue *v = luaH_Hgetshortstr((Table *)t, (TString *)k);
  if (isempty(v)) return NULL;
  *nc = nodenc(t, v);
  return v;
}

/* the node 'nc' as number 'k' in the code of 't' */
void bakenode (Item *t, int k, uint32_t nc) {
  t->bn[k].off = BARE(nc) >> 8; t->bn[k].lsz = nc & 0xff;
}

/* a new place for 'luaJ_changes' */
uint64_t seenat (TR *R) {
  TRVer *v = R->ver;
  if (v->nseen < MAXSEEN - 1) v->nseen++;
  else v->seen[v->nseen] = NEVERSEEN;
  return ADDR(&v->seen[v->nseen]);
}

static int resolveitem (TR *R, int it, Ref r) {
  switch (r.kind) {
    case K_NEXT: return it + 1;
    case K_STUB: return R->stubs[r.v];
    case K_EXIT: return R->exits[r.v].item;
    case K_ITEM: return (int)r.v;
    default: return -1;
  }
}

static Ref *holeref (Item *item, int h) {
  switch (h) {
    case JIT_HOLE_CONT: return &item->cont;
    case JIT_HOLE_TARGET: return &item->target;
    case JIT_HOLE_SKIP: return &item->skip;
    case JIT_HOLE_X0: return &item->x0;
    case JIT_HOLE_X1: return &item->x1;
    case JIT_HOLE_X2: return &item->x2;
    case JIT_HOLE_XT: return &item->xt;
    case JIT_HOLE_POST: return &item->post;
    default: return NULL;
  }
}

/* the place of each item in the code, first all hot parts; returns the size of it all.  What
   jumps to the item after it just goes on there */
static size_t placeitems (TR *R) {
  size_t size = 0;
  int it;
  for (it = 0; it < R->nitems; it++) {
    Item *item = &R->items[it];
    const JitStencil *st = luaJ_stencil(item->st);
    __builtin_prefetch(jit_stcode(st)); __builtin_prefetch(jit_strel(st));
    item->off = (uint32_t)size;
    item->size = st->size;
    if (st->tail_hole >= 0) {
      Ref *to = holeref(item, st->tail_hole);
      if (to != NULL && resolveitem(R, it, *to) == it + 1) item->size -= JIT_ARCH_JUMPSIZE;
    }
    size += item->size;
  }
  for (it = 0; it < R->nitems; it++) {
    R->items[it].coff = (uint32_t)size;
    size += luaJ_stencil(R->items[it].st)->csize;
  }
  return size;
}

/* the field 'bn' of a hole that is one of a node, or NULL */
static const uint32_t *nodehole (const Item *item, int h) {
  switch (h) {
    case JIT_HOLE_B: return &item->bn[0].off;
    case JIT_HOLE_C: return &item->bn[0].lsz;
    case JIT_HOLE_A: return &item->bn[1].off;
    case JIT_HOLE_K: return &item->bn[1].lsz;
    case JIT_HOLE_BX: return &item->bn[2].off;
    case JIT_HOLE_AX: return &item->bn[2].lsz;
    default: return NULL;
  }
}

/* a hole that cannot be filled: a fault of the compiler, at which the check build stops */
static int badhole (TR *R, const Item *item, int h, const char *why) {
#if defined(LUAJ_T2CHECK)
  fprintf(stderr, "value compiler check: %s, hole %d of %s\n", why, h, luaJ_stencilname(item->st));
  abort();
#endif
  UNUSED(item); UNUSED(h);
  return fail(R, why);
}

/* what comes into the hole 'h' of item 'it'; the pool is at 'pool', the code at 'code' */
static int holevalue (TR *R, int it, int h, const unsigned char *pool, const unsigned char *code,
                      uint64_t *v) {
  Item *item = &R->items[it];
  Ref *to = holeref(item, h);
  const uint32_t *node = nodehole(item, h);
  if (to != NULL && to->kind == K_ABS) *v = item->pc0;
  else if (to != NULL) {
    int t = resolveitem(R, it, *to);
    if (t < 0 || t >= R->nitems) return badhole(R, item, h, "no exit");
    *v = ADDR(code + R->items[t].off);
  }
  else if (h == JIT_HOLE_KO) *v = item->ko;
  else if (h == JIT_HOLE_KI) *v = (uint64_t)(int32_t)item->ko;
  else if (node != NULL && *node != UNSET) *v = *node;
  else if (h == JIT_HOLE_PC0 && item->pc0 != UNSET) *v = item->pc0;
  else if (item->t1 != NULL) *v = luaJ_t1hole(R->L, item->t1, item->t1pc, h);
  else switch (h) {
    case JIT_HOLE_RA: *v = item->ra; break;
    case JIT_HOLE_RB: *v = item->rb; break;
    case JIT_HOLE_A: case JIT_HOLE_B: *v = item->a; break;
    case JIT_HOLE_SC: *v = (uint64_t)(int64_t)(int32_t)item->a; break;
    case JIT_HOLE_UVB: *v = item->uvb; break;
    case JIT_HOLE_CALLST: *v = item->cs; break;
    case JIT_HOLE_PC0: *v = item->pc0; break;
    case JIT_HOLE_PC1: *v = item->pc1; break;
    case JIT_HOLE_CHANGES: *v = ADDR(&luaJ_changes(G(R->L))); break;
    case JIT_HOLE_KC:
      if (item->kc < 0) return badhole(R, item, h, "no constant");
      *v = ADDR(pool + (size_t)item->kc * 8);
      break;
    default: return badhole(R, item, h, "unknown hole");
  }
  return item->t1 != NULL || *v != UNSET || badhole(R, item, h, "not set");
}

/* the template of item 'it' into the code, with its holes filled */
static int copyitem (TR *R, int it, const unsigned char *pool, unsigned char *code) {
  const Item *item = &R->items[it];
  const JitStencil *st = luaJ_stencil(item->st);
  unsigned char *hot = code + item->off, *cold = code + item->coff - st->size;
  uint64_t v = 0;
  int k, h = -1;  /* 'v': of hole 'h' */
  memcpy(hot, jit_stcode(st), item->size);
  if (st->csize) memcpy(cold + st->size, jit_stcode(st) + st->size, st->csize);
  for (k = 0; k < st->nrel; k++) {
    const JitReloc *rel = &jit_strel(st)[k];
    if (rel->offset >= item->size && rel->offset < st->size) continue;  /* (the jump) */
    if (rel->target == JIT_T_HOLE && rel->id != h &&
        !holevalue(R, it, h = rel->id, pool, code, &v)) return 0;
    if (!luaJ_patchreloc(R->L, st, hot, cold, rel, v)) return fail(R, "patch");
  }
  return 1;
}

/* the pool of constants and the code; its address, or NULL */
unsigned char *finish (TR *R) {
  size_t poolsize = ((size_t)R->npool * 8 + 15) & ~(size_t)15;
  size_t codesize = placeitems(R), total = (poolsize + codesize + 15) & ~(size_t)15;
  unsigned char *blk = luaJ_codealloc(R->L, total, 2), *code;
  int it;
  if (blk == NULL) { R->why = "no code space"; return NULL; }
  code = blk + poolsize;
  if (R->npool > 0) memcpy(blk, R->pool, (size_t)R->npool * 8);
  for (it = 0; it < R->nitems; it++) {
    if (!copyitem(R, it, blk, code)) {
      luaJ_codeseal(G(R->L)->jit, blk, total);
      luaJ_codefree(G(R->L)->jit, blk, total);
      return NULL;
    }
  }
  memset(code + codesize, JIT_ARCH_PAD, total - poolsize - codesize);
  if (!luaJ_codeseal(G(R->L)->jit, blk, total)) { R->why = "seal"; return NULL; }
  R->ver->code = blk; R->ver->size = total;
  luaJ_dumpregion(R->L, blk, total, R->p, R->head);
  return code;
}
