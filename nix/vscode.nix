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

  # Straight from the Marketplace: what nixpkgs lacks, or packages for another
  # platform (its jupyter has arm64 binaries only, its debugpy Python 3.9's).
  # Unpatched: they must load into the base image's glibc as well as ours.
  market =
    publisher: name: version: hash: target:
    runCommand "vscode-${name}-${version}"
      {
        nativeBuildInputs = [ pkgs.unzip ];
        passthru.extId = "${publisher}.${name}";
        src = fetchurl {
          inherit hash;
          name = "${name}.vsix";
          url = "https://${publisher}.gallery.vsassets.io/_apis/public/gallery/publisher/${publisher}/extension/${name}/${version}/assetbyname/Microsoft.VisualStudio.Services.VSIXPackage${
            lib.optionalString target "?targetPlatform=linux-x64"
          }";
        };
      }
      ''
        unzip -q $src
        mkdir -p $out/share/vscode/extensions
        mv extension $out/share/vscode/extensions/${publisher}.${name}
        ${lib.optionalString (name == "debugpy") ''
          # Where it leaves its endpoints; it fails to activate without.
          ln -s /tmp/twentyy-debugpy $out/share/vscode/extensions/${publisher}.${name}/.noConfigDebugAdapterEndpoints
        ''}
        ${lib.optionalString (name == "jupyter") ''
          # It copies widget scripts into its own directory, and only webview
          # resources from there load. inside/libexec/link makes the target.
          ln -s /tmp/twentyy-jupyter $out/share/vscode/extensions/${publisher}.${name}/temp
        ''}
      '';

  extensions = with pkgs.vscode-extensions; [
    # Python, notebooks
    (market "ms-python" "python" "2026.4.0" "sha256-HQfmDV6rJX6l1pGybe8//2QrTSwE+rlEJOi4/iW69lY=" true)
    (market "ms-python" "debugpy" "2026.6.0" "sha256-OuQX94vOF5krng77oWCkOoWotpW9OH4VDU3yTjZsewE=" true)
    (market "ms-toolsai" "jupyter" "2025.9.1" "sha256-v5WsVVbz23Dy+Bb7r3NerlUBNDWElL0yOH/oZjYicRk=" true)
    ms-toolsai.jupyter-keymap
    ms-toolsai.jupyter-renderers
    ms-toolsai.vscode-jupyter-cell-tags
    ms-toolsai.vscode-jupyter-slideshow
    (pkgs.callPackage ./basedpyright.nix { }).extension
    charliermarsh.ruff
    njpwerner.autodocstring

    # other languages
    redhat.vscode-yaml
    tombi-toml.tombi
    mads-hartmann.bash-ide-vscode
    thenuprojectcontributors.vscode-nushell-lang
    sumneko.lua
    samuelcolvin.jinjahtml
    nefrob.vscode-just-syntax
    ms-vscode.makefile-tools
    esbenp.prettier-vscode
    dbaeumer.vscode-eslint
    mikestead.dotenv
    editorconfig.editorconfig

    # databases and services. SQLTools' SQLite driver is not here: it npm-installs
    # sqlite3 on first use. sqlite-viewer, sqlit and rainfrog cover SQLite.
    (market "mtxr" "sqltools" "0.28.6" "sha256-SpVFH+Qf9tpnNm4J5z3fOhWzzYP0LknDNm88JHMxkIU=" false)
    (market "mtxr" "sqltools-driver-pg" "0.5.8" "sha256-Gjt8Y+ibr431kbDo84IITacd3OMLB+RMoqrObz7UPwY=" false)
    # 1.16.0: the newest that runs on VS Code 1.115.
    (market "mongodb" "mongodb-vscode" "1.16.0" "sha256-cnKYDrExL3yDJkEofWPglzMa50KDMgKQxsM5zK1RaBs=" false)
    graphql.vscode-graphql
    graphql.vscode-graphql-syntax
    (market "jeppeandersen" "vscode-kafka" "0.31.0" "sha256-9G2UwQAM9Z6IyqTMpz9zaHA8e/uYAI1+NaTVJX1AuiI=" true)

    # git, environment
    mhutchie.git-graph
    mkhl.direnv
    # More than half of it is source maps.
    (runCommand "vscode-gitlab-workflow" { passthru.extId = "gitlab.gitlab-workflow"; } ''
      mkdir -p $out/share/vscode/extensions
      tar -C ${gitlab.gitlab-workflow}/share/vscode/extensions --exclude='*.map' -c gitlab.gitlab-workflow \
        | tar -C $out/share/vscode/extensions -x
    '')

    # looking at files
    mechatroner.rainbow-csv
    grapecity.gc-excelviewer
    (market "qwtel" "sqlite-viewer" "26.9.1" "sha256-S8RRt8L5v2cOYcvkFbYXhVlDk+vRLeOSI7s8iViCMdc=" true)
    (market "dvirtz" "parquet-viewer" "3.1.1" "sha256-Nl5vIxng1aRl3ZXiFr7rjoEK1tAxLiRg379reSgy2Ck=" false)
    # It declares itself client-side, where the pod's files are not.
    (runCommand "vscode-pdf"
      {
        nativeBuildInputs = [ pkgs.jq ];
        passthru.extId = "tomoki1207.pdf";
      }
      ''
        cp -r ${tomoki1207.pdf} $out
        chmod -R u+w $out
        p=$out/share/vscode/extensions/tomoki1207.pdf/package.json
        jq '.extensionKind = ["workspace"]' ${tomoki1207.pdf}/share/vscode/extensions/tomoki1207.pdf/package.json > $p
      ''
    )
    ms-vscode.hexeditor

    # Markdown
    yzhang.markdown-all-in-one
    davidanson.vscode-markdownlint
    bierner.markdown-mermaid

    # editing
    usernamehw.errorlens
    christian-kohler.path-intellisense
    gruntfuggly.todo-tree
    oderwat.indent-rainbow
    naumovs.color-highlight
    stkb.rewrap
    humao.rest-client

    # agent
    (market "sst-dev" "opencode" "0.0.13" "sha256-6adXUaoh/OP5yYItH3GAQ7GpupfmTGaxkKP6hYUMYNQ=" false)

    # themes to pick from; Tokyo Night is the default
    enkia.tokyo-night
    catppuccin.catppuccin-vsc
    dracula-theme.theme-dracula
    jdinhlife.gruvbox
    sainnhe.gruvbox-material
    (market "sainnhe" "everforest" "0.3.0" "sha256-nZirzVvM160ZTpBLTimL2X35sIGy5j2LQOok7a2Yc7U=" false)
    (market "qufiwefefwoyn" "kanagawa" "1.5.1" "sha256-AGGioXcK/fjPaFaWk2jqLxovUNR59gwpotcSpGNbj1c=" false)
    arcticicestudio.nord-visual-studio-code
    zhuangtongfa.material-theme
    mvllow.rose-pine
    github.github-vscode-theme
    teabyii.ayu
    pkief.material-icon-theme
    catppuccin.catppuccin-vsc-icons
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

  # The desktop client with the one extension (themes and the rest come from the
  # server) it needs to reach a pod.
  desktopRemote = pkgs.vscode-with-extensions.override {
    vscode = desktop;
    vscodeExtensions = [ pkgs.vscode-extensions.ms-vscode-remote.remote-ssh ];
  };
}
