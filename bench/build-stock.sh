#!/usr/bin/env bash
# bench/build-stock.sh [--force] [ARCHIVE] -- unmodified Lua 5.5.1 as
# bench/.build/lua-stock: the reference of the tests and benchmarks, and the
# interpreter of the benchmark scripts. Built with its own makefile from the
# commit below, or without this repository's history from ARCHIVE or lua.org.
# It is what every measurement is compared with, so it must not change.
set -euo pipefail
STOCK_COMMIT=febad3d2

force=0
if [[ ${1:-} == --force ]]; then force=1; shift; fi
archive=${1:-}
if [[ $archive ]]; then archive=$(realpath "$archive"); fi
cd "$(dirname "$0")"
if [[ $force == 0 && ! $archive && -x .build/lua-stock ]]; then
  echo "stock: already built, use --force to rebuild" >&2; exit 0
fi
mkdir -p .build
src=$(mktemp -d .build/upstream.XXXXXXXX)
trap 'rm -rf "$src"' EXIT
if [[ ! $archive ]] && { git cat-file -e $STOCK_COMMIT 2>/dev/null || git fetch -q origin master 2>/dev/null; } &&
   git cat-file -e $STOCK_COMMIT 2>/dev/null; then
  git -C .. archive $STOCK_COMMIT | tar -x -C "$src"
  make -C "$src" -j"${JOBS:-$(nproc)}" >.build/lua-stock.log 2>&1 || { tail -30 .build/lua-stock.log >&2; exit 1; }
  bin=$src/lua
else
  if [[ ! $archive ]]; then
    archive=$src/lua-5.5.1.tar.gz
    curl -fsSL --max-time 60 https://www.lua.org/ftp/lua-5.5.1.tar.gz -o "$archive"
  fi
  echo "1c4b4068d67061f2a2231ad2b5422e77acea1487ea9890f6320af614f4373dce  $archive" | sha256sum -c - >&2
  tar -xzf "$archive" -C "$src"
  make -C "$src/lua-5.5.1" -j"${JOBS:-$(nproc)}" linux >.build/lua-stock.log 2>&1 || { tail -30 .build/lua-stock.log >&2; exit 1; }
  bin=$src/lua-5.5.1/src/lua
fi
mv "$bin" .build/lua-stock
.build/lua-stock -v
