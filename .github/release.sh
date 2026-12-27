#!/usr/bin/env bash
# .github/release.sh ARCH VERSION -- makes qlua-VERSION-linux-ARCH.tar.gz (amd64, arm64 or
# riscv64), tested.  It installs packages, so run it in a container of Debian forky, which
# has GCC 16.2 for all three (another machine's binaries are cross-compiled and emulated):
#   docker run --rm -v "$PWD:/src" -w /src debian:forky .github/release.sh riscv64 test
# The program is linked against glibc 2.31 (Debian 11), so it runs with that and all newer.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
GLIBC=2.31
ARCH=${1:-} VERSION=${2:-}
case "$ARCH" in
  amd64) CPU=x86_64 PKG=x86-64 ;;
  arm64) CPU=aarch64 PKG=aarch64 ;;
  riscv64) CPU=riscv64 PKG=riscv64 ;;
  *) sed -n 2,7p "$0"; exit 2 ;;
esac
[ -n "$VERSION" ] || { sed -n 2,7p "$0"; exit 2; }
X=$CPU-linux-gnu OLD=/opt/glibc-$GLIBC

apt-get update
apt-get install -y --no-install-recommends make gcc-16 libc6-dev gcc-16-$PKG-linux-gnu \
  "$([ "$(uname -m)" = $CPU ] && echo libc6-dev || echo qemu-user)"
# the old glibc, in a folder of its own
echo 'deb [signed-by=/usr/share/keyrings/debian-archive-keyring.pgp] http://archive.debian.org/debian bullseye main' \
  > /etc/apt/sources.list.d/bullseye.list
apt-get update
(cd /tmp && apt-get download {libc6,libc6-dev,linux-libc-dev}-$ARCH-cross/bullseye)
for p in /tmp/*-cross_*.deb; do dpkg-deb -x "$p" $OLD; done
L=$OLD/usr/$X/lib

# (not position-independent, as GCC makes it unless a distribution changes that: faster)
CC="$X-gcc-16 --sysroot=$OLD -isystem $OLD/usr/$X/include -B$L -L$L -fno-pie -no-pie"
$X-gcc-16 --version
make clean
make -j"$(nproc)" CC="$CC" HOSTCC=gcc-16 AR="$X-ar rc" RANLIB=$X-ranlib lua
$X-strip lua
new=$($X-objdump -T lua | grep -o 'GLIBC_[0-9.]*' | sort -uV | tail -n 1)
echo "needs $new"; [ "$(printf '%s\n' "$new" GLIBC_$GLIBC | sort -V | tail -n 1)" = GLIBC_$GLIBC ]
make -C testes/libs -B CC="$CC"  # (C modules, which the test loads)

# with the old glibc, and with this system's
if [ "$(uname -m)" = $CPU ]; then
  testes-jit/smoke.sh ./lua "$(echo $L/ld-linux-*.so.*)" --library-path $L
  testes-jit/smoke.sh ./lua
else testes-jit/smoke.sh ./lua qemu-$CPU -L $OLD/usr/$X; fi

D=qlua-$VERSION-linux-$ARCH
rm -rf "$D"; mkdir "$D"
cp lua "$D/qlua"; cp README.md DIFFERENCES.md "$D"
sed -n '/^\* Copyright (C)/,/^\*\*\*/p' lua.h | sed '$d; s/^\* \{0,1\}//' > "$D/LICENSE"
grep -q 'WITHOUT WARRANTY' "$D/LICENSE"
tar --owner=0 --group=0 -czf "$D.tar.gz" "$D"
rm -r "$D"
