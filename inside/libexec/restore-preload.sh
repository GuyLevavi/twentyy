#!/usr/bin/env bash
# Sourced by non-interactive bash (BASH_ENV, set by libexec/opencode beside it).
#
# The opencode process runs with LD_PRELOAD neutralized (the RunAI GPU
# interceptors crash it), but every command the agent executes needs the
# original preload back or CUDA breaks. This restores the stash for any bash
# the shell.env plugin does not cover.
#
# No-op unless a stash exists, and idempotent under nesting.

# Not for nixpkgs' opencode wrapper, itself a bash script, which execs opencode.
if [ -n "${PRELOAD_ORIGINAL:-}" ] && [ "$0" != /opt/twentyy/current/bin/opencode ]; then
    export LD_PRELOAD="$PRELOAD_ORIGINAL"
fi
