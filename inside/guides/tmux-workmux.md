# tmux and workmux

tmux keeps your shells running when the terminal closes, and splits one terminal into
panes. workmux builds on it: one git worktree and one tmux window per task, so several
opencode agents can work on the same repo without touching each other's files.

## tmux: what's different here

- **The prefix is Ctrl-a**, not Ctrl-b. Ctrl-a Ctrl-a sends a real Ctrl-a (start of line).
- `Ctrl-a |` splits side by side, `Ctrl-a -` one above the other, both in the same directory.
  `Ctrl-a h/j/k/l` moves between panes.
- `Ctrl-a c` new window, `Ctrl-a Ctrl-n` / `Ctrl-p` next and previous, `Ctrl-a d` detaches,
  `tmux a` comes back. `Ctrl-a R` reloads the config.
- **Copying:** `Ctrl-a [` for copy mode, `v` to start, `y` to copy. It lands in the Windows
  clipboard, also from a pod. The mouse selects too; hold Shift to let WezTerm select
  instead.
- **The status line** shows a pod's real CPU, memory and process limits, which `top` and
  btop can't. Yellow at 75%, red at 90%. On WSL there are none, so it's empty.
- Shift+Enter reaches opencode and nvim as Shift+Enter, through tmux.

Inside a pod, run tmux in the pod (`runai workspace exec <ws> -it -- tmux new -A -s main`) rather than
around `runai exec` on WSL: a dropped connection then leaves your shells running.

## workmux

```sh
cd ~/code/myproject              # a git repo, inside tmux
workmux add fix-loader           # branch + worktree + window, and switches to it
workmux add fix-loader -p "Make load_config read YAML too; tests in tests/test_config.py"
```

The worktree is `../myproject__worktrees/fix-loader`, the window `wm-fix-loader`: opencode on
top, a shell below. With `-p`, opencode starts on that prompt. This comes from twentyy's
`~/.config/workmux/config.yaml` (workmux's own default agent is claude, which isn't here);
run `twentyy link` once after the `git pull` that brings it.

The window name shows each agent's state: working, waiting for you, or done. `workmux
dashboard` lists all of them, across sessions, with a diff view.

When a task is done:

```sh
workmux merge          # from inside its worktree: rebases onto main, merges, removes it all
workmux remove         # or, with a merge request: push, and remove once it's merged
```

`workmux list` shows every worktree, `workmux open <name>` reopens a closed window.

## Gotchas

- **A worktree is a clean checkout.** No `.env`, no `.venv`, and direnv asks again, because
  `direnv allow` is per directory. Put this in the project's `.workmux.yaml`:

  ```yaml
  files:
    copy: [.env]
  post_create:
    - direnv allow
  ```

  With uv, the first `cd` makes the worktree's own venv (`uv sync`), in seconds.
- **In a pod, agents share the process budget.** Each opencode with its language servers
  costs dozens of processes. Watch `pids` in the status line, and `twentyy pids` when it's
  yellow.
