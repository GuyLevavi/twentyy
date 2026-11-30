#!/usr/bin/env bash
# Thread caps sized to the pod's CPU quota. Sourced, never executed: by the
# entrypoint (so code-server and everything under it inherit them) and by
# every bash, which is the login shell `runai exec` starts. fish carries a
# copy of the same few lines in dotfiles/.config/fish/config.fish.
#
# Why: OpenMP, MKL, OpenBLAS and torch size their pools from the HOST's core
# count, not the cgroup's. A 16-CPU pod on a 128-core node gets 128 threads per
# process, then the same again in every worker. Every thread is a PID in the
# pids cgroup, and once pids.max is reached nothing can fork or spawn a thread,
# not even a shell: "Resource temporarily unavailable (os error 11)". Long
# before that, oversubscription is what makes CFS throttle the pod.
#
# Only fills what is unset, so an explicit `export OMP_NUM_THREADS=...` wins.
# TWENTYY_THREADS overrides the computed value for all of them at once.
#
# Fork-free on purpose: this runs when the pod may already be out of PIDs.

__twentyy_quota_cpus() {
    local q p
    if [ -r /sys/fs/cgroup/cpu.max ]; then
        read -r q p < /sys/fs/cgroup/cpu.max || return 1
        [ "$q" = max ] && return 1
    elif [ -r /sys/fs/cgroup/cpu/cpu.cfs_quota_us ]; then
        read -r q < /sys/fs/cgroup/cpu/cpu.cfs_quota_us || return 1
        read -r p < /sys/fs/cgroup/cpu/cpu.cfs_period_us || return 1
        [ "$q" -gt 0 ] 2>/dev/null || return 1
    else
        return 1
    fi
    TWENTYY_CPUS=$(( (q + p - 1) / p ))
    [ "$TWENTYY_CPUS" -ge 1 ] || TWENTYY_CPUS=1
}

if [ -n "${TWENTYY_THREADS:-}" ] || __twentyy_quota_cpus; then
    TWENTYY_CPUS="${TWENTYY_THREADS:-$TWENTYY_CPUS}"
    export TWENTYY_CPUS
    # GOMAXPROCS: Go only reads the cgroup quota itself from 1.25 on, and
    # binaries you did not build (the runai CLI) may be older.
    for __v in OMP_NUM_THREADS MKL_NUM_THREADS OPENBLAS_NUM_THREADS \
               NUMEXPR_NUM_THREADS NUMEXPR_MAX_THREADS RAYON_NUM_THREADS \
               GOMAXPROCS; do
        [ -n "${!__v:-}" ] || export "$__v=$TWENTYY_CPUS"
    done
    unset __v
fi
unset -f __twentyy_quota_cpus

# Read pids.current and pids.max into TWENTYY_PIDS_CUR / TWENTYY_PIDS_MAX.
# Returns 1 when there is no pids controller or no limit.
# shellcheck disable=SC2034  # both globals are read by the caller
twentyy_pids_usage() {
    local d
    for d in /sys/fs/cgroup /sys/fs/cgroup/pids; do
        [ -r "$d/pids.max" ] || continue
        read -r TWENTYY_PIDS_MAX < "$d/pids.max" || return 1
        read -r TWENTYY_PIDS_CUR < "$d/pids.current" || return 1
        [ "$TWENTYY_PIDS_MAX" != max ]
        return
    done
    return 1
}

# On unless TWENTYY_PIN=0: pin this process, and so everything it starts, to
# TWENTYY_CPUS of the CPUs it may use. Bun, JavaScriptCore, Node, Rust and Go
# size their pools from the CPUs they can see, which in a pod is the whole node.
# The window starts at an offset from the hostname, so pods on one node do not
# all crowd onto CPU 0..N-1. Costs one fork (taskset); skipped when it has none.
__twentyy_pin() {
    local ts="/opt/twentyy/current/bin/taskset" k v r a b i h=0 c
    local cpus=() pick=()
    [ "${TWENTYY_PIN:-1}" = 1 ] && [ -n "${TWENTYY_CPUS:-}" ] && [ -x "$ts" ] || return 0
    while read -r k v; do [ "$k" = Cpus_allowed_list: ] && break; done < /proc/self/status
    [ "$k" = Cpus_allowed_list: ] || return 0
    for r in ${v//,/ }; do
        a="${r%-*}" b="${r#*-}"
        for (( i = a; i <= b; i++ )); do cpus+=("$i"); done
    done
    [ "${#cpus[@]}" -gt "$TWENTYY_CPUS" ] || return 0
    local host="${HOSTNAME:-}"
    for (( i = 0; i < ${#host}; i++ )); do printf -v c '%d' "'${host:i:1}"; h=$(( h + c )); done
    for (( i = 0; i < TWENTYY_CPUS; i++ )); do
        pick+=("${cpus[(h + i) % ${#cpus[@]}]}")
    done
    v="${pick[*]}"
    "$ts" -cp "${v// /,}" "${TWENTYY_PIN_PID:-$$}" >/dev/null 2>&1 || :
}
__twentyy_pin
unset -f __twentyy_pin
