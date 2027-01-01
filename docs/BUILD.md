# Building and using LuaJato

## Ready-made archives

The [releases](https://github.com/edubart/luajato/releases) have the program `luajato`, `liblua` (static and shared) in `lib/`, and the C headers in `include/`.

| archive | needs |
|:--|:--|
| `linux-amd64`, `linux-arm64`, `linux-riscv64` | glibc 2.31 or newer (Debian 11, Ubuntu 20.04, RHEL 9; not Alpine) |
| `windows-amd64` | `lua55.dll` beside `luajato.exe` |
| `macos-arm64` | macOS 26 or newer; after a download by a browser: `xattr -dr com.apple.quarantine FOLDER` |

On riscv64 with glibc 2.31, a program that binds its functions at start (`-z now`, `LD_BIND_NOW=1`) runs without the JIT.

## Build

```bash
make -j            # ./lua and liblua.a
./lua program.lua
```

You need GNU make and **GCC 14 or newer**. GCC 16.2 or newer is best: the JIT then runs 5 to 8% fewer instructions.

If the compiler cannot build the JIT, `make` builds the plain interpreter **without an error**. To see which one you have:

```bash
LUA_JIT_STATS=1 ./lua -e 'local s = 0; for i = 1, 1e6 do s = s + i end'
```

With the JIT this prints lines that begin with `[jit]`.

| option | effect |
|:--|:--|
| `make JIT=0` | the plain interpreter |
| `make LTO=0` | no link-time optimization: slower, but needed by a program that replaces one of Lua's files |
| `make RPMALLOC=0` | `lua` uses the C library's allocator |
| `make JITDEFS='-DLUAJ_MAXCODE=128'` | other limits, listed in [`ljit_limits.h`](https://github.com/edubart/luajato/blob/jit/ljit_limits.h) |

Run `make clean` before you change an option.

## Settings

Environment variables, read when a state is created:

| variable | default | meaning |
|:--|--:|:--|
| `LUA_JIT=0` | on | **turns the JIT off** |
| `LUA_JIT_TIER=1` | 2 | only the simple first compiler |
| `LUA_JIT_THRESHOLD=n` | 64, 1024, 256 | runs before the first compiler, before the second (4 times as many calls of a function, and up to 8 times as many of both when there is much code already), and failed checks before it compiles again; sets all three |
| `LUA_JIT_MAXCODE=n` | 64 | megabytes of machine code per state, 1 to 512 (arm64: at most 32) |
| `LUA_JIT_STATS=1` | off | prints what was compiled |

## Use in a C program

As with stock Lua: include `lua.h` and link `liblua.a`.

```bash
gcc host.c liblua.a -lm -ldl
```

- C modules built for Lua 5.5 work.
- If the linker asks for `-fPIC`, or for a shared library: `make MYCFLAGS='-std=c99 -DLUA_USE_LINUX -fPIC'`.
- Lua compiled as C++, or with `LUA_32BITS` or another `LUA_FLOORN2I`, needs `JIT=0`.
- Each thread can have its own state, as in stock Lua.
- Where a process may not make memory executable, Lua runs in the interpreter. No page is writable and executable at the same time.

## Other platforms

All but Linux x86-64 with GCC are experimental.

| tested | platforms |
|:--|:--|
| all tests | Linux x86-64: GCC 14 to 16, clang 20 and 23 |
| under emulation | Linux arm64 and riscv64: GCC, clang 20 and 23 (qemu); Windows x86-64: MinGW GCC (wine). The arm64 archive also gets a short test on real hardware |
| a short test only | macOS 26 on arm64: Apple's clang 21 or newer |
| interpreter only | macOS on Intel, 32-bit machines, other compilers |

A cross build needs the target's compiler and tools, and `HOSTCC=gcc`:

```bash
make CC=x86_64-w64-mingw32-gcc HOSTCC=gcc
make CC=aarch64-linux-gnu-gcc HOSTCC=gcc AR="aarch64-linux-gnu-gcc-ar rc" RANLIB=aarch64-linux-gnu-gcc-ranlib
```
