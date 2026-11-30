"""Open code-server in a real browser until the probe is done. The browser is
cut off too: any request to another host is refused and reported."""
import sys, time, pathlib
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright

url, result, shot, seconds = sys.argv[1], pathlib.Path(sys.argv[2]), sys.argv[3], int(sys.argv[4])
foreign, widget = set(), False
# The Jupyter extension asks whether these are up before it looks locally.
KNOWN = ("https://cdn.jsdelivr.net/npm/requirejs", "https://unpkg.com/")


def local(u):
    h = urlparse(u).hostname
    # VS Code's webviews use that made-up host; a service worker answers it.
    return h in ("127.0.0.1", "localhost", None) or h.endswith(".vscode-resource.vscode-cdn.net")


def gate(route):
    u = route.request.url
    if local(u):
        route.continue_()
    else:
        foreign.add(u)
        route.abort("internetdisconnected")


with sync_playwright() as p:
    b = p.chromium.launch(args=["--no-sandbox", "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1, EXCLUDE localhost, EXCLUDE *.localhost"])
    c = b.new_context(viewport={"width": 1400, "height": 900})
    c.on("request", lambda r: None if local(r.url) else foreign.add(r.url))
    page = c.new_page()
    page.goto(url)
    end = time.time() + seconds
    while time.time() < end and not result.exists():
        page.wait_for_timeout(500)
        if not widget:
            for f in page.frames:
                try:
                    if f.query_selector(".widget-slider, .jupyter-widgets.widget-hslider"):
                        widget = True
                        page.screenshot(path=shot.replace(".png", "-notebook.png"))
                        break
                except Exception:
                    pass
    page.screenshot(path=shot)
    b.close()
odd = sorted(u for u in foreign if not u.startswith(KNOWN))
print("ok   the page asked no other host" if not odd else f"FAIL the page asked other hosts: {odd}")
print(f"note the Jupyter extension's CDN check was refused: {len(foreign) - len(odd)} requests" if foreign else "")
print("ok   a notebook widget was drawn, offline" if widget else "FAIL a notebook widget was drawn, offline")
