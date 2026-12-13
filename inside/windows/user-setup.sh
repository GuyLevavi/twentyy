#!/usr/bin/env bash
# Runs in the distro as the user: user-setup.sh SRC [ORIGIN]. SRC is the Windows
# clone (or a carried inside.bundle), ORIGIN its GitLab address. Safe to run again.
set -euo pipefail
export PATH="/opt/twentyy/current/bin:/usr/local/bin:/usr/bin:/bin"
src="$1" origin="${2:-}" ca=/usr/local/share/ca-certificates/twentyy.crt
cd
if [ ! -d ~/twentyy/.git ]; then
    if [ -f "$src" ]; then # a bundle has no HEAD: take its one branch
        b="$(git bundle list-heads "$src" | sed -n 's|.* refs/heads/||p' | head -n 1)"
        git clone -q -b "$b" "$src" ~/twentyy
    else
        # Files under /mnt/c are not ours, and git will not read a repo it does not own.
        git -c safe.directory='*' clone -q "$src" ~/twentyy
    fi
    [ -z "$origin" ] || git -C ~/twentyy remote set-url origin "$origin"
fi
if [ -r "$ca" ] && [ ! -e ~/twentyy/local/ca-bundle.crt ]; then
    mkdir -p ~/twentyy/local
    cp "$ca" ~/twentyy/local/ca-bundle.crt
fi
v="$(cat ~/twentyy/RELEASE)"
if [ "$(readlink /opt/twentyy/current 2>/dev/null)" = "releases/$v" ]; then
    ~/twentyy/bin/twentyy link
else
    # From the package registry; it links at the end.
    ~/twentyy/libexec/update "$v"
fi
# podman and the rest that has to be native (WSL only, from the registry).
~/twentyy/libexec/debs || echo "twentyy debs failed: podman is missing; run it again later" >&2
~/twentyy/libexec/extras || echo "twentyy extras failed: no mc or s5cmd; run it again later" >&2
# A login shell must find the tools: that is what a terminal starts.
bash -lc 'nvim --version' </dev/null | head -n 1
