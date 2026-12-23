#!/usr/bin/env bash
# Upload a folder that reassemble.sh made to the GitLab package registry: a
# release to <PACKAGE>/<ver>, a Windows kit to <PACKAGE>-windows/<n>, the WSL
# distro's native packages to <PACKAGE>-debs/<n>, static extras to
# <PACKAGE>-extras/<n>. Pods,
# boxes and windows/SETUP.ps1 install from there and nowhere else. Rerun it any
# time: what is already there, with the right sum, is skipped.
#   ./publish.sh DIR        needs GITLAB_TOKEN, or a glab login
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
die() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
dir="$(realpath "${1:?usage: publish.sh DIR}")"
[ -r "$here/local/ci.env" ] || die "no local/ci.env (see ci/ci.env.example)"
while IFS='=' read -r k v; do
    [[ "$k" =~ ^[A-Z_]+$ ]] && printf -v "$k" '%s' "$v"
done < "$here/local/ci.env"
token="${GITLAB_TOKEN:-$(glab auth token 2>/dev/null || true)}"
[ -n "$token" ] || die "set GITLAB_TOKEN (api scope)"
[ ! -r "$here/local/ca-bundle.crt" ] || export CURL_CA_BUNDLE="$here/local/ca-bundle.crt"
cd "$dir"
sha256sum -c --quiet SHA256SUMS || die "the folder is damaged: run reassemble.sh again"
if [ -f MANIFEST ]; then
    pkg="$PACKAGE" v="$(sed -n 's/^VERSION=//p' MANIFEST)" next="RELEASE"
elif kit="$(ls windows-*.tar 2>/dev/null | head -n 1)" && [ -n "$kit" ]; then
    pkg="$PACKAGE-windows" v="${kit#windows-}" v="${v%.tar}" next="windows/KIT"
elif debs="$(ls debs-*.tar 2>/dev/null | head -n 1)" && [ -n "$debs" ]; then
    pkg="$PACKAGE-debs" v="${debs#debs-}" v="${v%.tar}" next="DEBS"
elif extras="$(ls extras-*.tar.gz 2>/dev/null | head -n 1)" && [ -n "$extras" ]; then
    pkg="$PACKAGE-extras" v="${extras#extras-}" v="${v%.tar.gz}" next="EXTRAS"
else
    die "$dir is not a release (MANIFEST), a Windows kit (windows-N.tar), debs (debs-N.tar) or extras (extras-N.tar.gz)"
fi
# The token goes in a file curl reads, not on its command line.
cfg="$(mktemp)"
chmod 600 "$cfg"
printf 'header = "PRIVATE-TOKEN: %s"\n' "$token" > "$cfg"
trap ': > "$cfg"' EXIT
api() { curl -sS --fail-with-body --connect-timeout 20 -K "$cfg" "$@"; }
u="$GITLAB_API/projects/$PROJECT_ID"
listed() { # what the server holds of this version: NAME SHA256
    local id
    id="$(api "$u/packages?package_type=generic&package_name=$pkg&package_version=$v&per_page=100" \
        | jq -r --arg n "$pkg" --arg v "$v" '[.[] | select(.name == $n and .version == $v)][0].id // empty')" || return 1
    [ -z "$id" ] || api "$u/packages/$id/package_files?per_page=100" | jq -r '.[] | "\(.file_name) \(.file_sha256)"'
}
have="$(listed)" || die "cannot read the package list: check the token and local/ci.env"
# SHA256SUMS last: a package with it is a whole one.
for f in $(awk '{ print $2 }' SHA256SUMS) SHA256SUMS; do
    sum="$(sha256sum "$f" | cut -d' ' -f1)"
    if grep -qx "$f $sum" <<<"$have"; then echo "there     $f"; continue; fi
    if grep -q "^$f " <<<"$have"; then die "$f is already published for $v with other content: a release never changes"; fi
    printf 'uploading %s (%s)\n' "$f" "$(du -h "$f" | cut -f1)"
    api --retry 3 -o /dev/null --upload-file "$f" "$u/packages/generic/$pkg/$v/$f" || die "upload of $f failed"
done
have="$(listed)"
for f in $(awk '{ print $2 }' SHA256SUMS) SHA256SUMS; do
    grep -qx "$f $(sha256sum "$f" | cut -d' ' -f1)" <<<"$have" || die "$f did not arrive whole"
done
echo "published $pkg $v. Set $next to $v in the inner repo and push."
