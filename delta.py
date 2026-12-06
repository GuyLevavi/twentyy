#!/usr/bin/env python3
"""A release tar as the bytes that changed since the last one.

    delta.py make  OLD.tar.gz NEW.tar.gz OUT.delta     outside
    delta.py apply OLD.tar.gz IN.delta   NEW.tar.gz    inside, from what was published

apply rebuilds NEW's tar byte for byte (its sha256 is checked) and gzips it again.
The gzip bytes differ from outside's, so apply prints the new sum for SHA256SUMS.
A member is copied when its header and data are identical in OLD: the tars are
made with --sort=name, fixed owner and mtime, so an unchanged store path is.
Python 3.8+, standard library only.
"""
import gzip, hashlib, json, shutil, struct, subprocess, sys, tarfile, tempfile

MAGIC = b"TWENTYY-DELTA 1\n"
BLOCK = 512


def members(f):
    """(name, start, end) of each member's bytes, headers (GNU long names too) included."""
    f.seek(0)
    with tarfile.open(fileobj=f, mode="r:") as t:
        for m in t:
            end = m.offset_data + -(-m.size // BLOCK) * BLOCK if m.isreg() else m.offset_data
            yield m.name, m.offset, end


def digest(f, a, b):
    f.seek(a)
    h, n = hashlib.sha256(), b - a
    while n:
        c = f.read(min(n, 1 << 20))
        h.update(c)
        n -= len(c)
    return h.digest()


def gunzip_to_temp(path):
    t = tempfile.TemporaryFile()
    with gzip.open(path, "rb") as g:
        shutil.copyfileobj(g, t, 1 << 20)
    t.flush()
    return t


def make(old, new, out):
    o, n = gunzip_to_temp(old), gunzip_to_temp(new)
    have = {name: (a, b) for name, a, b in members(o)}
    ops, pos, last = [], 0, -1  # ("C", old_start, length) | ("L", new_start, length)

    def lit(a, b):
        if b <= a:
            return
        if ops and ops[-1][0] == "L" and ops[-1][1] + ops[-1][2] == a:
            ops[-1] = ("L", ops[-1][1], ops[-1][2] + b - a)
        else:
            ops.append(("L", a, b - a))

    for name, a, b in members(n):
        lit(pos, a)
        got = have.get(name)
        if got and got[1] - got[0] == b - a and got[0] > last and digest(o, *got) == digest(n, a, b):
            if ops and ops[-1][0] == "C" and ops[-1][1] + ops[-1][2] == got[0]:
                ops[-1] = ("C", ops[-1][1], ops[-1][2] + b - a)
            else:
                ops.append(("C", got[0], b - a))
            last = got[0]
        else:
            lit(a, b)
        pos = b
    n.seek(0, 2)
    lit(pos, n.tell())
    head = {"new_sha256": digest(n, 0, n.tell()).hex(), "new_size": n.tell(), "old": sha256_file(old)}
    with gzip.open(out, "wb", compresslevel=9) as w:
        w.write(MAGIC + json.dumps(head).encode() + b"\n")
        for kind, a, length in ops:
            if kind == "C":
                w.write(b"C" + struct.pack("<QQ", a, length))
            else:
                w.write(b"L" + struct.pack("<Q", length))
                n.seek(a)
                left = length
                while left:
                    c = n.read(min(left, 1 << 20))
                    w.write(c)
                    left -= len(c)
        w.write(b"E")
    copied = sum(l for k, _, l in ops if k == "C")
    print(f"{len(ops)} pieces, {copied >> 20} MiB copied from the old tar, {(head['new_size'] - copied) >> 20} MiB carried")


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for c in iter(lambda: f.read(1 << 20), b""):
            h.update(c)
    return h.hexdigest()


def apply(old, delta, out):
    with gzip.open(delta, "rb") as d:
        if d.read(len(MAGIC)) != MAGIC:
            sys.exit("not a twentyy delta")
        head = json.loads(d.readline())
        if sha256_file(old) != head["old"]:
            sys.exit(f"{old} is not the release this delta was made against")
        h = hashlib.sha256()
        # gzip(1) is much faster than Python's; -n: no name or time in the header.
        z = subprocess.Popen(["gzip", "-6", "-n"], stdin=subprocess.PIPE, stdout=open(out + ".tmp", "wb"))
        with gzip.open(old, "rb") as o:
            at = 0

            def put(c):
                h.update(c)
                z.stdin.write(c)

            while True:
                kind = d.read(1)
                if kind == b"E":
                    break
                if kind == b"C":
                    a, length = struct.unpack("<QQ", d.read(16))
                    if a < at:
                        sys.exit("delta pieces out of order")
                    skip = a - at
                    while skip:
                        skip -= len(o.read(min(skip, 1 << 20)))
                    src, at = o, a + length
                elif kind == b"L":
                    (length,) = struct.unpack("<Q", d.read(8))
                    src = d
                else:
                    sys.exit("damaged delta")
                while length:
                    c = src.read(min(length, 1 << 20))
                    if not c:
                        sys.exit("damaged delta, or the old tar is short")
                    put(c)
                    length -= len(c)
        z.stdin.close()
        if z.wait() != 0:
            sys.exit("gzip failed")
    if h.hexdigest() != head["new_sha256"]:
        sys.exit("the rebuilt tar does not match: nothing was written")
    shutil.move(out + ".tmp", out)
    print(sha256_file(out))


if __name__ == "__main__":
    if len(sys.argv) != 5 or sys.argv[1] not in ("make", "apply"):
        sys.exit(__doc__)
    (make if sys.argv[1] == "make" else apply)(*sys.argv[2:])
