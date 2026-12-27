#!/usr/bin/env bash
# Small console output, private files and the existing checked worker.
# Keep binary preparation outside timed batches. All clocks are owned by the worker.
set -euo pipefail
export LC_ALL=C
root=$(cd "$(dirname "$0")" && pwd)
suite=$root
fail() { printf '%s\n' "$*" >&2; exit 2; }
mode=${1:---help}
case "$mode" in
  --help|-h) cat <<'HELP'
experiment.sh find [TEXT]              search IDs or list category counts
experiment.sh grep TEXT                literal search in benchmark sources
experiment.sh prepare SRC [--cache|--reuse] [--jobs N]  print private LuaJato build directory
experiment.sh hot OPCODE|OP+OP|ID      stock dispatch frequency or similar cases
experiment.sh check BUILD [TARGET...]  check LuaJato answers, default entire split
experiment.sh count A [B] [TARGET...]  instructions, exact and repeatable, default one
                                       case per area (--whole: the entire split)
experiment.sh quick A B [TARGET...]    3 pairs, default one case per area
experiment.sh compare A B TARGET...    16 pairs, simultaneous 95% intervals
experiment.sh full A [B]               all cases, 3 pairs and 16 fresh ones where they moved,
                                       or 3-engine HTML if A alone
experiment.sh summary PAIRS.tsv        analyze saved pairs

In check/count/quick/compare replace BUILD or A B with --build DIR from prepare.
It rebuilds with release flags and skips timing byte-identical builds.
Quick and compare accept --keep to save both binaries and replay.sh.
Prepare --cache shares a clean GCC baseline. --reuse trusts existing SRC objects.
TARGET is an exact category, category/area or ID. Multiple targets form a union.
For check/count/quick/compare replace targets with --grep TEXT to run all source hits.
Default --split train. Use holdout for transfer, evaluation for release. Full uses all.
--limit N (6) bounds displayed rows. --out NEW_DIR saves a run. --cpu ID pins one
core. --jobs N caps parallel cases (4). For pairs use --seed N (42),
--ms N or --calls N per batch, --pairs N and --budget PCT (5). A/B > 1 favors B.
count takes --seeds N (1): hash seeds, which change what the JIT decides.
Exit 0 completed, 2 error, 75 busy. Compare/summary also use 1 regression, 3 uncertain.
HELP
    exit 0 ;;
  prepare)
    trap 'exit 2' ERR
    shift
    (($#)) || fail 'prepare needs a LuaJato source directory'
    source "$root/tools/build.sh"
    prepare "$@"; exit ;;
  find|grep|hot|check|count|quick|compare|full|summary) ;;
  *) fail 'Unknown command. See experiment.sh --help' ;;
esac
source "$root/tools/env.sh"
lua=$LUA55
original=("$@")
shift
split=train limit=6 cpu=auto jobs=4 out= budget=5 seed=42 a= b= build= needle= keep=0 whole=0 seeds=1
if [[ $mode == full ]]; then split=all; fi
targets=() tuning=()
declare -A seen=()
while (($#)); do
  [[ -n $1 ]] || fail "Empty argument to $mode"
  if [[ $1 != --* ]]; then targets+=("$1"); shift; continue; fi
  key=$1
  if [[ $key == --keep ]]; then
    [[ $mode == quick || $mode == compare ]] || fail '--keep needs quick or compare'
    ((keep == 0)) || fail 'Repeated option --keep'
    keep=1; shift; continue
  fi
  if [[ $key == --whole ]]; then
    [[ $mode == count ]] || fail '--whole needs count'
    whole=1; shift; continue
  fi
  [[ $# -ge 2 && -n $2 ]] || fail "Value required for $key"
  case "$mode/$key" in
    summary/--split|full/--split|check/--limit) fail "$key does not apply to $mode" ;;
    */--split) split=$2 ;;
    */--limit) limit=$2 ;;
    find/*|grep/*|hot/*) fail "Invalid $mode option $key" ;;
    check/--build|count/--build|quick/--build|compare/--build) build=$2 ;;
    check/--grep|count/--grep|quick/--grep|compare/--grep) needle=$2 ;;
    check/--budget|count/--budget) fail "No budget for $mode" ;;
    */--budget) budget=$2 ;;
    count/--seeds)
      [[ $2 =~ ^[1-9][0-9]?$ ]] || fail '--seeds takes 1..99'
      seeds=$2 ;;
    summary/*) fail "Invalid summary option $key" ;;
    */--jobs) jobs=$2 ;;
    */--cpu) cpu=$2 ;;
    */--out) out=$2 ;;
    check/*) fail "Invalid check option $key" ;;
    count/--seed) [[ $2 =~ ^[1-9][0-9]*$ ]] || fail '--seed needs a positive integer'; seed=$2 ;;
    count/*) fail "Invalid count option $key" ;;
    */--pairs|*/--seed|*/--calls|*/--ms)
      [[ $2 =~ ^[1-9][0-9]*$ ]] || fail "$key needs a positive integer"
      if [[ $key == --seed ]]; then seed=$2; fi
      tuning+=("$key" "$2") ;;
    *) fail "Invalid $mode option $key" ;;
  esac
  [[ -z ${seen[$key]:-} ]] || fail "Repeated option $key"
  seen[$key]=1
  shift 2
done
[[ $limit =~ ^[1-9][0-9]{0,2}$|^1000$ ]] || fail 'Choose --limit 1..1000'
[[ $budget =~ ^[0-9]{1,2}([.][0-9]+)?$ ]] || fail 'Choose --budget from 0 to less than 100'
[[ $jobs =~ ^[1-9][0-9]{0,3}$ ]] || fail 'Expected positive --jobs up to 9999'
[[ ! (${seen[--cpu]:-} && ${seen[--jobs]:-}) ]] || fail 'Choose --cpu or --jobs'
case "$split" in train|holdout|evaluation) ;; all) [[ $mode == full ]] || fail 'Use full for all splits' ;; *) fail 'Choose train, holdout or evaluation' ;; esac
helper() { "$lua" "$root/tools/experiment.lua" "$@"; }
set -- "${targets[@]}"
case "$mode" in
  find|grep|hot)
    (($#<=1)) || fail "$mode takes one search term"
    [[ $mode == find || -n ${1:-} ]] || fail "$mode needs a search term"
    (cd "$root" && helper "$mode" "$split" "$limit" "${1:-}"); exit ;;
  summary) (($#==1)) || fail 'summary needs a pairs TSV'
    helper summary "$1" "$limit" "$budget"; exit ;;
  check)
    if [[ ! $build ]]; then
      (($#)) || fail 'check needs BUILD'
      a=$1; shift
    fi ;;
  count)
    if [[ ! $build ]]; then
      (($#)) || fail 'count needs BUILD'
      a=$1; shift
      if [[ -f ${1:-} && -x $1 ]]; then b=$1; shift; fi
    fi
    ((!whole || ($# == 0 && !${#needle}))) || fail 'Choose --whole or targets' ;;
  quick|compare)
    if [[ ! $build ]]; then
      (($#>=2)) || fail "$mode needs A and B"
      a=$1 b=$2; shift 2
    fi
    [[ $mode == quick || $# -ge 1 || $needle ]] || fail 'compare needs at least one target' ;;
  full) (($#==1 || $#==2)) || fail 'full needs one or two LuaJato builds'
    a=$1 b=${2:-}; shift "$#"
    [[ $b || ( ${#tuning[@]} == 0 && ! ${seen[--budget]:-} && ! ${seen[--limit]:-} ) ]] || fail 'Pair options need two builds' ;;
esac

# Reserve 1 and 3 for analyzed results, including on filesystem errors.
trap 'exit 2' ERR
if [[ $mode != count && ( $b || ( $build && $mode != check ) ) ]]; then
  [[ ! (${seen[--calls]:-} && ${seen[--ms]:-}) ]] || fail 'Choose --calls or --ms'
  case "$mode" in
    quick) pairs=3 ms=1 ;;
    compare) pairs=16 ms=3 ;;
    full) pairs=3 ms=2 ;;
  esac
  [[ ${seen[--calls]:-} || ${seen[--ms]:-} ]] || tuning+=(--ms "$ms")
  [[ ${seen[--pairs]:-} ]] || tuning+=(--pairs "$pairs")
fi
# Validate every target before a union can mask a typo or a wrong split.
if [[ $needle ]]; then
  (($# == 0)) || fail 'Choose exact targets or --grep'
  ids=$(cd "$root" && helper ids "$split" "$limit" "$needle")
elif [[ ( $mode == quick || ( $mode == count && $whole == 0 ) ) && $# == 0 ]]; then
  ids=$(cd "$root" && helper sample "$split" "$seed")
else
  ids=$(cd "$root" && helper select "$split" "$@")
fi
if [[ $build ]]; then
  source "$root/tools/build.sh"
  rebuild
fi
for bin in "$a" "${b:-$a}"; do
  [[ -f $bin && -x $bin ]] || fail "Expected an executable file at $bin"
done
mapfile -t cases <<<"$ids"
if ((jobs > ${#cases[@]})); then jobs=${#cases[@]}; fi
if [[ $cpu != auto ]]; then jobs=1; fi
selection=(--split "$split")
# The runner can check a whole split without hundreds of exact patterns.
if [[ $mode != full && ( $mode != check || $# -gt 0 || $needle ) ]]; then
  for id in "${cases[@]}"; do selection+=(--match "^${id//-/%-}$"); done
fi

# Only timings need cores of their own.
umask 077
source "$root/tools/cores.sh"
[[ $cpu == auto || $cpu =~ ^(0|[1-9][0-9]*)$ ]] || fail 'Invalid CPU ID'
lock=-x
if [[ $mode == check || $mode == count ]]; then lock=-s; fi
if [[ $cpu == auto ]]; then cores $lock "$jobs"; else cores $lock 1 "$cpu"; fi
if [[ -n $out ]]; then
  mkdir -- "$out" || fail 'Choose a new output directory'
  out=$(realpath -- "$out")
else
  mkdir -p "$root/.build/experiments"
  out=$(mktemp -d "$root/.build/experiments/run.XXXXXXXX")
fi
printf 'run=%s\n' "$out"
printf '%s\n' "$ids" >"$out/cases.txt"
{ printf 'cd %q\n' "$PWD"; printf '%q ' "$root/experiment.sh" "${original[@]}"; printf '\n'; } >"$out/command.txt"
"$lua" "$root/tools/host.lua" "$cpus" >"$out/host.txt"

# Rebuilding a candidate in another checkout cannot change a measured pair.
snapshot() {
  cp -- "$1" "$out/$2"
  chmod 500 "$out/$2"
  cmp -s -- "$1" "$out/$2" || fail 'Build changed during snapshot'
  sha256sum <"$out/$2" | awk -v name="$2" '{print name, $1}' >>"$out/builds.txt"
}
trap 'rm -f -- "$out/A" "$out/B"' EXIT
snapshot "$a" A
save_replay() {
  local pin=(--jobs "$jobs")
  if [[ $cpu != auto ]]; then pin=(--cpu "$cpu"); fi
  # Freeze the resolved IDs, including samples and grep matches. Reuse
  # the requested schedule with a new output directory and fresh pilots.
  {
    cat <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail
if (($#)) && [[ $# != 2 || $1 != --out ]]; then echo 'Usage: replay.sh [--out NEW_DIR]' >&2; exit 2; fi
if (($#)); then set -- --out "$(realpath -m -- "$2")"; fi
cd -- "$(dirname "$0")"
awk '{print $2 "  " $1}' builds.txt | sha256sum --check --quiet - || exit 2
SCRIPT
    printf 'exec %q ' "$root/experiment.sh"
    printf '%q ' "$mode" ./A ./B "${cases[@]}" --split "$split" --budget "$budget" \
      --limit "$limit" "${pin[@]}" "${tuning[@]}"
    printf '"$@"\n'
  } >"$out/replay.sh"
  chmod 500 "$out/replay.sh"
  trap - EXIT
}
run_logged() {
  if ! "$@" >"$out/log" 2>&1; then
    head -c 1500 "$out/log" >&2
    exit 2
  fi
}
if [[ $mode == count ]]; then
  probe || exit 2
  if [[ $b ]]; then snapshot "$b" B; fi
  (cd "$root" && taskset -c "$cpus" "$lua" probe/count.lua "$out/A" "${b:+$out/B}" "$out" \
    "$jobs" "$seeds" "$limit" "$out/cases.txt") | tee "$out/summary.txt"
elif [[ $mode == check ]]; then
  run_logged "$root/run.sh" check --luajato "$out/A" --engines luajato --cpus "$cpus" "${selection[@]}"
  tail -1 "$out/log"
elif [[ $mode == full && ! $b ]]; then
  engines=()
  if [[ -n ${STOCK:-} ]]; then engines+=(--stock "$STOCK"); fi
  if [[ -n ${LUAJIT:-} ]]; then engines+=(--luajit "$LUAJIT"); fi
  run_logged "$root/run.sh" time --luajato "$out/A" --rounds 3 --ms 3 --batches 5 \
    --cpus "$cpus" "${engines[@]}" --output "$out/baseline.tsv"
  "$lua" "$root/report.lua" "$out/baseline.tsv" >"$out/REPORT.html"
  helper engines "$out/baseline.tsv" | tee "$out/summary.txt"
  echo "report=$out/REPORT.html"
else
  snapshot "$b" B
  run_logged "$root/paired/run.sh" --a "$out/A" --b "$out/B" --cpu "$cpus" \
    --output "$out/pairs.tsv" "${selection[@]}" "${tuning[@]}"
  "$lua" "$root/paired/analyze.lua" "$out/pairs.tsv" --budget "$budget" --format tsv >"$out/estimates.tsv"
  status=0
  helper summary "$out/pairs.tsv" "$limit" "$budget" "$mode" "$out/groups.tsv" >"$out/summary.txt" || status=$?
  if ((keep)); then save_replay; fi
  cat "$out/summary.txt"
  if [[ $mode == full ]]; then
    # Three pairs find candidates only. Measure those again with fresh processes.
    mapfile -t moved < <(awk -F'\t' 'NR > 1 && ($5 > 1.05 || $5 < 1 / 1.05) {print $1}' "$out/estimates.tsv")
    if ((${#moved[@]})); then
      selection=()
      for id in "${moved[@]}"; do selection+=(--match "^${id//-/%-}$"); done
      run_logged "$root/paired/run.sh" --a "$out/A" --b "$out/B" --cpu "$cpus" --output "$out/confirm.tsv" \
        "${selection[@]}" --ms 3 --pairs 16 --seed "$((seed + 1))"
      echo "The ${#moved[@]} cases that moved by over 5%, measured again with 16 fresh pairs"
      helper summary "$out/confirm.tsv" "$limit" "$budget" confirm | tee -a "$out/summary.txt" || true
    fi
  fi
  exit "$status"
fi
