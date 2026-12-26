#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:-.build/longitudinal}
mkdir -p "$out"
args=(--rounds 6 --seed 321 --batches 96 --engines qlua,tier1,luajit)
if [[ -n ${QLUA:-} ]]; then args+=(--qlua "$QLUA"); fi
if [[ -n ${LUAJIT:-} ]]; then args+=(--luajit "$LUAJIT"); fi
if [[ -n ${CPUS:-} ]]; then args+=(--cpus "$CPUS"); fi
for panel in short long; do
  calls=4
  if [[ $panel = long ]]; then calls=32; fi
  cases=()
  while read -r group id; do
    if [[ $panel = "$group" ]]; then cases+=(--match "^${id//-/%-}$"); fi
  done <longitudinal/panel.tsv
  ((${#cases[@]} > 0))
  ./run.sh time "${args[@]}" "${cases[@]}" --calls "$calls" --output "$out/$panel.tsv"
done
