# LuaJato

**LuaJato is Lua 5.5 with a copy-and-patch method JIT.** It runs the same programs as stock Lua, and compiles what runs often to machine code.

- **It is Lua.** The interpreter, the libraries and the C API are Lua's own. It stays fanatically close to stock Lua 5.5.
- **It is fast.** On average over [our benchmarks](#speed) it is 1.55 times as fast as LuaJIT, and 5.8 times as fast as stock Lua.
- **It is small.** The compiler has fewer lines than Lua itself, and needs no library.

## Try it

With GCC 14 or newer on x86-64 Linux:

```bash
make -j
./lua program.lua
```

Or take a [ready-made archive](https://github.com/edubart/luajato/releases). [BUILD.md](docs/BUILD.md) has the build options, settings, other platforms, and use in a C program.

## Goals and principles

The goal is an efficient JIT for Lua 5.5, over a broad set of programs, that behaves like stock Lua and stays close to its sources.

- **Correct, efficient, simple and minimal**, in this order.
- **Many cases first:** no overfitting to benchmarks. Numeric code gets fast without a loss for everyday programs.
- **Every technique earns its place:** it has to raise the average speed clearly, and its compile time counts.
- **One optimizing compiler**, with as few passes as possible. No tracing, no assembler, no code generator of our own.
- **Small:** few changes to Lua's own files, and a JIT not larger than Lua itself.

## Speed

How many times as fast LuaJato is, as the geometric mean over [756 benchmarks](https://github.com/edubart/luajato/blob/jit/bench/README.md), with 95% intervals:

| | against LuaJIT 2.1 | against stock Lua 5.5 |
|:--|--:|--:|
| 118 cases kept unread by the work on the JIT | 1.32 (1.20 to 1.46) | 4.7 (4.0 to 5.4) |
| all cases | 1.55 (1.47 to 1.64) | 5.8 (5.4 to 6.2) |

The first line is the fairer one. LuaJIT is still faster in about a quarter of the cases that it can run, at worst 5 times. See [what is slow](docs/SLOW.md) and [how this was measured](https://github.com/edubart/luajato/blob/jit/bench/README.md#the-numbers-in-the-readme).

## How it works

**Copy and patch.** The JIT makes machine code by copying pieces that GCC has compiled.

1. **When Lua is built**, GCC compiles a small C function, a *stencil*, for each bytecode, often in several variants. A script cuts out the machine code and notes the holes in it: the places for operands, addresses and jumps.
2. **When a program runs**, the JIT copies the stencils that it needs one after the other, and patches the holes with the actual values. Each piece goes on to the next, so they form one piece of code.

So compiling is quick, the code is optimized by GCC, and there is no assembler to maintain.

**Two tiers.** Every function starts in Lua's own interpreter. What runs often is compiled, first simply, then well:

```
              64 calls or turns          1024 more
 interpreter ------------------> tier 1 -----------> tier 2 region
      ^                          |    ^                   |
      +---- hook, error, --------+    +-- check failed, --+
            no stencil                    loop left
```

- **Tier 1** compiles a whole function, one stencil for each bytecode. Values stay on the Lua stack, so the interpreter can take over at any bytecode.
- **Tier 2** compiles a hot loop or function, with the functions that it calls put in line. It keeps values in registers, and leaves out tables and closures that nothing needs. It relies on the types it has seen, and checks them, before the loop where it can. If a check fails, tier 1 goes on.

For `for i = 1, n do s = s + t[i] end` with floats, a turn in tier 2 is four instructions:

```asm
loop:  movsd  xmm1, [rbx+r15*8]    ; t[i]
       addsd  xmm0, xmm1           ; s = s + t[i]
       sub    r15w, 1              ; one turn less
       jae    loop
```

## This is a beta

LuaJato is an experiment. The compiler was developed in about a week, and mostly written by AI with human steering and supervision. All platforms but x86-64 Linux with GCC are experimental.

`LUA_JIT=0 ./lua program.lua` turns the JIT off.

## More

- [BUILD.md](docs/BUILD.md): building, platforms, settings, use in a C program
- [DIFFERENCES.md](docs/DIFFERENCES.md): what differs from stock Lua
- [SLOW.md](docs/SLOW.md): what is slow, and what to write instead
- [AGENTS.md](https://github.com/edubart/luajato/blob/jit/AGENTS.md): how to change the code, with a map of the sources
- [bench/README.md](https://github.com/edubart/luajato/blob/jit/bench/README.md): the benchmarks
- [LUA_BUGS.md](docs/LUA_BUGS.md): bugs of stock Lua, which LuaJato shares

Lua is made by the Lua team at PUC-Rio, see [lua.org](https://www.lua.org/). Please don't bother them with problems of LuaJato. The [license](LICENSE) is Lua's (MIT).

## Testing

- **Lua's own test suite** has to pass, with the JIT off and on.
- **Over 900 test programs** have to behave as in stock Lua: the same output, errors and exit status, byte for byte.
- **Random programs** from over 90 generators are compared in the same way, new ones in every run.
- **Mutation testing** removes the JIT's checks one at a time, and a test has to notice.

The [test guide](https://github.com/edubart/luajato/blob/jit/testes-jit/README.md) has the details.

## Report a fault

Open an [issue](https://github.com/edubart/luajato/issues) if a program gives another result than with stock Lua, crashes, hangs, or takes longer than with `LUA_JIT=0`. Please add:

- the program, as short as you can make it, and the output that you expected;
- what `testes-jit/blame.sh ./lua program.lua` prints, or whether the fault goes away with `LUA_JIT=0`;
- the name of the archive, or the git commit and the version of GCC.
