# Developer's makefile for building Lua
# see luaconf.h for further customization

# == CHANGE THE SETTINGS BELOW TO SUIT YOUR ENVIRONMENT =======================

# Warnings valid for both C and C++
CWARNSCPP= \
	-Wfatal-errors \
	-Wextra \
	-Wshadow \
	-Wundef \
	-Wwrite-strings \
	-Wredundant-decls \
	-Wdisabled-optimization \
	-Wdouble-promotion \
	-Wmissing-declarations \
	-Wconversion \
        # the next warnings might be useful sometimes,
	# but usually they generate too much noise
	# -Wstrict-overflow=2 \
	# -Werror \
	# -pedantic   # warns if we use jump tables \
	# -Wformat=2 \
	# -Wcast-qual \


# Warnings for gcc, not valid for clang
CWARNGCC= \
	-Wlogical-op \
	-Wno-aggressive-loop-optimizations \


# The next warnings are neither valid nor needed for C++
CWARNSC= -Wdeclaration-after-statement \
	-Wmissing-prototypes \
	-Wnested-externs \
	-Wstrict-prototypes \
	-Wc++-compat \
	-Wold-style-definition \


CWARNS= $(CWARNSCPP) $(CWARNSC) $(CWARNGCC)

# Some useful compiler options for internal tests:
# -DLUAI_ASSERT turns on all assertions inside Lua.
# -DHARDSTACKTESTS forces a reallocation of the stack at every point where
# the stack can be reallocated.
# -DHARDMEMTESTS forces a full collection at all points where the collector
# can run.
# -DEMERGENCYGCTESTS forces an emergency collection at every single allocation.
# -DEXTERNMEMCHECK removes internal consistency checking of blocks being
# deallocated (useful when an external tool like valgrind does the check).
# -DMAXINDEXRK=k limits range of constants in RK instruction operands.
# -DLUA_COMPAT_5_3

# -pg -malign-double
# -DLUA_USE_CTYPE -DLUA_USE_APICHECK

# The following options help detect "undefined behavior"s that seldom
# create problems; some are only available in newer gcc versions. To
# use some of them, we also have to define an environment variable
# ASAN_OPTIONS="detect_invalid_pointer_pairs=2".
# -fsanitize=undefined  (you may need to add "-lubsan" to libs)
# -fsanitize=pointer-subtract -fsanitize=address -fsanitize=pointer-compare

# Test mode: Add test library, turn on asserts, redefine several
# constants ("to give some bugs a chance"), track memory use, and add
# debug information.
# TESTS= -DLUA_USER_H='"ltests.h"' -Og -g

LOCAL = $(TESTS) $(CWARNS)


# To enable Linux goodies, -DLUA_USE_LINUX
# For C89, "-std=c89 -DLUA_USE_C89"
# Note that Linux/Posix options are not compatible with C89
# (For 32-bit, add option "-m32" to MYCFLAGS and MYLDFLAGS.)
MYCFLAGS= $(LOCAL) -std=c99 -DLUA_USE_LINUX
MYLDFLAGS= -Wl,-E
MYLIBS= -ldl


CC= gcc
CFLAGS= -Wall -O2 $(OPT_CFLAGS) $(ARCH_CFLAGS) $(MYCFLAGS) -fno-stack-protector -fno-common $(JIT_CFLAGS)
AR= ar rc
RANLIB= ranlib
RM= rm -f

# Copy-and-patch JIT (ljit*.c).  With JIT=1 (default) it is built when
# the toolchain probe below passes (Linux: GCC on x86_64, arm64 or riscv64,
# clang on the same; Windows: MinGW GCC on x86_64;
# macOS: Apple's clang 21 or newer on arm64); otherwise, and with
# 'make JIT=0', the build is the plain interpreter.  A single-file build
# (onelua.c) with the JIT is not supported.
JIT= 1

# The JIT's thresholds and limits, all described in ljit_limits.h:
# make JITDEFS='-DLUAJ_MAXCODE=128 -DLUAJ_MAXREGION=2000'
JITDEFS=

# The 'lua' executable has its own allocator (lrpalloc.c, single-threaded,
# written for Lua after rpmalloc); liblua.a keeps the C
# library's allocator.
# 'make RPMALLOC=0' builds without it.  Builds with TESTS (test library,
# sanitizers) and those without the JIT never use it: only with the JIT does
# 'lua_newstate' give a state for another thread the C library's.
RPMALLOC= 1

# When the JIT is built: -O3 (an -O in MYCFLAGS wins), and link-time
# optimization of the files where it matters.  TESTS builds and 'make LTO=0' are
# without both.
LTO= 1



# == END OF USER SETTINGS. NO NEED TO CHANGE ANYTHING BELOW THIS LINE =========

# What the JIT needs to know of each machine; the rest is in ljit_<machine>.h
# and ljitgen_<machine>.lua.
# PROBE: the macro of the compiler and the attribute of the stencils;
# SFLAGS: flags of the stencils (GCC would align short loops, which the copies are not)
JIT_PROBE_x86_64= __x86_64__ __attribute__((PN))
JIT_SFLAGS_x86_64= -mcmodel=small -fcf-protection=none -march=x86-64 \
	$(if $(CLANG),,-mtune-ctrl=$(if $(GCC14),,^align_tight_loops,)sse_packed_single_insn_optimal)
JIT_SFLAGS_clang_x86_64= $(JIT_SFLAGS_x86_64)
JIT_SFLAGS_windows_x86_64= $(JIT_SFLAGS_x86_64) -mno-red-zone -fno-ident
JIT_PROBE_aarch64= __aarch64__ __attribute__((preserve_none))
# (cse-follow-jumps forwards the three argument registers only to a part of
# the uses, and the rest gets copies of them, which stay to the end; x18
# belongs to some systems; the other erratum is in ljitgen_arm64.lua)
JIT_SFLAGS_aarch64= -mcmodel=small -mbranch-protection=none -march=armv8-a \
	-fno-cse-follow-jumps -ffixed-x18 -mfix-cortex-a53-835769
JIT_SFLAGS_clang_aarch64= $(filter-out -fno-cse%,$(JIT_SFLAGS_aarch64))

# (without explicit-relocs both halves of an address stay together)
JIT_PROBE_riscv64= __riscv_float_abi_double
JIT_SFLAGS_riscv64= -mcmodel=medany -march=rv64g -mabi=lp64d -mno-relax \
	-mno-explicit-relocs -msmall-data-limit=0 -fno-cse-follow-jumps
# (clang takes global register variables only in registers that it does not use
# itself: s2, s3, s4 and t6 of ljit_riscv64.h.  Large integers are made by
# instructions: it would part 'auipc' from the load of a constant)
JIT_SFLAGS_clang_riscv64= $(filter-out -fno-cse% -mno-explicit%,$(JIT_SFLAGS_riscv64)) \
	-ffixed-x18 -ffixed-x19 -ffixed-x20 -ffixed-x31 \
	-mllvm -riscv-max-build-ints-cost=32

# toolchain probe: GCC or clang for a system and a machine we know, 64-bit
# and little-endian, with musttail; not Intel's clang, which was never tried
# and has fast arithmetic by default (ljit.h checks the rest: C, longjmp errors).
# clang 18 saves and restores the global register variables on riscv64, which is wrong.
# PN: as JIT_PN in ljit_x86_64.h.  GCC 14 has no musttail, but makes the tail calls
# when it optimizes (ljitgen looks at those of the stencils)
JIT_PROBE_SRC= \#if !defined(__GNUC__) || defined(__INTEL_LLVM_COMPILER) || \
	!defined($(word 1,$(JIT_PROBE))) || \
	!(defined(__linux__) || defined(_WIN64) || (defined(__aarch64__) && \
	  defined(__apple_build_version__) && __clang_major__ + 0 >= 21)) || \
	(defined(__riscv) && defined(__clang__) && __clang_major__ + 0 < 20) || \
	__SIZEOF_POINTER__ != 8 || __BYTE_ORDER__ != __ORDER_LITTLE_ENDIAN__\n\#error\n\#endif\n \
	\#if __has_attribute(preserve_none)\n\#define PN preserve_none\n\#else\n \
	\#define PN no_callee_saved_registers\n\#endif\n \
	$(word 2,$(JIT_PROBE)) int f_(int); \
	$(word 2,$(JIT_PROBE)) int g_(int x) \
	{ $(if $(GCC14),,__attribute__((musttail))) return f_(x); }

ifneq ($(findstring __clang__,$(shell $(CC) -dM -E -x c /dev/null 2>/dev/null)),)
CLANG= clang_
CWARNGCC=
endif

MACHINE:= $(shell $(CC) -dumpmachine 2>/dev/null)
ifneq ($(findstring mingw,$(MACHINE)),)
JIT_CC= $(CLANG)windows_
MYCFLAGS= $(LOCAL) -std=gnu99
MYLDFLAGS=
MYLIBS=
LUA_T= lua.exe
else
JIT_CC= $(CLANG)
LUA_T= lua
ifneq ($(findstring apple,$(MACHINE)),)
MYCFLAGS= $(LOCAL) -std=gnu99 -DLUA_USE_POSIX -DLUA_USE_DLOPEN
MYLDFLAGS=
MYLIBS=
endif
endif

ifneq ($(filter x86_64-%,$(MACHINE)),)
# The build runs on every CPU (SSE2); an -march in MYCFLAGS wins for the C code, but
# not for the stencils.  (No fused multiply-add: it gives other results.)
ARCH_CFLAGS= -march=x86-64 -ffp-contract=off
endif

ifeq ($(JIT),1)
JIT_ARCH:= $(patsubst arm64,aarch64,$(firstword $(subst -, ,$(MACHINE))))
JIT_PROBE= $(JIT_PROBE_$(JIT_ARCH))
ifeq ($(CLANG)$(JIT_ARCH),x86_64)
GCC14:= $(filter 14 14.%,$(shell $(CC) -dumpversion))
endif
endif
ifneq ($(and $(JIT_PROBE),$(JIT_SFLAGS_$(JIT_CC)$(JIT_ARCH))),)
JIT_OK:= $(shell printf '$(JIT_PROBE_SRC)' | $(CC) -x c -c \
	-Werror=attributes -o /dev/null - >/dev/null 2>&1 && echo 1)
endif

ifeq ($(JIT_OK),1)
# (stock Lua is C99, where GCC forms no fused multiply-add)
JIT_CFLAGS= -DLUA_USE_JIT -ffp-contract=off $(JITDEFS)
# (one place for each string of a single character, see tr_schar; ltests.h has
# its own size)
ifeq ($(findstring ltests,$(TESTS)),)
JIT_CFLAGS+= -DSTRCACHE_N=128 -DSTRCACHE_M=2
endif
ifneq ($(findstring mingw,$(MACHINE)),)
# longjmp must not unwind the stack: compiled code has no tables for that.
# The stencil objects become ELF files.
JIT_CFLAGS+= -D__USE_MINGW_SETJMP_NON_SEH -mno-red-zone
STENCIL_ELF= $(shell $(CC) -print-prog-name=objcopy) -O elf64-x86-64 \
	--rename-section .rdata=.rodata $@ && ./lua_boot ljitgen_pe.lua $@
endif
ifneq ($(findstring apple,$(MACHINE)),)
# (_DARWIN_C_SOURCE: MAP_ANON).  The stencils become ELF files, as for Linux: Apple's
# object files have no relocations for the parts of a 64-bit value.  But they see
# Apple's headers, and call functions as Apple's compiler does (who extends small
# arguments, and is 'char' signed?).  So they are compiled after the preprocessor
# has run, and see macros expanded, where these warnings mean nothing.
JIT_CFLAGS+= -D_DARWIN_C_SOURCE
STENCIL_TARGET= -target aarch64-linux-gnu -mabi=darwinpcs -fsigned-char \
	-Xclang -fno-split-cold-code -Wno-parentheses-equality \
	-Wno-tautological-compare -Wno-self-assign
lbaselib.o lcorolib.o lmathlib.o: \
	override CFLAGS+= -include ljit_macho.h -DALIAS_$(*F)
endif
JIT_O:= ljit.o ljit_v.o $(patsubst %.c,%.o,$(wildcard ljit_r_*.c))
ifneq ($(GCC14),)  # (their tail calls, whatever TESTS or MYCFLAGS say)
ljit_r_call.o ljit_r_mm.o ljit_r_table.o: override CFLAGS+= -O3 \
	-foptimize-sibling-calls -fno-sanitize=all -fno-profile-generate \
	-fno-instrument-functions
ifneq ($(findstring -coverage,$(CFLAGS)),)
$(error GCC 14 makes no tail calls with --coverage: take JIT=0 or a newer GCC)
endif
endif
JIT_S_O:= $(patsubst %.c,%.o,$(sort $(wildcard ljit_s_*.c)))
lapi.o lobject.o: override CFLAGS+= -include ljit_inline.h -DINLINE_$(*F)
ifeq ($(JIT_ARCH),riscv64)
# compiled code has no landing pads: no object may say that all has them
ljit.o: override CFLAGS+= -fcf-protection=none
endif
ifeq ($(LTO)/$(TESTS),1/)
ifneq ($(CLANG),)
# (all files; only ELF objects are of both kinds, and lld links them)
LTO_LDFLAGS= $(if $(and $(findstring linux,$(MACHINE)), \
	$(findstring /,$(shell $(CC) -print-prog-name=ld.lld))), \
	-flto=thin -ffat-lto-objects -fuse-ld=lld)
OPT_CFLAGS= -O3 $(filter -flto% -ffat%,$(LTO_LDFLAGS))
# ljit.c declares the functions that stencils call as data under their
# assembler names, which LTO rejects as conflicting declarations.
ljit.o: override CFLAGS+= -fno-lto
else
# (functions start on a line of the cache: 0.5% less time for 22 KB)
OPT_CFLAGS= -O3 -fno-plt -falign-functions=64
# LTO: GCC optimizes the files that run with the program (HOT_O) as one, on all
# CPUs, and makes one normal object of them.  A change in other files needs no
# LTO, nor does a program that links liblua.a.  The region compiler (ljit_v.c)
# is one file anyway: this way more than one CPU compiles it.
LTO_FLAGS= -flto=auto --param=inline-unit-growth=400
HOT_O= lapi.o lauxlib.o lbaselib.o lcorolib.o ldebug.o ldo.o lfunc.o lgc.o \
	liolib.o lmathlib.o lmem.o lobject.o loslib.o lstate.o lstring.o \
	lstrlib.o ltable.o ltablib.o ltm.o lutf8lib.o lvm.o \
	$(patsubst %.c,%.o,$(wildcard ljit_r_*.c))
LTO_O= $(HOT_O) ljit_v.o
LTO_T= ljit_hot.o ljit_regions.o
$(LTO_O): override CFLAGS+= $(LTO_FLAGS)
# They are inlined more than by default, and as ljit_inline.h says: 5% fewer
# instructions in everyday programs for 500 KB.
$(HOT_O): override CFLAGS+= --param=max-inline-insns-auto=100 \
	--param=max-inline-insns-single=600 --param=inline-min-speedup=5 \
	--param=large-function-growth=400 --param=large-stack-frame-growth=5000 \
	--param=max-jump-thread-duplication-stmts=60
# (their loops are short; those of string.reverse and the like are not)
ljit_r_call.o ljit_r_lib.o ljit_r_load.o ljit_r_table.o: \
	override CFLAGS+= -fno-tree-loop-vectorize
lauxlib.o lcorolib.o ldo.o lgc.o lstring.o lstrlib.o ltable.o lvm.o: \
	override CFLAGS+= -include ljit_inline.h -DINLINE_$(*F)
endif
endif
endif

# Stencils (ljit_s_*.c) never inherit user CFLAGS: they are compiled with
# these fixed flags (always -O2, even in test builds) plus the -D/-U/-I
# flags of the core, so they see the same structure layouts.
# (no-array-bounds: tier 2's constants are up to three words behind a hole
# declared as a TValue)
STENCIL_CFLAGS= -std=gnu99 -O2 -fno-pic -fno-pie \
	$(JIT_SFLAGS_$(JIT_CC)$(JIT_ARCH)) -ffunction-sections -fno-lto \
	-fno-asynchronous-unwind-tables -fno-unwind-tables \
	-fno-stack-protector -fno-stack-clash-protection \
	-fomit-frame-pointer -fno-jump-tables -ffp-contract=off \
	-fno-semantic-interposition -fno-exceptions -fno-strict-aliasing \
	-fno-tree-vectorize -fno-math-errno -falign-functions=1 \
	-falign-loops=1 -mtune=generic $(STENCIL_CFLAGS_$(if $(CLANG),clang,gcc)) \
	-Wall -Wextra -Wno-unused-parameter -Wno-array-bounds -Werror=attributes
STENCIL_CFLAGS_gcc= -fno-ipa-icf -falign-jumps=1 -falign-labels=1 \
	-flive-range-shrinkage -fno-crossjumping \
	-fno-reorder-blocks-and-partition
STENCIL_CFLAGS_clang= -fno-slp-vectorize -fno-unroll-loops


LIBS = -lm

CORE_T=	liblua.a
CORE_O=	lapi.o lcode.o lctype.o ldebug.o ldo.o ldump.o lfunc.o lgc.o llex.o \
	lmem.o lobject.o lopcodes.o lparser.o lstate.o lstring.o ltable.o \
	ltm.o lundump.o lvm.o lzio.o ltests.o $(JIT_O)
AUX_O=	lauxlib.o
LIB_O=	lbaselib.o ldblib.o liolib.o lmathlib.o loslib.o ltablib.o lstrlib.o \
	lutf8lib.o loadlib.o lcorolib.o linit.o

ifeq ($(RPMALLOC)/$(TESTS)/$(JIT_OK),1//1)
RPMALLOC_O= lrpalloc.o
endif
LUA_O=	lua.o $(if $(LTO_T),,$(RPMALLOC_O))


ALL_T= $(CORE_T) $(LUA_T)
ALL_O= $(CORE_O) lua.o $(RPMALLOC_O) $(AUX_O) $(LIB_O)
ALL_A= $(CORE_T)

all:	$(ALL_T)
	touch all

o:	$(ALL_O)

a:	$(ALL_A)

ifneq ($(LTO_T),)
# (the allocator of 'lua' is in it to be inlined; only 'lrp_newstate' uses it;
# objcopy: GCC's own names, 'sort.isra.0', are in a host's LTO, too; MinGW's
# '.refptr.name' are for the linker)
ljit_hot.o: $(HOT_O) $(RPMALLOC_O)
ljit_regions.o: ljit_v.o
$(LTO_T):
	$(CC) -r -flinker-output=nolto-rel $(LTO_FLAGS) -Wno-stringop-overflow -o $@ $^
	$(shell $(CC) -print-prog-name=objcopy) -w \
	  --localize-symbol='!.refptr.*' --localize-symbol='*.*' $@
endif

$(CORE_T): $(filter-out $(LTO_O),$(CORE_O) $(AUX_O) $(LIB_O)) $(LTO_T)
	$(RM) $@
	$(AR) $@ $^
	$(RANLIB) $@

$(LUA_T): $(LUA_O) $(CORE_T)
	$(CC) -o $@ $(LTO_LDFLAGS) $(MYLDFLAGS) $(LUA_O) $(CORE_T) $(LIBS) $(MYLIBS) $(DL)

# lua.c gets lrpalloc.h through lua.h (LUA_USER_H), which redirects
# 'luaL_newstate'; lrpalloc.c has its
# own flags
ifneq ($(RPMALLOC_O),)
lua.o: override CFLAGS+= -DLUA_USER_H='"lrpalloc.h"'
lua.o: lrpalloc.h
endif
lrpalloc.o: lrpalloc.c lrpalloc.h \
  lua.h luaconf.h lauxlib.h llimits.h
	$(CC) -std=gnu99 -O2 -Wall $(OPT_CFLAGS) $(LTO_FLAGS) $(filter -m% -f% -D% -U% -I%,$(CFLAGS)) \
	  -c lrpalloc.c -o $@

# JIT: a bootstrap interpreter (no JIT) runs ljitgen.lua, which
# turns the stencil objects into ljit_stencils.h
# (cross builds: 'make CC=<machine>-linux-gnu-gcc HOSTCC=gcc')
HOSTCC= $(CC)
HOSTFLAGS= $(if $(findstring mingw,$(shell $(HOSTCC) -dumpmachine)),, \
	-DLUA_USE_LINUX -ldl)
lua_boot: onelua.c
	$(HOSTCC) -std=gnu99 -O1 $(HOSTFLAGS) -w -o $@ onelua.c -lm

$(JIT_S_O): %.o: %.c makefile
	$(if $(STENCIL_TARGET),$(CC) $(STENCIL_CFLAGS) -fno-blocks -Qunused-arguments \
	  $(filter -D% -U% -I%,$(CFLAGS)) -MMD -MP -MT $@ -E $< -o $*.i)
	$(CC) $(STENCIL_CFLAGS) $(if $(STENCIL_TARGET),$(STENCIL_TARGET) -c $*.i, \
	  $(filter -D% -U% -I%,$(CFLAGS)) -MMD -MP -c $<) -o $@
	$(STENCIL_ELF)

ifneq ($(STENCIL_ELF),)
$(JIT_S_O): ljitgen_pe.lua | lua_boot
endif

ljit_stencils.h: lua_boot $(wildcard ljitgen*.lua) $(JIT_S_O)
	./lua_boot ljitgen.lua $@ $(JIT_S_O)

$(JIT_O): ljit_stencils.h

# header dependencies of the JIT files and of the JIT hooks in the core
override CFLAGS+= -MMD -MP
-include $(wildcard *.d)

# The release with -DLUAJ_STATS (ljit_t2.h), which prints what compiling costs:
# for 'bench/run.sh diagnose --stats'.
.PHONY: stats
stats:
	mkdir -p $@
	cp *.c *.h *.lua makefile $@
	$(MAKE) -C $@ CWARNS=-DLUAJ_STATS

clean:
	$(RM) -r stats
	$(RM) $(ALL_T) lua.exe $(ALL_O) lrpalloc.o lua_boot ljit_stencils.h compiler.stamp \
	  ljit*.o *.d ljit_s_*.i

depend:
	@$(CC) $(CFLAGS) -MM *.c

echo:
	@echo "CC = $(CC)"
	@echo "CFLAGS = $(CFLAGS)"
	@echo "AR = $(AR)"
	@echo "RANLIB = $(RANLIB)"
	@echo "RM = $(RM)"
	@echo "MYCFLAGS = $(MYCFLAGS)"
	@echo "MYLDFLAGS = $(MYLDFLAGS)"
	@echo "MYLIBS = $(MYLIBS)"
	@echo "DL = $(DL)"

$(ALL_O): makefile ltests.h compiler.stamp

# another compiler (or version, or target), machine flag, TESTS, JITDEFS, JIT or RPMALLOC:
# everything again
STAMP= { $(CC) --version; echo $(filter -m%,$(CFLAGS)) $(TESTS) $(JITDEFS) $(JIT_OK) $(RPMALLOC_O); } 2>&1
$(JIT_S_O): compiler.stamp
compiler.stamp: FORCE
	@$(STAMP) | cmp -s - $@ || $(STAMP) > $@
FORCE:

# DO NOT EDIT
# automatically made with 'gcc -MM l*.c'

lapi.o: lapi.c lprefix.h lua.h luaconf.h lapi.h llimits.h lstate.h \
 lobject.h ltm.h lzio.h lmem.h ldebug.h ldo.h lfunc.h lgc.h lstring.h \
 ltable.h lundump.h lvm.h
lauxlib.o: lauxlib.c lprefix.h lua.h luaconf.h lauxlib.h llimits.h
lbaselib.o: lbaselib.c lprefix.h lua.h luaconf.h lauxlib.h lualib.h \
 llimits.h
lcode.o: lcode.c lprefix.h lua.h luaconf.h lcode.h llex.h lobject.h \
 llimits.h lzio.h lmem.h lopcodes.h lparser.h ldebug.h lstate.h ltm.h \
 ldo.h lgc.h lstring.h ltable.h lvm.h lopnames.h
lcorolib.o: lcorolib.c lprefix.h lua.h luaconf.h lauxlib.h lualib.h \
 llimits.h
lctype.o: lctype.c lprefix.h lctype.h lua.h luaconf.h llimits.h
ldblib.o: ldblib.c lprefix.h lua.h luaconf.h lauxlib.h lualib.h llimits.h
ldebug.o: ldebug.c lprefix.h lua.h luaconf.h lapi.h llimits.h lstate.h \
 lobject.h ltm.h lzio.h lmem.h lcode.h llex.h lopcodes.h lparser.h \
 ldebug.h ldo.h lfunc.h lstring.h lgc.h ltable.h lvm.h
ldo.o: ldo.c lprefix.h lua.h luaconf.h lapi.h llimits.h lstate.h \
 lobject.h ltm.h lzio.h lmem.h ldebug.h ldo.h lfunc.h lgc.h lopcodes.h \
 lparser.h lstring.h ltable.h lundump.h lvm.h
ldump.o: ldump.c lprefix.h lua.h luaconf.h lapi.h llimits.h lstate.h \
 lobject.h ltm.h lzio.h lmem.h lgc.h ltable.h lundump.h
lfunc.o: lfunc.c lprefix.h lua.h luaconf.h ldebug.h lstate.h lobject.h \
 llimits.h ltm.h lzio.h lmem.h ldo.h lfunc.h lgc.h
lgc.o: lgc.c lprefix.h lua.h luaconf.h ldebug.h lstate.h lobject.h \
 llimits.h ltm.h lzio.h lmem.h ldo.h lfunc.h lgc.h lstring.h ltable.h
linit.o: linit.c lprefix.h lua.h luaconf.h lualib.h lauxlib.h llimits.h
liolib.o: liolib.c lprefix.h lua.h luaconf.h lauxlib.h lualib.h llimits.h
llex.o: llex.c lprefix.h lua.h luaconf.h lctype.h llimits.h ldebug.h \
 lstate.h lobject.h ltm.h lzio.h lmem.h ldo.h lgc.h llex.h lparser.h \
 lstring.h ltable.h
lmathlib.o: lmathlib.c lprefix.h lua.h luaconf.h lauxlib.h lualib.h \
 llimits.h
lmem.o: lmem.c lprefix.h lua.h luaconf.h ldebug.h lstate.h lobject.h \
 llimits.h ltm.h lzio.h lmem.h ldo.h lgc.h
loadlib.o: loadlib.c lprefix.h lua.h luaconf.h lauxlib.h lualib.h \
 llimits.h
lobject.o: lobject.c lprefix.h lua.h luaconf.h lctype.h llimits.h \
 ldebug.h lstate.h lobject.h ltm.h lzio.h lmem.h ldo.h lstring.h lgc.h \
 lvm.h
lopcodes.o: lopcodes.c lprefix.h lopcodes.h llimits.h lua.h luaconf.h \
 lobject.h
loslib.o: loslib.c lprefix.h lua.h luaconf.h lauxlib.h lualib.h llimits.h
lparser.o: lparser.c lprefix.h lua.h luaconf.h lcode.h llex.h lobject.h \
 llimits.h lzio.h lmem.h lopcodes.h lparser.h ldebug.h lstate.h ltm.h \
 ldo.h lfunc.h lstring.h lgc.h ltable.h
lstate.o: lstate.c lprefix.h lua.h luaconf.h lapi.h llimits.h lstate.h \
 lobject.h ltm.h lzio.h lmem.h ldebug.h ldo.h lfunc.h lgc.h llex.h \
 lstring.h ltable.h
lstring.o: lstring.c lprefix.h lua.h luaconf.h ldebug.h lstate.h \
 lobject.h llimits.h ltm.h lzio.h lmem.h ldo.h lstring.h lgc.h
lstrlib.o: lstrlib.c lprefix.h lua.h luaconf.h lauxlib.h lualib.h \
 llimits.h
ltable.o: ltable.c lprefix.h lua.h luaconf.h ldebug.h lstate.h lobject.h \
 llimits.h ltm.h lzio.h lmem.h ldo.h lgc.h lstring.h ltable.h lvm.h
ltablib.o: ltablib.c lprefix.h lua.h luaconf.h lauxlib.h lualib.h \
 llimits.h
ltests.o: ltests.c lprefix.h lua.h luaconf.h lapi.h llimits.h lstate.h \
 lobject.h ltm.h lzio.h lmem.h lauxlib.h lcode.h llex.h lopcodes.h \
 lparser.h lctype.h ldebug.h ldo.h lfunc.h lopnames.h lstring.h lgc.h \
 ltable.h lualib.h
ltm.o: ltm.c lprefix.h lua.h luaconf.h ldebug.h lstate.h lobject.h \
 llimits.h ltm.h lzio.h lmem.h ldo.h lgc.h lstring.h ltable.h lvm.h
lua.o: lua.c lprefix.h lua.h luaconf.h lauxlib.h lualib.h llimits.h
lundump.o: lundump.c lprefix.h lua.h luaconf.h ldebug.h lstate.h \
 lobject.h llimits.h ltm.h lzio.h lmem.h ldo.h lfunc.h lstring.h lgc.h \
 ltable.h lundump.h
lutf8lib.o: lutf8lib.c lprefix.h lua.h luaconf.h lauxlib.h lualib.h \
 llimits.h
lvm.o: lvm.c lprefix.h lua.h luaconf.h lapi.h llimits.h lstate.h \
 lobject.h ltm.h lzio.h lmem.h ldebug.h ldo.h lfunc.h lgc.h lopcodes.h \
 lstring.h ltable.h lvm.h ljumptab.h
lzio.o: lzio.c lprefix.h lua.h luaconf.h lapi.h llimits.h lstate.h \
 lobject.h ltm.h lzio.h lmem.h

# (end of Makefile)
