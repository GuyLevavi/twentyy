#!/usr/bin/env bash
# Run OUTSIDE. The Windows kit, once per installer pin: dist/windows-<n>/ and,
# as it crosses, dist/windows-<n>-b64/. Test it first: gates/windows.sh.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
n="$(sed -n 's/^  kitVersion = "\(.*\)";/\1/p' nix/windows.nix)" out="dist/windows-$n"
[ -n "$n" ] && [ ! -e "$out" ] || { echo "windows-kit.sh: $out exists: raise kitVersion in nix/windows.nix" >&2; exit 1; }
kit="$(nix build .#windows-kit --no-link --print-out-paths)"
mkdir -p "$out"
tar -C "$kit" --mode=u+w --owner=0 --group=0 --transform='s|^\./|windows/|' -chf "$out/windows-$n.tar" ./
cat > "$out/README.txt" <<R
On Windows: tar -xf windows-$n.tar   beside the release folder, named release
Then:       powershell -ExecutionPolicy Bypass -File windows\\SETUP.ps1 [-Ca ca.pem]
R
(cd "$out" && sha256sum -- * > ../kit.tmp && mv ../kit.tmp SHA256SUMS)
./split.sh "$out" "$out-b64"
