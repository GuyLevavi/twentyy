#!/usr/bin/env bash
# After a build: how long each derivation built here took, and what the stock
# (cache.nixos.org) sqlit would add to the release instead of ours.
set -uo pipefail
echo "== built here, slowest first (seconds, from Nix's per-build log file)"
for f in /nix/var/log/nix/drvs/*/*; do
    b=$(stat -c %W "$f") m=$(stat -c %Y "$f")
    [ "$b" -gt 0 ] || continue
    n=${f##*/}; n=${n#*-}; n=${n%.drv*}
    printf '%6d  %s\n' $((m - b)) "$n"
done | sort -rn | awk '{ t += $1; print } END { printf "%6d  TOTAL (summed; builds overlap)\n", t }' | head -80

echo "== stock sqlit vs ours: MiB the release closure would change by"
rel=$(nix path-info .#release 2>/dev/null) || { echo "no .#release built"; exit 0; }
stock=$(nix eval --raw --inputs-from . nixpkgs#sqlit-tui.outPath)
nix path-info -r --store https://cache.nixos.org --json "$stock" > /tmp/stock.json
nix path-info -r --json "$rel" > /tmp/rel.json
python3 - "$rel" <<'PY'
import json, sys
def load(f):
    d = json.load(open(f))
    return {p: v for p, v in (d.items() if isinstance(d, dict) else ((v["path"], v) for v in d))}
rel, stock, root = load("/tmp/rel.json"), load("/tmp/stock.json"), sys.argv[1]
ours = next(p for p in rel if "-sqlit-tui-" in p)
seen, todo = set(), [root]
while todo:  # the release without our sqlit
    p = todo.pop()
    if p in seen or p == ours: continue
    seen.add(p); todo += [r if r.startswith("/") else "/nix/store/" + r for r in rel[p]["references"]]
mib = lambda ps, d: sum(d[p]["narSize"] for p in ps) >> 20
print(f"release closure:            {mib(rel, rel)} MiB")
print(f"only there for our sqlit:   {mib(set(rel) - seen, rel)} MiB")
print(f"stock sqlit would add:      {mib(set(stock) - seen, stock)} MiB")
PY
