# ONE package list, for pods and WSL: twentyx's tools plus the 20261013
# pod-full set. gates/REQUIRED lists the commands a release may not lose.
{ pkgs }:
let
  local = pkgs.callPackage ./local.nix { };
  # util-linux whole would shadow the base image's mount, kill and friends.
  taskset = pkgs.runCommand "taskset" { } ''
    mkdir -p $out/bin
    ln -s ${pkgs.util-linuxMinimal}/bin/taskset $out/bin/taskset
  '';
in
with pkgs;
[
  # shells
  (fish.override { usePython = false; })
  nushell
  (xonsh.override { extraPackages = _: [ xonsh.xontribs.xonsh-direnv ]; })
  carapace
  bash-completion
  starship
  zoxide
  atuin
  direnv
  fzf
  tmux
  tini # PID 1 in a pod
  taskset

  # core CLI
  ripgrep
  fd
  bat
  eza
  gitMinimal
  git-lfs
  delta
  lazygit
  jq
  yq-go
  btop
  dust
  sd
  tree
  file
  less
  just
  hyperfine
  watchexec
  moreutils
  yazi
  resvg
  imagemagick
  chafa
  poppler-utils
  tealdeer
  man-pages
  man-pages-posix
  glow
  ncurses # infocmp, for fish's TERM clamp

  # debugging
  strace
  lsof
  binutils
  patchelf
  patch
  psmisc
  procs

  # network
  openssl
  openssh
  curl
  dnsutils
  iproute2
  socat
  xh
  nginx

  # editor, its LSPs, formatters, debug adapter
  (neovim.override {
    viAlias = true;
    vimAlias = true;
    withRuby = false;
    withPython3 = false;
  })
  tree-sitter
  basedpyright
  ruff
  nixd
  nixfmt
  statix
  bash-language-server
  yaml-language-server
  lua-language-server
  taplo
  tombi
  package-version-server
  vscode-langservers-extracted
  markdown-oxide
  python3Packages.debugpy
  stylua
  shellcheck
  shfmt

  # agent
  local.opencode
  local.openCodeReview
  bubblewrap

  # credentials
  passage
  age

  # data
  sqlite
  local.sqlit
  jless
  ffmpeg-headless

  # python, node, builds (no Nix gcc: make must find the base image's cc)
  local.pbs310
  local.pbs311
  uv
  gnumake
  nodejs

  # cluster, containers
  glab
  minio-client
  openshift
  podman
  podman-compose
  lazydocker
  (callPackage ./vscode.nix { }).codeServer
  nvtopPackages.nvidia

  # archives
  rsync
  zstd
  unzip
  p7zip
  pv
]
