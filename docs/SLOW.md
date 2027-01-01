# What is slow

Results are right in all of these. `LUA_JIT_STATS=1` prints what was compiled, and what was refused and why.

## Slower than the interpreter

| what | time | instead |
|:--|:--|:--|
| Functions made by `load` that run once, with loops of 300 to 2,000 turns | 1.2 to 2.7 times | |
| Thousands of small functions with short loops, or coroutines, all called about equally often | 2 to 4 times | `LUA_JIT=0` |
| With the collector stopped, making unused tables in an inner loop or a function until `collectgarbage("count")` has grown | 100 times and more | count turns |
| A `for i = 1, #t` over a million items or more of one type, in which an error under `pcall` comes every 20 turns or so, or which makes tables in a finalizer | 4 times with a million items, 40 times with four million | `ipairs` |
| A `while` with thousands of short `if`s | 1.5 to 2 times | |
| A chain of thousands of `elseif`s whose arms assign, when most of them are tried each time | 3 times | a table of functions |

## Slower than need be

| what | time | instead |
|:--|:--|:--|
| A loop that calls a method, once it has met objects of another class for a while | 5 to 20 times for one to ten million turns, then as before; still faster than the interpreter | |
| 40 objects made before a loop in which each may escape | 12 ms to compile; 20 take 2.3 ms | |

Rarely, a loop is refused because the slot of a closure's variable holds something else for the moment, or because ways meet inside the scope of a local that some of them don't have (`v:dead`, `v:float loop`).

## Slower than LuaJIT

The largest losses among the [benchmarks](https://github.com/edubart/luajato/blob/jit/bench/README.md#the-numbers-in-the-readme) that we know. One of the unread cases is 5.6 times slower.

| case | times slower | what it does |
|:--|--:|:--|
| `negative_lookup` | 8 | reads a field that the tables of an inheritance chain get and lose during the loop |
| `write_through` | 4 | writes through `__newindex` to a field that comes and goes |
| `peg_log_records` | 4 | parses with the library LuLPeg |
