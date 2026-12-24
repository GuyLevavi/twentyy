# Browser MCP (on hold)

On hold until the next release. Nothing is built: this is the plan and what testing found.

**Plan:** `@playwright/mcp` with Chromium's headless shell, in the tar, the same on WSL and in
pods, for opencode, opencode 2 and pi. Always on, with 6 of its 25 tools: `browser_navigate`,
`browser_snapshot`, `browser_click`, `browser_type`, `browser_take_screenshot`,
`browser_console_messages`.

Cost: about 115 to 170 MB in the release; about 105 MB of memory per idle session, up to about
630 MB with a page open; about 1,500 tokens of context (all 25 tools: 5,200).

## Tested

With `@playwright/mcp` 0.0.88 and nixpkgs' headless shell, as uid 10001 with no capabilities, no
network and a 64 MB `/dev/shm`: open, read, type, click, screenshot, console, internal HTTPS.
Not tested: real WSL, a real pod, RunAI's preloader, Qwen, pi, opencode 2.

## What the build has to handle

- **Sandbox:** a pod has no user namespaces, so Chromium needs `--no-sandbox` there.
- **Fonts:** with none, screenshots are blank. DejaVu (9 MB) fixes it and has Hebrew.
- **CA:** Chromium ignores `SSL_CERT_FILE`. The internal CA goes into `$HOME/.pki/nssdb` with
  `certutil` (nixpkgs `nss.tools`).
- **Size:** nixpkgs' `playwright-mcp` brings Firefox and WebKit (2.3 GB). Use
  `playwright-driver.browsers` overridden to the headless shell alone.
- **Output:** it writes `.playwright-mcp/` into the project unless given `--output-dir`.
- **Six tools:** opencode 1.19.3 hides the rest with `permission`: `"web_*": "deny"`, then
  `"allow"` for each of the six (server named `web`). No such filter was found in pi's MCP
  package; opencode 2 is unchecked. Filtering in the server would cover all three.
- **Preload:** opencode's launcher sets `LD_PRELOAD` to its own libc, and `BASH_ENV` puts RunAI's
  back in any bash. The browser's launcher must start with neither.

## Not chosen

- chrome-devtools-mcp `--slim`: 3 tools, about 230 tokens, but every click is JavaScript the model writes.
- agent-browser: 36 tools, about 8,400 tokens.
- Windows' Edge from WSL: needs mirrored networking and a specially started Edge; pods need their own browser anyway.
