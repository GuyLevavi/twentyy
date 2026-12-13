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
| `twentyy debs` | installs podman and the other native Ubuntu packages (WSL; setup runs it) |
| `twentyy extras` | mc and s5cmd into ~/.local/bin (WSL: setup runs it; pods: once per home) |
| `twentyy link` | relinks the dotfiles after a `git pull` |
| `twentyy shell nu` | changes your shell: `fish` (default), `nu`, `xonsh` or `bash` |
| `twentyy passage-init` | creates your password store, once |
| `twentyy secret NAME` | a stored secret: on WSL its passphrase is asked once, ever; in pods once per 8 hours |
| `twentyy pids` | what is using the pod's process budget |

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

## Pushing to GitLab

git never asks for a password in the terminal. On WSL it uses the login your Windows clone
already made (Git for Windows' credential manager). Anywhere else, and in pods, store a
GitLab token once (scopes `read_repository`, `write_repository`):

```sh
twentyy passage-init                 # once: your password store
passage insert git/<gitlab host>     # paste the token
```

git asks for the store's passphrase once per 8 hours.

## When something breaks

1. `twentyy doctor`
2. On Windows, rerun `setup.cmd -Log %TEMP%\twentyy-setup.log` and send the end of that log.
3. On WSL, go back to the previous release with `twentyy rollback`.

## For maintainers

- `local/` holds this site's settings. `ci.env` has the GitLab address, project and images,
  `ca-bundle.crt` the company CA, and `opencode.json` opencode's provider and model. Nothing
  outside this repo has them.
- Releases arrive as a folder. `./publish.sh <folder>` uploads it, then bump `RELEASE` (or
  `windows/KIT` for a new Windows kit) and push.
- `.gitlab-ci.yml` builds the pod images on every push to `main`.
