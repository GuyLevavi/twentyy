#!/usr/bin/env bash
# Every gate in its own fresh, network-less pod with an empty $HOME.
#   gates/run.sh IMAGE [doctor smoke agents base launcher shells nvim yazi | all | stress vscode ...]
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1
IMAGE="$1"; shift
# The quick ones by default; `all` adds the slow stress and vscode gates.
[ $# -gt 0 ] || set -- doctor smoke agents base launcher shells nvim yazi
[ "$*" != all ] || set -- doctor smoke agents base launcher shells nvim yazi stress vscode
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
        base)
            podman run --rm --pull=never --network=none --entrypoint cat "$BASED" /etc/passwd > "$RUN/passwd.with"
            grep -v :10001: "$RUN/passwd.with" > "$RUN/passwd.without"
            for e in with without; do
                podman run "${POD[@]}" --read-only --pids-limit=2048 --memory=6g --tmpfs /data --tmpfs /tmp:exec --tmpfs /opt/twentyy/etc \
                    -v "$RUN/passwd.$e:/etc/passwd:ro" -v "$RUN/passwd.$e:/gate-passwd:ro" -v "$PWD:/gates:ro" \
                    "$BASED" "${AS[@]}" bash /gates/base.sh || rc=1
                # ssh from this host, as VS Code does it
                [ $e = with ] && SSH_USER=jensen || SSH_USER=guy
                n=twentyy-gate-base-$e; mkdir -p "$RUN/$n"; podman kill $n >/dev/null 2>&1
                if start_ssh_pod $n "$RUN/$n" --tmpfs /data -v "$RUN/passwd.$e:/etc/passwd:ro" 2>/dev/null; then
                    o="$(ssh -F "$RUN/$n/ssh_config" $n 'echo $(id -u) $HOME $XDG_CACHE_HOME "[$LD_PRELOAD$NSS_WRAPPER_PASSWD]"; python3 -c "print(1)"' 2>&1)"
                    [ "$o" = $'10001 /data/guy/twentyy /tmp/twentyy-cache-guy []\n1' ] && echo "ok   ssh from the host ($e entry)" || { echo "FAIL ssh from the host ($e entry): $o"; rc=1; }
                    want="$(head -c 3000000 /dev/urandom | tee "$RUN/blob" | sha256sum)"
                    [ "$(ssh -F "$RUN/$n/ssh_config" $n sha256sum < "$RUN/blob")" = "$want" ] && echo "ok   3 MB of binary over it" || { echo "FAIL binary over ssh"; rc=1; }
                else echo "FAIL ssh from the host ($e entry)"; rc=1; fi
                # a RunAI-like preload reaches the session and not sshd
                o="$(ssh -F "$RUN/$n/ssh_config" -o "ProxyCommand=podman ${EXEC[*]} -e LD_PRELOAD=/runai/x.so -i $n /opt/twentyy/repo/libexec/sshd-inetd" $n 'echo "$LD_PRELOAD"' 2>/dev/null)"
                [ "$o" = /runai/x.so ] && echo "ok   RunAI's preload reaches an ssh session" || { echo "FAIL RunAI's preload over ssh: $o"; rc=1; }
                unset SSH_USER; podman kill $n >/dev/null 2>&1
            done ;;
        launcher) pod bash /gates/launcher.sh || rc=1 ;;
        *) pod bash "/gates/$g.sh" || rc=1 ;;
    esac
done
[ $rc = 0 ] && echo "ALL GATES PASSED" || echo "GATES FAILED"
exit $rc
