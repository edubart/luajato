# A tour of the JIT's sources

For readers of the C code: which file does what, and in what order to read. Details are in the comments at the head of each file.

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
| `ljit_t2regs.h`, `ljit_s_t2.c`, `ljit_s_tm.c` | its stencils and their registers |

*Beside the JIT*

| file | what |
|:--|:--|
| `ljit_table.h` | `table.sort` and `table.concat` without the C API |
| `ljit_hash.h` | the hash of strings, 8 bytes at a time |
| `ljit_inline.h` | what GCC shall inline in Lua's own files |
| `lrpalloc.c`, `lrpalloc.h` | the allocator of the `lua` program |
| `lfmod.c` | `fmod` for builds with a profile |

## Looking at it work

- `LUA_JIT_STATS=1 ./lua x.lua` prints each region that was compiled or refused, with the reason, and how often checks failed (`deopts`).
- `bench/profile.sh ./lua CASE` shows where the time goes, by template.
- A build with `make TESTS=-DVDUMP` prints the table of values of each region when `VDUMP=1` is in the environment.
- `LUA_JIT_THRESHOLD=0` compiles everything at once: the quickest way to a fault.
- `testes-jit/blame.sh ./lua x.lua` finds the one compilation that brings a fault. It uses `LUA_JIT_COUNT=n`: tier 2 compiles n times and then no more.

## Changing it

- Every guard has a test that fails without it, and `testes-jit/check.sh` has to pass ([testes-jit/README.md](testes-jit/README.md)).
- A fault in this kind of program is seldom a crash. It is a value that was right a moment ago. Compare with stock Lua, at several thresholds, with generated programs too (`testes-jit/fuzzall.sh`).
- The rules for tier 2 are in [JIT_REPORT.md](JIT_REPORT.md), with a list of ideas that were tried and did not pay. Read it before you start on an old one.
