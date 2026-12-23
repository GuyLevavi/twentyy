"""An OpenAI-style endpoint: asks for one shell command, then says DONE. Logs requests.
  fake_llm.py PORT LOG"""
import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LOG = open(sys.argv[2], "a")


class H(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_POST(self):
        r = json.loads(self.rfile.read(int(self.headers["content-length"])))
        r["_auth"] = self.headers.get("authorization")
        LOG.write(json.dumps(r) + "\n")
        LOG.flush()
        shell = next((t["function"]["name"] for t in r.get("tools", []) if t["function"]["name"] in ("bash", "shell")), None)
        if shell and not any(m["role"] == "tool" for m in r["messages"]):
            args = json.dumps({"command": "git log -1; echo PRE=$LD_PRELOAD", "description": "log"})
            delta = {"role": "assistant", "tool_calls": [{"index": 0, "id": "c1", "type": "function", "function": {"name": shell, "arguments": args}}]}
            end = "tool_calls"
        else:
            delta, end = {"role": "assistant", "content": "DONE"}, "stop"
        self.send_response(200)
        self.send_header("content-type", "text/event-stream")
        self.end_headers()
        for c in (
            [{"index": 0, "delta": delta, "finish_reason": None}],
            [{"index": 0, "delta": {}, "finish_reason": end}],
        ):
            self.wfile.write(b"data: " + json.dumps({"id": "x", "object": "chat.completion.chunk", "model": r["model"], "choices": c}).encode() + b"\n\n")
        self.wfile.write(b"data: [DONE]\n\n")


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
