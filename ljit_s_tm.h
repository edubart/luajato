/*
** $Id: ljit_s_tm.h $
** Copy-and-patch JIT, tier 2: what the stencils for values in registers share
** (ljit_s_tm.c, ljit_s_tn.c, ljit_s_tl.c)
** See Copyright Notice in lua.h
*/

#ifndef ljit_s_tm_h
#define ljit_s_tm_h

#include <math.h>

#include "ljit_stencil.h"
#include "ljit_s_look.h"
#include "ljit_hash.h"
#include "ljit_t2regs.h"

#undef JIT_STENCIL
#undef JIT_NEXT
#undef JIT_GOTO
#define JIT_STENCIL(name)	JIT_PN uintptr_t jit_st_tm_##name (T2_PARAMS)
#define JIT_NEXT()	T2_NEXT()
#define JIT_GOTO(h)	T2_GOTO(h)

/* what follows is rare: it, not the usual path, moves the arguments whose
   registers it needs, and has no value of that path in a register */
#if !defined(JIT_T2_MOVED)
#define JIT_T2_MOVED(r)
#endif
#define T_COLDREGS()  \
	{ __asm__ volatile ("" : : : "memory"); JIT_T2_MOVED(gi1)  \
	  JIT_T2_MOVED(gi2) JIT_T2_MOVED(base) }


#define PH(t)	((Table *)(uintptr_t)I(t))
#define gik	((lua_Integer)0)  /* _k: no register, so that I(k) is 0 */

#endif
