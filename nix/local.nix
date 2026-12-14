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
  fixPhdrOrder = pkgs.runCommand "fix-phdr-order" { nativeBuildInputs = [ python3 ]; } ''
    install -Dm755 ${./scripts/fix-phdr-order.py} $out/bin/fix-phdr-order
    patchShebangs $out/bin/fix-phdr-order
  '';

  arrow = pkgs.arrow-cpp.override {
    enableFlight = false;
    enableS3 = false;
    enableGcs = false;
    enableAzure = false;
  };
  python = python3.override {
    self = python;
    packageOverrides = _: super: {
      pyarrow = (super.pyarrow.override { arrow-cpp = arrow; }).overridePythonAttrs (old: {
        pythonImportsCheck = builtins.filter (m: m != "pyarrow.flight") old.pythonImportsCheck;
        disabledTestPaths = (old.disabledTestPaths or [ ]) ++ [ "pyarrow/tests/test_flight_async.py" ];
      });
    };
  };
in
{
  pbs310 = pbsPython {
    version = "3.10.22";
    release = "20261009";
    hash = "sha256-yqZrMI4Q81uBFAVN99knkD+XH2Mc+jI3uExA1dXzVUk=";
  };
  pbs311 = pbsPython {
    version = "3.11.18";
    release = "20261026";
    hash = "sha256-F8SXijbEltxTwIiZ742tGtJzT2Ml8I1gM6HmZBngryY=";
  };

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

  # xonsh dies at startup when the uid has no passwd entry, as in a pod.
  xonsh = pkgs.xonsh.override {
    python3 = python3.override {
      packageOverrides = _: super: {
        xonsh = super.xonsh.overridePythonAttrs (old: {
          doCheck = false;
          postPatch = (old.postPatch or "") + ''
            substituteInPlace xonsh/prompt/base.py --replace-fail \
              'return pwd.getpwuid(os.getuid()).pw_name' \
              'return next((e.pw_name for e in pwd.getpwall() if e.pw_uid == os.getuid()), os.environ.get("SESSION_USER", "?"))'
          '';
        });
      };
    };
    extraPackages = ps: [ ps.xonsh-direnv or pkgs.xonsh.xontribs.xonsh-direnv ];
  };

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
  # reaches for pip. nixpkgs' build carries every other driver and an arrow
  # with three cloud SDKs (it needs pyarrow only as a table format).
  # PYTHONPATH is dropped: a base image's would shadow its libraries.
  sqlit = (sqlit-tui.override { python3Packages = python.pkgs; }).overridePythonAttrs (old: {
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
      "keyring_passage.Keyring"
    ];
    postInstall = (old.postInstall or "") + ''
      install -m644 ${./keyring_passage.py} $out/${python.sitePackages}/keyring_passage.py
      substituteInPlace $out/${python.sitePackages}/keyring_passage.py --replace-fail @age@ ${pkgs.age}/bin/age
    '';
  });

  opencode = pkgs.opencode.overrideAttrs (old: {
    nativeBuildInputs = old.nativeBuildInputs ++ [ fixPhdrOrder ];
    postFixup = (old.postFixup or "") + ''
      fix-phdr-order $out/bin/.opencode-wrapped
    '';
  });

  openCodeReview = pkgs.callPackage ./open-code-review.nix { };

  # MinIO's client; nixpkgs dropped it once upstream stopped cutting releases.
  mc = pkgs.buildGoModule {
    pname = "mc";
    version = "2025-11-06T16-25-29Z";
    src = pkgs.fetchFromGitHub {
      owner = "minio";
      repo = "mc";
      rev = "77f82e18b5401a65958f1619df6ebb994634bd88";
      hash = "sha256-wfnW8cF4S6FuC7zI3HNlXjQiMcIVzuLgIl6bABcp9FA=";
    };
    vendorHash = "sha256-dSnAJ0n/wrX/EVFc79J3297Q6RjKtQX4TV1HpGMlzBg=";
    subPackages = [ "." ];
    env.CGO_ENABLED = "0";
    ldflags = [
      "-s"
      "-w"
      "-X github.com/minio/mc/cmd.Version=2025-11-06T16:25:29Z"
      "-X github.com/minio/mc/cmd.ReleaseTag=RELEASE.2025-11-06T16-25-29Z"
      "-X github.com/minio/mc/cmd.CommitID=77f82e18b5401a65958f1619df6ebb994634bd88"
    ];
    doCheck = false;
    meta.mainProgram = "mc";
  };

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
