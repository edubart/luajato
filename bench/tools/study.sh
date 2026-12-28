#!/usr/bin/env bash
# Reproduce the same workloads and block boundaries at three JIT settings.
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:-.build/measurements}
mkdir -p "$out"
args=(--rounds 3 --batches 16 --calls 100 --seed 193)
if [[ -n ${LUAJATO:-} ]]; then args+=(--luajato "$LUAJATO"); fi
if [[ -n ${LUAJIT:-} ]]; then args+=(--luajit "$LUAJIT"); fi
if [[ -n ${CPUS:-} ]]; then args+=(--cpus "$CPUS"); fi
for id in algorithms/sorting/{bubble,selection} runtime/dispatch/{replace_method,polymorphic_methods} \
    runtime/iteration/{stateful,ipairs} runtime/transitions/rare_errors runtime/aliases/shared_upvalue_slot \
    algorithms/structures/prefix_ranges runtime/hotpaths/captured_comparator runtime/calls/protected_error runtime/memory/pool; do
  args+=(--match "^${id}$")
done
./run.sh time "${args[@]}" --engines luajato,tier1,luajit --output "$out/thresholds.tsv"
for n in 512 1400; do
  ./run.sh time "${args[@]}" --engines luajato --threshold "$n" --output "$out/threshold-$n.tsv"
done
