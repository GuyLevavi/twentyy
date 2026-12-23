# Packages nixpkgs does not have in the shape we need.
{
  lib,
  pkgs,
  python3,
  sqlit-tui,
}:
let
  # CPython from python-build-standalone: links the host's glibc, so wheels
  # behave. Versioned names only. 3.10 is the last build upstream will cut.
  pbsPython = pkgs.callPackage ./pbs-python.nix { };

  # nixpkgs patchelfs bun, and `bun build --compile` recycles the moved
  # PT_GNU_STACK slot so the highest-vaddr PT_LOAD lands first; Linux <= 6.6
  # (WSL2, RHEL nodes) never maps the BSS and it dies before main().
  pbs311 = pbsPython {
    version = "3.11.18";
    release = "20261026";
    hash = "sha256-F8SXijbEltxTwIiZ742tGtJzT2Ml8I1gM6HmZBngryY=";
  };

  fixPhdrOrder = pkgs.runCommand "fix-phdr-order" { nativeBuildInputs = [ python3 ]; } ''
    install -Dm755 ${./scripts/fix-phdr-order.py} $out/bin/fix-phdr-order
    patchShebangs $out/bin/fix-phdr-order
  '';
in
{
  pbs310 = pbsPython {
    version = "3.10.22";
    release = "20261009";
    hash = "sha256-yqZrMI4Q81uBFAVN99knkD+XH2Mc+jI3uExA1dXzVUk=";
  };
  inherit pbs311;

  # Last on PATH (inside/env says where): a base image's own 3.12 owns torch.
  pythons = pkgs.symlinkJoin {
    name = "fallback-pythons";
    paths = [
      (pbsPython {
        version = "3.12.16";
        release = "20261026";
        hash = "sha256-zk9tCmz9s77W5Ewvmv/YWUPHakLiWtOiWQAvMdb7iiA=";
      })
      (pbsPython {
        version = "3.13.18";
        release = "20261026";
        hash = "sha256-3xX+YNP/Vb+dzyWCS1VydWu4gW/5OGWic9MwHXBmqLc=";
      })
    ];
    postBuild = "rm -r $out/lib";
  };

  # ipykernel for every Python we ship, with no pip at all: a kernel launcher
  # appends the matching directory to sys.path, so a venv's or base image's own
  # ipykernel, torch and the rest still win. Re-lock: nix/jupyter-wheels.sh
  jupyter =
    let
      lock = lib.importJSON ./jupyter-wheels.json;
      fetch =
        w:
        pkgs.fetchurl {
          inherit (w) url sha256;
          name = baseNameOf w.url;
        };
      spec = exe: title: builtins.toJSON {
        # env: jupyter_client swaps a bare "python3" for the Python it runs on.
        argv = [ "/usr/bin/env" exe "/opt/twentyy/current/share/jupyter/launch.py" "-f" "{connection_file}" ];
        display_name = title;
        language = "python";
        metadata.debugger = true;
      };
      kernel = name: exe: title: ''
        mkdir -p $out/kernels/${name}
        cat > $out/kernels/${name}/kernel.json <<'K'
        ${spec exe title}
        K
      '';
    in
    pkgs.runCommand "twentyy-jupyter" { nativeBuildInputs = [ pkgs.unzip ]; } (
      lib.concatStrings (
        lib.mapAttrsToList (v: wheels: ''
          mkdir -p $out/site/${v}
          for w in ${toString (map fetch wheels)}; do unzip -qo $w -d $out/site/${v}; done
          for d in $out/site/${v}/*.data/data/share/jupyter; do [ ! -d $d ] || cp -rn $d/. $out/; done
        '') lock
        ++ map (v: kernel "python${v}" "python${v}" "Python ${v} (twentyy)") (builtins.attrNames lock)
      )
      + kernel "python3" "python3" "Python 3 (this image)"
      + ''
        cp ${./jupyter-launch.py} $out/launch.py
      ''
    );

  # codegraph: the agent's code graph, one MCP tool. Its npm bundle minus the
  # bundled node (>= 25 crashes it, so 24 by name); no telemetry, no update check.
  codegraph =
    let
      version = "1.6.7";
    in
    pkgs.stdenv.mkDerivation {
      pname = "codegraph";
      inherit version;
      src = pkgs.fetchurl {
        url = "https://registry.npmjs.org/@colbymchenry/codegraph-linux-x64/-/codegraph-linux-x64-${version}.tgz";
        hash = "sha512-9ar7iSDcTwvPCXzB2UYRfsZ+i+sLSsQ5P03PzXsxZKAekHSfGcHTI+j9fVKdQkKzOh6y7ZUxRnCQtADcLoHn5A==";
      };
      nativeBuildInputs = [ pkgs.autoPatchelfHook ];
      buildInputs = [ pkgs.stdenv.cc.cc.lib ];
      installPhase = ''
        mkdir -p $out/bin $out/lib
        cp -r lib $out/lib/codegraph
        cat > $out/bin/codegraph <<EOF
        #!${pkgs.runtimeShell}
        export CODEGRAPH_TELEMETRY=0 CODEGRAPH_NO_UPDATE_CHECK=1 DO_NOT_TRACK=1
        export CODEGRAPH_HOST_PPID="\''${CODEGRAPH_HOST_PPID:-\$PPID}"
        [ -z "\''${TWENTYY_CPUS:-}" ] || export CODEGRAPH_PARSE_WORKERS="\''${CODEGRAPH_PARSE_WORKERS:-\$TWENTYY_CPUS}"
        exec ${pkgs.nodejs_24}/bin/node --liftoff-only --disable-warning=ExperimentalWarning \\
          --max-semi-space-size=16 $out/lib/codegraph/dist/bin/codegraph.js "\$@"
        EOF
        chmod +x $out/bin/codegraph
      '';
    };

  # rtk's opencode plugin, as `rtk init` writes it for this rtk.
  rtkPlugin = pkgs.runCommand "rtk-opencode-plugin" { } ''
    export HOME=$TMPDIR
    ${pkgs.rtk}/bin/rtk init -g --opencode >/dev/null
    install -Dm644 $HOME/.config/opencode/plugins/rtk.ts $out/rtk.ts
  '';

  # The same two for pi, and for opencode 2, whose plugin folder is its own.
  piExtensions = pkgs.runCommand "pi-extensions" { } ''
    export HOME=$TMPDIR
    ${pkgs.rtk}/bin/rtk init -g --agent pi >/dev/null
    install -Dm644 $HOME/.pi/agent/extensions/rtk.ts $out/rtk.ts
  '';

  # pi and Pi Roam, from one npm lock. Re-lock: `npm install --package-lock-only
  # --ignore-scripts` in nix/pi. Roam refuses a Node older than 26.15.1, which
  # nixpkgs does not have yet.
  pi =
    let
      node26 = pkgs.stdenv.mkDerivation (finalAttrs: {
        pname = "nodejs-bin";
        version = "26.15.1";
        src = pkgs.fetchurl {
          url = "https://nodejs.org/dist/v${finalAttrs.version}/node-v${finalAttrs.version}-linux-x64.tar.xz";
          hash = "sha256-OC5/iklsJC/PogY9I9eQTLWwYppssFniZUjwR1EeQa4=";
        };
        nativeBuildInputs = [ pkgs.autoPatchelfHook ];
        buildInputs = [ pkgs.stdenv.cc.cc.lib ];
        dontStrip = true;
        installPhase = "install -Dm755 bin/node $out/bin/node";
      });
      modules = pkgs.importNpmLock.buildNodeModules {
        npmRoot = ./pi;
        inherit (pkgs) nodejs;
        derivationArgs.npmFlags = [ "--ignore-scripts" ];
      };
    in
    pkgs.runCommand "pi-${(lib.importJSON ./pi/package.json).dependencies."@earendil-works/pi-roam"}"
      { nativeBuildInputs = [ pkgs.makeBinaryWrapper ]; }
      ''
        mkdir -p $out/lib
        cp -r ${modules}/node_modules $out/lib/node_modules
        chmod -R u+w $out/lib
        cd $out/lib/node_modules
        find . -name '*.map' -delete
        find @earendil-works/pi-env/bin -mindepth 1 -maxdepth 1 ! -name pi-env-linux-x64 -exec rm -r {} +
        # Roam refuses its config when a folder above it is group-writable, as a PVC's root
        # is and we cannot chmod. The config's own files and folders stay checked.
        substituteInPlace @earendil-works/pi-roam/dist/main.js --replace-fail \
          'if(rules.kind==="unchecked")return;' 'if(rules.kind==="unchecked"||role==="traversed")return;'
        # Binary wrappers: a bash one would take the preload back (restore-preload.sh).
        makeWrapper ${pkgs.nodejs}/bin/node $out/bin/pi \
          --add-flags $out/lib/node_modules/@earendil-works/pi-coding-agent/dist/bundle/cli.js
        makeWrapper ${node26}/bin/node $out/bin/pi-roam \
          --add-flags $out/lib/node_modules/@earendil-works/pi-roam/dist/pi-roam.js
      '';

  # opencode 2 under its own name; --check is fixPhdrOrder's reason, above.
  opencode2 = pkgs.runCommand "opencode2-${pkgs.opencode2.version}" { nativeBuildInputs = [ fixPhdrOrder ]; } ''
    fix-phdr-order --check ${pkgs.opencode2}/bin/.opencode-wrapped
    mkdir -p $out/bin
    ln -s ${pkgs.opencode2}/bin/opencode $out/bin/opencode2
  '';

  # opencode npm-installs this next to its config when it starts; offline that
  # blocks the UI for a minute. Locked to opencode's own version.
  opencodePlugin =
    let
      lock = lib.importJSON ./opencode-plugin/package-lock.json;
    in
    assert lib.assertMsg (
      lock.packages."".dependencies."@opencode-ai/plugin" == pkgs.opencode.version
    ) "re-lock nix/opencode-plugin for opencode ${pkgs.opencode.version}";
    pkgs.importNpmLock.buildNodeModules {
      npmRoot = ./opencode-plugin;
      inherit (pkgs) nodejs;
      derivationArgs.npmFlags = [ "--ignore-scripts" ];
    };

  # psycopg2 (postgres) and sqlite3 are in its environment, so it never
  # reaches for pip. The drivers we drop are the heavy ones; pyarrow is stock
  # (cached), cloud SDKs and all, so nothing here compiles.
  # PYTHONPATH is dropped: a base image's would shadow its libraries.
  sqlit = sqlit-tui.overridePythonAttrs (old: {
    doCheck = false; # nixpkgs ran it
    dontCheckRuntimeDeps = true;
    dependencies = builtins.filter (
      d:
      !(builtins.elem (d.pname or "") [
        "docker"
        "duckdb"
        "mysql-connector-python"
        "oracledb"
        "pyodbc"
      ])
    ) old.dependencies;
    makeWrapperArgs = (old.makeWrapperArgs or [ ]) ++ [
      "--unset"
      "PYTHONPATH"
      "--unset"
      "PYTHONHOME"
      "--add-flags"
      "--theme tokyo-night"
      "--set-default"
      "PYTHON_KEYRING_BACKEND"
      "keyring_none.Keyring"
    ];
    postInstall = (old.postInstall or "") + ''
      install -m644 ${./keyring_none.py} $out/${python3.sitePackages}/keyring_none.py
    '';
  });

  # The cached build, copied and fixed: no rebuild.
  opencode = pkgs.runCommand "opencode-${pkgs.opencode.version}" {
    nativeBuildInputs = [ fixPhdrOrder ];
    inherit (pkgs.opencode) meta version;
  } ''
    mkdir -p $out/bin
    ln -s ${pkgs.opencode}/share $out/share
    install -m755 ${pkgs.opencode}/bin/.opencode-wrapped $out/bin/.opencode-wrapped
    fix-phdr-order $out/bin/.opencode-wrapped
    sed 's|${pkgs.opencode}/bin/|'$out'/bin/|g' ${pkgs.opencode}/bin/opencode > $out/bin/opencode
    chmod 755 $out/bin/opencode
  '';

  openCodeReview = pkgs.callPackage ./open-code-review.nix { };

  # Upstream's static release binary. Its status plugin comes from the workmux
  # flake input (release.nix): bump both to the same release.
  workmux = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "workmux";
    version = "0.1.287";
    src = pkgs.fetchurl {
      url = "https://github.com/raine/workmux/releases/download/v${finalAttrs.version}/workmux-linux-amd64.tar.gz";
      hash = "sha256-dZBd9cvyIhPWFVD8GALex/g2xcBP6i21p+LVqIUeS6I=";
    };
    sourceRoot = ".";
    nativeBuildInputs = [ pkgs.installShellFiles ];
    dontStrip = true;
    installPhase = ''
      install -Dm755 workmux $out/bin/workmux
      export HOME=$TMPDIR
      installShellCompletion --cmd workmux \
        --bash <($out/bin/workmux completions bash) \
        --fish <($out/bin/workmux completions fish)
    '';
    meta.mainProgram = "workmux";
  });

  # pip source builds need a backend; with no index there is nowhere to get one.
  wheelhouse = pkgs.linkFarm "wheelhouse" (
    # `uv pip install ipykernel` in a venv, offline, for the same Pythons.
    lib.mapAttrsToList
      (name: w: {
        inherit name;
        path = pkgs.fetchurl {
          inherit name;
          inherit (w) url sha256;
        };
      })
      (
        removeAttrs (lib.listToAttrs (
          map (w: lib.nameValuePair (baseNameOf w.url) w) (
            lib.concatLists (lib.attrValues (lib.importJSON ./jupyter-wheels.json))
          )
        )) [ "packaging-26.4-py3-none-any.whl" ]
      )
    ++
    map
      (w: {
        inherit (w) name;
        path = pkgs.fetchurl w;
      })
      [
        {
          name = "setuptools-84.2.1-py3-none-any.whl";
          url = "https://files.pythonhosted.org/packages/ef/55/6dc6d6bb953bdfc52519a0059592c52b6e3b8ad51cf8256dffceb55b0610/setuptools-84.2.1-py3-none-any.whl";
          sha256 = "ca140b45d5325a9478f880e351484f62fef15f336462e449ca0c03c873d589c2";
        }
        {
          name = "packaging-26.4-py3-none-any.whl"; # wheel needs it
          url = "https://files.pythonhosted.org/packages/ba/7b/5504f91c9c2733f693d7759e50ede5d27119d4da7e5836c46d3b5ff81d56/packaging-26.4-py3-none-any.whl";
          sha256 = "81383611a09c1bc0b08b76e0fd5829d7c6824c65b27a6aee339da133f4233ea2";
        }
        {
          name = "wheel-0.48.0-py3-none-any.whl";
          url = "https://files.pythonhosted.org/packages/2e/29/69cfbb602cd91690c55d38ba9fe53e6a7e76a6fa647bf38f19c138d25449/wheel-0.48.0-py3-none-any.whl";
          sha256 = "3217dcc807155e45db462d7ef2431f5ddda0d7273b700d05a67b271ceb1287ab";
        }
      ]
  );

  # tealdeer's pages, so `tldr` works with no network. The tag's source
  # archive: upstream re-uploads the release zip under the same tag.
  tldrCache =
    let
      pages = pkgs.fetchzip {
        url = "https://github.com/tldr-pages/tldr/archive/refs/tags/v2.3.tar.gz";
        hash = "sha256-uMQ9Bul2g86AEcFYmFD9sOnUJaz08fguy9HENnKLwik=";
      };
    in
    pkgs.runCommand "tldr-cache" { } ''
      mkdir -p $out/tldr-pages/pages.en
      cp -r ${pages}/pages/common ${pages}/pages/linux $out/tldr-pages/pages.en/
    '';

  # bat's cache, with Tokyo Night in it; delta reads the same one.
  tokyonight = "${pkgs.vimPlugins.tokyonight-nvim}/extras/sublime/tokyonight_night.tmTheme";
  batCache = pkgs.runCommand "bat-cache" { nativeBuildInputs = [ pkgs.bat ]; } ''
    mkdir -p conf/themes $out
    cp ${pkgs.vimPlugins.tokyonight-nvim}/extras/sublime/tokyonight_night.tmTheme conf/themes/
    BAT_CONFIG_DIR=$PWD/conf BAT_CACHE_PATH=$out bat cache --build --source conf --target $out
  '';

  # psql and friends, without the server.
  postgresClient = pkgs.runCommand "postgresql-client" { } ''
    mkdir -p $out/bin
    for b in psql pg_dump pg_dumpall pg_restore createdb dropdb pg_isready; do
      cp ${pkgs.postgresql}/bin/$b $out/bin/
    done
  '';

  # Full glibcLocales is 222 MB; these two are 3 MB.
  locales = pkgs.glibcLocales.override {
    allLocales = false;
    locales = [
      "en_US.UTF-8/UTF-8"
      "C.UTF-8/UTF-8"
    ];
  };
}
