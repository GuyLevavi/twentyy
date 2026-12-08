#!/usr/bin/env bash
# Run OUTSIDE. The WSL distro's native packages (inside/debs.list), resolved
# against the kit's own Ubuntu image: dist/debs-<n>/ and dist/debs-<n>-b64/.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
n="$(cat inside/DEBS)" out="dist/debs-$n"
[ -n "$n" ] && [ ! -e "$out" ] || { echo "debs.sh: $out exists: raise inside/DEBS" >&2; exit 1; }
kit="$(nix build .#windows-kit --no-link --print-out-paths)"
wsl="$(ls "$kit"/ubuntu-*.wsl)"
img="localhost/twentyy-ubuntu-kit:$(cat inside/windows/KIT)"
podman image exists "$img" || podman import "$wsl" "$img"
mkdir -p "$out" && work="$(mktemp -d "$PWD/dist/.debs.XXXX")"
trap 'rm -rf "$work"' EXIT
# Resolve on the pristine image, so the bundle holds every upgrade those
# packages pull in; dpkg-dev only afterwards, or its own deps would go missing.
podman run --rm -v "$work:/out" -v "$PWD/inside/debs.list:/debs.list:ro" "$img" bash -euc '
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq
    apt-get install -yq --download-only --no-install-recommends -o Dir::Cache::archives=/out $(grep -v "^#" /debs.list)
    rm -rf /out/partial /out/lock
    apt-get install -yq --no-install-recommends dpkg-dev >/dev/null
    cd /out && dpkg-scanpackages --multiversion . /dev/null > Packages
    ls *.deb | wc -l'
# Prove it: the same image, no network, only our repository.
podman run --rm --network=none -v "$work:/var/cache/twentyy-debs/$n:ro" -v "$PWD/inside/debs.list:/debs.list:ro" "$img" bash -euc "
    l=/etc/apt/sources.list.d/twentyy-debs.list
    echo 'deb [trusted=yes] file:/var/cache/twentyy-debs/$n ./' > \$l
    o=(-o Dir::Etc::sourcelist=\$l -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0)
    apt-get \"\${o[@]}\" update -qq
    DEBIAN_FRONTEND=noninteractive apt-get \"\${o[@]}\" install -yq --no-install-recommends \$(grep -v '^#' /debs.list) >/dev/null
    podman --version"
tar -C "$work" --owner=0 --group=0 --sort=name -cf "$out/debs-$n.tar" .
cat > "$out/README.txt" <<R
Inside: ./publish.sh on this folder, as reassemble.sh made it.
Then in each WSL distro: twentyy debs (setup runs it too).
R
(cd "$out" && sha256sum -- * > ../debs.tmp && mv ../debs.tmp SHA256SUMS)
./split.sh "$out" "$out-b64"
