# twentyy: dotfile sync, essential tools, terminal fixes

Research only. Every nixpkgs version below comes from evaluating nixos-unstable `78cc855`
(2026-11-29). Where I read source rather than docs, the section says so.

## 1. chezmoi for team profiles: no

Dotfile changes already happen inside. A push to the internal repo reaches WSL right away
(in twentyx, `wsl/update.sh`; in twentyy, `twentyy sync`). Pods are only behind because
twentyx's assemble CI didn't run on dotfile-only changes. chezmoi wouldn't speed up any of
that, because the pace is set by git and CI, not by how the files get linked.

What would help, without chezmoi:

- **Pods: run CI on a dotfile-only change, and make that job cheap.** Split the image into
  `<base>+tar` (built once per release and cached under its own tag) and a repo layer
  appended on top. A dotfile push then appends a layer of a few KB to the cached image,
  without downloading the tar again. This is twentyx's layering advantage, kept on purpose.
- **Pods, optionally instant:** if `$HOME/twentyy` (a clone on the PVC) exists, the
  entrypoint links from it after `git pull --ff-only` with a short timeout, and falls back
  to the baked `/opt/twentyy/repo`. A running pod then picks up a push with `twentyy sync`.
- **Team profiles:** `local/profiles/<name>/` holds an overlay with the same tree shape as
  `dotfiles/`, and `~/.config/twentyy/profile` names whose overlay to use. Profile files win
  over common ones. Personal preferences live there, so the shared `dotfiles/` changes less
  and the next `inside.bundle` merges cleanly. Fixes to the shared files can still be
  pushed inside. They merge like any git change.
- **Fast add:** `twentyy add <path> [--common]` moves the file into your profile (or into
  `dotfiles/`), links it back and runs `git add`. `twentyy sync` does pull, link, then push.
  Together that's about 60 lines.

Why chezmoi still loses:

- **It copies files.** It then asks before overwriting one you changed, so a non-interactive
  entrypoint has to either `--force` over personal overrides or stop. `twentyy link`'s rule
  (a symlink is ours, a real file is yours) avoids that.
- **Its model is one repo per person.** The only team-layering write-up I found
  ([discussion #2574](https://github.com/twpayne/chezmoi/discussions/2574)) needs a fork
  per person, the shared base pulled as an external, and a second source dir.
- **It can't tell users apart in pods.** Everyone is uid 10001 and hostnames are random,
  so it would need an explicit profile variable anyway.
- **Its templates and encryption aren't needed.** The only difference between machines is
  pod vs. WSL, which the shell config already checks at runtime. Secrets are in passage.

Anyone who wants chezmoi for their own extra files can still use it. `twentyy link` treats
those as real files and leaves them alone.

## 2. Essential additions

These are on top of twentyx's set, which carries over: atuin, bat, btop, delta, direnv,
dust, eza, fd, fzf, glab, jq, just, k9s, lazygit, ripgrep, sd, starship, tmux, visidata,
xh, yazi, zoxide, nu, fish, nvim, uv, ruff, sqlit, passage.

| Tool | nixpkgs | Why |
|---|---|---|
| `tmuxPlugins.resurrect` + `tmuxPlugins.continuum` | in nixpkgs | Saves sessions, windows, panes, working dirs and programs, and restores them when the tmux server starts. On the PVC, a pod restart no longer costs your layout. Load them from the tar, never through tpm (it clones). Section 3 has the config |
| carapace | 1.8.2 | nu's completions are thin without it. It's the standard external completer for nu, and fish can use it too |
| tealdeer | 1.9.1 | Offline `tldr` pages, the help you'd otherwise search for. **Offline:** bake the pages archive into the tar and set `TEALDEER_CACHE_DIR`, because it downloads on first use |
| py-spy | 0.4.4 | `py-spy dump --pid` on a stuck training job, with no restart. **Pods:** needs ptrace (question for inner) |
| duckdb | 1.5.5 | SQL straight over parquet and CSV on the PVC. **Offline:** set `autoinstall_known_extensions=false`. Parquet and JSON are built in |

Left out as not essential: nvtop and nvitop (btop covers GPUs, section 4), difftastic,
ast-grep, pueue, gdu, jj, and the shell bench. xonsh is in nixpkgs (0.25.0, with
xonsh-direnv and vox). It's worth a personal try for Python-heavy work, but it isn't a
default.

## 3. tmux: session restore and Shift+Enter

nixpkgs has tmux 3.8, so `extended-keys-format csi-u` (which needs 3.5+) is available.

```tmux
# Restore. Save dir is on the PVC, so a new pod restores the last layout.
set -g @resurrect-dir '~/.local/share/tmux/resurrect'
set -g @resurrect-capture-pane-contents 'on'
set -g @continuum-restore 'on'          # restore when the server starts (the entrypoint's tmux)
set -g @continuum-save-interval '10'    # minutes
run-shell /opt/twentyy/current/share/tmux-plugins/resurrect/resurrect.tmux
run-shell /opt/twentyy/current/share/tmux-plugins/continuum/continuum.tmux   # must come after status-right is set

# Shift+Enter and other modified keys, through to opencode and nvim.
set -s extended-keys on
set -s extended-keys-format csi-u
set -as terminal-features ',*:extkeys'
```

Two catches:

- **continuum's ordering:** continuum hooks into `status-right`. Load it after the
  `status-right` line (the cgroup line from section 4), or it never saves.
- **Two pods of the same person share `$HOME`,** so the last one to save wins. That's fine
  for one pod per person. With several, put something per-workload in `@resurrect-dir`.
  Whether RunAI exposes a stable job name in the pod's env is a question for inner.

If opencode still submits on Shift+Enter inside tmux, the workaround from
[opencode#30544](https://github.com/anomalyco/opencode/issues/30544) forces it:
`bind -n S-Enter send-keys Escape "[13;2u"`. Ctrl+J also inserts a newline in opencode.

## 4. btop: GPUs and the pod's real CPU and memory

**GPU: btop already does it.** nixpkgs' btop 1.4.8 builds with `BTOP_GPU` on (the default
in its CMakeLists). At runtime it `dlopen`s `libnvidia-ml.so.1`, and it shows GPU boxes on
keys 5 to 7, plus a summary in the CPU box (`show_gpu_info`). The catch is the library
search. Nix's glibc doesn't read the host's `/etc/ld.so.cache`, and `cudaSupport` only adds
NixOS's `/run/opengl-driver/lib`. So `bin/btop` should be a small wrapper:

```sh
#!/bin/sh
# NVML comes from the host driver that the GPU runtime mounts in, at a base-dependent path.
d=$(/sbin/ldconfig -p 2>/dev/null | sed -n 's|.*=> \(.*\)/libnvidia-ml\.so\.1$|\1|p' | head -1)
[ -n "$d" ] && export LD_LIBRARY_PATH="$d${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec /opt/twentyy/current/libexec/btop-real "$@"
```

That replaces nvtop and nvitop. For per-process GPU memory, `nvidia-smi` is mounted in by
the GPU runtime anyway.

**cgroup: no TUI does it.** btop's Linux collector reads `/sys/fs/cgroup` for exactly one
thing, `cpuset.cpus.effective`, which only hides cores the pod can't use (I read the
1.4.8 source). Memory and CPU quota come from `/proc`, which shows the node. bottom has
the same gap, with an open request
([bottom#1754](https://codeberg.org/ClementTsang/bottom/issues/1754)). below and
systemd-cgtop need root or systemd.

So carry twentyx's `libexec/airgap-tmux-status` over as `libexec/twentyy-tmux-status`.
It already reads `cpu.max`, `cpu.stat`, `memory.max`, `memory.current` minus
`inactive_file`, and `pids.max`, and colours them at 75 and 90%. Use btop for processes and
GPUs, and the status line for the limits that actually apply. The cluster-wide fix would be
lxcfs, which makes `/proc` inside a pod show the pod's limits for every tool. That's an
admin decision for inner, not something twentyy can ship.

## 5. WezTerm: Shift+Enter

Terminals send plain Enter for Shift+Enter unless told otherwise. Bind it to the CSI u
sequence in `inside/windows/wezterm.lua`:

```lua
config.keys = config.keys or {}
table.insert(config.keys, {
  key = 'Enter', mods = 'SHIFT',
  action = wezterm.action.SendString '\x1b[13;2u',
})
```

This works on every path WezTerm opens (WSL, `runai exec`, ssh), because it's just bytes.
tmux (section 3) parses it as S-Enter and passes it on in csi-u form. opencode, nvim and
fish 4 all read CSI u.

Don't set `enable_kitty_keyboard` as well. tmux doesn't speak the kitty protocol, and
WezTerm's docs say not to combine it with `enable_csi_u_key_encoding`. The one side
effect: bash run directly in WezTerm, outside tmux, prints `[13;2u` on Shift+Enter, because
readline doesn't parse CSI u. Inside tmux, a pane that didn't ask for extended keys gets
plain Enter.

I couldn't test this from here, since there's no Windows or WezTerm. Check it by running
`cat -v` in WSL, in tmux and in a pod, and pressing Shift+Enter. It should print `^[[13;2u`.
In opencode, it should insert a newline.

## 6. Questions for inner

1. Is ptrace allowed in pods (`py-spy dump` on your own process)?
2. Does RunAI expose a stable job or workload name in the pod's environment (for the
   resurrect dir)?
3. Would the cluster admins run lxcfs (for `/proc` that shows pod limits)?

## Sources

- nixpkgs nixos-unstable `78cc855`, evaluated locally, and btop 1.4.8 source from it
  (`src/linux/btop_collect.cpp`, `CMakeLists.txt`)
- chezmoi team layering: [discussion #2574](https://github.com/twpayne/chezmoi/discussions/2574)
- tmux extended keys: [pi tmux docs](https://pi.dev/docs/latest/tmux), [terminal keyboard protocol write-up](https://blog.fsck.com/agent-blog/2026/02/26/terminal-keyboard-protocol/)
- opencode Shift+Enter: [opencode#30544](https://github.com/anomalyco/opencode/issues/30544)
- bottom cgroup scoping: [bottom#1754](https://codeberg.org/ClementTsang/bottom/issues/1754)
- Terminal Trove wrap-ups ([October 2026](https://terminaltrove.com/blog/terminal-trove-october-2026-wrap-up/), [April 2026](https://terminaltrove.com/blog/terminal-trove-april-2026-wrap-up/)) and the [HN xonsh thread](https://hn.svelte.dev/item/43134563), from the first pass
