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
# From the package registry, with podman's debs; it links at the end.
~/twentyy/libexec/update "$(cat ~/twentyy/RELEASE)"
# A login shell must find the tools: that is what a terminal starts.
bash -lc 'nvim --version' </dev/null | head -n 1
