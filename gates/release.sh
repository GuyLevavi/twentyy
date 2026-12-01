#!/usr/bin/env bash
# Runs on the HOST, on a release folder cut from the current image: what inner
# does with it, and what goes wrong on the way.
#   gates/release.sh DIST_DIR        (release.sh wrote it, and DIST_DIR-b64)
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
d="$(realpath "$1")"
w="$(mktemp -d -p build-run rel.XXXX)"; w="$(realpath "$w")"
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); [ $# -lt 2 ] || printf '%s\n' "$2" | tail -6 | sed 's/^/       /'; }
t() { local n="$1" o; shift; if o="$("$@" 2>&1)"; then ok "$n"; else bad "$n" "$o"; fi; }
v="$(sed -n 's/^VERSION=//p' "$d/MANIFEST")"

echo "── what crosses"
t "every file is text or small" bash -c "cd '$d-b64' && for f in *; do [ \$(stat -c %s \$f) -le 21000000 ] || exit 1; done; ! grep -lqP '[^\x00-\x7f]' *.part000"
big="twentyy-$v.tar.gz" n="$(awk -v f="twentyy-$v.tar.gz" '$1 == f { print $2 }' "$d-b64/PARTS")"
echo "     $n parts"
cp -rl "$d-b64" "$w/in"
t "reassembles" sh "$w/in/reassemble.sh" "$w/out"
t "identical to what was cut" diff -r "$d" "$w/out"
t "again: nothing is redone" bash -c "sh '$w/in/reassemble.sh' '$w/out' | grep -q 'already there'"

echo "── what goes wrong"
cp -rl "$d-b64" "$w/hurt"
h="$w/hurt"
mv "$h/$big.part000" "$h/lost0"
o="$(sh "$h/reassemble.sh" "$w/out2" 2>&1)"; if grep -q 'RESULT: ok' <<<"$o"; then ok "a lost first part comes from its twin"; else bad "a lost first part comes from its twin" "$o"; fi
mv "$h/$big.part003" "$h/lost3"; mv "$h/$big.part005" "$h/lost5"; mv "$h/$big.part006" "$h/lost6"
cp "$h/$big.part009" "$w/p9" && mv "$w/p9" "$h/$big.part009" # its own inode
printf X | dd of="$h/$big.part009" bs=1 seek=1000 conv=notrunc status=none
o="$(sh "$h/reassemble.sh" "$w/out3" 2>&1)"
if grep -qx 'RESEND 3 5-6 9' <<<"$o"; then ok "says in one line what to resend"; else bad "says in one line what to resend" "$o"; fi
[ ! -e "$w/out3/$big" ] && ok "and makes no half file" || bad "and makes no half file"
./split.sh --only "3 5-6 9" "$d" "$w/again" >/dev/null
[ "$(ls "$w/again/resend" | wc -l)" = 4 ] && ok "split.sh --only makes just those" || bad "split.sh --only makes just those" "$(ls "$w/again/resend")"
cp "$w/again/resend/"* "$h/"
t "with them it completes" sh "$h/reassemble.sh" "$w/out3"
cp -rl "$d-b64" "$w/crlf"; cp "$w/crlf/PARTS" "$w/pp" && mv "$w/pp" "$w/crlf/PARTS"; sed -i 's/$/\r/' "$w/crlf/PARTS"
o="$(sh "$w/crlf/reassemble.sh" "$w/out4" 2>&1)"; grep -q 'lists themselves' <<<"$o" && ok "damaged lists are named" || bad "damaged lists are named" "$o"
t "works in busybox sh" bash -c "podman run --rm --pull=never --network=none -v '$w/in:/in:ro' -v '$w:/w' docker.io/library/node:20.10.0-alpine3.18 sh /in/reassemble.sh /w/bb | grep -q 'RESULT: ok'"

echo "── the inner repo"
git clone -q -b inner-main "$w/out/inside.bundle" "$w/repo" 2>/dev/null
t "clones from the bundle" test -x "$w/repo/bin/twentyy"
t "is inside/, exactly" bash -c "[ \"\$(cd '$w/repo' && git ls-files -s | sha256sum)\" = \"\$(git ls-files -s inside | sed 's|\tinside/|\t|' | sha256sum)\" ]"
t "has nothing of Nix and nothing of outside" bash -c "cd '$w/repo' && ! find . -name '*.nix' | grep -q . && ! git log --all --name-only --format= | grep -E '^(nix|gates|pod|docs)/|flake' "
mkdir -p "$w/repo/local" && echo x > "$w/repo/local/ca-bundle.crt" && git -C "$w/repo" add -A && git -C "$w/repo" -c user.name=i -c user.email=i@i commit -qm local
t "pulling it again merges over inner's local/" git -C "$w/repo" -c user.name=i -c user.email=i@i pull -q --no-rebase "$w/out/inside.bundle" inner-main

echo "── a clean box (Ubuntu, root, no network)"
box() { podman run --rm --pull=never --network=none -v "$w:/w" "$@"; }
o="$(box -e TERM=xterm-256color docker.io/library/ubuntu:24.04 bash -c '
    set -e
    r() { echo "## $1"; }
    bash /w/out/install.sh --from /w/out
    r version; cat /opt/twentyy/current/VERSION
    # a new WSL user: what adduser gives one
    export HOME=/home/u; mkdir -p $HOME; cp -a /etc/skel/. $HOME/; cd $HOME; git() { :; }
    cp -r /w/repo $HOME/twentyy; PATH=/usr/bin:/bin
    $HOME/twentyy/bin/twentyy link
    BASH_EXECS_FISH=1 bash -lic "type nvim; nvim --version | head -1; fish -c \"echo fish-ok\"; nu -c \"echo nu-ok\"; python3.12 -c \"import ipykernel; print(1)\"; opencode --version | sed s/^/oc-/; command -v twentyy" 2>&1 | grep -v -e "job control" -e ioctl
    ls -a ~ | grep -q bashrc.from-skel && echo kept-skel
    r again; $HOME/twentyy/bin/twentyy update --from /w/out
    r other; mkdir -p /tmp/o/opt/twentyy/releases/0.0.1 /tmp/rel; echo /etc/hostname > /tmp/o/opt/twentyy/releases/0.0.1/store-paths; echo 0.0.1 > /tmp/o/opt/twentyy/releases/0.0.1/VERSION; cp -a /opt/twentyy/current/bin /tmp/o/opt/twentyy/releases/0.0.1/bin; cp -a /opt/twentyy/current/share /tmp/o/opt/twentyy/releases/0.0.1/share
    tar -czf /tmp/rel/twentyy-0.0.1.tar.gz -C /tmp/o opt; echo VERSION=0.0.1 > /tmp/rel/MANIFEST; (cd /tmp/rel && sha256sum * > SHA256SUMS)
    $HOME/twentyy/bin/twentyy update --from /tmp/rel | grep current
    $HOME/twentyy/bin/twentyy rollback | grep current
    $HOME/twentyy/bin/twentyy rollback 0.0.1 | grep current
    r broken; echo /nix/store/nope >> /opt/twentyy/releases/0.0.1/store-paths
    $HOME/twentyy/bin/twentyy rollback '"$v"' | grep current
    $HOME/twentyy/bin/twentyy rollback 0.0.1 && echo WRONG || echo refused; readlink /opt/twentyy/current
    r damaged; cp -r /w/out /tmp/d; printf X >> /tmp/d/'"$big"'; $HOME/twentyy/bin/twentyy update --from /tmp/d && echo WRONG || echo refused
    r nixos; touch /etc/NIXOS; bash /w/out/install.sh --from /w/out && echo WRONG || echo refused
' 2>&1)"
want() { if grep -Eq -- "$2" <<<"$o"; then ok "$1"; else bad "$1" "$o"; fi; }
want "installs" "current is $v"
want "links" '^linked [0-9]+'
want "nvim runs" '^NVIM v0'
want "every command of ours is on PATH" '/opt/twentyy/repo/bin/twentyy'
want "the new user's skeleton files gave way" '^kept-skel'
want "opencode runs" '^oc-[0-9]'
want "fish and nu run" 'nu-ok'
want "our Python has ipykernel" '^1$'
want "a second install does nothing" 'already installed'
want "updates to another release" 'current is 0\.0\.1'
want "rolls back to the newest other" "current is $v \(was 0\.0\.1\)"
want "rolls to a named one" 'current is 0\.0\.1 \(was'
[ "$(grep -c '^refused' <<<"$o")" = 3 ] && ! grep -q WRONG <<<"$o" && ok "refuses a broken release, a damaged folder and a NixOS distro" || bad "refuses a broken release, a damaged folder and a NixOS distro" "$o"
echo
if [ $fails = 0 ]; then find "$w" -mindepth 1 -delete; rmdir "$w"; echo "release: all passed"; else echo "release: $fails failed ($w)"; exit 1; fi
