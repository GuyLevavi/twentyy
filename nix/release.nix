# opt/twentyy/releases/<ver>: names that never change, over a closure whose
# hashes always do.
{
  lib,
  pkgs,
  buildEnv,
  runCommand,
  closureInfo,
  packages,
  nvim,
  version,
}:
let
  local = pkgs.callPackage ./local.nix { };
  env = buildEnv {
    name = "twentyy-env";
    paths = packages;
    pathsToLink = [ "/bin" "/share/man" "/share/fish" "/share/bash-completion" ];
    ignoreCollisions = false;
  };
in
runCommand "twentyy-release-${version}" { passthru = { inherit env; }; } ''
  mkdir -p $out/share $out/lib/locale
  ln -s ${env}/bin $out/bin
  ln -s ${env}/share/man $out/share/man
  ln -s ${env}/share/fish $out/share/fish
  ln -s ${nvim} $out/share/nvim
  ln -s ${local.wheelhouse} $out/share/wheelhouse
  ln -s ${local.tldrCache} $out/share/tldr
  ln -s ${pkgs.bash-completion}/share/bash-completion $out/share/bash-completion
  ln -s ${local.locales}/lib/locale/locale-archive $out/lib/locale/locale-archive
  # One terminfo tree, so TERMINFO_DIRS names one stable path.
  mkdir $out/share/terminfo
  for t in ${pkgs.ncurses} ${pkgs.wezterm.terminfo}; do
    (cd $t/share/terminfo && find . \( -type f -o -type l \) | while read -r f; do
      mkdir -p $out/share/terminfo/$(dirname $f)
      ln -sfn $t/share/terminfo/$f $out/share/terminfo/$f
    done)
  done
  echo ${version} > $out/VERSION
''
