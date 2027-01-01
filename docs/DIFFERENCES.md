# Differences from stock Lua

**Programs give the same results, errors and messages.** What differs is mainly when the collector runs, how much memory is used, how soon Ctrl-C is noticed, and what the debug library shows in temporary slots.

This is the full list, compared with stock Lua 5.5 (commit febad3d2) built by the same compiler. Any other difference is a bug. The [bugs of stock Lua](LUA_BUGS.md) are the same. What is slower than in stock Lua is in [SLOW.md](SLOW.md).

`LUA_JIT=0` removes all differences but those marked **(build)**, which `make JIT=0` removes, and **(always)**.

## You may notice

- **Collections come at other moments**, usually later, and with them finalizers and weak tables. Compiled code does not make tables, closures, strings and buffers that nothing needs, so `collectgarbage("count")` grows less. It does count the result of `table.concat` over 1 KB, which stock Lua leaves out. While a loop that calls metamethods runs, an object can stay alive that was in a variable or temporary slot before it, so do not wait in such a loop for a finalizer without a limit.
- **The JIT needs memory** that `collectgarbage("count")` does not show: up to 64 MB of machine code per state (`LUA_JIT_MAXCODE`), and its tables. When that room is full, a full collection runs.
- **Small programs can take 512 KB more.** In generational mode, a minor collection waits for that much, unless there are finalizers or changed parameters. After a change to major collections in a heap over 1 MB, the first cycle waits for 2.5 MB. **(always)**
- **Ctrl-C can come late**: in a short counted loop after up to 65,536 turns. This holds for all hooks set from a signal handler.
- **A program with a hook is slow**, since it runs in the interpreter. Hooks set with `debug.sethook` behave as in stock Lua, but for the case below.
- **`debug.getlocal` may show other values in `(temporary)` slots.** Variables and arguments are right, but for the rare cases below.
- **With a fixed hash seed**, `next`, `pairs`, and `#t` of a table with holes give another order or border than stock Lua with that seed. The `lua` program has a random seed. **(build)**
- **C++ exceptions cannot pass through compiled code.** A host that needs them compiles Lua as C++, with `JIT=0`.
- **The `lua` program's allocator is for one thread.** A C module must not call what `lua_getallocf` gives from another thread. A new state made with it may run in any thread; a function put around that state's allocator has to call the one that `lua_getallocf` gives for that state. `make RPMALLOC=0` and `liblua.a` have the C library's. **(build)**

## Rare cases

Hooks set from a signal handler:

- The return event of the running function can be missing, if a loop or library function in it ends before the hook is noticed.
- In a function that is about to return, events can show older values in variables and arguments.

Debug library:

- With a hook, a long `table.concat` has two events fewer, those of a C function that closes its buffer. **(build)**
- Code that reaches an unfinished table with `debug.getlocal` can see another order of `pairs`, also later if it adds a key. If it replaces that table with `debug.setlocal`, a loop over it may raise "invalid key to 'next'".
- A finalizer that runs when a function is about to return can see older values in the variables and arguments of that function.
- The `(C temporary)` slots of `table.sort` have other values. **(build)**
- `table.sort` without an order function can put equal strings of more than 40 characters in another order, which only `%p` shows. **(build)**
- Two equal strings of more than 40 characters that a function makes in the same way can be one object, which only `%p` and `lua_topointer` show.
- The registry has one more key, a light userdata.
- After "not enough memory" in a table constructor of several lines, the traceback names the line of the field, not an earlier one.
- If a function under `pcall` gets "not enough memory", the error can leave that `pcall` and end in the next one around it. The code after the inner `pcall` is then skipped. This needs a hot loop or function that makes tables or closures and calls `pcall`.
- If a request for memory is refused while a state loads its first function, the JIT's entry in the registry comes with a later function. A program that loads code while it goes through the registry can then get an entry twice.
- After "not enough memory" in a loop that makes tables or closures, its variables, and what it last stored in tables and upvalues, can be of different turns. Only what outlives the error sees that: those tables, a closure that uses the variables, `__close`, or `debug.getlocal` of the dead coroutine.

Tables:

- If a field is set to nil and later set again, `pairs` can list it at another place (about one in 10,000 such tables). That depends on whether the collector runs in between, with stock Lua, too, and compiled code also runs it in loops that allocate nothing.
- `{table.unpack(t)}` can succeed at the very end of a deep recursion, where stock Lua raises "too many results to unpack".
- `select(n, ...)`, and a function that passes `...` to itself in a tail call, can succeed with so many extra arguments that stock Lua raises "stack overflow".

Memory and stack:

- `collectgarbage("count")` is 16 bytes higher for each function in the source. **(build)**
- Each state with compiled code reserves up to 96 MB of addresses, not memory. About 220 such states fit in a process (110 if the program is not position-independent); further ones run in the interpreter.
- A call from Lua through C to Lua, such as `pcall`, takes up to 900 bytes more of the C stack: at most 180 KB in all. **(build)**
- A "stack overflow" can come one instruction later, one level later in a function that calls `select('#', ...)` or the like, or one level earlier in a message handler that overflows again.
- Under `ulimit -v`, a program that goes on after "not enough memory" can meet that error again at once. `make RPMALLOC=0` helps. **(build)**
- In the `lua` program, a full userdata whose size is no multiple of 16 may be aligned to 8 bytes only. **(build)**
- If a process gives up the right to make memory executable, nothing more is compiled.

Numbers:

- After `fesetround` with another mode than to nearest, last digits, signs of zero, and `math.floor(x / y)` above 2^52 can differ. Some of this shows with `LUA_JIT=0`, too.
- Compiled code can raise floating-point exceptions that stock Lua does not, since it divides or converts before the test that guards it. Results are the same, but a host that traps them (`feenableexcept`) needs `LUA_JIT=0`.
- The same holds for numbers below 2^-1022, and for a division by 2^1023, if a library built with `-ffast-math` makes the CPU take such numbers for zero.
- On arm64, the sign that `print` shows for a NaN made from two NaNs can differ.

arm64 and riscv64 only:

- Functions with over 1 MB of machine code, and on riscv64 those with over 127 registers, stay in the interpreter.
- Where `malloc` returns tagged pointers (Android, HWASan, MTE), arm64 compiles nothing.
- On arm64, a state that moves to another CPU without a system call could in theory run old code there. `testes-jit/icstress.c` looks for it.
