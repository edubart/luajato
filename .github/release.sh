#!/usr/bin/env bash
# .github/release.sh TARGET VERSION -- makes qlua-VERSION-TARGET.tar.gz (.zip), tested.
#   linux-amd64, linux-arm64, linux-riscv64, windows-amd64: installs packages, so run it in a
#     container of Debian forky, which has GCC 16.2 for all of them.  What this machine cannot
#     run is tested with qemu or wine:
#     docker run --rm -v "$PWD:/src" -w /src debian:forky .github/release.sh windows-amd64 test
#   macos-arm64: on such a Mac, with Apple's compiler; the interpreter only
# The programs for Linux are linked against glibc 2.31 (Debian 11): they run with that and newer.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
GLIBC=2.31
TARGET=${1:-} VERSION=${2:-} CPU= PKG= NOJIT= RUN=()
case "$TARGET" in
  linux-amd64) CPU=x86_64 PKG=x86-64 ;;
  linux-arm64) CPU=aarch64 PKG=aarch64 ;;
  linux-riscv64) CPU=riscv64 PKG=riscv64 ;;
  windows-amd64|macos-arm64) ;;
  *) sed -n 2,9p "$0"; exit 2 ;;
esac
[ -n "$VERSION" ] || { sed -n 2,9p "$0"; exit 2; }
D=qlua-$VERSION-$TARGET
rm -rf "$D"; mkdir -p "$D/include" "$D/lib"
install() { apt-get update; apt-get install -y --no-install-recommends make gcc-16 libc6-dev "$@"; }

# The program goes to $D/, the libraries to $D/lib.  CC: for programs that use them.
# SO: a C module; SHARED: flags to link one, and a program with the shared library
case "$TARGET" in
linux-*)
  X=$CPU-linux-gnu OLD=/opt/glibc-$GLIBC ARCH=${TARGET#linux-}
  install gcc-16-$PKG-linux-gnu $([ "$(uname -m)" = $CPU ] || echo qemu-user)
  # the old glibc, in a folder of its own
  echo 'deb [signed-by=/usr/share/keyrings/debian-archive-keyring.pgp] http://archive.debian.org/debian bullseye main' \
    > /etc/apt/sources.list.d/bullseye.list
  apt-get update
  (cd /tmp && apt-get download {libc6,libc6-dev,linux-libc-dev}-$ARCH-cross/bullseye)
  for p in /tmp/*-cross_*.deb; do dpkg-deb -x "$p" $OLD; done
  L=$OLD/usr/$X/lib
  CC="$X-gcc-16 --sysroot=$OLD -isystem $OLD/usr/$X/include -B$L -L$L"
  $CC --version
  build() { make -j"$(nproc)" HOSTCC=gcc-16 AR="$X-ar rc" RANLIB=$X-ranlib "$@"; }
  make clean
  # (not position-independent, as GCC makes it unless a distribution changes that: faster)
  build CC="$CC -fno-pie -no-pie" lua
  $X-strip -o "$D/qlua" lua
  # (the libraries are, for programs of any kind; the stencils stay the same.  glibc 2.31 for
  # riscv64 finds __riscv_flush_icache only for calls by a PLT: else there is no JIT with it)
  find . -maxdepth 1 -name '*.o' ! -name 'ljit_s_*' -delete; rm liblua.a
  build CC="$CC" MYCFLAGS='-std=c99 -DLUA_USE_LINUX -fPIC'"$([ $CPU != riscv64 ] || echo ' -fplt')" liblua.a
  cp liblua.a "$D/lib"
  $CC -shared -Wl,-soname,liblua.so -o "$D/lib/liblua.so" \
    -Wl,--whole-archive liblua.a -Wl,--no-whole-archive -lm -ldl
  $X-strip --strip-unneeded "$D/lib/liblua.so"
  for f in "$D/qlua" "$D/lib/liblua.so"; do
    new=$($X-objdump -T "$f" | grep -o 'GLIBC_[0-9.]*' | sort -uV | tail -n 1)
    echo "$f needs $new"; [ "$(printf '%s\n' "$new" GLIBC_$GLIBC | sort -V | tail -n 1)" = GLIBC_$GLIBC ]
  done
  EXE= SO=.so STATIC=(-lm -ldl) MODULE=(-shared -fPIC) SHARED=("$D/lib/liblua.so" "-Wl,-rpath,$PWD/$D/lib")
  [ "$(uname -m)" = $CPU ] || RUN=(qemu-$CPU -L $OLD/usr/$X)
  ;;
windows-amd64)
  X=x86_64-w64-mingw32 DLL=lua55
  install gcc-mingw-w64-x86-64-posix wine wine64 zip
  CC=$X-gcc-posix
  $CC --version
  make clean
  make -j"$(nproc)" CC=$CC HOSTCC=gcc-16 AR="$X-ar rc" RANLIB=$X-ranlib
  cp liblua.a "$D/lib"
  # C modules for Windows use the Lua in lua55.dll, so the program has to be the same one
  { echo EXPORTS; $X-nm -g --defined-only liblua.a | tr -d '\r' |
      sed -nE 's/^[0-9a-f]+ T ((lua|luaL)_[A-Za-z_]+|luaopen_[a-z0-9]+|lrp_newstate)$/  \1/p' | sort -u; } > $DLL.def
  $CC -shared -static-libgcc -o "$D/$DLL.dll" $DLL.def -Wl,--whole-archive liblua.a -Wl,--no-whole-archive \
    -Wl,--out-implib,"$D/lib/lib$DLL.dll.a"
  $CC -static-libgcc -o "$D/qlua.exe" lua.o "$D/lib/lib$DLL.dll.a"
  $X-strip "$D/qlua.exe" "$D/$DLL.dll"; rm $DLL.def
  EXE=.exe SO=.dll STATIC=() MODULE=(-shared "$D/lib/lib$DLL.dll.a") SHARED=("$D/lib/lib$DLL.dll.a")
  export WINEPREFIX=/tmp/wine WINEDEBUG=-all WINEPATH="Z:${PWD//\//\\}\\$D"
  mkdir -p $WINEPREFIX; wineserver -p; wineboot -i  # (the server stays, else each program starts it)
  RUN=(wine)
  ;;
macos-arm64)
  export MACOSX_DEPLOYMENT_TARGET=11.0
  CC=cc NOJIT=--no-jit
  $CC --version
  make clean
  make -j"$(sysctl -n hw.ncpu)" CC=$CC JIT=0
  cp lua "$D/qlua"; cp liblua.a "$D/lib"
  $CC -dynamiclib -install_name @rpath/liblua.dylib -o "$D/lib/liblua.dylib" -Wl,-force_load,liblua.a
  strip -x "$D/qlua" "$D/lib/liblua.dylib"; codesign -f -s - "$D/qlua" "$D/lib/liblua.dylib"
  EXE= SO=.so STATIC=() MODULE=(-bundle -undefined dynamic_lookup) SHARED=("$D/lib/liblua.dylib" "-Wl,-rpath,$PWD/$D/lib")
  ;;
esac

for f in lua.h luaconf.h lauxlib.h lualib.h; do cp $f "$D/include"; done
cp README.md DIFFERENCES.md "$D"
sed -n '/^\* Copyright (C)/,/^\*\*\*/p' lua.h | sed -e '$d' -e 's/^\* //' -e 's/^\*$//' > "$D/LICENSE"
grep -q 'WITHOUT WARRANTY' "$D/LICENSE"

# ------------------------------------------------------------------ tests
run() { ${RUN[@]+"${RUN[@]}"} "$@" | tr -d '\r'; }
testes-jit/smoke.sh $NOJIT "$D/qlua$EXE" ${RUN[@]+"${RUN[@]}"}
if [ "${RUN[0]:-}" = "" ] && [ -n "$CPU" ]; then  # (that was with this system's glibc)
  testes-jit/smoke.sh "$D/qlua" "$(echo $L/ld-linux-*.so.*)" --library-path $L
fi
# a C program with each library, and a C module in the program
T=$(mktemp -d "$PWD/tmp.XXXXXX"); trap 'rm -rf "$T"' EXIT
cat > "$T/host.c" <<'C'
#include <stdio.h>
#include "lua.h"
#include "lualib.h"
#include "lauxlib.h"
int main (void) {
  lua_State *L = luaL_newstate();
  luaL_openlibs(L);
  if (luaL_dostring(L, "local s = 0; for i = 1, 1e6 do s = s + i end; return s")) return 1;
  printf("%s sum %lld\n", LUA_VERSION, (long long)lua_tointeger(L, -1));
  lua_close(L);
  return 0;
}
C
cat > "$T/mod.c" <<'C'
#include "lua.h"
#include "lauxlib.h"
static int twice (lua_State *L) {
  lua_pushinteger(L, 2 * luaL_checkinteger(L, 1));
  return 1;
}
#if defined(_WIN32)
__declspec(dllexport)
#endif
int luaopen_mod (lua_State *L) {
  lua_pushcfunction(L, twice);
  return 1;
}
C
$CC -O2 -I"$D/include" "$T/host.c" "$D/lib/liblua.a" ${STATIC[@]+"${STATIC[@]}"} -o "$T/static$EXE"
$CC -O2 -I"$D/include" "$T/host.c" "${SHARED[@]}" -o "$T/shared$EXE"
$CC -O2 -I"$D/include" "$T/mod.c" "${MODULE[@]}" -o "$T/mod$SO"
for h in static shared; do
  LUA_JIT_STATS=1 run "$T/$h$EXE" > "$T/log" 2>&1
  grep '^Lua 5.* sum 500000500000$' "$T/log"
  [ -n "$NOJIT" ] || grep -q '^\[jit\] tier2: compiled loop' "$T/log"
  echo "PASS library: $h"
done
(cd "$T" && LUA_CPATH="./?$SO" run "$OLDPWD/$D/qlua$EXE" -e 'print(require"mod"(21))') | grep -x 42
echo "PASS module"

if [ $TARGET = windows-amd64 ]; then rm -f "$D.zip"; zip -qr "$D.zip" "$D"
else tar -czf "$D.tar.gz" "$D"; fi
rm -r "$D"
