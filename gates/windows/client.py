"""client.py SOCKET TIMEOUT < script.ps1: run it in the VM, print what it prints."""

import base64
import socket
import sys
import time

s = socket.socket(socket.AF_UNIX)
s.connect(sys.argv[1])
end = time.time() + float(sys.argv[2])
buf = b""


def line():
    global buf
    while b"\n" not in buf:
        s.settimeout(max(0.1, end - time.time()))
        d = s.recv(65536)
        if not d:
            sys.exit("the VM is gone")
        buf += d
    out, buf = buf.split(b"\n", 1)
    return out.decode("utf-8", "replace").strip("\r")


try:
    s.sendall(b"\n@PING\n")
    while line() != "@READY":
        pass
    s.sendall(base64.b64encode(sys.stdin.buffer.read()) + b"\n")
    while True:
        out = line()
        if out.startswith("@DONE"):
            sys.exit(int((out.split() + ["0"])[1]))
        if out != "@READY":
            print(out, flush=True)
except TimeoutError:
    s.sendall(b"\n@KILL\n")
    sys.exit("timed out")
