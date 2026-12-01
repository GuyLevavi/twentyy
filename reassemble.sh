#!/bin/sh
# Run INSIDE, where the parts landed. Checks every part, then rebuilds the
# release folder. Run it again after missing parts arrive.
#
#   sh reassemble.sh [OUT]     OUT defaults to ./release
#
# If something is missing it prints one short line to carry back by hand:
#   RESEND 3 17-19
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=${1:-$here/release}
cd "$here"
sum() { sha256sum "$1" | cut -d' ' -f1; }
want() { grep -F "  $1" PARTS.sha256 | grep "  $1\$" | cut -d' ' -f1; }
# The transfer may turn line ends into CRLF; the lists must not care.
if ! sha256sum -c --quiet SUMS >/dev/null 2>&1; then
    echo "the lists themselves are damaged: resend SUMS PARTS PARTS.sha256 PLAIN reassemble.sh" >&2
    exit 1
fi
mkdir -p "$out"
fail=0 miss=
while read -r name count fsum; do
    [ -n "$name" ] || continue
    i=0 bad=0
    list=
    while [ "$i" -lt "$count" ]; do
        p="$name.part$(printf %03d "$i")"
        w=$(want "$p")
        if [ -f "$p" ] && [ "$(sum "$p")" = "$w" ]; then
            :
        elif [ "$i" -eq 0 ] && [ -f "${p}b" ] && [ "$(sum "${p}b")" = "$w" ]; then
            p="${p}b"
        else
            [ -f "$p" ] && echo "damaged  $p" >&2 || echo "missing  $p" >&2
            bad=1 miss="$miss $i"
        fi
        list="$list $p"
        i=$((i + 1))
    done
    if [ "$bad" -ne 0 ]; then fail=1; continue; fi
    # shellcheck disable=SC2086 # names of ours, no spaces
    if [ -f "$out/$name" ] && [ "$(sum "$out/$name")" = "$fsum" ]; then
        echo "ok       $name (already there)"
    elif cat $list | base64 -d > "$out/$name.tmp" && [ "$(sum "$out/$name.tmp")" = "$fsum" ]; then
        mv "$out/$name.tmp" "$out/$name"
        echo "ok       $name"
    else
        echo "bad sum  $name, though every part is right: disk full?" >&2
        fail=1
    fi
done < PARTS
while read -r s f; do
    if [ -f "$f" ] && [ "$(sum "$f")" = "$s" ]; then cp "$f" "$out/"; echo "ok       $f"
    else echo "missing or damaged  $f" >&2; fail=1; fi
done < PLAIN
if [ "$fail" -ne 0 ]; then
    if [ -n "$miss" ]; then
        # 3 4 5 9 -> 3-5 9
        r='' a='' b=''
        for i in $miss; do
            if [ -n "$b" ] && [ "$i" -eq $((b + 1)) ]; then b=$i; continue; fi
            if [ -n "$a" ]; then if [ "$a" = "$b" ]; then r="$r $a"; else r="$r $a-$b"; fi; fi
            a=$i b=$i
        done
        if [ "$a" = "$b" ]; then r="$r $a"; else r="$r $a-$b"; fi
        echo "RESEND$r"
    fi
    echo "RESULT: not complete"
    exit 1
fi
echo "RESULT: ok -> $out"
