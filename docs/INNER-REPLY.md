# What inner's reply means for twentyy

Inner answered `QUESTIONS-FOR-INNER.md` on 2026-11-30, from one CPU pod. This is the
digest. **This repo is public, so hostnames, project paths, registry names, the model
endpoint and people's names are left out.** They belong in the inner repo's `local/`
(last section).

The reply is input, not truth. Where it contradicts itself or the evidence, the third
column says what twentyy does instead.

## Pods

| # | Inner says | twentyy |
|---|---|---|
| 3.1 | uid 10001, gid 0, Ceph PVC at `/data` and a second at `/code`, 97 % full | Caches move off the PVC (`XDG_CACHE_HOME=/tmp/twentyy-cache-<user>`). Models stay on it |
| 3.2 | `cpu.max` 8 CPUs, `pids.max` unlimited | Thread caps stay. `twentyy pids` is only useful where the limit is finite |
| 3.3 | Many absolute `/opt/twentyx` paths must be renamed | Nothing in `inside/` names `/opt/twentyx`; a gate checks. Their `vscode-launcher` (nginx on 8080 in front of code-server on 8081) is not in the photos: **still needed** |
| 3.4 | `/etc/passwd` is `rw-rw-r-- root` and not writable by uid 10001, so sshd needs a setuid sudo or a baked entry | Neither. twentyy's sshd runs as the pod's own user and writes nothing. It uses the image's entry for uid 10001, and without one it shows sshd an entry through nss_wrapper. Also doubtful: the pod runs with gid 0 and its group has the name that twentyx's entrypoint writes to `/etc/group`, so that file was writable at start |
| 3.5 | Atuin, opencode, dotfiles, venvs, models, databases must survive | `twentyy import` copies or merges the small state, and reuses models and venvs where they are. twentyy's home is `/data/<user>/twentyy`, because both systems link dotfiles into `$HOME` and a shared one would break running twentyx pods |
| 3.6 | Browser and Remote-SSH both used. `runai exec -i` binary safety untested | The ssh path is tested here with 3 MB of random data over `podman exec`. The real `runai exec` check is still open |
| 3.7 | Notebooks must run on the base's Python 3.12.3 (torch, ipykernel 6.29.5) | VS Code defaults to `/usr/bin/python3`, and ours (3.12) is not offered for notebooks. The base's ipykernel wins over ours. Tested on a stand-in with those versions |
| 3.8 | The LD_PRELOAD split works; CUDA not seen (CPU pod) | Unchanged. An ssh session now also gets RunAI's original preload, which sshd would otherwise drop |
| 3.9 | CA installed with `update-ca-certificates` | Needs root, so `twentyy link` joins the system bundle and `local/ca-bundle.crt` in `$HOME` and points every variable there. Tested with curl, nu, git, node, and both Pythons |
| 3.11 | Own-process ptrace works | `py-spy dump` is usable |
| 3.12 | A stable job name is in the environment | The user still comes from the hostname, `SESSION_USER` overrides |

Reported `glibc 2.42` for an Ubuntu 24.04 base is almost certainly Nix's `ldd` on PATH:
24.04 has 2.39. `/usr/bin/ldd --version` would settle it. twentyy does not depend on it.

**Python 3.13 and newer check certificates more strictly.** A root CA without a key usage
extension is refused by our 3.13 (not by the base's 3.12). To check the internal one:
`openssl x509 -in ca.crt -noout -ext keyUsage`.

## WSL

twentyx's WSL is **NixOS-WSL**: no `/usr/bin`, a real `/nix/store` that Nix garbage-collects,
system files from the NixOS configuration. twentyy is a separate Ubuntu 24.04 distro next to
it. Never untar twentyy into the twentyx distro: the next collection there would delete it.

State moves from one distro to the other like this (untested, needs Windows):

```sh
mkdir ~/old && wsl.exe -d twentyx -- bash -lc 'cd; tar -c --ignore-failed-read \
  .local/share/atuin .local/share/zoxide .ssh .config/glab-cli' | tar -x -C ~/old
twentyy import ~/old
```

**Ubuntu is settled (6.1):** Artifactory has Debian and Ubuntu remotes and no RPM ones. Whether
`noble`, `noble-updates` and `noble-security` resolve through it was not tried.

## Windows (for the `SETUP.ps1` rewrite)

- Order on a fresh machine: elevated `FEATURES.ps1`, reboot if DISM said 3010, then
  `SETUP.ps1` as the real user.
- `FEATURES.ps1` enables `Microsoft-Windows-Subsystem-Linux` and `VirtualMachinePlatform`, then
  installs the WSL MSI (`msiexec /qn /norestart`). The MSI must ship: an old engine makes the
  install hang with no output.
- `wsl --import` fails with `HCS/0x80070569` unless elevated **as the account that owns the
  distro**. `--version 2` import works. `wsl --install --from-file` was never tried.
- The internal CA is not in Windows' store. `curl.exe` there ignores `--cacert` (schannel), which
  is why twentyx uses `-k`. Importing the CA (DESIGN section 6) is the better fix.
- PowerShell 5.1: `ConvertFrom-Json | ForEach` silently returns nothing, so parse the release id
  with a regex. No `2>&1` on `wsl.exe`. First boot prints to stdout, so compute `/mnt/<drive>`
  instead of calling `wslpath`.
- Both scripts need `-ExecutionPolicy Bypass`. Admin is available. No proxy. `curl.exe`,
  `tar.exe` and 7-Zip all work.
- Client settings are copied, never overwriting a real file.
- VS Code auto-update: nothing pins 1.115.0, the gap just has no network.

## CI and registry

Crane appends layers registry-side in an unprivileged job whose image has bash, curl, tar and
jq. CI can push extra tags and its job token can read packages, so `<base>+tar` cached plus a
repo layer per push (DESIGN section 1) is what they already do. Unknown: the maximum package
size, registry layer limits and tag cleanup. A raw multi-GB upload gets a 504 from the proxy,
which round 2 did not see again.

`opt/twentyy/etc` is in the tar with mode 775, because the entrypoint writes `session.env`
there as an arbitrary uid with gid 0.

## Credentials

The PVC is one shared file system and every pod is uid 10001, so file modes keep nobody out.
`~/.passage` is 0700 as inner asks, but **what protects it is the passphrase on each person's
age key**; `twentyy doctor` fails on an unencrypted one. `git-credential-passage` answers git
from `git/<host>` behind an 8-hour memory cache. Today's plain tokens in pods (glab's config
file, opencode's provider config) are readable by everyone on the PVC. GitLab allows personal
access tokens with `api` scope over HTTPS.

## Tools

- Asked for and now in: the tree-sitter CLI, the nu grammar with its queries, the PostgreSQL client (`psql`, `pg_dump`,
  `pg_dumpall`, `pg_restore`, `createdb`, `dropdb`, `pg_isready`) and `sqlitedump` (read as "a
  pg_dump for sqlite files").
- Removed: podman, podman-compose, lazydocker, mc, socat, xh, nvtop. Pods do not run containers,
  btop covers GPUs, and curl is what people use.
- Kept against the suggestion: chafa and poppler (yazi's previews), zstd (archives). The usage
  numbers are one person's top ten in one pod, with nothing from WSL.

## Round 2 (2026-12-01)

| # | Inner says | twentyy |
|---|---|---|
| 1, 3 | RunAI opens container port 8080 under `/<project>/<job>/`. Its gateway does the login. nginx strips the path, code-server listens on 0.0.0.0:8081 with no password | `libexec/vscode-launcher` does the same with our nginx and code-server, but code-server sits on a private unix socket: on a TCP port every other pod could open it past the login. Either one dying is restarted, and the pod stays up |
| 2 | The base's launcher, `./entrypoint.sh`, is not in the image | It is relative to the image's working directory, and they looked from `/data`. CI records that directory (`BASE_WORKDIR`) and the entrypoint runs it from there. If it cannot run, the pod stays up |
| 4 | A 2 GB generic package uploads in 128 s | `publish.sh` uploads the tar whole. The 504 from round 1 did not happen |
| 5 | crane in a job without privileges; crane's own login file does not work for a literal `$app` user | `.gitlab-ci.yml` and `ci/assemble.sh`, with a static crane from the release and the login file written by hand |
| 6 | The first certificate in the CA bundle (an intermediate, of 62) **expires on 2026-12-13**. It has the key usage extension | Python 3.13 accepts it. `twentyy doctor` lists what expires within 30 days in `local/ca-bundle.crt`. Someone inside has to renew the bundle, in twentyx too |
| 7 | Pods use Ubuntu's public mirrors (unreachable). The internal mirror was not tried | The apt bundle (DESIGN section 8) is still needed |
| 8 | opencode's provider block | `local/opencode.json`, with `"apiKey": "{env:TWENTYY_LLM_KEY}"`. The launcher takes the key from passage (`llm/key`), once per 8 hours |
| 9 | `/etc/passwd` **is** writable, because the pod's gid is 0. glibc is 2.39 | As suspected in round 1. Both cases work and are tested |
| 10 | On a GPU pod CUDA works, also under opencode, with no `LD_PRELOAD`; NVML is in `/usr/lib/x86_64-linux-gnu` | btop's wrapper looks there first. Their GPU pod was OOM-killed three times that day |
| 11, 12 | Unknown; nu and curl agree everywhere they tried | Nothing to fix until someone sees it |
| 13 | `sqlitedump` is a program that Nix's sqlite ships | It ships no such program. Ours is a wrapper around `sqlite3 .dump` |
| 14 | Windows 11 24H2, PowerShell 5.1, WSL 2.9.12, VS Code 1.115.0 at the pinned commit | The client matches |

Still open: whether `noble` installs through the internal mirror, and which fish copy fails.

## `local/` in the inner repo

| File | Holds |
|---|---|
| `ca-bundle.crt` | the internal root CA, PEM |
| `ci.env` | GitLab API and project id, base and push registries, variants (see `ci/ci.env.example`) |
| `opencode.json` | provider, model and endpoint, with `"apiKey": "{env:TWENTYY_LLM_KEY}"`. The key itself is in passage |
| `pip.conf`, `uv.toml` | index URLs and trusted hosts |
