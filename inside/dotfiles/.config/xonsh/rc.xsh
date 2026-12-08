# A link into the twentyy repo: edit it there. Typed from fish, or chosen with
# `twentyy shell xonsh`; wired like the other shells.
$XONSH_SHOW_TRACEBACK = False
$VI_MODE = False
$COMPLETIONS_CONFIRM = True
$XONSH_PROMPT_AUTO_SUGGEST = True
$DIRENV_LOG_FORMAT = ""
$UPDATE_OS_ENVIRON = False

aliases["ls"] = "eza --icons --group-directories-first"
aliases["ll"] = "eza -l --icons --git"
aliases["cat"] = "bat -p"
aliases["lg"] = "lazygit"

xontrib load -s direnv
execx($(starship init xonsh --print-full-init))
execx($(zoxide init xonsh), "exec", __xonsh__.ctx, filename="zoxide")
execx($(atuin init xonsh))
exec($(carapace _carapace xonsh))
