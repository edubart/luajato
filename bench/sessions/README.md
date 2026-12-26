# Paired application sessions

These four supplemental workloads ask how much a VM’s recent history affects the cost of later requests. They use the same local libraries as the main suite. They run separately, never contribute to the main score, and never enter the PGO driver. Each seed generates an application-specific request stream.

| Scenario | Steady | Surge | Mixed | Independent check |
|---|---|---|---|---|
| Checkout | Decode small carts with [dkjson](../cases/libraries/serialization/_lib/dkjson.lua), accumulate per-customer spend, encode a receipt | Up to 16 items, working set grows from 32 to 512 customers | Array and object items, coupons | A second ledger derives net charges from the original fixture using a different rounding identity and formats receipts directly |
| Simulation | Update 96 actors using [middleclass](../cases/libraries/game/_lib/middleclass.lua) and [lume](../cases/libraries/game/_lib/lume.lua) | 192 actors | 320 actors, two new dispatch targets | Reverse traversal over parallel numeric arrays, alternate tie handling and clamping, compare leader, position and fleet totals |
| Storefront | Compile and cache [etlua](../cases/libraries/documents/_lib/etlua.lua) templates for six pages in 16 slots | Larger listings with up to 60 products | 96 possible templates force cache replacement | Compare the complete escaped HTML document with independently formatted markup |
| Inventory | Apply XML stock movements with [SLAXML](../cases/libraries/documents/_lib/slaxml.lua) callbacks | More movements and a larger catalog | Nested elements and negative stock adjustments | Consolidate the original deltas per SKU without parsing XML and compare the receipt in order |

## Design

The changing arm runs steady, surge, mixed, then the **exact original steady inputs**. The matched control runs the same steady stream four times. Each arm gets a fresh process. The controller runs the two processes consecutively, alternates which arm runs first and rotates engine order. Each worker generates the same three fixtures even in the control. The initial fixture construction and one full garbage collection precede measurement. Application state, caches, ordinary GC and compiled code survive all four phases in each process.

Each window records the process CPU time of 32 requests using `os.clock()`. There are 32 windows per phase by default. Retaining responses is part of the workload. A separate implementation checks every full response after the four phases. The controller also requires each engine’s phase checksum to agree with stock Lua and both initial streams to agree. The checksum summarizes those results for cross-engine checks. It cannot replace validation of the actual responses.

The primary unit of replication is the matched pair of processes per seed. Windows within a process can share pauses and compilation events. Tail values summarize window averages and smooth individual outliers. For each seed, divide return-phase mean time by initial mean time in each arm. Divide the changing arm’s ratio by the control’s ratio and take the median across seeds. A value above 1× indicates more relative cost after the workload changed. A higher value can reflect application state, template eviction, retained memory, GC or JIT behavior. Inspect the raw per-seed timelines and compare engines before choosing what to investigate.

## Reproduction

From the suite root, substitute absolute executable paths and a CPU allowed on the machine. The default output directory is `.build/sessions`. An explicit output path is relative to the caller. A successful run replaces `sessions.tsv` and `control.tsv` in that directory.

```bash
QLUA=/path/to/qlua PGO=/path/to/qlua-pgo CPU=16 ./sessions/run.sh .build/sessions
lua5.5 sessions/test.lua
```

The second command validates the pair in `.build/sessions`, or in the folder given, and runs corruption tests. The runner validates new measurements before publishing. Both use [results.lua](results.lua). To load a different pair for analysis, call it with paths to the two files.

```lua
local pair = dofile("sessions/results.lua")
local exp, control = pair(".build/sessions/sessions.tsv", ".build/sessions/control.tsv")
local windows = exp.rows.checkout.qlua[1]["return"]
print("First window mean in CPU microseconds per request", windows[1])
```

Omit `PGO` for three engines. `STOCK` and `LUAJIT` override the optional local stock build or installed executables. Omitting `CPU` runs unpinned. The session runner uses Linux, Bash, a Lua 5.5 controller, coreutils, awk and optionally taskset. It records the source fingerprint, executable digests, CPU, seeds and protocol in each pair.

For new data, set `SEED` from 1 through 2147483646 before evaluating a candidate. The default is 812821. A deterministic generator advances by 2²⁰ draws between rounds so adjacent rounds do not replay overlapping stretches of its sequence. `ROUNDS` defaults to 5 and `WINDOWS` accepts 8 through 128. The following longer run measures 4,096 requests per phase per process across nine seeds.

```bash
SEED=94133 ROUNDS=9 WINDOWS=128 CPU=16 QLUA=/path/to/qlua ./sessions/run.sh .build/long-sessions
```

The scenarios model in-memory application logic with synthetic users and inputs. They exclude networking, filesystem work and external traffic. New seeds vary data within the same generators. Keep separate real applications and traces unseen for a stronger release check.

## Separate working set growth from method dispatch

After running the paired sessions, replay the simulation on the same CPU, binary, fixture seeds and phase lengths. From the suite root, point the command to the directory containing the pair.

```bash
QLUA=/path/to/qlua lua5.5 sessions/dispatch.lua .build/sessions
lua5.5 sessions/dispatch-test.lua
```

The replay compares regular QLua, Tier 1 and the interpreter in separate fresh processes. It measures one uninterrupted interval per phase. All changing arms produce exactly the same fleet totals, leader identity and leader position. Every response is checked against the independent model after timing. The loader checks each phase checksum against the earlier session or its control. The varying arms use 96, 192, 320 and 96 actors in successive phases. Only the 320-actor phase reaches the additional classes.

| Arm | Receiver classes | Distinct drive methods | Adjustment for actors beyond 192 |
|---|---:|---:|---|
| Steady | 1 | 1 | Repeat the initial 96 actors for all phases |
| Wide | 1 | 1 | Caller |
| Shared | 3 | 1 | Caller, subclasses inherit the same method |
| Typed | 3 | 3 | Caller, all three methods have identical bodies |
| Native | 3 | 3 | Original subclass methods transform the argument and delegate to the base class |

The first four arms use the same caller. Native uses the original simulation code with a separate steady-only control called `nativebase` in the TSV. Each adjusted return ratio compares the time for phase four divided by phase one against the corresponding steady-only ratio for that seed and engine. Steady is 1× by construction. Compare Wide with Shared to test changing receiver types. Compare Shared with Typed to test multiple method identities at the same site. All were exposed to identical request counts and inputs during the final phase. The contrast identifies where to inspect dispatch specialization and recovery. It does not identify the exact compiler guard or code path responsible.
