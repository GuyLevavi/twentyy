# WSL and Windows together

On WSL, twentyy has short commands and keys that reach Windows: Explorer, the clipboard,
notifications, Windows paths. `wsl-help` lists them in the terminal. Copying (Ctrl-X, `yank`,
tmux) also works in a pod, through the terminal; the rest is WSL only.

## Keys

| Key | Where | Does |
|---|---|---|
| Alt+E | fish | Explorer in the current directory |
| Ctrl-a E | tmux | Explorer in this pane's directory |
| Ctrl+Shift+O | WezTerm | pick a place (another WSL distro such as twentyx, PowerShell, cmd) and open it as a tab |
| Ctrl+Shift+Y | WezTerm | the same, as a new window |
| Ctrl+Shift+D / E | WezTerm | the same, as a pane to the right / below |
| Ctrl-X | fish | copies the command line to the Windows clipboard |

Right-clicking the **+** in WezTerm's tab bar shows the same list of places.

## Commands

| Command | Does |
|---|---|
| `e [path]` | Explorer here, or at `path`. Given a file, opens its folder with the file selected |
| `o file` / `o url` | opens it with its Windows program: a PDF in the PDF reader, a URL in the browser |
| `wpath [path]` | prints the Windows form (`\\wsl.localhost\twentyy\home\...`) and copies it |
| `wcd [path]` | cd to a Windows path. Paste it as is, quotes and backslashes too; with no argument it takes the clipboard |
| `wpaste` | prints the Windows clipboard: `wpaste > notes.txt` |
| `… \| yank` | copies to the Windows clipboard: `git log -1 \| yank` |
| `wshot [file]` | saves the image in the clipboard (after Win+Shift+S) to a file, `shot.png` by default |
| `wnotify msg` | a Windows notification: `make; wnotify built` |
| `wps [cmd]` | PowerShell here, or runs one PowerShell command |

## Your Windows files

`~/win` is your Windows profile: `~/win/Downloads`, `~/win/Desktop`. Drive C is `/mnt/c`.

Work on code inside WSL (`~/code/...`), not under `~/win` or `/mnt/c`. Files on the Windows
side are many times slower from Linux, and git, rg and Python all notice. Copy a download in
first: `cp ~/win/Downloads/data.csv .`

## VS Code and the rest

- `code .` opens VS Code on the current folder, connected to WSL.
- Windows programs run from the shell too: `notepad.exe file.txt`, `explorer.exe .`.
- In tmux, copying with the mouse or in copy mode (`v`, then `y`) also lands in the Windows
  clipboard.
