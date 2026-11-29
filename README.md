# twentyy

The offline toolchain for RunAI pods and WSL: one complete tar, built by Nix outside.
Inner gets the tar and `inside/`, and never sees Nix.

## Try it here, with no network

```sh
./pod.sh build      # about 5 minutes after a change to the tools
./pod.sh            # a shell in the pod; $HOME survives in a volume
./pod.sh test       # doctor, smoke and nvim gates, each in a fresh pod
```

Every pod runs with `--network=none`. `./pod.sh` alone never builds or pulls. It needs
podman; `build` also needs Nix. `BASE=<image> ./pod.sh build` swaps the base.

## Layout

| | |
|---|---|
| `flake.nix`, `nix/` | the build. One input: nixpkgs |
| `nix/packages.nix` | the one package list |
| `nix/nvim.nix` | plugins, parsers and their queries |
| `nix/tarball.nix` | the tar: `/nix/store` closure + `/opt/twentyy/releases/<ver>` + `current` |
| `inside/` | becomes the inner repo: `bin/twentyy`, `libexec/`, `dotfiles/`, `env`, `REQUIRED` |
| `pod/`, `pod.sh` | the local stand-in for inner's CI |
| `gates/` | what a release must pass |

`twentyy link` links `inside/dotfiles` into `$HOME`: a symlink is ours, a real file is yours.

## Gates

- **doctor**: closure complete, dotfiles in place, every command in `inside/REQUIRED`, no network.
- **smoke**: each tool runs, shells, OSC 52 copy in and out of tmux, sqlit on sqlite and
  postgres, offline Python builds, opencode against a hostile `LD_PRELOAD`, code-server, passage.
- **nvim**: the first start with empty state in a real terminal, driven by keys, under strace.
  It fails on a WARN, a clone or download, or any network attempt, even a silent one.

The gate pods have a read-only root, no capabilities and an empty `$HOME`. They run as uid 0:
rootless podman without subuids cannot map RunAI's 10001.
