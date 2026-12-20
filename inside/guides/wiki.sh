#!/usr/bin/env bash
# Copy guides/ into this project's GitLab wiki. README.md becomes the wiki's home
# and links lose their .md, which the wiki would take for a raw file. Pages not in
# guides/ are left alone. Run it from a clone; steps and CI in wiki.md.
#   guides/wiki.sh [-n]     -n: show what would change, push nothing
set -euo pipefail
HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
die() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
dry=0
[ "${1:-}" != -n ] || dry=1
if [ -z "${WIKI_URL:-}" ]; then
    origin="$(git -C "$HERE" remote get-url origin 2>/dev/null)" || die "not a clone: run it in ~/twentyy, not a pod's /opt/twentyy/repo"
    WIKI_URL="${origin%.git}.wiki.git"
fi
w="$(mktemp -d)"
trap 'rm -rf "$w"' EXIT
git clone -q --depth 1 "$WIKI_URL" "$w" 2>/dev/null \
    || die "cannot clone the wiki (${WIKI_URL#*@}): is it on, with a first page? See guides/wiki.md"
for f in "$HERE"/*.md; do
    n="$(basename "$f" .md)"
    [ "$n" != README ] || n=home
    # The first "# " line becomes the page title, which the wiki shows above the page.
    sed -E -e 's/\]\(([A-Za-z0-9_-]+)\.md(#[^)]*)?\)/](\1\2)/g' -e 's/\]\(README(#[^)]*)?\)/](home\1)/g' "$f" \
        | awk '!t && /^# / { print "---"; print "title: \"" substr($0, 3) "\""; print "---"; t = 1; next } { print }' > "$w/$n.md"
done
cd "$w"
git add -A
if git diff --cached --quiet; then echo "wiki is up to date"; exit 0; fi
git diff --cached --stat
[ $dry = 0 ] || exit 0
# CI has no git identity.
git -c user.name="$(git config user.name || echo 'twentyy guides')" \
    -c user.email="$(git config user.email || echo guides@localhost)" \
    commit -qm "guides from twentyy $(git -C "$HERE" rev-parse --short HEAD 2>/dev/null || echo '')"
git push -q origin HEAD
echo "wiki updated"
