#!/usr/bin/env bash
# A pod on this machine with no network at all (--network=none).
#
#   ./pod.sh build          nix build the tar, then the image
#   ./pod.sh                a shell in a pod; $HOME is kept in a volume
#   ./pod.sh run CMD...     one command in a fresh pod with an empty $HOME
#   ./pod.sh test [GATE]    the gates, each in a fresh pod with an empty $HOME
#   ./pod.sh reset          forget the shell's $HOME
#
# BASE is the base image. The default is bare on purpose, so that nothing is
# quietly borrowed from it. The base is pulled only by `build`.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
BASE="${BASE:-docker.io/library/ubuntu:24.04}"
IMAGE="localhost/twentyy:$(cat VERSION)"
POD=(--rm --pull=never --network=none --hostname guy-local-0-0
    --cap-drop=all --security-opt=no-new-privileges)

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
    podman build -q --pull=missing --signature-policy pod/policy.json \
        --build-context inside=./inside --build-arg BASE="$BASE" -t "$IMAGE" build-ctx
}

case "${1:-shell}" in
    build) build ;;
    shell) exec podman run -it "${POD[@]}" -e TERM -v twentyy-data:/data "$IMAGE" ;;
    run) shift; exec podman run "${POD[@]}" --tmpfs /data "$IMAGE" "$@" ;;
    test) shift; exec ./gates/run.sh "$IMAGE" "$@" ;;
    reset) exec podman volume rm twentyy-data ;;
    *) sed -n '2,12s/^# \{0,1\}//p' "$0" ;;
esac
