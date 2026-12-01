#!/usr/bin/env bash
# Runs INSIDE a pod on the pytorch stand-in (pod/Containerfile.base), with an
# /etc/passwd it cannot write. What inner's environment is like, as far as it
# can be copied: gates/run.sh runs it with and without an entry for uid 10001.
set -uo pipefail
fails=0
ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; fails=$((fails + 1)); [ $# -lt 2 ] || printf '%s\n' "$2" | grep -v '^ *$' | tail -8 | sed 's/^/       /'; }
t() { local n="$1" o; shift; if o="$("$@" 2>&1)"; then ok "$n"; else bad "$n" "$o"; fi; }
has() { local n="$1" p="$2" o; shift 2; o="$("$@" 2>&1)"; if grep -Eq -- "$p" <<<"$o"; then ok "$n"; else bad "$n" "$o"; fi; }
CUR=/opt/twentyy/current
REPO=/opt/twentyy/repo
cd "$HOME" || exit 1
entry=yes; getent passwd 10001 >/dev/null || entry=no

echo "── identity (passwd entry: $entry)"
t "/etc/passwd is not writable" test ! -w /etc/passwd
t "/etc/passwd was left alone" bash -c '[ "$(grep -c : /etc/passwd)" = "$(grep -c : /gate-passwd)" ]'
has "home, cache and models" '^/data/guy/twentyy /tmp/twentyy-cache-guy /data/guy/twentyy/.local/share/huggingface' bash -c 'echo $HOME $XDG_CACHE_HOME $HF_HOME'
t "the PVC's top level is not touched" bash -c '[ "$(ls -A /data/guy)" = twentyy ]'
t "doctor" twentyy doctor --offline
mkdir -p .ssh && ssh-keygen -q -t ed25519 -N "" -f k && cp k.pub .ssh/authorized_keys
if [ $entry = yes ]; then # without one the client itself refuses; run.sh does it from the host
    cli() {
        ssh -F /dev/null -i k -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
            -o "ProxyCommand=$REPO/libexec/sshd-inetd" jensen@pod "$@"
    }
    has "ssh in, as the pod's user, no root" '^10001 /data/guy/twentyy /tmp/twentyy-cache-guy 0+$' cli 'echo $(id -u) $HOME $XDG_CACHE_HOME $(grep CapEff /proc/self/status | cut -f2)'
fi
tmux -L b -f /dev/null new-session -d -s keep 'sleep 300'
for s in fish nu xonsh bash; do
    twentyy shell $s; tmux -L b new-session -d -x 120 -y 30 -s $s $REPO/libexec/shell
    for _ in $(seq 60); do tmux -L b capture-pane -p -t $s | grep -q '❯' && break; sleep 0.25; done
    S="$(tmux -L b capture-pane -p -t $s)"
    if grep -q '❯' <<<"$S" && ! grep -qiE 'traceback|error|warn|no name' <<<"$S"; then ok "$s starts clean"; else bad "$s starts clean" "$S"; fi
done
tmux -L b kill-server; twentyy shell fish

echo "── python: the base's"
has "python3 is /usr/bin/python3" '^/usr/bin/python3$' bash -c 'command -v python3'
has "python3.12 is the base's" '^/usr/bin/python3.12$' bash -c 'command -v python3.12'
cat > kern.py <<'P'
import sys; sys.path.append('/opt/twentyy/current/share/jupyter/site/3.12')
from jupyter_client.manager import start_new_kernel
km, kc = start_new_kernel(kernel_name=sys.argv[1], startup_timeout=60)
kc.execute_interactive('import sys, torch, ipykernel; print(sys.executable, torch.__version__, ipykernel.__version__)', timeout=60)
km.shutdown_kernel(now=True)
P
has "kernel python3: base python, its torch, its ipykernel" '^/usr/bin/python3(\.12)? 2\.7\.0-standin 6\.29\.5$' $CUR/pythons/python3.13 -c "import runpy,sys; sys.path.append('$CUR/share/jupyter/site/3.13'); sys.argv=['k','python3']; runpy.run_path('kern.py')"
has "kernel python3.12: the same" '2\.7\.0-standin 6\.29\.5$' $CUR/pythons/python3.13 -c "import runpy,sys; sys.path.append('$CUR/share/jupyter/site/3.13'); sys.argv=['k','python3.12']; runpy.run_path('kern.py')"
t "uv venv --system-site-packages sees the base's torch" bash -c 'uv venv -q -p /usr/bin/python3 --system-site-packages vt && vt/bin/python -c "import torch"'

echo "── the CA, with no root"
mkdir ca && cd ca
openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.crt -subj '/CN=Gate Root' -days 2 -addext 'keyUsage=critical,keyCertSign,cRLSign' 2>/dev/null
openssl req -newkey rsa:2048 -nodes -keyout s.key -out s.csr -subj '/CN=localhost' 2>/dev/null
printf 'subjectAltName=DNS:localhost,IP:127.0.0.1\nauthorityKeyIdentifier=keyid\nkeyUsage=digitalSignature\n' > ext
openssl x509 -req -in s.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 2 -extfile ext -out s.crt 2>/dev/null
mkdir www && echo hello-tls > www/index.html
python3 - <<'P' &
import http.server, ssl, os
os.chdir('www')
s = http.server.ThreadingHTTPServer(('127.0.0.1', 9443), http.server.SimpleHTTPRequestHandler)
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain('../s.crt', '../s.key')
s.socket = c.wrap_socket(s.socket, server_side=True)
s.serve_forever()
P
SRV=$!
sleep 1.5
u=https://localhost:9443/index.html
if curl -s $u >/dev/null; then bad "control: without the CA curl refuses"; else ok "control: without the CA curl refuses"; fi
cp -r $REPO ~/repo2 && mkdir -p ~/repo2/local && cp ca.crt ~/repo2/local/ca-bundle.crt && ~/repo2/libexec/link >/dev/null
. ~/.config/twentyy/env
has curl hello-tls curl -s $u
has "nu http" hello-tls nu -c "http get $u"
has "base python" hello-tls python3 -c "import urllib.request as r; print(r.urlopen('$u').read().decode())"
has "our python" hello-tls python3.13 -c "import urllib.request as r; print(r.urlopen('$u').read().decode())"
has node hello-tls node -e "fetch('$u').then(r=>r.text()).then(t=>console.log(t))"
has "git (reaches the server, no TLS error)" 'not found|not a git|repository' bash -c "git ls-remote $u 2>&1"
t "public roots are still there" bash -c '[ "$(grep -c BEGIN ~/.config/twentyy/ca-bundle.crt)" -gt 100 ]'
kill $SRV; cd ~; $REPO/libexec/link >/dev/null

echo "── passage, for real (typed passphrase)"
tmux -L p -f /dev/null new-session -d -x 120 -y 30 -s p 'HISTFILE= bash --norc'
pw='correct horse'
key() { tmux -L p send-keys -t p -l -- "$1"; tmux -L p send-keys -t p Enter; sleep "${2:-1}"; }
scr() { tmux -L p capture-pane -p -t p; }
key 'twentyy passage-init' 2; key "$pw" 2; key "$pw" 4
t "the key is encrypted" grep -aqE '^(age-encryption.org/|-----BEGIN AGE)' .passage/identities
t "0700" test "$(stat -c %a .passage)$(stat -c %a .passage/store)" = 700700
key 'clear; passage insert -m git/gitlab.example' 1; tmux -L p send-keys -t p -l 'tok-123'; tmux -L p send-keys -t p Enter C-d; sleep 2
t "insert needs no passphrase" test -s .passage/store/git/gitlab.example.age
key 'clear; passage show git/gitlab.example' 2; key "$pw" 4
if scr | grep -q '^tok-123'; then ok "show asks for it and decrypts"; else bad "show asks for it and decrypts" "$(scr)"; fi
key 'clear; printf "protocol=https\nhost=gitlab.example\n\n" | git credential fill' 2; key "$pw" 4
if scr | grep -q 'username=oauth2' && scr | grep -q 'password=tok-123'; then ok "git gets the token from passage"; else bad "git gets the token from passage" "$(scr)"; fi
key 'clear; printf "protocol=https\nhost=gitlab.example\nusername=oauth2\npassword=tok-123\n\n" | git credential approve' 2
key 'clear; printf "protocol=https\nhost=gitlab.example\n\n" | git credential fill' 3
if scr | grep -q 'password=tok-123'; then ok "the second time comes from memory"; else bad "the second time comes from memory" "$(scr)"; fi
t "a host with no entry is not asked about" bash -c '[ -z "$(printf "host=other.example\n\n" | git-credential-passage get)" ]'
sqlite3 -batch x.db 'create table t(a); insert into t values(7);'
key 'clear; printf "dbpw\n" | sqlit connections add postgresql --name pg --server 127.0.0.1 --port 1 --database d --username u --password-stdin; clear' 5
key 'clear; sqlit query -c pg -q "select 1"' 3; key "$pw" 8
if scr | grep -qi refused; then ok "sqlit asks for the passphrase and uses the saved password"; else bad "sqlit asks for the passphrase and uses the saved password" "$(scr)"; fi
key 'clear; passage insert -m llm/key' 1; tmux -L p send-keys -t p -l 'llm-secret'; tmux -L p send-keys -t p Enter C-d; sleep 2
key 'clear; twentyy secret llm/key' 2; key "$pw" 4; key 'clear; twentyy secret llm/key' 3
if scr | grep -q '^llm-secret'; then ok "twentyy secret asks once, then answers from memory"; else bad "twentyy secret asks once, then answers from memory" "$(scr)"; fi
cp -r $REPO repo3; mkdir -p repo3/local
printf '{"model":"p/m","provider":{"p":{"npm":"@ai-sdk/openai-compatible","options":{"apiKey":"{env:TWENTYY_LLM_KEY}","baseURL":"http://127.0.0.1:9/v1"},"models":{"m":{"name":"m"}}}},"enabled_providers":["p"]}' > repo3/local/opencode.json
repo3/libexec/link >/dev/null
key 'clear; opencode debug config > oc.json; wc -c oc.json' 12
if grep -q llm-secret oc.json && grep -q tombi oc.json; then ok "opencode gets the inner provider and its key, merged with ours"; else bad "opencode gets the inner provider and its key, merged with ours" "$(head -c 600 oc.json; scr)"; fi
mv oc.json /tmp/oc.json; $REPO/libexec/link >/dev/null
tmux -L p kill-server
openssl req -x509 -newkey rsa:2048 -nodes -keyout /tmp/x.key -out repo3/local/ca-bundle.crt -subj '/CN=Soon Gone' -days 12 2>/dev/null
has "doctor warns of a CA about to expire" 'Soon Gone.*expires' repo3/libexec/doctor
t "doctor is happy with it" twentyy doctor --offline
t "no secret in clear on the PVC" bash -c '! grep -rqaE "tok-123|dbpw|llm-secret" /data/guy --include=* --exclude=*.sock 2>/dev/null'

echo "── moving from twentyx"
O=/data/guy
mkdir -p $O/.local/share/atuin $O/.config/glab-cli $O/.ssh $O/.config/fish $O/.local/share/huggingface
env HOME=$O ATUIN_SESSION=old XDG_CONFIG_HOME=/tmp/none atuin history end --exit 0 "$(env HOME=$O ATUIN_SESSION=old XDG_CONFIG_HOME=/tmp/none atuin history start -- old-command)"
echo 'x: 1' > $O/.config/glab-cli/config.yml; echo key > $O/.ssh/id; ln -s /opt/twentyx/dotfiles/x $O/.config/fish/config.fish
before="$(cd $O && find . -path ./twentyy -prune -o -type f -print -o -type l -print | sort | xargs -d '\n' ls -ld | md5sum)"
mv .ssh .ssh.mine
t "import" twentyy import
has "atuin history was merged into this one" old-command bash -c 'ATUIN_SESSION=x atuin history list --cmd-only'
t "glab and ssh came over, private" bash -c '[ "$(stat -c %a .ssh)$(stat -c %a .config/glab-cli)" = 700700 ] && grep -q key .ssh/id'
t "no link of twentyx's came over" bash -c '! find . -lname "*twentyx*" 2>/dev/null | grep -q .'
t "the old home is untouched" test "$before" = "$(cd $O && find . -path ./twentyy -prune -o -type f -print -o -type l -print | sort | xargs -d '\n' ls -ld | md5sum)"
t "again: nothing is overwritten" bash -c 'echo mine > .ssh/id; twentyy import >/dev/null; grep -q mine .ssh/id'

echo "── requests"
has sqlitedump 'INSERT INTO t VALUES\(7\)' sqlitedump x.db
for b in psql pg_dump pg_dumpall pg_restore createdb dropdb; do t "$b runs" $b --version; done
has pg_isready 'no response' pg_isready -U x -h 127.0.0.1 -p 1
t "tree-sitter CLI" tree-sitter --version
t "nothing names /opt/twentyx" bash -c '! grep -rIl "/opt/twentyx" '$REPO' --exclude=base.sh 2>/dev/null | grep -v "libexec/import\|docs" | grep -q .'
echo
if [ $fails = 0 ]; then echo "base ($entry entry): all passed"; else echo "base ($entry entry): $fails failed"; exit 1; fi
