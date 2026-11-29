"""Open code-server in a real browser until the probe is done; list every
request the page made to another host."""
import sys, time, pathlib
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright

url, result, shot, seconds = sys.argv[1], pathlib.Path(sys.argv[2]), sys.argv[3], int(sys.argv[4])
foreign = set()
with sync_playwright() as p:
    b = p.chromium.launch(args=["--no-sandbox"])
    page = b.new_page(viewport={"width": 1400, "height": 900})
    page.on("request", lambda r: foreign.add(r.url) if urlparse(r.url).hostname not in ("127.0.0.1", "localhost", None) else None)
    page.goto(url)
    end = time.time() + seconds
    while time.time() < end and not result.exists():
        page.wait_for_timeout(1000)
    page.screenshot(path=shot)
    b.close()
hosts = sorted({urlparse(u).hostname for u in foreign})
print("ok   the page asked no other host" if not hosts else f"FAIL the page asked other hosts: {hosts}")
