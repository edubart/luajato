# Sourced from the scripts of this folder, with 'suite' set to its path.
#   LUA55         the interpreter that runs the scripts: .build/lua-stock if it
#                 is there, else lua5.5 of the PATH, else build-stock.sh
#   probe         builds the helpers of probe/ and sets PROBE_DIR
#   repeatable    words before a benchmark command that make it repeat: address
#                 randomization off, and the time from BENCH_SEED (probe/shim.c)
if [[ -z ${LUA55:-} ]]; then
  if [[ ! -x $suite/.build/lua-stock ]] && LUA55=$(command -v lua5.5); then :
  else
    LUA55=$suite/.build/lua-stock
    if [[ ! -x $LUA55 ]]; then
      echo "Building stock Lua, which runs the benchmark scripts (once)" >&2
      "$suite/build-stock.sh" >/dev/null || { echo 'No stock Lua. See bench/build-stock.sh' >&2; exit 2; }
    fi
  fi
fi
export LUA55

probe() {
  local key tmp cc=${CC:-gcc}
  key=$(cat "$suite"/probe/*.c "$suite/tools/env.sh" | sha256sum | cut -c1-16)
  export PROBE_DIR=$suite/.build/probe-$key
  if [[ ! -d $PROBE_DIR ]]; then
    mkdir -p "$suite/.build"
    tmp=$(mktemp -d "$suite/.build/probe.XXXXXXXX")
    "$cc" -O2 -Wall -Wextra -shared -fPIC -o "$tmp/shim.so" "$suite/probe/shim.c" &&
      "$cc" -O2 -Wall -Wextra -shared -fPIC -o "$tmp/count.so" "$suite/probe/count.c" &&
      "$cc" -O2 -Wall -Wextra -o "$tmp/spawn" "$suite/probe/spawn.c" ||
      { rm -rf "$tmp"; echo 'Cannot build the helpers of bench/probe' >&2; return 2; }
    chmod 755 "$tmp"
    mv -T "$tmp" "$PROBE_DIR" 2>/dev/null || rm -rf "$tmp"   # (another agent was first)
  fi
}

repeatable() {
  local fixed='setarch -R '
  if ! setarch -R true 2>/dev/null; then   # some containers forbid it
    fixed=
    echo 'Address randomization stays on, so runs repeat less exactly' >&2
  fi
  printf "%senv LD_PRELOAD='%s'" "$fixed" "$PROBE_DIR/shim.so"
}
