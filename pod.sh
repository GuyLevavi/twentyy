#!/usr/bin/env bash
# A pod on this machine with no network at all (--network=none).
#
#   ./pod.sh build          nix build the tar, then the image
#   ./pod.sh                a shell in the dev pod; $HOME is kept in a volume
#   ./pod.sh play           the same, with ~/play and a postgres (play/TOUR.md)
#   ./pod.sh vscode         VS Code 1.115.0 (desktop) into the dev pod
#   ./pod.sh browser        code-server of the dev pod at 127.0.0.1:8115
#   ./pod.sh run CMD...     one command in a fresh pod with an empty $HOME
#   ./pod.sh test [GATE]    doctor smoke base launcher shells nvim yazi stress vscode
#   ./pod.sh stop           stop the dev pod (and its postgres)
#   ./pod.sh reset          forget the dev pod's $HOME
#
# BASE is the base image. The default is bare on purpose, so that nothing is
# quietly borrowed from it. The dev pod runs on a stand-in for the pytorch
# bases (pod/Containerfile.base). Both bases are fetched only by `build`.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
. pod/lib.sh
BASE="${BASE:-docker.io/library/ubuntu:24.04}"
DEV="${DEV:-twentyy-dev}"
VOLUME="${VOLUME:-twentyy-data}"

build() {
    ./gates/inside-clean.sh
    nix build .#tarball -o build-tar
    mkdir -p build-ctx
    cp -f --reflink=auto -L build-tar build-ctx/twentyy.tar.gz
    {
        sed '/^#ENV#/,$d' pod/Containerfile
        sed -n 's/^\([A-Z_][A-Z0-9_]*\)=\(.*\)$/ENV \1="\2"/p' inside/env
        sed '1,/^#ENV#/d' pod/Containerfile
    } > build-ctx/Containerfile
    local b=(podman build -q --pull=missing --signature-policy pod/policy.json)
    "${b[@]}" --build-context inside=./inside --build-arg BASE="$BASE" -t "$IMAGE" build-ctx
    podman image exists localhost/twentyy-base:24.04 || "${b[@]}" -f pod/Containerfile.base -t localhost/twentyy-base:24.04 pod
    "${b[@]}" --build-context inside=./inside --build-arg BASE=localhost/twentyy-base:24.04 -t "$BASED" build-ctx
}
# The dev pod stays up, so a shell, VS Code and the browser share it.
dev() {
    podman container exists "$DEV" && return
    mkdir -p "$RUN/$DEV" "$RUN/$DEV/sock" "$RUN/$DEV/pg"
    start_ssh_pod "$DEV" "$RUN/$DEV" -v "$VOLUME:/data" -v "$RUN/$DEV/sock:/sock" \
        -v "$RUN/$DEV/pg:/pg" -v "$PWD/play:/play:ro"
}
shell() {
    exec podman "${EXEC[@]}" -it -e TERM -e COLORTERM -e TERM_PROGRAM "$DEV" bash -c \
        '. /opt/twentyy/etc/session.env; cd "${1:-$HOME}"; exec fish -l' _ "${1:-}"
}
# A postgres on this host, reachable only through a unix socket.
postgres() {
    local d="$RUN/$DEV/pgdata"
    mkdir -p "$RUN/$DEV/pg"
    [ ! -d "$d" ] || ! gate_tools -c pg_ctl -D "$d" status >/dev/null 2>&1 || return 0
    gate_tools -c bash -c '
        set -e
        [ -d "$0" ] || initdb -D "$0" -U postgres -A trust >/dev/null
        pg_ctl -D "$0" -l "$0/log" -w -o "-k $1 -c listen_addresses=" start >/dev/null
        psql -qh "$1" -U postgres -c "create role play login password '"'play'"'" 2>/dev/null || true
        psql -qh "$1" -U postgres -c "create database play owner play" 2>/dev/null || true
        psql -qh "$1" -U play play -c "create table if not exists orders as select i as id, i%7 as shop, random()*100 as total from generate_series(1,5000) i" 2>/dev/null
    ' "$d" "$RUN/$DEV/pg"
}

case "${1:-shell}" in
    build) build ;;
    shell) dev; shell ;;
    play) postgres; dev; podman "${EXEC[@]}" "$DEV" bash -c '. /opt/twentyy/etc/session.env; bash /play/setup.sh'
        [ -t 0 ] || exit 0
        podman "${EXEC[@]}" -it "$DEV" glow /play/TOUR.md; shell /data/guy/twentyy/play ;;
    vscode)
        dev
        [ -x build-vscode/bin/code ] || nix build .#vscode-desktop -o build-vscode
        client_settings "$RUN/$DEV/vscode" "$RUN/$DEV/ssh_config" "$DEV"
        dir="$(podman "${EXEC[@]}" "$DEV" sh -c '[ -d /data/guy/twentyy/play/shop ] && echo /data/guy/twentyy/play/shop || echo /data/guy/twentyy')"
        exec ./build-vscode/bin/code --user-data-dir "$RUN/$DEV/vscode" --remote "ssh-remote+$DEV" "$dir" ;;
    browser)
        dev
        podman "${EXEC[@]}" -d "$DEV" bash -c '. /opt/twentyy/etc/session.env; [ -S /sock/cs.sock ] && curl -sf --unix-socket /sock/cs.sock http://x/healthz >/dev/null && exit; exec code-server --socket /sock/cs.sock --auth none --disable-telemetry --disable-update-check --disable-workspace-trust ~'
        bridge "$RUN/$DEV/sock/cs.sock" 8115
        trap unbridge EXIT; trap "exit 0" INT TERM
        echo "http://127.0.0.1:8115/?folder=/data/guy/twentyy   (Ctrl-C to stop)"
        wait ;;
    run) shift; exec podman run "${POD[@]}" --tmpfs /data "$IMAGE" "${AS[@]}" "$@" ;;
    test) shift; exec ./gates/run.sh "$IMAGE" "$@" ;;
    stop) podman kill "$DEV" 2>/dev/null || true
        [ ! -d "$RUN/$DEV/pgdata" ] || gate_tools -c pg_ctl -D "$RUN/$DEV/pgdata" stop >/dev/null 2>&1 || true ;;
    reset) podman kill "$DEV" 2>/dev/null || true; sleep 1; exec podman volume rm twentyy-data ;;
    *) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//' ;;
esac
