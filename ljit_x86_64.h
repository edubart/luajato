/*
** $Id: ljit_x86_64.h $
** Copy-and-patch JIT: x86-64 backend.  All that the C files know about
** the machine is here (the makefile has the compile flags of the
** stencils, ljitgen_x86_64.lua what the generator knows)
** See Copyright Notice in lua.h
**
** Interface every backend provides (included by ljit.h):
**
** to all files
**   JIT_PN: attribute of the stencils' calling convention: L, ci and base
**     in the first three argument registers, at least 6 arguments in
**     registers; preserve_none where the compiler has it
**   JIT_ARCH_JUMPSIZE: size of a stencil's final jump to a code hole
**     (JitStencil.tail_hole), dropped when it leads to the next item
**   JIT_ARCH_PAD: byte that fills gaps in the code (traps if executed)
**   luaJ_numop2_(ins,r,a,b): (optional) 'r = a ins b' for doubles, 'ins'
**     add or mul, with the operands in this order (ljit_numop.h)
**
** to the stencils (ljit_stencil.h says what each one is for)
**   JIT_U32(h) JIT_S32(h) JIT_U64(h) JIT_ADDR(h) JIT_FNADDR(f)
**   JIT_DADDR(h) JIT_DATA(h) JIT_DATAATTR JIT_ISNZ(m)
**   JIT_PLUS(p,h): pointer 'p' plus the value of hole 'h', a byte offset
**     in [0, 4096): slots, frame sizes and upvalues
**   JIT_PLUSOPAQUE(p,h): the same, computed where it stands
**   for tier 2: JIT_T2_I3, JIT_T2_I4: names of two registers that C
**     functions preserve and that are no argument of a stencil
**     (preserve_none: up to 6 integers and 8 floats), or not defined:
**     then they are arguments (clang: 10 integers and 8 floats);
**     JIT_SCRATCH: with them, the name of a third register, that no stencil
**     has for an argument; C functions may destroy it; JIT_T2_I7: a fourth, for
**     values; with JIT_T2_I7SAVED C functions preserve it; JIT_T2_MOVED(r):
**     (optional) the argument 'r' of a stencil moves elsewhere here, on a rare
**     path; JIT_T2_PINNED(i1,i2): (optional) I1 and I2
**     are in their registers here (else GCC moves them aside and back in
**     stencils with several ends); JIT_F2IGO(n,v,l), JIT_I2DT(i) and JIT_FTMP: (optional,
**     see there)
**     JIT_V64(h): any 64-bit value; JIT_DECJNZ(c,l); JIT_DECJNZP(c,l,p),
**     JIT_I2D(i): (optional)
**     an integer as a double; JIT_SHIFTK(ins,o,x,h): (optional) 'x o h' for a
**     shift 'o' (instruction 'ins') by a hole in [0, 63]; JIT_PLUSIDX(i,h):
**     (optional) integer 'i' plus a value in [0, 255] minus 128;
**     JIT_PLUSS32(i,h): (optional) 'i' plus any int32;
**     JIT_F2I(f): (optional) a double truncated, LUA_MININTEGER if that is no
**     integer, JIT_TRUNC32(f): the same as a double, below 2^31 (both needed
**     where the compiler has no fused multiply-add);
**     JIT_BIT(n): (optional) 1 << n; JIT_SAME(a,b): (optional) are two integers equal?
**
** to ljit.c
**   JIT_R_*: relocation kinds (ljitgen writes these names)
**   JIT_ARCH_ISCALL(kind): is it a call or a jump (which can go through a
**     veneer), not an address?
**   JIT_ARCH_NEAR: the arena must be so near the executable, or 0:
**     anywhere
**   JIT_ARCH_CALLRANGE (reach of a pc-relative call), JIT_ARCH_VENEERSIZE
**   jit_arch_patch(P, kind, v): write relocation 'kind' at P, where
**     v = S + A is absolute; returns 0 when 'v' does not fit; it may be
**     called again for the same P
**     (if a branch cannot reach in a function with over 1 MB of code, the
**     function stays in the interpreter)
**   jit_arch_nopjump(P): the jump whose operand is at P goes to the next
**     instruction: replace it by nothing (tier 2)
**   jit_arch_veneer(at, target): far jump to 'target' at 'at'
**   jit_arch_flush(p, n): make new code visible to instruction fetch; 0 if
**     the system refuses (only the first call is checked)
**   luaJ_enter_asm(L, ci, base, target): trampoline into compiled code, a
**     function with attribute JIT_ENTERABI: saves the registers its caller
**     needs, puts L, ci and base in those of the stencils and calls
**     'target'; returns the tagged CallInfo* the code returned.  (With
**     clang a macro: clang does all that itself, in whatever registers its
**     version has for preserve_none.  GCC would have to know of I3 and I4)
*/

#ifndef ljit_x86_64_h
#define ljit_x86_64_h

#include <stdint.h>
#include <string.h>

/* L = r12, ci = r13, base = r14; GCC 14 and 15 have no 'preserve_none' here:
   L = rdi, ci = rsi, base = rdx, as in C, but stencils preserve nothing */
#if !__has_attribute(preserve_none) && !defined(JIT_CREGS)
#define JIT_CREGS
#endif
#if defined(JIT_CREGS)
#define JIT_PNATTR	no_callee_saved_registers
#else
#define JIT_PNATTR	preserve_none
#endif
#if defined(_WIN64)
/* the registers of the other systems; the C functions that stencils call have
   the convention of Windows, which preserves rbx and rbp too */
#define JIT_PN		__attribute__((JIT_PNATTR, sysv_abi))
#else
#define JIT_PN		__attribute__((JIT_PNATTR))
#endif
#define JIT_ARCH_JUMPSIZE	5	/* jmp rel32 */
#define JIT_ARCH_PAD	0xcc	/* int3 */

/* the 2-operand form takes 'a' in the destination register; (clang always
   chooses the memory of "xm") */
#if defined(__clang__)
#define JIT_XM		"x"
#else
#define JIT_XM		"xm"
#endif
#if defined(__SSE2_MATH__)
#define luaJ_numop2_(ins,r,a,b)  \
  __asm__(#ins "sd %2, %0" : "=x" (r) : "0" (a), JIT_XM (b))
#endif


#define JIT_MAGIC0	0x60000000	/* see JIT_MAGIC */
#define JIT_MAGICSTEP	0x103940

#if defined(ljit_stencil_h)	/* { stencils */

#if defined(JIT_INFILE)	/* { the stencils are functions of the program (ljit_gen.h) */

/* the last 'n' bytes before here are the hole [hole], plus 'add'; kind: JIT_R_* */
#define JIT_HOLEHERE(n,kind,add)  \
	"\n77:\t.pushsection ljit_holes, \"a\"\n\t.long 77b - " #n " - .\n\t"  \
	".short %c[hole]\n\t.byte " #kind ", " #add "\n\t.popsection"
#define JIT_H(h)	[hole] "i"(JIT_HOLE_##h)
/* a displacement: GCC adds it to others.  No code has such a number */
#define JIT_MAGIC(h)	((intptr_t)JIT_MAGIC0 + JIT_HOLE_##h * JIT_MAGICSTEP)
#define JIT_VALUE(name,T,code)  \
	static inline __attribute__((always_inline, const)) T name (const int h_) {  \
	  T v; __asm__(code : "=r"(v) : [hole] "i"(h_)); return v; }
JIT_VALUE(jit_u32, uintptr_t, "movl $0x7ffffff0, %k0" JIT_HOLEHERE(4, 3, 0))
JIT_VALUE(jit_s32, int64_t, "movq $0x7ffffff0, %0" JIT_HOLEHERE(4, 3, 0))
JIT_VALUE(jit_u64, uint64_t, "movabs $0x7ffffffffffffff0, %0" JIT_HOLEHERE(8, 0, 0))
#define JIT_U32(h)	jit_u32(JIT_HOLE_##h)
#define JIT_S32(h)	jit_s32(JIT_HOLE_##h)
#define JIT_U64(h)	jit_u64(JIT_HOLE_##h)
#define JIT_PLUS(p,h)	((char *)(p) + JIT_MAGIC(h))
#define JIT_DISP(h)	JIT_MAGIC(h)
#define JIT_PLUSOPAQUE(p,h)	({ char *p_;  \
	__asm__("leaq 0x7ffffff0(%1), %0" JIT_HOLEHERE(4, 3, 0) : "=r"(p_) : "r"(p), JIT_H(h)); p_; })
#define JIT_PLUSS32(i,h)	({ int64_t v_;  \
	__asm__("leaq 0x7ffffff0(%1), %0" JIT_HOLEHERE(4, 3, 0)  \
	        : "=r"(v_) : "r"((int64_t)(i)), JIT_H(h)); v_; })
#define JIT_PLUSIDX(i,h)	({ uint64_t v_;  \
	__asm__("leaq 1(%1), %0" JIT_HOLEHERE(1, 1, -128)  \
	        : "=r"(v_) : "r"((int64_t)(i)), JIT_H(h)); v_; })
#define JIT_EQ8(m,h)	({ int f_;  \
	__asm__("cmpb $1, %b1" JIT_HOLEHERE(1, 1, 0) : "=@cce"(f_) : "qm"(m), JIT_H(h)); f_; })
#define JIT_SAME(a,b)	({ int f_;  \
	__asm__("cmpq %2, %1" : "=@cce"(f_) : "r"(a), "rm"(b)); f_; })
#define JIT_EQ32(m,h)	({ int f_;  \
	__asm__("cmpl $0x7ffffff0, %k1" JIT_HOLEHERE(4, 3, 0)  \
	        : "=@cce"(f_) : "rm"((uint32_t)(m)), JIT_H(h)); f_; })
#define JIT_LESSU32(m,h)  \
	__asm__("subq $0x7ffffff0, %0" JIT_HOLEHERE(4, 3, 0) : "+rm"(m) : JIT_H(h) : "cc");
#define JIT_SET8(m,h)	__asm__("movb $1, %0" JIT_HOLEHERE(1, 1, 0) : "=m"(m) : JIT_H(h));
#define JIT_SETU32(m,h)	__asm__("movl $0x7ffffff0, %0" JIT_HOLEHERE(4, 3, 0) : "=m"(m) : JIT_H(h))
#define JIT_SHIFTK(ins,o,x,h)	({ __typeof__(x) v_ = (x);  \
	__asm__(#ins "q $2, %0" JIT_HOLEHERE(1, 1, 0) : "+r"(v_) : JIT_H(h) : "cc"); v_; })
#define MAINPOSK(t,h)	__extension__ ({ size_t k_ = JIT_BIT((t)->lsizenode) - 1;  \
	__asm__("andq $0x7ffffff0, %0" JIT_HOLEHERE(4, 3, 0) : "+r"(k_) : JIT_H(h) : "cc");  \
	gnode(t, k_); })
#define JIT_OPAQUE(p)	__asm__("" : "+r"(p));
/* (a pragma cannot set -fno-math-errno for a function of the C library) */
#define JIT_SQRT(f)	({ double r_; __asm__("sqrtsd %1, %0" : "=x"(r_) : "xm"((double)(f))); r_; })
#if defined(__PIC__)
#define JIT_ADDR(h)	((void *)_JIT_##h)
#define JIT_FNADDR(f)	((void *)(f))
#define JIT_DADDR(h)	(&_JIT_##h)
#endif
#define JIT_DATAATTR	visibility("hidden")

#else				/* }{ */

/* u32: value in [0, 2^31); GCC folds it into imm32/disp32.  JIT_PLUS: loads
   and stores use base+disp32 directly */
#if !defined(_WIN64)
#define JIT_U32(h)	((uintptr_t)_JIT_##h)
#define JIT_PLUS(p,h)	((char *)(p) + JIT_U32(h))
#else	/* (there it takes every address PC-relatively) */
static inline __attribute__((always_inline, const))
uintptr_t jit_u32 (const void *s) {
  uintptr_t v; __asm__("movl $%c1, %k0" : "=r"(v) : "i"(s)); return v;
}
static inline __attribute__((always_inline, const))
char *jit_plus (const void *p, const void *s) {
  char *r; __asm__("leaq %c1(%2), %0" : "=r"(r) : "i"(s), "r"(p)); return r;
}
#define JIT_U32(h)	jit_u32(_JIT_##h)
#define JIT_PLUS(p,h)	jit_plus(p, _JIT_##h)
#endif
/* 'i' plus a value in [0, 255] minus 128: in one byte (disp32 made loops with
   many array accesses up to 12% slower) */
#if !defined(_WIN64)
#define JIT_PLUSIDX(i,h)	({ uint64_t v_;  \
	__asm__("leaq 1(%2), %0\n\t.reloc .-1, R_X86_64_8, %c1-128"  \
	        : "=r"(v_) : "i"(_JIT_##h), "r"((int64_t)(i))); v_; })
#endif
/* 'i' plus any int32 */
#define JIT_PLUSS32(i,h)	({ int64_t v_;  \
	__asm__("leaq %c1(%2), %0" : "=r"(v_) : "i"(_JIT_##h), "r"((int64_t)(i))); v_; })
/* is the byte 'm' in memory the value of hole 'h', at most 127? */
#if !defined(_WIN64) && !defined(__clang__)
#define JIT_EQ8(m,h)	({ int f_;  \
	__asm__("cmpb $1, %b1\n\t.reloc .-1, R_X86_64_8, %c2"  \
	        : "=@cce"(f_) : "qm"(m), "i"(_JIT_##h)); f_; })
#define JIT_SAME(a,b)	({ int f_;  \
	__asm__("cmpq %2, %1" : "=@cce"(f_) : "r"(a), "rm"(b)); f_; })
/* the byte 'm' := the constant h */
#define JIT_SET8(m,h)	__asm__("movb $1, %0\n\t.reloc .-1, R_X86_64_8, %c1"  \
	                        : "=m"(m) : "i"(_JIT_##h));
#endif
/* s32: any int32; 'movq $imm32' is sign-extending (R_X86_64_32S only) */
#define JIT_S32(h)	({ int64_t v_;  \
	__asm__("movq $%c1, %0" : "=r"(v_) : "i"(_JIT_##h)); v_; })
/* the same as an immediate or a displacement (on Windows it gets into
   a register, where the sign matters) */
#if !defined(_WIN64)
#define JIT_DISP(h)	JIT_U32(h)
#endif
/* u64: any 64-bit value (movabs, R_X86_64_64) */
#define JIT_U64(h)	({ uint64_t v_;  \
	__asm__("movabs $%c1, %0" : "=r"(v_) : "i"(_JIT_##h)); v_; })
#if defined(__ELF__)
#define JIT_DATAATTR	weak, visibility("hidden")
#else
#define JIT_DATAATTR	/* empty */
#endif

/* by an opaque 'lea' */
#define JIT_PLUSOPAQUE(p,h)	({ char *p_;  \
	__asm__("leaq %c1(%2), %0" : "=r"(p_) : "i"(_JIT_##h), "r"(p));  \
	p_; })

/* the 32-bit field 'm' in memory gets the value of hole 'h', not by a register */
#define JIT_SETU32(m,h)	__asm__("movl %1, %0" : "=m"(m) : "i"(_JIT_##h))
#if !defined(_WIN64)	/* (COFF has no 8-bit relocation) */
#define JIT_SHIFTK(ins,o,x,h)	({ __typeof__(x) v_ = (x);  \
	__asm__(#ins "q %1, %0" : "+r"(v_) : "i"(_JIT_##h) : "cc"); v_; })
#endif
/* 'MAINPOS' of a hole: the mask's register takes it as an immediate */
#define MAINPOSK(t,h)	__extension__ ({ size_t k_ = JIT_BIT((t)->lsizenode) - 1;  \
	__asm__("andq %1, %0" : "+r"(k_) : "i"(_JIT_##h) : "cc"); gnode(t, k_); })

#endif				/* } */

/* 'cvttsd2si': LUA_MININTEGER for NaN and what is out of range */
#define JIT_F2I(f)	({ int64_t i_;  \
	__asm__("cvttsd2siq %1, %0" : "=r"(i_) : "x"((double)(f))); i_; })
/* (3 cycles less than by JIT_F2I; else any integer) */
#define JIT_TRUNC32(f)	({ double t_;  \
	__asm__("cvttpd2dq %1, %0; cvtdq2pd %0, %0" : "=x"(t_) : "x"((double)(f))); t_; })
#if !defined(JIT_ADDR)
/* address of code hole 'h' as a value (RIP-relative lea) */
#define JIT_ADDR(h)	({ void *v_;  \
	__asm__("leaq %c1(%%rip), %0" : "=r"(v_) : "i"(_JIT_##h)); v_; })
/* address of external function 'f' as a value */
#define JIT_FNADDR(f)	({ void *v_;  \
	__asm__("leaq %c1(%%rip), %0" : "=r"(v_) : "i"(f)); v_; })
/* address of data hole 'h' as a value (never let GCC materialize it:
   in the small code model it would use an absolute imm32) */
#define JIT_DADDR(h)	({ __typeof__(&_JIT_##h) v_;  \
	__asm__("leaq %c1(%%rip), %0" : "=r"(v_) : "i"(&_JIT_##h)); v_; })
#endif
#define JIT_DATA(h)	(_JIT_##h)	/* (GCC accesses it directly) */
/* is the field 'm' in memory not zero?  (one fused compare and branch; GCC
   loads it into a register first) */
#if defined(__clang__)
#define JIT_ISNZ(m)	((m) != 0)
/* an integer as a double: without the 'xorps', which clang leaves out, it
   waits for the last value of the register (in the next stencil's loop) */
#define JIT_I2D(i)	({ double d_ = 0;  \
	__asm__("cvtsi2sdq %1, %0" : "+x"(d_) : "r"((int64_t)(i))); d_; })
#else
#define JIT_ISNZ(m)	({ int f_;  \
	__asm__("cmp%z1 $0, %1" : "=@ccne"(f_) : "m"(m)); f_; })
#endif
/* tier 2: I0-I2 in r15, rdi, rsi (JIT_CREGS: rcx, r8, r9), F0-F7 in xmm0-xmm7 */
#if !defined(__clang__)	/* (clang: arguments, in rdx, rcx and r8) */
#define JIT_T2_I3	"rbx"
#if defined(JIT_CREGS) && defined(JIT_INFILE)
#define JIT_T2_I4	"r13"  /* (all of the program loses it: rather not the frame pointer) */
#else
#define JIT_T2_I4	"rbp"
#endif
#define JIT_SCRATCH	"r11"
#if defined(JIT_CREGS)
#define JIT_T2_I7	"r12"
#define JIT_T2_I7SAVED
#else
#define JIT_T2_I7	"r9"
#define JIT_T2_PINNED(i1,i2)	__asm__ ("" : : "D"(i1), "S"(i2));
#endif
#define JIT_T2_MOVED(r)  \
	{ __typeof__(r) m_; __asm__ ("movq %1, %0" : "=rm"(m_) : "r"(r)); r = m_; }
#endif
#define JIT_V64(h)	JIT_U64(h)
/* 1 << n: a shift by a register needs rcx and three steps */
#define JIT_BIT(n)	({ size_t b_ = 0;  \
	__asm__("btsq %1, %0" : "+r"(b_) : "r"((size_t)(n)) : "cc"); b_; })
#define JIT_FREG	"x"	/* asm constraint: a float register */
/* 'if (c-- != 0) goto l' for an integer register */
#define JIT_DECJNZ(c,l)  \
	__asm__ goto("subq $1, %0; jnc %l[" #l "]" : "+r"(c) : : "cc" : l)
/* 'if (c-- == 0) go on; else goto l', but to 'p' once in 65536 times: only the lower
   16 bits count down, until they borrow */
#define JIT_DECJNZP(c,l,p)  \
	__asm__ goto("subw $1, %w0; jnc %l[" #l "]; subq $65536, %0; jnc %l[" #p "]"  \
	             : "+r"(c) : : "cc" : l, p)
/* 'JIT_DECJNZ' in memory */
#define JIT_DECJNZM(c,l)  \
	__asm__ goto("subq $1, %0; jnc %l[" #l "]" : "+m"(c) : : "cc" : l)
/* n = the integer part of the float 'v', or 'goto l' (out of range, NaN, and
   for the least integer) */
#define JIT_F2IGO(n,v,l)  \
	__asm__ goto("cvttsd2siq %1, %0; cmpq $1, %0; jo %l[" #l "]"  \
	             : "=r"(n) : JIT_FREG(v) : "cc" : l)
/* JIT_I2D in a register that no argument has (GCC would take one of theirs and
   save it) */
#define JIT_FTMP	__asm__("xmm8")
#define JIT_I2DT(i)	({ register double d_ JIT_FTMP;  \
	__asm__("pxor %0, %0; cvtsi2sdq %1, %0" : "=x"(d_) : "r"((int64_t)(i))); d_; })

#endif				/* } */


#if defined(ljit_c)		/* { ljit.c */

/* rel32 calls reach the helpers from everywhere in the arena */
#define JIT_ARCH_NEAR	((int64_t)1 << 31)
#define JIT_ARCH_CALLRANGE	((int64_t)1 << 31)
#define JIT_ARCH_VENEERSIZE	14

enum { JIT_R_ABS64, JIT_R_ABS8, JIT_R_ABS32, JIT_R_ABS32S, JIT_R_PC32 };

/* (stencils take addresses of functions of the executable only: they are
   near, and need no veneer) */
#define JIT_ARCH_ISCALL(kind)	1


static int jit_arch_patch (unsigned char *P, int kind, uint64_t v) {
  switch (kind) {
    case JIT_R_ABS64:
      memcpy(P, &v, 8);
      return 1;
    case JIT_R_ABS32: {
      uint32_t x = (uint32_t)v;
      if (v != (uint64_t)x) return 0;
      memcpy(P, &x, 4);
      return 1;
    }
    case JIT_R_ABS32S: {
      int32_t x = (int32_t)v;
      if ((int64_t)v != (int64_t)x) return 0;
      memcpy(P, &x, 4);
      return 1;
    }
    case JIT_R_ABS8:
      *P = (unsigned char)v;
      return v + 128 < 256;
    case JIT_R_PC32: {
      int64_t d = (int64_t)(v - (uint64_t)(uintptr_t)P);
      int32_t x = (int32_t)d;
      if (d != (int64_t)x) return 0;
      memcpy(P, &x, 4);
      return 1;
    }
    default:
      return 0;
  }
}


/* the 5-byte jump whose rel32 is at 'P' leads to the next instruction:
   make it a 5-byte nop */
static void jit_arch_nopjump (unsigned char *P) {
  static const unsigned char op[5] = { 0x0f, 0x1f, 0x44, 0, 0 };
  if (P[-1] == 0xe9) memcpy(P - 1, op, 5);
}


/* jmp *0(%rip); .quad target */
static void jit_arch_veneer (unsigned char *at, const void *target) {
  static const unsigned char op[6] = { 0xff, 0x25, 0, 0, 0, 0 };
  uint64_t t = (uint64_t)(uintptr_t)target;
  memcpy(at, op, 6);
  memcpy(at + 6, &t, 8);
}


/* x86 keeps instruction fetch coherent with stores */
#define jit_arch_flush(p,n)	((void)(p), (void)(n), 1)



#if defined(JIT_INFILE)		/* { for ljit_gen.h */

typedef struct JitIns {
  const unsigned char *src;
  const unsigned char *dst;   /* where a branch, a call or an address leads, or NULL */
  uint8_t len, br;            /* br: 1 a jump, 2 a branch that can go on */
  uint8_t term, slow, call;   /* the code ends; as in ljitgen.lua */
  uint8_t cc;                 /* condition of a branch */
  uint8_t bad;                /* holes were joined */
  uint8_t nop;
  uint8_t imm;                /* it may have a hole that is noted */
  uint8_t relat, relkind;     /* place of the relocation to 'dst'... */
  int8_t bias;                /* ... and what is added */
  uint8_t mhole[2], mat[2], mkind[2];  /* JIT_MAGIC: hole + 1, place, kind */
  int32_t madd[2];
} JitIns;

/* behind the landing pad */
#define jit_arch_entry(p)	((p) + (memcmp(p, "\xf3\x0f\x1e\xfa", 4) == 0 ? 4 : 0))
#define jit_arch_brinvert(x)	((x)->cc ^= 1)

/* is the constant of 32 bits at 'at' a hole? */
static void jit_arch_magic (JitIns *x, int k, int at, int kind) {
  int32_t v;
  uint32_t a, h;
  memcpy(&v, x->src + at, 4);
  a = (uint32_t)v - JIT_MAGIC0 + JIT_MAGICSTEP / 2;
  h = a / JIT_MAGICSTEP;
  if (h >= 64) {  /* is it what is left of two or more: M + N, M - N, -M? */
    static const uint32_t from[4] = { 2u * JIT_MAGIC0, 0u - JIT_MAGIC0, 0, 0 };
    int i;
    for (i = 0; i < 4; i++) {
      uint32_t d = (uint32_t)v - from[i];
      if (i == 1 || i == 3) d = 0u - d;
      x->bad |= (d >= (i < 2 ? 0u : JIT_MAGICSTEP / 2u) && d < 128u * JIT_MAGICSTEP &&
                 (d + 0x400) % JIT_MAGICSTEP < 0x800);
    }
    return;
  }
  x->mhole[k] = (uint8_t)(h + 1);
  x->mat[k] = (uint8_t)at; x->mkind[k] = (uint8_t)kind;
  x->madd[k] = (int32_t)(a % JIT_MAGICSTEP) - JIT_MAGICSTEP / 2;
}

/* what GCC writes for SSE2, without x87 */
static int jit_arch_decode (const unsigned char *p, JitIns *x) {
  /* one bit for each opcode that has a ModR/M byte */
  static const uint32_t modrm1[8] = {
    0x0f0f0f0f, 0x0f0f0f0f, 0, 0x00000a08, 0x0000ffff, 0, 0xff0f00c3, 0xc0c00000 };
  static const uint32_t modrm2[8] = {
    0xffff2000, 0x0000ff00, 0xffffffff, 0xff7fffff, 0xffff0000, 0xfffff838, 0xffff00ff, 0xffffffff };
  const unsigned char *s = p;
  int op, two = 0, w = 0, op16 = 0, immsize = 0, m = -1, hasmodrm, dispat = 0;
  memset(x, 0, sizeof(*x));
  x->src = p;
  for (;; p++) {  /* prefixes */
    if (*p == 0x66) op16 = 1;
    else if (*p != 0xf2 && *p != 0xf3 && *p != 0x2e && *p != 0x3e) break;
  }
  if ((*p & 0xf0) == 0x40) w = *p++ & 8;
  op = *p++;
  if (op == 0x0f) {
    op = *p++; two = 1;
    if (op == 0x38 || op == 0x3a) { immsize = (op == 0x3a); p++; two = 2; }
  }
  hasmodrm = two == 2 || ((two ? modrm2 : modrm1)[op >> 5] >> (op & 31) & 1);
  if (hasmodrm) {
    int mod = *p >> 6, rm = *p & 7;
    m = *p++;
    if (mod != 3) {
      int size = mod == 1 ? 1 : mod == 2 ? 4 : 0;
      if (rm == 4 && (*p++ & 7) == 5 && mod == 0) size = 4;
      if (mod == 0 && rm == 5) { size = 4; dispat = -1; }
      if (size == 4) {
        int at = (int)(p - s);
        if (dispat == 0) jit_arch_magic(x, 0, at, JIT_R_ABS32S);
        dispat = at * (dispat ? -1 : 1);
      }
      p += size;
    }
  }
  if (two == 1) {
    if (op >= 0x80 && op <= 0x8f) { x->br = 2; x->cc = (uint8_t)(op & 15); immsize = 4; }
    else if ((op >= 0x70 && op <= 0x73) || op == 0xa4 || op == 0xac || op == 0xba ||
             op == 0xc2 || (op >= 0xc4 && op <= 0xc6)) immsize = 1;
    else if (op == 0x0b) x->term = 1;
    else if (op == 0x1f) x->nop = 1;
    else if (!hasmodrm && (op < 0xc8 || op > 0xcf) && op != 0x05 && op != 0xa2) return 0;
  }
  else if (!two) {
    int z = op16 ? 2 : 4;
    x->nop = (op == 0x90 && p == s + 1);
    if (op < 0x40) {
      if ((op & 7) == 4) immsize = 1;
      else if ((op & 7) == 5) immsize = z;
      else if ((op & 7) > 5) return 0;
    }
    else if (op >= 0x50 && op < 0x58) x->slow = 1;  /* push */
    else if (op >= 0x58 && op < 0x60) ;
    else if (op == 0x68 || op == 0x69 || op == 0x81 || op == 0xc7 || op == 0xa9) immsize = z;
    else if (op == 0x6a || op == 0x6b || op == 0x80 || op == 0x83 || op == 0xc0 || op == 0xc1 ||
             op == 0xc6 || op == 0xa8 || (op >= 0xb0 && op < 0xb8)) immsize = 1;
    else if (op >= 0x70 && op < 0x80) { x->br = 2; x->cc = (uint8_t)(op & 15); immsize = 1; }
    else if (op >= 0xb8 && op < 0xc0) immsize = w ? 8 : z;
    else if (op == 0xc3) x->term = x->slow = 1;
    else if (op == 0xe8) { x->call = x->slow = 1; immsize = 4; }
    else if (op == 0xe9) { x->br = 1; immsize = 4; }
    else if (op == 0xeb) { x->br = 1; immsize = 1; }
    else if (op == 0xf6) immsize = (m & 0x38) < 0x10;
    else if (op == 0xf7) immsize = (m & 0x38) < 0x10 ? z : 0;
    else if (op == 0xff) {
      if ((m & 0x38) == 0x10) x->call = x->slow = 1;
      else if ((m & 0x38) == 0x20) x->term = 1;
    }
    else if (op != 0x63 && (op < 0x84 || op > 0x99) && (op < 0xa4 || op > 0xaf) && op != 0xcc &&
             (op < 0xd0 || op > 0xd3) && op != 0xfe) return 0;
    if ((op == 0x81 || op == 0x83) && m == 0xec) x->slow = 1;  /* sub $n, %rsp */
  }
  if (x->br || (op == 0xe8 && !two)) {
    int32_t d = (signed char)*p;
    if (immsize == 4) memcpy(&d, p, 4);
    x->dst = p + immsize + d;
    x->relat = (uint8_t)(p - s); x->relkind = JIT_R_PC32; x->bias = -4;
  }
  else {
    if (immsize == 4) jit_arch_magic(x, 1, (int)(p - s), op == 0xb8 && !w ? JIT_R_ABS32 : JIT_R_ABS32S);
    x->imm = 1;
  }
  p += immsize;
  if (dispat < 0) {  /* relative to the next instruction */
    int32_t d;
    memcpy(&d, s - dispat, 4);
    x->dst = p + d; x->relat = (uint8_t)-dispat; x->relkind = JIT_R_PC32;
    x->bias = (int8_t)((s - dispat) - p);
  }
  x->len = (uint8_t)(p - s);
  return 1;
}

#define jit_arch_brsize(x,lng)	((lng) ? ((x)->br == 1 ? 5 : 6) : 2)
#define jit_arch_brfits(x,d)	((d) >= -126 && (d) <= 129)

/* the branch 'x' to 'd' bytes from its start; returns the place of the relocation that
   sets its target */
static int jit_arch_brencode (unsigned char *to, const JitIns *x, int lng, int d,
                              int *kind, int *bias) {
  int n = 0;
  if (!lng) {
    to[0] = (unsigned char)(x->br == 1 ? 0xeb : 0x70 | x->cc);
    to[1] = (unsigned char)(d - 2);
    return 1;
  }
  if (x->br == 1) to[n++] = 0xe9;
  else { to[n++] = 0x0f; to[n++] = (unsigned char)(0x80 | x->cc); }
  d -= n + 4;
  memcpy(to + n, &d, 4);
  *kind = JIT_R_PC32; *bias = -4;
  return n;
}

#endif				/* } */


/*
** Trampoline: SysV in (rdi = L, rsi = ci, rdx = base, rcx = target); the
** first three stay there, too, for JIT_CREGS.
** 6 pushes + 8 bytes keep %rsp 16-byte aligned at the 'call', so the
** stencils see the normal SysV stack alignment for their helper calls.
** Compiled code never returns here except through 'ret' (stackless
** calls), and errors leave it through longjmp, which restores everything.
*/
#if defined(__clang__)
#define luaJ_enter_asm(L,ci,b,to)	((JitCont)(to))(L, ci, b)
#else
#if defined(_WIN64)
#define JIT_ENTERABI	__attribute__((sysv_abi))
#else
#define JIT_ENTERABI	/* empty */
#endif
__asm__(
  ".text\n\t"
  ".p2align 4\n\t"
  ".globl luaJ_enter_asm\n\t"
#if defined(__ELF__)
  ".hidden luaJ_enter_asm\n\t"
  ".type luaJ_enter_asm, @function\n"
#endif
  "luaJ_enter_asm:\n\t"
  "pushq %rbp\n\t"
  "pushq %rbx\n\t"
  "pushq %r12\n\t"
  "pushq %r13\n\t"
  "pushq %r14\n\t"
  "pushq %r15\n\t"
  "subq $8, %rsp\n\t"
  "movq %rdi, %r12\n\t"
  "movq %rsi, %r13\n\t"
  "movq %rdx, %r14\n\t"
  "callq *%rcx\n\t"
  "addq $8, %rsp\n\t"
  "popq %r15\n\t"
  "popq %r14\n\t"
  "popq %r13\n\t"
  "popq %r12\n\t"
  "popq %rbx\n\t"
  "popq %rbp\n\t"
  "retq\n\t"
#if defined(__ELF__)
  ".size luaJ_enter_asm, .-luaJ_enter_asm\n\t"
#endif
  ".text\n"
);
#endif

#endif				/* } */

#endif
