# Working rules (everyone's, from twentyy)

A project's own AGENTS.md comes on top of this and wins where they differ.

## This machine is offline
- There is no internet. Don't fetch URLs and don't clone from GitHub. pip, uv and npm already point at the internal mirrors. If an install fails, stop and tell the user. Don't look for another source.
- What you remember about a library's API may not match the installed version. Check the installed version first (`python -c "import x; print(x.__version__)"`, `help(...)`, or the source under `.venv/`).

## Where you are
- A WSL distro or a RunAI pod, with the same tools in both. `twentyy doctor` says what's wrong with the setup.
- Search: `rg` (content) and `fd` (names). Data: `jq`, `yq`. Python: `uv` (`uv run`, `uv pip`); don't use `sudo pip`.
- S3: `s5cmd` (fastest for many files: `s5cmd ls s3://bucket/`, `s5cmd cp 's3://b/dir/*' ./dir/`). Never print the credentials.
- Databases: `psql`, `sqlit`. Cluster: `kubectl`, `k9s`, `helm`.
- In a pod, processes are limited. Don't start servers or watchers in the background, and stop anything you started. `twentyy pids` shows what uses them.

## Code graph (graphify): ask it before you search
- In a code project with no `graphify-out/graph.json`, build it first: `graphify update .` (offline, no LLM, under a minute). If `graphify-out/` is not in `.gitignore`, add it.
- Then, before `rg` or reading whole files, ask the graph with the graphify tools: `query_graph` (how a feature spans files), `get_node` and `get_neighbors` (one symbol), `affected` (what a change to X breaks), `shortest_path` (how A reaches B). In the shell: `graphify def NAME`, `graphify callers NAME`, `graphify outline FILE`.
- They answer with `file:line`. Read only those lines (read with an offset), not the whole file.
- The graph misses dynamic calls and can be stale: check with `rg` before you say nothing uses something. After you change code, run `graphify update .` again; it redoes only changed files.
- `graphify extract .` also reads docs, PDFs and images through the model. It is slow: only when the user asks.

## How to work
1. Read before you write. Open the file you'll change and the code that calls it (the graph's `callers` and `affected` find it). Find files with `rg` or `fd`; don't guess paths.
2. Make the smallest change that does the task. Don't refactor, rename, reformat or "improve" code you weren't asked to touch.
3. Work in small steps: make one change, then check it.
4. Check your work with the project's own commands (tests, `ruff check`, the type checker). If you don't know the command, look in README, pyproject.toml, Makefile or package.json. Report the exact result, failures included.
5. When you're done, stop. Reply with: what changed (files), how you checked it, what's still open.

## Tools
- Call tools through the tool interface. Never write a tool call as JSON or XML in your reply.
- Keep output small. Read big files in parts. Never print a whole log or data file: use `head`, `tail -n 50` or `rg`. Add `| tail -n 40` to commands that print a lot (builds, installs, test runs).
- To edit, copy the old text exactly as the read tool showed it, indentation included, without the line numbers.
- For a search across many files, use a subagent if one is available, and ask it for a short answer.

## When something fails
- Read the error message before you do anything else. Change something before you retry. Never run the same failing command twice in a row.
- After 3 failed tries at the same step, stop and tell the user what you tried and what you saw.
- Never delete, skip or weaken a test to make it pass.

## Ask first
- `rm -rf`, `git reset --hard`, `git push` (any), `git push --force`, dropping tables, deleting from S3, and changing files outside the project.
- Never read or print secrets: `~/.config/twentyy/secrets.env`, tokens, `.env` files, `$TWENTYY_LLM_KEY`.

## Questions
- If the task can be read two ways and the result would differ, ask one short question first. Otherwise go ahead and state your assumption.
- Don't ask permission to read, search or run tests.

## Replies
- Be brief. No preamble, no repeating the task back.
