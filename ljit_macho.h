/*
** $Id: ljit_macho.h $
** Copy-and-patch JIT on macOS, whose object files (Mach-O) have no attribute
** 'alias': the second names of library functions, by which the JIT knows them.
** The makefile puts this in front of the files that have them, with
** ALIAS_<file> defined.
** See Copyright Notice in lua.h
*/

#define alias(name)	unused	/* (what is left is a declaration) */
/* (each old one has its address taken, so it is there, by this name) */
#define ALIAS(new,old)	__asm__(".globl _" #new "\n.set _" #new ", _" #old);

#if defined(ALIAS_lbaselib)
ALIAS(luaJ_ipairsaux, ipairsaux)
ALIAS(luaJ_ipairs, luaB_ipairs)
ALIAS(luaJ_pairs, luaB_pairs)
ALIAS(luaJ_next, luaB_next)
ALIAS(luaJ_pcall, luaB_pcall)
ALIAS(luaJ_error, luaB_error)
ALIAS(luaJ_finishpcall, finishpcall)
#elif defined(ALIAS_lmathlib)
ALIAS(luaJ_random, math_random)
#elif defined(ALIAS_lcorolib)
ALIAS(luaJ_yield, luaB_yield)
#endif
