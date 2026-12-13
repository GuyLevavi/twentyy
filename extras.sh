#!/usr/bin/env bash
# Run OUTSIDE. Static tools that ride beside a release, for when a new release
# is too much: dist/extras-N/ and dist/extras-N-b64/. Needs Go (or Nix).
# Inside: ./publish.sh on what reassemble.sh made, then `twentyy extras`.
#   ./extras.sh N
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
n="${1:?usage: extras.sh N}" out="dist/extras-$n"
[ ! -e "$out" ] || { echo "extras.sh: $out exists" >&2; exit 1; }
go=go; command -v go >/dev/null || go="nix shell nixpkgs#go -c go"
w="$(mktemp -d)"
trap 'chmod -R u+w "$w"; rm -rf "$w"' EXIT
mkdir -p "$w/root/bin"
build() { # MODULE@VERSION LDFLAGS
    GOPATH="$w/go" GOBIN="$w/root/bin" CGO_ENABLED=0 GOFLAGS=-trimpath GOTOOLCHAIN=auto \
        $go install -ldflags "-s -w $2" "$1"
    echo "$1" >> "$w/root/VERSIONS"
}
# MinIO publishes no mc binaries any more, only source.
mc=v0.0.0-20251106162529-77f82e18b540 mcv=2025-11-06T16:25:29Z
build "github.com/minio/mc@$mc" "-X github.com/minio/mc/cmd.Version=$mcv -X github.com/minio/mc/cmd.ReleaseTag=RELEASE.${mcv//:/-} -X github.com/minio/mc/cmd.CommitID=77f82e18b5401a65958f1619df6ebb994634bd88 -X github.com/minio/mc/cmd.ShortCommitID=77f82e18b540"
build github.com/peak/s5cmd/v2@v2.3.0 "-X github.com/peak/s5cmd/v2/version.Version=v2.3.0 -X github.com/peak/s5cmd/v2/version.GitCommit=991c9fbc"
for b in "$w"/root/bin/*; do file "$b" | grep -q 'statically linked' || { echo "extras.sh: $b is not static" >&2; exit 1; }; done
"$w/root/bin/mc" --version | head -n 1
"$w/root/bin/s5cmd" version
mkdir -p "$out"
tar -C "$w/root" --owner=0 --group=0 --sort=name --mtime=@1 --mode=a+rX -c . | gzip -9 -n > "$out/extras-$n.tar.gz"
printf 'Inside: ./publish.sh on this folder. Then, in WSL and once per pod home: twentyy extras\n' > "$out/README.txt"
(cd "$out" && sha256sum -- * > ../extras.tmp && mv ../extras.tmp SHA256SUMS)
./split.sh "$out" "$out-b64"
