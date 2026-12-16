# Release notes

## 0.2.1

- graphify 0.9.130 (`graphify`, `graphify-mcp`): a graph of the code that opencode asks before it
  greps or reads whole files. `graphify update .` builds it from the code alone, offline, with no
  LLM. opencode starts `graphify-mcp` in every project (tools `query_graph`, `affected`,
  `shortest_path`, `get_node` and more), and the global AGENTS.md tells the model to build the
  graph and ask it first.
- `graphify extract .` also reads docs, PDFs, Word and Excel files and images through the model
  in `~/.config/opencode/opencode.json`: the same URL, model, model `options` and
  `TWENTYY_LLM_KEY`. `TWENTYY_GRAPHIFY_MODEL=provider/model` picks another of its models.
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
