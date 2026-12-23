# opencode with our model

## Your key

opencode needs `TWENTYY_LLM_KEY`.

- **WSL:** `TWENTYY_LLM_KEY=sk-...` in `~/.config/twentyy/secrets.env` (`twentyy link` made it,
  0600).
- **Pod:** from a RunAI credential mapped to an environment variable, never a plain value and
  never a file on the PVC: others can read both. Steps in the repo's README, "Your keys".

Start it as `opencode` (twentyy's launcher, the default on PATH). It reads the key; the raw
binary doesn't.

## Things that aren't obvious

- **Start it in the project root, from the shell you work in.** It inherits your venv and
  direnv variables, and its commands run there.
- **Shift+Enter or Ctrl+J** for a new line. Enter sends.
- **Everyone gets the same rules** from `~/.config/opencode/AGENTS.md`: offline, smallest
  change, run the tests, ask before `rm -rf` or any `git push`, never read secrets. A
  project's own `AGENTS.md` comes on top and wins: put the test and lint commands there.
- **Keep `~/.config/opencode/opencode.json` as the link it is.** It carries the provider and
  model. Your own settings go in a project's `opencode.json`.

## codegraph and rtk

Both are there to save a small model's context.

- **codegraph:** run `codegraph init` once per project root (or per workmux worktree), offline,
  under a minute. The model then asks `codegraph_explore` "what calls X / what breaks if I
  change X" and gets the code back with line numbers, instead of grepping and reading whole
  files. It keeps itself current while opencode runs; `.codegraph/` ignores itself in git. It
  misses dynamic calls, so `rg` before you trust "nothing uses this".
- **rtk:** the shell commands opencode runs (git, tests, builds) come back shortened. Files
  are still read in full. If the model needs a command's whole output, it reruns it as
  `RTK_DISABLED=1 <command>`, and so can you.

## A small model needs small tasks

- One task per message, with the file or function named and how to check it: "In
  `@train.py`, default `--lr` to 3e-4; `pytest tests/test_args.py` should pass."
- For anything bigger, **plan first** (Tab), agree on steps, then Tab back to build.
- **`/new` per task.** Long sessions confuse it.
- Review with `git diff` or lazygit before you commit.

## When it doesn't work

- **"unauthorized" or no reply:** the key. In a pod, `test -n "$TWENTYY_LLM_KEY" && echo set`.
  Don't print the key.
- **No model to pick:** `twentyy link`, then `twentyy doctor`.
- **"codegraph: no index":** `codegraph init` in the project root.
- **In a pod, GPU commands fail only under opencode:** tell the maintainers. The launcher
  hides RunAI's GPU preloader from opencode and gives it back to the commands it runs; a new
  RunAI may move it.
