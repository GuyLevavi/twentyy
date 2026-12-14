#!/usr/bin/env bash
# Run OUTSIDE (release.sh does). What the WSL distro needs natively, where Nix
# cannot help: the container runtime and its setuid helpers, Ubuntu's Python
# made whole, resolved against
# the kit's own Ubuntu image, as a local apt repository in OUT/debs.tar.
#   ./debs.sh OUT
set -euo pipefail
out="$(realpath "${1:?usage: debs.sh OUT}")"
cd "$(dirname "${BASH_SOURCE[0]}")"
# python-is-python3, -venv, -pip: plain `python`, `python -m venv` and pip, as twentyx had.
list="podman uidmap passt fuse-overlayfs catatonit dbus-user-session python-is-python3 python3-venv python3-pip"
mkdir -p dist
k="$(cat inside/windows/KIT)" img="localhost/twentyy-ubuntu-kit:$k"
work="$(mktemp -d "$PWD/dist/.debs.XXXX")"
trap 'rm -rf "$work"' EXIT
# The Ubuntu image of the kit that shipped, not a rebuild: the kit's WezTerm is
# a moving nightly, so rebuilding it fails once that asset moves.
if ! podman image exists "$img"; then
    kt="dist/windows-$k/windows-$k.tar"
    [ -f "$kt" ] || { echo "debs.sh: needs $kt (the shipped Windows kit)" >&2; exit 1; }
    tar -C "$work" -xf "$kt" --wildcards 'windows/ubuntu-*.wsl'
    # Every file owned by root: rootless podman with no subuid range cannot
    # chown to the image's other ids (shadow's 42). Same as gates/ci.sh does.
    nix shell nixpkgs#libarchive -c bsdtar -cf "$work/root.tar" --uid 0 --gid 0 \
        --uname root --gname root @"$(echo "$work"/windows/ubuntu-*.wsl)"
    podman import --signature-policy pod/policy.json "$work/root.tar" "$img"
    rm -f "$work/root.tar"
    rm -rf "$work/windows"
fi
# Resolve on the pristine image, so the bundle holds every upgrade those
# packages pull in; dpkg-dev only afterwards, or its own deps would go missing.
podman run --rm --signature-policy pod/policy.json -v "$work:/out" -e "LIST=$list" "$img" bash -euc '
    echo "APT::Sandbox::User \"root\";" > /etc/apt/apt.conf.d/99twentyy  # one uid here: no _apt
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq
    apt-get install -yq --download-only --no-install-recommends -o Dir::Cache::archives=/out $LIST
    rm -rf /out/partial /out/lock
    apt-get install -yq --no-install-recommends dpkg-dev >/dev/null
    cd /out && dpkg-scanpackages --multiversion . /dev/null > Packages
    ls *.deb | wc -l'
# Prove it: the same image, no network, only our repository.
podman run --rm --signature-policy pod/policy.json --network=none -v "$work:/var/cache/twentyy-debs:ro" "$img" bash -euc "
    echo 'APT::Sandbox::User \"root\";' > /etc/apt/apt.conf.d/99twentyy
    l=/etc/apt/sources.list.d/twentyy-debs.list
    echo 'deb [trusted=yes] file:/var/cache/twentyy-debs ./' > \$l
    o=(-o Dir::Etc::sourcelist=\$l -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0)
    apt-get \"\${o[@]}\" update -qq
    DEBIAN_FRONTEND=noninteractive apt-get \"\${o[@]}\" install -yq --no-install-recommends $list >/dev/null
    podman --version"
echo "$list" > "$work/LIST"
# The tar's ./ becomes the apt repository folder, which _apt must read.
chmod -R a+rX "$work"
tar -C "$work" --owner=0 --group=0 --sort=name -cf "$out/debs.tar" .
