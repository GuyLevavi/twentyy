"""The part of GitLab's generic package registry that publish.sh, CI and
`twentyy update` use. fake_gitlab.py PORT DIR"""
import hashlib, http.server, json, os, re, sys, urllib.parse

port, root = int(sys.argv[1]), sys.argv[2]
P = re.compile(r"^/api/v4/projects/7/packages")


class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, f, *a):
        with open(os.path.join(root, "log"), "a") as l:
            l.write("%s %s\n" % (self.command, self.path))

    def reply(self, code, body=b"", kind="application/json"):
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def ok(self):
        if self.headers.get("PRIVATE-TOKEN") == "tok" or self.headers.get("JOB-TOKEN") == "job":
            return True
        self.reply(401, b'{"message":"401 Unauthorized"}')

    def file(self, path):
        m = re.match(r"^/api/v4/projects/7/packages/generic/([\w.-]+)/([\w.-]+)/([\w.-]+)$", path)
        return m and os.path.join(root, *m.groups())

    def do_PUT(self):
        n = int(self.headers["Content-Length"])
        good, f = self.headers.get("PRIVATE-TOKEN") == "tok", self.file(urllib.parse.urlparse(self.path).path)
        if good and f:
            os.makedirs(os.path.dirname(f), exist_ok=True)
        out = open(f, "wb") if good and f else open(os.devnull, "wb")
        while n:
            b = self.rfile.read(min(n, 1 << 20))
            if not b:
                break
            out.write(b)
            n -= len(b)
        out.close()
        self.reply(201 if good and f else 401, b'{"message":"201 Created"}')

    def do_GET(self):
        if not self.ok():
            return
        u = urllib.parse.urlparse(self.path)
        f = self.file(u.path)
        if f:
            if not os.path.isfile(f):
                return self.reply(404, b"{}")
            self.send_response(200)
            self.send_header("Content-Length", str(os.path.getsize(f)))
            self.end_headers()
            with open(f, "rb") as h:
                while b := h.read(1 << 20):
                    self.wfile.write(b)
            return
        q = urllib.parse.parse_qs(u.query)
        pk = sorted((n, v) for n in os.listdir(root) if os.path.isdir(os.path.join(root, n)) for v in os.listdir(os.path.join(root, n)))
        m = re.match(r"^/api/v4/projects/7/packages/(\d+)/package_files$", u.path)
        if m:
            d = os.path.join(root, *pk[int(m[1])])
            return self.reply(200, json.dumps([{"file_name": x, "file_sha256": hashlib.sha256(open(os.path.join(d, x), "rb").read()).hexdigest()} for x in sorted(os.listdir(d))]).encode())
        if u.path.endswith("/packages"):
            # GitLab matches package_name loosely: so does this.
            r = [{"id": i, "name": n, "version": v} for i, (n, v) in enumerate(pk)
                 if q.get("package_name", [""])[0] in n and q.get("package_version", [v])[0] == v]
            return self.reply(200, json.dumps(r).encode())
        self.reply(404, b"{}")


http.server.ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
