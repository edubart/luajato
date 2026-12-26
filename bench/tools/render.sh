#!/usr/bin/env bash
# Rebuild the entire offline research edition. All arguments are caller relative.
set -euo pipefail
suite=$(cd "$(dirname "$0")/.." && pwd)
source "$suite/tools/env.sh"
src=$(realpath "${1:-$(dirname "$0")/../results}")
page=${2:-$src/REPORT.html}
tmp=$(mktemp "$page.tmp.XXXXXXXX")
trap 'rm -f "$tmp"' EXIT
"$LUA55" "$suite/report.lua" "$src/baseline.tsv" \
  --metrics "$src/metrics.tsv" --diagnostics "$src/diagnostics.tsv" --thresholds "$src/thresholds.tsv" \
  --sweep "$src/threshold-512.tsv" --sweep "$src/threshold-1400.tsv" --research "$src" >"$tmp"
chmod 644 "$tmp"
mv -f "$tmp" "$page"
