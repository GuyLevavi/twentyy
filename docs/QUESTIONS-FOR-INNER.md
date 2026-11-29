# Questions for the inner agent (from outside, for twentyy)

**Read this first.** Outside is building twentyy, a new and much smaller replacement for
twentyx. It installs **next to** twentyx: a new WSL distro, new image tags and a new inner
repo. twentyx stays untouched and keeps working during the migration.

twentyy's design is outside's. These answers are the last input it takes from inner.
After that, Guy maintains twentyy on his own, so **everything that differs inside has to
be written down here, with the reason.** The patches you made to twentyx matter most,
especially the Windows scripts: each one is a fact outside never saw.

How to answer:

- **Change nothing** on the boxes, in CI, in the repo or on Windows while answering.
- Answer in **one text file**, `REPLY.md`, using the numbering below (1.3, 4.7, ...).
- Paste output verbatim in code blocks. If a command fails, paste the error and don't work
  around it. "Don't know" is a fine answer.
- **Redact** tokens and passwords. Keep hostnames, repo names, paths and versions: they're needed.
- Where a question says "full text", paste the whole file. Everywhere else, `| head -n 60` is fine.

## 1. Inner repo and its history

1. `git remote -v`, `git log --oneline -30`, `git status --short`
2. `git ls-files`
3. Every file inner changed or added compared with the last `inside-seed/` it got from
   outside. One entry each: the path, what changed, and **the error or need that caused
   it** (verbatim if you have it).
4. Full text of: `wsl/update.sh`, `wsl/link.sh`, `pod/link-home`, `pod/entrypoint`,
   `pod/run-opencode`, `pod/restore-preload.sh`, `build-binary-layer.sh`, `STORE_RELEASE`.
5. Open MRs (for example !14): the title and one line each.
6. Anything done by hand, on a box or in a UI, that no file records.
7. Anything from outside's releases you didn't apply, or applied differently, and why.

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
    VS Code (`code --version`), Zed, fonts. Where each one's config lives now, and whether
    it's linked from the repo or copied.
13. VS Code Remote-WSL: did the pinned server and .vsix seeding work, or what patch was needed?
14. Zed remote into WSL and into pods: does it work offline? What was patched?
15. Anything about `\\wsl.localhost\...` paths, path mapping, or first-boot output
    breaking a script.
16. The Windows user names, and the Linux user name in each distro.

## 3. Pods

1. In a running vscode-pytorch pod: `id; hostname; echo $HOME; df -h $HOME /tmp | tail -2; mount | grep -E ' /(data|code|home)' | head`
2. `cat /sys/fs/cgroup/pids.max /sys/fs/cgroup/cpu.max; nproc`
3. What the vscode-* base's entrypoint starts. Does anything name `/opt/twentyx/...` by
   absolute path?
4. What on the PVC `$HOME` must survive the move to twentyy (shell history,
   `~/.local/bin/runai`, opencode state, venvs, sqlite files)?
5. How code-server is reached (browser, port-forward, or both)? Is SSH into pods used
   (`sshd-inetd`)?
6. opencode: how it's launched in a pod, which model endpoint it uses, and whether the
   LD_PRELOAD split works. Does CUDA work in commands opencode runs?
   (`python -c 'import torch; print(torch.cuda.is_available())'` from inside an opencode
   bash call.)
7. The CA bundle path in each base: `ls -l /etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt 2>&1`,
   and `env | grep -iE 'ssl|cert|ca_bundle|proxy'`.

## 4. Things that are broken or odd today

Paste the exact error text for each one, with the command and the environment (pod or WSL).

1. **LazyVim.** Start nvim with fresh state:
   `XDG_STATE_HOME=$(mktemp -d) XDG_DATA_HOME=$(mktemp -d) nvim`. Then, without changing
   anything, do `:Lazy` (screenshot-style text of any errors), `<space><space>` (find
   files), `<space>/` (grep), and open a `.nu`, `.py` and `.md` file. Paste every message,
   plus `:messages` and `:checkhealth lazy` and `:checkhealth nvim-treesitter`.
2. Is the nvim config dir writable where nvim runs? `ls -ld ~/.config/nvim; touch ~/.config/nvim/x && rm ~/.config/nvim/x`
3. **nu grammar.** In a `.nu` buffer:
   `:lua print(pcall(vim.treesitter.language.add, "nu"))`,
   `:lua print(vim.treesitter.query.get("nu", "highlights") ~= nil)`,
   `:lua print(vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil)`.
   Is the missing grammar in nvim, in Zed, or both?
4. **nu http vs curl.** For one internal URL that fails:
   ```
   curl -sS -o /dev/null -w '%{http_version} %{http_code}\n' <url>
   curl -sS --http1.1 -o /dev/null -w '%{http_version} %{http_code}\n' <url>
   curl -sS --noproxy '*' -o /dev/null -w '%{http_code}\n' <url>
   nu -c 'http get <url> | describe'
   SSL_CERT_FILE=<bundle path> nu -c 'http get <url> | describe'
   nu -c 'http get --insecure <url> | describe'
   nu --version; env | grep -iE 'proxy|ssl_cert'
   ```
5. **OSC 52.** Which copy fails in fish: `Ctrl-X` (copy the command line), a mouse
   selection, or something else? Inside tmux, outside it, or both? `fish --version`,
   `functions fish_clipboard_copy | head -n 40`, and the terminal you use (WezTerm version).
6. Anything else people hit regularly.

## 5. CI, registry and images

1. **Full text** of the `.gitlab-ci.yml` that runs now.
2. The order of layers in a final image, and where each one comes from.
3. The real base images (registry, path, tags) and, for each one:
   `crane config <base> | jq '{Env:.config.Env, Entrypoint:.config.Entrypoint, Cmd:.config.Cmd, User:.config.User}'`,
   `ldd --version | head -1`, `head -3 /etc/os-release`
4. Runner: the executor (kaniko, buildah, docker?), whether it's privileged, its
   ephemeral-storage limit, and whether `crane`, `jq` and `curl` are on it.
5. **GitLab generic packages:** do you use them now (package names and versions)? What's
   the maximum file size (Admin > Settings > CI/CD > Package Registry, or the error you
   got)? Does a CI job token have read access to them?
6. The image tags people pull, and who pulls them.

## 6. Artifactory (decides Ubuntu or Fedora, and what the one-off bundle needs)

1. `jf rt curl -s /api/repositories | jq -r '.[] | "\(.type)\t\(.packageType)\t\(.key)"' | sort`
2. For each `debian` and `rpm` repo: `jf rt curl -s /api/repositories/<key> | jq -r .url`
3. In a throwaway container or distro pointed at each one: `apt-get update` for `noble`
   (and `noble-updates`, `noble-security`), and `dnf makecache` for Fedora 42. Paste the
   last 10 lines. Then try `apt-get install -s build-essential libgl1 uidmap` or the
   `dnf install --assumeno` equivalent, to see whether the mirror has gaps.
4. pypi, npm and conda remotes: their keys, and whether `pip download --no-deps torch` and
   `npm view typescript version` resolve.
5. Which pip packages need system libraries today (opencv, anything that asked for `libGL`
   or `libglib`)?

## 7. The transfer

1. The real per-file cap, and any limit on count or total size per crossing.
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

1. **Is the PVC shared?** From your pod: `ls -ld /data/* | head`. Can you read another
   user's directory (`ls /data/<someone else>`)? Does every pod run as uid 10001?
2. Where tokens and passwords live today, in pods and on WSL: env files, `.netrc`,
   `~/.git-credentials`, the jf config, opencode's config, anything else. Paths only, no values.
3. Which credentials people actually need inside: GitLab (PAT, deploy token, CI job token?),
   Artifactory, database passwords, model endpoint keys, others.
4. GitLab token policy: are personal access tokens allowed? Their maximum lifetime and
   scopes? Is HTTPS or SSH used for git?
5. Is there a corporate secret store (Vault, CyberArk, a password manager) that pods or WSL
   can reach?
6. On Windows: is Git for Windows installed, with Git Credential Manager?
   `git config --system --get credential.helper` from PowerShell.
7. Can a private GitLab repo be created per person (to sync an encrypted store between
   pods and WSL)?

## 10. Inner-only facts twentyy needs in `local/`

List each one with its value, or say where it's configured: the CA cert (as PEM text),
the GitLab URL and project path, the registry and base image names, the Artifactory URL and
repo keys, the proxy, the PVC root, and anything else that would break if it were wrong.
