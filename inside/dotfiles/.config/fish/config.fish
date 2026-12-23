# A link into the twentyy repo: edit it there. Machine-local additions go in
# conf.d/local.fish (a real file).
for f in /opt/twentyy/etc/session.env $HOME/.config/twentyy/env
    test -r $f; and source $f
end
contains /opt/twentyy/current/bin $PATH /opt/twentyy/current/pythons
or set -gx PATH $HOME/.local/bin /opt/twentyy/repo/bin /opt/twentyy/current/bin $PATH

# Thread pools sized to the pod's CPU quota; the fish half of limits.sh, for a
# fish started directly (`runai exec -- fish`).
if not set -q OMP_NUM_THREADS; and test -r /sys/fs/cgroup/cpu.max
    read -l q p </sys/fs/cgroup/cpu.max
    if test "$q" != max
        set -l n (math "max(1, ceil($q / $p))")
        set -q TWENTYY_THREADS; and set n $TWENTYY_THREADS
        set -gx TWENTYY_CPUS $n
        for v in OMP_NUM_THREADS MKL_NUM_THREADS OPENBLAS_NUM_THREADS NUMEXPR_NUM_THREADS NUMEXPR_MAX_THREADS RAYON_NUM_THREADS GOMAXPROCS
            set -q $v; or set -gx $v $n
        end
    end
end
if test "$TWENTYY_PIN" != 0; and set -q TWENTYY_CPUS; and test -r /opt/twentyy/repo/libexec/limits.sh
    TWENTYY_PIN_PID=$fish_pid bash -c '. /opt/twentyy/repo/libexec/limits.sh' 2>/dev/null
end

status is-interactive; or exit
# Only the terminal's first shell (its session leader), not a fish typed inside another.
function fish_greeting
    read -l stat </proc/self/stat
    test (string split ' ' -- $stat)[6] = $fish_pid; and /opt/twentyy/repo/libexec/greet
end
# A remote emulator may announce a TERM we have no terminfo for.
infocmp $TERM >/dev/null 2>&1; or set -gx TERM xterm-256color

abbr --add -- g git
abbr --add -- lg lazygit
abbr --add -- ll 'eza -l --icons --git'
abbr --add -- lt 'eza --tree --icons --level=2'
command -q kubectl; and abbr --add -- k kubectl
alias ls 'eza --icons --group-directories-first'
alias cat 'bat -p'
alias tldr 'tldr --quiet'

fzf --fish | source
zoxide init fish | source
test "$TERM" != dumb; and starship init fish | source
atuin init fish | source
set -gx DIRENV_LOG_FORMAT ""
direnv hook fish | source
carapace _carapace fish | source
