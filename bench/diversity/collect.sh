#!/usr/bin/env bash
# Run one workload per fresh VM. Publish only complete, validated results.
set -euo pipefail
cd "$(dirname "$0")/.."
suite=$PWD; source tools/env.sh
vm=.build/lua-counter
if [[ ! -x $vm ]]; then echo "Build the audit VM with ./diversity/build.sh" >&2; exit 1; fi
out=${1:-.build/diversity}
mkdir -p "$out"
tmp=$(mktemp -d "$out/tmp.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
controller=$LUA55
"$controller" - >"$tmp/list" <<'LUA'
for i, c in ipairs(dofile("catalog.lua")) do
  print(("%04d"):format(i), c.id, c.split, c.file, c.name, c.kind == "" and "-" or c.kind, c.size == "" and "-" or c.size)
end
LUA
suite=$(find cases catalog.lua worker.lua expected.lua -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum)
profiler=$(sha256sum diversity/instrument.lua diversity/sample.lua diversity/collect.sh | sha256sum)
binary=$(sha256sum "$vm")
export tmp vm
xargs -P "${JOBS:-4}" -n7 bash -euc '
  row="$tmp/$1"
  kind=$6 size=$7
  if [[ $kind == - ]]; then kind=""; fi
  if [[ $size == - ]]; then size=""; fi
  env -i PATH="$PATH" timeout 60 "$vm" diversity/sample.lua "$2" "$4" "$5" "$kind" "$size" >"$row.trace" || { echo "Failure: $2" >&2; exit 1; }
  [[ $(wc -l <"$row.trace") = 2 && $(tail -1 "$row.trace") = checked ]] || { echo "Incomplete: $2" >&2; exit 1; }
  { printf "%s\t%s\t" "$2" "$3"; head -1 "$row.trace"; } >"$row.line"
' _ <"$tmp/list"
{
  printf '# suite %s\n# vm %s\n# profiler %s\n# names ' "${suite%% *}" "${binary%% *}" "${profiler%% *}"
  env -i PATH="$PATH" "$vm" -e 'bench_names()'
  printf '\ncase\tsplit\tc_calls\tfirst\tedges\n'
  cat "$tmp"/*.line
  printf '# cases=%s\n' "$(wc -l <"$tmp/list")"
} >"$tmp/counts.tsv"
LC_ALL=C "$controller" diversity/analyze.lua "$tmp/counts.tsv" "$tmp/audit.tsv" "$tmp/coverage.tsv"
mv "$tmp/counts.tsv" "$tmp/coverage.tsv" "$tmp/audit.tsv" "$out/"
