#!/usr/bin/env bash
# Inside the pod: fill ~/play with something to try every tool on. Rerunning
# only adds what is missing.
set -euo pipefail
P="$HOME/play"
mkdir -p "$P" && cd "$P"
cp -f /play/TOUR.md TOUR.md
if [ ! -d shop ]; then
    mkdir -p shop/tests && cd shop && git init -q . && git config user.email play@local && git config user.name play
    cat > cart.py <<'P'
import os
from dataclasses import dataclass, field


@dataclass
class Item:
    name: str
    price: float
    qty: int = 1


@dataclass
class Cart:
    items: list[Item] = field(default_factory=list)

    def add(self, item: Item) -> None:
        self.items.append(item)

    def total(self) -> float:
        return sum(i.price * i.qty for i in self.items)


if __name__ == "__main__":
    cart = Cart()
    cart.add(Item("tea", 3.5, 2))
    cart.add(Item("mug", 12.0))
    print(os.getpid(), cart.total())
P
    printf '[project]\nname = "shop"\nversion = "0.1.0"\nrequires-python = ">=3.12"\n\n[tool.ruff]\nline-length = 100\n' > pyproject.toml
    printf '{ pkgs ? import <nixpkgs> { } }:\npkgs.mkShell { packages = [ pkgs.jq ]; }\n' > shell.nix
    printf 'name: ci\non: [push]\njobs:\n  test:\n    runs-on: x\n' > ci.yaml
    printf 'def total [items: table<price: float, qty: int>] {\n    $items | each { |i| $i.price * $i.qty } | math sum\n}\n[[price qty]; [3.5 2] [12.0 1]] | total $in\n' > total.nu
    printf '#!/usr/bin/env bash\nset -eu\nfor f in *.py; do wc -l "$f"; done\n' > count.sh
    printf '# Shop\n\n| item | price |\n|---|---|\n| tea | 3.5 |\n\n- [ ] try `<leader>um`\n\n```python\nprint("hi")\n```\n' > README.md
    git add -A && git commit -qm "Cart"
    git checkout -qb discount
    sed -i 's/return sum(i.price \* i.qty for i in self.items)/subtotal = sum(i.price * i.qty for i in self.items)\n        return subtotal * 0.9 if subtotal > 100 else subtotal/' cart.py
    git commit -qam "Discount over 100" && git checkout -q -
    sed -i 's/qty: int = 1/qty: int = 1\n    note: str = ""/' cart.py
    sed -i 's/cart.add(Item("mug", 12.0))/cart.add(Item("mug", "12.0"))/' cart.py
    cd ..
fi
[ -e shop.db ] || sqlite3 shop.db "create table items(id integer primary key, name text, price real, at text);
with recursive n(i) as (select 1 union all select i+1 from n where i<20000)
insert into items select i, 'item '||i, (i*37%1000)/10.0, date('2026-01-01','+'||(i%300)||' days') from n;
create view cheap as select * from items where price < 5;"
mkdir -p media data
cd media
ff() { ffmpeg -v error -y "$@"; }
[ -e picture.png ] || ff -f lavfi -i testsrc2=s=1280x720 -frames:v 1 picture.png
[ -e photo.jpg ] || ff -f lavfi -i mandelbrot=s=1280x720 -frames:v 1 photo.jpg
[ -e clip.mp4 ] || ff -f lavfi -i testsrc2=s=640x360:d=6 -f lavfi -i sine=440:d=6 -c:v libx264 -pix_fmt yuv420p -c:a aac clip.mp4
[ -e anim.gif ] || ff -f lavfi -i testsrc=s=320x240:d=2 anim.gif
[ -e tone.mp3 ] || ff -f lavfi -i sine=330:d=3 tone.mp3
[ -e logo.svg ] || echo '<svg xmlns="http://www.w3.org/2000/svg" width="300" height="200"><rect width="300" height="200" fill="#1a1b26"/><circle cx="150" cy="100" r="70" fill="#7aa2f7"/></svg>' > logo.svg
[ -e photo.webp ] || magick photo.jpg photo.webp
[ -e page.pdf ] || magick -size 600x800 gradient:'#7aa2f7-#1a1b26' page.pdf
cd ../data
[ -e events.json ] || for i in $(seq 500); do echo "{\"id\":$i,\"user\":\"u$((i % 17))\",\"ms\":$((i * 7919 % 400))}"; done > events.json
[ -e sales.csv ] || { echo 'day,region,amount'; for i in $(seq 1000); do echo "2026-$((i % 12 + 1))-$((i % 28 + 1)),r$((i % 5)),$((i * 7907 % 1000))"; done; } > sales.csv
[ -e archive.tar.zst ] || tar --zstd -cf archive.tar.zst events.json sales.csv
cd ..
if [ -S /pg/.s.PGSQL.5432 ]; then
    sqlit connections list 2>/dev/null | grep -q postgres-play \
        || printf 'play\n' | sqlit connections add postgresql --name postgres-play --server /pg --database play --username play --password-stdin >/dev/null 2>&1 || true
fi
sqlit connections list 2>/dev/null | grep -q sqlite-play || sqlit connections add sqlite --name sqlite-play --file-path "$P/shop.db" >/dev/null 2>&1 || true
