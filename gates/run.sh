#!/usr/bin/env bash
# Every gate in its own fresh, network-less pod with an empty $HOME.
#   gates/run.sh IMAGE [doctor|smoke|nvim...]
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1
IMAGE="$1"; shift
[ $# -gt 0 ] || set -- doctor smoke nvim
rc=0
[ -e hostile.so ] || cc -shared -fPIC -o hostile.so hostile-preloader.c 2>/dev/null \
    || nix shell --inputs-from .. nixpkgs#gcc -c gcc -shared -fPIC -o hostile.so hostile-preloader.c
pod() {
    podman run --rm --pull=never --network=none --hostname guy-local-0-0 --read-only \
        --cap-drop=all --security-opt=no-new-privileges --pids-limit=2048 \
        --tmpfs /data --tmpfs /tmp:exec --tmpfs /opt/twentyy/etc \
        -v "$PWD:/gates:ro" "$IMAGE" "$@"
}
for g; do
    printf '\033[1m── %s\033[0m\n' "$g"
    case "$g" in
        doctor) pod twentyy doctor --offline || rc=1 ;;
        *) pod bash "/gates/$g.sh" || rc=1 ;;
    esac
done
[ $rc = 0 ] && echo "ALL GATES PASSED" || echo "GATES FAILED"
exit $rc
