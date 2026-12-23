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
  vscode,
  version,
  workmuxSrc,
  skillsSrc,
}:
let
  local = pkgs.callPackage ./local.nix { };
  # skills/<category>/<name>; these categories are Claude and git-hook machinery
  # opencode cannot run.
  reject = [ "deprecated" "in-progress" "misc" ];
  dirsIn = p: builtins.attrNames (lib.filterAttrs (_: t: t == "directory") (builtins.readDir p));
  skills = lib.concatMap (c: map (n: "${skillsSrc}/skills/${c}/${n}") (dirsIn "${skillsSrc}/skills/${c}")) (
    builtins.filter (c: !(builtins.elem c reject)) (dirsIn "${skillsSrc}/skills")
  );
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
  ln -s ${vscode.server} $out/share/vscode-server
  echo ${vscode.commit} > $out/share/vscode-commit
  ln -s ${local.batCache} $out/share/bat
  mkdir $out/share/themes
  cp ${local.tokyonight} $out/share/themes/tokyonight_night.tmTheme
  mkdir $out/share/opencode
  ln -s ${local.opencodePlugin}/node_modules $out/share/opencode/node_modules
  cp ${./opencode-plugin/package.json} $out/share/opencode/package.json
  cp ${./opencode-plugin/package-lock.json} $out/share/opencode/package-lock.json
  # The same revision as the workmux binary.
  mkdir $out/share/opencode/plugins
  cp ${workmuxSrc}/resources/opencode/plugins/workmux-status.ts $out/share/opencode/plugins/
  cp ${local.rtkPlugin}/rtk.ts $out/share/opencode/plugins/
  mkdir -p $out/share/opencode2/plugins $out/share/pi/extensions
  cp -r ${workmuxSrc}/resources/opencode/v2/workmux-status $out/share/opencode2/plugins/
  cp ${local.rtkPlugin}/rtk.ts $out/share/opencode2/plugins/
  cp ${workmuxSrc}/resources/pi/extensions/workmux-status.ts ${local.piExtensions}/rtk.ts $out/share/pi/extensions/
  mkdir $out/share/opencode/skills
  ${lib.concatMapStrings (s: "cp -r ${s} $out/share/opencode/skills/
") skills}
  ln -s ${local.pythons}/bin $out/pythons
  ln -s ${pkgs.bash-preexec}/share/bash $out/share/bash-preexec
  # Copied, not linked: the tar makes these group-writable, and VS Code copies
  # the widget scripts with their mode, then overwrites them.
  mkdir $out/share/jupyter
  cp -r ${local.jupyter}/{nbextensions,kernels,launch.py} $out/share/jupyter/
  chmod -R u+w $out/share/jupyter
  ln -s ${local.jupyter}/site $out/share/jupyter/site
  ln -s ${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt $out/share/ca-bundle.crt
  ln -s ${local.wheelhouse} $out/share/wheelhouse
  ln -s ${local.tldrCache} $out/share/tldr
  ln -s ${pkgs.bash-completion}/share/bash-completion $out/share/bash-completion
  ln -s ${pkgs.nss_wrapper}/lib/libnss_wrapper.so $out/lib/libnss_wrapper.so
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
