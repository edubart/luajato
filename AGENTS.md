# Working on LuaJato

Instructions for AI agents, and for people who change the code. LuaJato is Lua 5.5 with a copy-and-patch JIT of two tiers.

Read first:

- [How it works](README.md#how-it-works) in the README: stencils and the two tiers
- the head of `ljit.h`: the correctness contract, rules I1 to I20. In short: wherever one part hands over to another, the Lua stack, `savedpc` and `CallInfo` are as stock Lua would have them
- the head of `ljit_v.h`, before you work on tier 2: it follows one loop from bytecode to machine code
- [testes-jit/README.md](testes-jit/README.md), before you add or change a test
- [bench/AGENTS.md](bench/AGENTS.md), before you work on speed

## Commands

```bash
make -j                                   # ./lua and liblua.a; 'make clean' before other options
bench/build-stock.sh                      # once: the stock Lua that the tests compare with
testes-jit/run.sh --lua ./lua FILE.lua    # one test or folder, against stock Lua: seconds
testes-jit/fuzzall.sh --lua ./lua 60      # generated programs, for 60 seconds
testes-jit/check.sh                       # everything, before a change is done: about 2 minutes on 16 CPUs
testes-jit/check.sh --full                # at a milestone
bench/experiment.sh count OLD NEW         # instructions of two builds
bench/experiment.sh compare OLD NEW CASE  # time of two builds
```

- `check.sh` makes its own builds in `testes-jit/.build/`. **Without `--lua ./lua`, `run.sh` and `fuzzall.sh` test those, not your last `make`.**
- The tests run on the CPUs of `GATE_CPUS`, by default 16-31. Set it on a machine that has fewer.

## Principles

1. **Correctness > efficiency > simplicity > minimalism.** Between two solutions that do about equally well, take the simpler one.
2. **Behave like stock Lua**, with errors, hooks, the debug library, the collector and the order of `pairs`.
3. **Every mechanism earns its size.** It raises the average speed clearly, on programs that it was not made for, and its compile time counts.
4. **General mechanisms first.** Tune nothing for a single program or benchmark. Look at real programs.
5. **Numeric and everyday programs both count**, also big integers (`lua-bint`). Do not speed up one kind at the cost of the other.
6. **Stay small.** The JIT is not larger than Lua itself (core and libraries), and has few compiler passes.
7. **x86-64 Linux with GCC and plain `make` is what counts.** What another machine needs stays in few files.

## Design decisions

- No tracing, no assembler, no code generator of our own, no second thread.
- One optimizing compiler: simple data, and naive algorithms over it.
- Better templates rather than more code that writes code.
- Strings are matched by Lua's own patterns. Of Lua's library code, only `table.sort` and `table.concat` have a version here (`ljit_table.h`, the same steps without the C API).

## Rules for every change

- **Lua's own files:** change as little as possible, nearly always inside `#if defined(LUA_USE_JIT)`. This shows all changes: `git diff febad3d2 -- 'l*.c' 'l*.h' ':!ljit*' ':!lrpalloc*'`.
- **Tests:** `testes-jit/check.sh` has to pass. Every new guard gets a test that fails without it, and a mutation point (`testes-jit/mutate.sh`). A fixed bug gets a test.
- **Expect wrong values, not crashes.** Most faults are a value that was right a moment ago. Compare with stock Lua, at several values of `LUA_JIT_THRESHOLD`, with generated programs too.
- **Differences:** what a program can notice goes into [DIFFERENCES.md](docs/DIFFERENCES.md). What gets slow goes into [SLOW.md](docs/SLOW.md).
- **Review:** a large change is reviewed by somebody who did not write it. Ask for its assumptions to be checked: that finds what all tests pass.

For speed, in this order:

1. Count an upper bound of the gain before you write the code.
2. Compare instructions with `count`, on programs that the change was not made for. The hash seed alone moves some by several percent.
3. Run `count OLD NEW loops`, too: large programs hide what small loops lose.
4. Measure time with `compare`. Always do so if a branch on data comes or goes, since counts do not show its cost.

## Rules for tier 2

- **Operations:** each is one row in `ljit_v_ops.h`.
- **Memory:** it is divided into kinds (`VK_*` in `ljit_v.h`), each with a version that a store of that kind changes. A loaded value is used again only while the version is the same. So an operation has to declare every kind that it changes. If it does not, nothing fails but the results.
- **Guesses:** a decision that depends on a type or a value needs a check of it. `VDECIDED` marks a value whose type was a guess. The slots seen when compiling are guesses, not facts.
- **Collector:** it does not see registers. A template that makes an object or calls a metamethod needs all tables and strings in slots.
- **Side effects:** a template must have none before its last check that leads to tier 1, because tier 1 runs the instruction again.
- **Registers:** what runs before they are stored needs the signature of tier 2. On some machines other code destroys them.
- **Unused templates:** `testes-jit/stencilrefs.lua` fails for a template that nothing can ask for.
- **Run-time checks:** in the build `check` (`ljit_v_test.c`), a region compares what it believes with the memory. These checks can hide a fault, so test the release build, too. They do not find wrong exits or wrong paths; only the comparison with stock Lua does.

## Map of the sources

In a good order to read. The first five rows are the core. The head of each file has its details.

| files | what |
|:--|:--|
| `ljit.h` | the settings and the correctness contract (I1 to I20). `LUA_USE_JIT` in `lvm.c` shows how the interpreter enters compiled code |
| `ljit_stencil.h`, `ljit_s_*.c` | how a stencil is written, and the stencils by family of bytecodes; begin with `ljit_s_arith.c` and `ljit_s_loop.c`. Those of tier 2 are `ljit_s_t2.c`, `tl`, `tm` and `tn` |
| `ljit.c` | tier 1, the memory for code, entry and exit |
| `ljit_t2.h`, `ljit_r_t2.c` | what a region is, how it is entered and left, statistics |
| `ljit_v.h`, `ljit_v*.c` | the region compiler. The head of `ljit_v.h` follows one loop from bytecode to machine code; the operations are in `ljit_v_ops.h` |
| `ljit_r_*.c` | what stencils call: slow paths, library functions, metamethods |
| `ljit_emit.h`, `ljit_limits.h` | the interface between the parts, the limits |
| `ljitgen*.lua` | the generator of `ljit_stencils.h`, at build time. Never edit that file |
| `ljit_x86_64.h`, `ljit_arm64.h`, `ljit_riscv64.h` | one per machine; the first describes the interface |
| `ljit_os.h`, `ljit_macho.h` | what depends on the system |
| `ljit_table.h`, `ljit_hash.h`, `ljit_inline.h`, `lrpalloc.c` | beside the JIT: `table.sort` and `table.concat`, the hash of strings, hints for GCC, the allocator of `lua` |

## Finding a fault

| to see | use |
|:--|:--|
| whether the JIT is the cause | `LUA_JIT=0`, then `LUA_JIT_TIER=1` |
| a fault sooner | `LUA_JIT_THRESHOLD=0`, which compiles everything at once |
| which compilation causes it | `testes-jit/blame.sh ./lua x.lua` |
| what was compiled or refused, why, and how often checks failed (`deopts`) | `LUA_JIT_STATS=1` |
| the table of values of each region | a build with `make TESTS=-DVDUMP`, run with `VDUMP=1` |
| the machine code | `LUA_JIT_DUMP=DIR`, for a folder that exists |
| where the time goes, by template | `bench/profile.sh ./lua CASE` |
| whether a loop recovers when its assumptions change | `testes-jit/recover.sh` |
| whether code is compiled, or left, again and again | `testes-jit/steady.sh -v` |

`LUA_JIT_COUNT=n` stops tier 2 after n compilations and names the last one; with `LUA_JIT_TIER=1` it does so for tier 1. `testes-jit/blame.sh` uses it.

## Limits

Nothing fails at a limit. Most are in `ljit_limits.h`, with the reasons, and `make JITDEFS='-D...'` changes them. The registers of a function (`VSLOTS`) and the bytecodes compiled for a region (`VMAXSTEPS`) are in `ljit_v.h`. The head of `ljit.h` lists the environment variables that change some at run time.

| what | default | beyond it |
|:--|:--|:--|
| machine code of a state | 64 MB (arm64: 32) | a full collection frees unused code; what finds no room is interpreted. Tier 2 stops at 7/8 |
| tier-1 code made while each function waits only for its first 64 calls and turns | 512 KB | new ones wait 9 times as long; many that get hot in turn by calls stay in the interpreter |
| bytecodes that each turn of a loop, or call of a function, has to run | 1,000, if it is longer than 8,000 | stays in the interpreter |
| bytecodes of a region | 8,000 | tier 1; inner loops get their own regions |
| bytecodes compiled for a region, repeated ones counted again | 142,400 | the same |
| values of a region | 32,000 | the same |
| loops of a region | 32 | tier 1 |
| bytecodes inlined into a region | 900, and 4 functions deep | a normal call |
| registers of a function | 120 | tier 1 |
| tables of a region that are not made | 60 | the table is made |
| regions of a function with thousands of loops | 0.1 s of compiling | tier 1 |

On arm64 and riscv64, a loop with slots further than 255 (riscv64: 127) from the start of its frame stays in tier 1. The machine code of a state can be set to at most 512 MB (arm64: 32), since calls in it reach 2 GB (arm64: 128 MB).

## Other machines

Each machine has one header, one file of the generator, and a few flags in the makefile. Code for x86-64 uses nothing newer than SSE2.

- macOS: the JIT does not use `MAP_JIT`. By Apple's documentation a program with the hardened runtime needs the entitlement `com.apple.security.cs.allow-unsigned-executable-memory` (not tried).
- `testes-jit/port.sh arm64` (or `riscv64`, `windows`) tests under emulation.
- `testes-jit/hw.sh` tests on real hardware what emulation cannot show: speed, caches of several cores, other page sizes.
