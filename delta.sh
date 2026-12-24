#!/usr/bin/env bash
# Run OUTSIDE, after release.sh. A release folder whose tar crosses as what
# changed since OLD, which inner already has:
#
#   ./delta.sh OLD NEW      e.g. ./delta.sh 0.2.0 0.3.0 -> dist/0.3.0-from-0.2.0{,-b64}
#
# dist/OLD and dist/NEW are release folders (reassemble.sh makes one from -b64).
# Inside, in what reassemble.sh made: sh apply.sh OLD_TAR_OR_FOLDER. Then it is
# NEW's release folder, and publish.sh takes it as usual.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
old="${1:?usage: delta.sh OLD NEW}" new="${2:?usage: delta.sh OLD NEW}"
src="dist/$new" out="dist/$new-from-$old"
[ -f "dist/$old/twentyy-$old.tar.gz" ] && [ -f "$src/twentyy-$new.tar.gz" ] || { echo "delta.sh: needs dist/$old and dist/$new" >&2; exit 1; }
[ ! -e "$out" ] || { echo "delta.sh: $out exists" >&2; exit 1; }
mkdir -p "$out.tmp"
for f in "$src"/*; do [ "$(basename "$f")" = "twentyy-$new.tar.gz" ] || cp -L "$f" "$out.tmp/"; done
py=python3; command -v python3 >/dev/null || py="nix run nixpkgs#python3 --"
$py delta.py make "dist/$old/twentyy-$old.tar.gz" "$src/twentyy-$new.tar.gz" "$out.tmp/twentyy-$new.delta"
cp delta.py "$out.tmp/"
cat > "$out.tmp/apply.sh" <<A
#!/bin/sh
# Inside: sh apply.sh OLD. OLD is the $old release folder or its twentyy-$old.tar.gz.
# Rebuilds twentyy-$new.tar.gz from it and the delta, checks it, and makes this
# folder the $new release.
set -eu
here=\$(cd "\$(dirname "\$0")" && pwd)
o="\${1:?usage: sh apply.sh OLD_RELEASE_FOLDER_OR_TAR}"
[ ! -d "\$o" ] || o="\$o/twentyy-$old.tar.gz"
o=\$(cd "\$(dirname "\$o")" && pwd)/\$(basename "\$o")
cd "\$here"
python3 delta.py apply "\$o" twentyy-$new.delta twentyy-$new.tar.gz
rm twentyy-$new.delta delta.py apply.sh
echo "release $new: \$here"
A
mv "$out.tmp" "$out"
./split.sh "$out" "$out-b64"
du -sh "$out-b64" "$src-b64" 2>/dev/null || true
