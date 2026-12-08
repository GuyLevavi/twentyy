#!/usr/bin/env bash
# Run OUTSIDE. A release folder, as text that crosses the gap.
#
#   ./split.sh SRC OUT [PART_MIB]         OUT must not exist; parts are 20 MiB
#   ./split.sh --only "3 17-19" SRC OUT   the named parts again, after inner's
#                                         reassemble.sh said what it misses
#
# The transfer may drop a big file whatever its type, so every file over 1 MiB
# becomes base64 parts <file>.part000, 001, ... The first is sent twice (also
# as .part000b), because a first part is the one most often lost.
set -euo pipefail
only=
if [ "${1:-}" = --only ]; then only="$2"; shift 2; fi
[ $# -ge 2 ] || { sed -n '4,8p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
src="$(realpath "$1")" out="$2" bytes=$((${3:-20} * 1048576))
[ ! -e "$out" ] || { echo "split.sh: $out already exists" >&2; exit 1; }
mkdir -p "$out"
out="$(realpath "$out")"
: > "$out/PARTS"
: > "$out/PLAIN"
cd "$src"
for f in *; do
    [ -f "$f" ] || continue
    if [ "$(stat -Lc %s "$f")" -le 1048576 ]; then
        cp -L "$f" "$out/"
        sha256sum "$f" >> "$out/PLAIN"
        continue
    fi
    (cd "$out" && base64 -w 76 "$src/$f" | split -b "$bytes" -d -a 3 - "$f.part")
    cp "$out/$f.part000" "$out/$f.part000b"
    n="$(cd "$out" && ls "$f".part[0-9][0-9][0-9] | wc -l)"
    printf '%s %s %s\n' "$f" "$n" "$(sha256sum "$f" | cut -d' ' -f1)" >> "$out/PARTS"
done
cd "$out"
: > PARTS.sha256
for p in *.part[0-9][0-9][0-9]; do [ ! -e "$p" ] || sha256sum -- "$p" >> PARTS.sha256; done
cp "$here/reassemble.sh" .
sha256sum reassemble.sh PARTS PARTS.sha256 PLAIN > SUMS
if [ -n "$only" ]; then
    want=" "
    for r in $only; do for i in $(seq "${r%-*}" "${r#*-}"); do want="$want$(printf %03d "$i") "; done; done
    mkdir resend
    while read -r f n _; do
        for i in $(seq 0 $((n - 1))); do
            p="$(printf %03d "$i")"
            case "$want" in *" $p "*) mv "$f.part$p" resend/ ;; esac
        done
    done < PARTS
    echo "send the $(ls resend | wc -l) files in $out/resend"
    exit
fi
echo "$(ls | wc -l) files, $(du -sh . | cut -f1), in $out"
