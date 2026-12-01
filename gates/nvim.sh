#!/usr/bin/env bash
# Runs INSIDE the pod. LazyVim on its very first start: empty state, no
# network, a real terminal (tmux), under strace. Fails on any message at WARN
# or above, on any attempt to reach the network, and on any clone or download,
# including one that would have failed silently.
set -uo pipefail
W="$HOME/w"
mkdir -p "$W/sub"
cd "$W" || exit 1
git init -q . 2>/dev/null
printf '# Title\n\n| a | b |\n|---|---|\n| 1 | 2 |\n' > t.md
printf 'import os\nx = 1\ny = x + 1\nprint(y, os)\n' > t.py
printf 'def f(a, *b):\n    return a, b\n\n\nx: int = "s"\nprint(f(1), x)\n' > ugly.py
printf 'let x = 1\n$x + 1\n' > t.nu
printf 'a: 1\n' > t.yaml
printf '{"a": 1}\n' > t.json
printf 'a = 1\n' > t.toml
printf 'echo "$1"\n' > t.sh
printf 'local a = 1\nreturn a\n' > t.lua
printf 'needle_in_haystack\n' > sub/found.txt

export RESULT="$HOME/result" NVIM_LOG_FILE="$HOME/nvim.log" TERM=xterm-256color
: > "$RESULT"
[ -z "$(find "$HOME/.local/share/nvim" "$HOME/.local/state/nvim" -type f 2>/dev/null)" ] || { echo "state is not empty"; exit 1; }

tmux -f /dev/null new-session -d -x 160 -y 50 -s nv \
    "strace -f -qq -s 300 -e trace=connect,sendto,execve -o $HOME/strace nvim -c 'luafile /gates/nvim.lua' 2>$HOME/stderr"
for _ in $(seq 1 240); do
    grep -q '^RESULT' "$RESULT" && break
    tmux has-session -t nv 2>/dev/null || break
    sleep 1
done
tmux capture-pane -p -t nv > "$HOME/screen" 2>/dev/null
tmux kill-server 2>/dev/null
cat "$RESULT"
rc=0
if ! grep -q '^RESULT: ok' "$RESULT"; then
    rc=1
    echo "── screen"
    cat "$HOME/screen" 2>/dev/null
    tail -5 "$HOME/stderr"
fi

# Loopback is fine (debugpy); a resolver on loopback:53 is still a lookup.
net="$(grep -E 'AF_INET6?,' "$HOME/strace" \
    | grep -Ev 'inet_addr\("127\.[0-9.]+"\)|inet_pton\(AF_INET6, "::1"' || true)"
dns="$(grep -E 'AF_INET6?,' "$HOME/strace" | grep -E 'htons\(53\)' || true)"
if [ -n "$net$dns" ]; then
    rc=1
    echo "FAIL network attempts:"
    printf '%s\n%s\n' "$net" "$dns" | sort | uniq -c | sort -rn | head -10
else
    echo "ok   no network attempt by nvim or anything it started"
fi
dl="$(grep 'execve(' "$HOME/strace" | grep -v -e ENOENT -e '"--version"' \
    | grep -E '"(clone|fetch|pull|ls-remote)"|/(curl|wget|npm|pip[0-9.]*|cargo)"' || true)"
if [ -n "$dl" ]; then
    rc=1
    echo "FAIL downloads started:"
    printf '%s\n' "$dl" | head -10
else
    echo "ok   no clone, fetch, curl, npm or pip was started"
fi
exit $rc
