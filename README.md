# twentyy

The offline toolchain for RunAI pods and WSL: one complete tar, built by Nix outside.
Inner gets the tar and `inside/`, and never sees Nix.

## Try it here, with no network

```sh
./pod.sh build      # about 5 minutes after a change to the tools
./pod.sh play       # a shell with ~/play, something to try every tool on
./pod.sh vscode     # desktop VS Code 1.115.0 into the same pod
./pod.sh browser    # its code-server, at http://127.0.0.1:8115
./pod.sh test       # every gate, each in a fresh pod
```

Pods run with `--network=none`, as uid 10001, with no capabilities. The host reaches them
only through unix sockets and `podman exec`. Needs podman and Nix. `BASE=<image> ./pod.sh
build` swaps the base. `./pod.sh stop` ends the dev pod and its postgres.

## Layout

| | |
|---|---|
| `flake.nix`, `nix/` | the build. Inputs: nixpkgs, and workmux (not in nixpkgs) |
| `nix/packages.nix` | the one package list |
| `nix/nvim.nix`, `nix/vscode.nix` | plugins and parsers; VS Code and its extensions |
| `nix/tarball.nix` | the tar: `/nix/store` closure + `/opt/twentyy/releases/<ver>` + `current` |
| `inside/` | becomes the inner repo: `bin/twentyy`, `libexec/`, `dotfiles/`, `env`, `REQUIRED` |
| `pod/`, `pod.sh`, `play/` | the local stand-in for inner's CI, and the playground |
| `gates/` | what a release must pass |

`twentyy link` links `inside/dotfiles` into `$HOME`: a symlink is ours, a real file is yours.
`twentyy shell nu` (or fish, xonsh, bash) changes the interactive shell.

## Gates

- **doctor**: closure complete, dotfiles in place, every command in `inside/REQUIRED`, no network.
- **smoke**: each tool runs, themes, OSC 52 copy, sqlit and passage, offline Python, opencode
  against a hostile `LD_PRELOAD`, code-server, the WSL macros against stand-ins.
- **base**: on a stand-in for the pytorch bases, with an `/etc/passwd` it cannot write: ssh without
  root, the base's Python and torch in notebooks, an internal CA without root, passage with a
  typed passphrase, moving from twentyx.
- **shells**: fish, nu, xonsh and bash in a terminal: clean start, starship, atuin, zoxide,
  direnv, carapace.
- **nvim**: the first start with empty state, driven by keys, under strace. It fails on a WARN,
  a clone or download, or any network attempt, even a silent one.
- **yazi**: image and video previews on a fake terminal, in and out of tmux.
- **stress**: start-up times, big inputs, parallel use, and what is left behind.
- **vscode**: a probe in the pod asks VS Code what works (every extension, language servers, a
  debug session, notebooks on each Python), through code-server in a cut-off headless
  browser and through the desktop client over ssh.
- **launcher**: code-server behind RunAI's path, and what it survives.
- **ci**: publishing, CI and `twentyy update` against a local registry and package server.
- **windows** (`gates/windows.sh`, by hand, over an hour): `SETUP.ps1` on an empty Windows 11 VM with no
  network, from nothing to VS Code connected to the distro. `gates/windows/vm.sh install ISO` first.
- **release**: on the cut folder: parts lost and damaged on the way, the bundle, installing,
  updating and rolling back on a clean Ubuntu.

## Releasing

`./windows-kit.sh` writes the Windows side, only when an installer pin changes (raise
`inside/windows/KIT`). Inside, `./publish.sh` takes it like a release; then anyone clones the
inner repo on Windows and runs `setup.cmd`. `./debs.sh` likewise cuts the Ubuntu packages Nix
cannot provide on WSL (podman and its setuid helpers, `inside/debs.list`; raise `inside/DEBS`).

Raise `VERSION`, add its section to `NOTES.md`, commit, then `./release.sh`. It builds, runs every
gate and writes `dist/<ver>/` and `dist/<ver>-b64/`. Carry the second one. Inside, `sh
reassemble.sh` rebuilds it, or prints one line such as `RESEND 3 17-19`; outside, `./split.sh
--only "3 17-19" dist/<ver> OUT` makes just those parts again.

When inner already has the last release, `./delta.sh <old> <ver>` writes `dist/<ver>-from-<old>-b64/`:
only the store paths that changed cross. Inside, after reassemble.sh, `sh release/apply.sh <old
release folder>` rebuilds the tar (its sha256 checked) and leaves an ordinary release folder.

`./extras.sh N` builds static tools that ride beside a release (mc, s5cmd) as
`dist/extras-N-b64/`, in seconds and with no gates: inside, `publish.sh`, bump `inside/EXTRAS`,
and `twentyy extras` puts them in `~/.local/bin`.
