# Differences from stock Lua

This is the list of what a program can notice, compared with stock Lua 5.5 (commit febad3d2) built by the same compiler. Whatever is not here should be the same; if it is not, that is a bug. Every new difference has to be added here.

Results, errors and their messages, integer overflow and the last digit of floats are the same, and so are the rules by which `pairs` orders a table (the order of string keys changes from run to run in both; with a fixed seed, see [below](#a-fixed-hash-seed)). So are the bugs of stock Lua ([LUA_BUGS.md](LUA_BUGS.md)). Bytecode from `string.dump` is the same, too.

`LUA_JIT=0` removes the differences that come from compiled code. Those marked **(build)** come from how Lua is built with the JIT and stay; `make JIT=0` removes them. Those marked **(always)** are in every build.

## Hooks and Ctrl-C

Hooks set with `debug.sethook`, or by `lua_sethook` between instructions, behave as in stock Lua. While a hook is set, the program runs in the interpreter, so it is slow.

Hooks set **from a signal handler** differ. The `lua` program does this for Ctrl-C.

- They are noticed late, never early: usually after a few instructions, but in a counted loop (`for i = a, b`) after up to 65,536 turns. This holds for loops whose turns are short: those with inner loops, library calls, or strings that are compared or used as keys look at each turn.
- The return event of the function that runs then can be missing. If the hook comes while a compiled function is in a loop or in a library function, and that ends before the hook is noticed, it counts as set after the function returned: the first event is the next call or return.
- In a compiled function without loops and library calls, the return event of such a hook can show older values in variables that the function does not use any more.

## Debug library

- `debug.getlocal` may show other values in `(temporary)` slots, those that belong to no variable. Compiled code does not store what nobody reads again: an older value, or nil, may be there. Variables, arguments and the values of a pending expression are right. So are the `(for state)` slots of a running loop.
- A function called inside a table constructor, or while a function fills its new table, can reach that unfinished table with `debug.getlocal`. The order of `pairs` may then be another than in stock Lua, there and in the finished table if the function adds a key. If it puts another table in its place with `debug.setlocal`, a loop that runs over that table may raise "invalid key to 'next'".
- In the frame of `table.sort`, seen from the order function, the `(C temporary)` slots have other values. **(build)**
- The registry has one more key, a light userdata: the JIT keeps its own objects there.
- After "not enough memory" in a table constructor of several lines, a traceback names the line of the field; stock Lua names an earlier line.

## Memory and the collector

- Tables that nothing needs as tables are not made (`local p = {x = 1, y = 2}; s = s + p.x`). Nor are closures that are only called, some strings (numbers put into the result of `string.format` or `..`), and buffers. So `collectgarbage("count")` grows less.
- So collections come at other moments, usually later, and finalizers, weak tables and `__gc` with them. A program must not count on the moment in stock Lua either.
- With the collector stopped, a loop that makes such tables until `collectgarbage("count")` has grown runs much longer, since the count hardly grows (over 100 times as many turns in our test).
- In the generational mode, which the `lua` program uses, a minor collection waits for at least 512 KB of new objects, unless there are finalizers or the parameters were changed. A small program can take up to about 512 KB more memory for that. When that mode goes over to major collections in a heap over 1 MB, the first cycle waits for 2.5 MB of new objects. **(always)**
- `collectgarbage("count")` is 16 bytes higher for each function in the source. **(build)**
- It does not count the memory of the JIT: the machine code (up to 64 MB per state, `LUA_JIT_MAXCODE`) and its tables. When the room for machine code is full, a full collection runs (not while the collector is stopped). Example: a program with 20,000 different small functions, each called 70 times, takes 78 MB where stock Lua takes 14.
- Each state with compiled code reserves up to 96 MB of **addresses** (not memory). There is room for about 220 such states in a process (110 if the program is not position-independent); further ones run in the interpreter until one is closed.

## Limits

- A call from Lua through C to Lua (`pcall`, `string.gsub`, `table.sort`, `load`) takes up to about 900 bytes more of the C stack: 1.0 to 1.3 instead of 0.7 KB for `pcall`, 2.0 instead of 1.1 for `load`. With Lua's limit of 200 such levels that is at most 180 KB: a matter only for threads with very small stacks. **(build)**
- The `lua` program's allocator is for one thread. A C module that takes it with `lua_getallocf` must not call it from another. (A state that it makes with that function by `lua_newstate`, as Lua Lanes does, gets the C library's and may run in any thread. A function that a module puts around that state's allocator with `lua_setallocf` has to call the one that `lua_getallocf` gives for that state, not the program's.) (`make RPMALLOC=0`, or a host that links `liblua.a`, has the C library's.) **(build)**
- In the `lua` program a full userdata whose size is no multiple of 16 can lie at a multiple of 8 only, which is what Lua promises. Stock Lua with glibc always gives 16. **(build)**
- Under a limit of address space (`ulimit -v`), a program that fills its memory and goes on after "not enough memory" can meet that error again at once, outside of the `pcall` that caught the first: that allocator uses a freed block again only for the same size until its whole slot is empty. `make RPMALLOC=0` helps. **(build)**
- A recursion that ends in "stack overflow" can come one instruction further; in a message handler that overflows the stack again it can end one level earlier, with the same error.
- A chain by `__index` of exactly 1,999 or 2,000 tables that ends in a string gives what that string gives, where stock raises "'__index' chain too long". Longer chains and loops raise it as in stock.
- If a process gives up the right to make memory executable (`PR_SET_MDWE`, a seccomp filter), what is compiled stays in use and nothing more is compiled.
- A loop over `ipairs` looks at the whole list when it begins. If it mostly ends early (`break` or `return` after a few items) and runs often, on lists of more than about 10,000 items, it can be slower than in stock Lua: 20,000 such searches in a list of 100,000 items took 16 ms, against 3 in the interpreter. `for i = 1, #t do local v = t[i]` has no such cost (0.4 ms).
- If a function makes a table, sets one of its fields to nil and then gives it a value again, `pairs` can list that field at another place than in stock Lua: in compiled code the garbage collector may run between the two stores (about one in 10,000 such tables). In stock Lua, too, it may if anything is allocated between them.
- `{table.unpack(t)}` in compiled code copies the list at once. At the very end of a deep recursion, where the stack of 1,000,000 slots has no room left for the items, it gives the copy, and stock Lua raises "too many results to unpack".
- C++ exceptions cannot pass through compiled code. A host that needs them compiles Lua as C++, with `JIT=0`.

## Numbers

- **Rounding.** The JIT is right for rounding to nearest, the only mode that Lua and C compilers expect by default. A host that calls `fesetround` with another mode may get other last digits, other signs of zero (`%`, `//`, constants), and other integers from `math.floor(x / y)` above 2^52. Some of that comes from GCC's options and shows with `LUA_JIT=0`, too. The same goes for numbers below 2^-1022, and for a division by 2^1023, when a C library built with `-ffast-math` makes the CPU take such numbers for zero.
- With two NaNs as operands, which of them comes out, and so the sign that `print` shows, can differ on arm64.

## A fixed hash seed

Strings have another hash than in stock Lua (`ljit_hash.h`). Nobody sees it while the seed is random, as in the `lua` program. A host that gives `lua_newstate` a fixed seed, or is built with its own `luai_makeseed`, has the same order of string keys in each run, but not the order that stock Lua has with that seed. What depends on it differs, too: `next`, and `#t` of a table with holes. **(build)**

## On arm64 and riscv64

These are experimental in this beta: they ran only under emulation so far, and we don't run all tests there (see [README.md](README.md#other-platforms)). The same is true of Windows, which ran only under wine. This list was checked on x86-64 Linux.

- Functions with more than about 1 MB of machine code, and on riscv64 those with more than 127 registers, stay in the interpreter.
- arm64: where `malloc` returns tagged pointers (Android, HWASan, MTE), nothing is compiled.
- arm64: a state that goes to another CPU without any system call in between could in theory run old code there after code memory was used again. Not seen; `testes-jit/icstress.c` looks for it on hardware.

## In the sources

Lua's own files have about 220 more lines, nearly all inside `#if defined(LUA_USE_JIT)`: most in `lvm.c`, where the interpreter counts calls and loops and enters compiled code. `git diff febad3d2 -- 'l*.c' 'l*.h' ':!ljit*' ':!lrpalloc*'` shows them. With `make JIT=0` the interpreter is stock Lua's but for the two rules of the collector above, one attribute for GCC, and a few fields and statements that do nothing.
