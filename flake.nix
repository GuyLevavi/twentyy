{
  description = "twentyy: one complete offline toolchain tar for RunAI pods and WSL";

  # `nix flake update` runs on the connected machine only.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  # VS Code and its extensions stay put: Remote-WSL needs the Windows kit's
  # desktop client at the server's exact commit. Move only with a new kit.
  inputs.nixpkgs-vscode.url = "github:NixOS/nixpkgs/c043004d1c6985732bcc1cbc5a9c9aecbbb4e0f0";
  # opencode 1.19.3, the last 1.x in nixpkgs: 2.x runs no V1 plugin (preload.ts, workmux's).
  inputs.nixpkgs-opencode.url = "github:NixOS/nixpkgs/d3e9e9299457d5b16e539711de4cac70a145ef14";
  # Not in nixpkgs.
  inputs.workmux = {
    url = "git+https://github.com/raine/workmux?shallow=1";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  # opencode's agent skills, as twentyx had them.
  inputs.matt-skills = {
    url = "git+https://github.com/mattpocock/skills?shallow=1";
    flake = false;
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-vscode,
      nixpkgs-opencode,
      workmux,
      matt-skills,
    }:
    let
      system = "x86_64-linux";
      version = builtins.replaceStrings [ "\n" ] [ "" ] (builtins.readFile ./VERSION);
      pkgsVscode = import nixpkgs-vscode {
        inherit system;
        config.allowUnfree = true;
      };
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
        overlays = [
          (_: prev: {
            inherit (nixpkgs-opencode.legacyPackages.${system}) opencode;
            opencode2 = prev.opencode;
          })
        ];
      };
      vscode = pkgsVscode.callPackage ./nix/vscode.nix { };
      nvim = pkgs.callPackage ./nix/nvim.nix { };
      packages = import ./nix/packages.nix { inherit pkgs vscode; };
      local = pkgs.callPackage ./nix/local.nix { };
    in
    {
      packages.${system} = {
        inherit nvim;
        inherit (local) sqlit opencode opencode2 pi;
        # Static, so inner's CI runs it with no /nix/store.
        crane = pkgs.go-containerregistry.overrideAttrs (old: {
          env = (old.env or { }) // { CGO_ENABLED = "0"; };
          doCheck = false;
        });
        # What the host-side gates and the playground need.
        gate-tools = pkgs.buildEnv {
          name = "twentyy-gate-tools";
          paths = [
            (pkgs.python3.withPackages (p: [ p.playwright ]))
            pkgs.socat
            pkgs.xvfb-run
            pkgs.postgresql
            pkgs.gcc
          ];
        };
        vscode-desktop = vscode.desktopRemote;
        vscode-server = vscode.server;
        windows-kit = pkgsVscode.callPackage ./nix/windows.nix { inherit vscode; };
        ubuntu-rootfs = self.packages.${system}.windows-kit.rootfs;
        # opt/twentyy/releases/<ver> as a store path.
        release = pkgs.callPackage ./nix/release.nix {
          inherit packages nvim version vscode;
          workmuxSrc = workmux;
          skillsSrc = matt-skills;
        };
        tarball = pkgs.callPackage ./nix/tarball.nix {
          inherit version;
          inherit (self.packages.${system}) release;
        };
        default = self.packages.${system}.tarball;
      };

      # "publisher.name" of everything built in, for the vscode gate.
      vscode-extension-ids = nixpkgs.lib.concatMapStringsSep "\n" (
        e: e.vscodeExtUniqueId or e.extId
      ) vscode.extensions;

      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          shellcheck
          nixfmt
          gcc
        ];
      };
    };
}
