#!/usr/bin/env bash
# Every gate in its own fresh, network-less pod with an empty $HOME.
#   gates/run.sh IMAGE [doctor smoke shells nvim yazi stress vscode...]
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1
IMAGE="$1"; shift
[ $# -gt 0 ] || set -- doctor smoke shells nvim yazi stress vscode
rc=0
cd .. && . pod/lib.sh && cd gates
[ -e hostile.so ] || (cd .. && nix shell .#gate-tools -c gcc -shared -fPIC -o gates/hostile.so gates/hostile-preloader.c)
# The root is read-only, but as on OpenShift the entrypoint may add its user.
podman run --rm --pull=never --network=none --entrypoint cat "$IMAGE" /etc/passwd > "$RUN/passwd.base"
pod() {
    cp -f "$RUN/passwd.base" "$RUN/passwd.gate"
    podman run "${POD[@]}" --read-only --pids-limit=2048 --memory=6g \
        --tmpfs /data --tmpfs /tmp:exec --tmpfs /opt/twentyy/etc -v "$RUN/passwd.gate:/etc/passwd" \
        -v "$PWD:/gates:ro" "$IMAGE" "${AS[@]}" "$@"
}
for g; do
    printf '\033[1m── %s\033[0m\n' "$g"
    case "$g" in
        doctor) pod twentyy doctor --offline || rc=1 ;;
        vscode) ./vscode.sh || rc=1 ;;
        *) pod bash "/gates/$g.sh" || rc=1 ;;
    esac
done
[ $rc = 0 ] && echo "ALL GATES PASSED" || echo "GATES FAILED"
exit $rc
