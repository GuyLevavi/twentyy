# opencode with our model

opencode is a coding agent in the terminal. It reads your code, runs commands and edits
files. Here it talks to our own model on the internal network; nothing leaves the building.

## Once: your key

opencode needs `TWENTYY_LLM_KEY`.

- **WSL:** put it in `~/.config/twentyy/secrets.env` (`twentyy link` made it, readable only by
  you): `TWENTYY_LLM_KEY=sk-...`. opencode reads it each time it starts.
- **Pod:** give the pod the key from a RunAI credential, never as a plain value and never in a
  file on the PVC. The steps are in the repo's README, under "Your keys".

## Every time

```sh
cd ~/code/myproject
opencode
```

Start opencode **in the project root**, from the shell you work in: it gets your venv and
direnv variables. In VS Code, run it in the integrated terminal.

| Key | Does |
|---|---|
| Enter | sends |
| Shift+Enter or Ctrl+J | a new line |
| `@file` | puts a file into the message |
| `!cmd` | runs a shell command and shows the model its output |
| Tab | switches between **build** (edits) and **plan** (reads and proposes only) |
| `/new` | a fresh session |
| `/undo` | takes back the last change it made |
| Esc | stops it |

## What it already knows

- **`~/.config/opencode/AGENTS.md`** gives everyone the same working rules: the machine is
  offline, use `rg`/`fd`/`uv`, make the smallest change, check with the project's tests, ask
  before `rm -rf` or any `git push`, never read secrets.
- **A project's own `AGENTS.md`** comes on top and wins. Put in it what the model can't guess:
  how to run the tests, the lint command, which folders not to touch. `/init` drafts one.
- The language servers (basedpyright, ruff, …) tell it about errors after each edit.

## Getting good results from a small model

Our model is smaller than the ones you may know from outside. It does well with:

- **One task at a time, said precisely.** "In `train.py`, make `--lr` default to 3e-4 and
  add it to the README's table" beats "clean up the training options".
- **Names.** Point at the file or function (`@train.py`, `load_config`). It saves it a search.
- **The check.** Tell it how you'll know it worked: "`pytest tests/test_data.py` should pass".
- **Plan first** for anything bigger: Tab to plan, agree on the steps, Tab back to build.
- **`/new` often.** A long session gets confused. Start fresh per task.

Review what it changed before you commit: `git diff`, or lazygit.

## Several agents at once

workmux gives each task its own git worktree and tmux window, so agents don't edit the same
files: `workmux add fix-loader` in a repo, inside tmux. The status bar shows which agent is
working, waiting or done. `workmux --help` has the rest.

## Your own settings

Settings for one project go in an `opencode.json` in its root; opencode merges it with ours.
Your own skills go in `~/.config/opencode/skills/<name>/SKILL.md`, beside the shipped ones.
Keep `~/.config/opencode/opencode.json` as the link it is: it carries the provider and model.

## When it doesn't work

- **"unauthorized" or no reply:** the key. On WSL, check `~/.config/twentyy/secrets.env`; in a
  pod, `test -n "$TWENTYY_LLM_KEY" && echo set`. Don't print the key itself.
- **No model to pick:** `twentyy link` didn't find the provider. Run it again; `twentyy doctor`.
- **In a pod, GPU commands fail only under opencode:** tell the maintainers. opencode hides
  RunAI's GPU preloader from itself and gives it back to the commands it runs; a new RunAI
  may change its path.
