# ONE package list, for pods and WSL: twentyx's tools plus the 20261013
# pod-full set. gates/REQUIRED lists the commands a release may not lose.
{ pkgs, vscode }:
let
  local = pkgs.callPackage ./local.nix { };
  # util-linux whole would shadow the base image's mount, kill and friends.
  taskset = pkgs.runCommand "taskset" { } ''
    mkdir -p $out/bin
    ln -s ${pkgs.util-linuxMinimal}/bin/taskset $out/bin/taskset
  '';
  # The binary alone: its completions would bring a second Python, 135 MB.
  fastfetch = pkgs.runCommand "fastfetch" { } ''
    install -D ${pkgs.fastfetch-unwrapped}/bin/fastfetch $out/bin/fastfetch
  '';
in
with pkgs;
[
  # shells
  (fish.override { usePython = false; })
  nushell
  carapace
  bash-completion
  starship
  zoxide
  atuin
  direnv
  fzf
  tmux
  local.workmux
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
  fastfetch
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
  nginx

  # editor, its LSPs, formatters, debug adapter
  (neovim.override {
    viAlias = true;
    vimAlias = true;
    withRuby = false;
    withPython3 = false;
  })
  tree-sitter
  (callPackage ./basedpyright.nix { }).cli
  ruff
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
  local.codegraph
  # experimental, beside opencode
  local.opencode2
  local.pi
  rtk
  bubblewrap


  # data
  sqlite
  s5cmd
  local.postgresClient
  local.sqlit
  rainfrog # vim keys: PostgreSQL, MySQL, SQLite
  vi-mongo # vim keys: MongoDB
  mongosh
  # Without Avro: libserdes does not build in this nixpkgs.
  (kcat.overrideAttrs (o: { buildInputs = [ zlib rdkafka yajl ]; }))
  kafkactl
  posting # HTTP and GraphQL requests, in a TUI
  jless
  ffmpeg-headless

  # python, node, builds (no Nix gcc: make must find the base image's cc)
  local.pbs310
  local.pbs311
  uv
  gnumake
  nodejs

  # cluster
  glab
  openshift
  # the cluster, as twentyx had it
  kubectl
  k9s
  kubectx
  stern
  kubernetes-helm
  skopeo
  dive
  vscode.codeServer

  # archives
  rsync
  zstd
  unzip
  p7zip
  pv
]
