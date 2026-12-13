#!/usr/bin/env bash
# Run OUTSIDE. Cut release VERSION: build, every gate, then dist/VERSION/ and,
# as it crosses, dist/VERSION-b64/. Nothing is written unless the gates pass.
#
#   ./release.sh                 the whole thing
#   ./release.sh --gates-passed  reuse build-run/gates.ok of this very commit
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
v="$(cat VERSION)" rev="$(git rev-parse HEAD)"
die() { echo "release.sh: $*" >&2; exit 1; }
[ -z "$(git status --porcelain)" ] || die "uncommitted changes"
[ "$(cat inside/RELEASE)" = "$v" ] || die "inside/RELEASE is not $v"
[ ! -e "dist/$v" ] || die "dist/$v exists: raise VERSION, a release is never changed"
grep -q "^## $v\$" NOTES.md || die "NOTES.md has no \"## $v\" section"

./pod.sh build
if [ "${1:-}" = --gates-passed ]; then
    [ "$(cat build-run/gates.ok 2>/dev/null)" = "$rev" ] || die "the gates have not passed on $rev"
else
    ./pod.sh test
    echo "$rev" > build-run/gates.ok
fi

out="dist/$v"
mkdir -p "$out.tmp"
cp -fL --reflink=auto build-tar "$out.tmp/twentyy-$v.tar.gz"
chmod 644 "$out.tmp/twentyy-$v.tar.gz"
# The inner repo: inside/ alone, with its own history. subtree split gives the
# same commits every time, so inner's `git pull` always fast-forwards.
inner="$(git subtree split -q --prefix=inside HEAD)"
# Inner's branch is main; ours is taken, so the bundle is cut from a scratch repo.
b="$(mktemp -d)"
git init -q --bare "$b"
git -C "$b" fetch -q "$PWD" "$inner:refs/heads/main"
git -C "$b" bundle create -q "$PWD/$out.tmp/inside.bundle" main
rm -rf "$b"
cat > "$out.tmp/MANIFEST" <<M
VERSION=$v
SOURCE_REV=$rev
INSIDE_REV=$inner
NIXPKGS_REV=$(jq -r .nodes.nixpkgs.locked.rev flake.lock)
VSCODE=$(sed -n 's/^  version = "\(.*\)";/\1/p' nix/vscode.nix | head -1)
TAR_SHA256=$(gzip -dc build-tar | sha256sum | cut -d' ' -f1)
STORE_PATHS=$(nix build .#tarball.closure --no-link --print-out-paths | sed 's|$|/store-paths|' | xargs wc -l | cut -d' ' -f1)
M
awk -v v="## $v" '$0 == v {p=1} /^## / && $0 != v {p=0} p' NOTES.md > "$out.tmp/NOTES.md"
cp inside/libexec/update "$out.tmp/install.sh"
cp "$(nix build .#crane --no-link --print-out-paths | grep -v -- -man | head -1)/bin/crane" "$out.tmp/crane"
chmod 755 "$out.tmp/crane"
(cd "$out.tmp" && sha256sum -- * > ../SHA256SUMS.tmp && mv ../SHA256SUMS.tmp SHA256SUMS)
mv "$out.tmp" "$out"
./split.sh "$out" "$out-b64"
{ ./gates/release.sh "$out" && ./gates/ci.sh "$out"; } || die "the release folder failed its own gate: do not carry it"
echo "release $v: $out, and $out-b64 to carry"
