#!/bin/sh
# Run INSIDE, where the parts landed. Checks every part, then rebuilds the
# folder. Run it again after missing parts arrive.
#
#   sh reassemble.sh [OUT]     OUT defaults to ./release
#
# If something is missing or damaged it prints a line per file to carry back:
#   RESEND twentyy-0.2.0.tar.gz 3 17-19
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=${1:-$here/release}
cd "$here"
[ -f FILES ] || { echo "no FILES here: resend FILES and reassemble.sh" >&2; exit 1; }
ok() { [ -f "$1" ] && base64 -di < "$1" 2>/dev/null | gzip -t 2>/dev/null; }
mkdir -p "$out"
fail=0
# CRLF from the transfer: base64 -i skips the \r, and so must read.
tr -d '\r' < FILES > "$out/.files"
while read -r name n; do
    [ -n "$name" ] || continue
    i=0 list='' miss=''
    while [ "$i" -lt "$n" ]; do
        p=$(printf '%s.%03dof%03d' "$name" "$i" "$n")
        if ok "$p"; then list="$list $p"
        elif [ "$i" -eq 0 ] && ok "${p}b"; then list="$list ${p}b"
        else
            if [ -f "$p" ]; then echo "damaged  $p" >&2; else echo "missing  $p" >&2; fi
            miss="$miss $i"
        fi
        i=$((i + 1))
    done
    if [ -n "$miss" ]; then
        # 3 4 5 9 -> 3-5 9
        r='' a='' b=''
        for i in $miss; do
            if [ -n "$b" ] && [ "$i" -eq $((b + 1)) ]; then b=$i; continue; fi
            if [ -n "$a" ]; then if [ "$a" = "$b" ]; then r="$r $a"; else r="$r $a-$b"; fi; fi
            a=$i b=$i
        done
        if [ "$a" = "$b" ]; then r="$r $a"; else r="$r $a-$b"; fi
        echo "RESEND $name$r"
        fail=1
        continue
    fi
    # shellcheck disable=SC2086 # names of ours, no spaces
    if (for p in $list; do base64 -di < "$p" | gzip -dc || exit 1; done) > "$out/$name.tmp"; then
        mv "$out/$name.tmp" "$out/$name"
        echo "ok       $name"
    else
        echo "could not write $name: disk full?" >&2
        fail=1
    fi
done < "$out/.files"
rm -f "$out/.files"
[ "$fail" -eq 0 ] || { echo "RESULT: not complete"; exit 1; }
chmod +x "$out/install.sh" "$out/crane" 2>/dev/null || true
echo "RESULT: ok -> $out"
