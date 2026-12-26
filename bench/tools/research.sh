#!/usr/bin/env bash
# Record the experimental plan before collecting any measurements.
# CPU lists are explicit so we never silently mix isolated and parallel runs.
set -euo pipefail
out=$(realpath -m "${1:?provide a NEW results directory}")
cd "$(dirname "$0")/.."
suite=$PWD; source tools/env.sh
: "${CPUS:?provide comma-separated CPU IDs or one CPU}"
export CPU=${CPU:-${CPUS%%,*}}
export REPLICATION_CPU=${REPLICATION_CPU:-${CPUS%%,*}}
export LC_ALL=C
export QLUA=${QLUA:-$(command -v qlua)} PGO=${PGO:-$(command -v qlua-pgo)}
export LUAJIT=${LUAJIT:-$(command -v luajit)}
if [[ -z ${STOCK:-} && -x .build/lua-stock ]]; then export STOCK="$PWD/.build/lua-stock"; fi
export STOCK=${STOCK:-$(command -v lua5.5)}
for engine in "$QLUA" "$PGO" "$LUAJIT" "$STOCK"; do
  [[ -x $engine && $engine == /* ]] || { echo 'Supply absolute paths to QLUA, PGO, LUAJIT and STOCK.' >&2; exit 2; }
done
lua=$LUA55
if [[ ! -x .build/lua-counter ]]; then ./diversity/build.sh "${LUA_ARCHIVE:-}"; fi
mkdir -p "$(dirname "$out")"
mkdir "$out"
"$lua" tools/host.lua "$CPUS" >"$out/environment.txt"
if [[ ,$CPUS, != *,"$CPU",* ]]; then "$lua" tools/host.lua "$CPU" >>"$out/environment.txt"; fi
if [[ ,$CPUS, != *,"$REPLICATION_CPU",* ]]; then "$lua" tools/host.lua "$REPLICATION_CPU" >>"$out/environment.txt"; fi
fingerprint(){
  sha256sum "$QLUA" "$PGO" "$STOCK" "$LUAJIT" .build/lua-counter
  if [[ -n ${STATS:-} ]]; then sha256sum "$STATS"; fi
  find cases metrics paired runner report diversity longitudinal sessions tools *.lua *.sh -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum
}
fingerprint >"$out/frozen.txt"
# Draw after recording the binaries. Override SEED to repeat a previous challenge.
if [[ -z ${SEED:-} ]]; then
  seed=$(od -An -N4 -tu4 /dev/urandom)
  export SEED=$((seed % 2147483646 + 1))
fi
[[ $SEED =~ ^[1-9][0-9]{0,9}$ && $SEED -le 2147483646 ]] || { echo "Invalid session seed" >&2; exit 2; }
export ROUNDS=5 WINDOWS=32
printf 'seed=%s\ncpus=%s\nsession_cpu=%s\npairs=21\n' "$SEED" "$CPUS" "$CPU" >"$out/plan.txt"
replica=${REPLICATION_SEED:-$((SEED % 2147483646 + 1))}
[[ $replica =~ ^[1-9][0-9]{0,9}$ && $replica -le 2147483646 && $replica != "$SEED" ]] || { echo "Invalid replication seed" >&2; exit 2; }
printf 'replication_seed=%s\nreplication_cpu=%s\n' "$replica" "$REPLICATION_CPU" >>"$out/plan.txt"
printf 'metrics=%s\nmetric_rounds=%s\n' "${METRICS:-auto}" "${METRIC_ROUNDS:-6}" >>"$out/plan.txt"
cat "$out/plan.txt"
./tools/measure.sh "$out"
./longitudinal/run.sh "$out"
for test in aa paired; do
  b="$QLUA"
  if [[ $test = paired ]]; then b="$PGO"; fi
  ./paired/run.sh --a "$QLUA" --b "$b" --cpu "$CPUS" --pairs 21 --batches 5 --ms 3 --seed 42 \
    --split evaluation --output "$out/$test.tsv"
done
./sessions/run.sh "$out"
"$lua" sessions/dispatch.lua "$out"
CPU="$REPLICATION_CPU" SEED="$replica" ./sessions/run.sh "$out/replication"
"$lua" sessions/dispatch.lua "$out/replication"
./diversity/collect.sh "$out"
fingerprint | cmp - "$out/frozen.txt"
./tools/render.sh "$out"
echo "Complete report at $out/REPORT.html"
