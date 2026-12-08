#!/usr/bin/env bash
# Runs on the HOST, about an hour: SETUP.ps1 on an empty Windows 11 with no
# network, from nothing to VS Code connected to the distro.
#   gates/windows.sh RELEASE_DIR
#   gates/windows.sh --checks         what comes after SETUP.ps1, on the VM as it is
# (gates/windows/vm.sh install ISO, once, before)
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
dir="${1:?usage: gates/windows.sh RELEASE_DIR | --checks}"
vm=./gates/windows/vm.sh
W="${TWENTYY_WIN:-$HOME/Projects/twentyy-win}"
fails=0
ok() { echo "ok   $*"; }
bad() { echo "FAIL $*"; fails=$((fails + 1)); }
has() { # NAME REGEX TEXT
    if grep -qE -- "$2" <<< "$3"; then ok "$1"; else bad "$1"; sed 's/^/       /' <<< "$3" | tail -25; fi
}
inwin() { "$vm" ps "${1:-120}"; }
wsl() { printf '$ErrorActionPreference = "Continue"; $env:WSL_UTF8 = 1; wsl.exe -d twentyy --exec bash /mnt/c/twentyy/gate/%s 2>&1\n' "$1" | inwin "${2:-200}"; }
setup() { printf '& powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\\twentyy\\windows\\SETUP.ps1 -NoRestart -Ca C:\\twentyy\\gate\\ca.pem %s\n"exit $LASTEXITCODE"\n' "$2" | inwin "$1"; }

install() {
echo "── the media"
m="$(mktemp -d)"
trap 'chmod -R u+w "$m"; rm -r "${m:?}"' EXIT
mkdir -p "$m/windows" "$m/release" "$m/gate"
kit="$(nix build .#windows-kit --no-link --print-out-paths 2>/dev/null)" || exit 1
cp -r --reflink=auto "$kit/." "$m/windows/"
cp --reflink=auto "$dir"/* "$m/release/"
nix eval --raw .#vscode-extension-ids 2>/dev/null > gates/vscode-extensions || exit 1
tar -C gates -czf "$m/gate/probe.tgz" vscode-probe vscode-seed.sh vscode-extensions
cp gates/windows/*.sh gates/windows/fonts.html "$m/gate/"
openssl req -x509 -newkey rsa:2048 -nodes -keyout /dev/null -subj "/CN=twentyy gate CA" -days 365 \
    -addext keyUsage=keyCertSign -out "$m/gate/ca.pem" 2>/dev/null || exit 1
"$vm" media "$m" >/dev/null 2>&1 || exit 1
"$vm" reset || exit 1
"$vm" up || exit 1
inwin 600 <<< 'New-Item -ItemType Directory -Force C:\twentyy | Out-Null; robocopy D:\ C:\twentyy /E /NFL /NDL /NJH /NJS /NP | Out-Null; attrib -R C:\twentyy\* /S; "copied"'
has "no network adapter" '^none$' "$(inwin <<< 'if (@(Get-NetAdapter).Count) { "some" } else { "none" }')"

echo "── SETUP.ps1"
has "-WhatIf changes nothing" 'done, 0 changes' "$(setup 120 -WhatIf)"
has "asks for a restart after the features" 'exit 3010' "$(setup 600 '')"
inwin 30 <<< 'Restart-Computer -Force' >/dev/null
sleep 20
"$vm" wait 600 || bad "Windows came back"
out="$(setup 2400 '')"
has "installs everything" '^exit 0' "$out"
has "8 fonts" 'did  8 fonts' "$out"
has "the distro starts as the user" 'twentyy starts as tester' "$out"
has "nvim runs in a login shell" '^NVIM v' "$out"

# An evaluation that cannot activate turns itself off after an hour.
"$vm" down; "$vm" save set-up 2>/dev/null
"$vm" up || exit 1
}
if [ "$dir" = --checks ]; then "$vm" up || exit 1; else install; fi

echo "── SETUP.ps1 again"
has "nothing to do" 'done, 0 changes' "$(setup 1800 '')"
"$vm" down; "$vm" up || exit 1

echo "── Windows"
has "the CA is in the machine's store" '^1$' "$(inwin <<< '@(Get-ChildItem Cert:\LocalMachine\Root | Where-Object Subject -eq "CN=twentyy gate CA").Count')"
has "Windows knows the fonts" 'JetBrainsMono NFM?$' "$(inwin <<< 'Add-Type -AssemblyName PresentationCore; [Windows.Media.Fonts]::SystemFontFamilies | % { $_.Source } | Select-String JetBrains')"
out="$(inwin 120 <<< '$e = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"; & $e --headless --disable-gpu --user-data-dir=C:\twentyy\edge --dump-dom file:///C:/twentyy/gate/fonts.html 2>$null | Out-String')"
has "a browser has JetBrainsMono Nerd Font" 'Nerd Font: yes' "$out"
has "and its Mono" 'Nerd Font Mono: yes' "$out"
has "and the check can fail" 'No Such Font: no' "$out"
has "WezTerm takes our configuration" 'SHIFT.*Enter.*13;2u' "$(inwin 120 <<< '& "$env:ProgramFiles\WezTerm\wezterm.exe" ls-fonts 2>&1 | Out-String; & "$env:ProgramFiles\WezTerm\wezterm.exe" show-keys | Select-String "SHIFT.*Enter"')"

echo "── the distro"
out="$(wsl check.sh 600)"
has "doctor" 'all checks passed' "$out"
has "Windows programs run" 'interop-works' "$out"
has "bash -ic runs its command" '^ic-ok' "$out"
has "the CA is in the bundle" '^ca-ok' "$out"
has "systemd" '^running|^degraded' "$out"

echo "── VS Code, Remote-WSL"
wsl seed.sh >/dev/null
inwin 60 <<< 'Start-Process "$env:LOCALAPPDATA\Programs\Microsoft VS Code\Code.exe" -ArgumentList "--disable-workspace-trust","--remote","wsl+twentyy","/home/tester/w"' >/dev/null
for _ in $(seq 60); do
    [ -z "$(wsl probe.sh 60 | grep '^RESULT')" ] || break
    sleep 20
done
out="$(wsl probe.sh 60)"
echo "$out"
grep -q '^RESULT: ok' <<< "$out" || { fails=$((fails + 1)); "$vm" shot "$W/vscode.ppm"; }
"$vm" down || bad "shuts down"
echo
if [ $fails = 0 ]; then echo "windows: all passed"; else echo "windows: $fails failed"; exit 1; fi
