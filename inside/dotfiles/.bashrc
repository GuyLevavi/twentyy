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
source <(carapace _carapace bash)
# bash-preexec otherwise installs itself one command late.
__bp_install
