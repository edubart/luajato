/*
** $Id: ljit_s_arith.h $
** Copy-and-patch JIT: arithmetic shared by tier-1 and tier-2 stencils
** See Copyright Notice in lua.h
*/

#ifndef ljit_s_arith_h
#define ljit_s_arith_h

#include "ljit_stencil.h"


/* operations of lvm.c on integers (l_addi, ...) and on floats (llimits.h) */
#define ji_add(a,b)	intop(+, a, b)
#define ji_sub(a,b)	intop(-, a, b)
#define ji_mul(a,b)	intop(*, a, b)
#define ji_band(a,b)	intop(&, a, b)
#define ji_bor(a,b)	intop(|, a, b)
#define ji_bxor(a,b)	intop(^, a, b)
#define ji_shl(a,b)	jit_shiftl(a, b)
#define ji_shr(a,b)	jit_shiftl(a, intop(-, 0, b))  /* luaV_shiftr */
#define jf_add(a,b)	luai_numadd(L, a, b)
#define jf_sub(a,b)	luai_numsub(L, a, b)
#define jf_mul(a,b)	luai_nummul(L, a, b)
#define jf_div(a,b)	luai_numdiv(L, a, b)

/* copies of luaV_shiftl, luaV_idiv and luaV_mod (lvm.c), so that they inline;
   the last two for divisors other than 0 and -1.  (A division of 32 bits is
   faster, on older CPUs several times) */
static inline __attribute__((always_inline))
lua_Integer jit_shiftl (lua_Integer x, lua_Integer y) {
  if (y < 0) {  /* shift right? */
    if (y <= -l_numbits(lua_Integer)) return 0;
    else return intop(>>, x, -y);
  }
  else {  /* shift left */
    if (y >= l_numbits(lua_Integer)) return 0;
    else return intop(<<, x, y);
  }
}

static inline __attribute__((always_inline))
lua_Integer jit_idiv (lua_Integer m, lua_Integer n) {
  lua_Integer q;
  if (JIT_FITS32(m, n)) return (lua_Integer)((uint32_t)m / (uint32_t)n);
  q = m / n;
  if ((m ^ n) < 0 && m % n != 0)
    q -= 1;
  return q;
}

static inline __attribute__((always_inline))
lua_Integer jit_mod (lua_Integer m, lua_Integer n) {
  lua_Integer r;
  if (JIT_FITS32(m, n)) return (lua_Integer)((uint32_t)m % (uint32_t)n);
  r = m % n;
  if (r != 0 && (r ^ n) < 0)
    r += n;
  return r;
}

#endif
