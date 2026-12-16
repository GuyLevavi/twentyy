#!/usr/bin/env bash
# Outside, online: re-lock nix/graphify-wheels.json, as jupyter-wheels.sh does.
# The version and extras are the pin; local.nix runs them on python3.11.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
spec='graphifyy[mcp,openai,pdf,office]==0.9.130'
t="$(mktemp -d)"
tools() { nix shell --inputs-from .. nixpkgs#uv nixpkgs#python3Packages.pip -c "$@"; }
echo "$spec" | tools uv pip compile -q --no-header --no-annotate --python-version 3.11.18 \
    --python-platform x86_64-manylinux_2_28 --only-binary :all: - -o "$t/req.txt"
sed 's/ *;.*//' "$t/req.txt" > "$t/pins"
tools pip install -q --dry-run --no-deps --ignore-installed --report "$t/report.json" --python-version 3.11.18 \
    --implementation cp --only-binary=:all: --target "$t/none" --ignore-requires-python \
    --platform manylinux_2_28_x86_64 --platform manylinux_2_17_x86_64 --platform manylinux2014_x86_64 \
    --platform manylinux1_x86_64 -r "$t/pins"
jq '[.install[] | {url: .download_info.url, sha256: .download_info.archive_info.hashes.sha256}]' \
    "$t/report.json" > graphify-wheels.json
rm -rf "$t"
