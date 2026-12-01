#!/usr/bin/env bash
# Inside the pod: the files the probe opens, each with one mistake.
set -e
mkdir -p ~/w/sub && cd ~/w
[ -d .git ] || git init -q .
printf 'import os\nimport json\ndef greet(name: str) -> str:\n    return "hi " + name\n\nx: int = greet("a")\ny = os.getcwd()\ndef loud(a, *b):\n    return a, b\n' > bad.py
printf 'a = \n' > bad.toml
printf '#!/bin/bash\necho $1\n' > bad.sh
printf 'let x: int = "a"\n$undefined_thing\n' > bad.nu
printf 'print(undefined_thing)\n' > bad.lua
printf 'a: [1,\nb: 2\n' > bad.yaml
printf '{"a": 1,,}\n' > bad.json
echo x > sub/found.txt
printf 'x = 1\ny = x + 1\nprint(y)\n' > dbg.py
for v in 3.10 3.11 3.12 3.13; do
    cat > nb$v.ipynb <<N
{"cells":[{"cell_type":"code","execution_count":null,"metadata":{},"outputs":[],"source":["import sys\n","from IPython.display import display\n","try:\n","    import ipywidgets; display(ipywidgets.IntSlider(value=7))\n","except ImportError: pass\n","try:\n","    import torch; print(sys.executable, torch.__version__)\n","except ImportError: pass\n","print('answer', 6*7, 'on', '%d.%d' % sys.version_info[:2])"]}],
 "metadata":{"kernelspec":{"display_name":"Python $v (twentyy)","language":"python","name":"python$v"},"language_info":{"name":"python"}},"nbformat":4,"nbformat_minor":5}
N
done
