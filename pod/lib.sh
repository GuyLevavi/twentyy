# shellcheck shell=bash
# Shared by pod.sh and the host-side gates. Sourced from the repo root.
IMAGE="localhost/twentyy:$(cat VERSION)"
# On the pytorch stand-in: the dev pod, and the gates about the base.
BASED="localhost/twentyy:$(cat VERSION)-base"
RUN="$PWD/build-run"
mkdir -p "$RUN"
# RunAI's shape: uid 10001, gid 0, no capabilities. Rootless podman without
# subuids can only map uid 0, so `unshare` maps 10001 one level further in. That
# alone needs SETFCAP and no seccomp filter; both are gone after it execs.
POD=(--rm --pull=never --network=none --hostname guy-local-0-0 --security-opt=no-new-privileges
    --security-opt=seccomp=unconfined --cap-drop=all --cap-add=SETFCAP --entrypoint /usr/bin/unshare)
AS=(--user --map-user=10001 --map-group=0 -- /opt/twentyy/repo/libexec/entrypoint)
EXEC=(exec --user 10001:0)

gate_tools() {
    PLAYWRIGHT_BROWSERS_PATH="$(nix build --inputs-from . --no-link --print-out-paths nixpkgs#playwright-driver.browsers 2>/dev/null)" \
        PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS=true nix shell .#gate-tools "$@"
}

# A pod has no network, so the host reaches it through a unix socket: a TCP
# port on this machine's loopback, forwarded to the socket.
BRIDGE=
bridge() {
    for _ in $(seq 1 60); do [ -S "$1" ] && break; sleep 0.5; done
    "$(nix build --inputs-from . --no-link --print-out-paths nixpkgs#socat 2>/dev/null)/bin/socat" "TCP-LISTEN:$2,bind=127.0.0.1,reuseaddr,fork" "UNIX-CONNECT:$1" 2>/dev/null &
    BRIDGE=$!
    for _ in $(seq 1 40); do curl -sf -o /dev/null "http://127.0.0.1:$2${3:-/healthz}" && break; sleep 0.5; done
}
unbridge() { [ -z "$BRIDGE" ] || kill "$BRIDGE" 2>/dev/null; BRIDGE=; }

# A pod reachable over ssh, the whole session inside `podman exec` (inside it
# is `runai exec`).  start_ssh_pod NAME RUNDIR [podman args]
start_ssh_pod() {
    local name="$1" run="$2"; shift 2
    [ -f "$run/key" ] || ssh-keygen -q -t ed25519 -N "" -f "$run/key"
    podman run -d "${POD[@]}" --name "$name" -v "$run/key.pub:/ssh-key.pub:ro" "$@" "$BASED" "${AS[@]}" bash -c \
        'mkdir -p ~/.ssh; chmod 700 ~/.ssh; cat /ssh-key.pub > ~/.ssh/authorized_keys; chmod 600 ~/.ssh/authorized_keys; exec sleep infinity' >/dev/null
    cat > "$run/ssh_config" <<CFG
Host $name
    User ${SSH_USER:-jensen}
    IdentityFile $run/key
    IdentitiesOnly yes
    StrictHostKeyChecking no
    UserKnownHostsFile /dev/null
    LogLevel ERROR
    ProxyCommand $(command -v podman) ${EXEC[*]} -i $name /opt/twentyy/repo/libexec/sshd-inetd
CFG
    for _ in $(seq 1 40); do ssh -F "$run/ssh_config" "$name" true 2>/dev/null && return; sleep 0.5; done
    echo "cannot ssh into $name" >&2; ssh -F "$run/ssh_config" "$name" true; return 1
}
# The desktop client, told not to download anything.
client_settings() { # DATADIR SSH_CONFIG HOST
    mkdir -p "$1/User"
    cat > "$1/User/settings.json" <<CFG
{
  "remote.SSH.configFile": "$2",
  "remote.SSH.remotePlatform": { "$3": "linux" },
  "remote.SSH.useExecServer": false,
  "remote.SSH.localServerDownload": "off",
  "remote.SSH.showLoginTerminal": false,
  "remote.SSH.useLocalServer": true,
  "security.workspace.trust.enabled": false,
  "workbench.colorTheme": "Tokyo Night",
  "update.mode": "none",
  "extensions.autoUpdate": false,
  "telemetry.telemetryLevel": "off",
  "workbench.startupEditor": "none"
}
CFG
}
