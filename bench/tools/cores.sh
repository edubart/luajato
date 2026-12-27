# Sourced: keeps benchmarks and tests of all worktrees off each other's cores.
#   cores -x MAX [CPU]   for a timing: up to MAX free cores for this process
#                        alone, their numbers in 'cpus'
#   cores -s MAX [CPU]   the same for work whose speed does not matter; it
#                        shares cores with its like, never with a timing
#   cores -s all LIST    tests: every CPU of LIST (as taskset takes it)
# One advisory lock per physical core and user in /tmp, held by open
# descriptors: the kernel drops them when the process and its children are
# gone, however they end. Waits up to CORES_WAIT seconds (default 600), then
# exits with 75.
cores() {
  local how=$1 max=$2 list=${3:-} locks=/tmp/luajato-cores-$UID allowed range i path siblings fd n want told=0
  local end=$((SECONDS + ${CORES_WAIT:-600})) fds
  command -v flock >/dev/null || { echo 'flock is needed to share the cores' >&2; exit 2; }
  (umask 077; mkdir "$locks" 2>/dev/null) || [[ -d $locks && -O $locks && ! -L $locks ]] ||
    { echo "Unsafe lock directory $locks" >&2; exit 2; }
  allowed=$(taskset -c "${list:-$(awk '/^Cpus_allowed_list:/ {print $2}' /proc/self/status)}" \
    awk '/^Cpus_allowed_list:/ {print $2}' /proc/self/status 2>/dev/null) || allowed=
  [[ $allowed ]] || { echo "CPU $list is not among those this process may use" >&2; exit 2; }
  while :; do
    cpus= n=0 want=0 fds=()
    for range in ${allowed//,/ }; do
      for ((i=${range%-*}; i<=${range#*-}; i++)); do
        want=$((want+1))
        path=/sys/devices/system/cpu/cpu$i/topology/thread_siblings_list siblings=$i
        if [[ -r $path ]]; then read -r siblings <"$path"; fi
        exec {fd}>>"$locks/core-$siblings"
        if flock -n "$how" "$fd"; then
          cpus=${cpus:+$cpus,}$i n=$((n+1)) fds+=("$fd")
          if [[ $n == "$max" ]]; then return 0; fi
        else exec {fd}>&-; fi
      done
    done
    if [[ $max != all && $n -gt 0 ]] || ((n == want)); then return 0; fi
    for fd in "${fds[@]}"; do exec {fd}>&-; done
    ((SECONDS < end)) || { echo "No free core among $allowed after ${CORES_WAIT:-600} s" >&2; exit 75; }
    ((told)) || echo "Waiting for a free core among $allowed ($([[ $how == -x ]] && echo 'tests or timings run there; count needs none for itself' || echo 'a timing runs there'))" >&2
    told=1; sleep 1
  done
}
