#!/usr/bin/env bash
# Run OUTSIDE. A folder, as text that crosses the gap.
#
#   ./split.sh SRC OUT                  OUT must not exist
#   ./split.sh --only "F 3 17-19" SRC OUT   just those parts of file F, after
#                                       inner's reassemble.sh asked for them
#
# Every file becomes parts F.000of012 ...: 15 MiB of it, gzipped on its own
# (so gzip's CRC names a damaged part), as base64. The first part also goes
# as .000of012b, because a first part is the one most often lost.
set -euo pipefail
only=
if [ "${1:-}" = --only ]; then only="$2"; shift 2; fi
[ $# -eq 2 ] || { sed -n '4,6p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
src="$(realpath "$1")" out="$2"
[ ! -e "$out" ] || { echo "split.sh: $out already exists" >&2; exit 1; }
mkdir -p "$out"
want() { # FILE INDEX: is this part asked for?
    [ -n "$only" ] || return 0
    set -- "$1" "$2" $only
    [ "$1" = "$3" ] || return 1
    local i="$2" r
    shift 3
    for r in "$@"; do [ "$i" -ge "${r%-*}" ] && [ "$i" -le "${r#*-}" ] && return 0; done
    return 1
}
: > "$out/FILES"
for f in "$src"/*; do
    [ -f "$f" ] || continue
    name="${f##*/}"
    n=$(( ($(stat -Lc %s "$f") + 15728639) / 15728640 )) && [ "$n" -gt 0 ] || n=1
    echo "$name $n" >> "$out/FILES"
    for ((i = 0; i < n; i++)); do
        want "$name" "$i" || continue
        p="$out/$name.$(printf '%03dof%03d' "$i" "$n")"
        dd if="$f" bs=15728640 skip="$i" count=1 status=none | gzip -1 -n | base64 -w 76 > "$p"
        [ "$i" -gt 0 ] || cp "$p" "${p}b"
    done
done
cp "$here/reassemble.sh" "$out/"
echo "$(ls "$out" | wc -l) files, $(du -sh "$out" | cut -f1), in $out"
