#!/usr/bin/env bash
# Runs INSIDE the pod: previews with no display. A fake terminal (gates/pty.py)
# that answers like WezTerm must get real images; one that answers nothing must
# still get chafa's drawing. Both in plain ptys and inside tmux.
set -uo pipefail
fails=0
mkdir -p ~/m && cd ~/m || exit 1
ff() { ffmpeg -v error -y "$@"; }
ff -f lavfi -i testsrc2=s=640x360 -frames:v 1 a.png
ff -f lavfi -i testsrc2=s=640x360 -frames:v 1 b.jpg
ff -f lavfi -i testsrc2=s=320x180:d=4 -c:v libx264 -pix_fmt yuv420p c.mp4
ff -f lavfi -i testsrc=s=160x120:d=1 d.gif
echo '<svg xmlns="http://www.w3.org/2000/svg" width="300" height="200"><defs><linearGradient id="g"><stop offset="0" stop-color="#7aa2f7"/><stop offset="1" stop-color="#ff9e64"/></linearGradient></defs><rect width="300" height="200" fill="url(#g)"/></svg>' > e.svg
magick b.jpg f.webp
# A picture, not a gradient: a row of one colour is one escape inside tmux.
magick b.jpg g.pdf
echo text > t.txt
if python3.12 -I /gates/pty.py dumb-tmux "$PWD/t.txt" >/dev/null 2>&1; then echo "FAIL the check cannot tell text from an image"; fails=1; fi
for f in a.png b.jpg c.mp4 d.gif e.svg f.webp g.pdf; do
    for mode in wezterm dumb wezterm-tmux dumb-tmux; do
        if o="$(timeout 60 python3.12 -I /gates/pty.py "$mode" "$PWD/$f" 2>&1)"; then printf 'ok   %s in %s  (%s)\n' "$f" "$mode" "$o"
        else printf 'FAIL %s in %s\n' "$f" "$mode"; printf '%s\n' "$o" | tail -8 | sed 's/^/       /'; fails=$((fails + 1)); fi
    done
done
echo
if [ $fails = 0 ]; then echo "yazi: all passed"; else echo "yazi: $fails failed"; exit 1; fi
