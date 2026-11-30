# A link into the twentyy repo: edit it there. Typed from fish, or chosen with
# `twentyy shell xonsh`; wired like the other shells.
$XONSH_SHOW_TRACEBACK = False
$VI_MODE = False
$COMPLETIONS_CONFIRM = True
$XONSH_PROMPT_AUTO_SUGGEST = True
$DIRENV_LOG_FORMAT = ""
$UPDATE_OS_ENVIRON = False

from pygments.token import Token as _T
from xonsh.tools import register_custom_style
register_custom_style("tokyonight", {
    _T.Keyword: "#bb9af7", _T.Name.Builtin: "#7dcfff", _T.Name.Function: "#7aa2f7",
    _T.String: "#9ece6a", _T.Number: "#ff9e64", _T.Operator: "#89ddff",
    _T.Comment: "#565f89", _T.Error: "#f7768e", _T.Text: "#c0caf5",
}, base="monokai")
$XONSH_COLOR_STYLE = "tokyonight"

aliases["ls"] = "eza --icons --group-directories-first"
aliases["ll"] = "eza -l --icons --git"
aliases["cat"] = "bat -p"
aliases["lg"] = "lazygit"

xontrib load -s direnv
execx($(starship init xonsh --print-full-init))
execx($(zoxide init xonsh), "exec", __xonsh__.ctx, filename="zoxide")
execx($(atuin init xonsh))
exec($(carapace _carapace xonsh))
