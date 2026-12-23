# shellcheck shell=bash
# The environment every coding agent starts with; sourced by opencode and agent.
#
# RunAI's GPU-fractioning preloaders crash opencode, but every command it runs
# needs them or CUDA breaks. So the agent starts without them, the original is
# stashed, and restore-preload.sh puts it back in every bash it spawns.
BIN=/opt/twentyy/current/bin

# agent_env [ELF]: with the binary whose glibc the agent runs on, LD_PRELOAD
# becomes that libc (already loaded, a no-op; some CUDA shims branch on unset).
# Only for an agent that resets it for its children (preload.ts): it kills /bin/bash.
agent_env() {
    local interp libc
    # shellcheck source=/dev/null
    [ ! -r /opt/twentyy/etc/session.env ] || . /opt/twentyy/etc/session.env

    # The inner provider reads TWENTYY_LLM_KEY: a pod's Kubernetes secret, or secrets.env.
    if [ -z "${TWENTYY_LLM_KEY:-}" ] && [ -r "$HOME/.config/twentyy/secrets.env" ]; then
        set -a
        # shellcheck source=/dev/null
        . "$HOME/.config/twentyy/secrets.env"
        set +a
    fi

    export PRELOAD_ORIGINAL="${LD_PRELOAD:-}" # byte for byte
    if [ -n "${LD_PRELOAD:-}" ] && [[ "$LD_PRELOAD" =~ ${PRELOAD_PATTERN:-/runai/shared/} ]]; then
        # libc must come from the glibc the agent itself links, or it is a
        # GLIBC_PRIVATE lookup error. Probe without the interceptors.
        interp="$([ -z "${1:-}" ] || env -u LD_PRELOAD "$BIN/patchelf" --print-interpreter "$1" 2>/dev/null || true)"
        libc="${interp%/*}/libc.so.6"
        if [ -n "$interp" ] && [ -e "$libc" ]; then export LD_PRELOAD="$libc"; else unset LD_PRELOAD; fi
    fi
    # Tool shells must be bash: fish ignores BASH_ENV.
    export SHELL="${AGENT_SHELL:-/bin/bash}"
    [ -z "$PRELOAD_ORIGINAL" ] || export BASH_ENV="$HERE/restore-preload.sh"
}

# In a pod, how the PC's browser gets to PORT; on WSL localhost is already shared.
web_hint() { # PORT
    [ -z "${RUNAI_JOB_NAME:-}" ] || printf 'From WSL first: runai workspace port-forward %s --port %s:%s\n' "$RUNAI_JOB_NAME" "$1" "$1" >&2
}

# On WSL, a page in a window of its own: Edge's app mode, as every Windows has Edge.
# Without it, the default browser.
app_window() { # URL
    [ -n "${WSL_DISTRO_NAME:-}" ] && [ -n "$1" ] || return 0
    powershell.exe -NoProfile -Command "Start-Process msedge '--app=$1'" > /dev/null 2>&1 < /dev/null \
        || explorer.exe "$1" || true
}
