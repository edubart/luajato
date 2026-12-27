# Evaluating a JIT change

[Run an experiment](README.md) · [Measurement protocol](GUIDE.md#measurement-details) · [Workloads](CATALOG.md)

Keep performance numbers, rankings and optimization priorities with the run that produced them. A new build can change which paths compile, when they compile and which workloads benefit. Use a fresh comparison to evaluate the change.

## Plan the comparison

1. Define the expected effect, target workloads, controls, primary metric and acceptable regression budget before measuring. Include a workload that should be unaffected.
2. Save the baseline executable. Keep build flags, workload sources, answers, input seeds and CPU placement fixed across builds. Record intentional differences.
3. Use training cases for iteration and PGO. Check transfer on the development holdout. Reserve evaluation for release comparisons. Once an evaluation case drives a code change, use independent applications or inputs for further validation.
4. Screen with `count`, `quick` or `full`. Confirm a finding with a separate [paired comparison](paired/README.md) using fresh processes. Run the baseline against itself under the same conditions to check noise.

## Interpret the evidence

| Question | What to inspect |
|---|---|
| Did the candidate reduce CPU time? | Compare the per-case intervals with the chosen budget. Check both execution orders. The geometric mean describes the selection and can hide individual regressions. |
| Does the effect depend on warmup? | Compare first calls, late batches and [cumulative CPU time](longitudinal/README.md) at equal invocation counts on the same cases. A late lead may take many calls to offset compilation costs. |
| Which compiler behavior changed? | Replay the same schedule with [diagnostics](GUIDE.md#investigate-a-performance-change). Check compilation, entries, deoptimizations and emitted code. Vary one decision at a time where possible. A timing transition alone cannot identify its cause. |
| Does the change transfer? | Break out results by split and workload family. Use [stock opcode profiles](diversity/README.md) to find related controls. Similar dispatch patterns can hide differences in types, data layout and native calls. |
| Does earlier traffic affect later requests? | Use [paired sessions](sessions/README.md) to compare identical requests after different histories. Check the steady control and repeat with fresh seeds. |
| What does the change cost? | Compare [cycles, instructions, misses and peak RSS](metrics/README.md) using the same backend and call schedule. Repeat short batches with more work. Counters suggest hypotheses to test. |

Repeated batches or windows in one process share VM state. Use independent process pairs for inference. Report unresolved cases and retain failed runs. Repeat critical comparisons on other hosts and real applications before generalizing.

## Splits

| Split | Cases | Who sees it |
|---|--:|---|
| `train` | 532 | Everybody. Tune on these. |
| `holdout` | 106 | Everybody, after a change is finished. 41 of its 52 source files are programs that earlier rounds of work on the JIT had known, so good results there prove little about unknown code. |
| `evaluation` | 118 | Whoever judges the work, not whoever does it. Only 1 of its 29 files was known before December 2026. `full` prints its mean without names. |

A case that has guided a change moves to `train` (20 did in December 2026, one of them from `evaluation`), so means over a split compare only between runs with the same cases. The split is by honor, since all sources lie here. A final judgement also needs programs that are not in the repository.

## What this suite can show, and what not

Compared with the practice of other virtual machines' suites, December 2026:

| Practice | Here |
|---|---|
| Startup, slow iterations and average count separately ([JetStream 3](https://browserbench.org/JetStream3.0/in-depth.html), 77 workloads) | First call, early and late batches are recorded for each case. The headline numbers use late batches; `count` adds the total with compiling. Slow single iterations have no score. |
| Fresh processes as the unit of statistics, no assumed steady state ([warmup research](https://arxiv.org/abs/1602.00602)) | Yes: random order in pairs, intervals corrected for the number of cases, budgets of calls to follow warmup. |
| Diversity measured, not assumed ([DaCapo Chopin](https://openresearch-repository.anu.edu.au/entities/publication/83b93fbe-3803-4fae-944e-4536a1249a26), 22 workloads in 47 dimensions) | By opcode pairs of stock Lua only (`hot`, `diversity/`). Types, memory behavior and C calls are not characterized. |
| Real programs | 36 published libraries and small applications around them. The inputs are small: half of the cases take stock Lua under 1.9 ms per call. |
| Large heaps, long runs, latency | Hardly: four sessions with changing requests (`sessions/`). Memory is measured (`run.sh metrics`) but in no score. |

So the breadth of cases and the statistics are up to what is usual elsewhere, and single repeated decisions are better controlled than in most suites. It is weak where programs are large: megabytes of live objects, thousands of lines of hot code, minutes of running. Judge changes to the allocator, the collector or the limits of the code cache with such programs besides.

## Design references

- [Are We Fast Yet?](https://github.com/smarr/are-we-fast-yet) informs the use of shared workloads across language implementations. The Lua adaptations have their own scores.
- [JetStream](https://browserbench.org/JetStream3.0/in-depth.html) and [VM warmup research](https://arxiv.org/abs/1602.00602) motivate measuring several execution horizons without assuming a steady state.
- [DaCapo](https://www.dacapobench.org/) motivates combining application workloads with workload characterization.
- [pyperf](https://pyperf.readthedocs.io/en/latest/system.html) describes CPU affinity, topology and sources of measurement noise. Pinning still leaves shared caches, memory bandwidth and power limits.
