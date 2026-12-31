/*
** $Id: ljit_s_tm.c $
** Copy-and-patch JIT, tier 2: slots, constructors, fields and items of arrays,
** for values in registers (ljit_v_code.c)
** See Copyright Notice in lua.h
**
** Integer and float registers of a region pass through.  What needs a helper leaves
** through X0 before any side effect that is not idempotent: tier 1 runs the
** instruction again.
**
** More of them are in ljit_s_tn.c (numbers in arrays) and ljit_s_tl.c (loops, strings,
** library functions): GCC compiles the three files at the same time.
*/

#define ljit_s_tm_c

#include "ljit_s_tm.h"


/* the table has layout B ('luaJ_givelid'): all its keys are known.  One without a
   number gets it */
#define LID(t)  \
JIT_STENCIL(lid_##t) {  \
  Table *h = PH(t);  \
  int id;  \
  if (jit_likely(h->node->u.lid == JIT_U32(B))) JIT_NEXT();  \
  T_COLDREGS();  \
  T2_KEEP(id = luaJ_h_haslid(L, h, (int)JIT_U32(B)))  \
  if (t == 5) I(5) = (lua_Integer)(uintptr_t)h;  \
  if (id) JIT_NEXT();  \
  JIT_GOTO(X0); }
T2_ID(LID)


/*
** Constructors.  newt_5_<k>: the copy of template PC1 in the scratch register, or X0;
** F0 to F<k-1> and the integers are preserved (as in t2_fcall, ljit_s_t2.c).
** nset: a field of such a table, which has the key at the node of hole B, no
** metatable, and needs no barrier: it is new, and no collection runs in between.
*/
#define NEWT(k)  \
JIT_STENCIL(newt_5_##k) {  \
  Table *t; T2_KEEP(t = luaJ_h_newtpl(L, (JitTpl *)JIT_U64(PC1)))  \
  FDEADS7(k)  \
  if (jit_unlikely(t == NULL)) JIT_GOTO(X0);  \
  I(5) = (lua_Integer)(uintptr_t)t; JIT_NEXT(); }
T2_FD7(NEWT)


/* slot RA: its tag is the constant B (vise: with bit 4); a boolean from its tag; and
   the tag of what was stored there: B, a string's, a boolean's */
JIT_STENCIL(vis) { T2_X0IF(!JIT_EQ8(rawtt(JIT_vRA), B)) JIT_NEXT(); }
JIT_STENCIL(vise) {
  lu_byte g = rawtt(JIT_vRA) | 0x10;
  T2_X0IF(!JIT_EQ8(g, B)) JIT_NEXT(); }
/* F7 = the number in slot RA, which is the same as a float; its tag */
JIT_STENCIL(vslotn) {
  const TValue *v = JIT_vRA;
  if (ttisinteger(v)) {
    T2_X0IF(!JIT_EXACT(ivalue(v)))
    F(7) = cast_num(ivalue(v));
  }
  else {
    T2_X0IF(!ttisfloat(v))
    F(7) = fltvalue(v);
  }
  JIT_NEXT();
}
/* I5 = 0 if slot RA is nil, else 1: it has the tag B */
JIT_STENCIL(vslotis_5) {
  T2_X0IF(!JIT_EQ8(rawtt(JIT_vRA), B) && !ttisstrictnil(JIT_vRA))
  I(5) = !ttisstrictnil(JIT_vRA);
  JIT_NEXT();
}
/* the value in slot RA goes to the address I5 + SC, and its tag to I5 + KI */
JIT_STENCIL(vputa_5) {
  char *p = (char *)(uintptr_t)I(5);
  *(Value *)(void *)(p + JIT_DISP(SC)) = JIT_vRA->value_;
  *(lu_byte *)(p + JIT_DISP(KI)) = rawtt(JIT_vRA);
  JIT_NEXT();
}
JIT_STENCIL(vsloti_5) { I(5) = rawtt(JIT_vRA); JIT_NEXT(); }
/* slot RA becomes the value at the address I5 + SC with the tag at I5 + KI */
JIT_STENCIL(vgetn_5) {
  const char *p = (const char *)(uintptr_t)I(5);
  JIT_vRA->value_ = *(const Value *)(const void *)(p + JIT_DISP(SC));
  settt_(JIT_vRA, *(const lu_byte *)(p + JIT_DISP(KI)));
  JIT_NEXT();
}
/* Id = the number of extra arguments; slot RA becomes the one with number I5 >= 1, or nil */
#define VNEXTRA(d)  \
JIT_STENCIL(vnextra_##d) { I(d) = JIT_CI->u.l.nextraargs; JIT_NEXT(); }
T2_ID(VNEXTRA)
JIT_STENCIL(vextra_5) {
  lua_Unsigned n = cast_uint(JIT_CI->u.l.nextraargs), left = n - l_castS2U(I(5));
  if (left < n) {
    setobjs2s(L, JIT_RA, base - 2 - l_castU2S(left));
  }
  else { setnilvalue2s(JIT_RA); }
  JIT_NEXT();
}
/* are the values in slots RA and RB equal?  X0: maybe by '__eq' */
JIT_STENCIL(vsame_5) {
  const TValue *a = JIT_vRA, *b = JIT_vRB;
  int same;
  if (rawtt(a) == rawtt(b) && !ttisfloat(a) &&
      (a->value_.i == b->value_.i || ttisnil(a) || ttisboolean(a))) same = 1;
  else if (ttypetag(a) != ttypetag(b)) {
    lua_Number na, nb;
    int exact = jit_exact(a, &na) && jit_exact(b, &nb);
    same = exact && luai_numeq(na, nb);
    T2_X0IF(ttisnumber(a) && ttisnumber(b) && !exact)
    T2_X0IF(ttisstring(a) && ttisstring(b) &&  /* (one of 'lua_pushexternalstring' may be as short) */
            tsslen(tsvalue(a)) == tsslen(tsvalue(b)))
  }
  else if (ttisfloat(a)) same = luai_numeq(fltvalue(a), fltvalue(b));
  else {
    same = 0;
    T2_X0IF((ttistable(a) && (hvalue(a)->metatable != NULL ||
                              hvalue(b)->metatable != NULL)) ||
            ttisfulluserdata(a) || ttislngstring(a))
  }
  I(5) = same;
  JIT_NEXT();
}
/* I5 = the metatable of the value in slot RA, or 0; X0: it has a "__metatable" */
JIT_STENCIL(vmtof_5) {
  const TValue *x = JIT_vRA;
  const Table *mt = ttistable(x) ? hvalue(x)->metatable :
                    ttisfulluserdata(x) ? uvalue(x)->metatable : G(L)->mt[ttype(x)];
  if (mt != NULL) {
    const TString *k = luaJ_name(L, NM_META);
    const Node *n = MAINPOS(mt, k->hash);
    while (1) {
      T2_X0IF(keyisshrstr(n) && keystrval(n) == k)
      if (jit_likely(gnext(n) == 0)) break;
      n += gnext(n);
    }
  }
  I(5) = (lua_Integer)(uintptr_t)mt;
  JIT_NEXT();
}
/* is the value in slot RA the string PC0 with the tag B? */
JIT_STENCIL(vanyeq_5) {
  const TValue *a = JIT_vRA;
  int same = JIT_EQ8(rawtt(a), B) && val_(a).gc == (GCObject *)JIT_U64(PC0);
  if (jit_unlikely(ttislngstring(a))) {  /* (see 'vshort') */
    T_COLDREGS();
    T2_KEEP(same = luaS_eqstr(tsvalue(a), (TString *)JIT_U64(PC0)))
  }
  I(5) = same;
  JIT_NEXT();
}
/* is it the integer PC0 (a small one: a float has it, too)? */
JIT_STENCIL(vanyeqi_5) {
  const TValue *a = JIT_vRA;
  const lua_Integer k = l_castU2S(JIT_U64(PC0));
  if (jit_likely(ttisinteger(a))) I(5) = ivalue(a) == k;
  else I(5) = ttisfloat(a) && luai_numeq(fltvalue(a), cast_num(k));
  JIT_NEXT();
}
/* are the values in slots RA and RB equal, whatever their '__eq'? */
JIT_STENCIL(vraweq_5) {
  const TValue *a = JIT_vRA, *b = JIT_vRB;
  int same;
  if (jit_likely(rawtt(a) == rawtt(b) && !ttisfloat(a) && !ttislngstring(a)))
    same = a->value_.i == b->value_.i || ttisnil(a) || ttisboolean(a);
  else if (ttype(a) != ttype(b)) same = 0;
  else {
    T_COLDREGS();
    T2_KEEP(same = luaV_rawequalobj(a, b))
  }
  I(5) = same;
  JIT_NEXT();
}
JIT_STENCIL(vbool_5) { I(5) = rawtt(JIT_vRA) >> 4; JIT_NEXT(); }
JIT_STENCIL(vsome_5) { I(5) = !ttisnil(JIT_vRA); JIT_NEXT(); }
/* slot RA := the constant PC0 with the tag B; the pointer in register d with the tag B;
   the string there; the boolean there */
JIT_STENCIL(vputk) {
  JIT_vRA->value_.i = l_castU2S(JIT_V64(PC0)); JIT_SET8(JIT_vRA->tt_, B) JIT_NEXT(); }
#define VPUTP(d)  \
JIT_STENCIL(vputp_##d) { JIT_vRA->value_.i = I(d); JIT_SET8(JIT_vRA->tt_, B) JIT_NEXT(); }  \
JIT_STENCIL(vputs_##d) {  \
  JIT_vRA->value_.i = I(d);  \
  settt_(JIT_vRA, ctb(((const GCObject *)(uintptr_t)I(d))->tt)); JIT_NEXT(); }  \
JIT_STENCIL(vputb_##d) { settt_(JIT_vRA, cast_byte(LUA_VFALSE | I(d) << 4)); JIT_NEXT(); }
T2_ID(VPUTP)

/*
** {======================================================
** The value compiler (ljit_v.c): flat memory.  A place is the address in
** register t, plus 8 times register n (for bytes: once; _k: no such register, so
** that I(k) is 0), plus the constant SC
** =======================================================
*/

/* the address, with n taken s times; the byte there; and item n plus SC */
#define VAT(x,s,t)	((char *)(uintptr_t)I(t) + JIT_DISP(SC) + I(x) * (s))
#define VATT(x,t)	(*(lu_byte *)VAT(x, 1, t))
#define VIDX(x)  \
	(__builtin_constant_p(I(x)) ? (lua_Integer)JIT_S32(SC) : JIT_PLUSS32(I(x), SC))
#define VPUTGET(R,ty,fld,x,t,d)  \
JIT_STENCIL(vget##ty##_##d##_##x##_##t) {  \
  R(d) = ((Value *)(void *)VAT(x, 8, t))->fld; JIT_NEXT(); }  \
JIT_STENCIL(vput##ty##_##d##_##x##_##t) {  \
  ((Value *)(void *)VAT(x, 8, t))->fld = R(d); JIT_NEXT(); }
#define VF(x,t,d)	VPUTGET(F, f, n, x, t, d)
#define VI(x,t,d)	VPUTGET(I, i, i, x, t, d)
/* the byte there, a tag, is the constant B */
#define VTAG(x,t)  \
JIT_STENCIL(vtag_##x##_##t) {  \
  T2_X0IF(!JIT_EQ8(VATT(x, t), B))  \
  JIT_NEXT(); }
/* the same with bit 4, which one variant has */
#define VTAGE(x,t)  \
JIT_STENCIL(vtage_##x##_##t) {  \
  T2_X0IF(!JIT_EQ8((lu_byte)(VATT(x, t) | 0x10), B))  \
  JIT_NEXT(); }
/* the byte there := the constant B, or the byte in I5: the tag of the string or of the
   boolean in Id */
#define VPUTT(x,t)  \
JIT_STENCIL(vputt_##x##_##t) {  \
  JIT_SET8(VATT(x, t), B) JIT_NEXT(); }  \
JIT_STENCIL(vputb_5_##x##_##t) {  \
  VATT(x, t) = (lu_byte)I(5); JIT_NEXT(); }
#define VTAGOF(d)  \
JIT_STENCIL(vtagofs_5_##d) {  \
  I(5) = ctb(((GCObject *)(uintptr_t)I(d))->tt); JIT_NEXT(); }  \
JIT_STENCIL(vtagofb_5_##d) { I(5) = LUA_VFALSE | I(d) << 4; JIT_NEXT(); }
T2_ID(VTAGOF)
/* a boolean from its tag there */
#define VGETB(x,t)  \
JIT_STENCIL(vgetb_5_##x##_##t) {  \
  I(5) = VATT(x, t) >> 4; JIT_NEXT(); }
/* the tag there */
#define VGETT(x,t)  \
JIT_STENCIL(vgett_5_##x##_##t) {  \
  I(5) = VATT(x, t); JIT_NEXT(); }
/* Item n + SC of table t (from 0 on) is there and nil or of type B; or the array is
   full up to it and grows: it is 0 then.  X1: tier 1 does it */
#define VGROW(x,t)  \
JIT_STENCIL(grow_##x##_##t) {  \
  {  \
    const Table *h = PH(t);  \
    lua_Unsigned u = l_castS2U(VIDX(x));  \
    if (jit_likely(u < h->asize)) {  \
      lu_byte g = *getArrTag(h, u) & 0x0f;  \
      T2_X0IF(g != 0 && g != (lu_byte)JIT_U32(B))  \
      JIT_NEXT();  \
    }  \
  }  \
  {  \
    int done;  \
    Table *h;  \
    lua_Unsigned u;  \
    T_COLDREGS();  \
    h = PH(t); u = l_castS2U(VIDX(x));  \
    T2_KEEP(done = luaJ_growitem(L, h, u))  \
    if (jit_likely(done > 0)) JIT_NEXT();  \
    if (done < 0) JIT_GOTO(X0);  \
    JIT_GOTO(X1);  \
  } }
/* the value of item u of the array of 'h' (without the 'asm' GCC computes 8 * u first) */
static inline __attribute__((always_inline))
Value *t_arrval (const Table *h, lua_Unsigned u) {
  lua_Integer m = ~l_castU2S(u);
  __asm__ ("" : "+r" (m));
  return &h->array[m];
}
/* Item n + SC of table t (from 0 on) has the type of the name, in the array or not: F7
   or I5 becomes it */
#define VGETA(ty,tt,to,fld,x,t)  \
JIT_STENCIL(vgeta##ty##_##x##_##t) {  \
  const Table *h = PH(t);  \
  const TValue *v;  \
  lua_Unsigned u = l_castS2U(VIDX(x));  \
  if (jit_likely(u < h->asize)) {  \
    T2_X0IF(*getArrTag(h, u) != tt)  \
    to = t_arrval(h, u)->fld; JIT_NEXT();  \
  }  \
  v = t_hgetint(h, l_castU2S(u + 1u));  \
  T2_X0IF(v == NULL || rawtt(v) != tt)  \
  to = v->value_.fld;  \
  JIT_NEXT(); }
#define VGETAS(x,t)  \
  VGETA(f, LUA_VNUMFLT, F(7), n, x, t) VGETA(i_5, LUA_VNUMINT, I(5), i, x, t)
/* slot RA becomes item n + SC of table t, from 0 on */
#define VGET(x,t)  \
JIT_STENCIL(vget_##x##_##t) {  \
  const Table *h = PH(t);  \
  TValue *r = JIT_vRA;  \
  lua_Unsigned u = l_castS2U(VIDX(x));  \
  if (jit_likely(u < h->asize)) {  \
    r->value_ = *t_arrval(h, u); settt_(r, *getArrTag(h, u));  \
    if (!tagisempty(rawtt(r))) JIT_NEXT();  \
  }  \
  else if (!isdummy(h)) {  \
    const TValue *v = t_hgetint(h, l_castU2S(u + 1u));  \
    if (v != NULL && !isempty(v)) {  \
      r->value_ = v->value_; settt_(r, rawtt(v)); JIT_NEXT();  \
    }  \
  }  \
  T2_X0IF(h->metatable != NULL)  \
  setnilvalue(r);  \
  JIT_NEXT(); }
/* slot RA becomes the field 'key' of a table, or what its metatables lead to; or X0:
   that is a function, or far away.  The key is PC0, or I5: a string (vgets), but no
   long one (X0), or another object (vgetv).  RAW: without metatables */
#define VGETF_(nm,t,k,CK,isstr,FIND,RAW)  \
JIT_STENCIL(nm##_5_##t) {  \
  const Table *h = PH(t);  \
  const GCObject *key = (const GCObject *)k;  \
  const TValue *v;  \
  CK  \
  v = FIND;  \
  if (jit_unlikely(v == NULL || isempty(v))) {  \
    int found = (RAW) ? 0 : t_inherited(L, h, key, isstr, &v);  \
    T2_X0IF(found < 0)  \
    if (!found) { setnilvalue(JIT_vRA); JIT_NEXT(); }  \
  }  \
  setobj(L, JIT_vRA, v); JIT_NEXT();  \
}
#define VGETS_(nm,t,k,CK,RAW)	VGETF_(nm, t, k, CK, 1, t_hgetstr(h, gco2ts(key)), RAW)
#define VSHORT	T2_X0IF(key->tt == LUA_VLNGSTR)
#define VGETF(t)  \
  VGETS_(vgetf, t, JIT_U64(PC0), , 0)  VGETS_(vgetfr, t, JIT_U64(PC0), , 1)  \
  VGETS_(vgets, t, (uintptr_t)I(5), VSHORT, 0)  \
  VGETS_(vgetsr, t, (uintptr_t)I(5), VSHORT, 1)  \
  VGETF_(vgetv, t, (uintptr_t)I(5), , 0, t_hgetobj(h, key, ctb(key->tt)), 0)
/* slot RA becomes the item I5 of table t, without metatables */
#define VGETI(t)  \
JIT_STENCIL(vgetir_5_##t) {  \
  const Table *h = PH(t);  \
  lua_Unsigned u = l_castS2U(I(5)) - 1u;  \
  setnilvalue(JIT_vRA);  \
  if (jit_likely(u < h->asize)) {  \
    lu_byte tt = *getArrTag(h, u);  \
    JIT_vRA->value_ = *t_arrval(h, u);  \
    if (!tagisempty(tt)) { settt_(JIT_vRA, tt); }  \
  }  \
  else if (!isdummy(h)) {  \
    const TValue *v = t_hgetint(h, l_castU2S(u + 1u));  \
    if (v != NULL && !isempty(v)) { setobj(L, JIT_vRA, v); }  \
  }  \
  JIT_NEXT(); }
/* needs a store of 'r' to 'h' no barrier? */
#define NOBARRIER(h,r)	(!isblack(obj2gco(h)) || !iscollectable(r) || !iswhite(gcvalue(r)))
/* the field I5, as in 'vgets' and 'vgetv', becomes slot RA; or X1: tier 1 does it */
#define VSETV_(nm,t,FIND)  \
JIT_STENCIL(nm##_5_##t) {  \
  Table *h = PH(t);  \
  GCObject *key = (GCObject *)(uintptr_t)I(5);  \
  TValue *v = NULL;  \
  int done;  \
  if (jit_likely(key->tt != LUA_VLNGSTR)) {  \
    v = FIND;  \
    if (v != NULL &&  \
        NOBARRIER(h, JIT_vRA) &&  \
        !(h->flags & WATCHED) &&  \
        (!isempty(v) || checknoTM(h->metatable, TM_NEWINDEX))) {  \
      if (isempty(v)) invalidateTMcache(h);  \
      v->value_ = JIT_vRA->value_; settt_(v, rawtt(JIT_vRA)); JIT_NEXT();  \
    }  \
  }  \
  { Table *volatile h1 = h; GCObject *volatile key1 = key;  /* (h, key: any register) */  \
    TValue *volatile v1 = v;  \
    T_COLDREGS();  \
    T2_KEEP(done = luaJ_setkey(L, h1, key1, JIT_vRA, v1)) }  \
  if (done) JIT_NEXT();  \
  JIT_GOTO(X1); }
/* the same for the key in slot RB, of any type */
#define VANYKEY_(t,r,raw)  \
JIT_STENCIL(vgetw##r##_##t) {  \
  int done;  \
  T2_KEEP(done = luaJ_getany(PH(t), JIT_vRB, JIT_vRA, raw))  \
  if (jit_likely(done)) JIT_NEXT();  \
  JIT_GOTO(X0); }  \
JIT_STENCIL(vsetw##r##_##t) {  \
  int done;  \
  T2_KEEP(done = luaJ_setany(L, PH(t), JIT_vRB, JIT_vRA, raw))  \
  if (jit_likely(done)) JIT_NEXT();  \
  JIT_GOTO(X1); }
#define VANYKEY(t)	VANYKEY_(t, , 0) VANYKEY_(t, r, 1)  /* (without metatables) */
T2_IR(VANYKEY)
#define VSETV(t)  \
  VSETV_(vsets, t, (TValue *)(uintptr_t)t_hgetstr(h, (const TString *)(const void *)key))  \
  VSETV_(vsetv, t, t_hgetobj(h, key, ctb(key->tt)))
/* the item becomes slot RA, wherever it is; or X1: tier 1 does it */
#define VSET(x,t)  \
JIT_STENCIL(vset_##x##_##t) {  \
  Table *h = PH(t);  \
  lua_Unsigned u = l_castS2U(VIDX(x));  \
  int done;  \
  if (jit_likely(NOBARRIER(h, JIT_vRA))) {  \
    if (jit_likely(u < h->asize)) {  \
      if (!tagisempty(*getArrTag(h, u)) || h->metatable == NULL) {  \
        *t_arrval(h, u) = JIT_vRA->value_; *getArrTag(h, u) = rawtt(JIT_vRA); JIT_NEXT();  \
      }  \
    }  \
    else if (jit_likely(u < INT_MAX)) {  /* (a division needs the stack) */  \
      TValue *v = t_hgetint(h, l_castU2S(u + 1u));  \
      if (v != NULL && !isempty(v)) {  \
        v->value_ = JIT_vRA->value_; settt_(v, rawtt(JIT_vRA)); JIT_NEXT();  \
      }  \
    }  \
  }  \
  { Table *volatile h1 = h; volatile lua_Integer k1 = l_castU2S(u + 1u);  /* (as in VSETV_) */  \
    T_COLDREGS();  \
    T2_KEEP(done = luaJ_setitem(L, h1, k1, JIT_vRA)) }  \
  if (done) JIT_NEXT();  \
  JIT_GOTO(X1); }
/* it must be a boolean, and is a test: to TARGET if it is true ('y'), or false */
#define VTSTB(c,is,not,x,t)  \
JIT_STENCIL(vtstb_##c##_##x##_##t) {  \
  lu_byte tt = VATT(x, t);  \
  if (tt == is) JIT_GOTO(TARGET);  \
  T2_X0IF(tt != not)  \
  JIT_NEXT(); }
/* the same for what was checked before */
#define VTSTC(c,is,x,t)  \
JIT_STENCIL(vtstc_##c##_##x##_##t) {  \
  if (VATT(x, t) == is) JIT_GOTO(TARGET);  \
  JIT_NEXT(); }
#define VTSTBS(x,t)  \
  VTSTB(y, LUA_VTRUE, LUA_VFALSE, x, t) VTSTB(n, LUA_VFALSE, LUA_VTRUE, x, t)  \
  VTSTC(y, LUA_VTRUE, x, t) VTSTC(n, LUA_VFALSE, x, t)
/* a table of 2^B nodes; that at offset SC has the short string PC0 as its key */
#define VKEY(t)  \
JIT_STENCIL(vkey_##t) {  \
  const Table *h = PH(t);  \
  const Node *n = (const Node *)(const void *)((const char *)h->node + JIT_DISP(SC));  \
  T2_X0IF(!JIT_EQ8(h->lsizenode, B))  \
  T2_X0IF(!keyisshrstr(n) || (uint64_t)(uintptr_t)keyval(n).gc != JIT_U64(PC0))  \
  JIT_NEXT(); }
T2_ID(VKEY)
/* I5 = the address of the value that the table in register t has for the string I5
   (vfind; a long one is never found), or for the object I5 with tag B (vfindp); PC1: a nil */
#define VFIND(nm,t,START,SAME)  \
JIT_STENCIL(nm##_5_##t) {  \
  const Table *h = PH(t);  \
  const GCObject *key = (const GCObject *)(uintptr_t)I(5);  \
  const Node *n;  \
  for (n = START; keyval(n).gc != key || !(SAME); n += gnext(n))  \
    if (gnext(n) == 0) { I(5) = JIT_U64(PC1); JIT_NEXT(); }  \
  I(5) = (lua_Integer)(uintptr_t)gval(n);  \
  JIT_NEXT(); }
#define VFINDS(t)  \
  VFIND(vfind, t, MAINPOS(h, ((const TString *)key)->hash), keyisshrstr(n))  \
  VFIND(vfindp, t, T_OBJPOS(h, key), keytt(n) == JIT_U32(B))
T2_IR(VFINDS)
/* the same for the short string PC0 with the hash KI */
#define VFINDK(t)  \
JIT_STENCIL(vfindk_5_##t) {  \
  const Table *h = PH(t);  \
  const Node *n;  \
  for (n = MAINPOSK(h, KI);  \
       jit_unlikely((uint64_t)(uintptr_t)keyval(n).gc != JIT_U64(PC0) || !keyisshrstr(n));  \
       n += gnext(n))  \
    if (gnext(n) == 0) { I(5) = JIT_U64(PC1); JIT_NEXT(); }  \
  I(5) = (lua_Integer)(uintptr_t)gval(n);  \
  JIT_NEXT(); }  \
/* I5 = 0 if the value at I5 is a nil, and the metatables of the table lead to none by the  \
   key PC0; 1 if its tag is B; else it goes to slot RA (a nil: as an absent key) and X0 */  \
JIT_STENCIL(vatis_5_##t) {  \
  const TValue *v = (const TValue *)(uintptr_t)I(5);  \
  TValue *r = JIT_vRA;  \
  if (jit_likely(JIT_EQ8(rawtt(v), B))) { I(5) = 1; JIT_NEXT(); }  \
  if (jit_likely(ttisnil(v))) {  \
    const TValue *x;  \
    if (jit_likely(t_inherited(L, PH(t), (const GCObject *)JIT_U64(PC0), 1, &x) == 0)) {  \
      I(5) = 0; JIT_NEXT();  \
    }  \
  }  \
  r->value_ = v->value_; settt_(r, ttisnil(v) ? LUA_VABSTKEY : rawtt(v));  \
  T2_X0IF(1)  \
  JIT_NEXT(); }
T2_IR(VFINDK)
/* the value at register t has the tag B (vattage: with bit 4; vatnil: is a nil), or as
   before */
#define VATTAG(nm,t,SAME)  \
JIT_STENCIL(nm##_##t) {  \
  const TValue *v = (const TValue *)(const void *)PH(t);  \
  TValue *r = JIT_vRA;  \
  if (jit_likely(SAME)) JIT_NEXT();  \
  r->value_ = v->value_; settt_(r, rawtt(v));  \
  T2_X0IF(1)  \
  JIT_NEXT(); }
#define VATTAGS(t)  \
  VATTAG(vatnil, t, ttisnil(v))  \
  VATTAG(vattag, t, JIT_EQ8(rawtt(v), B))  \
  VATTAG(vattage, t, (lu_byte)(rawtt(v) | 0x10) == (lu_byte)JIT_U32(B))
T2_ID(VATTAGS)
/* the index (register n plus SC, or SC) is one of the array part of the table */
#define VBND(t,x)  \
JIT_STENCIL(vbnd_##x##_##t) {  \
  /* (a constant that is not negative can be a part of the comparison) */  \
  T2_X0IF(l_castS2U(__builtin_constant_p(I(x)) ? (lua_Integer)JIT_DISP(SC) : VIDX(x)) >=  \
          PH(t)->asize)  \
  JIT_NEXT(); }

/* most of the above: of a table in register t, and of the item or place n of it */
#define VPLACE(t,x)  \
  VTAG(x, t) VTAGE(x, t) VPUTT(x, t) VGETB(x, t) VGETT(x, t) VTSTBS(x, t)  \
  VGROW(x, t) VGET(x, t) VSET(x, t) VGETAS(x, t)  \
  T2_FD7(VF, x, t) T2_IS(VI, x, t)
#define VTABLE(t)  \
  VGETF(t) VGETI(t) VSETV(t) T2_IR(VPLACE, t) VPLACE(t, k) T2_IS(VBND, t) VBND(t, k)
T2_ID(VTABLE)

/* }====================================================== */
