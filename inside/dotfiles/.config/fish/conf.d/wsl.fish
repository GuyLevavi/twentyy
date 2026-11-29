# Windows interop, on WSL only. `wsl-help` lists it.
test -n "$WSL_DISTRO_NAME"; or exit

function __wsl_win --description "Windows form of a path (default: here)"
    set -q argv[1]; or set argv .
    wslpath -w -- $argv[1]
end

function e --description "Open a path (default: here) in Windows Explorer; a file is selected"
    set -q argv[1]; or set argv .
    if not test -e $argv[1]
        echo "e: no such path: $argv[1]" >&2
        return 1
    end
    # Explorer exits 1 even when it worked.
    if test -d $argv[1]
        explorer.exe (__wsl_win $argv[1])
    else
        explorer.exe "/select,"(__wsl_win $argv[1])
    end
    return 0
end

function o --description "Open a file or URL with its Windows program"
    set -q argv[1]; or set argv .
    if string match -qr '^[a-z]+://' -- $argv[1]
        explorer.exe $argv[1]
    else
        explorer.exe (__wsl_win $argv[1])
    end
    return 0
end

function wpath --description "Print a path in Windows form and copy it"
    set -l p (__wsl_win $argv)
    or return
    echo $p
    printf %s $p | clip.exe
end

function wcd --description "cd to a Windows path (pasted, quotes and all; default: the clipboard)"
    set -l p (string join ' ' -- $argv)
    test -n "$p"; or set p (wpaste)
    cd (wslpath -u -- (string trim --chars '"\' ' -- $p))
end

function wpaste --description "Print the Windows clipboard"
    powershell.exe -NoProfile -Command 'Get-Clipboard -Raw' | string replace -a \r ''
end

function wshot --description "Save the image in the Windows clipboard to a file (default: shot.png)"
    set -q argv[1]; or set argv shot.png
    touch $argv[1]; or return
    set -l p (string replace -a "'" "''" -- (__wsl_win $argv[1]))
    powershell.exe -NoProfile -STA -Command "Add-Type -A System.Windows.Forms,System.Drawing; \$i=[Windows.Forms.Clipboard]::GetImage(); if(!\$i){exit 1}; \$i.Save('$p')"
    or begin
        echo "wshot: no image in the clipboard" >&2
        return 1
    end
end

function wnotify --description "Windows notification, e.g. after a long command: make; wnotify built"
    set -l m (string replace -a "'" "''" -- (string join ' ' -- $argv))
    powershell.exe -NoProfile -Command "Add-Type -A System.Windows.Forms,System.Drawing; \$n=New-Object Windows.Forms.NotifyIcon; \$n.Icon=[Drawing.SystemIcons]::Information; \$n.Visible=\$true; \$n.ShowBalloonTip(5000,'$WSL_DISTRO_NAME','$m','Info'); Start-Sleep 6; \$n.Dispose()" >/dev/null 2>&1 &
    disown 2>/dev/null
end

function wps --description "PowerShell here"
    if set -q argv[1]
        powershell.exe -NoProfile -Command (string join ' ' -- $argv)
    else
        powershell.exe -NoLogo
    end
end

function wsl-help --description "List the Windows macros"
    for f in e o wpath wcd wpaste wshot wnotify wps
        printf '  %-9s %s\n' $f (functions -Dv $f)[5]
    end
    printf '  %-9s %s\n' Alt-E "Explorer here" "prefix E" "Explorer in this tmux pane's directory"
end

status is-interactive; and bind alt-E 'e; commandline -f repaint'
