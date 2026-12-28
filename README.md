# LuaJato

LuaJato is Lua 5.5 with a just-in-time compiler. It runs the same programs as stock Lua, has the same C API, and compiles the functions and loops that run often to machine code.

- The interpreter and the libraries are Lua's own, from the [development repository](https://github.com/lua/lua) (commit febad3d2, after 5.5.1). The compiler is in the files `ljit*`.
- The machine code is put together from small pieces that GCC compiled when Lua was built (copy and patch). There is no assembler, no tracing, no second thread and no library to install.
- What a program can notice is in [DIFFERENCES.md](DIFFERENCES.md). Everything else is meant to be as in stock Lua: errors, hooks, the debug library, coroutines and the collector.

## This is a public beta

The compiler is young, and the checks before this version still found programs that it ran wrongly; those are cured. It stays a beta until several rounds of checks in a row find nothing. Until then, do not use it where a wrong result would do harm, or run it there with the JIT off.

This holds for Linux on x86-64, the only platform on which we run all tests. **Linux on arm64 and riscv64, and Windows, are experimental** ([below](#other-platforms)).

- **Turn the JIT off:** `LUA_JIT=0 ./lua program.lua`. This is the interpreter of stock Lua. `make JIT=0` builds it without the compiler.
- **Report a fault** as an [issue](https://github.com/edubart/luajato/issues): a program that gives another result than stock Lua, crashes, hangs, or takes longer than with `LUA_JIT=0`. `testes-jit/blame.sh ./lua program.lua` tells whether the JIT causes a wrong result, crash or hang, and in which loop or function. Please add what it prints, the program (as short as you can make it), the output that you expected, and `gcc --version`. Without the script (it needs bash and the source tree): `git log -1 --format=%h`, and whether the fault goes away with `LUA_JIT=0` and with `LUA_JIT_TIER=1` (only the simple first compiler).

## Speed

How many times as fast as the others LuaJato is: the geometric mean over the cases of [`bench/`](bench/README.md), with a 95% interval that says how much it depends on the choice of cases.

| | against LuaJIT 2.1 | against stock Lua 5.5 |
|:--|--:|--:|
| all cases | 1.48 (1.41 to 1.56) | 5.5 (5.1 to 5.9) |
| 118 cases that nobody read while working on the JIT | 1.28 (1.16 to 1.42) | 4.4 (3.8 to 5.1) |

The second line is the fairer one. There are 756 cases, of which LuaJIT can run 656 (104 of the 118); the others use what came with Lua 5.3 to 5.5. The time is that of short runs, with some of the compiling in it.

- **Against LuaJIT**, 497 of the 656 are faster and 159 slower, 111 of these by more than 10%. The largest losses among the cases that we know: a field that the tables of an inheritance chain get and lose while a loop reads it (`negative_lookup`, 8 times slower), numbers that become tables with an `__add` in the middle of a loop (`late_metamethod`, 5 times), writes through `__newindex` to a field that comes and goes (`write_through`) and parsing with the library LuLPeg (`peg_log_records`, both 4 times). One of the unread cases is 5.6 times slower.
- **Against stock Lua**, 9 of the 756 are slower, 2 of them by more than 10%. In runs 20 times as long none is.

Measured on 28 December 2026 with commit e6f5490e on a shared virtual machine (Intel Xeon at 2.1 GHz, 4 CPUs), CPU time, all three built by GCC 16.2: a plain `make` here, stock Lua's own makefile with `-O2`, and LuaJIT of 28 November 2026 (b82d612f). Other processors will give other ratios.

`bench/experiment.sh full ./lua` repeats the measurement.

## Download

Each version has [ready-made archives](https://github.com/edubart/luajato/releases): the program `luajato`, `liblua` as a static and a shared library in `lib/`, and the C headers in `include/`.

| archive | needs | JIT |
|:--|:--|:--|
| `linux-amd64` | glibc 2.31 or newer (Debian 11, Ubuntu 20.04, RHEL 9 or later; not Alpine) | yes |
| `linux-arm64` | the same | [experimental](#other-platforms) |
| `linux-riscv64` | the same; with glibc 2.31, a program that binds its functions at start (`-z now`, `LD_BIND_NOW=1`) runs without the JIT | [experimental](#other-platforms) |
| `windows-amd64` | keep `lua55.dll` beside `luajato.exe` | [experimental](#other-platforms) |
| `macos-arm64` | macOS 26 or later; not notarized: `xattr -dr com.apple.quarantine FOLDER` after a download by a browser | [experimental](#other-platforms) |

`luajato` loads C modules built for Lua 5.5.

## Build

```bash
make -j            # ./lua and liblua.a
./lua program.lua
```

Needed: Linux on x86-64 ([other platforms](#other-platforms) are experimental), GNU make, and **GCC 14 or newer** as `gcc` (or `make CC=...`). Take GCC 16.2 or newer if you can: the JIT is written and measured for it, and runs about 5 to 8% fewer instructions than with GCC 14 or 15. The result runs on every x86-64 CPU (SSE2).

If the compiler cannot build the JIT, `make` builds the plain interpreter **without an error**. This shows which one you have:

```bash
LUA_JIT_STATS=1 ./lua -e 'local s = 0; for i = 1, 1e6 do s = s + i end'
```

With the JIT it prints lines that begin with `[jit]`; without it, nothing.

| option | effect |
|:--|:--|
| `make JIT=0` | the plain interpreter |
| `make LTO=0` | without link-time optimization of the runtime: builds a little faster, runs slower |
| `make RPMALLOC=0` | `lua` with the C library's allocator instead of its own (`lrpalloc.c`) |
| `make JITDEFS='-DLUAJ_MAXCODE=128'` | other limits, see below |

Run `make clean` before you change an option.

### Other platforms

We run the whole test suite only on x86-64 Linux, with GCC 16.2 for each change and with GCC 14.2 and 15.3 before a release. All others are **experimental** in this beta: they were tried as far as it says here, and the compiler has changed since. If you use one, run the tests there first ([testes-jit/README.md](testes-jit/README.md)).

| platform | state |
|:--|:--|
| Linux x86-64, clang 20 and 23 (`make CC=clang`) | experimental JIT; passed the tests, but not tested with each change |
| Linux arm64 and riscv64 (rv64gc), GCC | experimental JIT; the whole test suite ran under emulation only (qemu); a short test of each release runs on real hardware for arm64, under qemu for riscv64 |
| Linux arm64 and riscv64, clang 20 and 23 | experimental JIT; ran under qemu only |
| Windows x86-64, MinGW GCC (`make CC=x86_64-w64-mingw32-gcc HOSTCC=gcc`) | experimental JIT; ran under wine only |
| macOS 26 on arm64, Apple's clang 21 or newer | experimental JIT; a short test of each release runs on a Mac |
| macOS on Intel, 32-bit machines, other compilers | interpreter only |

A cross build needs `HOSTCC=gcc`, and `AR` and `RANLIB` of the target.

## Use in a C program

Link `liblua.a` and include `lua.h` as with stock Lua: `gcc host.c liblua.a -lm -ldl`. C modules built for Lua 5.5 work. `liblua.a` uses the C library's allocator; only the `lua` program has its own. Most of Lua is one object in `liblua.a`: a program that brings its own version of one of Lua's files (a changed `lauxlib.c`, say) needs `make LTO=0`.

- For a shared library, or a program linked by a compiler that makes position-independent executables by default (as in most distributions), build with `make MYCFLAGS='-std=c99 -DLUA_USE_LINUX -fPIC'`.
- Lua has to be compiled as C, with `longjmp` for errors. Compiled as C++, or with `LUA_32BITS`, it needs `JIT=0`.
- Several states in several threads are fine, as in stock Lua: they share nothing.
- The process must be allowed to map memory and make it executable (`mprotect`). If it is not, the state runs in the interpreter. No page is writable and executable at the same time.

## Settings

Environment variables, read when a state is created (also with `lua -E`):

| variable | default | meaning |
|:--|--:|:--|
| `LUA_JIT=0` | on | **turns the JIT off** |
| `LUA_JIT_TIER=1` | 2 | only the simple first compiler |
| `LUA_JIT_THRESHOLD=n` | 64, 1024, 256 | how often something runs before it is compiled by the first and by the second compiler, and how often a check fails before that compiles again; sets all three |
| `LUA_JIT_MAXCODE=n` | 64 | megabytes of machine code per state, 1 to 512 |
| `LUA_JIT_STATS=1` | off | prints what was compiled |
| `LUA_JIT_DUMP=dir` | off | writes the machine code into files |
| `LUA_JIT_COUNT=n` | no limit | the second compiler (with `LUA_JIT_TIER=1`: the first) compiles only n times and names the last one; `testes-jit/blame.sh` uses it |

The defaults are in `ljit_limits.h`, with some limits that only the build can set. No program fails at a limit: what is too large for the second compiler runs in code of the first, and what finds no room for its code runs in the interpreter.

## More

- [DIFFERENCES.md](DIFFERENCES.md): what differs from stock Lua
- [INTERNALS.md](INTERNALS.md): goals and principles, a tour of the compiler's sources, rules for changing them, limits, and what is slow
- [testes-jit/README.md](testes-jit/README.md): the tests; `testes-jit/check.sh` runs them
- [bench/README.md](bench/README.md): the benchmarks
- [LUA_BUGS.md](LUA_BUGS.md): bugs of stock Lua found on the way; LuaJato has them, too

Lua is made by the Lua team at PUC-Rio, see [lua.org](https://www.lua.org/). Please don't bother them with problems of LuaJato unless they show with stock Lua, too. The license is Lua's (MIT), at the end of `lua.h`.
