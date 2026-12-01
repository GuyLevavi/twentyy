#!/usr/bin/env bash
# Runs in the distro as the user: user-setup.sh RELEASE_DIR. Safe to run again.
set -euo pipefail
export PATH="/opt/twentyy/current/bin:/usr/local/bin:/usr/bin:/bin"
rel="$1" ca=/usr/local/share/ca-certificates/twentyy.crt
cd
if [ ! -d ~/twentyy ]; then
    git clone -q -b inner-main "$rel/inside.bundle" ~/twentyy
fi
if [ -r "$ca" ] && [ ! -e ~/twentyy/local/ca-bundle.crt ]; then
    mkdir -p ~/twentyy/local
    cp "$ca" ~/twentyy/local/ca-bundle.crt
fi
~/twentyy/bin/twentyy link
# A login shell must find the tools: that is what a terminal starts.
bash -lic 'nvim --version' </dev/null 2>/dev/null | head -n 1
