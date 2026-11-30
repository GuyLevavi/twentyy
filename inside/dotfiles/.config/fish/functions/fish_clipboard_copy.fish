function fish_clipboard_copy --description "Ctrl-X: fish's own looks for wl-copy and xsel, which pods lack"
    set -l text (commandline --current-selection | string collect)
    test -n "$text"; or set text (commandline | string collect)
    printf %s $text | yank
end
