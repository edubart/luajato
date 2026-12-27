# CPU time, memory and hardware counters

Collect a run as below, then open **Hardware** in its report. Choose an engine and filter by workload or area. Use **Divide by** to compare with another engine. For example, divide LuaJato by LuaJIT and sort by cycles to see the largest relative costs. Click a column to sort, then open a workload to compare all engines alongside its throughput timeline and compiler replay.

## Collect a run

Run from `bench` with LuaJato, Lua 5.5 and LuaJIT on your path. Set `LUAJATO`, `STOCK` or `LUAJIT` to absolute paths for other builds. Pick an allowed CPU for your host.

```bash
cpu=0
./run.sh time --cpus "$cpu" --match '^algorithms/sorting/' \
  --engines luajato,stock,luajit --rounds 6 --output before.tsv
./run.sh metrics --baseline before.tsv --cpus "$cpu" --rounds 6 \
  --backend auto --output before-metrics.tsv
lua5.5 report.lua before.tsv --metrics before-metrics.tsv > before.html
```

Use `./run.sh metrics --help` for selection and scheduling options. Direct runs default to three rounds on the first allowed CPU. Both campaign launchers collect six rounds by default. Set `METRICS=auto|perf|hyperfine|cpu` and `METRIC_ROUNDS` to override them. Existing outputs are protected. Use a new filename per run.

### How automatic selection works

The controller probes the requested CPUs before starting. A campaign uses one backend everywhere so the scope stays consistent. A failing workload or bad answer aborts collection. A failed benchmark is never retried with a different backend.

| Priority | Backend | Coverage |
|---|---|---|
| 1 | [Linux perf stat](https://man7.org/linux/man-pages/man1/perf-stat.1.html) | In-process measurement window. User-mode cycles, instructions, cache references, cache misses and branch misses. The probe requires FIFO control and at least one usable event per CPU. Partial support produces a warning. Explicit `--backend perf` requires all five events. |
| 2 | [Hyperfine 2](https://github.com/sharkdp/hyperfine/releases/tag/v2.0.0) | One direct execution with `-N --runs 1 --metrics all` for each sample. Captures whole-process CPU time, peak resident memory and available hardware counters. Version 2.0 does not report counter running percentages. |
| 3 | `cpu` | Built-in process CPU timer and Linux resident high-water mark. No external profiler required. |

Hyperfine can run without the `perf` executable. Both profilers may still lack access to hardware events on a VM, a restricted host or a particular core type. Hyperfine can remain useful for process CPU and memory in that situation. The collector treats zero cycles or zero instructions for a completed Hyperfine process as an invalid counter set. It preserves real zero misses when the counters work. Unavailable fields are `-`. The suite never changes system permissions. Force `--backend hyperfine` to test its measurements or `--backend cpu` to disable external profiling.

## Read the numbers

- Every backend keeps the same primary clock. The worker uses [Lua os.clock](https://www.lua.org/manual/5.5/manual.html#pdf-os.clock) for process CPU time, including user and system CPU. The timer covers the checked batch. Wall time never enters a score. Timeouts still bound stalled processes.
- Each row is a fresh pinned process. Engine order rotates. For each workload the controller takes the first LuaJato timing round's call count. In adaptive runs it caps this at the rounded-up number of calls estimated to cost 60 ms on stock Lua when available. Override with `--calls N`. Each engine performs one initial call, N warmup calls and N measured calls. Every invocation checks the oracle. Optional deep verification happens afterward. Differences from late-batch throughput can reflect tier transitions or GC at a different invocation count.
- The raw `cpu_us` column is the **batch total**. The report and comparison tool divide it by `calls`. Peak RSS in `peak_kib` is Linux `VmHWM` sampled just after the batch and before deep verification. It includes startup, libraries, JIT state and warmup. This is a process high-water mark. It cannot isolate the Lua heap or allocation volume.
- With `perf`, counters start disabled. The worker enables and disables them around the measured batch using acknowledged commands. Counts include a small amount of boundary code. Review batches under 1 ms and repeat them with more calls. Counts in the TSV are batch totals. Reported counts are per call. `running_pct` is the minimum event running percentage. The report drops counter values below 95% while retaining raw rows, CPU time and RSS. An inactive hybrid PMU contributes no counts.
- With Hyperfine, event totals cover **one entire process**, including launch, loading, warmup, measurement and verification. They stay per process. The extra `process_cpu_us` and `process_peak_kib` fields cover the same lifetime. Hyperfine's wall clock is discarded. Avoid comparing these totals against perf's loop measurements.
- IPC divides instructions by cycles. MPKI divides misses by retired instructions and multiplies by 1,000. Cache miss percentage divides cache misses by cache references. Both backends report branch misses as counts and MPKI. Generic cache events have processor-specific meanings. Rates use counts from the same sample. A value appears only when every round supplies it. The explorer takes medians across processes. Summary ratios use geometric means across positive matched medians and show the pair count.

## Track a candidate build

Repeat the timing command with the candidate LuaJato and `--output after.tsv`. Keep the cases, options, CPU placement, engine order and host unchanged. Reuse the old call schedule even if the new build calibrates differently.

```bash
./run.sh metrics --baseline after.tsv --schedule before-metrics.tsv \
  --cpus "$cpu" --rounds 6 --output after-metrics.tsv
lua5.5 metrics/compare.lua before-metrics.tsv after-metrics.tsv luajato
lua5.5 metrics/compare.lua before-metrics.tsv after-metrics.tsv luajato --tsv > delta.tsv
```

The comparison checks the workload and driver digests, input and threshold settings, host description, engine list, backend version, CPU placement, rounds, call counts and PMU. Positive change means a larger value. Look at instructions, cycles and IPC together. If instruction count falls and cycles rise, inspect miss rates, generated code and tier transitions before attributing a cause. Use the [paired experiment](../paired/README.md) for regression decisions. Separate whole campaigns can differ in host load and clock frequency.

Run `./metrics/test.sh` for offline fixtures and the CPU fallback. Run `./metrics/test.sh --real` with Hyperfine 2 installed to test automatic selection with the perf command disabled, direct collection, rendering and cross-run comparison.
