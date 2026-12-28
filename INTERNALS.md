# Inside the JIT

For readers of the C code: what it aims at, which file does what, in what order to read, and the rules for changing it. Details are in the comments at the head of each file.

## Goals and principles

- **Goal:** the state of the art of JIT compilers for interpreted languages, on Lua 5.5: faster than LuaJIT over a broad set of programs, numeric and everyday ones. `lua-bint` and other big integers count among them.
- **Order of values:** correctness, then efficiency, then simplicity, then minimalism. Between two solutions that do about equally well, the simpler one wins.
- **Behaviour equals stock Lua's**, with errors, hooks, the debug library, the collector and the order of `pairs`. What differs is in [DIFFERENCES.md](DIFFERENCES.md); every new difference must be added there.
- **Every mechanism earns its size**, by programs that it was not made for. General mechanisms come first; nothing is tuned for a single program.
- **Size:** the JIT has at most twice the lines of Lua's core (what only test builds contain does not count), and few compiler passes.
- **Lua's own files** change as little as possible, nearly always inside `#if defined(LUA_USE_JIT)`.
- **Machines:** plain `make` with GCC on x86-64 Linux is what counts. Machine code comes from GCC when Lua is built, and what one machine needs stays in few files.

**Direction.** A method JIT of two tiers with one optimizer: simple data and naive algorithms over it. Better templates rather than more code that writes code. No tracing, no assembler, no code generator of our own, no second thread. Strings are matched by Lua's own patterns; of Lua's library code, only `table.sort` and `table.concat` have a version here (`ljit_table.h`, the same steps without the C API).

## The idea

Machine code comes from GCC, not from the JIT. Each bytecode, in several variants, is a small C function (a *stencil*, files `ljit_s_*.c`). When Lua is built, GCC compiles them, and `ljitgen.lua` cuts the machine code out of the object files and writes it into a table, `ljit_stencils.h`, with a list of the holes: the places for operands, addresses and jumps. At run time the JIT copies stencils one after the other and fills the holes. A stencil ends with a jump to the next one, so the copies form one piece of code.

So there is no assembler to maintain, and a stencil is written and debugged as C. What a machine needs of its own is in one header.

## Two tiers

A function starts in Lua's interpreter, which counts calls and loops.

**Tier 1**, after 64 of them, compiles the whole function, one stencil for each bytecode. Values stay in their slots on the Lua stack, exactly as the interpreter has them, so compiled code can stop before any instruction and the interpreter goes on. That is the way out for everything rare: errors, hooks, odd types. Its speed comes from the missing dispatch, from fields found by a cached place, and from common library functions called without a C frame.

**Tier 2**, after 1024 more, compiles a *region*: a loop with its inner loops, or a function's body, with the Lua functions that it calls put in line. It keeps numbers and table addresses in registers, checks types and layouts once, before the loop where it can, and doesn't make tables and closures that nothing needs. What it assumes comes from the values it sees when it compiles. Each assumption is checked in the code. If a check fails, the region stores what changed into the Lua stack and goes on in tier 1; if it fails often, the region is compiled again with what was learned.

```
              64 calls or turns          1024 more
 interpreter ------------------> tier 1 -----------> tier 2 region
      ^                          |    ^                   |
      +---- hook, error, --------+    +-- check failed, --+
            no stencil                    loop left
```

One rule holds all this together: at every place where one part hands over to another, the Lua stack, `savedpc` and `CallInfo` are as stock Lua would have them. The rules in full are the correctness contract at the head of `ljit.h` (I1 to I20).

## Reading order

1. **`ljit.h`**: the settings, the correctness contract, and all that Lua's own files see of the JIT. `lvm.c` shows how the interpreter enters compiled code (look for `LUA_USE_JIT`).
2. **`ljit_stencil.h`**: how a stencil is written, then `ljit_s_arith.c` or `ljit_s_loop.c` as examples.
3. **`ljit.c`**: tier 1 from bytecode to code, the memory for code, entry and exit.
4. **`ljit_t2.h`**: what a region is, how it is entered and left, and what its versions are.
5. **`ljit_v.h`**: the region compiler. Its head follows one loop from bytecode to machine code and lists the files. Then `ljit_v.c`, which calls the stages in order.

## The files

*Shared*

| file | what |
|:--|:--|
| `ljit.h` | the interface to Lua's core |
| `ljit_limits.h` | all thresholds and limits, with reasons |
| `ljit_emit.h` | the interface between the parts of the JIT |
| `ljit_os.h` | what it needs from the system: memory, protection |
| `ljit_macho.h` | macOS: second names of library functions |
| `ljit_x86_64.h`, `ljit_arm64.h`, `ljit_riscv64.h` | one per machine; the first describes what such a file must have (the other two are experimental) |
| `ljitgen.lua`, `ljitgen_<machine>.lua` | the generator of `ljit_stencils.h`, at build time |
| `ljitgen_calls.lua`, `ljitgen_pe.lua` | which stencils call functions; object files of Windows |

*Tier 1*, by family of bytecodes: `arith`, `call`, `cmp`, `load`, `loop`, `table`

| file | what |
|:--|:--|
| `ljit.c` | the compiler |
| `ljit_stencil.h`, `ljit_s_<family>.c` | the stencils; `ljit_s_core.c` has those for entry and exit |
| `ljit_r_<family>.c` | what they call, and which variant is chosen (none for `loop`) |
| `ljit_r_lib.c` | library functions without a C frame |
| `ljit_r_mm.c` | metamethods and iterators written in Lua |
| `ljit_s_look.h`, `ljit_s_arith.h`, `ljit_numop.h` | shared by the stencils of both tiers |

*Tier 2*

| file | what |
|:--|:--|
| `ljit_t2.h`, `ljit_r_t2.c` | candidates, entries, exits, statistics |
| `ljit_v.h`, `ljit_v.c`, `ljit_v_*.c` | the region compiler (list in `ljit_v.h`) |
| `ljit_v_ops.h` | its operations, one line each |
| `ljit_t2regs.h`, `ljit_s_t2.c`, `ljit_s_tm.c`, `ljit_s_tn.c`, `ljit_s_tl.c` | its stencils and their registers |

*Beside the JIT*

| file | what |
|:--|:--|
| `ljit_table.h` | `table.sort` and `table.concat` without the C API |
| `ljit_hash.h` | the hash of strings, 8 bytes at a time |
| `ljit_inline.h` | what GCC shall inline in Lua's own files |
| `lrpalloc.c`, `lrpalloc.h` | the allocator of the `lua` program |

## Looking at it work

- `LUA_JIT_STATS=1 ./lua x.lua` prints each region that was compiled or refused, with the reason, and how often checks failed (`deopts`).
- `bench/profile.sh ./lua CASE` shows where the time goes, by template.
- A build with `make TESTS=-DVDUMP` prints the table of values of each region when `VDUMP=1` is in the environment.
- `LUA_JIT_THRESHOLD=0` compiles everything at once: the quickest way to a fault.
- `testes-jit/blame.sh ./lua x.lua` finds the one compilation that brings a fault. It uses `LUA_JIT_COUNT=n`: tier 2 compiles n times and then no more.

## Changing it

- Every guard has a test that fails without it, and `testes-jit/check.sh` has to pass ([testes-jit/README.md](testes-jit/README.md)).
- A fault in this kind of program is seldom a crash. It is a value that was right a moment ago. Compare with stock Lua, at several thresholds, with generated programs too (`testes-jit/fuzzall.sh`).
- A large change needs a review by somebody who did not write it, about its assumptions: reviewers find what all tests pass.
- A change for speed: first an upper bound by counting, then instructions (`bench/experiment.sh count A B`; the hash seed alone moves some programs by several percent), then time, on programs that the change was not made for. One that adds or removes a branch on data has to be timed, since the counts do not show it. Look at the small loops too (`count A B loops`): large programs hide what ordinary loops lose.

Rules for tier 2:

- An operation is one row in `ljit_v_ops.h`. Memory is in kinds of places (`VK_*` in `ljit_v.h`), each with a number that a store of that kind changes; a load is only used again while its number is the same. A kind that a new operation changes without saying so is taken for unchanged, and only wrong results show it.
- A decision that depends on a type or a value needs a check of it (`VDECIDED` marks a value whose type was a guess). The slots of the frame seen when compiling are a guess, not a fact.
- A template that makes an object or calls a metamethod needs all tables and strings in slots, since the collector does not see registers.
- A template must not do anything before the last check that sends it to tier 1, which runs the instruction again.
- What runs before the registers are stored needs the signature of tier 2: on some machines other code destroys them.
- `stencilrefs.lua` (part of `gate.sh`) fails for a template that nothing can ask for.
- With the run-time checks (`ljit_v_test.c`, build `check`) a region compares what it believes with the memory. They can hide a fault, so the release build runs the same tests. Wrong exits and wrong ways through a program are not their business: only the comparison with stock Lua shows those.

## Limits

`ljit_limits.h` has all thresholds and limits. A build changes them with `make JITDEFS='-DLUAJ_MAXCODE=128'`; the first four can also be set by an environment variable, which the tests use.

| what | default | variable | at the limit | why there is one |
|---|---|---|---|---|
| machine code of a state | 64 MB | `LUA_JIT_MAXCODE` | regions get no code from 7/8 on, so that new functions still get tier 1; a full collection comes then, to free the code of functions that nobody uses any more, but not before another quarter was given out (`luaJ_makeroom`); what still finds no room runs as before, and is tried again when code was freed | calls in the code reach 2 GB (arm64: 128 MB), so at most 512 MB (32) |
| bytecodes of a region | 2,500 | `LUA_JIT_MAXREGION` | tier 1, and the loops inside get regions of their own | compile time |
| bytecodes inlined into it | 900 | `LUA_JIT_MAXINLINE` | that call is a call | compile time |
| its values | 8,000 | `LUA_JIT_MAXVALUES` | as for bytecodes | memory of the compiler; numbers of 15 bits, so 400 to 32,000 |
| bytecodes compiled for it, with loops that begin again counted each time | 54,400 | | tier 1, and the loops inside get regions of their own | compile time: each loop around another can double it |
| inlined functions in each other | 4 | | that call is a call | there are templates for up to 4 |
| registers of a function | 120 | | tier 1 | sets of 128 bits, one for each instruction |
| loops of a region, tables not made | 32, 60 | | tier 1; the table is made | sizes of the compiler's tables; at most 200, 64 |

A loop or function of more than 8,000 bytecodes (`LUAJ_MAXBODY`) of which each turn or call has to run more than a third of so many stays in the interpreter: its code, 200 to 400 bytes for each, would not stay in the CPU's caches from one turn to the next. What a jump can pass over does not count, which are also both ways of an `if` with `else` and the bodies of inner loops, nor what comes after a first way out, which are also `return`, `break` and the condition of a `while`. So a long loop of which each turn takes one of many branches is compiled; a small loop in a long one gets the function compiled, too. Thousands of small functions that are all called about equally often have the same problem and are compiled: 4,000 of them run 4 to 6 times slower than without the JIT, 1,000 between level and 2 times.

A function with thousands of loops gets tier 2 only for the first ones that get hot (`LUAJ_MAXWORK`). On arm64 and riscv64 a region with slots further than 255 (riscv64: 127) from the start of its frame is not compiled; its loop stays in tier 1.

## Machines

- x86-64: the code runs on every CPU; it uses SSE2 and nothing newer. `-ffp-contract=off` keeps the compiler from forming fused multiply-adds, which would change results.
- One header, `ljit_<machine>.h` (the interface is described at the top of `ljit_x86_64.h`), one file of the generator and a few flags in the makefile for each machine. Both tiers run on each of the three; everything else gets the plain interpreter. What the JIT needs from the system is in `ljit_os.h`.
- arm64 and riscv64 (rv64gc, lp64d) run under qemu only so far. What qemu cannot show (speed, caches of several cores, other page sizes) `testes-jit/hw.sh` looks for on real hardware. The arm64 templates avoid two errata of the Cortex-A53 and never use x18.
- `make CC=clang` builds the JIT on Linux for amd64, arm64 and riscv64. On riscv64 clang's stencils save more registers than GCC's, also on fast paths of some that call helpers.
- macOS on arm64, with Apple's clang: the templates are compiled as ELF objects for Linux, since Apple's object files (Mach-O) have no relocations for the parts of a 64-bit value; but after Apple's preprocessor, with Apple's headers, and with its rules for calls (`-mabi=darwinpcs`). So the generator is the same. `ljit_macho.h` makes the second names of library functions. Memory for code is made executable after it was written, as on Linux (no `MAP_JIT`): by Apple's documentation a program with the hardened runtime needs the entitlement `com.apple.security.cs.allow-unsigned-executable-memory` for that (not tried).
- `make CC=x86_64-w64-mingw32-gcc HOSTCC=gcc` builds `lua.exe` for 64-bit Windows, tested only under wine.
- Cross build: `make CC=riscv64-linux-gnu-gcc HOSTCC=gcc AR="riscv64-linux-gnu-gcc-ar rc" RANLIB=riscv64-linux-gnu-gcc-ranlib` (arm64: `aarch64-linux-gnu-`). Tests: `testes-jit/port.sh`.

## What is slow

Results are right in all of these; `LUA_JIT_STATS=1` names the regions that were refused.

- A `while` or `repeat` that is the first statement in the body of a `for`: both loops begin at the same instruction, and the region compiler refuses the outer one (`vloops`, `ljit_v_scan.c`). 1.1 to 5 times the time of the same loop with a `local` before the `while`.
- A `while` that ends the body of another `while`: the inner one is refused ("v:loops"). 1.2 to 2 times the time in the simplest forms, 5 to 8 in others.
- A closure that is called, or changes variables, where the slot of such a variable holds something else for the moment, and ways that meet inside the scope of a local which some of them don't have ("v:dead", "v:float loop"): the region, or its better version, is refused. Rare.
- Functions made by `load` and run once, with loops of 100 to 2,000 turns: 1.2 to 4 times the time of the interpreter, spent on compiling.
- Loops of more than 8,000 bytecodes that the rule above does not find: a `while` with thousands of short `if`s takes 1.5 to 2 times the time of the interpreter, a `for` with over a thousand float `if`s with `else` about 7 times.
- Many objects made before a loop in which each may escape: 40 of them are one compilation of 12 ms, 20 take 2.3 ms.
- A loop that calls a method, after objects of another class went through it for a while: about ten times slower than before, though still faster than the interpreter, and it stays so. Most other changes of what a loop assumes (tables that grow, other types, other objects) it recovers from; `testes-jit/recover.sh` tries them and lists those that it does not.
- Compiled loops over long lists that are entered again and again, since an entry looks at more than its own turns. A loop over `ipairs` counts the items of one type up to the end of the list first, about 75 us for a million of them: a search that ends with `break` after a few turns pays that each time (level with the interpreter up to about 1,000 items), and so does a loop that leaves compiled code every 17 turns or more. A loop over `pairs` finds its place again among float keys by looking through all nodes.
- With the collector stopped, a loop that makes tables which nothing needs until `collectgarbage("count")` has grown: 100 times slower than the interpreter, since those tables are not made and the count hardly grows.
