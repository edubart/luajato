# Dynamic workload audit

This audit asks what the stock interpreter actually dispatches when each workload runs. It uses no JIT scores to choose similarities. The profiles help identify repeated mechanisms across apparently unrelated benchmarks, check the training split and choose controls for a compiler change.

## Explore the profiles

Run these examples from the suite directory. Only the stored [opcode index](index.tsv) and Lua 5.5 are needed.

```bash
# Rank training cases by the share of successive table reads.
lua5.5 diversity/find.lua diversity/index.tsv GETTABLE+GETTABLE train 10

# Find evaluation workloads heavy in closure creation.
lua5.5 diversity/find.lua diversity/index.tsv CLOSURE evaluation

# Rank training neighbors for a particular case.
lua5.5 diversity/find.lua diversity/index.tsv classic/nas/conjugate_gradient train 5

# Check the synthetic controls.
./diversity/test.sh
```

The query accepts an opcode, an ordered pair separated by `+`, or a case ID. The last two arguments default to `all` and 12. A single-opcode share divides by dispatches. A pair share divides by dispatches minus one. Each row also reports the absolute count so a short loop with a large percentage is easy to spot.

## Interpret the profiles

The coverage table counts workloads that dispatch each opcode or adjacent pair. A pair that occurs just once still counts as present. Check its frequency in the raw profile before treating it as representative.

The nearest-neighbor table compares each case with training workloads and with the whole suite, excluding self-matches. High affinity can suggest a useful control. Inspect the sources as well, since similar dispatch sequences can invoke different native code. Low affinity alone cannot establish independence from training.

To generate both tables locally from the frozen index, run these commands from the suite directory.

```bash
out=$(mktemp -d)
lua5.5 diversity/analyze.lua diversity/index.tsv "$out/audit.tsv" "$out/coverage.tsv"
```

## Recollect profiles

```bash
./diversity/build.sh /path/to/lua-5.5.1.tar.gz
JOBS=4 ./diversity/collect.sh
lua5.5 diversity/analyze.lua .build/diversity/counts.tsv .build/recomputed.tsv .build/coverage.tsv
```

The optional build uses the same checksum-pinned [PUC Lua 5.5.1 source archive](https://www.lua.org/ftp/) as the stock build. Without an archive argument it uses curl. It needs GCC, GNU make and tar. A Lua script inserts counters only into a temporary copy of the stock sources. The resulting `.build/lua-counter` is exclusively for profiling. Keep it separate from all timed engines. Collection defaults to `.build/diversity/`. Pass another output directory to keep several runs. A clean checkout can analyze the stored counts offline without building anything.

Each case runs in a fresh process. The sampler wraps the worker’s second checked invocation in memory. It excludes the first call, top-level fixture preparation, the outer scalar check and extra payload validation. It includes the workload's own checks, lazy loading inside that call and any program adapters. Errors, missing completion markers and child timeouts at 60 seconds fail collection.

The counter records every `vmfetch` dispatch in execution order across calls, returns, callbacks and coroutines. Fused operations such as the iterator loop inside `TFORCALL` may execute without a separate dispatch. The `c_calls` column counts entries through `precallC`. It gives no information about native code cost or identity. Operand types, data locality, GC costs, compiled paths and later phase changes require separate measurements. Hash traversal order and GC can change traces slightly between processes. For repeatability, retain the raw profile used for every comparison.

## Calculation

The raw file stores the first opcode and sparse counts of directed edges. Opcode numbers are zero-based indices in the `# names` header. Edge `i * N + j` denotes opcode `i` followed by opcode `j`, with `N` names. Each histogram uses the first dispatch plus incoming edge counts. Validation checks count balance, connectedness, unique IDs and complete totals. The suite, profiler and counter executable have separate SHA-256 fingerprints.

Normalize the edge counts within each case to probabilities. The Bhattacharyya coefficient is the sum of `sqrt(p[k]) * sqrt(q[k])` over shared edges. It ranges from 0 for disjoint support to 1 for identical distributions regardless of total work. The analyzer visits edges in numeric order and breaks exact ties by case ID. The nearest-neighbor data uses this single statistic. It does not factor in area labels, library names or execution speed. The default score of the benchmark suite remains unchanged.
