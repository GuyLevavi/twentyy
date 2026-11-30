# basedpyright with upstream pyright's default, "standard", in place of its own
# very loud "recommended". Patched, because there is no user-wide setting: this
# reaches the CLI, nvim, opencode and VS Code alike. A project's own
# typeCheckingMode still wins.
{ basedpyright, vscode-extensions, runCommand }:
let
  defaults = f: ''
    substituteInPlace ${f} \
      --replace-fail 'initializeTypeCheckingMode("recommended")' 'initializeTypeCheckingMode("standard")' \
      --replace-fail 'void 0===e?(0,t.getRecommendedDiagnosticRuleSet)():super' 'void 0===e?super.getDiagnosticRuleSet("standard"):super'
  '';
  lsp = f: ''
    substituteInPlace ${f} --replace-fail 'typeCheckingMode:"recommended"' 'typeCheckingMode:"standard"'
  '';
in
{
  cli = runCommand "basedpyright-${basedpyright.version}-standard" { } ''
    cp -r ${basedpyright} $out
    chmod -R u+w $out
    grep -rlI ${basedpyright} $out | while read -r f; do substituteInPlace "$f" --replace-fail ${basedpyright} $out; done
    for l in $(find $out -type l); do
      t=$(readlink $l)
      case "$t" in ${basedpyright}/*) ln -sfn "$out''${t#${basedpyright}}" $l ;; esac
    done
    ${defaults "$out/lib/node_modules/pyright-root/dist/pyright.js"}
    ${defaults "$out/lib/node_modules/pyright-root/dist/pyright-langserver.js"}
    ${lsp "$out/lib/node_modules/pyright-root/dist/pyright-langserver.js"}
  '';
  extension =
    let
      e = vscode-extensions.detachhead.basedpyright;
    in
    runCommand "vscode-basedpyright-standard" { passthru.extId = "detachhead.basedpyright"; } ''
      cp -r ${e} $out
      chmod -R u+w $out
      d=$out/share/vscode/extensions/detachhead.basedpyright
      ${defaults "$d/dist/server.js"}
      ${lsp "$d/dist/server.js"}
    '';
}
