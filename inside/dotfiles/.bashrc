# A link into the twentyy repo: edit it there. Machine-local additions go in
# ~/.config/bashrc.d/*.sh (real files).
[ -r /opt/twentyy/etc/session.env ] && . /opt/twentyy/etc/session.env
[ -r ~/.config/twentyy/env ] && . ~/.config/twentyy/env
case ":$PATH:" in
    *:/opt/twentyy/current/bin:*) ;;
    *) export PATH="$HOME/.local/bin:/opt/twentyy/repo/bin:/opt/twentyy/current/bin:$PATH:/opt/twentyy/current/pythons" ;;
esac
[ -d /tmp/twentyy-debugpy ] || mkdir -p -m 700 /tmp/twentyy-jupyter /tmp/twentyy-debugpy 2>/dev/null
for f in ~/.config/bashrc.d/*.sh; do [ -r "$f" ] && . "$f"; done
unset f
[ -r /opt/twentyy/repo/libexec/limits.sh ] && . /opt/twentyy/repo/libexec/limits.sh

[[ $- == *i* ]] || return 0
HISTFILESIZE=100000
HISTSIZE=10000
shopt -s histappend
alias ls='eza --icons --group-directories-first' ll='eza -l' la='eza -a' cat='bat -p' tldr='tldr --quiet'

# bash stays the login shell (scripts, code-server tasks); interactive ones
# become the shell of your choice (`twentyy shell`, fish by default). The marker survives the exec, so a nested `bash` stays bash.
# Not for `bash -ic CMD`, which would lose the command (VS Code reads its environment so).
if [[ -z "${BASH_EXECS_FISH:-}" && -z "${BASH_EXECUTION_STRING+x}" && -x /opt/twentyy/current/bin/fish ]]; then
    export BASH_EXECS_FISH=1
    exec /opt/twentyy/repo/libexec/shell
fi
export BASH_EXECS_FISH=1

# `bash -ic CMD` needs none of the rest, and VS Code gives it 10 seconds.
[ -z "${BASH_EXECUTION_STRING+x}" ] || return 0

# A bash asked for on purpose gets what the other shells have.
for f in /opt/twentyy/current/share/bash-preexec/*.sh; do . "$f"; done
eval "$(fzf --bash)"
eval "$(starship init bash)"
eval "$(zoxide init bash)"
eval "$(atuin init bash)"
export DIRENV_LOG_FORMAT=""
eval "$(direnv hook bash)"
# As conf.d/python.fish, also before each command (bash-preexec), after direnv's export.
__twentyy_python() {
    local v
    if [ -r "${TWENTYY_CA:-}" ]; then
        for v in SSL_CERT_FILE REQUESTS_CA_BUNDLE CURL_CA_BUNDLE PIP_CERT GIT_SSL_CAINFO NODE_EXTRA_CA_CERTS; do
            [ -n "${!v:-}" ] && [ ! -r "${!v}" ] || continue
            echo "twentyy: $v=${!v} does not exist here; using $TWENTYY_CA (drop it from .envrc/.env)" >&2
            export "$v=$TWENTYY_CA"
        done
    fi
    [ -n "${VIRTUAL_ENV:-}" ] || return 0
    if [ ! -x "$VIRTUAL_ENV/bin/python" ]; then
        [ "${__twentyy_venv_said:-}" = "$VIRTUAL_ENV" ] || echo "twentyy: $VIRTUAL_ENV has no working python (made elsewhere?): deactivate; rm -rf $VIRTUAL_ENV; uv sync" >&2
        __twentyy_venv_said=$VIRTUAL_ENV
    else
        case ":$PATH:" in *":$VIRTUAL_ENV/bin:"*) ;; *) export PATH="$VIRTUAL_ENV/bin:$PATH" ;; esac
    fi
}
PROMPT_COMMAND="__twentyy_python${PROMPT_COMMAND:+;$PROMPT_COMMAND}"
preexec_functions+=(__twentyy_python)
source <(carapace _carapace bash)
# bash-preexec otherwise installs itself one command late.
__bp_install
