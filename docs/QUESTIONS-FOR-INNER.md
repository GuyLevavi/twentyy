# Questions for the inner agent (from outside, for twentyy)

**Read this first.** Outside is building twentyy, a new and much smaller replacement for
twentyx. It installs **next to** twentyx: a new WSL distro, new image tags and a new inner
repo. twentyx stays untouched and keeps working during the migration.

A first build of twentyy exists and has passed outside, in a stand-in pod with no network
and running as uid 10001. It covers nvim, all four shells, VS Code (both servers, 55
extensions, notebooks on Python 3.10 to 3.13), opencode, sqlit and passage. What it can't
know is your environment. These answers are the last input twentyy takes from inner.
After that Guy maintains it alone, so **everything that differs inside has to be written
down here, with the reason.** Every patch you made to twentyx, the Windows scripts most of
all, is a fact outside never saw.

How to answer:

- **Change nothing** on the boxes, in CI, in the repo or on Windows while answering.
- Answer in **one text file**, `REPLY.md`, using the numbering below (1.3, 4.2, ...).
- Paste output verbatim in code blocks. If a command fails, paste the error and don't work
  around it. "Don't know" is a fine answer.
- **Redact** tokens and passwords. Keep hostnames, repo names, paths and versions: they're needed.
- Where a question says "full text", paste the whole file. Everywhere else, `| head -n 60` is fine.

## 1. What inner changed in twentyx

1. `git remote -v`, `git log --oneline -30`, `git status --short`
2. Every file inner changed or added compared with the last `inside-seed/` it got from
   outside. One entry each: the path, what changed, and **the error or need that caused
   it** (verbatim if you have it).
3. Full text of: `pod/entrypoint`, `pod/run-opencode`, `pod/restore-preload.sh`,
   `pod/sshd-inetd`, `pod/link-home`, `wsl/link.sh`, `build-binary-layer.sh`.
4. Anything done by hand, on a box or in a UI, that no file records.
5. Anything from outside's releases you didn't apply, or applied differently, and why.

## 2. Windows: SETUP.ps1 and FEATURES.ps1

The outside copy of `SETUP.ps1` dates from 20261013. Outside never had `FEATURES.ps1`.
Both have diverged, and twentyy rewrites them as one `SETUP.ps1`.

1. **Full text** of the current `SETUP.ps1`, `FEATURES.ps1`, and `UNPACK.ps1` if it still
   exists, plus any other `.ps1`, `.cmd` or `.bat` you use.
2. `git log --follow --oneline -- <each script>`
3. For **every** change made to them: what it fixed, the exact error before the fix, and
   on which machine (yours, the friend's, or both).
4. What `FEATURES.ps1` does, step by step: which Windows features it enables
   (`Microsoft-Windows-Subsystem-Linux`, `VirtualMachinePlatform`, others), whether it
   needs a reboot, and why it's separate from SETUP.ps1.
5. The order you actually run things in on a fresh machine, from the first PowerShell
   window to a working distro, including reboots and anything done by hand.
6. Per machine: `winver` build, `$PSVersionTable.PSVersion`, `wsl --version`, `wsl -l -v`,
   `Get-ExecutionPolicy -List`.
7. Policy: are admin rights available? Is the Microsoft Store blocked? Do AppLocker,
   Defender or SmartScreen block unsigned scripts or installers? Did any script need
   `-ExecutionPolicy Bypass` or `Unblock-File`?
8. Does `wsl --import` work, and does `wsl --install --from-file <file>.wsl`? Any rules on
   where a distro may live (`C:\wsl\...`, user profile, a D: drive)?
9. Is the corporate CA in Windows' store already (Group Policy)?
   `Get-ChildItem Cert:\LocalMachine\Root | ? Subject -match '<CA name>' | select Subject, Thumbprint`
10. Is there a proxy? `netsh winhttp show proxy`, and `$env:HTTPS_PROXY`.
11. Is `curl.exe` there? `tar.exe`? 7-Zip? Did any of them fail on the release files?
12. Installed versions and how they were installed (per-user or machine-wide): WezTerm,
    VS Code (`code --version`, all three lines), Zed, fonts. Where each one's config lives
    now, and whether it's linked from the repo or copied.
13. **VS Code.** twentyy pins VS Code 1.115.0, so the Windows client must be that version
    or its server won't match. Can people keep VS Code from auto-updating (policy or setting)?
    Did the pinned server and .vsix seeding work in twentyx, or what was patched?
14. Which VS Code extensions are used day to day (`code --list-extensions` on Windows)?
    Any missing from the image today? twentyy adds GitLab Workflow and ships no Nix
    tooling at all (Nix stays outside).
15. **GitLab Workflow** needs the GitLab URL and a personal access token with `api` scope.
    Your GitLab version (`curl -s https://<gitlab>/api/v4/version` with a token, or Help in
    the UI), and is an `api`-scope token allowed?
16. Zed: is it still used? If so, does remote into WSL and into pods work offline, and what
    was patched?
17. Anything about `\\wsl.localhost\...` paths, path mapping, or first-boot output
    breaking a script.
18. The Windows user names, and the Linux user name in each distro.

## 3. Pods

1. In a running vscode-pytorch pod: `id; hostname; echo $HOME; df -h $HOME /tmp | tail -2; mount | grep -E ' /(data|code|home)' | head`
2. `cat /sys/fs/cgroup/pids.max /sys/fs/cgroup/cpu.max; nproc`
3. What the vscode-* base's entrypoint starts. Does anything name `/opt/twentyx/...` by
   absolute path?
4. Are `/etc/passwd` and `/etc/group` writable at runtime? (`ls -l /etc/passwd /etc/group`).
   twentyy's entrypoint adds uid 10001 there, because sshd needs it.
5. What on the PVC `$HOME` must survive the move to twentyy (shell history,
   `~/.local/bin/runai`, opencode state, venvs, sqlite files)?
6. **VS Code into pods.** How is it reached today: code-server in the browser, desktop
   VS Code over Remote-SSH, or both? twentyy supports both. For Remote-SSH it uses
   `ProxyCommand runai exec -i <workload> -- /opt/twentyy/repo/libexec/sshd-inetd`. Does
   `runai exec -i` pass binary stdin and stdout cleanly? Test with
   `head -c 1000000 /dev/urandom | runai exec -i <ws> -- sha256sum`, compared with
   `sha256sum` of the same bytes locally.
7. **Python and notebooks.** twentyy ships Python 3.10 to 3.13 with ipykernel 6 (pinned below 7), but torch
   lives in the base image's Python. Which Python must notebooks run on, and does it have
   ipykernel? `which -a python python3; python3 -c 'import sys, torch, ipykernel; print(sys.version, torch.__version__, ipykernel.__version__)'`
8. opencode: how it's launched in a pod, which model endpoint it uses, and whether the
   LD_PRELOAD split works. Does CUDA work in commands opencode runs?
   (`python -c 'import torch; print(torch.cuda.is_available())'` from inside an opencode
   bash call.)
9. The CA bundle in each base: `ls -l /etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt 2>&1`,
   and `env | grep -iE 'ssl|cert|ca_bundle|proxy'`.
10. GPU library for btop: `/sbin/ldconfig -p | grep nvidia-ml`.
11. Is ptrace allowed (for `py-spy dump` on your own process)? `cat /proc/sys/kernel/yama/ptrace_scope`
    and `grep CapEff /proc/self/status`.
12. Does RunAI put a stable job or workload name in the pod's env? `env | grep -iE 'runai|job|workload' | head`
13. Would the cluster admins run lxcfs, so `/proc` shows pod limits?

## 4. Problems that depend on your environment

The nvim, nu grammar and shell problems are now covered by twentyy's offline checks. These
two depend on the network and the terminal, so outside can't reproduce them.

1. **nu http vs curl.** For one internal URL that fails:
   ```
   curl -sS -o /dev/null -w '%{http_version} %{http_code}\n' <url>
   curl -sS --http1.1 -o /dev/null -w '%{http_version} %{http_code}\n' <url>
   curl -sS --noproxy '*' -o /dev/null -w '%{http_code}\n' <url>
   nu -c 'http get <url> | describe'
   SSL_CERT_FILE=<bundle path> nu -c 'http get <url> | describe'
   nu -c 'http get --insecure <url> | describe'
   nu --version; env | grep -iE 'proxy|ssl_cert'
   ```
2. **OSC 52.** Which copy fails in fish: `Ctrl-X` (copy the command line), a mouse
   selection, or something else? Inside tmux, outside it, or both? Your WezTerm version,
   and whether you connect with `runai exec` straight from WezTerm or from a WSL pane.
3. Anything else people hit regularly, with the exact error.

## 5. CI, registry and images

1. **Full text** of the `.gitlab-ci.yml` that runs now.
2. The order of layers in a final image, and where each one comes from.
3. The real base images (registry, path, tags) and, for each one:
   `crane config <base> | jq '{Env:.config.Env, Entrypoint:.config.Entrypoint, Cmd:.config.Cmd, User:.config.User}'`,
   `ldd --version | head -1`, `head -3 /etc/os-release`
4. Runner: the executor (kaniko, buildah, docker?), whether it's privileged, its
   ephemeral-storage limit, and whether `crane`, `jq` and `curl` are on it.
5. **GitLab generic packages.** The twentyy tar is about **1.93 GB**. What's the maximum
   package file size (Admin > Settings > CI/CD > Package Registry, or the error you get)?
   Can a CI job token read packages?
6. **Image size.** The twentyy layer adds about 1.93 GB to each base. Any registry or node
   limits on layer or image size? How long does a pod take to pull a new image today?
7. **Dotfile-only changes.** twentyy keeps `<base> + tar` as a cached image tag, and on
   every push CI only appends a repo layer of a few KB onto it. Can CI push extra tags to
   the registry, and is there a tag cleanup policy?
8. The image tags people pull, and who pulls them.

## 6. Artifactory (decides Ubuntu or Fedora, and what the one-off bundle needs)

1. `jf rt curl -s /api/repositories | jq -r '.[] | "\(.type)\t\(.packageType)\t\(.key)"' | sort`
2. For each `debian` and `rpm` repo: `jf rt curl -s /api/repositories/<key> | jq -r .url`
3. In a throwaway container or distro pointed at each one: `apt-get update` for `noble`
   (and `noble-updates`, `noble-security`), and `dnf makecache` for Fedora 42. Paste the
   last 10 lines. Then try `apt-get install -s build-essential libgl1 uidmap` or the
   `dnf install --assumeno` equivalent, to see whether the mirror has gaps.
4. The pypi remote's key, and whether `pip download --no-deps torch` resolves through it.
5. Which pip packages need system libraries today (opencv, anything that asked for `libGL`
   or `libglib`)?

## 7. The transfer

1. The real per-file cap, and any limit on count or total size per crossing. A full
   twentyy release is about 1.93 GB, so about 2.6 GB as base64 parts.
2. Which file types get dropped or changed. Is the base64 splitting still needed?
3. Can a `git bundle` (binary, a few KB) cross, or should git travel as `git format-patch`
   text?
4. How long one crossing takes, from outside to usable inside.

## 8. Usage

1. `atuin stats | head -n 30` on WSL and in a pod (or the top 30 commands from history).
2. Tools in the images that nobody uses.
3. Tools people asked for that aren't there.
4. Who uses this besides Guy, and on what (WSL, pods, both).

## 9. Credentials

twentyy uses passage (age-encrypted files) for tokens, with a git credential helper. These
questions decide how it's set up.

1. **Is the PVC shared?** From your pod: `ls -ld /data/* | head`. Can you read another
   user's directory (`ls /data/<someone else>`)? Does every pod run as uid 10001?
2. Where tokens and passwords live today, in pods and on WSL: env files, `.netrc`,
   `~/.git-credentials`, the jf config, opencode's config, anything else. Paths only, no values.
3. Which credentials people actually need inside: GitLab (PAT, deploy token, CI job token?),
   Artifactory, database passwords, model endpoint keys, others.
4. GitLab token policy: are personal access tokens allowed? Their maximum lifetime and
   scopes? Is git used over HTTPS or SSH?
5. On Windows: is Git for Windows installed, with Git Credential Manager?
   `git config --system --get credential.helper` from PowerShell.
6. Can each person have a private GitLab repo (to sync an encrypted store between pods and WSL)?

## 10. Inner-only facts twentyy needs in `local/`

List each one with its value, or say where it's configured: the CA cert (as PEM text),
the GitLab URL and project path, the registry and base image names, the Artifactory URL and
repo keys, the proxy, the PVC root, and anything else that would break if it were wrong.
