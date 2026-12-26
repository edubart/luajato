#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
if (( $# > 1 )); then echo 'usage: sessions/run.sh [output-directory]' >&2; exit 2; fi
export SESSION_CALLER="$PWD"
cd "$(dirname "$0")/.."
suite=$PWD; source tools/env.sh
out=${1:-.build/sessions}
if (( $# == 1 )) && [[ $out != /* ]]; then out="$SESSION_CALLER/$out"; fi
mkdir -p "$out"
exec "$LUA55" sessions/run.lua "$out"
