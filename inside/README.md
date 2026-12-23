# twentyy

Our terminal toolchain, set up in one go and with no internet: nvim, VS Code, opencode, git
with lazygit and delta, fish/nu shells, yazi, sqlit, Python 3.10 to 3.13 with uv, and about
100 more tools. Everything comes from this repo and its package registry. It runs in a WSL
distro on your PC and in RunAI pods, with the same tools and settings in both.

## Set it up on Windows

You need Git for Windows. Then, in cmd:

```bat
git clone https://<gitlab>/<group>/twentyy.git %USERPROFILE%\twentyy
cd %USERPROFILE%\twentyy
setup.cmd
```

- You'll get two admin prompts (one for WSL, one for the company CA) and one restart. After
  you log in again, setup carries on by itself.
- It installs WSL, a `twentyy` Ubuntu distro, WezTerm, VS Code 1.115.0 with its extensions,
  and the JetBrainsMono Nerd Font.
- It never touches an existing twentyx distro, and any config file that is already yours is
  left alone (ours goes beside it as `*.twentyy`).
- Running it again is safe: it only does what is missing.

If the project asks for a login, first run `set GITLAB_TOKEN=<your token, read_api scope>`.

Then open **WezTerm**. It starts in the twentyy distro. In it, run `code .` to open VS Code
on that folder.
Your Windows profile (Desktop, Downloads) is at `~/win`.

**Don't update VS Code.** The servers match 1.115.0 exactly, so a newer VS Code can't connect.
Auto-update is off in its settings.

## In a RunAI pod

Use an image tagged `latest-<variant>` (for example `latest-vscode-pytorch`) from this project's
registry. Your home is
`/data/<you>/twentyy`. Coming from twentyx? Run `twentyy import` once to copy over your shell
history, zoxide, ssh and glab login. It never changes the old home.

## Everyday commands

| | |
|---|---|
| `twentyy doctor` | checks the setup and names what's wrong. Start here |
| `twentyy update` | installs the newest release (WSL; pods get a new image instead) |
| `twentyy rollback` | goes back to the previous release (WSL) |
| `twentyy link` | relinks the dotfiles after a `git pull` |
| `twentyy shell nu` | changes your shell: `fish` (default), `nu` or `bash` |
| `twentyy pids` | what is using the pod's process budget |

## Guides

Short how-tos are in [`guides/`](guides/README.md), and in the project's wiki: the tools and
what to reach for, direnv with Python venvs, opencode with our model, tmux and workmux, the RunAI CLI, WSL and Windows, podman. `glow guides`
reads them in the terminal.

## Your own settings

`twentyy link` puts symlinks from `dotfiles/` into your home. **A symlink is shared, a real
file is yours.** To change something for yourself only, replace the link with a real file:

```sh
cp --remove-destination "$(readlink -f ~/.config/starship.toml)" ~/.config/starship.toml
```

`twentyy link` never overwrites a real file. It only lists it. To change something for
everyone on WSL, edit it in `~/twentyy/dotfiles` (the link target), commit, and open a merge
request. Pods get it with the next image.

Your git name and email go in `~/.gitconfig`:
`git config --global user.name "…"` and `git config --global user.email "…"`.

## Your keys: opencode and GitLab

Two secrets, both optional: `TWENTYY_LLM_KEY` (opencode's model key) and `GITLAB_TOKEN` (a
GitLab token with `read_repository` and `write_repository`, for git and `twentyy update`). git
gets `GITLAB_TOKEN` only for this project's GitLab. Never commit either, and never put them in
a project's `.env`.

### On WSL

Your distro is yours alone, so a file is enough. `twentyy link` made it, readable only by you:

```sh
$EDITOR ~/.config/twentyy/secrets.env
```

```sh
TWENTYY_LLM_KEY=sk-...
GITLAB_TOKEN=glpat-...       # optional here: git already uses your Windows login
```

opencode (also from VS Code), git and `twentyy update` read it when they start: nothing to
restart. `twentyy doctor` checks that it is `0600`.

### In a RunAI pod

Here the file is the wrong place. Every pod runs as the same user on a shared PVC, so anyone
with a pod on it can read your `/data/<you>/twentyy`. Instead, give the pod the keys as
environment variables **from a credential**:

1. In the RunAI UI: your avatar > **Settings** > **+ CREDENTIAL** > **Generic secret**. Name it
   (for example `twentyy-keys`) and add `TWENTYY_LLM_KEY` and, if you push from the pod,
   `GITLAB_TOKEN`. A user credential is visible only to you.
2. In the workload form, under **Environment variables**, add each one with **Credential** as
   the source (not a plain value), naming `twentyy-keys` and the key.

A variable typed as a plain value in the workload form is stored in the workload's spec, and
everyone who can see the workload (your project, often other teams' admins) can read it.
A credential keeps the value out of the spec. The value is still in the running pod's
environment, so anyone who can `exec` into that pod can see it. Don't share your pods.

If your RunAI has no user credentials, ask the admins for a Kubernetes secret in your
project and use it the same way. As a last resort, put the file on the PVC, knowing that
others can read it.

## When something breaks

1. `twentyy doctor`
2. On Windows, rerun `setup.cmd -Log %TEMP%\twentyy-setup.log` and send the end of that log.
3. On WSL, go back to the previous release with `twentyy rollback`.

## For maintainers

- `local/` holds this site's settings. `ci.env` has the GitLab address, project and images,
  `ca-bundle.crt` the company CA, and `opencode.json` opencode's provider and model. Nothing
  outside this repo has them. For images, the model needs `"attachment": true` and
  `"modalities": {"input": ["text", "image"], "output": ["text"]}`.
- Releases arrive as a folder. `./publish.sh <folder>` uploads it, then bump `RELEASE` (or
  `windows/KIT` for a new Windows kit) and push.
- `.gitlab-ci.yml` builds the pod images on every push to `main`.
