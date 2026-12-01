#!/usr/bin/env bash
# Runs on the HOST: publish.sh, CI's assemble.sh and `twentyy update`, against a
# registry and a package server on this machine.
#   gates/ci.sh DIST_DIR
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
. pod/lib.sh
d="$(realpath "$1")" v="$(sed -n 's/^VERSION=//p' "$1/MANIFEST")"
w="$(realpath "$(mktemp -d -p build-run ci.XXXX)")"
C="$(nix build .#crane --no-link --print-out-paths 2>/dev/null | head -1)/bin/crane"
PY="$(nix build .#gate-tools --no-link --print-out-paths 2>/dev/null)/bin/python3"
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); [ $# -lt 2 ] || printf '%s\n' "$2" | tail -6 | sed 's/^/       /'; }
t() { local n="$1" o; shift; if o="$("$@" 2>&1)"; then ok "$n"; else bad "$n" "$o"; fi; }
no() { local n="$1" p="$2" o; shift 2; if o="$("$@" 2>&1)"; then bad "$n" "it passed: $o"; elif grep -q -- "$p" <<<"$o"; then ok "$n"; else bad "$n" "$o"; fi; }
mkdir -p "$w/gl" "$w/reg"
"$PY" -I gates/fake_gitlab.py 8201 "$w/gl" & S1=$!
"$C" registry serve --address 127.0.0.1:8202 --disk "$w/reg" >"$w/reg.log" 2>&1 & S2=$!
trap 'kill $S1 $S2 2>/dev/null' EXIT
sleep 2
R=127.0.0.1:8202
# podman cannot push here (a file it may not read), so: the root as one layer.
podman run --rm --pull=never --network=none localhost/twentyy-base:24.04 tar -c --owner=0 --group=0 --one-file-system --ignore-failed-read --exclude=./home/ubuntu --exclude=./tmp/a -C / . 2>/dev/null > "$w/base.tar"
"$C" append -f "$w/base.tar" -t $R/ns/base-pytorch:latest >/dev/null 2>&1
"$C" mutate $R/ns/base-pytorch:latest -t $R/ns/base-pytorch:latest --entrypoint ./entrypoint.sh --env PATH=/opt/conda/bin:/usr/local/bin:/usr/bin:/bin --workdir /home/jensen >/dev/null
"$C" tag $R/ns/base-pytorch:latest latest >/dev/null; "$C" copy $R/ns/base-pytorch:latest $R/ns/vscode-pytorch:latest 2>/dev/null
# the inner repo, as a clone of the bundle with a local/ of its own
git clone -q -b inner-main "$d/inside.bundle" "$w/repo" 2>/dev/null
mkdir -p "$w/repo/local"
cat > "$w/repo/local/ci.env" <<X
GITLAB_API=http://127.0.0.1:8201/api/v4
PROJECT_ID=7
PACKAGE=twentyy
BASE_REGISTRY=$R/ns
BASE_TAG=latest
VARIANTS=base-pytorch vscode-pytorch
IMAGE=$R/out/twentyy
PUSH_USER_VAR=QUAY_USER
PUSH_PASSWORD_VAR=QUAY_PASSWORD
X
export QUAY_USER='$app' QUAY_PASSWORD=pw
P="$w/repo/publish.sh"

echo "── publish"
no "a wrong token is an error" 'check the token' env GITLAB_TOKEN=nope "$P" "$d"
(for _ in $(seq 400); do ps -eo args; sleep 0.01; done | grep -c '[P]RIVATE-TOKEN: tok' > "$w/seen") & S3=$!
t "publishes" env GITLAB_TOKEN=tok "$P" "$d"
wait $S3
[ "$(cat "$w/seen")" = 0 ] && ok "the token is on no command line meanwhile" || bad "the token is on a command line"
t "every file arrived" bash -c "cd '$w/gl/twentyy/$v' && sha256sum -c --quiet SHA256SUMS"
n="$(grep -c PUT "$w/gl/log")"
t "again: uploads nothing" env GITLAB_TOKEN=tok "$P" "$d"
[ "$(grep -c PUT "$w/gl/log")" = "$n" ] && ok "(checked in the server's log)" || bad "(checked in the server's log)"
cp -r "$w/gl/twentyy" "$w/gl/twentyy-other" # a name GitLab's search also matches
cp -rl "$d" "$w/changed"; cp "$w/changed/NOTES.md" "$w/n"; echo changed >> "$w/n"; mv "$w/n" "$w/changed/NOTES.md"
(cd "$w/changed" && cp SHA256SUMS s && mv s SHA256SUMS && sed -i "/NOTES.md/d" SHA256SUMS && sha256sum NOTES.md >> SHA256SUMS)
no "a published release cannot be changed" 'never changes' env GITLAB_TOKEN=tok "$P" "$w/changed"
no "a damaged folder is not published" 'damaged' bash -c "cp -rl '$d' '$w/dam'; echo x > '$w/x'; mv '$w/x' '$w/dam/MANIFEST'; GITLAB_TOKEN=tok '$P' '$w/dam'"

echo "── CI"
ci() { env -u GITLAB_TOKEN CI_JOB_TOKEN=job CI_COMMIT_SHORT_SHA="$1" CI_COMMIT_BRANCH=main CI_DEFAULT_BRANCH=main PATH="$w/path" bash "$w/repo/ci/assemble.sh"; }
# only what the job image has: no git, no crane, no awk
mkdir -p "$w/path"; for b in bash curl tar jq sha256sum base64 mktemp mkdir chmod cat grep cut printenv env dirname gzip sed; do ln -s "$(command -v $b)" "$w/path/$b"; done
t "assembles both variants" ci aaaaaaaa
n="$(grep -c "twentyy-$v.tar.gz" "$w/gl/log")"
t "a dotfile push" bash -c "echo '# x' >> '$w/repo/dotfiles/.config/git/config'; $(declare -f ci); w='$w'; ci bbbbbbbb"
[ "$(grep -c "twentyy-$v.tar.gz" "$w/gl/log")" = "$n" ] && ok "does not download the release again" || bad "does not download the release again"
size() { "$C" manifest "$1" | jq '[.layers[].size] | .[-1]'; }
s="$(size $R/out/twentyy:vscode-pytorch-bbbbbbbb)"; [ "$s" -lt 400000 ] && ok "and adds one layer of $s bytes" || bad "and adds one layer of $s bytes"
same="$("$C" manifest $R/out/twentyy:vscode-pytorch-aaaaaaaa | jq -c '.layers[:-1]')"
[ "$same" = "$("$C" manifest $R/out/twentyy:vscode-pytorch-bbbbbbbb | jq -c '.layers[:-1]')" ] && ok "every other layer is the same" || bad "every other layer is the same"
[ "$("$C" manifest $R/out/twentyy:base-pytorch-aaaaaaaa | jq '.layers | length')" = $(($("$C" manifest $R/ns/base-pytorch:latest | jq '.layers | length') + 2)) ] && ok "base + release + repo, nothing stacked" || bad "base + release + repo, nothing stacked"
cfg="$("$C" config $R/out/twentyy:latest-vscode-pytorch)"
j() { if jq -e "$2" <<<"$cfg" >/dev/null; then ok "$1"; else bad "$1" "$(jq -c .config <<<"$cfg")"; fi; }
j "entrypoint is ours, no Cmd" '.config.Entrypoint == ["/opt/twentyy/repo/libexec/entrypoint"] and (.config.Cmd | not)'
j "the base's PATH is kept, ours around it" '.config.Env | index("PATH=/opt/twentyy/repo/bin:/opt/twentyy/current/bin:/opt/conda/bin:/usr/local/bin:/usr/bin:/bin:/opt/twentyy/current/pythons")'
j "what the base would start, and where, is recorded" '.config.Env | (index("BASE_ENTRYPOINT=./entrypoint.sh") and index("BASE_WORKDIR=/home/jensen"))'
j "a vscode variant starts VS Code" '.config.Env | index("TWENTYY_START=vscode")'
j "the environment is in the image" '.config.Env | (index("UV_PYTHON_DOWNLOADS=never") and index("BAT_THEME=tokyonight_night"))'
j "labels say what it is" '.config.Labels["twentyy.release"] == "'"$v"'" and .config.Labels["twentyy.commit"] == "bbbbbbbb"'
"$C" config $R/out/twentyy:latest-base-pytorch | jq -e '.config.Env | index("TWENTYY_START=base")' >/dev/null && ok "a base variant does not" || bad "a base variant does not"
t "another base digest gets its own release image" bash -c "'$C' mutate $R/ns/base-pytorch:latest -t $R/ns/base-pytorch:latest --env X=1 >/dev/null; $(declare -f ci); w='$w'; ci cccccccc; [ \$('$C' ls $R/out/twentyy | grep -c '^release-$v-base-pytorch') = 2 ]"
grep -q '"auth":"'"$(printf '$app:pw' | base64 -w0)"'"' /tmp/tmp.*/docker/config.json 2>/dev/null && ok "a literal \$app login survives" || bad "a literal \$app login survives"
no "a damaged release is not appended" 'damaged' bash -c "printf x >> '$w/gl/twentyy/$v/twentyy-$v.tar.gz'; '$C' delete $R/out/twentyy:x 2>/dev/null; sed -i 's/^IMAGE=.*/IMAGE=127.0.0.1:8202\/out2\/twentyy/' '$w/repo/local/ci.env'; $(declare -f ci); w='$w'; ci dddddddd"

echo "── the image runs"
podman pull -q --tls-verify=false --signature-policy pod/policy.json $R/out/twentyy:latest-vscode-pytorch >/dev/null 2>"$w/pull.log" || cat "$w/pull.log"
run() { podman run "${POD[@]}" --tmpfs /data --tmpfs /tmp:exec "$@"; }
t "as a pod: doctor" run $R/out/twentyy:latest-vscode-pytorch "${AS[@]}" twentyy doctor --offline
o="$(run -e RUNAI_PROJECT=pr -e RUNAI_JOB_NAME=jo -d --name twentyy-gate-ci $R/out/twentyy:latest-vscode-pytorch "${AS[@]}" >/dev/null; for _ in $(seq 60); do podman "${EXEC[@]}" twentyy-gate-ci curl -sf http://127.0.0.1:8080/pr/jo/healthz && break; sleep 1; done; podman kill twentyy-gate-ci >/dev/null)"
grep -q status <<<"$o" && ok "with no command it starts VS Code behind its path" || bad "with no command it starts VS Code behind its path" "$o"
t "the repo in it is read-only to nobody but us, and executable" run $R/out/twentyy:latest-vscode-pytorch "${AS[@]}" bash -c '[ -x /opt/twentyy/repo/libexec/link ] && [ ! -e /opt/twentyy/repo/ci ] && [ ! -e /opt/twentyy/repo/.git ] && [ -e /opt/twentyy/repo/local/ci.env ]'

echo "── a box updates from the registry"
cp "$d/twentyy-$v.tar.gz" "$w/gl/twentyy/$v/"
o="$(podman run --rm --pull=never --network=host -v "$w/repo:/repo:ro" -v "$d:/d:ro" docker.io/library/ubuntu:24.04 bash -c '
    set -e; export HOME=/home/u GITLAB_TOKEN=tok; mkdir -p $HOME; cp -a /etc/skel/. $HOME/; cp -r /repo $HOME/twentyy
    bash /d/install.sh --from /d >/dev/null; export PATH=/opt/twentyy/current/bin:$PATH;
    $HOME/twentyy/bin/twentyy update; ln -sfn releases/none /opt/twentyy/current 2>/dev/null; export PATH=/opt/twentyy/releases/'"$v"'/bin:$PATH
    $HOME/twentyy/bin/twentyy update '"$v"'; readlink /opt/twentyy/current; $HOME/twentyy/bin/twentyy update 9.9.9 || echo refused' 2>&1)"
grep -q "release $v" <<<"$o" && grep -q 'already installed' <<<"$o" && ok "twentyy update finds the newest" || bad "twentyy update finds the newest" "$o"
grep -qx "releases/$v" <<<"$o" && ok "and installs the one asked for" || bad "and installs the one asked for" "$o"
grep -q refused <<<"$o" && ok "a version that is not there is refused" || bad "a version that is not there is refused" "$o"
echo
kill $S1 $S2 2>/dev/null
if [ $fails = 0 ]; then find "$w" -mindepth 1 -delete; rmdir "$w"; echo "ci: all passed"; else echo "ci: $fails failed ($w)"; exit 1; fi
