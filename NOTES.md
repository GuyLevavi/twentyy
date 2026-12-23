# Release notes

## 0.2.1

For a small model with little or no thinking (Qwen), two tools that cut what it has to search and read:

- codegraph 1.6.7: a graph of the code, as one opencode tool, `codegraph_explore`. It answers
  "how does X work / what calls X / what breaks" with the code itself, line-numbered. `codegraph
  init` in a project makes the index (offline, no LLM); while opencode runs it keeps itself
  current. Its telemetry and update check are off. The global AGENTS.md tells the model to use it
  before `rg`, and to run `codegraph init` when there is no index.
- rtk 1.3.0: opencode's shell commands (git, tests, builds, ls) come back shortened. Files are
  read in full. `RTK_DISABLED=1 <command>` gives the full output; AGENTS.md says so.
- Experimental, beside opencode, which stays the default. All three take opencode's provider, key,
  AGENTS.md and codegraph from `twentyy link`; nothing to set up inside.
  - `opencode2` (2.5.0): its own config (`~/.config/opencode2`) and sessions. No language servers.
  - `pi` (1.11.0): a small agent with a much shorter prompt. It never asks before running a
    command. Its `/model` thinking levels do nothing: the model's options are opencode.json's.
  - `pi-roam` (1.11.0, alpha): pi in the browser. It prints a sign-in link on port 8799, and
    `pi-roam stop` ends it; until then it keeps about 450 MB. Its agents have your full access.
    It needs an `/etc/passwd` entry, so a pod whose `/etc/passwd` is read-only cannot run it.
- opencode in the browser: `opencode web` (port 4096, user `opencode`, the password it prints) and
  `opencode2 web` (port 4097, a link that signs in once; it runs until `opencode2 service stop`).
- These pages and Pi Roam's listen on localhost only. On WSL they open by themselves in a
  window of their own (Edge without tabs or address bar; no Edge: your browser). `opencode web`'s
  asks for the password it printed. For a pod, run the `runai workspace port-forward` line they
  print in WSL first, with the same port on both sides. code-server's `/proxy/<port>/` does not work for them.
- A new terminal, ssh login, `runai exec` or tmux window starts with where you are (fastfetch): user
  and pod, the pod's CPU and memory limits, its GPUs, twentyy's version. Not in splits, scripts or
  nested shells. `TWENTYY_GREET=0` in `~/.config/twentyy/env` turns it off.
- Inner, once: in `local/opencode.json`, give the model `"attachment": true` and
  `"modalities": {"input": ["text", "image"], "output": ["text"]}` so opencode sends it images.
  Then publish this folder, set `RELEASE`, push.

## 0.2.0

- Everything in one release: podman and its helpers (WSL, installed by `twentyy update`), and
  s5cmd in the tar. `twentyy debs`, `twentyy extras` and their packages are gone.
- Gone: mc (s5cmd does S3) and xonsh (fish, nu, bash remain; a saved `xonsh` choice starts fish).
- Nothing heavy compiles: stock pyarrow from the Nix cache, workmux's and ocr's release
  binaries, opencode patched from the cached build.
- No sha256 lists anywhere. Each carried part checks itself (`gzip -t`); `reassemble.sh` names
  what to resend as `RESEND <file> 3 17-19`.
- nixpkgs of 2026-12-09, workmux and opencode's skills of 2026-12-13. VS Code stays 1.115.0,
  so the Windows kit stays `windows-1`.
- Python on WSL as in twentyx: `python`, `python -m venv` and pip (Ubuntu's, from the debs). An
  active venv's `bin/` is put back on PATH at each prompt, a venv made elsewhere (twentyx's
  /nix/store Python) is named with how to remake it, and a CA path that does not exist here
  (twentyx's `/var/lib/airgap-env`) is replaced by ours, with a one-line
  notice naming the variable.
- WSL: `~/win` links to your Windows profile (`%USERPROFILE%`, e.g. `/mnt/c/Users/<you>`).
- No passage: keys go in `~/.config/twentyy/secrets.env` (0600, `twentyy link` makes it):
  `TWENTYY_LLM_KEY=` for opencode, `GITLAB_TOKEN=` for git and `twentyy update`. In pods give
  them as a Kubernetes secret instead. WSL git still uses Windows' login. sqlit asks for its
  passwords each time. **Before you update**, copy your keys out: `passage show llm/key`,
  `passage show git/<gitlab host>`.
- Windows 10: when the kit's WSL MSI will not install, setup keeps its log
  (`%TEMP%\twentyy-wsl-msi.log`), says why, and carries on with Windows' own WSL; with no WSL 2
  kernel the distro becomes WSL 1 (everything but podman).
- Inner, once: publish this folder, set `RELEASE`, push. `RELEASES.sha256`, `DEBS`, `EXTRAS`
  and `debs.list` leave the repo with this pull.

## 0.1.1

- workmux, with its opencode status plugin, the opencode skills, and the cluster tools
  (kubectl, k9s, kubectx, stern, helm, skopeo, dive): all things twentyx had.
- Windows: clone the inner repo and run `setup.cmd`; the kit and the release come from the
  package registry. Inner's branch is `main`.
- Colours come from the terminal's Tokyo Night; only delta's diff backgrounds are ours.
- WezTerm: Ctrl+Shift+O/Y/D/E open twentyx, PowerShell or cmd as a tab, window or pane.
- `git push` on WSL uses Windows' login when passage has no token.

## 0.1.0

The first twentyy. A new WSL distro (Ubuntu 24.04) and new image tags, next to twentyx.

- Pods: home is `/data/<user>/twentyy`. `twentyy import` brings twentyx's state over.
- WSL: `install.sh --from .` in this folder, then clone `inside.bundle` (branch `inner-main`)
  to `~/twentyy` and run `~/twentyy/bin/twentyy link`.
- Put the internal CA in `~/twentyy/local/ca-bundle.crt` before `twentyy link`.
- Inner, once: `local/ci.env` (from `ci/ci.env.example`), `local/ca-bundle.crt`,
  `local/opencode.json`, and the CI variables it names. Then `./publish.sh <folder>` and push.
- Boxes: `twentyy update` installs the newest published release.
- Windows: `windows-1.tar` beside this folder (named `release`), then `SETUP.ps1`. It needs a
  restart once, admin for the WSL features, the Visual C++ runtime and the CA, and no network.
- Databases: SQLTools (PostgreSQL), MongoDB, GraphQL and Kafka in VS Code; rainfrog, vi-mongo,
  mongosh, kcat (no Avro), kafkactl and posting in the terminal. A `.vsix` in the inner repo's
  `vsix/` reaches everyone at their next `twentyy link`.
- Not in it: `twentyy gc`.
