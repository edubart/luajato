# testes-jit/pool.sh -- sourced by the test scripts: how they run their jobs.
CPUS=${GATE_CPUS:-16-31}
NCPU=$(taskset -c "$CPUS" nproc) || exit 2
. "$HERE/../bench/tools/cores.sh"   # (no timing runs on them meanwhile)
CORES_WAIT=${CORES_WAIT:-1800} cores -s all "$CPUS"

# alltests: the files of the Lua tests (run.sh), one per line
alltests() { ls "$HERE"/cases/[!_]*.lua "$HERE"/suite/[!_]*/[!_]*.lua; }

# forceseeds MODE...: the modes, with a new seed N for each 'force' (fN) and 'moments' (mN)
forceseeds() {
  local m
  for m; do
    case $m in force|moments) m=${m:0:1}$((RANDOM * 32768 + RANDOM + 1)) ;; esac
    echo "$m"
  done
}

# forceenv N [-]: checks of regions fail on purpose, by the seed N.  For a third of the seeds
# (not with '-') the compiler's tables are small, too, so that each of them gets full
forceenv() { echo "LUA_JIT_FORCE=$1${2:-}$([ -n "${2:-}" ] || smallenv "$1")"; }
smallenv() { [ $(($1 / 2 % 3)) != 0 ] || echo " LUA_JIT_MAXVALUES=$((400 + $1 / 6 % 800))"; }

# momentsenv N [-]: everything is compiled at a moment of its own, by chance; if N is odd,
# checks of regions fail and the compiler decides by chance, too, as in mode fN (nfN)
momentsenv() { echo "LUA_JIT_THRESHOLD=-$1$([ $(($1 % 2)) = 0 ] || echo " $(forceenv "$@")")"; }
export -f forceenv smallenv momentsenv

# pooljob CMD...: run CMD when a CPU is free.  Under check.sh all steps share
# POOLFD, a pipe holding one byte per CPU of GATE_CPUS: a job takes a byte and
# puts it back when it ends.  Waiting jobs are served in order of arrival.
pooljob() {
  local tok rc t0
  [ -z "${POOLFD:-}" ] || read -r -N 1 -u "$POOLFD" tok
  t0=${EPOCHREALTIME/[.,]/}
  "$@"; rc=$?
  [ -z "${POOLFD:-}" ] || printf . >&"$POOLFD"
  [ -z "${JOBTIMES:-}" ] || echo "$(( (${EPOCHREALTIME/[.,]/} - t0) / 1000 )) $*" >> "$JOBTIMES"
  return $rc
}
export -f pooljob

# runjobs [NAME]: run the jobs on stdin, one per line ("FUNCTION ARG ...", an
# exported function), at most ${J:-one per CPU} at a time.  With NAME, the jobs
# that took longest last time (.build/times-NAME) start first, new ones before
# them, so that no long job is left alone at the end.  Fails if a job failed.
runjobs() {
  local t=$HERE/.build/times-${1:-} rc
  if [ -z "${1:-}" ]; then taskset -c "$CPUS" xargs -P "${J:-$NCPU}" -L 1 bash -c 'pooljob "$@"' _; return; fi
  touch "$t"; : > "$t.$$"
  awk -v f="$t" 'BEGIN { while ((getline l < f) > 0) { i = index(l, " "); ms[substr(l, i + 1)] = substr(l, 1, i - 1) } }
                 { print ($0 in ms ? ms[$0] : 9999999), $0 }' | sort -s -rn -k1,1 | cut -d' ' -f2- |
    JOBTIMES=$t.$$ taskset -c "$CPUS" xargs -P "${J:-$NCPU}" -L 1 bash -c 'pooljob "$@"' _
  rc=$?
  awk '{ i = index($0, " "); ms[substr($0, i + 1)] = substr($0, 1, i - 1) }
       END { for (k in ms) print ms[k], k }' "$t" "$t.$$" > "$t.new.$$"; mv "$t.new.$$" "$t"; rm -f "$t.$$"
  return $rc
}
