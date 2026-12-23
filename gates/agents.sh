#!/usr/bin/env bash
# Runs INSIDE the pod: each coding agent does one tool call on a fake model, with
# no network and a RunAI-like preload.
set -uo pipefail
fails=0
ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; fails=$((fails + 1)); [ $# -lt 2 ] || printf '%s\n' "$2" | tail -8 | cut -c1-400 | sed 's/^/       /'; }
has() { local n="$1" p="$2" o; shift 2; o="$("$@" 2>&1)"; if grep -Eq -- "$p" <<<"$o"; then ok "$n"; else bad "$n" "$o"; fi; }
hasnt() { local n="$1" p="$2" o; shift 2; o="$("$@" 2>&1)"; if grep -Eq -- "$p" <<<"$o"; then bad "$n" "$o"; else ok "$n"; fi; }
cd "$HOME" || exit 1
mkdir -p ~/.config/opencode agents-repo
cat > ~/.config/opencode/opencode.json <<'J'
{"model":"p/m","enabled_providers":["p"],"provider":{"p":{"npm":"@ai-sdk/openai-compatible","options":{"apiKey":"{env:TWENTYY_LLM_KEY}","baseURL":"http://127.0.0.1:9911/v1"},
"models":{"m":{"name":"m","modalities":{"input":["text","image"],"output":["text"]},"limit":{"context":262144,"output":32768},"options":{"chat_template_kwargs":{"enable_thinking":false}}}}}}}
J
twentyy link >/dev/null
echo 'TWENTYY_LLM_KEY=llm-secret' > ~/.config/twentyy/secrets.env
unset TWENTYY_LLM_KEY
export AWS_ACCESS_KEY_ID=x AWS_SECRET_ACCESS_KEY=x # S3's; pi must not take them for Bedrock
/opt/twentyy/current/pythons/python3.12 -I /gates/fake_llm.py 9911 "$HOME/llm.log" & llm=$!
trap 'kill $llm' EXIT
cd agents-repo && git init -q . && git -c user.name=x -c user.email=x@x commit -q --allow-empty -m one
export LD_PRELOAD=/gates/hostile.so PRELOAD_PATTERN=hostile
[ -r /gates/hostile.so ] || unset LD_PRELOAD

one() { # NAME CMD...
    local n="$1"; shift
    : > ~/llm.log
    has "$n answers" DONE timeout 60 "$@" < /dev/null
    has "$n sends the key from secrets.env" 'Bearer llm-secret' cat ~/llm.log
    has "$n passes the model's options" '"enable_thinking": false' cat ~/llm.log
    has "$n has our AGENTS.md" 'This machine is offline' cat ~/llm.log
    has "$n ran the command" '[0-9a-f]{7}.* one|    one' cat ~/llm.log
    [ -z "${LD_PRELOAD:-}" ] || has "$n gives commands the preload back" 'PRE=/gates/hostile.so' cat ~/llm.log
}
one opencode opencode run hi
one opencode2 opencode2 run --auto hi
one pi pi -p hi
has "pi offers codegraph" codegraph_explore cat ~/llm.log
hasnt "opencode2 left no server behind" 'opencode.* serve' ps -eo args
t="$(ls ~/.local/share/opencode)"
has "opencode2 keeps its sessions apart" 'opencode2.db' echo "$t"

code() { curl -s -o /dev/null -w '%{http_code}' --retry 20 --retry-connrefused --retry-delay 1 "$@"; }
timeout 60 opencode web > ~/web.log 2>&1 < /dev/null &
has "opencode web wants a password" 401 code http://127.0.0.1:4096/
has "opencode web takes the one it made" 200 code -u "opencode:$(cat ~/.config/twentyy/opencode-web-password)" http://127.0.0.1:4096/
has "a pod's page says how to reach it" 'port-forward ws --port 4097:4097' env RUNAI_JOB_NAME=ws timeout 60 opencode2 web
has "opencode2 web gives a sign-in link" 'http://127.0.0.1:4097/auth/connect/' timeout 60 opencode2 web
has "opencode2 web wants that link" 401 code http://127.0.0.1:4097/api/session
mkdir -p ~/winbin
printf '#!/bin/bash\necho "$*" >> ~/win.log\n' > ~/winbin/powershell.exe
chmod +x ~/winbin/powershell.exe
wsl() { WSL_DISTRO_NAME=x PATH="$HOME/winbin:$PATH" timeout 60 "$@" > /dev/null 2>&1; cat ~/win.log; }
has "on WSL opencode2 web opens a window" "msedge '--app=http://127.0.0.1:4097/auth/connect/" wsl opencode2 web
timeout 20 opencode2 service stop > /dev/null

has "pi-roam starts" 'http://127.0.0.1:8799/_pi-roam/sign-in' timeout 60 pi-roam
has "pi-roam runs" '^running' timeout 20 pi-roam status
has "pi-roam takes the inner provider" '/providers/p +applied' timeout 20 pi-roam config check
has "pi-roam serves its page" '<html' curl -s http://127.0.0.1:8799/
has "on WSL pi-roam opens a window" "msedge '--app=http://127.0.0.1:8799/_pi-roam/sign-in" wsl pi-roam
has "pi-roam stops" stopped timeout 30 pi-roam stop

echo
if [ $fails = 0 ]; then echo "agents: all passed"; else echo "agents: $fails failed"; exit 1; fi
