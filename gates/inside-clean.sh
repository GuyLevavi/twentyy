#!/usr/bin/env bash
# inside/ becomes the inner repo, and inner never sees Nix.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
bad="$(find inside \( -name '*.nix' -o -name 'flake.*' \) -print; grep -rnI '/nix/store' inside || true)"
[ -z "$bad" ] || { printf 'inside/ is not clean of Nix:\n%s\n' "$bad" >&2; exit 1; }
for f in inside/bin/twentyy inside/bin/git-credential-twentyy inside/libexec/{link,doctor,entrypoint,opencode,agent,agent-env.sh,pids,vscode-launcher,update,import,shell,greet,sqlit,sshd-inetd,tmux-status,limits.sh} pod.sh gates/*.sh; do
    bash -n "$f"
done
echo "inside/ is clean"
