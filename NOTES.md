# Release notes

## 0.1.0

The first twentyy. A new WSL distro (Ubuntu 24.04) and new image tags, next to twentyx.

- Pods: home is `/data/<user>/twentyy`. `twentyy import` brings twentyx's state over.
- WSL: `install.sh --from .` in this folder, then clone `inside.bundle` (branch `inner-main`)
  to `~/twentyy` and run `~/twentyy/bin/twentyy link`.
- Put the internal CA in `~/twentyy/local/ca-bundle.crt` before `twentyy link`.
- Not in it: the inner CI, the Windows setup, `twentyy gc`, updating from the package registry.
