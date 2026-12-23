# direnv + fish + Python venvs

`cd` into a project and its venv and variables are on. `cd` out and they're gone.

## Core facts

- **`.envrc` is always bash**, even though your shell is fish. direnv runs it in bash and
  hands fish the difference. Never use `activate.fish` in `.envrc`.
- **The hook is already on** in fish, nu and bash (twentyy's dotfiles). Don't add
  `direnv hook fish | source` again.
- After you create or edit `.envrc`, run `direnv allow`. `direnv reload` runs it again.
- Leaving the directory unsets everything.
- twentyy keeps direnv quiet (`DIRENV_LOG_FORMAT=""`). To see what it loads,
  run `set -e DIRENV_LOG_FORMAT` in that shell, or `direnv status`.

## Which Python

twentyy has no `python3` of its own, so `python3` is the machine's:

| Where | `python3` | Others |
|---|---|---|
| WSL | Ubuntu's 3.12, with `venv` and pip | `uv` finds 3.10 to 3.13 from twentyy (`uv python list`) |
| Pod | the base image's, **with torch** | same |

uv never downloads a Python here. If a project asks for one that isn't listed, pin one
that is: `uv python pin 3.12`.

## Minimal .envrc

```bash
source .venv/bin/activate     # sets VIRTUAL_ENV, puts .venv/bin first on PATH
export FOO=bar                # plain variables
dotenv_if_exists .env         # KEY=value lines from .env
```

Or `layout python3` (direnv's own): it makes and activates a venv in `.direnv/python-3.x/`.

## Make it and install, with uv (recommended)

```bash
watch_file pyproject.toml uv.lock
[[ -d .venv ]] || uv sync
source .venv/bin/activate
dotenv_if_exists .env
```

`uv sync` is fast enough that you can run it every time instead (`uv sync -q` in place of
the second line), so the venv always matches `uv.lock`.

## Make it and install, with pip

```bash
watch_file requirements.txt
[[ -d .venv ]] || python3 -m venv .venv
source .venv/bin/activate
if [[ ! -f .venv/.installed || requirements.txt -nt .venv/.installed ]]; then
  pip install -r requirements.txt && touch .venv/.installed
fi
dotenv_if_exists .env
```

The stamp file keeps pip from running on every `cd`.

## In a pod, with the image's torch

A plain venv can't see the base image's torch, and installing your own is gigabytes on the
PVC. Let the venv see the image's packages:

```bash
watch_file pyproject.toml uv.lock
[[ -d .venv ]] || uv venv --system-site-packages --python "$(command -v python3)"
source .venv/bin/activate
```

Then `uv pip install` what the image lacks. Don't put `torch` in that venv's requirements,
or pip replaces the image's build with one that may not match the GPU driver.

## Gotchas

- **The prompt shows the venv.** starship prints its name; there's no `(.venv)` prefix,
  because direnv can't change fish's prompt.
- **Slow installs print a warning.** It's harmless. To wait longer before it, put
  `set -gx DIRENV_WARN_TIMEOUT 1m` in `~/.config/fish/conf.d/local.fish` (a real file, yours).
- **A venv from twentyx doesn't work here.** Its python lived in twentyx's Nix store. twentyy
  says so at the prompt. Remake it: `rm -rf .venv`, then `direnv reload`.
- **Don't set CA paths in `.envrc` or `.env`.** `SSL_CERT_FILE`, `REQUESTS_CA_BUNDLE` and
  friends are already set to the company bundle. A path that doesn't exist here (twentyx's
  `/var/lib/airgap-env/...`) is replaced, with a one-line notice naming the variable.
- **Gitignore `.env` and `.direnv/`.** Committing `.envrc` is fine if it holds no secrets.
  `TWENTYY_LLM_KEY` and `GITLAB_TOKEN` never go in a project's `.env`: they live in
  `~/.config/twentyy/secrets.env`.
- **VS Code** reads `.envrc` too (the direnv extension is installed). It asks to allow it the
  first time. Pick `.venv/bin/python` as the interpreter.
- **opencode** started from the project's shell gets the same environment, venv included.
