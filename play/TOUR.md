# Playground

Nothing here has a network. `~/play` is yours to break; `./pod.sh reset` starts over.

## nvim (`cd shop; vi cart.py`)
- `<space><space>` files, `<space>/` grep, `<space>e` explorer
- line with `"12.0"`: basedpyright error. `import os` etc: `gd`, `gr`, `K`, `<space>ca`, `<space>cf`
- insert mode: type; no basedpyright popups
- surround: `gsaiw"` add, `gsd"` delete, `gsr"'` replace
- debug: `<space>db` on `print`, then `<space>dc`
- `total.nu`, `shell.nix`, `ci.yaml`, `pyproject.toml`, `README.md`: colours and errors

## git
- `lazygit` in `shop`: two edits waiting, diffs through delta; branch `discount`
- `git diff`, `git log -p discount`

## Files and media
- `yazi media`: image, GIF, video, SVG, PDF, WebP previews; `yazi data` for JSON, CSV, archive
- `bat cart.py`, `glow README.md`, `eza --tree`, `tldr tar`

## Data
- `sqlit`: `sqlite-play` (20000 rows) and `postgres-play` (password `play`)
- `twentyy passage-init`, then save a password in sqlit and look at `passage ls`
- `nu`, then `open data/sales.csv | group-by region --to-table | update items { get amount | math sum }`
- `jless data/events.json`, `jq -s 'length' data/events.json`

## Python
- `uv python list` (3.10 to 3.13), `uv venv -p 3.12 && source .venv/bin/activate.fish`

## Shell
- Ctrl-R atuin, Ctrl-T fzf, Alt-C, `z play`; Ctrl-X copies the line (OSC 52); `cat TOUR.md | yank`
- tmux: `Ctrl-a |`, `Ctrl-a -`, Shift+Enter in opencode
- `opencode` (opens in seconds; it has no model here), `btop`, `twentyy doctor`, `twentyy pids`

## From your desktop (another terminal, same machine)
- `./pod.sh vscode`: VS Code 1.115.0 into this pod
- `./pod.sh browser`: code-server at http://127.0.0.1:8115
