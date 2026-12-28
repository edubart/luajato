# What is slow

Results are right in all of these. `LUA_JIT_STATS=1` prints what was compiled, and what was refused and why.

## Slower than the interpreter

| what | time | instead |
|:--|:--|:--|
| Functions made by `load` that run once, with loops of 100 to 2,000 turns | 1.2 to 4 times | |
| Thousands of small functions, all called about equally often | 1,000: up to 2 times; 4,000: 4 to 6 times | `LUA_JIT=0` |
| A `while` with thousands of short `if`s | 1.5 to 2 times | |
| A `for` with over a thousand `if`s with `else` on floats | about 7 times | |
| `ipairs` over more than 10,000 items, begun often and left after a few | about 5 times for 100,000 items | `for i = 1, #t do` |
| With the collector stopped, making unused tables until `collectgarbage("count")` has grown | 100 times | count turns |

## Slower than need be

| what | time | instead |
|:--|:--|:--|
| `while` or `repeat` as the first statement of a `for`: both begin at the same instruction, so the outer loop is refused | 1.1 to 5 times | put a `local` before it |
| `while` at the end of another `while`: the inner loop is refused (`v:loops`) | 1.2 to 2 times, sometimes 5 to 8 | |
| A loop that calls a method, once it has met objects of another class for a while | 10 times, for good; still faster than the interpreter | |
| 40 objects made before a loop in which each may escape | 12 ms to compile; 20 take 2.3 ms | |
| Compiled loops over long lists, entered again and again: `ipairs` counts the items first, `pairs` with float keys looks for its place | 75 us for a million items, each time | |

Rarely, a loop is refused because the slot of a closure's variable holds something else for the moment, or because ways meet inside the scope of a local that some of them don't have (`v:dead`, `v:float loop`).

## Slower than LuaJIT

The largest losses among the [benchmarks](https://github.com/edubart/luajato/blob/jit/bench/README.md#the-numbers-in-the-readme) that we know. One of the unread cases is 5.6 times slower.

| case | times slower | what it does |
|:--|--:|:--|
| `negative_lookup` | 8 | reads a field that the tables of an inheritance chain get and lose during the loop |
| `late_metamethod` | 5 | numbers become tables with an `__add` in the middle of a loop |
| `write_through` | 4 | writes through `__newindex` to a field that comes and goes |
| `peg_log_records` | 4 | parses with the library LuLPeg |
