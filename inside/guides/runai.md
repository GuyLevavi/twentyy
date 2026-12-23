# The RunAI CLI

From WSL, the `runai` CLI opens a shell in your workspace, forwards a port, and shows logs,
without the browser. In a pod it isn't needed.

## Install it once

It isn't part of twentyy: the CLI must match our cluster's version, so it comes from the
cluster itself. In the RunAI UI: **Help (?) > Researcher Command Line Interface > Linux**. Run
the installer and pick `~/.local/bin` as the path (already on PATH).

```sh
runai version
runai login sso                   # WSL has no browser: open the link it prints in Windows
runai project set <project>       # once; every command below uses it
```

Commands below are the v2 CLI. If `runai workspace` is unknown, yours is v1: use
`runai exec <ws> -it -- ...` and `runai bash <ws>` instead.

## Into the workspace

```sh
runai workspace list
runai workspace exec <ws> -it -- tmux new -A -s main
```

**Always go in through tmux.** An exec connection drops on any network blip, and whatever it
started (nvim, opencode, language servers) keeps running in the pod and holding its process
budget. With tmux, running the same line again reattaches instead. `runai workspace bash <ws>`
is quicker for a one-off look; it starts your shell (fish) too.

Run a single command: `runai workspace exec <ws> -- twentyy pids`. That one still works when
the pod is too full to start a shell, so retry it until it gets in.

## Ports: Jupyter, TensorBoard, a dev server

```sh
runai workspace port-forward <ws> --port 6006            # TensorBoard at http://localhost:6006
runai workspace port-forward <ws> --port 8888:8888       # local:pod
```

It runs until Ctrl-C. Open the address in your Windows browser (`o http://localhost:6006`).

## Everyday

| | |
|---|---|
| `runai workspace describe <ws>` | status, image, GPUs, events: why it's pending or crashing |
| `runai workspace logs <ws>` | the container's own output |
| `runai workspace suspend <ws>` / `resume <ws>` | free its GPUs and get them back later; the PVC stays |
| `runai workspace delete <ws>` | gone for good (the PVC stays) |

## Making a workspace

Use the UI. The keys (`TWENTYY_LLM_KEY`, `GITLAB_TOKEN`) must come from a credential there,
not a plain value, and the form is where that's easy to get right (the repo's README, "Your
keys"). Pick an image tagged `latest-<variant>` from this project's registry, such as
`latest-vscode-pytorch`.

## Gotchas

- **`runai workspace attach` is not a shell.** It connects to the container's main process,
  with no TTY. Use `exec -it` or `bash`.
- **Colours and keys:** use WezTerm. The pod has its terminfo, and Shift+Enter works through
  tmux to opencode.
- **"pod is not running" right after submitting:** add `--wait-timeout 5m` to `exec` or
  `bash`, or watch `describe`.
- **The login expires.** Run `runai login sso` again when a command says unauthorized. Plain
  `runai login` tries to open a browser, which WSL doesn't have.
