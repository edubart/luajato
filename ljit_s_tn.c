/*
** $Id: ljit_s_tn.c $
** Copy-and-patch JIT, tier 2: numbers in arrays, integers or floats, for float
** registers
** See Copyright Notice in lua.h
*/

#define ljit_s_tn_c

#include "ljit_s_tm.h"


/* the array in register t; the place there of the tag of item n (KI), and of its value
   (SC) for m = -n.  (Without the 'asm' GCC computes t + n - 9 * n for that, and with
   the same 'm' for two ways it adds before both) */
#define VNUMAT(t,n)  \
  char *arr = (char *)(uintptr_t)I(t);  \
  lu_byte *g = (lu_byte *)arr + (n) + JIT_DISP(KI);  \
  lua_Integer m = -(n);  \
  __asm__ ("" : "+r" (m));
#define VNUMV(m)	((Value *)(void *)(arr + 8 * (m) + JIT_DISP(SC)))
/* Fd = that item, a number that is the same as a float (and not above VMAXITEM, 2^50), and
   I5 = its tag */
#define VNUM(x,t,d)  \
JIT_STENCIL(vnum_5_##d##_##x##_##t) {  \
  VNUMAT(t, I(x))  \
  I(5) = *g;  \
  if (I(5) == LUA_VNUMINT) {  \
    lua_Integer m1 = m, i;  \
    __asm__ ("" : "+r" (m1));  \
    i = VNUMV(m1)->i;  \
    T2_X0IF(l_castS2U((i >> 50) + 1) > 1)  \
    F(d) = cast_num(i);  \
  }  \
  else F(d) = VNUMV(m)->n;  \
  JIT_NEXT(); }
/* Fd = that item, rounded if it has to be */
#define VNUMF(x,t,d)  \
JIT_STENCIL(vnumf_##d##_##x##_##t) {  \
  VNUMAT(t, I(x))  \
  if (*g == LUA_VNUMINT) {  \
    lua_Integer m1 = m;  \
    __asm__ ("" : "+r" (m1));  \
    F(d) = cast_num(VNUMV(m1)->i);  \
  }  \
  else F(d) = VNUMV(m)->n;  \
  JIT_NEXT(); }
/* it becomes Fd, or the integer of the same value if its tag, I5, says so */
#define VPUTN(x,t,d)  \
JIT_STENCIL(vputn_5_##d##_##x##_##t) {  \
  VNUMAT(t, I(x))  \
  if (t == 5) JIT_NEXT();  /* (never used, and GCC would take the array to be 0) */  \
  *g = cast_byte(I(5));  \
  if (I(5) == LUA_VNUMINT) {  \
    lua_Integer m1 = m;  \
    __asm__ ("" : "+r" (m1));  \
    VNUMV(m1)->i = (lua_Integer)F(d);  \
  }  \
  else VNUMV(m)->n = F(d);  \
  JIT_NEXT(); }

#define VNUMS(t,x)  \
  T2_FD7(VPUTN, x, t) T2_FD7(VNUM, x, t) T2_FD7(VNUMF, x, t)
#define VTABLE(t)	T2_IR(VNUMS, t) VNUMS(t, k)
T2_ID(VTABLE)
