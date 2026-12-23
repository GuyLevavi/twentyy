# podman: containers on WSL

podman runs containers like Docker, without a daemon and without root. It's in the twentyy
WSL distro (`twentyy update` installs it). Pods don't have it: they can't run containers, so
images for pods are built by CI.

## Check it

```sh
podman --version        # podman version 4.9.3
podman info | head      # no errors
```

## Images come from the internal registry

There is no Docker Hub here, and twentyy doesn't set a default registry, so short names
like `python:3.12` don't resolve. Use full names:

```sh
grep BASE_REGISTRY ~/twentyy/local/ci.env     # the registry our pod images come from
podman login <registry>                       # once; your GitLab or registry login
podman pull <registry>/<namespace>/python:3.12
```

To make short names work, write `~/.config/containers/registries.conf`:

```toml
unqualified-search-registries = ["<registry>"]

[[registry]]
prefix = "docker.io"
location = "<registry>/<docker-hub-mirror-path>"
```

The second part makes `FROM python:3.12` in someone else's Dockerfile pull from our mirror.
Ask the maintainers for the mirror path. The company CA is already trusted.

## Everyday

```sh
podman run --rm -it <image> bash              # a throwaway shell
podman run --rm -v "$PWD:/work:Z" -w /work <image> pytest
podman build -t myapp .                       # Dockerfile or Containerfile
podman ps -a; podman images; podman logs <name>
podman system prune                           # free disk
```

`skopeo inspect docker://<registry>/<image>` looks at an image without pulling it, and
`dive <image>` shows what each layer adds.

## Typing `docker`

Put this in `~/.config/fish/conf.d/local.fish` (a real file, yours):

```fish
alias docker podman
```

## Tools that want a Docker socket

VS Code's container extensions, Testcontainers and the like look for a Docker socket.
Start podman's, once:

```sh
systemctl --user enable --now podman.socket
```

and point them at it in `~/.config/fish/conf.d/local.fish`:

```fish
set -gx DOCKER_HOST unix://$XDG_RUNTIME_DIR/podman/podman.sock
```

Testcontainers may also need `TESTCONTAINERS_RYUK_DISABLED=true`.

## What's missing

- **compose.** `podman compose` needs docker-compose or podman-compose, and neither is
  shipped yet. Ask the maintainers if you need it.
- **GPUs in containers.** Not set up on WSL.

## When it doesn't work

**"cannot find UID/GID for user" or "newuidmap" errors:** your user has no sub-id range.

```sh
grep "$USER" /etc/subuid || sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 "$USER"
podman system migrate
```

**"short-name did not resolve":** use the full name, or set up `registries.conf` (above).

**"x509: certificate signed by unknown authority":** `twentyy doctor`; the company CA should
be in `/etc/ssl/certs`.

**podman is missing:** `twentyy update` installs it. A distro running as WSL 1 can't run
podman at all: `wsl -l -v` in Windows shows the version.
