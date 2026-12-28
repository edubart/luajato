#!/usr/bin/env bash
# Optional counter build. No source or binaries from LuaJato required.
set -euo pipefail
archive=${1:-}
if [[ -n "$archive" ]]; then archive=$(realpath "$archive"); fi
cd "$(dirname "$0")/.."
suite=$PWD; source tools/env.sh
mkdir -p .build
tmp=$(mktemp -d .build/counter.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
if [[ -z "$archive" ]]; then
  archive="$tmp/lua-5.5.1.tar.gz"
  curl -fsSL --max-time 60 https://www.lua.org/ftp/lua-5.5.1.tar.gz -o "$archive"
fi
echo "1c4b4068d67061f2a2231ad2b5422e77acea1487ea9890f6320af614f4373dce  $archive" | sha256sum -c -
tar -xzf "$archive" -C "$tmp"
"$LUA55" diversity/instrument.lua "$tmp/lua-5.5.1"
make -C "$tmp/lua-5.5.1" -j"${JOBS:-4}" linux
mv "$tmp/lua-5.5.1/src/lua" .build/lua-counter
.build/lua-counter -v
