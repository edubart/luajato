/*
** $Id: ljit_table.h $
** 'table.sort' and 'table.concat' without the C API, for ltablib.c (which
** includes this after its own functions).  With an order function, and for what is
** not an array of strings, by the same steps as there, since a program can see them.
** An array of integers, of floats or of strings without an order function is
** sorted in its place, since nothing else can run meanwhile.
** See Copyright Notice in lua.h
*/

#ifndef ljit_table_h
#define ljit_table_h

#if defined(LUA_USE_JIT)

#include <stdlib.h>

#include "lapi.h"
#include "ldebug.h"
#include "ldo.h"
#include "lgc.h"
#include "ljit.h"
#include "lobject.h"
#include "lstate.h"
#include "lstring.h"
#include "ltable.h"
#include "lvm.h"

/* the type of all items; S_COLL is for strings ordered by a locale, S_CALL for
   anything ordered by a function */
enum {S_INT = LUA_VNUMINT, S_FLT = LUA_VNUMFLT, S_STR = LUA_TSTRING, S_COLL,
      S_CALL};

/* do strings have the order of their bytes? */
#if defined(__GLIBC__)
#include <langinfo.h>
/* (a number: only the lower half of the pointer is set) */
#define bytesorder()	((uint32_t)(uintptr_t)nl_langinfo(_NL_COLLATE_NRULES) == 0)
#else
#define bytesorder()	0
#endif

#define RADIXMIN	64	/* a radix sort is not slower from this length on */

typedef void (*Sorter) (lua_State *L, IdxT lo, IdxT up, unsigned rnd);

#define item(i)		(*getArrVal(h, (i) - 1))
#define itemtag(i)	(*getArrTag(h, (i) - 1))


/* 'l_strcmp(a, b) < 0' for that order */
l_sinline int strless (const TString *a, const TString *b) {
  size_t la, lb, i;
  const char *x = getlstr(a, la), *y = getlstr(b, lb);
  const size_t l = (la < lb) ? la : lb;
  if (*x != *y) return cast_uchar(*x) < cast_uchar(*y);  /* (or a final '\0') */
  for (i = 0; i + 8 <= l; i += 8) {  /* go past what is equal */
    lua_Integer p, q;
    if (i == 32) {  /* (much is: the library is faster) */
      const int r = memcmp(x + i, y + i, l - i);
      return (r != 0) ? r < 0 : la < lb;
    }
    memcpy(&p, x + i, 8); memcpy(&q, y + i, 8);
    if (p != q) break;
  }
  for (; i < l; i++)
    if (x[i] != y[i]) return cast_uchar(x[i]) < cast_uchar(y[i]);
  return la < lb;
}


/* 'x < y' of strings (for compiled code) */
static __attribute__((noinline)) int collless (lua_State *L, const TValue *x,
                                               const TValue *y) {
  return luaV_lessthan(L, x, y);
}
LUAI_FUNC int luaJ_h_strless (lua_State *L, const TValue *x, const TValue *y);
int luaJ_h_strless (lua_State *L, const TValue *x, const TValue *y) {
  return bytesorder() ? strless(tsvalue(x), tsvalue(y)) : collless(L, x, y);
}


l_sinline int isless (lua_State *L, Value x, Value y, int type) {
  if (type == S_INT) return x.i < y.i;
  else if (type == S_FLT) return luai_numlt(x.n, y.n);
  else if (type == S_STR) return strless(gco2ts(x.gc), gco2ts(y.gc));
  else {
    TValue a, b;
    setsvalue(L, &a, gco2ts(x.gc));
    setsvalue(L, &b, gco2ts(y.gc));
    return luaV_lessthan(L, &a, &b);
  }
}


/*
** With an order function anything can happen between two steps.  So the
** values are in the stack, after the table and the function, and tables and
** calls that are not as usual go through the API, each time.
*/
#define slot(n)		(L->ci->func.p + (n))
enum {S_TABLE = 1, S_FUNC, S_PIVOT, S_X, S_Y};

l_sinline void get (lua_State *L, IdxT i, int to) {
  const TValue *t = s2v(slot(S_TABLE));
  if (l_likely(ttistable(t) && i - 1 < hvalue(t)->asize)) {
    const Table *h = hvalue(t);
    const lu_byte tag = itemtag(i);
    if (l_likely(!tagisempty(tag))) {
      TValue *v = s2v(slot(to));
      farr2val(h, i - 1, tag, v);
      return;
    }
  }
  lua_geti(L, S_TABLE, l_castU2S(i));
  lua_replace(L, to);
}

l_sinline void put (lua_State *L, IdxT i, int from) {
  const TValue *t = s2v(slot(S_TABLE));
  if (l_likely(ttistable(t) && i - 1 < hvalue(t)->asize &&
               !tagisempty(*getArrTag(hvalue(t), i - 1)))) {
    Table *h = hvalue(t);
    const TValue *v = s2v(slot(from));
    obj2arr(h, i - 1, v);
    luaC_barrierback(L, obj2gco(h), v);
  }
  else {
    lua_pushvalue(L, from);
    lua_seti(L, S_TABLE, l_castU2S(i));
  }
}

/* call the order function, as 'luaD_callnoyield' does */
l_sinline int ordered (lua_State *L, int x, int y) {
  const StkId func = L->top.p;
  CallInfo *ci = L->ci->next;
  const TValue *f = s2v(slot(S_FUNC));
  setobj2s(L, func, f);
  setobjs2s(L, func + 1, slot(x));
  setobjs2s(L, func + 2, slot(y));
  L->top.p = func + 3;
  lua_lock(L);
  if (l_likely(ttisLclosure(f) && ci != NULL &&
               clLvalue(f)->p->numparams <= 2 &&
               L->stack_last.p - L->top.p > clLvalue(f)->p->maxstacksize &&
               getCcalls(L) < LUAI_MAXCCALLS - 1)) {
    const Proto *p = clLvalue(f)->p;
    ci->func.p = func;
    ci->top.p = func + 1 + p->maxstacksize;
    ci->callstatus = (1 + 1) | CIST_FRESH;
    ci->u.l.savedpc = p->code;
    L->ci = ci;
    L->nCcalls += nyci;
    luaJ_execute(L, ci);
    L->nCcalls -= nyci;
  }
  else if (l_unlikely(ttisnil(f))) {  /* 'debug.setlocal' in the last call */
    L->top.p = func;
    lua_unlock(L);
    return lua_compare(L, x, y, LUA_OPLT);
  }
  else luaD_callnoyield(L, func, 1);
  lua_unlock(L);
  L->top.p--;
  return !l_isfalse(s2v(L->top.p));
}


/* without one the values are in 'r', and 'h' is the table */
#define GET(i,x)  \
  (type == S_CALL ? get(L, i, x) : (void)(r[x].v = item(i), r[x].tag = itemtag(i)))
#define PUT(i,x)  \
  (type == S_CALL ? put(L, i, x) : (void)(item(i) = r[x].v,  \
     (type == S_INT || type == S_FLT) ? 0 : (itemtag(i) = r[x].tag)))
#define LESS(x,y)  \
  (type == S_CALL ? ordered(L, x, y) : isless(L, r[x].v, r[y].v, type))

/* 'auxsort' and 'partition' */
static inline __attribute__((always_inline)) void sortitems (lua_State *L,
                IdxT lo, IdxT up, unsigned rnd, int type, Sorter self) {
  Table *const h = (type == S_CALL) ? NULL : hvalue(s2v(slot(S_TABLE)));
  struct { Value v; lu_byte tag; } r[S_Y + 1];
  while (lo < up) {
    IdxT i, j, p, n;
    GET(lo, S_X); GET(up, S_Y);
    if (LESS(S_Y, S_X)) { PUT(lo, S_Y); PUT(up, S_X); }
    if (up - lo == 1) return;
    p = (up - lo < RANLIMIT || rnd == 0) ? (lo + up)/2
                                         : choosePivot(lo, up, rnd);
    GET(p, S_X); GET(lo, S_Y);
    if (LESS(S_X, S_Y)) { PUT(p, S_Y); PUT(lo, S_X); }
    else {
      GET(up, S_Y);
      if (LESS(S_Y, S_X)) { PUT(p, S_Y); PUT(up, S_X); }
    }
    if (up - lo == 2) return;
    GET(p, S_PIVOT); GET(up - 1, S_Y);
    PUT(p, S_Y); PUT(up - 1, S_PIVOT);
    for (i = lo, j = up - 1;;) {
      while (i++, GET(i, S_X), LESS(S_X, S_PIVOT))
        if (l_unlikely(i == up - 1))
          luaL_error(L, "invalid order function for sorting");
      while (j--, GET(j, S_Y), LESS(S_PIVOT, S_Y))
        if (l_unlikely(j < i))
          luaL_error(L, "invalid order function for sorting");
      if (j < i) break;
      PUT(i, S_Y); PUT(j, S_X);
    }
    PUT(up - 1, S_X); PUT(i, S_PIVOT);
    if (i - lo < up - i) {
      self(L, lo, i - 1, rnd);
      n = i - lo; lo = i + 1;
    }
    else {
      self(L, i + 1, up, rnd);
      n = up - i; up = i - 1;
    }
    if ((up - lo) / 128 > n) rnd = l_randomizePivot(L);
  }
}

#define SORTER(name,type)  \
static void name (lua_State *L, IdxT lo, IdxT up, unsigned rnd) {  \
  sortitems(L, lo, up, rnd, type, name); }
SORTER(sortints, S_INT)
SORTER(sortflts, S_FLT)
SORTER(sortstrs, S_STR)
SORTER(sortcoll, S_COLL)
SORTER(sortcalls, S_CALL)


/*
** A radix sort: by the bytes of 8-byte keys, from the lowest one.  Keys of numbers
** have their order.  Those of strings are 8 bytes after what all begin with, and
** 'sortitems' orders the strings that are equal there.
*/
typedef struct { lua_Unsigned key; Value v; } Radix;
#define TOPBIT	((lua_Unsigned)1 << 63)

/* where are the 'n' sorted: in 'a' or in 'b'? */
static Radix *sortkeys (Radix *a, Radix *b, size_t n) {
  unsigned count[8][256];
  size_t k;
  unsigned d, i;
  memset(count, 0, sizeof(count));
  for (k = 0; k < n; k++)
    for (d = 0; d < 8; d++) count[d][a[k].key >> 8 * d & 255]++;
  for (d = 0; d < 8; d++) {
    unsigned *c = count[d], sum = 0;
    Radix *t = a;
    if (c[a[0].key >> 8 * d & 255] == n) continue;  /* no difference */
    for (i = 0; i < 256; i++) { const unsigned m = c[i]; c[i] = sum; sum += m; }
    for (k = 0; k < n; k++) b[c[a[k].key >> 8 * d & 255]++] = a[k];
    a = b; b = t;
  }
  return a;
}

/* the bytes of 's' from 'at' on as a key */
l_sinline lua_Unsigned stringkey (const TString *s, size_t at) {
  size_t l, i;
  const char *p = getlstr(s, l);
  lua_Unsigned x = 0;
  for (i = 0; i < 8; i++) x = x << 8 | (at + i < l ? cast_uchar(p[at + i]) : 0);
  return x;
}

/* 0: not done, since there is no memory, or a NaN or -0.0, whose place would show */
static int sortbyradix (lua_State *L, Table *h, unsigned n, int type) {
  Radix *a = (Radix *)malloc(2 * sizeof(Radix) * n), *r;
  unsigned k, j;
  size_t same = 0;
  if (a == NULL) return 0;
  if (type == S_STR) {
    const char *x = getlstr(gco2ts(item(1).gc), same);
    for (k = 2; k <= n && same > 0; k++) {
      size_t l, i = 0;
      const char *y = getlstr(gco2ts(item(k).gc), l);
      if (same > l) same = l;
      while (i < same && x[i] == y[i]) i++;
      same = i;
    }
  }
  for (k = 0; k < n; k++) {
    const Value v = item(k + 1);
    lua_Unsigned x = l_castS2U(v.i);
    if (type == S_STR) x = stringkey(gco2ts(v.gc), same);
    else if (type == S_INT) x ^= TOPBIT;
    else {
      memcpy(&x, &v.n, sizeof(x));
      if (x == TOPBIT || !luai_numeq(v.n, v.n)) { free(a); return 0; }
      x ^= (x & TOPBIT) ? ~(lua_Unsigned)0 : TOPBIT;
    }
    a[k].key = x; a[k].v = v;
  }
  for (k = 1; type != S_STR && k < n && a[k - 1].key <= a[k].key; k++) ;
  r = (k == n) ? a : sortkeys(a, a + n, n);  /* (many lists of numbers are in order already) */
  for (k = 0; k < n; k++) {
    item(k + 1) = r[k].v;
    if (type == S_STR) itemtag(k + 1) = ctb(gco2ts(r[k].v.gc)->tt);
  }
  for (k = 0; type == S_STR && k < n; k = j) {
    for (j = k + 1; j < n && r[j].key == r[k].key; j++) ;
    if (j - k > 1) sortstrs(L, k + 1, j, 0);
  }
  free(a);
  return 1;
}


static int fast_sort (lua_State *L) {
  const TValue *t = s2v(L->ci->func.p + 1);
  if (lua_isnoneornil(L, 2) && lua_istable(L, 1) && luaJ_ownlist(L, hvalue(t))) {
    Table *h = hvalue(t);
    lua_Unsigned n = luaH_getn(L, h), i;
    if (n <= 1) return 0;
    if (n <= h->asize && n < cast_uint(INT_MAX)) {
      int type = itemtag(1), strs = (novariant(type) == LUA_TSTRING);
      for (i = 2; i <= n; i++)
        if (strs ? novariant(itemtag(i)) != LUA_TSTRING : itemtag(i) != type)
          return sort(L);
      if (strs) type = bytesorder() ? S_STR : S_COLL;
      if (n >= RADIXMIN && (type == S_INT || type == S_FLT || type == S_STR) &&
          sortbyradix(L, h, (unsigned)n, type)) ;
      else if (type == S_INT) sortints(L, 1, cast(IdxT, n), 0);
      else if (type == S_FLT) sortflts(L, 1, cast(IdxT, n), 0);
      else if (!strs) return sort(L);
      else if (type == S_STR) sortstrs(L, 1, cast(IdxT, n), 0);
      else sortcoll(L, 1, cast(IdxT, n), 0);
      lua_settop(L, 2);  /* (a return hook sees where the results would be) */
      return 0;
    }
  }
  else if (lua_isfunction(L, 2)) {
    lua_Integer n = (ttistable(t) && luaJ_ownlist(L, hvalue(t)))
                    ? l_castU2S(luaH_getn(L, hvalue(t)))
                    : aux_getn(L, 1, TAB_RW);
    if (n > 1) {
      luaL_argcheck(L, n < INT_MAX, 1, "array too big");
      if (!lua_isnil(L, 2))  /* (a '__len' may have changed it) */
        luaL_checktype(L, 2, LUA_TFUNCTION);
      lua_settop(L, 2);  /* (nothing else stays alive) */
      lua_settop(L, S_Y);
      sortcalls(L, 1, (IdxT)n, 0);
      lua_settop(L, 2);  /* (idem) */
    }
    return 0;
  }
  return sort(L);
}


/* 'addfield'; a string that has room in the buffer is copied from its table */
l_sinline void additem (lua_State *L, luaL_Buffer *b, lua_Integer i) {
  const TValue *t = s2v(L->ci->func.p + 1);
  if (l_likely(ttistable(t))) {
    Table *h = hvalue(t);
    const lua_Unsigned u = l_castS2U(i) - 1u;
    if (u < h->asize && novariant(*getArrTag(h, u)) == LUA_TSTRING) {
      size_t l;
      const char *s = getlstr(gco2ts(getArrVal(h, u)->gc), l);
      if (l <= b->size - b->n) {
        memcpy(b->b + b->n, s, l);
        b->n += l;
        return;
      }
    }
  }
  addfield(L, b, i);
}


/* (a function of its own: what reads the arguments would take its registers) */
static __attribute__((noinline)) int concatitems (lua_State *L,
               const char *sep, size_t lsep, lua_Integer i, lua_Integer last) {
  luaL_Buffer b;
  luaL_buffinit(L, &b);
  for (; i < last; i++) {
    additem(L, &b, i);
    luaL_addlstring(&b, sep, lsep);
  }
  if (i == last)  /* add last value (if interval was not empty) */
    additem(L, &b, i);
  luaL_pushresult(&b);
  return 1;
}


/* a list of strings: with the length known ahead, each is copied once, into the result.
   0: something else is there, or the result is short */
static int concatstrings (lua_State *L, const Table *h, const char *sep, size_t lsep,
                          lua_Unsigned i, lua_Unsigned last) {
  lua_Unsigned k;
  size_t l, size = 0;
  TString *ts;
  char *b;
  if (i - 1u >= last || last > h->asize) return 0;
  for (k = i; k <= last; k++) {
    if (novariant(itemtag(k)) != LUA_TSTRING) return 0;
    l = tsslen(gco2ts(item(k).gc)) + lsep;
    if (l >= MAX_SIZE - size) return 0;
    size += l;
  }
  size -= lsep;
  if (size < LUAL_BUFFERSIZE) return 0;
  lua_lock(L);
  ts = luaS_createlngstrobj(L, size);
  setsvalue2s(L, L->top.p, ts);  /* (there is room: LUA_MINSTACK) */
  L->top.p++;
  b = getlngstr(ts);
  for (k = i; ; k++) {
    const char *s = getlstr(gco2ts(item(k).gc), l);
    memcpy(b, s, l);
    b += l;
    if (k == last) break;
    memcpy(b, sep, lsep);
    b += lsep;
  }
  luaC_checkGC(L);
  lua_unlock(L);
  return 1;
}


static int fast_concat (lua_State *L) {
  size_t lsep;
  const char *sep;
  const TValue *t;
  lua_Integer i, last;
  if (!lua_istable(L, 1)) return tconcat(L);
  last = luaL_len(L, 1);
  sep = luaL_optlstring(L, 2, "", &lsep);
  i = luaL_optinteger(L, 3, 1);
  last = luaL_optinteger(L, 4, last);
  t = s2v(L->ci->func.p + 1);  /* (a '__len' may have changed it) */
  if (ttistable(t) && concatstrings(L, hvalue(t), sep, lsep, l_castS2U(i), l_castS2U(last)))
    return 1;
  return concatitems(L, sep, lsep, i, last);
}

/* (from here on, for the list of functions) */
#define sort		fast_sort
#define tconcat		fast_concat

#endif

#endif
