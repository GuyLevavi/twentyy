function yank --description "Copy stdin to the clipboard: clip.exe on WSL, OSC 52 anywhere else"
    if command -q clip.exe
        clip.exe
    else
        # tmux (set-clipboard on) passes it on to the terminal.
        begin
            printf '\e]52;c;'
            base64 | tr -d '\n'
            printf '\a'
        end >/dev/tty
    end
end
