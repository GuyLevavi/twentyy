# Release notes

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
