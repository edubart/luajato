# Paired regression experiments

Use this track when both LuaJato executables are available. The design tests one candidate against a baseline on the same machine. Each observation compares two fresh processes running **the same checked work**, back to back on one CPU. Randomizing their order helps expose systematic first-run effects. The analysis keeps pairs intact and controls the error budget across all selected workloads.

## Run an experiment

From the suite directory, choose CPU IDs allowed by the current host. Prefer a quiet physical core. A comma-separated list runs separate workloads in parallel with one slot per CPU. Use the same CPU topology, power settings and background load for the control and the comparison. The controller requires Lua 5.5, Bash, Linux, `taskset` and the same command line tools as the main suite.

Start with a small correctness and noise check. Supply the **same executable** twice to measure the machine’s A/A behavior. Executable paths and output paths are relative to the invoking directory. Every output file must be new.

```bash
paired/run.sh --a ../lua --b ../lua --cpu 2 --pairs 21 --ms 5 \
  --match '/dkjson_encode$' --match '/bubble$' --output control.tsv
lua5.5 paired/analyze.lua control.tsv
```

Before a release comparison, freeze the two builds, selection, sample count, seed, machine configuration and acceptable time change. Repeat A/A on that selection. Replace the paths and CPUs for your host.

```bash
opts=(--cpu 8,10,12,14 --pairs 21 --batches 5 --ms 3 --seed 42 --split evaluation)
paired/run.sh --a ../lua --b ../lua "${opts[@]}" --output control-eval.tsv
paired/run.sh --a ../lua --b /path/to/candidate/lua "${opts[@]}" --output candidate.tsv

lua5.5 paired/analyze.lua control-eval.tsv > control.md
lua5.5 paired/analyze.lua candidate.tsv --format tsv > estimates.tsv
lua5.5 paired/analyze.lua candidate.tsv --budget 5 --gate > comparison.md
```

Use `--split holdout` for development and reserve `evaluation` for release comparisons. Omit `--split` to measure the entire suite. Repeating `--match` takes the union of Lua patterns. Run `paired/run.sh --help` for all options.

## Why pair the processes?

Both processes of a pair get the same hash seed and a clock corrected for the CPU's frequency ([shim.c](../probe/shim.c)). Address randomization is off. Another pair has another seed.

A machine can drift between two complete runs. Adjacent A and B samples can share short-term thermal and scheduling conditions. Here the driver shuffles the cases, fixes their CPU assignments and randomizes AB versus BA independently for every case and pair. It reshuffles the schedule on each pass, keeping each case on its original CPU. The seed fixes the whole design before any pilot is timed. Parallel slots can finish their passes at different times. For the least contention, use one CPU.

With `--ms`, a separate baseline process per case runs the worker’s adaptive calibration. Its chosen call count is then frozen for **every** measured batch in **both** builds. Those pilot times never enter the comparison. With `--calls N`, each batch uses exactly N calls and skips the pilot. Both modes use the suite’s fixed inputs. Each timed process starts with one recorded invocation, then runs all measured batches without any additional calibration. A workload with deep verification makes its final validation call outside the clock.

For a JIT, equal work matters. Two builds can cross a compilation threshold in different batches simply because independent calibration chose different call counts. The paired track fixes this source of variation within a comparison. It still measures only one call horizon per case. Pilots from separate artifacts can choose different horizons. A `--calls` experiment can test a particular budget. Use the [fixed-call study](../tools/study.sh) to locate timing transitions before choosing a follow-up horizon.

## Estimator and uncertainty

1. For each process take the median CPU duration of its last three batches. Earlier batches and the first invocation stay in the raw data. A late sample can still reflect warmup, garbage collection or recompilation.
2. For pair *i*, divide A’s duration by B’s. The shared call count cancels. A value above 1 means the candidate B was faster. The case estimate is the median of those pair ratios. The AB and BA columns repeat this calculation separately by process order. A dash means the order was never sampled.
3. For each case sort its *n* pair ratios. If *m* cases were measured, use the largest positive rank *k* satisfying `P(Binomial(n, 1/2) < k) ≤ 0.05 / (2m)`. The endpoints are observations *k* and *n + 1 − k*, numbered from 1. The driver supports 1 to 1,000 pairs and the suite cap of 1,000 cases.
4. For a population median, each independent observation has probability at least one half of falling on or below it. Thus the chance of fewer than *k* observations on that side is bounded by the binomial tail above. The same argument applies to the other side, even with ties. A union bound over both tails and every case gives **at least 95% simultaneous coverage**, assuming independent pairs within each case and a stable population median. Cases may be correlated. Repeated batches inside one process never count as additional samples.

The minimum number of pairs for finite bounds is `ceil(log2(40m))`. For 119 cases this is 13 pairs. At 21 pairs, the interval spans ranks 3 through 19. With 1,000 cases the minimum is 16 pairs. More pairs help distinguish small effects. None of these bounds cover selection bias, future host changes or repeatedly inspecting results until a test passes.

The geometric mean across case estimates describes the chosen workloads. It carries no significance test. Treat the AB/BA columns as diagnostics too. If they disagree materially, rerun with less contention and a new prespecified seed.

## Decisions

The budget is a percentage of **baseline CPU time**. With the default 5% budget, acceptable speedups range from `1/1.05` to `1/0.95`. Decisions use unrounded ratios.

| Status | Interpretation |
|:--|:--|
| `regression` | The full interval falls below the acceptable speedup range. |
| `improvement` | The full interval rises above it. |
| `within` | The full interval fits inside it, including the boundaries. |
| `uncertain` | The interval crosses a boundary or there are too few pairs. |

Without `--gate`, successful analysis exits 0. With `--gate`, exit 1 indicates at least one supported regression and exit 2 includes insufficient pairs. Invalid arguments and malformed data exit 2. Exit 0 can still include uncertain cases. A stricter policy can require `within` or `improvement` for critical workloads. Use a fresh independent run to investigate a suspected regression. Avoid post-hoc changes to the tested family.

## Raw data and checks

Each artifact records SHA-256 digests of both executables, the workload tree including the main worker and expected answers, and the paired runner. Digests are checked again before the completion marker. The host, CPU list, UTC start, seed and schedule are included. A pilot line records ID, selected call count, first-call microseconds, calibration count and three pilot batch durations. Each data row records one pair. The two comma-separated batch series are total CPU microseconds per batch, always labeled A and B regardless of order. The `order` field gives their launch sequence.

The worker uses the same isolated environment, frozen answers and per-call checks as the main harness. A child error or timeout aborts the experiment. The analyzer rejects missing completion markers, inconsistent pair counts, duplicate rounds, invalid schedules and malformed batch data. Run `paired/test.sh` for deterministic fixtures covering rank selection, ratio direction, exact budget boundaries, malformed samples, and regression-gate exit codes.
