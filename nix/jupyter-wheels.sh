#!/usr/bin/env bash
# Outside, online: re-lock nix/jupyter-wheels.json. uv resolves (pip judges
# markers such as python_version by its own Python); pip picks the wheels.
# ipykernel 6: under 7, a Python 3.10 kernel sometimes never answers VS Code.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
t="$(mktemp -d)"
tools() { nix shell --inputs-from .. nixpkgs#uv nixpkgs#python3Packages.pip -c "$@"; }
for v in 3.10 3.11 3.12 3.13; do
    printf 'ipykernel<7\nipywidgets\n' | tools uv pip compile -q --no-header --no-annotate --python-version "$v" \
        --python-platform x86_64-manylinux_2_28 --only-binary :all: - -o "$t/$v.txt"
    sed 's/ *;.*//' "$t/$v.txt" > "$t/$v.pins"
    tools pip install -q --dry-run --no-deps --ignore-installed --report "$t/$v.json" --python-version "$v" \
        --implementation cp --only-binary=:all: --target "$t/none" --ignore-requires-python \
        --platform manylinux_2_28_x86_64 --platform manylinux_2_17_x86_64 --platform manylinux2014_x86_64 \
        --platform manylinux1_x86_64 -r "$t/$v.pins"
    jq --arg v "$v" '{($v): [.install[] | {url: .download_info.url, sha256: .download_info.archive_info.hashes.sha256}]}' "$t/$v.json"
done | jq -s add > jupyter-wheels.json
