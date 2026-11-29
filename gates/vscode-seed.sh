#!/usr/bin/env bash
# Inside the pod: the files the probe opens, each with one mistake.
set -e
mkdir -p ~/w/sub && cd ~/w
[ -d .git ] || git init -q .
printf 'import os\nimport json\ndef greet(name: str) -> str:\n    return "hi " + name\n\nx: int = greet("a")\ny = os.getcwd()\n' > bad.py
printf '{ x = 1; y = ; }\n' > bad.nix
printf 'a = \n' > bad.toml
printf '#!/bin/bash\necho $1\n' > bad.sh
printf 'let x: int = "a"\n$undefined_thing\n' > bad.nu
printf 'print(undefined_thing)\n' > bad.lua
printf 'a: [1,\nb: 2\n' > bad.yaml
printf '{"a": 1,,}\n' > bad.json
echo x > sub/found.txt
