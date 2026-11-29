// Runs in the pod's extension host and asks VS Code itself what works.
const vscode = require("vscode")
const fs = require("fs")
const path = require("path")
const out = []
const sleep = (ms) => new Promise((r) => setTimeout(r, ms))
const check = (name, ok, detail = "") => out.push(`${ok ? "ok  " : "FAIL"} ${name}${detail ? `  (${String(detail).slice(0, 300)})` : ""}`)
async function until(ms, f) {
  const end = Date.now() + ms
  for (;;) {
    try { const v = await f(); if (v) return v } catch (e) { until.err = e }
    if (Date.now() > end) return false
    await sleep(300)
  }
}
const cmd = (c, ...a) => vscode.commands.executeCommand(c, ...a)
const open = async (f) => {
  const d = await vscode.workspace.openTextDocument(path.join(process.env.HOME, "w", f))
  await vscode.window.showTextDocument(d, { preview: false })
  return d
}
// Command lines of everything running here.
function procs() {
  return fs.readdirSync("/proc").filter((p) => /^\d+$/.test(p)).map((p) => {
    try { return fs.readlinkSync(`/proc/${p}/exe`) + " " + fs.readFileSync(`/proc/${p}/cmdline`, "utf8").replace(/\0/g, " ") } catch { return "" }
  })
}
const diag = (d, source) => vscode.languages.getDiagnostics(d.uri).filter((x) => new RegExp(source, "i").test(x.source || ""))
const hover = async (d, l, c) => (await cmd("vscode.executeHoverProvider", d.uri, new vscode.Position(l, c))).flatMap((h) => h.contents.map((x) => x.value || String(x))).join(" ")

async function run() {
  check("VS Code is 1.115.0", vscode.version === "1.115.0", vscode.version)
  check("theme is Tokyo Night", vscode.workspace.getConfiguration("workbench").get("colorTheme") === "Tokyo Night")
  check("marketplace auto-update is off", vscode.workspace.getConfiguration("extensions").get("autoUpdate") === false)
  for (const id of ["charliermarsh.ruff", "detachhead.basedpyright", "jnoortheen.nix-ide", "redhat.vscode-yaml", "tombi-toml.tombi",
    "mads-hartmann.bash-ide-vscode", "thenuprojectcontributors.vscode-nushell-lang", "sumneko.lua", "sst-dev.opencode"]) {
    const e = vscode.extensions.all.find((x) => x.id.toLowerCase() === id)
    check(`extension ${id}`, !!e, e && e.packageJSON.version)
  }

  let d = await open("bad.py")
  check("basedpyright reports a type error", await until(60000, () => diag(d, "pyright").some((x) => /str|int|assign/i.test(x.message))), diag(d, "pyright").map((x) => x.message)[0])
  check("ruff reports the unused import", await until(30000, () => diag(d, "ruff").length), diag(d, "ruff").map((x) => x.message)[0])
  check("python hover", /def greet|greet/.test((await until(20000, () => hover(d, 5, 10))) || ""))
  const defs = await until(20000, async () => { const r = await cmd("vscode.executeDefinitionProvider", d.uri, new vscode.Position(5, 10)); return r.length && r })
  check("python go to definition", defs && (defs[0].range || defs[0].targetRange).start.line === 2)
  const comp = await until(20000, async () => { const r = await cmd("vscode.executeCompletionItemProvider", d.uri, new vscode.Position(6, 10)); return r.items.some((i) => (i.label.label || i.label) === "getcwd") })
  check("python completion on os.", comp)
  const refs = await until(20000, async () => { const r = await cmd("vscode.executeReferenceProvider", d.uri, new vscode.Position(2, 5)); return r.length >= 2 })
  check("python references", refs)
  const fmt = await until(20000, async () => { const r = await cmd("vscode.executeFormatDocumentProvider", d.uri, { tabSize: 4, insertSpaces: true }); return r && r.length })
  check("ruff formats python", fmt)
  check("the ruff running is the release's", procs().some((p) => /ruff/.test(p) && /ruff-0|current\/bin\/ruff/.test(p) && !/extensions/.test(p.split(" ")[0])), procs().filter((p) => /\bruff\b/.test(p))[0])

  d = await open("bad.nix")
  check("nixd reports a syntax error", await until(30000, () => vscode.languages.getDiagnostics(d.uri).length), vscode.languages.getDiagnostics(d.uri).map((x) => x.message)[0])
  check("nixd is running", procs().some((p) => /\/nixd/.test(p)))
  d = await open("bad.toml")
  check("tombi reports a TOML error", await until(30000, () => vscode.languages.getDiagnostics(d.uri).length), vscode.languages.getDiagnostics(d.uri).map((x) => x.source + ": " + x.message)[0])
  check("tombi is offline", procs().some((p) => /tombi.*--offline/.test(p)), procs().filter((p) => /tombi/.test(p))[0])
  d = await open("bad.sh")
  check("bash-ide reports shellcheck", await until(40000, () => diag(d, "shellcheck").length), diag(d, "shellcheck").map((x) => x.message)[0])
  d = await open("bad.nu")
  check("nu reports an error", await until(40000, () => vscode.languages.getDiagnostics(d.uri).length), vscode.languages.getDiagnostics(d.uri).map((x) => x.message)[0])
  d = await open("bad.lua")
  check("lua reports an undefined global", await until(60000, () => diag(d, "lua").length), diag(d, "lua").map((x) => x.message)[0])
  d = await open("bad.yaml")
  check("yaml reports an error", await until(30000, () => diag(d, "yaml").length), diag(d, "yaml").map((x) => x.message)[0])
  d = await open("bad.json")
  check("json reports an error", await until(30000, () => vscode.languages.getDiagnostics(d.uri).length))

  const found = await vscode.workspace.findFiles("**/found.txt")
  check("file search", found.length === 1)
  let term
  const marker = path.join(process.env.HOME, "term.out")
  term = vscode.window.createTerminal("t")
  term.sendText(`echo $FISH_VERSION > ${marker}`)
  check("the terminal is fish", await until(20000, () => fs.existsSync(marker) && /^\d/.test(fs.readFileSync(marker, "utf8"))))
  const git = vscode.extensions.getExtension("vscode.git")
  const api = (await git.activate()).getAPI(1)
  check("git sees the repository", await until(20000, () => api.repositories.length), api.repositories.length)
}
exports.activate = () => {
  const file = path.join(process.env.HOME, "probe.out")
  run().catch((e) => check("the probe itself ran", false, e.stack)).finally(() => {
    out.push(out.some((l) => l.startsWith("FAIL")) ? "RESULT: FAIL" : "RESULT: ok")
    fs.writeFileSync(file, out.join("\n") + "\n")
  })
}
