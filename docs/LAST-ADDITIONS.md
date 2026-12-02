# Last additions before the first transfer

Proposal only, 2026-12-02. Read against `main` at `f75fbf4`, the Windows branch (#7) and
twentyx's WSL package list. SQL/DB extensions and TUIs are covered elsewhere and are left
out here (duckdb included).

## Ranked

| # | What | Why now | Where |
|---|---|---|---|
| 1 | **Containers on WSL**: podman, buildah, crun, passt; docker-compose, lazydocker, dive, skopeo | **Regression.** twentyx's WSL had podman with `dockerCompat`, podman-compose and lazydocker. twentyy's WSL ships no container runtime at all, and the apt bundle only has podman's helpers (uidmap, fuse-overlayfs, slirp4netns) | runtime in the apt bundle (setuid helpers must be native); the CLIs in the tar. Config below |
| 2 | **Cluster tools on WSL**: kubectl, k9s, stern, helm, kubectx, and the **runai CLI** | **Regression.** twentyx gave WSL all of these, because WSL reaches the API server and pods don't. twentyy has only `oc`. The runai CLI must match the cluster, so twentyx's CI fetched it from the control plane (`RUNAI_CLI_URL`); twentyy has no path for it yet | tar (one list keeps it simple; they're dead weight in pods but small). runai: a `twentyy runai` that fetches it from a URL in `local/` into `~/.local/bin` |
| 3 | **py-spy** | `TOOLS.md` recommended it, inner confirmed ptrace works in pods (3.11), and it isn't in `packages.nix`. It's the tool for a stuck training job | tar, plus `REQUIRED` |
| 4 | **A user README in the inner repo** | Inner gets `inside/` only, and it has no `.md` for people. `docs/` and `play/TOUR.md` never ship. One page: first day (WSL and pod), what's where, `twentyy shell/link/doctor/update`, rolling back, how to ask for a tool or extension | `inside/README.md`; optionally `play/` as `twentyy tour` |
| 5 | **VSCodeVim** (`vscodevim.vim`) | The team prefers vim keys (nvim, sqlit, yazi). It's missing from both extension lists. It runs on the client for Remote-WSL/SSH, so it goes in the Windows kit's `vsix/` as well as the servers | `nix/vscode.nix` and `nix/windows.nix` |
| 6 | **Container Tools** (`ms-azuretools.vscode-containers`), only with item 1 | Dockerfile/compose language support and a container view; it can point at Podman | `nix/vscode.nix` |
| 7 | **Offline docs**: Zeal for Windows plus docsets (Python, NumPy, pandas, PyTorch, Bash, Git, PostgreSQL, SQLite, Docker) | The thing people miss most in an airgap. man pages and tldr are in; library docs aren't | Windows kit: Zeal's portable zip and a `docsets/` folder. Size it first; skip the biggest sets |
| 8 | Ask inner: **do the Windows PCs have NVIDIA GPUs?** | If yes, containers on WSL want `nvidia-container-toolkit` (CDI, `--device nvidia.com/gpu=all`), another apt group | question round 3 |

Looked at and not needed: fonts (the kit has JetBrains Mono Nerd Font in both widths,
WezTerm has its own symbols, Windows 11 has Cascadia), more themes, Windows-side CLIs
(everything happens in WSL), a wheelhouse for build tools (there's one, and inner has a pip
index in `local/`).

### Item 1 in detail

- apt bundle: `podman buildah crun passt` next to the helpers already listed. noble has
  podman 4.9.3, which has `podman compose`. (nixpkgs has 5.8.6, if 4.9 bites; it would still
  need apt's `newuidmap`.)
- tar: `docker-compose` (the v2 binary; `podman compose` drives it), `lazydocker`, `dive`,
  `skopeo`. crane is already built for CI.
- `twentyy link` on WSL: `systemctl --user enable --now podman.socket`, and
  `DOCKER_HOST=unix://$XDG_RUNTIME_DIR/podman/podman.sock` so compose, lazydocker, Testcontainers
  and VS Code find it.
- `/etc/containers/registries.conf` from `local/`: the internal registry as the
  `unqualified-search-registries` and as a mirror of `docker.io`, or every `FROM python:3.12`
  fails. The CA is already in the system bundle (first-boot.sh).
- `docker` as a shim (`podman-docker`) **unless** Docker is chosen (next section): the two
  packages both own `/usr/bin/docker`.
- Check `/etc/subuid` has the user after first-boot.sh (useradd runs before uidmap is in).
- Pods: nothing. They run unprivileged, so neither engine works there; images are built
  by CI with crane.

## Docker beside Podman?

**Recommendation: Podman by default, Docker Engine as an opt-in.** Carry Ubuntu's own
`docker.io`, `docker-compose-v2` and `docker-buildx` debs in the apt bundle (noble-updates
keeps these current under Ubuntu's container-stack exception), and install them only when
someone asks: a `SETUP.ps1 -Only docker` stage or `twentyy docker on`. Never Docker Desktop.

Concrete reasons someone would need real Docker:

1. **Dev Containers.** Docker is the engine VS Code supports. Podman works
   (`dev.containers.dockerPath: podman`), but rootless needs `--userns=keep-id` and a
   matching `containerUser` in each project's `devcontainer.json`, and bind-mounted files
   come back owned by a sub-uid. Either way, Dev Container *features* download from ghcr.io,
   so only image- or Dockerfile-based configs work offline.
2. **BuildKit-only features.** `docker buildx bake`, BuildKit cache export
   (`--cache-to type=registry|local`) and buildx's multi-platform builder. Buildah covers
   `RUN --mount=type=cache|secret`, heredocs and `--platform`, but not bake or that cache format.
3. **Testcontainers suites.** They work on Podman's socket, but Ryuk often needs
   `TESTCONTAINERS_RYUK_DISABLED=true` or a socket override when rootless.
4. **Scripts that assume rootful file ownership** on bind mounts.

Not reasons: typing `docker` (the shim), compose files (`podman compose` with the real
docker-compose binary), tools that look for a socket (`DOCKER_HOST`), and security. Rootless
Podman is the safer default, but on these WSL boxes everyone has passwordless sudo, so the
`docker` group gives nobody anything new.

Why not both on by default: two daemons, two image stores in one `ext4.vhdx`, two network
stacks, and one `/usr/bin/docker` to fight over. Docker Desktop is out because it needs a
paid subscription in companies over 250 people or $10M revenue, brings its own WSL distro,
and is a Windows install that inner would have to keep patched.

Decide with one question to inner: does anyone use `devcontainer.json`, `buildx bake`
or Testcontainers today? If nobody does, the Docker debs can wait for a later transfer.

## Sources

- Podman 4.9.3, `podman compose`: [docs.podman.io](https://docs.podman.io/en/v4.9.3/markdown/podman-compose.1.html)
- Ubuntu's container-stack updates: [SRU exception](https://documentation.ubuntu.com/project/SRU/reference/exception-Docker-Updates/), [docker-compose-v2 in noble-updates](https://lists.snapcraft.io/archives/noble-changes/2026-April/054776.html)
- Dev Containers on Podman: [opensource.com](https://opensource.com/article/21/7/vs-code-remote-containers-podman), [rootless write-up](https://medium.com/@guillem.riera/making-visual-studio-code-devcontainer-work-properly-on-rootless-podman-8d9ddc368b30)
- nixpkgs versions from evaluating this repo's `flake.lock`
