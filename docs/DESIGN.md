# twentyy: design

twentyy replaces twentyx without touching it. It is a new WSL distro (`twentyy`, next to
`twentyx`), a new image tag line for pods, and a new inner repo. twentyx keeps running
until twentyy has passed in a pod and on one WSL box.

Two rules decide everything below:

1. **A release assumes nothing about what is already inside.** Every release is complete.
2. **Inner never sees Nix.** Nix is a build tool that exists only outside.

## 1. The system in one table

| | |
|---|---|
| Build (outside) | `./release.sh` -> one release folder: `twentyy-<ver>.tar.gz` (the full closure + `/opt/twentyy`), `inside.bundle`, `MANIFEST`, `SHA256SUMS`, `NOTES.md` |
| Carry | the existing base64 splitting (`split.sh`, `reassemble.sh`) |
| Publish (inner) | `publish.sh <ver>` uploads the folder to the GitLab generic package `twentyy/<ver>/`. **The registry is the only place anything installs from.** |
| Pods (inner CI) | per release: fetch the tar from the package, `crane append` it onto each base, and tag that `<base>+tar` image. Per push (dotfile-only pushes included): append a repo layer onto the cached `<base>+tar` image. A tar is never stacked on an older tar. |
| WSL | `twentyy update` downloads the newest version from the package registry, untars it, relinks dotfiles |
| Dotfiles | plain files in the inner repo, linked by `twentyy link`. They're edited and pushed inside, or come over as git, never as a tar. |
| Windows | `SETUP.ps1` once per machine, `windows-<ver>.zip` only when an installer pin changes |

## 2. Where Nix and the flake live

This is a hard boundary. Earlier releases blurred it both ways: flake files were missing
where a step assumed them, and dead Nix code inside confused the inner agent.

| | Outside repo `twentyy` | Inner repo `twentyy` (GitLab) | Release tar |
|---|---|---|---|
| `flake.nix`, `flake.lock`, `nix/` | yes | **never** | no |
| `nix` binary, `nix-store`, `nixos-rebuild` | outside machine only | **never** | **not shipped** |
| Nix editor tooling (nixd, nil, nixfmt, the Nix IDE extension, LazyVim `lang.nix`) | outside machine only | **never** | **not shipped**: nobody inside edits Nix |
| `/nix/store/...` paths | build output | **never in any file** | yes, it's the payload |
| `inside/` (dotfiles, bin, CI, Windows, publish) | yes, the source | yes, it **is** the repo | `bin/` copied in |

How it's enforced:

- The inner repo is `git subtree split --prefix=inside` of outside's repo, shipped as
  `inside.bundle`. Nothing outside `inside/` can reach inner.
- A release gate fails if `inside/` has any `*.nix`, `flake.*`, or `/nix/store` string.
- Files inside name `/opt/twentyy/current/...` only. The store paths stay inside the tar,
  so no inner file can name a store path that a box lacks.
- `MANIFEST` records `SOURCE_REV` and `NIXPKGS_REV` as plain text, so a bug report can be
  traced outside. Nothing reads them inside.
- The `nix/store` directory inside is just files. Nothing inside builds, evaluates, or
  garbage-collects it with Nix. `twentyy gc` deletes by `store-paths` lists.

Inner-only things (the CA cert, registry URLs, GitLab project id) live in the inner
repo's `local/` folder, which outside never ships. Outside never touches `local/` and inner
touches nothing else, so `git pull inside.bundle main` always merges cleanly.

## 3. The tar

```
nix/store/<hash>-...                    the closure
opt/twentyy/releases/<ver>/
    bin/                                every tool (-> the closure's env)
    libexec/                            entrypoint, limits, pids, opencode launcher
    share/nvim/site/{parser,queries}/   tree-sitter parsers + their queries
    share/nvim/plugins/<name>/          every nvim plugin, by name
    share/terminfo/  lib/locale/        for TERMINFO_DIRS, LOCALE_ARCHIVE
    store-paths  VERSION
opt/twentyy/current -> releases/<ver>
```

`/opt/twentyy` isn't separate from the tar: it's in it. It exists because store hashes
change on every build, and PATH, the image ENV, the entrypoint and the dotfiles need
names that never change. Image ENV is therefore fixed text (`PATH=/opt/twentyy/current/bin:...`),
and nothing reads `session-env` out of a layer any more.

## 4. Updating, from any version

```sh
twentyy update             # newest from the registry; or: twentyy update <ver>
```

It downloads `twentyy-<ver>.tar.gz` and checks `SHA256SUMS`. Then
`sudo tar -xzf ... -C /` adds the store paths and `releases/<ver>`, moving `current` last.
Finally it runs `twentyy link`. It doesn't matter whether the box is one release behind or
ten. `twentyy rollback` points `current` at the previous release. `twentyy gc --keep 2`
deletes every store path that the two newest kept releases don't list. Pods don't update in
place: they pull the new image tag.

## 5. Dotfiles

They are plain files in the inner repo's `dotfiles/`, and `twentyy link` links them into
`$HOME`. The rule is **a symlink is ours, a real file is yours**:

- a missing file or a symlink gets linked or relinked
- a real file is left alone and listed as overridden
- a dangling link left by a removed dotfile is deleted

Why not stow: stow refuses to run at all when any target is a real file, so a single
personal override would block every update.

- **WSL:** `~/twentyy` is a clone of the inner repo. `twentyy sync` runs pull, link, then
  push. Edits to a linked file are edits in the clone, so a push inside reaches WSL right
  away, as `wsl/update.sh` does in twentyx.
- **Pods:** CI bakes the repo into `/opt/twentyy/repo`, and the entrypoint runs
  `twentyy link` against the PVC `$HOME`. That checkout is read-only, so any tool that
  writes next to its config must be pointed at `stdpath("state")` (see LazyVim, section 9).
  CI runs on dotfile-only pushes too, and only appends a repo layer of a few KB onto the
  cached `<base>+tar` image (section 1). If `$HOME/twentyy` exists (a clone on the PVC),
  the entrypoint links from it instead, after a `git pull --ff-only` with a short timeout,
  so a running pod picks up a push with `twentyy sync`.
- **A dotfile change never needs a tar.** It's a push inside, or a commit outside that
  arrives with the next `inside.bundle` (a few KB).
- **Team profiles:** `local/profiles/<name>/` is an inner-only overlay with the same tree
  shape as `dotfiles/`, and `~/.config/twentyy/profile` names whose overlay to use. A profile
  file wins over the common one. Personal preferences go there, so the shared `dotfiles/`
  stays small and the next bundle merges cleanly. `twentyy add <path> [--common]` moves a
  file into your profile (or into `dotfiles/`), links it back and runs `git add`.
- **Not chezmoi:** it copies instead of linking, so an override means `--force` or a
  prompt. Its model is one repo per person, and in pods every user is uid 10001. See
  docs/TOOLS.md section 1.

## 6. CA certificates, exactly

The cert has to reach four separate trust stores. **WSL does not inherit Windows' store**,
and Nix-built tools do not reliably read the distro's store unless they are told where it is.

**Windows** (skip this if Group Policy already installs it. Check with
`Get-ChildItem Cert:\LocalMachine\Root | ? Subject -match '<CA name>'`):

```powershell
Import-Certificate -FilePath .\corp-root.cer -CertStoreLocation Cert:\LocalMachine\Root   # admin
```

**Ubuntu WSL:**

```sh
# PEM, one cert per file, the name MUST end in .crt. Convert DER first:
#   openssl x509 -inform der -in corp-root.cer -out corp-root.crt
sudo install -m 0644 corp-root.crt /usr/local/share/ca-certificates/corp-root.crt
sudo update-ca-certificates            # prints "1 added"
# bundle: /etc/ssl/certs/ca-certificates.crt
```

**Fedora WSL:**

```sh
sudo install -m 0644 corp-root.crt /etc/pki/ca-trust/source/anchors/corp-root.crt   # PEM or DER
sudo update-ca-trust
# bundle: /etc/pki/tls/certs/ca-bundle.crt (-> /etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem)
```

**Pods:** the internal bases already carry the CA. The bundle path in each base is a
question for inner.

**The twentyy tools.** `twentyy link` writes `~/.config/twentyy/env` with the one bundle that
exists: `/etc/ssl/certs/ca-certificates.crt` (Debian/Ubuntu) or `/etc/pki/tls/certs/ca-bundle.crt`
(Fedora). Every shell sources that file, and in pods the same lines are image ENV:

```
SSL_CERT_FILE=<bundle>        openssl, rustls-native-certs (nu, uv), Python ssl
NIX_SSL_CERT_FILE=<bundle>    nixpkgs' curl, git, certifi patch
CURL_CA_BUNDLE=<bundle>
REQUESTS_CA_BUNDLE=<bundle>   requests ignores SSL_CERT_FILE
PIP_CERT=<bundle>
GIT_SSL_CAINFO=<bundle>
NODE_EXTRA_CA_CERTS=<bundle>  node and bun (opencode) add it to their built-in roots
```

Check: `twentyy doctor` runs `curl -sS https://<gitlab>/ -o /dev/null`, the same through
`nu -c 'http get ...'`, `python -c 'import urllib.request ...'` and `node -e 'fetch(...)'`,
and names which one fails.

## 7. The WSL distro, one time

The rootfs is the **official WSL image**, carried once, not a Docker image: it already
has systemd, sudo, ca-certificates and `wsl.conf` set up.

- Ubuntu 24.04: `ubuntu-24.04-wsl-amd64.wsl` from cloud-images.ubuntu.com
- Fedora 42+: the `.wsl` image from Fedora's download site

Either one gets `wsl --import twentyy C:\wsl\twentyy <file> --version 2`, which works
next to the existing `twentyx` distro. Ubuntu is the default choice: it's what VS Code
and Zed remote, and most pip wheels' system libraries, assume. Pick Fedora only if
inner's Artifactory proxies RPM and not apt.

Then `SETUP.ps1` runs `first-boot.sh` in the distro as root. That script creates the user,
writes `wsl.conf` (`[boot] systemd=true`, `[user] default=<you>`), installs the CA
(section 6), installs the one-off packages (section 8), then runs `twentyy update`
and `twentyy link`.

## 8. One-off apt or rpm bundle

The internal Artifactory may lack a mirror, or have one with gaps, so the first transfer
carries a small local repo built against the exact same image. The Nix layer covers the
tools. This bundle covers what has to be native: setuid helpers, system libraries that pip
wheels load, and compilers for sdists.

Candidate list (to be trimmed by inner's answers): `sudo ca-certificates curl git openssh-client
openssh-server uidmap fuse-overlayfs slirp4netns passt build-essential python3-dev
pkg-config libgl1 libglib2.0-0 libsm6 libxext6 locales man-db unzip zip wslu xdg-utils`
(Fedora: `shadow-utils`, `gcc gcc-c++ make`, `python3-devel`, `mesa-libGL`, `glib2`,
`glibc-langpack-en`, `wslu`).

**Ubuntu**, built outside from the same WSL image so the dependencies match:

```sh
podman import ubuntu-24.04-wsl-amd64.wsl ubuntu-wsl
podman run --rm -v ./debs:/out ubuntu-wsl bash -c '
  apt-get update && apt-get install -y dpkg-dev &&
  apt-get install -y --download-only -o Dir::Cache::archives=/out <list> &&
  cd /out && dpkg-scanpackages --multiversion . /dev/null | gzip -9 > Packages.gz'
```

Inside: `echo 'deb [trusted=yes] file:/opt/twentyy-debs ./' | sudo tee /etc/apt/sources.list.d/twentyy-local.list`,
`apt-get update`, `apt-get install <list>`. Or upload them to an Artifactory `debian-local`
repo with `jf rt upload "debs/*.deb" debian-local/pool/ --deb noble/main/amd64`.

**Fedora**: same idea, with `dnf install -y --downloadonly --destdir /out <list>` and
`createrepo_c /out`. Inside, a `.repo` file with `baseurl=file:///opt/twentyy-rpms`
(`gpgcheck=1` still works, since the packages are Fedora-signed). Or upload them to
`rpm-local`, and Artifactory indexes them.

Security updates of the distro later need a mirror. If there isn't one, the same bundle
gets cut again for `apt-get upgrade`, as an occasional extra release.

## 9. LazyVim that cannot reach the network

Every item below is a known first-run failure in an airgap. Each one gets a line in the
release gate, which runs nvim **with no network and with empty `~/.local/{share,state}/nvim`**
and fails on any message at WARN or above.

| Failure | Cause | Fix |
|---|---|---|
| "Failed to clone lazy.nvim" | the starter's bootstrap clone | no clone code: `rtp:prepend("/opt/twentyy/current/share/nvim/plugins/lazy.nvim")` |
| a plugin clone or update attempt | lazy.nvim defaults | `install.missing=false`, `checker.enabled=false`, `change_detection.enabled=false`, `rocks.enabled=false`, `dev={path=".../share/nvim/plugins", patterns={""}, fallback=false}` |
| "tree-sitter CLI not found" | LazyVim installs any `ensure_installed` parser that it can't find, and that needs the CLI | `install_dir` = `/opt/twentyy/current/share/nvim/site` (a stable path, never a store path), and `ensure_installed` filtered to exactly the shipped parsers. Ship the `tree-sitter` CLI anyway, so `:checkhealth` is clean |
| error on first grep or file search | the picker needs `rg` and `fd` on nvim's PATH. lazy.nvim writes `lazy-lock.json`, and LazyVim writes `lazyvim.json`, into a config dir that is read-only in pods | `rg`, `fd` and `git` are in `/opt/twentyy/current/bin`. `lockfile = stdpath("state").."/lazy-lock.json"`. Point LazyVim's json at `stdpath("state")` too (`vim.g.lazyvim_json`; the gate confirms the variable name) |
| blink.cmp "downloading prebuilt binary" | blink fetches its Rust matcher from GitHub | nixpkgs' `blink-cmp` has the library built in. `fuzzy.prebuilt_binaries.download=false`, `fuzzy.implementation="prefer_rust"` |
| Mason downloads | Mason | Mason, mason-lspconfig and mason-nvim-dap all disabled. The LSPs are in `bin/` |
| `:TSUpdate` / `:Lazy sync` downloads | someone runs them | both commands overridden with a notice that updates come with a release |

**nu in nvim:** a parser alone gives no highlighting. Its queries (`highlights.scm`,
`injections.scm`, `folds.scm`, `indents.scm`) have to sit in `site/queries/nu/`, taken from
the same tree-sitter-nu revision as the parser. The gate checks `vim.treesitter.query.get("nu", "highlights")`
and that the highlighter is active in a `.nu` buffer, not just that the parser loads.

## 10. Other fixes carried into twentyy

- **opencode, not pi.** pi, its extension, agents and prompts are dropped. `libexec/opencode`
  replaces RunAI's `LD_PRELOAD` with libc for opencode itself, and puts the original back
  for every command it runs through `BASH_ENV`. That's the same split as before, without
  pi's spawnHook. Inner's `run-opencode` and `restore-preload.sh` are the starting point
  (questions, section 3).
- **OSC 52 in fish.** tmux forwards OSC 52, and opencode emits it, but fish's
  `fish_clipboard_copy` looks for a clipboard program first (`wl-copy`, `xsel`, `clip.exe`),
  and pods have none of those. Whether it falls back to OSC 52 depends on the fish version,
  so we don't rely on it. twentyy's fish config replaces `fish_clipboard_copy`: on WSL
  it uses `clip.exe`, anywhere else it writes OSC 52 to `/dev/tty` (tmux passes it on).
  A `yank` command does the same for pipes (`cat f | yank`). Gate: run in a pty inside and
  outside tmux, and check the escape sequence is emitted.
- **nu `http` vs curl.** nu's `http` speaks HTTP/1.1 only, while curl negotiates HTTP/2. It
  finds CA certs through rustls-native-certs, which on Linux honours `SSL_CERT_FILE`. Its
  proxy handling also differs from curl's. The likely cause is the CA, which section 6
  fixes. Four commands in the questions pin it down (`curl --http1.1`, with and without the
  proxy, and `nu http get` with `SSL_CERT_FILE` set), and the doctor check in section 6
  keeps it fixed.
- **sqlit replaces harlequin.** [sqlit](https://github.com/Maxteabag/sqlit) (PyPI
  `sqlit-tui`) is a Textual TUI with vim motions. It's packaged in Nix with `psycopg2` for
  PostgreSQL, and SQLite is built in. sqlit installs a driver it can't find, over the
  network, so both drivers ship in its environment. It stores passwords in the OS keyring,
  and a pod has none. The gate opens a sqlite and a postgres connection offline to confirm
  it falls back to asking. Its config is `~/.config/sqlit/`.
- **tmux session restore.** `tmuxPlugins.resurrect` and `continuum` ship from nixpkgs (no
  tpm), with the save dir on the PVC. A new pod's tmux server then restores the last
  layout. continuum must load after `status-right` is set. Config is in docs/TOOLS.md section 3.
- **Shift+Enter.** WezTerm sends `\x1b[13;2u` for Shift+Enter (in `windows/wezterm.lua`),
  and tmux has `extended-keys on`, `extended-keys-format csi-u` and `terminal-features
  ',*:extkeys'`, so opencode gets a newline rather than a submit. Gate: `cat -v` in tmux
  prints `^[[13;2u`. Details are in docs/TOOLS.md sections 3 and 5.
- **GPUs in btop, limits in tmux.** nixpkgs' btop has GPU support built in, but Nix's glibc
  doesn't find the host's `libnvidia-ml.so.1`. `bin/btop` is a wrapper that adds its
  directory (found via `/sbin/ldconfig -p`) to `LD_LIBRARY_PATH`, so nvtop isn't needed.
  btop still shows the node's memory and CPU quota, and no TUI reads the pod's cgroup.
  twentyx's `airgap-tmux-status` therefore carries over as `libexec/twentyy-tmux-status`.

## 10b. Credentials: passage

**Choice: [passage](https://github.com/FiloSottile/passage)**, which is `pass` with age in
place of gpg. It's one bash script plus `age`, and both are in nixpkgs. There's no gpg-agent,
no pinentry and no keyring daemon, so it works the same in a pod, on WSL, and over
`runai exec`.

Why the store has to be encrypted: **every pod user is uid 10001 on a shared PVC**, so
`chmod 600` protects nothing from colleagues. Any plaintext token under `/data/<you>` can
be read by everyone on that PVC (to be confirmed by inner, Q9.1). For the same reason
`git-credential-store`, `.netrc` and tokens in env files are out.

Considered and dropped: pass and gopass (gpg-agent and pinentry in a pod with no tty
setup are the usual breakage), a single age-encrypted file (editing means
decrypt, edit, re-encrypt by hand), and Linux keyrings (no Secret Service in pods).

Setup, once per person:

```sh
mkdir -p ~/.passage/store
key="$(age-keygen 2>/dev/null)"
printf '%s\n' "$key" | age-keygen -y > ~/.passage/store/.age-recipients   # public half
printf '%s\n' "$key" | age -p -o ~/.passage/identities                    # key, passphrase-encrypted
unset key
passage insert gitlab/token
passage insert artifactory/token
```

Daily use: `passage show gitlab/token`, `passage edit ...`, `passage ls`. Only `.age` files
and the public recipient sit in the store, so `~/.passage` can live on the PVC and in a
private GitLab repo (`passage git init`, then `passage git push`). Pods and WSL then share
one store.

**git:** `twentyy` ships `git-credential-passage`, a 10-line helper that answers `get` with
`username=oauth2` and the token from `passage show gitlab/token`. `.gitconfig` puts
git's in-memory cache in front of it, so the passphrase is asked once per 8 hours, not on
every fetch:

```ini
[credential "https://<gitlab-host>"]
    helper = cache --timeout=28800
    helper = passage
```

The cache socket is under `$XDG_CACHE_HOME`, which is local and ephemeral in a pod, and only
the pod's own processes can reach it.

**Other tools** read from it at the point of use, never from a stored env file:
`jf config add ... --access-token "$(passage show artifactory/token)"`,
`GITLAB_TOKEN=$(passage show gitlab/token) glab ...`. sqlit gets its passwords by being
asked each time, because pods have no keyring.

Gate: a smoke-test step inserts and reads a secret with a scripted passphrase, and runs
`git ls-remote` against a local `git daemon` through the helper.

## 11. Repo layout (outside)

```
flake.nix  flake.lock         nixpkgs (+ lazyvim-nix only if hand-packaging costs more)
nix/packages.nix              ONE package list: twentyx's tools + the 20261013 pod-full set
nix/local.nix                 PBS python, sqlit, open-code-review
nix/nvim.nix                  plugins + parsers + queries -> share/nvim
nix/tarball.nix               the tar
release.sh  split.sh          build -> gates -> folder -> base64 parts
gates/                        nvim-offline.sh, smoke.sh (Ubuntu + Fedora), REQUIRED
inside/                       = the inner repo
  bin/twentyy                 update | link | doctor | pids | gc | rollback
  libexec/                    entrypoint, limits, opencode
  dotfiles/                   fish, bash, nu, tmux, starship, nvim, opencode, sqlit
  ci/.gitlab-ci.yml           fetch tar from package -> crane append
  publish.sh                  release folder -> GitLab generic package
  windows/                    SETUP.ps1, first-boot.sh, wezterm.lua, client settings
  local/                      inner-only, empty outside (.gitkeep)
```

## 12. Migration, about 1.5 weeks

1. Fold in inner's answers (`QUESTIONS-FOR-INNER.md`), especially CI, the bases and the
   Windows scripts.
2. Days 1-2: flake, package list, tarball, `REQUIRED`, smoke test on Ubuntu and Fedora containers.
3. Days 3-4: dotfiles as plain files, `twentyy link/update`, LazyVim and its offline gate.
4. Day 5: entrypoint, limits, opencode launcher, inner CI, `publish.sh`.
5. Days 6-7: `SETUP.ps1` + `first-boot.sh`, one-off rootfs and package bundle, first
   release. Then a pod and one WSL box, side by side with twentyx.

## What others do

Airgap packaging tools such as [Zarf](https://github.com/zarf-dev/zarf) ship self-contained,
versioned packages, and treat differential updates as an optional extra. Nix's own offline
practice is to carry the whole closure, as in the NixOS Discourse threads
[1](https://discourse.nixos.org/t/hosting-a-binary-cache-for-airgapped-hosts/8859) and
[2](https://discourse.nixos.org/t/more-airgap-questions/38748/13). Running Nix-built software
with no Nix installed means a `/nix/store` tree with one stable entry point, which is what
`dockerTools` and [nix-bundle](https://github.com/matthewbauer/nix-bundle) produce.
