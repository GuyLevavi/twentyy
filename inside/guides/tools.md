# The tools, and what to reach for

Everything here is in twentyy, on WSL and in pods, with no internet. `tldr <tool>` gives
examples for most of them, offline. The full list is `REQUIRED` in this repo.

## Shell

| Tool | Use it for |
|---|---|
| fish | the default shell. `twentyy shell nu` (or `bash`) switches; `twentyy shell fish` comes back |
| fastfetch | what a new terminal, ssh login or tmux window shows: the pod or PC you are on, its limits and GPUs. `TWENTYY_GREET=0` in `~/.config/twentyy/env` turns it off |
| starship | the prompt: git state, the venv, ⎈ and the pod's name in a pod |
| zoxide | `z proj` jumps to the directory you visit most that matches `proj`. `zi` picks from a list |
| atuin | **Ctrl-R**: history search across every shell and session |
| fzf | **Ctrl-T** pastes a file, **Alt-C** cds into a directory |
| direnv | per-project variables and venvs: [direnv + fish + Python venvs](direnv-python.md) |
| carapace | completions for hundreds of CLIs (kubectl, glab, git, …), in fish and nu |
| tmux | prefix **Ctrl-a**. `Ctrl-a |` and `Ctrl-a -` split, `Ctrl-a h/j/k/l` moves, `Ctrl-a d` detaches |
| workmux | one git worktree per tmux window, for running several agents side by side |

Short forms: `g` is git, `lg` is lazygit, `ll` and `lt` list and tree with eza, `k` is
kubectl. `ls` is eza and `cat` is bat.

## Find and read

| Tool | Use it for |
|---|---|
| `rg` | search file contents. Skips `.gitignore`d files; `rg -uu` searches everything |
| `fd` | find files by name: `fd conf`, `fd -e py` |
| `bat` | a file with colours and line numbers |
| `eza` | `ls` with git status and icons |
| yazi | a file manager in the terminal, with image, video and PDF previews. `q` quits |
| `jq`, `yq` | JSON and YAML: `jq '.items[].name'`, `yq '.spec' file.yaml` |
| `jless` | browse a big JSON file |
| `glow` | read Markdown, like this guide: `glow guides/tools.md` |
| `dust`, `procs`, `sd` | `du`, `ps` and `sed s///`, easier |

## Git

| Tool | Use it for |
|---|---|
| lazygit (`lg`) | stage hunks, commit, rebase, resolve conflicts. `?` shows the keys |
| delta | every `git diff` and `git log -p` is coloured side by side |
| `glab` | GitLab from the terminal: `glab mr create`, `glab mr list`, `glab ci view` |
| git-lfs | large files |

## Editors and the agent

- **VS Code**: `code .` on WSL. In a pod, use the `vscode-*` image's browser IDE or connect
  Remote-SSH. Python, Jupyter, debugger, GitLab, direnv and database extensions are in.
- **nvim** (LazyVim): `vi file`. `<space><space>` finds files, `<space>/` searches,
  `<space>e` is the explorer. Every plugin is preinstalled; nothing clones.
- **opencode**: the coding agent, on our model. [opencode](opencode.md). To try: `opencode2`, `pi`,
  `pi-roam`, and `opencode web` in the browser: [experimental agents](agents.md).
- **ruff** (lint and format), **basedpyright** (types): `ruff check`, `ruff format`,
  `basedpyright`.

## Python

- `uv`: venvs and installs. `uv venv`, `uv pip install`, `uv sync`, `uv run script.py`.
  `uv python list` shows 3.10 to 3.13.
- In a pod, the base image's Python has torch. [direnv + fish + Python venvs](direnv-python.md)
  shows how to use it from a venv.

## Data

| Tool | Use it for |
|---|---|
| sqlit | a TUI for PostgreSQL and SQLite |
| rainfrog, vi-mongo | vim-keyed TUIs for SQL and MongoDB |
| `psql`, `sqlite3`, `mongosh` | the plain clients |
| `kcat`, `kafkactl` | Kafka |
| posting | HTTP and GraphQL requests, in a TUI |
| `s5cmd` | S3, fast: `s5cmd ls s3://bucket/`, `s5cmd cp 's3://b/dir/*' ./dir/` |
| `ffmpeg`, `ffprobe` | video |

## Watching a job

- **btop**: CPU, memory, processes and GPUs (keys 5 to 7 show the GPUs).
- **tmux's status line** shows the pod's real CPU, memory and process limits, which
  btop can't (it sees the node).
- `nvidia-smi` (from the GPU runtime) for per-process GPU memory.
- `twentyy pids`: what is using the pod's process budget.
- `strace`, `lsof`, `procs` when something hangs.

## Cluster and containers

- `kubectl`, `k9s`, `stern` (logs from many pods), `helm`, `kubectx`/`kubens`, `oc`. These need
  the API server, so they're for WSL.
- `skopeo` (copy and inspect images without pulling), `dive` (what's in each layer).
- podman on WSL: [podman](podman.md).

## twentyy itself

| | |
|---|---|
| `twentyy doctor` | checks the setup and names what's wrong. Start here |
| `twentyy update` / `rollback` | the newest release, or back to the previous one (WSL) |
| `twentyy link` | relinks the dotfiles after a `git pull` |
| `twentyy import` | brings history, zoxide, ssh and glab login over from twentyx, once |
