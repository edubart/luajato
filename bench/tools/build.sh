# Sourced by experiment.sh only for an explicit QLua source tree or private build.
build_lua() {
  local command=(make)
  if [[ -f $build/.clean-env ]]; then
    # GCC records the working directory in LTO inputs. This Linux path
    # resolves to each process's own directory with the same spelling.
    command=(env -i PATH="$PATH" LC_ALL=C PWD=/proc/self/cwd TMPDIR=. make)
  fi
  # Keep release codegen on both sides. Cache GCC's link partitions when
  # supported. Falling back to a non-LTO link can reverse an experiment.
  # Keep compiler scratch paths relative. GCC's LTO wrapper can split a
  # TMPDIR containing spaces when it passes response files to lto1.
  if ! (cd -- "$build" && TMPDIR=. "${command[@]}" -s -j"$jobs" -f makefile -f - lua) >"$build/build.log" 2>&1 <<'MAKE'
ifneq (,$(findstring -flto,$(LTO_LDFLAGS)))
# Objects of GCC's intermediate code only: the linked program is the same,
# and the region compiler's file takes 1 s instead of 10.
LTO_CFLAGS := $(filter-out -ffat-lto-objects,$(LTO_CFLAGS))
AR= gcc-ar rc
RANLIB= gcc-ranlib
ifneq (,$(findstring -flto-incremental=,$(shell $(CC) --help=common 2>/dev/null)))
LTO_LDFLAGS += -flto-incremental=.lto-cache
endif
endif
MAKE
  then
    tail -c 1000 "$build/build.log" >&2
    fail "Build failed. See $build/build.log"
  fi
}

# A swarm sharing a temporary directory can build one clean baseline. Keep
# only the last snapshot. The lock covers lookup, compilation and publication.
restore_baseline() {
  cache=$(realpath -- "$build/..")/qlua-bench-cache-$UID
  mkdir -m 700 "$cache" 2>/dev/null ||
    [[ -d $cache && -O $cache && ! -L $cache && $(stat -c %a "$cache") == 700 ]] ||
    fail 'Unsafe baseline cache directory'
  exec {cache_fd}>"$cache/lock"
  flock "$cache_fd"
  touch "$build/.clean-env"
  key=$(
    cd -- "$build" || exit 2
    {
      sha256sum -- *.c *.h ljitgen*.lua makefile &&
      sha256sum <"$root/tools/build.sh" &&
      printf '%s\n' "$PATH" &&
      env -i PATH="$PATH" gcc -v 2>&1 &&
      stat -Lc '%n %d %i %s %z' -- "$(command -v gcc)" "$(command -v make)" \
        "$(gcc -print-prog-name=cc1)" "$(gcc -print-prog-name=lto1)" "$(command -v ld)" "$(command -v as)"
    } | sha256sum
  ) || fail 'Cannot identify GCC toolchain for --cache'
  if [[ -f $cache/key && $(<"$cache/key") == "$key" && -f $cache/build.tar ]] &&
      (cd -- "$cache" && sha256sum --status -c checksum); then
    tar -xf "$cache/build.tar" -C "$build"
    hit=1
  fi
}

save_baseline() (
  # Preserve timestamps and give each agent its own writable copy of the
  # baseline's incremental link partitions. Never publish candidate objects.
  cd -- "$build"
  : >"$cache/key"
  tar -cf "$cache/build.tar" -- *.c *.h ljitgen*.lua makefile *.o *.d compiler.stamp lua_boot liblua.a lua .lto-cache
  cd -- "$cache"
  sha256sum build.tar >checksum
  printf '%s\n' "$key" >key
)

prepare() {
  local src=$1 reuse=0 jobs=4 file files=() cached=0 cache cache_fd key hit=0
  shift
  while (($#)); do
    case $1 in
      --reuse) reuse=1; shift ;;
      --cache) cached=1; shift ;;
      --jobs) [[ ${2:-} =~ ^[1-9][0-9]*$ ]] || fail 'Expected positive --jobs'
        jobs=$2; shift 2 ;;
      *) fail "Unknown prepare option $1" ;;
    esac
  done
  ((reuse + cached <= 1)) || fail 'Choose --reuse or --cache'
  [[ -f $src/makefile && -f $src/ljitgen.lua && -f $src/ljit.c && -f $src/lua.c ]] ||
    fail 'prepare needs a QLua source directory'
  umask 077
  build=$(mktemp -d -- "${TMPDIR:-/tmp}/qlua-dev.XXXXXXXX")
  build=$(realpath -- "$build")
  (
    cd -- "$src"
    for file in *.c *.h ljitgen*.lua makefile; do
      [[ $file == ljit_stencils.h ]] || files+=("$file")
    done
    if ((reuse)); then
      for file in *.o *.d compiler.stamp lua_boot ljit_stencils.h liblua.a lua; do
        [[ ! -f $file ]] || files+=("$file")
      done
    fi
    cp -p -- "${files[@]}" "$build/"
  )
  printf 'ljit_stencils.h\n' >"$build/.rgignore"
  mkdir "$build/.lto-cache"
  if ((cached)); then restore_baseline; fi
  build_lua
  local stats
  stats=$(env -i PATH="$PATH" LUA_JIT_STATS=1 "$build/lua" -e '' 2>&1) || fail "Cannot run $build/lua"
  [[ $stats == '[jit] tier2: candidates'* && $stats != *'[jit] cost:'* ]] ||
    fail "Expected a QLua release JIT build in $build"
  if ((cached && !hit)); then save_baseline; fi
  cp -- "$build/lua" "$build/base"
  chmod 500 "$build/base"
  printf '%s\n' "$jobs" >"$build/.qlua-jobs"
  printf '%s\n' "$build"
}

rebuild() {
  local jobs start=${EPOCHREALTIME:-} elapsed
  [[ -f $build/.qlua-jobs ]] || fail 'Use --build with a directory from prepare'
  read -r jobs <"$build/.qlua-jobs"
  [[ $jobs =~ ^[1-9][0-9]*$ ]] || fail 'Invalid job count in private build'
  build_lua
  if [[ $start ]]; then
    elapsed=$(( (${EPOCHREALTIME/./} - ${start/./}) / 1000 ))
    if ((elapsed >= 100)); then printf 'rebuild_ms=%d\n' "$elapsed" >&2; fi
  fi
  a=$build/base b=$build/lua
  if [[ $mode == check ]]; then
    a=$b b=
  elif cmp -s -- "$a" "$b"; then
    echo 'Byte-identical builds. Skipped timing. Use explicit binary paths for A/A.'
    exit 0
  fi
}
