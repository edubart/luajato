/*
** $Id: ljit_s_tl.c $
** Copy-and-patch JIT, tier 2: loops over arrays and tables, lengths, barriers,
** strings and library functions, for values in registers
** See Copyright Notice in lua.h
*/

#define ljit_s_tl_c

#include "ljit_s_tm.h"


#if defined(__SSE2__)
typedef char T2Tags __attribute__((vector_size(16), aligned(1)));
typedef uint64_t T2Tags2 __attribute__((vector_size(16)));
/* the tags from p on, 32 at a time, while more than 32 are left before 'e' */
#define T2_TAGS32(p,e,x,M,LEAVEIF)  \
  if (p < e - 32) {  \
    const T2Tags y_ = (T2Tags)((T2Tags2){0} + (x)), m_ = (T2Tags)((T2Tags2){0} + (M));  \
    do {  \
      const T2Tags *t_ = (const T2Tags *)(const void *)p;  \
      LEAVEIF(__builtin_ia32_pmovmskb128((T2Tags)(((t_[0] | m_) == y_) &  \
                                         ((t_[1] | m_) == y_))) != 0xffff)  \
      p += 32;  \
    } while (p < e - 32);  \
  }
#else
#define T2_TAGS32(p,e,x,M,LEAVEIF)
#endif


/* the items of the table in register t from index I5 plus KO on, up to that
   plus SC times register c (or a constant), are there (X1) and all have
   the tag that PC1 has 8 times ('e': or its variant without bit 4).  VSAME: how many
   of 8 tags are the same, from the last one down */
#define VSAME(w)	(JIT_CLZ(w) >> 3)
#define VALLIF(c)	if (jit_unlikely(c)) goto other;
/* a tag from p on differs: does the first that does say that there is no item yet? */
#define VALLOTHER(p,x,M)  \
 other:  \
  while (((*(p) | (M)) & 0xff) == ((x) & 0xff)) (p)++;  \
  if (tagisempty(*(p))) JIT_GOTO(X1);  \
  JIT_GOTO(X0);
#define VALL(nm,t,c,N,M)  \
JIT_STENCIL(nm##_5_##t##_##c) {  \
  const Table *h = PH(t);  \
  lua_Integer n = (N) * (lua_Integer)JIT_S32(SC);  \
  lua_Unsigned u = l_castS2U(JIT_KEYPLUS(I(5))) - 1u, v = u + l_castS2U(n);  \
  uint64_t w, x = JIT_V64(PC1);  \
  const lu_byte *p, *e;  \
  if (jit_unlikely(l_castS2U(N) >= h->asize || u >= h->asize || v >= h->asize))  \
    JIT_GOTO(X1);  \
  if (n < 0) { u = v; n = -n; }  \
  p = getArrTag(h, u);  \
  /* the last 8 (of fewer, those before the first: values and size are there) */  \
  __builtin_memcpy(&w, p + n - 7, 8);  \
  w = (w | (M)) ^ x;  \
  if (jit_unlikely(VSAME(w) <= n)) {  \
    VALLIF(n < 8 || w != 0)  \
    e = p + n + 1;  \
    T2_TAGS32(p, e, x, (M), VALLIF)  \
    for (; p < e - 8; p += 8) {  \
      __builtin_memcpy(&w, p, 8);  \
      VALLIF((w | (M)) != x)  \
    }  \
  }  \
  JIT_NEXT();  \
  VALLOTHER(p, x, (M)) }
/* the same for step 1 (u: the first), and from index 1 on (vall0, vall0e) */
#define VALL1(nm,t,c,N,M,U)  \
JIT_STENCIL(nm##_##t##_##c) {  \
  const Table *h = PH(t);  \
  lua_Unsigned u = (U), n = l_castS2U(N);  \
  uint64_t w, x = JIT_V64(PC1);  \
  const lu_byte *p, *e;  \
  if (jit_unlikely((!__builtin_constant_p(U) && u >= h->asize) || n >= h->asize - u))  \
    JIT_GOTO(X1);  \
  p = getArrTag(h, u); e = p + n;  \
  __builtin_memcpy(&w, e - 7, 8);  \
  w = (w | (M)) ^ x;  \
  if (jit_unlikely(l_castS2U(VSAME(w)) <= n)) {  \
    VALLIF(n < 8 || w != 0)  \
    e++;  \
    T2_TAGS32(p, e, x, (M), VALLIF)  \
    for (; p < e - 8; p += 8) {  \
      __builtin_memcpy(&w, p, 8);  \
      VALLIF((w | (M)) != x)  \
    }  \
  }  \
  JIT_NEXT();  \
  VALLOTHER(p, x, (M)) }
#define VALLKC	(*(const lua_Integer *)&JIT_DATA(KC))
#define VALL_C(nm,M,t,c)	VALL(nm, t, c, I(c), M)
#define VALL1_C(nm,M,t,c)  \
  VALL1(nm##1_5, t, c, I(c), M, l_castS2U(JIT_KEYPLUS(I(5))) - 1u)  \
  VALL1(nm##0, t, c, I(c), M, 0)
#define VALL_(nm,M,t)  \
  T2_IRS(VALL_C,nm,M,t) VALL(nm, t, k, VALLKC, M)  \
  T2_IRS(VALL1_C,nm,M,t) VALL1(nm##0, t, k, VALLKC, M, 0)
#define VALLS(t)	VALL_(vall, 0, t) VALL_(valle, 0x1010101010101010u, t)
T2_IR(VALLS)

/* I5 := how many items of the table in register t, from index I5 + 1 on, have the
   tag B ('e': or its variant without bit 4).  After them 'ipairs' must end:
   with no item in the array part, nor in the hash part, nor by '__index' ('m': which it
   may have, a table).  Not further than to a multiple of LUAJ_RUN ('vlistend') */
#define BREAKIF(c)	if (c) break;
#define VRUN_(nm,t,M,INHERITS)  \
JIT_STENCIL(nm##_5_##t) {  \
  Table *h = PH(t);  \
  lua_Unsigned u = l_castS2U(I(5)), n = h->asize;  \
  lua_Integer c = 0;  \
  if (jit_likely(u < n)) {  \
    lua_Unsigned m = (u | (LUAJ_RUN - 1)) + 1;  \
    const lu_byte *b = getArrTag(h, u), *p = b, *e = b + ((m < n ? m : n) - u);  \
    uint64_t w, x = JIT_U32(B) * (uint64_t)0x0101010101010101u;  \
    __asm__("" : "+r"(x));  \
    T2_TAGS32(p, e, x, M, BREAKIF)  \
    for (; e - p >= 8; p += 8) {  \
      __builtin_memcpy(&w, p, 8);  \
      if ((w = (w | (M)) ^ x) != 0) { p += JIT_CTZ(w) >> 3; goto end; }  \
    }  \
    if (p < e) {  /* the last 8; before the first tag are the values and the size */  \
      __builtin_memcpy(&w, e - 8, 8);  \
      w = ((w | (M)) ^ x) >> (8 - (e - p)) * 8;  \
      p = (w != 0) ? p + (JIT_CTZ(w) >> 3) : e;  \
    }  \
   end:  \
    T2_X0IF(p < e && !tagisempty(*p))  \
    c = p - b; u += l_castS2U(c);  \
  }  \
  if (u >= n && jit_unlikely(!isdummy(h))) {  \
    const TValue *v;  \
    T_COLDREGS();  \
    v = t_hgetint(h, l_castU2S(u + 1u));  \
    T2_X0IF(v != NULL && !isempty(v))  \
  }  \
  if (!checknoTM(h->metatable, TM_INDEX)) {  \
    int r;  \
    T_COLDREGS();  \
    INHERITS  \
    T2_X0IF(r)  \
  }  \
  I(5) = c;  \
  JIT_NEXT(); }
#define RUNM	T2_KEEP(r = luaJ_h_inherits(L, h, l_castU2S(u + 1u)))
#define VRUN(t)  \
	VRUN_(vrun, t, 0, r = 1;) VRUN_(vrune, t, 0x1010101010101010u, r = 1;)  \
	VRUN_(vrunm, t, 0, RUNM) VRUN_(vrunme, t, 0x1010101010101010u, RUNM)
T2_IR(VRUN)

/* I5 = the entry after I5 of the table in register t, which has no array part: a
   node, 0 before the first and after the last one; the same of indices, for a table
   that has nothing else; the node whose key is what slot RA has */
#define VNEXT(t)  \
JIT_STENCIL(vnexth_5_##t) {  \
  const Table *h = PH(t);  \
  const Node *n = (const Node *)(uintptr_t)I(5), *e = gnode(h, sizenode(h));  \
  if (n != NULL) n++;  \
  else { T2_X0IF(h->asize != 0) n = gnode(h, 0); }  \
  while (jit_likely(n < e) && jit_unlikely(isempty(gval(n)))) n++;  \
  if (jit_unlikely(n >= e)) n = NULL;  \
  I(5) = (lua_Integer)(uintptr_t)n; JIT_NEXT(); }  \
JIT_STENCIL(vnexta_5_##t) {  \
  Table *h = PH(t);  \
  lua_Unsigned u = l_castS2U(I(5)), n = h->asize;  \
  while (u < n && tagisempty(*getArrTag(h, u))) u++;  \
  if (jit_unlikely(u >= n)) { T2_X0IF(!isdummy(h)) u = ~(lua_Unsigned)0; }  \
  I(5) = l_castU2S(u + 1u); JIT_NEXT(); }  \
JIT_STENCIL(vnopairs_##t) {  \
  const Table *mt = PH(t)->metatable;  \
  T2_X0IF(mt != NULL && !t_lacks(mt, luaJ_name(L, NM_PAIRS)))  \
  JIT_NEXT(); }  \
JIT_STENCIL(vnextk_5_##t) {  \
  int more;  \
  T2_KEEP(more = luaJ_nextkey(L, PH(t), JIT_vRA, (StkId)(void *)JIT_vRB))  \
  if (jit_unlikely(more < 0)) JIT_GOTO(X0);  \
  if (!more) { setnilvalue(JIT_vRB); setnilvalue(JIT_vRB + 1); }  \
  I(5) = more; JIT_NEXT(); }  \
JIT_STENCIL(vnode_5_##t) {  \
  const Table *h = PH(t);  \
  const Node *n;  \
  T2_KEEP(n = luaJ_nodeof(h, JIT_vRA))  \
  T2_X0IF(n == NULL || h->asize != 0)  \
  I(5) = (lua_Integer)(uintptr_t)n; JIT_NEXT(); }
T2_IR(VNEXT)

/* slot RA has the item with the index in register n of the table in register t */
#define VITEM(t,n)  \
JIT_STENCIL(vitem_##n##_##t) {  \
  const Table *h = PH(t);  \
  const TValue *v = JIT_vRA;  \
  lua_Unsigned u = l_castS2U(I(n)) - 1u;  \
  T2_X0IF(u >= h->asize)  \
  T2_X0IF(*getArrTag(h, u) != rawtt(v) ||  \
          (h->array[(lua_Integer)~u].i != v->value_.i && !ttisboolean(v)))  \
  JIT_NEXT(); }
#define VITEMS(t)	T2_ID(VITEM,t)
T2_IR(VITEMS)

/* an integer that is the same as a float; slot RA has a float: as an integer if In is
   the tag of one; slot RA becomes nil if In is 0 */
#define VFITI(n)  \
JIT_STENCIL(vfiti_##n) {  \
  T2_X0IF(!JIT_EXACT(I(n)))  \
  JIT_NEXT(); }  \
JIT_STENCIL(vint_##n) {  \
  if (I(n) == LUA_VNUMINT) setivalue(JIT_vRA, (lua_Integer)fltvalue(JIT_vRA));  \
  JIT_NEXT(); }  \
JIT_STENCIL(vnil_##n) {  \
  if (I(n) == 0) setnilvalue(JIT_vRA);  \
  JIT_NEXT(); }
/* the float in Fd, if its tag It is that of an integer: could be one, and exact as
   the result of two of them (no NaN: x % 0); 0.0 for -0.0 */
#define VFIX(d,t)  \
JIT_STENCIL(vfitf_##d##_##t) {  \
  T2_X0IF(I(t) == LUA_VNUMINT && l_mathop(fabs)(F(d)) >= 0x1p50)  \
  JIT_NEXT(); }  \
JIT_STENCIL(vfix_##d##_##t) {  \
  if (I(t) == LUA_VNUMINT) {  \
    T2_X0IF(!(l_mathop(fabs)(F(d)) < 0x1p53))  \
    F(d) += 0.0;  \
  }  \
  JIT_NEXT(); }
#define VFIXS(d)	T2_ID(VFIX,d)
T2_ID(VFITI)
T2_FD7(VFIXS)

/* Id = where the running closure has upvalue UVB; the length of a table */
#define VMISC(t,d)  \
JIT_STENCIL(vlen_##d##_##t) {  \
  Table *h = PH(t);  \
  if (jit_unlikely(!T_NOLEN(h))) JIT_GOTO(X0);  \
  T_LENGTH(h, n, { I(d) = (lua_Integer)n; JIT_NEXT(); },  \
              { lua_Unsigned n_; T_COLDREGS(); T2_KEEP(n_ = luaH_getn(L, h))  \
                I(d) = l_castU2S(n_); JIT_NEXT(); }) }
#define VUPV(d)  \
JIT_STENCIL(vupv_##d) {  \
  I(d) = (lua_Integer)(uintptr_t)JIT_UPVAL()->v.p; JIT_NEXT(); }  \
T2_IS(VMISC,d)
T2_ID(VUPV)
/* the object in Id is stored into the table in register t, or into upvalue UVB; and
   something else is stored over a method, or over nil */
#define VBARR(t,d)  \
JIT_STENCIL(vbarr_##d##_##t) {  \
  Table *h = PH(t);  \
  Value v;  \
  v.gc = (GCObject *)(uintptr_t)I(d);  \
  JIT_BARRIERNEXT(h, ctb(LUA_VTABLE), v) }
#define VBARR_T(t)  \
  T2_IR(VBARR,t) VBARR(t,5)  \
JIT_STENCIL(vwatch_##t) {  \
  Table *h = PH(t);  \
  if (jit_unlikely(h->flags & WATCHED))  \
    (void)T_CHANGED(h);  \
  JIT_NEXT(); }  \
JIT_STENCIL(vbaru_##t) {  \
  UpVal *uv = JIT_UPVAL();  \
  GCObject *o = (GCObject *)(uintptr_t)I(t);  \
  if (jit_likely(!isblack(uv) || !iswhite(o)))  \
    JIT_NEXT();  \
  T_COLDREGS();  \
  T2_KEEP(luaC_barrier_(L, obj2gco(uv), o))  \
  JIT_NEXT(); }
T2_ID(VBARR_T)
/* strings, by pointer: Id = the length of that in register s; where its characters
   are; the byte at I5 plus register i or SC (long ones: of any kind) */
#define VSTR(s,d)  \
JIT_STENCIL(vslen_##d##_##s) {  \
  const TString *s_ = VSP(s);  \
  I(d) = (lua_Integer)tsslen(s_); JIT_NEXT(); }  \
JIT_STENCIL(vsptr_##d##_##s) {  \
  I(d) = (lua_Integer)(uintptr_t)getstr(VSP(s)); JIT_NEXT(); }
#define VSP(s)	((const TString *)(uintptr_t)I(s))
#define VBYTE(d,nm,i)  \
JIT_STENCIL(vbyte_5_##d##_##nm) {  \
  I(d) = *(const lu_byte *)((uintptr_t)I(5) + (uintptr_t)(i)); JIT_NEXT(); }
#define VBYTE_D(d,i)	VBYTE(d, i, JIT_PLUSS32(I(i), SC))
/* is register i plus SC, unsigned, less than n? */
#define VBELOW(i,n)  \
JIT_STENCIL(vbelow_##i##_##n) {  \
  T2_X0IF((lua_Unsigned)JIT_PLUSS32(I(i), SC) >= l_castS2U(I(n)))  \
  JIT_NEXT(); }
/* Id = the string of the byte in register b */
#define VCHAR(b,d)  \
JIT_STENCIL(vchar_##d##_##b) {  \
  TString *c = jit_bytestr(G(L), (unsigned)I(b) & 0xff);  \
  if (jit_unlikely(c == NULL)) JIT_GOTO(X0);  \
  I(d) = (lua_Integer)(uintptr_t)c; JIT_NEXT(); }
#define VSTRS(r)  \
  T2_IS(VSTR, r) VBYTE(r, k, JIT_S32(SC)) T2_IR(VBYTE_D, r) T2_IS(VBELOW, r) T2_IS(VCHAR, r)
T2_ID(VSTRS)
/* the function PC0 of ljit_r_lib.c with the B values from slot RA on; its results
   follow them.  The first k floats are kept.  It did nothing: X0: for now, since
   there is no memory without the collector; X1: it does not know such values */
#define VFAST(k)  \
JIT_STENCIL(vfast_##k) {  \
  StkId a = JIT_RA;  \
  int n = (int)JIT_U32(B);  \
  T_COLDREGS();  \
  L->top.p = a + n;  \
  T2_KEEP(n = ((JitLibFn)JIT_U64(PC0))(L, a, n))  \
  L->top.p = L->ci->top.p;  \
  FDEADS7(k)  \
  if (jit_unlikely(n < 0)) {  \
    if (G(L)->GCdebt <= 0 || G(L)->strt.nuse >= G(L)->strt.size) JIT_GOTO(X0);  \
    JIT_GOTO(X1); }  \
  JIT_NEXT(); }  \
/* I5 = are the strings I5 and F7, by pointer, equal?  Or: PC0 of them */  \
JIT_STENCIL(vstreq_5_##k) {  \
  VSTR2  \
  lua_Integer r = (a == b);  \
  if (!r && jit_unlikely(!strisshr(a) || !strisshr(b)))  \
    T2_KEEP(r = luaS_eqstr(a, b))  \
  FDEADS7(k)  \
  I(5) = r; JIT_NEXT(); }  \
JIT_STENCIL(vstrtab_5_##k) {  /* two tables; 2: one may have a '__eq' that says it */  \
  VSTR2  \
  lua_Integer r = (a == b);  \
  if (!r && jit_unlikely(!checknoTM(gco2t(obj2gco(a))->metatable, TM_EQ) ||  \
                         !checknoTM(gco2t(obj2gco(b))->metatable, TM_EQ)))  \
    T2_KEEP(r = luaJ_f_tabeq(L, gco2t(obj2gco(a)), gco2t(obj2gco(b))))  \
  FDEADS7(k)  \
  I(5) = r; JIT_NEXT(); }  \
JIT_STENCIL(vstrfn_5_##k) {  \
  VSTR2  \
  int r;  \
  T2_KEEP(r = ((int (*) (lua_State *, void *, void *))JIT_U64(PC0))(L, a, b))  \
  FDEADS7(k)  \
  I(5) = r; JIT_NEXT(); }
/* I5 = string.sub of the string in slot RA, from I5 to F7, an integer, too */
#define VSUB(k)  \
JIT_STENCIL(vsub_5_##k) {  \
  const TString *s = gco2ts(JIT_vRA->value_.gc);  \
  lua_Integer j;  \
  TString *r;  \
  __builtin_memcpy(&j, &F(7), sizeof(j));  \
  if (I(5) != j ||  \
      jit_unlikely((r = jit_charstr(G(L), s, j)) == NULL)) {  \
    T_COLDREGS();  \
    T2_KEEP(r = luaJ_h_substr(L, s, I(5), j))  \
    FDEADS7(k)  \
    if (jit_unlikely(r == NULL)) JIT_GOTO(X0);  \
    I(5) = (lua_Integer)(uintptr_t)r; JIT_NEXT(); }  /* (else floats are copied) */  \
  I(5) = (lua_Integer)(uintptr_t)r; JIT_NEXT(); }
T2_FD7(VSUB)
/* is the string in register t the constant at KC?  To TARGET if so ('y'), or if not.
   A constant with few characters is always a short string, so no other short string
   equals it.  (volatile: a load in each way, or GCC takes a register for it) */
#define VSTRKC	(*(volatile const lua_Integer *)(const volatile void *)&JIT_DATA(KC))
#define VSTRK(c,is,t)  \
JIT_STENCIL(vstrk##c##_##t) {  \
  int r = (I(t) == VSTRKC);  \
  if (!r && jit_unlikely(!strisshr((TString *)(uintptr_t)I(t))))  \
    T2_KEEP(r = luaS_eqstr((TString *)(uintptr_t)I(t), (TString *)(uintptr_t)VSTRKC))  \
  if (r == is) JIT_GOTO(TARGET);  \
  JIT_NEXT(); }
T2_ID(VSTRK, y, 1) T2_ID(VSTRK, n, 0)
#define VSTR2  \
  uint64_t b_;  \
  TString *a = (TString *)(uintptr_t)I(5), *b;  \
  __builtin_memcpy(&b_, &F(7), sizeof(b_)); b = (TString *)(uintptr_t)b_;
T2_FD7(VFAST)
/* F7 = the bits of I5 */
JIT_STENCIL(vfbits_5) {
  lua_Integer i = I(5); __builtin_memcpy(&F(7), &i, sizeof(i)); JIT_NEXT(); }
/* math.random, with its state, a userdata, in register s: a float in F7; I5 = 0 to
   I5 */
#define VRST(s)	((uint64_t *)getudatamem((Udata *)(uintptr_t)I(s)))
#define VRND(s)  \
JIT_STENCIL(vrndf_##s) {  \
  F(7) = (lua_Number)(int64_t)(nextrand(VRST(s)) >> 11) * 0x1p-53;  \
  JIT_NEXT(); }  \
JIT_STENCIL(vrndi_5_##s) {  \
  uint64_t *s_ = VRST(s);  \
  I(5) = l_castU2S(randomto(s_, l_castS2U(I(5)))); JIT_NEXT(); }
T2_ID(VRND)

/* the address in register t is (is not) that of slot RB (of a slot below RB) */
#define VUPS(t)  \
JIT_STENCIL(vups_##t) {  \
  T2_X0IF((char *)(uintptr_t)I(t) != (char *)JIT_vRB)  \
  JIT_NEXT(); }  \
JIT_STENCIL(vnups_##t) {  \
  T2_X0IF((size_t)((char *)(uintptr_t)I(t) - (char *)base) < JIT_U32(RB))  \
  JIT_NEXT(); }  \
JIT_STENCIL(vself_##t) {  /* it is the running closure */  \
  T2_X0IF((GCObject *)(uintptr_t)I(t) != gcvalue(s2v(base - 1)))  \
  JIT_NEXT(); }
T2_ID(VUPS)
/* slot RA = I5 - Ic (m: slot RB) + KO: a loop's index, from its last value and count */
#define VREST(c,x)  \
JIT_STENCIL(vrest_5_##c) {  \
  lua_Integer i_ = I(5) - (x); TValue *v_ = JIT_vRA;  \
  setivalue(v_, JIT_KEYPLUS(i_)); JIT_NEXT(); }
#define VREST_D(c)	VREST(c, I(c))
T2_IR(VREST_D) VREST(m, val_(JIT_vRB).i)  /* (it has no tag there) */
/* the end of a turn: count in c, index in i, the step SC */
#define VLOOP(c,i)  \
JIT_STENCIL(vloop_##c##_##i) {  \
  I(i) = JIT_PLUSS32(I(i), SC);  \
  JIT_DECJNZ(I(c), loop);  \
  JIT_NEXT();  \
 loop: ;  \
  JIT_GOTO(TARGET); }
/* the same, which look for hooks themselves, once in many turns: X0 as before the step */
#if defined(LUAJ_T2CHECK) || !defined(JIT_DECJNZP)
#undef JIT_DECJNZP
#if defined(LUAJ_T2CHECK)
#define POLLTURNS	4u
#else
#define POLLTURNS	65536u
#endif
#define JIT_DECJNZP(c,l,p)	{  \
	lua_Unsigned c_ = l_castS2U(c); (c) = l_castU2S(c_ - 1u);  \
	if (c_ % POLLTURNS != 0) goto l;  \
	if (c_ != 0) goto p; }
#endif
#define VPOLL(nm,c,STEP,BACK)  \
JIT_STENCIL(nm) {  \
  STEP;  \
  JIT_DECJNZP(I(c), loop, poll);  \
  JIT_NEXT();  \
 loop: ;  \
  JIT_GOTO(TARGET);  \
 poll: LUAJ_COLDLABEL;  \
  if (jit_likely(!T2_HOOKED)) JIT_GOTO(TARGET);  \
  I(c)++; BACK;  \
  JIT_GOTO(X0); }
/* (the empty asm: else GCC keeps the old 'i' beside the new one) */
#define VLOOPP(c,i)  \
  VPOLL(vloopp_##c##_##i, c,  \
        I(i) = JIT_PLUSS32(I(i), SC); __asm__("" : "+r"(I(i))),  \
        I(i) = intop(-, I(i), JIT_S32(SC)))
#define VLOOP_C(c)	T2_IRS(VLOOP,c) T2_IRS(VLOOPP,c)  \
  VPOLL(vcountp_##c, c, (void)0, (void)0)  \
JIT_STENCIL(vcount_##c) {  \
  JIT_DECJNZ(I(c), loop);  \
  JIT_NEXT();  \
 loop: ;  \
  JIT_GOTO(TARGET); }
T2_IR(VLOOP_C)
/* (the count is in slot RA) */
#if !defined(JIT_DECJNZM)
#define JIT_DECJNZM(c,l)	do { if ((c)-- != 0) goto l; } while (0)
#endif
JIT_STENCIL(vcount_m) {
  JIT_DECJNZM(val_(JIT_vRA).i, loop);
  JIT_NEXT();
 loop: ;
  JIT_GOTO(TARGET);
}
