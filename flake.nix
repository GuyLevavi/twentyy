{
  description = "twentyy: one complete offline toolchain tar for RunAI pods and WSL";

  # `nix flake update` runs on the connected machine only.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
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
      workmux,
      matt-skills,
    }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      version = builtins.replaceStrings [ "\n" ] [ "" ] (builtins.readFile ./VERSION);
      nvim = pkgs.callPackage ./nix/nvim.nix { };
      packages = import ./nix/packages.nix { inherit pkgs; } ++ [ workmux.packages.${system}.default ];
      local = pkgs.callPackage ./nix/local.nix { };
      vscode = pkgs.callPackage ./nix/vscode.nix { };
    in
    {
      packages.${system} = {
        inherit nvim;
        inherit (local) sqlit opencode;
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
        windows-kit = pkgs.callPackage ./nix/windows.nix { inherit vscode; };
        # opt/twentyy/releases/<ver> as a store path.
        release = pkgs.callPackage ./nix/release.nix {
          inherit packages nvim version;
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
