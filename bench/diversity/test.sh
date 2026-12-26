#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
suite=$PWD; source tools/env.sh
lua=$LUA55
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
analyze() {
  "$lua" diversity/analyze.lua "$1" "$tmp/audit.tsv" "$tmp/coverage.tsv"
}
# The miniature VM has two opcodes. A→A and B→B are disjoint.
# AAAB has a 2/3 overlap in mass with A→A and affinity sqrt(2/3).
head -3 diversity/index.tsv >"$tmp/sample"
cat >>"$tmp/sample" <<'DATA'
# names A,B
case	split	c_calls	first	edges
x/y/a	train	0	0	0=5
x/y/b	train	0	1	3=6
x/y/c	evaluation	2	0	0=2,1=1
x/y/d	holdout	1	0	0=3
# cases=4
DATA
analyze "$tmp/sample"
grep -Fxq $'x/y/c\tevaluation\t4\t2\t2\tx/y/a\t0.816496581\tx/y/a\t0.816496581\tA\t75.00000\t2' "$tmp/audit.tsv"
grep -Fxq $'bigram\tA+B\t0\t0\t1' "$tmp/coverage.tsv"
grep -Fxq '# bigrams=3 train=2 evaluation=2 evaluation_new=1' "$tmp/audit.tsv"
"$lua" diversity/find.lua "$tmp/sample" A+B >"$tmp/out"
grep -Fxq $'x/y/c\tevaluation\t4\t1\t0.333333333' "$tmp/out"
"$lua" diversity/find.lua "$tmp/sample" x/y/a train >"$tmp/out"
grep -Fxq $'x/y/b\ttrain\t7\t0.000000000' "$tmp/out"
for mutation in '$d' 's/3=6/0=6/' 's/3=6/4=6/' 's/0=2,1=1/0=2,0=1/' 's/x\/y\/b/x\/y\/a/'; do
  sed "$mutation" "$tmp/sample" >"$tmp/bad"
  if analyze "$tmp/bad" 2>/dev/null; then echo "accepted invalid input: $mutation" >&2; exit 1; fi
done
if [[ -x .build/lua-counter ]]; then
  vm=.build/lua-counter
  # LOADI (1) and RETURN1 (72) give edge 1 * 85 + 72 on PUC Lua 5.5.1.
  [[ $(env -i PATH="$PATH" "$vm" -e 'bench_capture(function() return 2 end)') == $'0\t1\t157=1' ]]
  [[ $(env -i PATH="$PATH" "$vm" -e 'bench_capture(function() return assert(2) end)') == $'1\t'* ]]
fi
echo "Dispatch coverage and affinity tests passed."
