# Experimental agents and web pages: opencode 2, pi, Pi Roam

`opencode` stays the default and the one we support. These three sit beside it to try out.
`twentyy link` gives each the same model, key, AGENTS.md and codegraph as opencode, so there
is nothing to set up.

| Command | What it is | Know this first |
|---|---|---|
| `opencode2` | opencode 2.5, a rewrite | Its own settings (`~/.config/opencode2`) and sessions: opencode 1's aren't there. No language servers, so no errors reported after edits. opencode 1's plugins don't load |
| `pi` | a small terminal agent | A much shorter prompt than opencode, which suits a small model. **It never asks before running a command** |
| `pi-roam` | pi in your browser (alpha) | A server that keeps running, about 450 MB, until `pi-roam stop`. Its agents have your full access |

## opencode2

Use it like opencode: start it in the project root. Settings that differ from opencode 1:
the theme and keys are in `~/.config/opencode2/cli.json` (a real file, yours), not `tui.json`.
Everything else it reads from opencode's files through links.

## pi

```sh
cd ~/code/myproject
pi
```

- `/model` picks the model; its thinking levels do nothing here, because the model's options
  come from opencode's config.
- Because it doesn't ask, give it a branch or a workmux worktree, never a checkout with work
  you haven't committed.
- Its files are in `~/.pi/agent/`. `AGENTS.md` and `models.json` there are links from
  `twentyy link`; `settings.json` is yours.

## Pi Roam

```sh
pi-roam              # starts the server in the background, prints its port and a sign-in link
pi-roam status
pi-roam stop         # when you're done: it doesn't stop by itself
```

- One Pi Roam per person. Two pods on the same PVC home would share its data; run it in one.
- It is alpha. When a session gets stuck, `pi-roam restart`.
- Pi Radius, the hosted service pi and Pi Roam offer to sign in to, doesn't work here. Ignore
  its sign-in.

## In the browser

Three agents have a web page: this is the opencode GUI. Each listens on localhost only. There is
no desktop app for any of them here.

| Command | Address | Sign-in | Stops with |
|---|---|---|---|
| `opencode web` | http://localhost:4096 | user `opencode`, the password it prints (kept in `~/.config/twentyy/opencode-web-password`) | Ctrl-C |
| `opencode2 web` | port 4097 | the link it prints, once, within 5 minutes; run it again for a new one | `opencode2 service stop` |
| `pi-roam` | port 8799 | the owner link it prints | `pi-roam stop` |

**On WSL:** each command opens its page by itself, in a window of its own (Edge without tabs or
address bar; your default browser if there's no Edge). opencode 2 and Pi Roam are signed in
already; opencode's window asks for user `opencode` and the printed password. Closed the
window? Run the command again (for `opencode web`, which stays in the foreground, Ctrl-C first,
or open http://localhost:4096).

**In a pod:** forward the port from WSL, then open the printed address in Windows:

```sh
runai workspace port-forward <ws> --port 4097:4097     # the same port on both sides
```

Each command prints that line for you when it runs in a pod. Keep the port the same on both
sides, or the printed link points at the wrong place. If the same tool also runs on your WSL,
its port is taken there: stop that one first. code-server's `/proxy/<port>/` doesn't work for
these pages.

**Pi Roam in a pod** needs your user in `/etc/passwd`. On a base image where that file is
read-only it won't start; use `pi` in the terminal instead.

## When something goes wrong

- **No model, or "unauthorized":** the same key as opencode (`TWENTYY_LLM_KEY`). Run
  `twentyy link` again after a change to `~/.config/opencode/opencode.json`: pi's models are
  translated from it.
- **pi tries AWS Bedrock:** S3 variables in your environment make it prefer Bedrock.
  `twentyy link` writes the right default to `~/.pi/agent/settings.json` when that file is
  missing; delete yours and link again.
- **Pi Roam refuses its config as writable by others:** `twentyy link` fixes the permissions.
