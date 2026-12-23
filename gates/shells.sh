#!/usr/bin/env bash
# Runs INSIDE the pod: each shell, for real, in a terminal, on its first start.
# Clean start, starship's prompt, atuin history, zoxide, direnv, carapace.
set -uo pipefail
fails=0
ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; fails=$((fails + 1)); [ $# -lt 2 ] || printf '%s\n' "$2" | grep -v '^ *$' | tail -14 | sed 's/^/       /'; }
mkdir -p ~/env/inner ~/seen && cd ~ || exit 1
echo 'export FROM_ENVRC=loaded-by-direnv' > ~/env/.envrc
direnv allow ~/env
screen() { tmux -L sh capture-pane -p -S -200 -t "$1"; }
wait_for() { # pane pattern seconds
    for _ in $(seq 1 $(($3 * 4))); do screen "$1" | grep -qE -- "$2" && return 0; sleep 0.25; done
    return 1
}
typed() { tmux -L sh send-keys -t "$1" -l -- "$2"; sleep 0.3; tmux -L sh send-keys -t "$1" Enter; }
if [ "$(env -u BASH_EXECS_FISH timeout 20 bash -ilc "echo ic-ok" </dev/null 2>/dev/null)" = ic-ok ]; then ok "bash -ilc runs its command"; else bad "bash -ilc runs its command"; fi
tmux -L sh -f /dev/null new-session -d -x 150 -y 50 -s keep 'sleep 600'
for s in fish nu bash; do
    twentyy shell "$s"
    tmux -L sh new-session -d -x 150 -y 50 -s "$s" /opt/twentyy/repo/libexec/shell
    if wait_for "$s" '❯' 25; then ok "$s: starship prompt"; else bad "$s: starship prompt" "$(screen "$s")"; continue; fi
    if [ "$(screen "$s" | grep -c 'twentyy: [0-9]')" = 1 ]; then ok "$s: says where it is, once"; else bad "$s: says where it is, once" "$(screen "$s")"; fi
    sleep 1
    if screen "$s" | grep -iE 'warn|error|traceback|not found|unknown|fail'; then bad "$s: starts with no message" "$(screen "$s")"; else ok "$s: starts with no message"; fi
    case "$s" in fish) ind= ;; *) ind="$s" ;; esac
    if [ -z "$ind" ] || screen "$s" | grep -q "$ind.*❯"; then ok "$s: the prompt names it"; else bad "$s: the prompt names it" "$(screen "$s")"; fi
    typed "$s" "echo marker-$s-$((40 + 2))"
    if wait_for "$s" "^marker-$s-42" 10; then ok "$s: runs a command"; else bad "$s: runs a command" "$(screen "$s")"; fi
    sleep 1
    if ATUIN_SESSION=gate atuin history list --cmd-only 2>/dev/null | grep -q "marker-$s-42"; then ok "$s: atuin recorded it"; else bad "$s: atuin recorded it" "$(ATUIN_SESSION=gate atuin history list --cmd-only 2>&1 | tail -5; screen "$s")"; fi
    typed "$s" "cd env/inner"
    sleep 1
    case "$s" in nu) v='$env.FROM_ENVRC' ;; *) v='$FROM_ENVRC' ;; esac
    typed "$s" "echo $v"
    if wait_for "$s" '^loaded-by-direnv' 10; then ok "$s: direnv loaded .envrc"; else bad "$s: direnv loaded .envrc" "$(screen "$s")"; fi
    typed "$s" "cd ~"
    sleep 1
    typed "$s" "z inner"
    sleep 1
    typed "$s" "pwd"
    if wait_for "$s" '^/data/guy/twentyy/env/inner' 10; then ok "$s: zoxide jumped"; else bad "$s: zoxide jumped" "$(screen "$s")"; fi
    tmux -L sh send-keys -t "$s" -l 'glab mr chec'; sleep 0.5; tmux -L sh send-keys -t "$s" Tab
    if wait_for "$s" 'checkout' 8; then ok "$s: carapace completes glab"; else bad "$s: carapace completes glab" "$(screen "$s")"; fi
    tmux -L sh send-keys -t "$s" C-c; sleep 0.5
    tmux -L sh send-keys -t "$s" C-r; sleep 2
    if screen "$s" | grep -qiE 'atuin|GLOBAL|marker-'; then ok "$s: Ctrl-R opens atuin"; else bad "$s: Ctrl-R opens atuin" "$(screen "$s")"; fi
    if screen "$s" | grep -iE 'warning|traceback|(^| )error'; then bad "$s: no message all along" "$(screen "$s")"; else ok "$s: no message all along"; fi
    tmux -L sh kill-session -t "$s"
done
twentyy shell nu
tmux -L sh2 -f ~/.config/tmux/tmux.conf new-session -d -x 150 -y 50
sleep 3
if [ "$(tmux -L sh2 display -p '#{pane_current_command}')" = nu ]; then ok "tmux panes follow twentyy shell"; else bad "tmux panes follow twentyy shell" "$(tmux -L sh2 display -p '#{pane_current_command}')"; fi
tmux -L sh2 kill-server; tmux -L sh kill-server
echo
if [ $fails = 0 ]; then echo "shells: all passed"; else echo "shells: $fails failed"; exit 1; fi
