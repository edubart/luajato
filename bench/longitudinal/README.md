# Equal-work call budgets

The [frozen panel](panel.tsv) uses one case from each of 82 areas. The selection read only the stock Lua late times of one run of the main suite. The Lua 5.5 controller seeds its random generator with 20261226. For each area containing any cases at or below 800 µs, the case with the smallest independent random draw among those eligible is selected for the long panel. In the remaining areas the cheapest stock case goes in the short panel. The cutoff controls campaign cost. Both selections favor smaller workloads and have no claim to representing production frequencies.

| Panel | Cases | Calls per block | Total calls including first |
|:--|--:|--:|--:|
| Short | 36 | 4 | 385 |
| Long | 46 | 32 | 3,073 |

Every compatible engine gets six fresh processes and 96 consecutive blocks without calibration. For each checkpoint, sum all CPU microseconds in that process through the checkpoint, including the first call. Take medians across processes before computing ratios. A cumulative lead at the final checkpoint does not imply a lead in the last individual block. No stability beyond the measured horizon is assumed.

From the suite directory, collect new data.

```bash
QLUA=/path/to/qlua CPUS=0,2 ./longitudinal/run.sh .build/longitudinal
```

Keep the same list for both builds. Choose IDs for any new areas once using a separate stock reference, record the rationale, and version a new panel explicitly. A research report rejects incomplete coverage. The old panels remain reproducible from their original measurements. The separate [threshold study](../tools/study.sh) varies compilation settings at fixed call counts.
