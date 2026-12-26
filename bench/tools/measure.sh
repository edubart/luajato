#!/usr/bin/env bash
# Run the full protocol in a fresh directory. Supply absolute executable paths.
set -euo pipefail
cd "$(dirname "$0")/.."
suite=$PWD; source tools/env.sh
out=${1:-.build/measurements}
mkdir -p "$out"
controller=$LUA55
engines=qlua,stock,luajit,tier1,off
args=()
notes=()
if [[ -n ${PGO:-} ]]; then engines+=,pgo; args+=(--pgo "$PGO"); fi
if [[ -n ${QLUA:-} ]]; then args+=(--qlua "$QLUA"); fi
if [[ -n ${STOCK:-} ]]; then args+=(--stock "$STOCK"); fi
if [[ -n ${LUAJIT:-} ]]; then args+=(--luajit "$LUAJIT"); fi
if [[ -n ${CPUS:-} ]]; then args+=(--cpus "$CPUS"); fi
if [[ -n ${NOTES:-} ]]; then notes+=(--notes "$NOTES"); fi
stats=()
if [[ -n ${STATS:-} ]]; then stats+=(--stats "$STATS"); fi
run() {
  printf '\n[%s] %s\n' "$(date -u +%FT%TZ)" "$*" >&2
  ./run.sh "$@" "${args[@]}"
}
run check --engines "$engines"
run time --engines "$engines" --rounds 6 --batches 8 --ms 12 --seed 42 \
  "${notes[@]}" --output "$out/baseline.tsv"
run diagnose --replay "$out/baseline.tsv" "${stats[@]}" --output "$out/diagnostics.tsv"
run metrics --baseline "$out/baseline.tsv" --output "$out/metrics.tsv" --rounds "${METRIC_ROUNDS:-6}" --backend "${METRICS:-auto}"
./tools/study.sh "$out"
"$controller" report.lua "$out/baseline.tsv" --metrics "$out/metrics.tsv" --diagnostics "$out/diagnostics.tsv" \
  --thresholds "$out/thresholds.tsv" --sweep "$out/threshold-512.tsv" \
  --sweep "$out/threshold-1400.tsv" > "$out/REPORT.html"
