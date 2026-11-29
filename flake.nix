{
  description = "twentyy: one complete offline toolchain tar for RunAI pods and WSL";

  # The only input. `nix flake update` runs on the connected machine only.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      version = builtins.replaceStrings [ "\n" ] [ "" ] (builtins.readFile ./VERSION);
      nvim = pkgs.callPackage ./nix/nvim.nix { };
      packages = import ./nix/packages.nix { inherit pkgs; };
      local = pkgs.callPackage ./nix/local.nix { };
    in
    {
      packages.${system} = {
        inherit nvim;
        inherit (local) sqlit opencode;
        # opt/twentyy/releases/<ver> as a store path.
        release = pkgs.callPackage ./nix/release.nix { inherit packages nvim version; };
        tarball = pkgs.callPackage ./nix/tarball.nix {
          inherit version;
          inherit (self.packages.${system}) release;
        };
        default = self.packages.${system}.tarball;
      };

      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          shellcheck
          nixfmt
          gcc
        ];
      };
    };
}
