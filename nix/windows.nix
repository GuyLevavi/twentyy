# The Windows side of a WSL machine: what inside/windows/SETUP.ps1 installs from,
# in one folder. Nothing on Windows is downloaded by anyone.
#
# Re-pin: nix store prefetch-file --json --name <name> <url>. VS Code follows
# nix/vscode.nix. WezTerm publishes one moving asset, so its hash pins the date
# in its name, and once the store has lost it the fetch fails: pin the new one.
{
  lib,
  pkgs,
  runCommand,
  fetchurl,
  vscode,
}:
let
  # Raise inside/windows/KIT with any pin below.
  kitVersion = lib.fileContents ../inside/windows/KIT;
  # Also what debs.sh resolves the podman debs against.
  rootfs = fetchurl {
    name = "ubuntu-24.04.5-wsl-amd64.wsl";
    urls = [
      "https://releases.ubuntu.com/24.04/ubuntu-24.04.5-wsl-amd64.wsl"
      "https://old-releases.ubuntu.com/releases/24.04/ubuntu-24.04.5-wsl-amd64.wsl"
    ];
    hash = "sha256-u0FdgkgixLh4Elcpr0UaXRj7E9HPXL7Zpzk61krGA54=";
  };
  installers = [
    (fetchurl {
      name = "VSCodeUserSetup-x64-${vscode.version}.exe";
      url = "https://update.code.visualstudio.com/${vscode.version}/win32-x64-user/stable";
      hash = "sha256-p26Is4N5wobsMIMgYu7kL+o7Cl5E1ScI+XE7+1BZ0BI=";
    })
    (fetchurl {
      name = "wsl.2.9.12.0.x64.msi";
      url = "https://github.com/microsoft/WSL/releases/download/2.9.12/wsl.2.9.12.0.x64.msi";
      hash = "sha256-WAuLmQBi9kfyxqAvsw/GrBA1DuXhRKVrqwPUGdWfN9Y=";
    })
    (fetchurl {
      name = "WezTerm-nightly-20261201-setup.exe";
      url = "https://github.com/wez/wezterm/releases/download/nightly/WezTerm-nightly-setup.exe";
      hash = "sha256-N2w5ihnFmbxCLD8ZDYBn+NjHUNt1bnXxdnA0SjkVH9Q=";
    })
    # WezTerm needs it and does not bring it; a fresh Windows has none.
    (fetchurl {
      name = "VC_redist.x64.exe";
      url = "https://download.visualstudio.microsoft.com/download/pr/e9604e21-4b79-4096-a4b3-1b63d4b55b4d/CC0FF0EB1DC3F5188AE6300FAEF32BF5BEEBA4BDD6E8E445A9184072096B713B/VC_redist.x64.exe";
      hash = "sha256-zA/w6x3D9RiK5jAPrvMr9b7rpL3W6ORFqRhAcglrcTs=";
    })
    rootfs
  ];
  # The client's own: everything else is built into the servers.
  vsix = with pkgs.vscode-extensions; [
    ms-vscode-remote.remote-wsl
    ms-vscode-remote.remote-ssh
    enkia.tokyo-night
  ];
in
runCommand "twentyy-windows-kit-${kitVersion}" { passthru = { inherit rootfs; }; } ''
  mkdir -p $out/fonts $out/vsix
  ${lib.concatMapStrings (i: "cp ${i} $out/${i.name}\n") installers}
  ${lib.concatMapStrings (e: "cp ${e.src} $out/vsix/${e.vscodeExtUniqueId}-${e.version}.vsix\n") vsix}
  for f in NerdFont NerdFontMono; do
    for s in Regular Bold Italic BoldItalic; do
      cp "$(find ${pkgs.nerd-fonts.jetbrains-mono} -name "JetBrainsMono$f-$s.ttf")" $out/fonts/
    done
  done
  cp ${../inside/windows}/* $out/
  chmod -R u+w $out
''
