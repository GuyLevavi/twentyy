#!/usr/bin/env bash
# Runs INSIDE the pod: the vscode launcher behind a path, and what it survives.
set -uo pipefail
fails=0
ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; fails=$((fails + 1)); [ $# -lt 2 ] || printf '%s\n' "$2" | tail -6 | sed 's/^/       /'; }
eq() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "got: $2, want: $3"; fi; }
L=/opt/twentyy/repo/libexec/vscode-launcher
h=http://127.0.0.1:8080
up() { for _ in $(seq 120); do curl -sf -o /dev/null "$1" && return 0; sleep 0.25; done; return 1; }
code() { curl -s -o /dev/null -w "%{http_code} %{redirect_url}" "$@"; }
export RUNAI_PROJECT=my-project RUNAI_JOB_NAME=guy-ws TWENTYY_RUN_DIR=/tmp/r1
$L > /tmp/l1 2>&1 &
pid=$!
up $h/my-project/guy-ws/healthz && ok "up behind /<project>/<job>/" || bad "up behind /<project>/<job>/" "$(cat /tmp/l1 /tmp/r1/*.log)"
eq "no slash: sent to the slash, on the same host" "$(code $h/my-project/guy-ws)" "301 $h/my-project/guy-ws/"
eq "and the redirect is relative, so it works behind a gateway" "$(curl -si $h/my-project/guy-ws | tr -d '\r' | sed -n 's/^Location: //p')" "/my-project/guy-ws/"
eq "another prefix is not served" "$(code $h/other/guy-ws/ | cut -c1-3)" 404
p="$(curl -sL "$h/my-project/guy-ws/?folder=/tmp")"
grep -q 'workbench' <<<"$p" && ok "the page is VS Code" || bad "the page is VS Code" "$p"
# A websocket with the gateway's Origin must pass code-server's origin check.
ws() { curl -s --max-time 3 -o /dev/null -w '%{http_code}' -H 'Connection: Upgrade' -H 'Upgrade: websocket' -H 'Sec-WebSocket-Version: 13' -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' "$@"; }
eq "websocket through a gateway (Host is the outside name)" "$(ws -H 'Host: runai.example' -H 'Origin: https://runai.example' "$h/my-project/guy-ws/stable-x?reconnectionToken=1")" 101
eq "websocket where the gateway says so in X-Forwarded-Host" "$(ws -H 'Host: 10.0.0.1:8080' -H 'X-Forwarded-Host: runai.example' -H 'Origin: https://runai.example' "$h/my-project/guy-ws/stable-x?reconnectionToken=1")" 101
eq "another site's websocket is refused" "$(ws -H 'Host: runai.example' -H 'Origin: https://evil.example' "$h/my-project/guy-ws/stable-x?reconnectionToken=1")" 403
l="$(awk 'NR > 1 && $4 == "0A" { print $2 }' /proc/net/tcp /proc/net/tcp6 | sed 's/.*://' | sort -u | paste -sd' ')"
eq "only nginx's 8080 listens on TCP" "$l" 1F90
eq "the socket is private" "$(stat -c %a /tmp/r1 /tmp/r1/code-server.sock | paste -sd' ')" "700 600"
kids() { pgrep -f "$1" 2>/dev/null || for p in /proc/[0-9]*; do tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -q -- "$1" && echo "${p#/proc/}"; done; }
(sleep 300; : training) & job=$!
kill -9 $(kids 'nginx: master\|nginx -e') 2>/dev/null; sleep 0.5
up $h/my-project/guy-ws/healthz && ok "nginx comes back when killed" || bad "nginx comes back when killed" "$(cat /tmp/r1/nginx.log)"
for p in $(kids 'code-server/out/node/entry.js'); do kill -9 "$p" 2>/dev/null; done; sleep 0.5
up $h/my-project/guy-ws/healthz && ok "code-server comes back when killed" || bad "code-server comes back when killed" "$(tail -3 /tmp/r1/code-server.log)"
kill -0 $pid 2>/dev/null && kill -0 $job && ok "the launcher and your processes outlive both" || bad "the launcher and your processes outlive both"
kill $pid; sleep 1; kill $job
for p in $(kids 'nginx'); do kill "$p" 2>/dev/null; done; for p in $(kids 'code-server/out'); do kill "$p" 2>/dev/null; done; sleep 1
RUNAI_PROJECT='x"; } evil' RUNAI_JOB_NAME=y TWENTYY_RUN_DIR=/tmp/r2 $L > /tmp/l2 2>&1 &
pid=$!
up $h/healthz && ok "a name that could break the config is not used" || bad "a name that could break the config is not used" "$(cat /tmp/l2 /tmp/r2/*.log)"
kill $pid; for p in $(kids 'nginx'); do kill "$p" 2>/dev/null; done; for p in $(kids 'code-server/out'); do kill "$p" 2>/dev/null; done; sleep 1
echo "── entrypoint"
E=/opt/twentyy/repo/libexec/entrypoint
sl() { for p in /proc/[0-9]*; do [ "$(tr '\0' ' ' < "$p/cmdline" 2>/dev/null)" = "sleep infinity " ] && return 0; done; return 1; }
export TWENTYY_UNDER_INIT=1 TWENTYY_PIDS_WATCH=0
mkdir -p /tmp/wd && printf '#!/bin/sh\necho base-started in $(pwd) > /tmp/based\n' > /tmp/wd/entrypoint.sh && chmod +x /tmp/wd/entrypoint.sh
BASE_ENTRYPOINT=./entrypoint.sh BASE_WORKDIR=/tmp/wd $E </dev/null >/dev/null 2>&1
eq "a relative base entrypoint runs from the base's directory" "$(cat /tmp/based)" "base-started in /tmp/wd"
BASE_ENTRYPOINT=./entrypoint.sh BASE_WORKDIR=/nowhere $E </dev/null >/tmp/e1 2>&1 & p=$!; sleep 3
kill -0 $p 2>/dev/null && sl && ok "one that cannot run leaves the pod up" || bad "one that cannot run leaves the pod up" "$(cat /tmp/e1)"; kill $p
BASE_ENTRYPOINT=/bin/bash $E </dev/null >/dev/null 2>&1 & p=$!; sleep 3
kill -0 $p 2>/dev/null && ok "a bare shell with no terminal does not end the pod" || bad "a bare shell with no terminal does not end the pod"; kill $p
echo
if [ $fails = 0 ]; then echo "launcher: all passed"; else echo "launcher: $fails failed"; exit 1; fi
