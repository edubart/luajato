# Optimizing LuaJato with these benchmarks

Run from the repository's root. The scripts need a JIT build made with GCC 16.2 or later.

```bash
x=bench/experiment.sh
D=$("$x" prepare . --cache)                 # private copy of the sources with a built baseline; prints its folder
# edit only in "$D"
"$x" count --build "$D" stdlib/strings/reverse runtime/iteration   # 1. the target, seconds
"$x" count --build "$D"                                            # 2. one case per area
"$x" check --build "$D"                                            # 3. answers of all training cases
"$x" compare --build "$D" stdlib/strings/reverse runtime/iteration # 4. time, with intervals
"$x" count --build "$D" --whole                                    # 5. all training cases, before merging
```

`--build` rebuilds first and compares with the baseline. For two existing binaries write `BASE NEW` instead.

| Question | Command |
|:--|:--|
| Which cases use an opcode, a pair of them, or look like a case? | `hot GETTABLE`, `hot GETTABLE+ADD`, `hot ID` |
| Which cases call something? | `grep ':reverse('`; `--grep ':reverse('` in place of targets runs them |
| Did the change remove work? | `count`: repeats exactly, may run beside anything, counts the baseline only once |
| Is it faster? | `compare`; `quick` only for a first look |
| Does it change when or how much is compiled? | `bench/lengths.sh BASE NEW`: whole processes of 1 to 30 ms; before merging also `--ms 100,300 --runs 3` and `heavy` |
| Did anything else get slower? | `count --whole`, then `full BASE NEW` |
| Where does the time go? | `bench/profile.sh ./lua TARGET` |
| Why is there no region, or so many? | `LUA_JIT_STATS=1`, printed by `profile.sh` too |
| Does it hold for code nobody tuned for? | `--split holdout`, see below |

## Reading the numbers

- `A/B` above 1 favors the new build.
- `count` prints `late` (a call after three batches) and `total` (everything from the first call on, so compiling too). A change that lowers `late` and raises `total` pays for itself only in long runs.
- Instructions are not time. Branches that nobody can predict, cache misses and divisions cost more than they count, and a build can be slower with fewer instructions. Confirm a gain with `compare`.
- The hash seed changes what the JIT decides, in some cases twice the instructions. `count` and `compare` give both builds the same seeds. If one case moves alone, repeat it with `--seeds 4`.
- `compare` exits with 1 for a regression, 3 if some case stays uncertain. Uncertain means more pairs (`--pairs 40`), not "no change".

## Rules

- The split `evaluation` is for judging finished work. Do not read its cases, tune for them or name them in a task for another agent. `experiment.sh` leaves it out unless asked, and `full` prints only its mean. Once a case has guided a change, it belongs to `train`: change the first line of its file, or name it in a line `-- train: NAME...` if the file has several cases.
- `holdout` holds many programs that were known during the work on the JIT. It shows whether a change reaches beyond its targets, not how LuaJato does on unknown code.
- Never change a case or an answer because of a result.
- Report the printed `run=` folder, the cases, both hashes and the interval.
- Timings wait for cores that tests or other timings hold, and give up with exit 75 after `CORES_WAIT` seconds (600). `count` and `check` only wait for timings.
