# Benchmark reference

For a focused QLua change start with [experiment.sh](README.md). Use the lower-level commands here for cross-engine measurements, training and publication.

## Getting started

The suite needs Linux, Bash, a Lua 5.5 controller, GNU coreutils including `timeout` and `sha256sum`, findutils and awk. CPU pinning uses `taskset`. GNU `/usr/bin/time` is optional for diagnostic peak RSS. Copy this directory anywhere without `.build/`. It contains the Lua modules, inputs, reference answers, reporting tools and licenses. Supply the executables you want to compare. The suite never loads installed rocks or native modules.

From the suite directory with stock Lua 5.5 installed, try these commands.

```bash
./run.sh list --match '^classic/'
./run.sh check --engines stock --match '/dkjson_'
./run.sh check --engines stock,luajit --match '^libraries/argparse/'
./run.sh --help
```

The controller is `.build/lua-stock`, else `lua5.5` from the PATH. If there is neither, `./build-stock.sh` builds the first: from this repository's history, or in a standalone copy from an archive that it checks against the [Lua 5.5.1 release digest](https://www.lua.org/ftp/) (pass a local one, or it uses curl). `LUA55` names another controller.

| Engine | Executable | Purpose |
|:--|:--|:--|
| `qlua` | `--qlua PATH` or `qlua` | QLua using both tiers |
| `tier1` | Same QLua executable | Restrict to Tier 1 using `LUA_JIT_TIER=1` |
| `off` | Same QLua executable | Interpreter using `LUA_JIT=0` |
| `stock` | `--stock PATH`, local `.build/lua-stock`, then `lua5.5` | PUC Lua 5.5 |
| `luajit` | `--luajit PATH` or `luajit` | LuaJIT with JIT enabled |
| `pgo` | `--pgo PATH` or `qlua-pgo` | Profile-trained QLua |

The wrapper resolves explicit paths from the caller's directory. It checks engine identity and records executable hashes. QLua and stock share a version banner, so the driver probes for QLua's tier statistics. LuaJIT runs portable workloads and, when its syntax probe succeeds, compatible bitwise workloads. The runner skips cases marked for Lua 5.5 on LuaJIT. A failed portable case is an error, never an automatic compatibility skip.

## Everyday workflows

From the QLua repository root with the regular executable built at `./lua`, run the following commands. From a standalone copy substitute `./run.sh` and your own binary paths.

```bash
bench/run.sh check --qlua ./lua --engines qlua,tier1,off,stock,luajit
bench/run.sh time --qlua ./lua --rounds 8 --ms 20 --output run.tsv
lua5.5 bench/report.lua run.tsv > run.html
```

For concurrent runs always supply a unique `--output`. Timing defaults to `last.tsv` inside the suite. The generator always needs a completed run containing `qlua`. It rejects missing samples, duplicates, unexpected skips or failed cases. The default comparison uses `qlua,stock,luajit`. Use `--match` with a Lua pattern on the full ID, repeating it for a union. Escape literal hyphens with `%-`.

| Mode | What happens |
|:--|:--|
| `list` | Discover IDs, splits, compatibility and paths without loading workloads. |
| `check` | Make two checked calls per process by default. Use `--repeat N` for state leaks. Selected cases verify full result payloads on the final call. |
| `time` | Rotate engine order, record first-call time, calibrate and measure consecutive checked batches in each fresh process. |
| `train` | Only run the training partition. By default call each case eight times with JIT on and once with JIT off. |
| `diagnose` | Replay the first round of a completed timing run in separate QLua processes and collect compiler statistics. |
| `probe` | Print stock reference entries for review. The stored answers are never overwritten. |

### Investigate a performance change

The following short experiment times 1,601 calls in each process. These sorting cases also make one untimed call to check the full result. Every engine gets one first invocation and 16 equal blocks of 100 calls. Inspect the replay for compilation activity across the run. Adjust the call count to explore a different horizon.

```bash
bench/run.sh time --qlua ./lua --engines qlua,tier1,luajit \
  --match '/bubble$' --match '/selection$' --calls 100 --batches 16 \
  --rounds 5 --output fixed.tsv
bench/run.sh diagnose --qlua ./lua --replay fixed.tsv --output trace.tsv
lua5.5 bench/report.lua fixed.tsv --diagnostics trace.tsv > fixed.html
```

Use the threshold sweep to test whether changing compilation policy moves a timing transition. Check the Tier 1 control and compiler diagnostics before attributing a change to a particular optimization.

From the suite directory, repeat the complete 12-case threshold experiment without running the full suite. The control uses QLua defaults, Tier 1 and LuaJIT. Each `--sweep` adds one QLua-only run with identical call counts, rounds, CPU assignments, driver and executable. Switching **Compare** to **Engines** shows the controls.

```bash
QLUA=/path/to/qlua ./tools/study.sh .build/study
lua5.5 report.lua .build/study/thresholds.tsv --thresholds .build/study/thresholds.tsv \
  --sweep .build/study/threshold-512.tsv --sweep .build/study/threshold-1400.tsv \
  > .build/study/REPORT.html
```

### Exercise different input distributions

Eleven sorting and selection workloads support `--input sorted`, `reverse`, `runs` and `shuffle`. The same multiset preserves the frozen answers. The worker prepares the permutation outside the clock and copies it on each call. `runs` introduces sparse random swaps in sorted data. `--data` sets a reproducible generator seed between 1 and 2147483646. `--seed` separately controls case order. Other tasks keep their own fixed fixtures.

```bash
for profile in sorted reverse runs shuffle; do
  bench/run.sh check --qlua ./lua --input "$profile" --data 71411
done
```

### Keep training and evaluation separate

| Split | Cases | Recommended use |
|:--|--:|:--|
| `train` | 532 | PGO and frequent optimization feedback |
| `holdout` | 106 | Development checks for transfer to other workloads |
| `evaluation` | 118 | Release comparisons on reserved families |

The assignments are fixed in the sources. `train` refuses both reserved sets. The public evaluation set includes entire areas such as language grammars, game libraries, application workflows and NAS-inspired kernels. Some algorithms and libraries recur across partitions. These public results cannot guarantee independence from earlier tuning. For a release decision, keep a separate collection of unseen application families, datasets and machines. Freeze that collection before examining a candidate.

Use `./run.sh train --qlua /path/to/instrumented/lua` on a standalone copy. Set `--jobs 1` if the profiling runtime cannot merge concurrent writes. Compare an interpreter-only profile with `--engines off`, a short profile with `--repeat 1` or a hot profile with `--engines qlua --repeat 64`. Rebuild from a fresh set of counters for each experiment.

### Compare two builds

Use the same copy of the suite and the same timing options to measure both executables. Keep CPU assignments fixed. From the suite directory, generate Markdown for the full run or a focused subset.

```bash
lua5.5 tools/compare.lua old.tsv new.tsv > changes.md
lua5.5 tools/compare.lua old.tsv new.tsv --engine qlua --match '^runtime/' --metric first
lua5.5 tools/compare.lua old.tsv new.tsv --split holdout --budget 5 --gate > gate.md
```

Positive percentages mean more CPU time. Each case compares the new median with the baseline median across fresh processes. `--metric warm` uses the median of the last three batches in each process. `early` uses the first measured batch and `first` uses the first checked invocation. The category and overall figures are geometric means on the matched cases. `--limit 0` lists all changed medians.

Conservative 95% bounds use binomial order statistics for the two medians. They assume independent process samples from a stable distribution within each run. Uncertainty from other sessions, machine changes or benchmark selection is outside these bounds. Use at least **7 rounds per build** for individual bounds. With fewer rounds the tool reports changes descriptively.

`--gate` protects all selected cases simultaneously by splitting the 5% error budget over both tails of both medians for every case. For **N** matched cases this needs at least `ceil(log2(80 * N))` rounds per build. **17 rounds** covers up to 1,000 cases. Exit 1 means a lower bound exceeds the allowed increase (default 5%). Exit 2 means incompatible inputs, invalid measurements or insufficient rounds for a gate. Exit 0 means a report was generated or no regression passed the gate's evidence threshold. Passing a conservative gate can still miss small slowdowns. Recheck concerning medians separately with longer runs.

The comparison refuses changes to the workload fingerprint, protocol, batch schedule, input data or relevant JIT thresholds. Host, worker, CPU assignment, driver, engine list and case coverage differences trigger warnings and block gate mode. Run `./tools/test-compare.sh` to check the comparison logic.

## Data of a run

Measurements and HTML stay local: `experiment.sh` writes to a new folder in `.build/experiments/` for every run. The only recorded data in the repository are `diversity/index.tsv`, the opcode transitions of stock Lua that `hot` searches, and `probe/calls.tsv`, the calls per batch of `count`. Running the suite never rewrites them.

## Reproduce the complete report

The full **research** campaign is a release study. For a routine whole-suite sweep use [experiment.sh full](README.md). The sweep runs all primary workloads with fewer repetitions and skips the separate research tracks.

To regenerate the research HTML from a complete results directory, run `./tools/render.sh results REPORT.html` here.

To measure a new research edition, set absolute executable paths and CPU IDs for the host. The full data collection requires both regular QLua and a trained binary. Set `LUA_ARCHIVE` to a local, unmodified Lua 5.5.1 source archive for an offline counter build. Otherwise the counter builder downloads and checks the archive. Only this optional build needs a C toolchain.

From the repository root, `make pgo` builds the GCC PGO executable, trained with the training split and tests of `testes-jit`, and `make stats` one that prints what compiling costs (`LUAJ_STATS`). It is used only for diagnostics.

```bash
make -j12 pgo
make -j12 stats
export QLUA="$PWD/lua" PGO="$PWD/pgo/lua" STATS="$PWD/stats/lua"
export CPUS=0,2,4,6,8,10,12,14
export CPU=16 REPLICATION_CPU=0
bench/tools/research.sh "$PWD/bench/.build/campaign-01"
```

The output directory must be new. `CPUS` sets pinned workers, `CPU` selects the session core and `REPLICATION_CPU` selects the repeat. Both single-core settings default to the first CPU in the list. Use `lua5.5 tools/host.lua 0,2,4,6 --strict` from this directory to check physical core sharing and governors before a run. The check never changes machine settings. The launcher records machine details, fingerprints and the run plan. It draws a fresh session seed after hashing the builds. Set `SEED` and `REPLICATION_SEED` to replay specific session streams. Keep every seed and outcome when evaluating a candidate.

The launcher runs the experiments sequentially. See the [experiment index](README.md#reference) for individual protocols.

### Run only the primary comparison

Use `bench/tools/measure.sh` from the repository root for the original primary comparison, diagnostics, hardware measurements and fixed-call controls. This produces a smaller report without the four research experiments.

Select CPU IDs appropriate to the machine or omit `CPUS` for serial timing. Each listed CPU gets a worker. Prefer one physical core per worker, a quiet host and stable power settings. A case stays on the same CPU across its engines and rounds. The unpinned default is one timing worker and six workers in other modes.

The script writes into `.build/measurements/` in this directory. Pass a new absolute output directory to keep previous runs. In a standalone copy give absolute paths in `QLUA`, `STOCK`, `LUAJIT` as needed. Omitting `PGO` skips the trained build. Omitting `STATS` keeps the release counters and leaves compiler time unavailable. Set `NOTES` to a plain-text file of actual build details. The published edition includes its own build notes in `results/build.txt`.

For regression decisions, collect fresh baseline and candidate measurements with the same driver.

Rebuild just the primary report from this directory without running any workloads.

```bash
lua5.5 report.lua results/baseline.tsv --metrics results/metrics.tsv --diagnostics results/diagnostics.tsv \
  --thresholds results/thresholds.tsv --sweep results/threshold-512.tsv \
  --sweep results/threshold-1400.tsv > primary.html
```

### Measurement details

- Throughput uses process CPU time from `os.clock()`. The first call excludes startup, source loading and top-level setup. It includes lazy imports, checks and compilation triggered by the call. The default calibration doubles repetitions until a batch takes at least half the target CPU time, then estimates the repetition count. `--calls` skips calibration. All batches in a process use the same count.
- Each row records one fresh process. `first_us` is the first invocation, `warmup_calls` counts calibration invocations, `iterations` is the calls per batch and `batches_us` lists total CPU microseconds for each batch. The early value divides the first batch time by iterations. The late value divides the median of the last three batches by iterations. Each engine's case time is the median over processes. Batch positions in a chart are medians across processes. A small shift does not establish steady state. See [Virtual Machine Warmup Blows Hot and Cold](https://arxiv.org/abs/1602.00602).
- Speedup divides the comparison engine’s median by QLua’s median. PGO gain divides regular QLua time by PGO time. Group scores use geometric means on positive matched ratios. Each case has equal weight unless the row says otherwise. Wins count strict median leads, even inside the neutral 2% band. Relative MAD measures dispersion across processes. Use independent [paired comparisons](paired/README.md) for regression decisions.
- The workload fingerprint covers case sources, local dependencies, discovery, worker and frozen answers. Timing headers include executable and driver hashes. Diagnostics bind to the timing file's digest. They replay the first QLua round, including the first call and calibration. The verbose release run contributes Tier 2 counters, emitted bytes, logged reasons and RSS. The separate stats executable measures process CPU time spent compiling each tier and records cumulative output. Rebuild the stats executable if it lacks the process CPU clock marker. Versions beyond the first count as recompilations. Neither build's diagnostic time enters throughput scores.
- Record the CPU, build flags and allocators for each run. Differences in these settings can affect engine comparisons.

## Adding a workload

1. Choose a category and area under `cases/`. Keep imported modules in that area's `_lib/`, with one copy per dependency where practical. Files at `cases/<category>/<area>/*.lua` are discovered automatically. Every file has one split, and a line `-- train: NAME...` moves single cases of it to `train` once they have guided a change. The optional `55` flag skips LuaJIT.
2. Start with a module such as the one below. Each unindented `function M.name()` defines a case. The stable ID is `category/area/name`. Use lowercase letters, digits and underscores for names. Return a deterministic nonempty string or number. Keep mutable input local to each invocation, check meaningful invariants, normalize floating-point answers explicitly and avoid dependencies on hash traversal order.

```lua
-- holdout
local M = {}

function M.sum_squares()
  local n, total = 2048, 0
  for i = 1, n do total = total + i * i end
  assert(total == n * (n + 1) * (2 * n + 1) / 6)
  return total
end

return M
```

3. Run `./run.sh probe --match '/sum_squares$'`. Check the result independently and add the reviewed entry to [expected.lua](expected.lua). A stock result alone can preserve a shared bug. Missing, stale and duplicate case IDs fail validation.
4. Run `./run.sh check --match '/sum_squares$'` with the target engine paths. Run `lua5.5 tools/index.lua` to regenerate the index and `./tools/test.sh` to check the harness. `count` calls a new case once per batch; if a call takes less than 5 million instructions, add a line to `probe/calls.tsv`. `diversity/build.sh` and `collect.sh` renew the opcode index. Add upstream links, revision and modifications to the hand-written part of [CATALOG.md](CATALOG.md) and place any license copy in `licenses/<project>.LICENSE.md`.

For a Lua 5.5 module use `-- train 55` or `-- holdout 55`. Existing single-file programs use headers such as `-- train program 24` for a captured-output program with `arg[1]`, `-- train loop`, `-- train awfy 1` or `-- holdout sunspider`. The filename supplies the case name. Prefer one implementation per algorithm and mark compatibility in the header. Keep a separate variant only when it exercises a distinct workload or language behavior.

Use `-- evaluation` for an entire new family reserved for release comparisons. Mark optional bit-operator syntax with `bits` instead of `55` only for workloads with matching integer semantics on supporting LuaJIT builds. A module can return a second payload and set `M.verify = { case_name = function(payload) ... end }`. The worker checks it on the final correctness invocation and on one extra call after timing. Compare an independent result or all fields of a round trip. See the [sorting drivers](cases/algorithms/sorting/ordering.lua) and [JSON cases](cases/libraries/serialization/suite.lua).
