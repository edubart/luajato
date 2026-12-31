/*
** $Id: ljit_r_table.c $
** Copy-and-patch JIT: TABLE family selector and helpers (normal ABI)
** See Copyright Notice in lua.h
*/

#define ljit_r_table_c
#define LUA_CORE

#include "lprefix.h"

#include <limits.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

#include "lua.h"

#include "ljit.h"

#if defined(LUA_USE_JIT)

#include "ldebug.h"
#include "ldo.h"
#include "lfunc.h"
#include "lgc.h"
#include "lmem.h"
#include "lobject.h"
#include "lopcodes.h"
#include "lstate.h"
#include "lstring.h"
#include "ltable.h"
#include "lvm.h"

#include "ljit_emit.h"
#include "ljit_limits.h"
#include "ljit_stencils.h"


/* bytes of an array part ('concretesize', ltable.c) */
#define ARRBYTES(n)	((n) * (sizeof(Value) + 1) + sizeof(unsigned))
#if defined(__clang__)
#define NOVECTOR	/* empty: clang does not know it */
#else
#define NOVECTOR	_Pragma("GCC novector")
#endif

#define MAXTPLARRAY	64

/* where a short string is looked for first */
#define strhome(t,ts)	gnode(t, lmod((ts)->hash, sizenode(t)))
/* where the integer 'i' is looked for first ('hashint', ltable.c) */
static Node *hashint (const Table *t, lua_Integer i) {
  const uint64_t *k = luaJ_modk[t->lsizenode];  /* (as 'jit_hashmod') */
  lua_Unsigned u = l_castS2U(i);
  return gnode(t, u <= INT_MAX ?
               (unsigned)(((unsigned __int128)(k[0] * u) * k[1]) >> 64) : (unsigned)(u % k[1]));
}

/* the JIT's tables ('ljit.h') */
#define HINT(L)		((JitHint *)(void *)G(L)->jit)

/* the executable's allocator, inlined as in lmem.c */
void *lrp_alloc (void *ud, void *ptr, size_t osize, size_t nsize)
                __attribute__((weak));
#define tplalloc(g,b,os,ns)  (l_likely((g)->frealloc == lrp_alloc)  \
	? lrp_alloc((g)->ud, b, os, ns) : (*(g)->frealloc)((g)->ud, b, os, ns))

/* memory for a part of a table, or NULL (then stock Lua collects, or raises an error) */
static inline void *partalloc (lua_State *L, size_t size) {
  void *b = tplalloc(G(L), NULL, 0, size);
  if (l_likely(b != NULL)) G(L)->GCdebt -= (l_mem)size;
  return b;
}

/* make all nodes free ('allochash', ltable.c) */
static void clearnodes (Table *t, unsigned head) {
  unsigned i, n = sizenode(t);
  for (i = 0; i < n; i++) {
    gnext(gnode(t, i)) = 0;
    setnilkey(gnode(t, i));
    setempty(gval(gnode(t, i)));
    gnode(t, i)->u.lid = 0;  /* (any may move to the first one) */
  }
  if (head > 0) LASTFREE(t->node) = gnode(t, n);
}

/* has every node of a small hash part (without 'lastfree') a value, and
   none a key that an array part could hold?  Two or more have to be strings */
static int hashfull (const Table *t) {
  int i;
  if (t->lsizenode >= 3) return 0;  /* (not worth the time) */
  for (i = 0; i < (int)sizenode(t); i++) {
    const Node *n = gnode(t, i);
    if (isempty(gval(n)) ||
        !(keyisshrstr(n) || (t->lsizenode == 0 &&
                             !(keyisinteger(n) && keyival(n) > 0))))
      return 0;
  }
  return 1;
}

/* a node for the short string 'k', which is not there, among 'mask' + 1 nodes of
   which those from 'top' on are taken: as 'insertkey' (ltable.c).  None has a number
   of a layout ('clearnodes') */
static inline Node *newnode (Node *node, unsigned mask, TString *k, Node **top) {
  Node *mp = node + (k->hash & mask);
  if (!keyisnil(mp)) {
    Node *f = *top, *o = node + (keystrval(mp)->hash & mask);
    while (!keyisnil(--f)) ;
    *top = f;
    if (o != mp) {  /* 'mp' is not in its main position: it moves */
      while (o + gnext(o) != mp) o += gnext(o);
      gnext(o) = cast_int(f - o);
      *f = *mp;
      if (gnext(mp) != 0) { gnext(f) += cast_int(mp - f); gnext(mp) = 0; }
    }
    else {
      if (gnext(mp) != 0) gnext(f) = cast_int(mp + gnext(mp) - f);
      gnext(mp) = cast_int(f - mp);
      mp = f;
    }
  }
  mp->u.key_tt = ctb(LUA_VSHRSTR);
  keyval(mp).gc = obj2gco(k);
  return mp;
}

/* would the nodes of a full hash part, put in again as 'rehash' does it, be where
   they are?  (Else 'next' would list them in another order than in stock Lua) */
static int hashstays (const Table *t) {
  Node n[4], *top = n + sizenode(t);
  int i, size = (int)sizenode(t);
  if (size == 1) return 1;
  for (i = 0; i < size; i++) { setnilkey(n + i); gnext(n + i) = 0; }
  for (i = 0; i < size; i++)
    newnode(n, (unsigned)size - 1, keystrval(gnode(t, i)), &top);
  for (i = 0; i < size && keystrval(n + i) == keystrval(gnode(t, i)); i++) ;
  return i == size;
}

/* do all 'n' tags stand for values?  (Eight at a time: with the lower half
   of each byte, one that is 0 borrows from the bit at its top.  Alone, since
   the vectors that GCC makes of it need a frame.) */
__attribute__((noinline, hot)) int luaJ_manyfull (const lu_byte *tag, unsigned n) {
  unsigned long long w, bad = 0;
  unsigned i;
  for (i = 0; i < n / 8; i++) {
    memcpy(&w, tag + 8 * i, 8);
    bad |= (w & 0x0f0f0f0f0f0f0f0f) - 0x0101010101010101;
  }
  for (i = n & ~7u; i < n; i++)
    if (tagisempty(tag[i])) return 0;
  return (bad & 0x8080808080808080) == 0;
}

/*
** t[n + 1] = v, 'n' the size of the array part, when all its items have
** a value and 't' has neither a '__newindex' nor place in its hash part:
** does what 'luaV_finishset' does, without 'rehash' (ltable.c) counting the
** keys.  Keys 1 to n + 1 being all there, 'computesizes' would choose the
** smallest power of 2 that holds them, and a hash part of the size it has
** ('hashfull').  Allocates and frees as 'luaH_resize' (ltable.c) does,
** but for a new hash part: the old one stays, with every node in its place.
** Returns 0, having done nothing, in any other case.  'region': 0 in tier 1.
*/
__attribute__((noinline, hot)) int luaJ_append (lua_State *L,
    Table *t, lua_Integer key, const TValue *v, int region) {
  unsigned i, n = t->asize, size;
  Value *arr, *old;
  if (l_castS2U(key) != cast(lua_Unsigned, n) + 1u ||
      !(isdummy(t) || (hashfull(t) && hashstays(t))) ||
      !checknoTM(t->metatable, TM_NEWINDEX) ||
      ttisnil(v) ||  /* creates no key */
      /* n + 1 must be an array index, <= MAXASIZE (ltable.c) */
      n >= (1u << 24))
    return 0;
  /* with holes (t[n] ~= nil does not exclude them) 'computesizes' may
     choose a smaller array and put the key in a hash part */
  if (n > 4) { if (!luaJ_manyfull(getArrTag(t, 0), n)) return 0; }
  else for (i = 0; i < n; i++)
    if (tagisempty(*getArrTag(t, i))) return 0;
  size = (n == 0) ? 1u : 2u << (31 - __builtin_clz(n));  /* > n */
  /* a region has fewer GC points: tier 1 goes on when one is due */
  if (region && G(L)->GCdebt <= (l_mem)ARRBYTES(size)) return 0;
  if ((arr = cast(Value *, partalloc(L, ARRBYTES(size)))) == NULL) return 0;
  arr += size;
  old = t->array;
  t->array = arr; t->asize = size;
  if (n <= 4) {  /* without calls */
    lu_byte *tag = getArrTag(t, 0);
    if (size < 4) tag[0] = tag[size - 1] = LUA_VEMPTY;
    else {  /* 4 or 8 */
      memset(tag, LUA_VEMPTY, 4); memset(tag + size - 4, LUA_VEMPTY, 4);
    }
    NOVECTOR for (i = 0; i < n; i++) {
      arr[-1 - (int)i] = old[-1 - (int)i];
      tag[i] = cast(lu_byte *, old)[sizeof(unsigned) + i];  /* ('old': NULL for n == 0) */
    }
  }
  else {
    memcpy(arr - n, old - n, ARRBYTES(n));
    memset(getArrTag(t, n), LUA_VEMPTY, size - n);
  }
  *lenhint(t) = size / 2u;
  if (n > 0) luaM_freemem(L, old - n, ARRBYTES(n));
  obj2arr(t, n, v);
  luaC_barrierback(L, obj2gco(t), v);
  return 1;
}


/* the same for a table without a metatable: item 'u' (from 0 on) is 0 then.  -1: its
   place is in the hash part, as may be those of more like it */
int luaJ_growitem (lua_State *L, Table *t, lua_Unsigned u) {
  TValue v;
  setivalue(&v, 0);
  if (luaJ_append(L, t, l_castU2S(u + 1u), &v, 1)) return 1;
  return (u == t->asize && (isdummy(t) || hashfull(t))) ? 0 : -1;
}

/*
** t[key] = v, 'key' a short string, if there is no '__newindex' and all nodes
** have other short strings with a value: as 'rehash' (ltable.c), which takes
** twice as many and puts all in one after the other, but without counting them.
** Returns 0, having done nothing, in any other case.
*/
#define NODEHEAD(l)	((l) >= 3 ? sizeof(Node *) : 0)  /* 'Limbox' */
#define NODEBYTES(l)	(sizeof(Node) * twoto(l) + NODEHEAD(l))
static int newfield (lua_State *L, Table *t, const TValue *key, const TValue *v) {
  Node *n, *top, *old = t->node;
  int l = isdummy(t) ? 0 : t->lsizenode + 1;
  unsigned i, size = twoto(l) / 2;
  char *b;
  if (l > 24 || !checknoTM(t->metatable, TM_NEWINDEX)) return 0;
  for (i = 0; i < size; i++)
    if (isempty(gval(old + i)) || !keyisshrstr(old + i) ||
        keystrval(old + i) == tsvalue(key)) return 0;
  if ((b = (char *)partalloc(L, NODEBYTES(l))) == NULL) return 0;
  t->node = (Node *)(b + NODEHEAD(l));
  t->lsizenode = cast_byte(l);
  setnodummy(t);
  clearnodes(t, 0);
  top = t->node + twoto(l);
  for (i = 0; i < size; i++) {
    n = newnode(t->node, twoto(l) - 1, keystrval(old + i), &top);
    setobj(L, gval(n), gval(old + i));
  }
  if (size > 0) luaM_freemem(L, (char *)old - NODEHEAD(l - 1), NODEBYTES(l - 1));
  n = newnode(t->node, sizenode(t) - 1u, tsvalue(key), &top);
  if (t->lsizenode >= 3) LASTFREE(t->node) = top;
  setobj(L, gval(n), v);
  invalidateTMcache(t);
  luaC_barrierback(L, obj2gco(t), key);
  luaC_barrierback(L, obj2gco(t), v);
  return 1;
}


/*
** Layouts.  All tables with the same strings as keys at the same nodes can have
** the same number, in their first node: one comparison then tells where the
** fields of a table are.  Who changes which string is the key of a node takes the number
** away: 'allochash', 'insertkey', 'T_NEWKEY', and here 'clearnodes', 'revive' and
** 'dropkey'.  Nothing else has to: it says nothing of values and metatables, and a copy of
** all nodes has it, too.  The check build compares ('luaJ_lidtrue').
** (Nodes with other keys, or with dead ones, count as free: nothing is said of
** them.  A string may die: then its number means whatever has its address, and
** no table with that number has it as a key.)
*/
#define LIDBITS	4	/* log2 of the most nodes */
#define MAXLIDS	LUAJ_MAXLAYOUTS
#define LIDHASH	(1 << 12)
#define MAXMISSES	100
typedef struct JitLid {
  unsigned short next;  /* with the same hash */
  lu_byte lsize, misses;  /* tables that a region took to have it */
  const void *key[1 << LIDBITS];
} JitLid;
#define LIDBYTES	(MAXLIDS * sizeof(JitLid) + LIDHASH * sizeof(unsigned short))
#define KEYOF(n)	(keyisshrstr(n) ? (const void *)keystrval(n) : NULL)

#if defined(LUAI_ASSERT) || defined(LUAJ_T2CHECK)
/* has 't' the layout of its number?  (A key that the collector took is still found there) */
int luaJ_lidtrue (lua_State *L, const Table *t) {
  unsigned k, n = sizenode(t), id = gnode(t, 0)->u.lid;
  const JitLid *y = id ? &HINT(L)->lids[id] : NULL;
  if (id == 0) return 1;
  for (k = 0; k < n && y->lsize == t->lsizenode; k++) {
    const Node *o = gnode(t, k);
    if (KEYOF(o) != y->key[k] && !(keyisdead(o) && keyval(o).gc == y->key[k])) return 0;
  }
  return k == n;
}
#endif

/* the table 't' of a region has not the number 'want': has it that layout? */
int luaJ_h_haslid (lua_State *L, Table *t, int want) {
  JitLid *y = &HINT(L)->lids[want];
  unsigned k = 0;
  if (!isdummy(t) && t->lsizenode == y->lsize && gnode(t, 0)->u.lid == 0)
    while (KEYOF(gnode(t, k)) == y->key[k])
      if (++k == sizenode(t)) { gnode(t, 0)->u.lid = (unsigned short)want; return 1; }
  if (y->misses < MAXMISSES) y->misses++;
  return 0;
}

/* may table 't', which has no item 'i', give one by its metatables? */
int luaJ_h_inherits (lua_State *L, Table *t, lua_Integer i) {
  int n;
  for (n = 0; n < 100; n++) {
    const TValue *tm = fasttm(L, t->metatable, TM_INDEX);
    TValue v;
    if (tm == NULL) return 0;
    if (!ttistable(tm)) return 1;
    t = hvalue(tm);
    if (!tagisempty(luaH_getint(t, i, &v))) return 1;
  }
  return 1;  /* (a circle: an error) */
}

/* the number of the layout of 't', or 0 */
int luaJ_givelid (lua_State *L, Table *t) {
  JitHint *h = HINT(L);
  unsigned short *lidof;  /* the first one with each hash, after the layouts */
  JitLid y;
  unsigned k, id, n = sizenode(t), x = n;
  if (isdummy(t) || t->lsizenode > LIDBITS) return 0;
  lua_assert(luaJ_lidtrue(L, t));
  if ((id = gnode(t, 0)->u.lid) != 0) return cast_int(id);
  memset(&y, 0, sizeof(y));
  y.lsize = t->lsizenode;
  for (k = 0; k < n; k++) {
    y.key[k] = KEYOF(gnode(t, k));
    x = x * 31 + (unsigned)((uintptr_t)y.key[k] >> 4);
  }
  x = (x ^ x >> 12 ^ x >> 20) & (LIDHASH - 1);
  if (h->lids == NULL &&
      (h->lids = (JitLid *)calloc(1, LIDBYTES)) == NULL) return 0;
  lidof = (unsigned short *)(h->lids + MAXLIDS);
  for (id = lidof[x]; id != 0; id = h->lids[id].next)
    if (h->lids[id].lsize == y.lsize &&
        memcmp(h->lids[id].key, y.key, sizeof(y.key)) == 0) break;
  if (id == 0) {
    if (h->nlids + 1 >= MAXLIDS) return 0;
    y.next = lidof[x];
    h->lids[id = ++h->nlids] = y;
    lidof[x] = (unsigned short)id;
  }
  gnode(t, 0)->u.lid = (unsigned short)id;
  return cast_int(id);
}

/* the number of the layout of 't' if the string 'key' is not in it; or MAXLIDS,
   which no table has.  (One without a number gets none) */
int luaJ_lidlacks (lua_State *L, const Table *t, const void *key) {
  int k, id = gnode(t, 0)->u.lid;
  for (k = 0; id > 0 && k < 1 << LIDBITS; k++)
    if (HINT(L)->lids[id].key[k] == key) return MAXLIDS;
  return id > 0 ? id : MAXLIDS;
}


/* 'tpl' has room for 'nh' > 0 nodes: they get free, and its sizes */
static void tplsizes (JitTpl *tpl, unsigned nh) {
  tpl->abytes = (tpl->t.asize > 0) ? (unsigned)ARRBYTES(tpl->t.asize) : 0;
  if (nh > 0) {
    tpl->t.node = (Node *)(tpl + 1) + 1;  /* (one for 'lastfree') */
    tpl->t.lsizenode = cast_byte(luaO_ceillog2(nh));
    setnodummy(&tpl->t);
    tpl->nbytes = (unsigned)(luaH_size(&tpl->t) - sizeof(Table)) - tpl->abytes;
    tpl->nhead = tpl->nbytes - nh * (unsigned)sizeof(Node);
    clearnodes(&tpl->t, tpl->nhead);
  }
  tpl->total = (unsigned)sizeof(Table) + tpl->abytes + tpl->nbytes;
}

/* has 't' the keys of template 'tpl', at the same places, and no others? */
static int likecopy (const Table *t, const JitTpl *tpl) {
  unsigned k;
  if (t->asize > 0 || isdummy(&tpl->t) || t->lsizenode != tpl->t.lsizenode)
    return 0;
  for (k = 0; k < sizenode(t); k++) {
    const Node *n = gnode(t, k), *o = gnode(&tpl->t, k);
    if (n->u.key_tt != o->u.key_tt || gnext(n) != gnext(o) ||
        (!keyisnil(n) && keyval(n).gc != keyval(o).gc)) return 0;
  }
  return 1;
}

/* a template like 'tpl' with the keys of 't' and 'key' (NULL: with none, but the room
   of 't').  Or NULL */
static JitTpl *morekeys (lua_State *L, JitTpl *tpl, const Table *t,
                         const TValue *key) {
  JitTpl *base = tpl->base, *c;
  Table *st, *own = luaJ_own(L);
  TValue one;
  unsigned k, n = isdummy(t) ? 0 : sizenode(t);
  if (own == NULL) return NULL;
  st = luaH_new(L);
  sethvalue2s(L, L->top.p, st);  /* (as long as the template lives, it keeps the */
  L->top.p++;                    /*  names: others at their addresses are not they) */
  setivalue(&one, 1);
  luaH_resize(L, st, 0, n);
  if (n > 0 && key != NULL) memcpy(st->node, t->node, n * sizeof(Node));
  for (k = 0; k < n; k++)
    if (!keyisnil(gnode(st, k))) setobj(L, gval(gnode(st, k)), &one);
  if (key != NULL) {
    if (n >= 8) LASTFREE(st->node) = st->node + (LASTFREE(t->node) - t->node);
    luaH_set(L, st, key, &one);
  }
  n = sizenode(st);
  for (c = base->next; c != NULL; c = c->next)
    if (c->base == base && likecopy(st, c)) { L->top.p--; return c; }
  c = (JitTpl *)calloc(1, sizeof(JitTpl) + (n + 1) * sizeof(Node));
  if (c != NULL) {
    c->t = tpl->t;
    tplsizes(c, n);
    memcpy(c->t.node, st->node, n * sizeof(Node));
    for (k = 0; k < n; k++) {
      const Node *o = gnode(&c->t, k);
      if (!keyisnil(o) && strncmp(getshrstr(keystrval(o)), "__", 2) == 0)
        invalidateTMcache(&c->t);  /* (regions store to it without that) */
      setempty(gval(gnode(&c->t, k)));
    }
    if (n >= 8) LASTFREE(c->t.node) = c->t.node + (LASTFREE(st->node) - st->node);
    c->next = base->next; base->next = c;
    setpvalue(&one, c);
    luaH_set(L, own, &one, s2v(L->top.p - 1));  /* (may raise an error) */
    c->base = base;  /* only now it is one of them: its names are kept */
    luaC_barrierback(L, obj2gco(own), s2v(L->top.p - 1));
    luaJ_givelid(L, &c->t);
  }
  L->top.p--;
  return c;
}

typedef struct TplKey { JitTpl *tpl, *c; const TValue *key; } TplKey;
static void tplkey (lua_State *L, void *ud) {
  TplKey *u = (TplKey *)ud;
  u->c = morekeys(L, u->tpl, &u->tpl->t, u->key);
}

/* 'tpl' with the new key 'key' (a name), or without any (NULL): the tables of a
   region get it before anyone sees them.  NULL: there is none.  (The frames of inlined
   functions are not there yet when a region is compiled, and what they hold may be
   behind the top: nothing is collected, and the slot of 'morekeys' stays as it was) */
JitTpl *luaJ_tplkey (lua_State *L, const JitTpl *tpl, TString *key) {
  global_State *g = G(L);
  StkId top = L->top.p;
  StackValue old = *L->ci->top.p;
  lu_byte stop = g->gcstopem;
  TValue k;
  TplKey u;
  if (tpl->t.asize > 0 || (!isdummy(&tpl->t) && sizenode(&tpl->t) > MAXTPLNODES / 2))
    return NULL;
  if (key != NULL) setsvalue(L, &k, key);
  u.tpl = (JitTpl *)(uintptr_t)tpl; u.c = NULL; u.key = key != NULL ? &k : NULL;
  L->top.p = L->ci->top.p; g->gcstopem = 1;
  luaD_rawrunprotected(L, tplkey, &u);  /* (no memory: no new one) */
  *L->ci->top.p = old;
  L->top.p = top; g->gcstopem = stop;
  return u.c;
}


/* a WATCHED table gets 'v' by the key 'key': is that another value than it has?  (The
   name may come as a string of 'lua_pushexternalstring') */
void luaJ_stores (lua_State *L, Table *t, const TString *key, const TValue *v) {
  TValue o;
  if (!tagisempty(luaH_getstr(t, (TString *)(uintptr_t)key, &o)) &&
      !luaV_rawequalobj(&o, v)) luaJ_ifwatched(G(L), t)
}


/* The collector makes a key without a value dead, also in a table that its
   constructor still fills.  When that stores 'key' ('newtpl' notes where), it gets its
   old node, so that the fields keep stock Lua's order.  (Another store takes any node,
   as there.  A dead key may be another string, which had this address: as elsewhere, a
   key that is not at its own place must not be where other keys begin to look) */
#define NOTHOME(t,n)  (!isempty(gval(n)) && (!keyisshrstr(n) ||  \
    strhome(t, keystrval(n)) != (n)))
static void revive (lua_State *L, Table *t, const TValue *key) {
  Node *n = strhome(t, tsvalue(key)), *m;
  if (NOTHOME(t, n)) return;
  for (m = NULL;; m = n, n += gnext(n)) {
    if (n->u.key_val.gc == gcvalue(key)) {  /* (alive: a dead one may follow) */
      if (!keyisdead(n)) return;
      while (m != NULL && gnext(m) != 0)
        /* (begins one in the rest here?) */
        if (m += gnext(m), m != n && !isempty(gval(m)) && (!keyisshrstr(m) ||
            strhome(t, keystrval(m)) == n)) return;
      setnodekey(n, key);
      gnode(t, 0)->u.lid = 0;
      luaC_barrierback(L, obj2gco(t), key);
      return;
    }
    if (gnext(n) == 0) return;
  }
}


/* 't' gets a name: the nodes for the strings that are made next ('prefetchnode') */
static void hintnodes (lua_State *L, const Table *t) {
  if (t->lsizenode >= JIT_HINTSIZE) {
    HINT(L)->node = t->node; HINT(L)->mask = sizenode(t) - 1u;
  }
}

/* is there a free node?  (As 'getfreepos', ltable.c) */
static int hasfree (const Table *t) {
  Node *n = t->lsizenode >= 3 ? LASTFREE(t->node) : t->node + sizenode(t);
  if (isdummy(t)) return 0;
  while (n > t->node)
    if (keyisnil(--n)) {
      if (t->lsizenode >= 3) LASTFREE(t->node) = n + 1;
      return 1;
    }
  return 0;
}

/* has 't' the dead key 'key', maybe one of a constructor that still runs ('revive')? */
static int hasdead (const Table *t, const TValue *key) {
  const Node *n = strhome(t, tsvalue(key));
  if (sizenode(t) > MAXTPLNODES) return 0;
  for (; !(keyisdead(n) && n->u.key_val.gc == gcvalue(key)); n += gnext(n))
    if (gnext(n) == 0) return 0;
  return 1;
}

/*
** t[key] = v for a region that did not find the key and goes on after this; or 0,
** with nothing done: tier 1 does it.  Nothing here calls a function, collects or
** raises an error, no array gets smaller, and an integer takes the
** node of no name or object, also not that of a dead one, which the region may still read: a new
** key goes into a free node, or where 'newfield' puts it.
** 'hres': HNOTFOUND if 't' is known to have no node for the key, else HOK
*/
__attribute__((noinline)) static int newitem (lua_State *L, Table *t,
    const TValue *key, const TValue *v, int hres) {
  int name = ttisshrstring(key), room = 0;
  if (ttisnil(key) || ttisfloat(key) ||
      isextstr(key) ||  /* ('luaH_finishset' would use the stack above 'top') */
      !checknoTM(t->metatable, TM_NEWINDEX)) return 0;
  if (ttisnil(v)) {  /* no new key */
    TValue o;
    return hres == HNOTFOUND || tagisempty(luaH_get(t, key, &o));
  }
  if (name && hasdead(t, key)) return 0;
  if (name || ttisinteger(key)) {  /* its node ('mainpositionTV') may be free */
    const Node *mp = name ? strhome(t, tsvalue(key)) : hashint(t, ivalue(key));
    if (!name && !keyisnil(mp) && !keyisinteger(mp)) return 0;
    room = isempty(gval(mp)) && !isdummy(t);
  }
  if (name) hintnodes(L, t);
  room = room || hasfree(t);
  if (!room)
    return name && G(L)->GCdebt > (l_mem)NODEBYTES(t->lsizenode + 1) && newfield(L, t, key, v);
  if (hres == HOK) hres = luaH_pset(t, key, cast(TValue *, v));
  if (hres != HOK) {
    luaH_finishset(L, t, key, cast(TValue *, v), hres);
    invalidateTMcache(t);
  }
  luaC_barrierback(L, obj2gco(t), v);
  return 1;
}


/*
** t[key] = v for a region that goes on after it; or 0, with nothing done: tier 1
** does it.  As 'newitem', but the key may have a value
*/
int luaJ_setitem (lua_State *L, Table *t, lua_Integer key, const TValue *v) {
  lua_Unsigned u = l_castS2U(key) - 1u;
  int in = u < t->asize;
  Node *mp = NULL, *n = NULL;
  if (!in)
    for (n = mp = hashint(t, key); !(keyisinteger(n) && keyival(n) == key); n += gnext(n))
      if (gnext(n) == 0) { n = NULL; break; }
  if (in ? tagisempty(*getArrTag(t, u)) : n == NULL || isempty(gval(n))) {
    if (!checknoTM(t->metatable, TM_NEWINDEX)) return 0;
    if (ttisnil(v)) return 1;
    if (!in) {
      TValue k;
      if (u == t->asize && luaJ_append(L, t, key, v, 1)) return 1;
      setivalue(&k, key);
      if (n == NULL) {
        if (!isempty(gval(mp)) || (!keyisnil(mp) && !keyisinteger(mp)))
          return newitem(L, t, &k, v, HNOTFOUND);  /* (also for 'dummynode': a dead key) */
        n = mp;  /* it is free: as 'insertkey' (ltable.c), but the layout stays */
        setnodekey(n, &k);
      }
    }
  }
  if (in) obj2arr(t, u, v);
  else setobj2t(L, gval(n), v);
  luaC_barrierback(L, obj2gco(t), v);
  return 1;
}

/* the same for a key that is no integer.  ('luaH_set' tells of a WATCHED table) */
static int setobject (lua_State *L, Table *t, const TValue *key, const TValue *v) {
  TValue o;
  if (tagisempty(luaH_get(t, key, &o))) return newitem(L, t, key, v, HOK);
  luaH_set(L, t, key, (TValue *)(uintptr_t)v);
  luaC_barrierback(L, obj2gco(t), v);
  return 1;
}

/* the same where the value of the key was found at 'at', NULL: it has no node (not looked
   for if it is a long string) */
int luaJ_setkey (lua_State *L, Table *t, GCObject *key, const TValue *v, TValue *at) {
  TValue k;
  setgcovalue(L, &k, key);
  if (key->tt == LUA_VLNGSTR || t->flags & WATCHED) return setobject(L, t, &k, v);
  if (at == NULL || isempty(at))
    return newitem(L, t, &k, v, at == NULL ? HNOTFOUND : HOK);
  setobj2t(L, at, v);
  luaC_barrierback(L, obj2gco(t), v);
  return 1;
}
/* the same with keys of any type, and v = t[key]; or 0: tier 1 does it.  'raw': as if 't'
   had no metatable (nothing here looks at it for more than its events) */
int luaJ_setany (lua_State *L, Table *t, const TValue *key, const TValue *v, int raw) {
  Table *mt = t->metatable;
  lua_Integer i;
  int done;
  if (raw) t->metatable = NULL;
  if (ttisnumber(key) && luaV_tointegerns(key, &i, F2Ieq)) done = luaJ_setitem(L, t, i, v);
  else done = setobject(L, t, key, v);
  t->metatable = mt;
  return done;
}
int luaJ_getany (Table *t, const TValue *key, TValue *v, int raw) {
  if (!tagisempty(luaH_get(t, key, v))) return 1;
  setnilvalue(v);
  return raw || t->metatable == NULL;
}
/* 'l_hashfloat' (ltable.c) of a key, which is no NaN */
static unsigned hashfloat (lua_Number n) {
  int e;
  lua_Integer i;
  unsigned u;
  n = l_mathop(frexp)(n, &e) * -cast_num(INT_MIN);
  if (!lua_numbertointeger(n, &i)) return 0;  /* infinite */
  u = cast_uint(e) + cast_uint(i);
  return u <= cast_uint(INT_MAX) ? u : ~u;
}

/* the node of the key 'k', or NULL.  A loop over a large table may be entered often: all
   keys but booleans are looked for by their hash (as 'mainpositionTV', ltable.c) */
const Node *luaJ_nodeof (const Table *t, const TValue *k) {
  const Node *n = gnode(t, 0), *e = n + sizenode(t);
  int chain = 1;
  if (ttisshrstring(k)) n = strhome(t, tsvalue(k));
  else if (ttisinteger(k)) n = hashint(t, ivalue(k));
  else if (ttislngstring(k)) n += luaS_hashlongstr(tsvalue(k)) & (sizenode(t) - 1u);
  else if (ttisboolean(k)) chain = 0;
  else  /* (an object, a C function or a light userdata: its address) */
    n += (ttisfloat(k) ? hashfloat(fltvalue(k)) : point2uint(val_(k).p)) %
         ((sizenode(t) - 1u) | 1u);
  while (keytt(n) != rawtt(k) || keyval(n).i != val_(k).i) {
    if (chain ? gnext(n) == 0 : n + 1 == e) return NULL;
    n += chain ? gnext(n) : 1;
  }
  return n;
}

/* 'luaH_next' (the entry after 'key' goes to 'out') that raises no error: it gives -1 */
int luaJ_nextkey (lua_State *L, Table *t, const TValue *key, StkId out) {
  unsigned asize = t->asize, size = sizenode(t), i = 0;
  if (ttisinteger(key) && l_castS2U(ivalue(key)) - 1u < asize) i = cast_uint(ivalue(key));
  else if (ttisshrstring(key)) {
    const Node *n = strhome(t, tsvalue(key));
    /* its value may be gone, so it can be dead; 'true' as key may have any 'keyval' */
    while (keyval(n).gc != gcvalue(key) || (!keyisshrstr(n) && !keyisdead(n))) {
      if (gnext(n) == 0) return -1;
      n += gnext(n);
    }
    i = asize + cast_uint(n - gnode(t, 0)) + 1;
  }
  else if (!ttisnil(key)) {
    lua_Integer k;
    setobj(L, s2v(out), key);
    if (tagisempty(luaH_get(t, key, s2v(out + 1))) ||  /* (2.0 is no key, but finds 2) */
        (ttisfloat(key) && luaV_tointegerns(key, &k, F2Ieq))) return -1;
    return luaH_next(L, t, out);
  }
  for (; i < asize; i++) {
    lu_byte tag = *getArrTag(t, i);
    if (!tagisempty(tag)) {
      setivalue(s2v(out), cast_int(i) + 1);
      farr2val(t, i, tag, s2v(out + 1));
      return 1;
    }
  }
  for (i -= asize; i < size; i++) {
    const Node *n = gnode(t, i);
    if (!isempty(gval(n))) {
      getnodekey(L, s2v(out), n);
      setobj2s(L, out + 1, gval(n));
      return 1;
    }
  }
  return 0;
}

/* what instruction 'i' reads: v = o[key].  Returns the frame of its '__index' function, if
   that has to run; '*prot': a 'Protect'-ed call ran (lvm.c's 'updatetrap') */
static CallInfo *getslow (lua_State *L, CallInfo *ci, StkId base, Instruction i,
                          void *cont, int *prot) {
  LClosure *cl = clLvalue(s2v(ci->func.p));
  StkId ra = base + GETARG_A(i);
  TValue *o = s2v(base + GETARG_B(i)), *key, index;
  lu_byte tag;
  switch (GET_OPCODE(i)) {
    case OP_GETTABUP:
      o = cl->upvals[GETARG_B(i)]->v.p; key = cl->p->k + GETARG_C(i); break;
    case OP_GETTABLE: key = s2v(base + GETARG_C(i)); break;
    case OP_GETI: setivalue(&index, GETARG_C(i)); key = &index; break;
    case OP_SELF: setobj2s(L, ra + 1, o);  /* FALLTHROUGH */
    default:
      lua_assert(GET_OPCODE(i) == OP_GETFIELD || GET_OPCODE(i) == OP_SELF);
      key = cl->p->k + GETARG_C(i);
  }
  if (ttisinteger(key)) { luaV_fastgeti(o, ivalue(key), s2v(ra), tag); }
  else luaV_fastget(o, key, s2v(ra), luaH_get, tag);
  if (!tagisempty(tag)) return NULL;
  *prot = 1;
  return luaJ_mmget(L, ci, o, key, ra, tag, cont);
}

/* the same for a store: o[key] = v, and '__newindex' */
static CallInfo *setslow (lua_State *L, CallInfo *ci, StkId base, Instruction i,
                          void *cont, int *prot) {
  LClosure *cl = clLvalue(s2v(ci->func.p));
  TValue *o = s2v(base + GETARG_A(i)), *key, index;
  TValue *v = TESTARG_k(i) ? cl->p->k + GETARG_C(i) : s2v(base + GETARG_C(i));
  Table *t;
  CallInfo *nci = NULL;
  int hres = HNOTATABLE;
  switch (GET_OPCODE(i)) {
    case OP_SETTABUP:
      o = cl->upvals[GETARG_A(i)]->v.p; key = cl->p->k + GETARG_B(i); break;
    case OP_SETTABLE: key = s2v(base + GETARG_B(i)); break;
    case OP_SETI: setivalue(&index, GETARG_B(i)); key = &index; break;
    default:
      lua_assert(GET_OPCODE(i) == OP_SETFIELD);
      key = cl->p->k + GETARG_B(i);
  }
  t = ttistable(o) ? hvalue(o) : NULL;
  if (t != NULL && ttisinteger(key)) {
    if (luaJ_append(L, t, ivalue(key), v, 0)) {
      *prot = 1; return NULL;
    }
    luaH_fastseti(t, ivalue(key), v, hres);
  }
  else if (t != NULL) {
    if (GET_OPCODE(i) == OP_SETTABLE && ttisshrstring(key)) hintnodes(L, t);
    if (GET_OPCODE(i) == OP_SETFIELD && !ttisnil(v) &&
        luaJ_t1select(cl->p)[pcRel(ci->u.l.savedpc, cl->p)].tpl != NULL)
      revive(L, t, key);
    /* the templates mostly come here with a key that is not there: in a small table it
       need not be looked for first */
    if (t->lsizenode <= 2 && ttisshrstring(key) && !ttisnil(v) &&
        newfield(L, t, key, v)) { *prot = 1; return NULL; }
    hres = luaH_pset(t, key, v);
  }
  if (hres == HOK) { luaV_finishfastset(L, o, v); return NULL; }
  *prot = 1;
  if (hres == HNOTFOUND && ttisshrstring(key) && newfield(L, t, key, v))
    return NULL;
  if (t == NULL || t->metatable == NULL ||
      (nci = luaJ_mmset(L, ci, o, key, v, cont)) == NULL)
    luaV_finishset(L, o, key, v, hres);
  return nci;
}

/*
** Slow path of every table get/set stencil (GETTABUP, GETTABLE, GETI,
** GETFIELD, SELF, SETTABUP, SETTABLE, SETI, SETFIELD), TAIL-called with
** the stencil signature (JIT_PN, like 'luaJ_h_callslow'), so that
** the stencils' fast paths need no stack frame.  The stencil has done
** 'savestate' (savedpc = PC1, L->top = ci->top); the instruction is
** savedpc[-1].  Its fast attempts have no visible side effects, so this
** does the whole instruction from scratch, as its case in
** luaV_execute (lvm.c), then the 'Protect' tail: reload base, poll the
** trap when luaV_finishget/luaV_finishset ran (lvm.c's Protect covers
** only those; with hooks on: exit before pc+1 = savedpc, X1), go on at
** 'cont' (the stencil's CONT).
*/
JIT_PN uintptr_t luaJ_h_tabslow (lua_State *L, CallInfo *ci, StkId base,
                          void *cont) {
  Instruction i = ci->u.l.savedpc[-1];
  int prot;
  CallInfo *nci;
  {  /* (no address of a local variable may live on at the tail calls) */
    int p = 0;
    nci = (GET_OPCODE(i) >= OP_SETTABUP && GET_OPCODE(i) <= OP_SETFIELD)
          ? setslow(L, ci, base, i, cont, &p) : getslow(L, ci, base, i, cont, &p);
    prot = p;
  }
  if (nci != NULL) {  /* a metamethod to run (ljit_r_mm.c) */
    JitCont entry = (JitCont)ci_func(nci)->p->jit_entry;
    JIT_CONTINUE(entry, luaJ_h_tabslow, nci, nci->func.p + 1, NULL);
  }
  base = ci->func.p + 1;  /* 'Protect' */
  /* only after luaV_finishget/finishset, as lvm.c: a hit of the fast
     path there does not refresh the interpreter's trap */
  if (prot && luaJ_trapped(L, ci))
    return (uintptr_t)ci | J_INTERP;  /* before pc+1 (X1), as savedpc is */
  { JIT_CONTINUE((JitCont)cont, luaJ_h_tabslow, ci, base, NULL); }
}


#undef ok


/*
** GC barrier of a fast table set ('luaC_barrierback' with the barrier
** needed), TAIL-called so that the stencil needs no frame; 'cont' is
** the stencil's CONT.  luaC_barrierback_ only marks: no GC step, no
** stack movement, nothing to poll.
*/
JIT_PN uintptr_t luaJ_h_tabbarrier (lua_State *L, CallInfo *ci, StkId base,
                             Table *h, void *cont) {
  luaC_barrierback_(L, obj2gco(h));
  { JIT_CONTINUE((JitCont)cont, luaJ_h_tabbarrier, ci, base, NULL, NULL); }
}


/* an array part for 't', which has none, if there is memory */
static int newarray (lua_State *L, Table *t, unsigned na) {
  Value *a = cast(Value *, partalloc(L, ARRBYTES(na)));
  if (a == NULL) return 0;
  t->array = a + na;  /* between values and tags */
  *lenhint(t) = na / 2u;
  memset(getArrTag(t, 0), LUA_VEMPTY, na);
  t->asize = na;
  return 1;
}

/* the array part that 't', without items, gets when the 'n' items of 'from' after the first
   'f' are stored there one by one: false if that is not simple */
int luaJ_newlist (lua_State *L, Table *t, const Table *from, lua_Unsigned f, lua_Unsigned n) {
  return isdummy(t) && n <= (1u << 24) &&
         luaJ_manyfull(getArrTag(from, f), (unsigned)n) &&
         newarray(L, t, 1u << luaO_ceillog2((unsigned)n));
}

/*
** SETLIST needs 'na' items in the array part ('luaH_resizearray').  A hash
** part of one node stays: it would get the same key again, unless that goes
** to the array.
*/
void luaJ_h_growlist (lua_State *L, Table *t, unsigned na) {
  /* (no "table overflow": all items were on the stack) */
  if (t->asize == 0 && t->lsizenode == 0 && !keyisinteger(gnode(t, 0)))
    if (newarray(L, t, na)) return;
  luaH_resizearray(L, t, na);
}

/*
** OP_NEWTABLE: 'luaH_new', the table in 'ra', then 'luaH_resize'.  (An
** array part alone is made directly: most others have a template.)
*/
void luaJ_h_newtable (lua_State *L, StkId ra, unsigned nh, unsigned na) {
  Table *t = luaH_new(L);  /* memory allocation */
  sethvalue2s(L, ra, t);
  if (nh > 0) luaH_resize(L, t, na, nh);  /* idem */
  else if (na > 0 && !newarray(L, t, na)) luaH_resizearray(L, t, na);
}


/*
** The table of 'tpl', if it can be made without a collection: one that is
** due ('luaC_condGC' after OP_NEWTABLE) or memory that is short are for
** the stock way (NULL, and nothing has happened).
*/
static inline __attribute__((always_inline))
Table *copytpl (lua_State *L, const JitTpl *tpl, unsigned asize, unsigned abytes, l_mem total) {
#if defined(HARDMEMTESTS) || defined(EMERGENCYGCTESTS)
  UNUSED(L); UNUSED(tpl); UNUSED(asize); UNUSED(abytes); UNUSED(total);
  return NULL;  /* (these collect at every allocation) */
#else
  global_State *g = G(L);
  Table *t;
  char *a = NULL, *n = NULL;
  lu_byte *tag;
  unsigned i;
  if (l_unlikely(g->GCdebt <= total))
    return NULL;
  t = (Table *)tplalloc(g, NULL, LUA_TTABLE, sizeof(Table));
  if (l_unlikely(t == NULL)) return NULL;
  *t = tpl->t;
  if (abytes > 0) {
    a = (char *)tplalloc(g, NULL, 0, abytes);
    if (l_unlikely(a == NULL)) goto nomem;
    t->array = (Value *)a + asize;  /* between values and tags */
    *lenhint(t) = asize / 2u;
    tag = getArrTag(t, 0);
    /* (the template's size, read each time, or GCC calls memset; 0 for 'luaJ_f_copylist') */
    NOVECTOR _Pragma("GCC unroll 1")
    for (i = 0; i < tpl->t.asize; i++) tag[i] = LUA_VEMPTY;
  }
  if (tpl->nbytes > 0) {
    n = (char *)tplalloc(g, NULL, 0, tpl->nbytes);
    if (l_unlikely(n == NULL)) goto nomem;
    t->node = (Node *)(n + tpl->nhead);
    if (sizenode(t) == 2) memcpy(t->node, tpl->t.node, 2 * sizeof(Node));
    else if (sizenode(t) == 4) memcpy(t->node, tpl->t.node, 4 * sizeof(Node));
    else memcpy(t->node, tpl->t.node, tpl->nbytes - tpl->nhead);
    if (tpl->nhead > 0)
      LASTFREE(t->node) = t->node + (LASTFREE(tpl->t.node) - tpl->t.node);
  }
  g->GCdebt -= total;
  t->marked = luaC_white(g);  /* 'luaC_newobj' */
  t->next = g->allgc;
  g->allgc = obj2gco(t);
  return t;
 nomem:
  if (a != NULL) tplalloc(g, a, abytes, 0);
  tplalloc(g, t, sizeof(Table), 0);
  return NULL;
#endif
}

Table *luaJ_h_newtpl (lua_State *L, JitTpl *tpl) {
  return copytpl(L, tpl, tpl->t.asize, tpl->abytes, tpl->total);
}


/*
** {table.unpack(a[0])}, for a region ('vcopylist'); a[1]: the template of the constructor.
** A copy that is refused for the collector's sake alone makes it due
*/
int luaJ_f_copylist (lua_State *L, StkId a, int n) {
  const Table *mt;
  Table *t = hvalue(s2v(a)), *c;
  const JitTpl *tpl = (const JitTpl *)(uintptr_t)ivalue(s2v(a + 1));
  unsigned i, size, abytes;
  l_mem total;
  int full = 1;
  UNUSED(n);
  mt = t->metatable;
  if (!checknoTM(mt, TM_LEN)) return -1;
  size = cast_uint(luaH_getn(L, t));
  if (size > t->asize ||  /* (some are in the hash part) */
      size >= 100000) return -1;  /* ("too many results to unpack") */
  if (size > 0) {
    full = luaJ_manyfull(getArrTag(t, 0), size);
    if (!full && !checknoTM(mt, TM_INDEX)) return -1;
  }
  abytes = (size > 0) ? (unsigned)ARRBYTES(size) : 0;
  total = tpl->total + (l_mem)abytes;
  if ((c = copytpl(L, tpl, size, abytes, total)) == NULL) {
    if (total < 4096 && G(L)->GCdebt > 0) luaE_setdebt(G(L), 0);
    return -1;
  }
  if (size > 0) {
    c->asize = size;
    memcpy(c->array - size, t->array - size, size * sizeof(Value));
    memcpy(getArrTag(c, 0), getArrTag(t, 0), size);
  }
  if (!full)
    for (i = 0; i < size; i++)  /* (nil, as SETLIST has it) */
      if (tagisempty(*getArrTag(c, i))) *getArrTag(c, i) = LUA_VNIL;
  sethvalue2s(L, L->top.p, c);
  L->top.p++;
  return 1;
}
#undef okl


/*
** Table 't', maybe a copy of a template by 'tpl' that not all of its fields are stored
** into yet, gets only the keys that have a value, in their order, as the stock functions
** put them; if 'no' is the first one without, those after it, too.  (One that is no copy, as
** a collection was due, has just these places already.)  0: not done, since a hook got hold
** of it and changed it, or 'no', if it is no NULL, has a value.
*/
int luaJ_tplplaces (lua_State *L, Table *t, const JitTpl *tpl, const TString *no) {
  const Table *b = &tpl->t;
  TString *ks[MAXTPLNODES];
  TValue v[MAXTPLNODES];
  unsigned j, n = 0, all = 0;
  int first;
  Node *top;
  for (j = 0; j < sizenode(t); j++) all += !isempty(gval(gnode(t, j)));
  for (j = 0; n < all && j < tpl->n; j++) {
    TString *key = keystrval(gnode(b, tpl->at[j]));
    const TValue *o = luaH_Hgetshortstr(t, key);
    if (isempty(o)) continue;  /* (also if absent) */
    setobj(L, &v[n], o);
    if (key == no) return 0;
    ks[n++] = key;
  }
  if (n != all || t->metatable != NULL || sizenode(t) != sizenode(b)) return 0;
  first = (j == n && j < tpl->n && keystrval(gnode(b, tpl->at[j])) == no);
  clearnodes(t, t->lsizenode >= 3);
  top = t->node + sizenode(t);
  for (j = 0; j < n; j++)
    setobj(L, gval(newnode(t->node, sizenode(t) - 1u, ks[j], &top)), &v[j]);
  if (first) {
    if (isblack(t)) luaC_barrierback_(L, obj2gco(t));
    while (++j < tpl->n)
      setempty(gval(newnode(t->node, sizenode(t) - 1u, keystrval(gnode(b, tpl->at[j])), &top)));
  }
  if (t->lsizenode >= 3) LASTFREE(t->node) = top;
  return 1;
}


/* The key of node 'n' goes from a table with 'lastfree', if all others are where they would be
   without it: no search for a free node came by, so it is at its own place, and no other key
   wanted that one */
static int dropkey (Table *t, Node *n) {
  if (gnext(n) != 0 || n >= LASTFREE(t->node)) return 0;
  setnilkey(n);
  gnode(t, 0)->u.lid = 0;
  return 1;
}

/*
** A SETFIELD of a constructor's key gets nil.  The stock functions put no key into the
** table then, so that later ones get other places.  (Often nothing else moves.  Else a
** second nil takes all keys without a value away: for later ones nothing is left to do)
*/
JIT_PN uintptr_t luaJ_h_nilfield (lua_State *L, CallInfo *ci, StkId base, const JitTpl *tpl,
                           void *cont) {
  Instruction i = ci->u.l.savedpc[-1];
  Table *t = hvalue(s2v(base + GETARG_A(i)));
  const TValue *key = &clLvalue(s2v(ci->func.p))->p->k[GETARG_B(i)];
  const TValue *v = luaH_Hgetshortstr(t, tsvalue(key));
  int gone = isabstkey(v) ? !hasdead(t, key) :
             t->lsizenode >= 3 && isempty(v) && dropkey(t, nodefromval(v));
  if (!(gone && t->metatable == NULL) && !luaJ_tplplaces(L, t, tpl, tsvalue(key))) {
    /* (clang's musttail wants the signature of the caller) */
    __typeof__(&luaJ_h_nilfield) slow = (__typeof__(slow))(void *)luaJ_h_tabslow;
    JIT_MUSTTAIL return slow(L, ci, base, (const JitTpl *)cont, NULL);
  }
  { JIT_CONTINUE((JitCont)cont, luaJ_h_nilfield, ci, base, NULL, NULL); }
}


/*
** May instruction 'i' run between a NEWTABLE for register 'r' and the
** SETFIELD of one of its keys?  Only if it surely goes on after it or to
** a later instruction, and neither changes 'r' nor lets the table out.
*/
static int tplskips (const Proto *q, Instruction i, int r) {
  const Proto *p;
  OpCode op = GET_OPCODE(i);
  int k;
  if (op == OP_JMP) return GETARG_sJ(i) >= 0;
  if (op == OP_SETLIST && GETARG_A(i) == r) return GETARG_vB(i) != 0;  /* (else: may resize) */
  if (op == OP_CLOSURE)
    for (p = q->p[GETARG_Bx(i)], k = 0; k < p->sizeupvalues; k++)
      if (p->upvalues[k].instack && p->upvalues[k].idx == r) return 0;
  if (op == OP_CLOSE || op == OP_TBC || (op >= OP_TAILCALL && op <= OP_TFORLOOP)) return 0;
  return !luaJ_touches(q, i, r);
}


/* the template 'tpl' of a table without keys, but with room for 'na' items, as OP_SETLIST
   makes it; or NULL */
const JitTpl *luaJ_tplitems (const JitTpl *tpl, unsigned na) {
  JitTpl *base = tpl->base, *c;
  if (na > MAXTPLARRAY) return NULL;
  for (c = base; c != NULL; c = c->next)
    if (c->base == base && isdummy(&c->t) && c->t.asize == na) return c;
  if ((c = (JitTpl *)malloc(sizeof(JitTpl))) == NULL) return NULL;
  *c = *base;
  c->t.asize = na; c->pc = c->last = 0;  /* (no part of the code makes it) */
  tplsizes(c, 0);
  c->next = base->next; base->next = c;
  return c;
}


/*
** Make the template of the NEWTABLE at 'pc', if it is small, and note it
** for the instruction and for the SETFIELDs of its keys.  These run once
** for each table, in this order, before anything else can see the table:
** no jump leads past one of them or into them.
*/
static void newtpl (JitCtx *J, int pc) {
#if !defined(HARDMEMTESTS) && !defined(EMERGENCYGCTESTS)
  Instruction i = luaJ_instr(J, pc);
  int r = GETARG_A(i), q, end = 0;
  const TValue *ks[MAXTPLNODES];
  unsigned nh = cast_uint(GETARG_vB(i)), na = cast_uint(GETARG_vC(i)), nn = 0, k;
  JitTpl *tpl;
  if (nh > 0) nh = 1u << (nh - 1);
  if (TESTARG_k(i) || nh > MAXTPLNODES || na > MAXTPLARRAY) return;
  tpl = (JitTpl *)calloc(1, sizeof(JitTpl) + (nh + 1) * sizeof(Node));
  if (tpl == NULL) return;
  tpl->base = tpl;
  tpl->next = J->tpls; J->tpls = tpl;
  tpl->t.tt = LUA_VTABLE;
  setdummy(&tpl->t);
  tpl->t.node = (Node *)(tpl + 1);  /* (no value) */
  luaH_resize(J->L, &tpl->t, 0, 0);  /* just sets the dummy node */
  tpl->t.asize = na;
  tplsizes(tpl, nh);
  J->pcinfo[pc].tpl = tpl; tpl->pc = pc; tpl->reg = r;
  for (q = pc + 2; nn < nh && q < J->sizecode && J->from[q] >= pc; q++) {
    i = luaJ_instr(J, q);
    if (GET_OPCODE(i) == OP_SETFIELD && GETARG_A(i) == r) {
      const TValue *key = luaJ_k(J, GETARG_B(i));
      TValue one;
      setivalue(&one, 1);
      if (q < end || (!TESTARG_k(i) && GETARG_C(i) == r) ||
          strncmp(getshrstr(tsvalue(key)), "__", 2) == 0 ||
          !tagisempty(luaH_getshortstr(&tpl->t, tsvalue(key), &one)))
        break;
      if (TESTARG_k(i) && ttisnil(luaJ_k(J, GETARG_C(i)))) continue;  /* no key */
      setivalue(&one, 1);
      luaH_set(J->L, &tpl->t, key, &one);  /* (there is room) */
      J->pcinfo[q].tpl = tpl; tpl->last = q;
      ks[nn++] = key;
    }
    else if (!tplskips(J->p, i, r)) break;
    else if (GET_OPCODE(i) == OP_JMP && q + 1 + GETARG_sJ(i) > end)
      end = q + 1 + GETARG_sJ(i);
    else if (GET_OPCODE(i) == OP_LFALSESKIP && q + 2 > end)
      end = q + 2;
  }
  tpl->t.flags |= maskflags;  /* 'luaH_new' */
  for (k = 0; k < nn; k++)  /* (a new key may have moved others) */
    tpl->at[k] = cast_byte((const Node *)(const void *)
        luaH_Hgetshortstr(&tpl->t, tsvalue(ks[k])) - tpl->t.node);
  tpl->n = cast_byte(nn);
  for (k = 0; k < nh; k++) setempty(gval(gnode(&tpl->t, k)));
  luaJ_givelid(J->L, &tpl->t);
#else
  UNUSED(J); UNUSED(pc);
#endif
}


/*
** Stencil for the instruction at 'pc' (an opcode this family owns), or
** JIT_ST_NONE for the default 'jit_st_<OPNAME>' (or the exit stub).
*/
int luaJ_select_table (JitCtx *J, int pc) {
  Instruction i = luaJ_instr(J, pc);
  int k = (int)getarg(i, POS_k, 1);  /* RKC is a constant? EXTRAARG? */
  if (GET_OPCODE(i) == OP_NEWTABLE) newtpl(J, pc);
  if (J->pcinfo[pc].tpl != NULL)
    return GET_OPCODE(i) == OP_NEWTABLE ? JIT_ST_NEWTABLE__t :
           k ? JIT_ST_SETFIELD__tk : JIT_ST_SETFIELD__t;
  switch (GET_OPCODE(i)) {
    case OP_SETTABUP: return k ? JIT_ST_SETTABUP__k : JIT_ST_SETTABUP;
    case OP_SETTABLE: return k ? JIT_ST_SETTABLE__k : JIT_ST_SETTABLE;
    case OP_SETI: return k ? JIT_ST_SETI__k : JIT_ST_SETI;
    case OP_SETFIELD: return k ? JIT_ST_SETFIELD__k : JIT_ST_SETFIELD;
    case OP_NEWTABLE: return k ? JIT_ST_NEWTABLE__k : JIT_ST_NEWTABLE;
    case OP_SETLIST: return k ? JIT_ST_SETLIST__k : JIT_ST_SETLIST;
    default: return JIT_ST_NONE;  /* default stencil */
  }
}

#endif
