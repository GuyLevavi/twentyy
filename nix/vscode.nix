# VS Code 1.115.0, three ways that must agree: code-server (pods, the browser),
# Microsoft's server for Remote-WSL / Remote-SSH (which demands the client's
# exact commit), and the desktop client (Windows inside; the Linux build here
# is for testing). The extensions are built into both servers, so there is
# nothing to install, seed or update at runtime.
#
# Re-pin: the commit is in the redirect of
#   https://update.code.visualstudio.com/<version>/server-linux-x64/stable
{
  lib,
  pkgs,
  runCommand,
  fetchurl,
}:
let
  version = "1.115.0";
  commit = "41dd792b5e652393e7787322889ed5fdc58bd75b";

  code-server =
    assert lib.assertMsg (
      lib.removePrefix "4." pkgs.code-server.version == lib.removePrefix "1." version
    ) "code-server ${pkgs.code-server.version} is not VS Code ${version}";
    pkgs.code-server;

  opencode = pkgs.vscode-utils.buildVscodeMarketplaceExtension {
    mktplcRef = {
      publisher = "sst-dev";
      name = "opencode";
      version = "0.0.13";
      hash = "sha256-6adXUaoh/OP5yYItH3GAQ7GpupfmTGaxkKP6hYUMYNQ=";
    };
  };
  extensions = with pkgs.vscode-extensions; [
    charliermarsh.ruff
    detachhead.basedpyright
    jnoortheen.nix-ide
    redhat.vscode-yaml
    tombi-toml.tombi
    mads-hartmann.bash-ide-vscode
    thenuprojectcontributors.vscode-nushell-lang
    sumneko.lua
    enkia.tokyo-night
    opencode
  ];
  addExtensions = dir: lib.concatMapStrings (e: ''
    for x in ${e}/share/vscode/extensions/*; do ln -s $x ${dir}/; done
  '') extensions;
in
rec {
  inherit version commit extensions;

  codeServer = runCommand "code-server-${code-server.version}-twentyy" { } ''
    cp -r ${code-server} $out
    chmod -R u+w $out
    substituteInPlace $out/bin/code-server --replace-fail ${code-server} $out
    ${addExtensions "$out/libexec/code-server/lib/vscode/extensions"}
  '';

  # Not patched: it links the host's glibc, like the interpreters pip expects.
  server =
    runCommand "vscode-server-${version}"
      {
        src = fetchurl {
          name = "vscode-server-linux-x64.tar.gz";
          url = "https://update.code.visualstudio.com/commit:${commit}/server-linux-x64/stable";
          hash = "sha256-2CQBU7TfYNO4m1Mf6Q0QXFt8C2txJgcN9kd7wX355J4=";
        };
      }
      ''
        mkdir $out
        tar -xzf $src -C $out --strip-components=1
        grep -q ${commit} $out/product.json
        ${addExtensions "$out/extensions"}
      '';

  desktop = pkgs.vscode.overrideAttrs (_: {
    inherit version;
    # nixpkgs expects a newer release's ripgrep path; this one's is static.
    prePatch = "mkdir -p resources/app/node_modules/@vscode/ripgrep-universal/bin/linux-x64; touch resources/app/node_modules/@vscode/ripgrep-universal/bin/linux-x64/rg";
    src = fetchurl {
      name = "code-stable-x64-${version}.tar.gz";
      url = "https://update.code.visualstudio.com/${version}/linux-x64/stable";
      hash = "sha256-eDSGfF05h5HPTZNeV9l/SBV+9fIV9iVnommM5P/cGgA=";
    };
  });

  # The desktop client with the one extension it needs to reach a pod.
  desktopRemote = pkgs.vscode-with-extensions.override {
    vscode = desktop;
    vscodeExtensions = [ pkgs.vscode-extensions.ms-vscode-remote.remote-ssh pkgs.vscode-extensions.enkia.tokyo-night ];
  };
}
