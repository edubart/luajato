/*
** $Id: ljit_limits.h $
** Copy-and-patch JIT: thresholds and limits
** See Copyright Notice in lua.h
**
** Each can be given when Lua is built: make JITDEFS='-DLUAJ_MAXCODE=128'.  Those with
** the name of an environment variable can also be changed by it, for each state when
** it is created (ljit.h).  Nothing fails at a limit: what is too large for tier 2 runs
** in tier 1, and what finds no room for its code in the interpreter.
*/

#ifndef ljit_limits_h
#define ljit_limits_h

/*
** When something is compiled (LUA_JIT_THRESHOLD)
*/
/* calls and back-edges of a function until tier 1 compiles it */
#if !defined(LUAJ_HOT1)
#define LUAJ_HOT1	64
#endif

/* those in tier-1 code until tier 2 compiles a loop or function.  This costs far more,
   which runs of a few milliseconds do not get back */
#if !defined(LUAJ_HOT2)
#define LUAJ_HOT2	1024
#endif

/* a function waits so many times as long as a loop: its callers often inline it, or a loop
   in it is enough */
#if !defined(LUAJ_HOTFUN)
#define LUAJ_HOTFUN	4
#endif

/* after so many KB of tier-2 code what is new waits twice as long, after twice as many three
   times, and so on up to LUAJ_HOTMOST times: few of many regions pay soon.  A loop whose count
   says that it will run that long does not wait */
#if !defined(LUAJ_HOTCODE)
#define LUAJ_HOTCODE	16
#endif
#if !defined(LUAJ_HOTMOST)
#define LUAJ_HOTMOST	8
#endif

/* bytes of that code which no longer count for each bytecode of a loop or function that ran
   LUAJ_HOT2 times before it was compiled: compiling them takes about as long.  So a program
   that loads new code all the time, and runs it long, does not wait more and more */
#if !defined(LUAJ_HOTPAID)
#define LUAJ_HOTPAID	50
#endif

/* failures of a check until its region gets another version, times the size of the
   region ('worthwhile', ljit_v_learn.c) */
#if !defined(LUAJ_HOTFAIL)
#define LUAJ_HOTFAIL	256
#endif


/* bytecodes of a loop or function: a longer one stays in the interpreter if each turn or call
   has to run more than an eighth of so many.  Their code (200 to 400 bytes each) would be read
   from memory again each time, which takes 2 to 9 times as long */
#if !defined(LUAJ_MAXBODY)
#define LUAJ_MAXBODY	8000
#endif

/* bytes of tier-1 code made so far, from which on functions wait longer until they are
   compiled: a program with so much may go on loading functions that run once, or has more of
   them than the caches hold */
#if !defined(LUAJ_MUCHCODE)
#define LUAJ_MUCHCODE	((size_t)512 << 10)
#endif

/* its code counts no more once it is freed if one of its loops had so many times LUAJ_HOT1
   turns in it, or it so many calls: loading text again and again pays then */
#if !defined(LUAJ_PAYS)
#define LUAJ_PAYS	4
#endif


/*
** The code of a state
*/
/* MB of addresses for it, taken in one piece (LUA_JIT_MAXCODE) */
#if !defined(LUAJ_MAXCODE)
#define LUAJ_MAXCODE	64
#endif

/* KB: a region whose versions have so much code gets no more of them */
#if !defined(LUAJ_MAXVERSIONS)
#define LUAJ_MAXVERSIONS	768
#endif

/* instructions: compiling a region takes time in proportion to its whole function.  When
   those looked at add up to this (0.1 s), a function with thousands of loops gets no
   more regions */
#if !defined(LUAJ_MAXWORK)
#define LUAJ_MAXWORK	(1u << 25)
#endif

/* layouts of tables that get a number, for regions to go by, up to 65535.  They take 136 bytes
   each once they are used */
#if !defined(LUAJ_MAXLAYOUTS)
#define LUAJ_MAXLAYOUTS	32768
#endif


/*
** One region.  A loop that is too large leaves its inner loops to regions of their own
*/
/* bytecodes from its start to its end (LUA_JIT_MAXREGION) */
#if !defined(LUAJ_MAXREGION)
#define LUAJ_MAXREGION	8000
#endif

/* bytecodes of all functions inlined into it (LUA_JIT_MAXINLINE) */
#if !defined(LUAJ_MAXINLINE)
#define LUAJ_MAXINLINE	900
#endif

/* how many of them are in each other, up to 4: there are templates for no more */
#if !defined(LUAJ_MAXDEPTH)
#define LUAJ_MAXDEPTH	4
#endif

/* values, 400 to 32000 (they are numbers of 15 bits; LUA_JIT_MAXVALUES).  The compiler's
   other tables have room in proportion */
#if !defined(LUAJ_MAXVALUES)
#define LUAJ_MAXVALUES	32000
#endif

/* less than so many values and stores are looked at to find one that was made before: so
   the time for a region grows only in proportion to its values, up to about 50 ms */
#if !defined(LUAJ_MAXSEEN)
#define LUAJ_MAXSEEN	256
#endif

/* loops, up to 200 */
#if !defined(LUAJ_MAXLOOPS)
#define LUAJ_MAXLOOPS	32
#endif

/* tables that are not made while nothing needs them, up to 64 (see 'vobhas') */
#if !defined(LUAJ_MAXOBJECTS)
#define LUAJ_MAXOBJECTS	60
#endif


#if LUAJ_MAXDEPTH > 4 || LUAJ_MAXLOOPS > 200 || LUAJ_MAXOBJECTS > 64 || \
    LUAJ_MAXLAYOUTS > 65535
#error "a limit of the JIT is too large"
#endif

/* the ones that can be changed at run time */
typedef struct JitLimits {
  int region, inl, values;
} JitLimits;

#endif
