#!/usr/bin/env bash
# Runs on the HOST: real VS Code against a network-less pod, twice.
#   code-server   a headless browser, over a unix socket
#   desktop       VS Code 1.115.0 in Xvfb, Remote-SSH over `podman exec`
# In both, a probe extension in the pod asks VS Code what works.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
[ $# -gt 0 ] || set -- code-server desktop
. pod/lib.sh
rc=0
GATES="$PWD/gates"
nix eval --raw .#vscode-extension-ids 2>/dev/null > gates/vscode-extensions || exit 1

report() { # $1 pod
    podman "${EXEC[@]}" "$1" cat /data/guy/twentyy/probe.out 2>/dev/null || { echo "FAIL the probe never reported"; rc=1; return; }
    podman "${EXEC[@]}" "$1" grep -q '^RESULT: ok' /data/guy/twentyy/probe.out && return
    rc=1
    podman "${EXEC[@]}" "$1" bash -c 'find /data/guy/twentyy/.local/share/code-server/logs /data/guy/twentyy/.vscode-server/data/logs -iname "*pyright*" -o -iname "*ruff*" -o -iname "*jupyter*" 2>/dev/null | while read -r f; do [ -f "$f" ] || continue; echo "-- $f"; tail -25 "$f"; done; tail -15 /data/guy/twentyy/.local/share/code-server/logs/*/exthost*/remoteexthost.log 2>/dev/null; grep -h -i jupyter /data/guy/twentyy/.local/share/code-server/logs/*/exthost*/remoteexthost.log'
}
code_server() {
    local pod=twentyy-gate-cs run
    podman kill "$pod" >/dev/null 2>&1
    run="$RUN/gate-cs-$$"; mkdir -p "$run/res"
    podman run -d "${POD[@]}" --name "$pod" --tmpfs /data -v "$run:/sock" \
        -v "$GATES:/gates:ro" "$BASED" "${AS[@]}" bash -c \
        'bash /gates/vscode-seed.sh; e=~/.local/share/code-server/extensions; mkdir -p $e; cp -r /gates/vscode-probe $e/twentyy.probe-0.0.1
         (while [ ! -e ~/probe.out ]; do sleep 1; done; sleep 1; touch /sock/res/done) &
         export TWENTYY_LISTEN=unix:/sock/cs.sock TWENTYY_FOLDER=$HOME/w RUNAI_PROJECT=my-project RUNAI_JOB_NAME=guy-local
         exec /opt/twentyy/repo/libexec/vscode-launcher' >/dev/null
    bridge "$run/cs.sock" 8116 /twentyy-alive
    for _ in $(seq 60); do curl -sf -o /dev/null http://127.0.0.1:8116/my-project/guy-local/healthz && break; sleep 1; done
    gate_tools -c python3 -I gates/browser.py "http://127.0.0.1:8116/my-project/guy-local?folder=/data/guy/twentyy/w" "$run/res/done" "$run/res/code-server.png" 480
    unbridge
    report "$pod"
    podman kill "$pod" >/dev/null 2>&1
}
desktop() {
    local pod=twentyy-gate-ssh run="$RUN/gate-ssh"
    podman kill "$pod" >/dev/null 2>&1; mkdir -p "$run"
    start_ssh_pod "$pod" "$run" --tmpfs /data -v "$GATES:/gates:ro"
    podman "${EXEC[@]}" "$pod" bash -c 'export HOME=/data/guy/twentyy; bash /gates/vscode-seed.sh; e=~/.vscode-server/extensions; mkdir -p $e; cp -r /gates/vscode-probe $e/twentyy.probe-0.0.1'
    local data; data="$(mktemp -d)"
    client_settings "$data" "$run/ssh_config" "$pod"
    [ -x build-vscode/bin/code ] || nix build .#vscode-desktop -o build-vscode
    # Xvfb and nothing else: with a Wayland session it would open on your screen.
    gate_tools -c env -u WAYLAND_DISPLAY -u NIXOS_OZONE_WL -u XDG_SESSION_TYPE xvfb-run -a -s "-screen 0 1400x900x24" "$PWD/build-vscode/bin/code" --wait --ozone-platform=x11 --no-sandbox --disable-gpu \
        --user-data-dir "$data" --remote "ssh-remote+$pod" /data/guy/twentyy/w > "$run/code.log" 2>&1 &
    local ui=$!
    for _ in $(seq 1 480); do podman "${EXEC[@]}" "$pod" test -e /data/guy/twentyy/probe.out && break; kill -0 "$ui" 2>/dev/null || break; sleep 1; done
    report "$pod"
    # Close the client, and only then let xvfb-run take its screen down.
    # Asked to quit it waits for the remote. Not xvfb-run, whose arguments name it too.
    pkill -KILL -f -- "lib/vscode/code .*$data" 2>/dev/null
    for _ in $(seq 20); do kill -0 "$ui" 2>/dev/null || break; sleep 1; done
    kill "$ui" 2>/dev/null
    if pgrep -f -- "$data" >/dev/null; then echo "FAIL VS Code is still running"; rc=1; else echo "ok   VS Code is closed"; fi
    podman kill "$pod" >/dev/null 2>&1
    [ $rc = 0 ] || { tail -5 "$run/code.log"; find "$data/logs" -name '*Remote*SSH*.log' -exec tail -25 {} + 2>/dev/null; }
}
for g; do
    echo "── $g"
    case "$g" in code-server) code_server ;; desktop) desktop ;; esac
done
exit $rc
