"""A terminal of a given kind around `yazi FILE`; says what it was sent.

pty.py wezterm|dumb[-tmux] FILE
"""
import fcntl, os, pty, re, select, signal, struct, sys, termios, time

mode, path = sys.argv[1], sys.argv[2]
kind, tmux = mode.split("-")[0], mode.endswith("-tmux")
env = {k: v for k, v in os.environ.items() if not k.startswith(("TERM_PROGRAM", "WEZTERM", "KITTY", "TMUX", "XDG_SESSION"))}
env.update(TERM="xterm-256color", COLORTERM="truecolor")
cmd = ["yazi", path]
if tmux:
    cmd = ["tmux", "-L", f"p{os.getpid()}", "-f", env["HOME"] + "/.config/tmux/tmux.conf", "new-session", f"yazi '{path}'"]
pid, fd = pty.fork()
if pid == 0:
    os.execvpe(cmd[0], cmd, env)
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 45, 150, 1500, 900))
os.kill(pid, signal.SIGWINCH)
buf, seen, end, quit_at = b"", 0, time.time() + 14, None
while time.time() < end:
    if select.select([fd], [], [], 0.2)[0]:
        try:
            d = os.read(fd, 1 << 20)
        except OSError:
            break
        if not d:
            break
        buf += d
        # Answer what a terminal answers.
        for m in re.finditer(rb"\x1b\[c|\x1b\[0c|\x1b\[>0?q|\x1b\[>0?c|\x1b\[16t|\x1b\[14t|\x1b\[18t|\x1b\[6n|\x1b\[5n|\x1b_G[^\x1b]*\x1b\\", buf[seen:]):
            q = m.group()
            if q in (b"\x1b[c", b"\x1b[0c"):
                os.write(fd, b"\x1b[?65;4;6;18;22c" if kind == "wezterm" else b"\x1b[?6c")
            elif q.endswith(b"q") and kind == "wezterm":
                os.write(fd, b"\x1bP>|WezTerm 20240203-110809-5046fc22\x1b\\")
            elif q == b"\x1b[16t":
                os.write(fd, b"\x1b[6;20;10t")
            elif q == b"\x1b[14t":
                os.write(fd, b"\x1b[4;900;1500t")
            elif q == b"\x1b[6n":
                os.write(fd, b"\x1b[1;1R")
            elif q == b"\x1b[5n":
                os.write(fd, b"\x1b[0n")
            elif q.startswith(b"\x1b[>") and q.endswith(b"c"):
                os.write(fd, b"\x1b[>1;277;0c")
        seen = max(0, len(buf) - 64)
        if quit_at is None and (b"]1337;File=" in buf or len(re.findall(rb"\xe2\x96[\x80-\x9f]", buf)) > 100):
            quit_at = time.time() + 1
    if quit_at and time.time() > quit_at:
        break
os.write(fd, b"q")
time.sleep(0.5)
try:
    os.kill(pid, signal.SIGKILL)
except ProcessLookupError:
    pass
if tmux:
    os.system(f"tmux -L p{os.getpid()} kill-server 2>/dev/null")
iip = len(re.findall(rb"\]1337;File=", buf))
sixel = len(re.findall(rb"\x1bP[0-9;]*q", buf))
blocks = len(re.findall(rb"\xe2\x96[\x80-\x9f]", buf))
# Inside tmux chafa uses coloured ASCII instead of blocks.
cells = len(re.findall(rb"48[;:]2[;:]", buf))
what = f"iterm images {iip}, sixel {sixel}, blocks {blocks}, coloured cells {cells}, {len(buf)} bytes"
good = (iip or sixel) if kind == "wezterm" else (cells > 50 if tmux else blocks > 30)
print(what)
sys.exit(0 if good else 1)
