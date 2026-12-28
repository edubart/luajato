#!/usr/bin/env bash
# testes-jit/mutpoints.sh -- the mutation points (mutate.sh) are in no source
# file, but in mutate.patch, which only the test build 'mutate' (gate.sh) has.
#   mutpoints.sh on DIR    adds them to the copy of the sources in DIR
#   mutpoints.sh fit       do they fit the sources?  (a step of check.sh)
#   mutpoints.sh save DIR  writes mutate.patch anew: what DIR has more than the
#                          sources.  To add a point: a copy, 'on', edit, 'save'.
# When a source changes next to a point, 'on' names the file whose points do not
# fit any more; what 'patch' could not place is in DIR/FILE.rej.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); SRC=$(cd "$HERE/.." && pwd)
P=$HERE/mutate.patch
case "${1:-} ${2:+DIR}" in
  "on DIR") patch -d "$2" -p1 -F0 -s --no-backup-if-mismatch < "$P" ;;
  "fit ") patch -d "$SRC" -p1 -F0 -s --dry-run < "$P" && echo "mutpoints: all fit" ;;
  "save DIR")
    d=$(cd "$2" && pwd) || exit 2
    cd "$SRC" && for f in $( { git ls-files -- 'l*.c' 'l*.h' ljitgen.lua makefile; echo ljit_r_mutate.c; } | sort -u); do
      [ -e "$d/$f" ] && diff -U1 -N --label "a/$f" --label "b/$f" "$f" "$d/$f"
    done > "$P"; grep -c '^@@' "$P" ;;
  *) sed -n 2,11p "$0"; exit 2 ;;
esac
