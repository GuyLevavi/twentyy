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
  const want = fs.readFileSync("/gates/vscode-extensions", "utf8").toLowerCase().split(/\s+/).filter(Boolean)
  const have = new Set(vscode.extensions.all.map((x) => x.id.toLowerCase()))
  // Beside Windows, the client's own copy of the theme is the one in use.
  const wsl = !!process.env.WSL_DISTRO_NAME
  const gone = want.filter((w) => !have.has(w) && !(wsl && w === "enkia.tokyo-night"))
  check(`all ${want.length} extensions are there`, want.length > 40 && !gone.length, gone.join(" "))
  check("no nix extension", !have.has("jnoortheen.nix-ide"))
  const themes = vscode.extensions.all.flatMap((e) => (e.packageJSON.contributes && e.packageJSON.contributes.themes || []).map((t) => t.label || t.id))
  for (const t of [...(wsl ? [] : ["Tokyo Night"]), "Catppuccin Mocha", "Dracula", "Gruvbox Dark Hard", "Nord", "One Dark Pro", "Kanagawa", "Everforest", "Ros", "GitHub Dark", "Ayu"])
    check(`theme ${t}`, themes.some((x) => x.toLowerCase().includes(t.toLowerCase())))

  let d = await open("bad.py")
  check("basedpyright reports a type error", await until(60000, () => diag(d, "pyright").some((x) => /str|int|assign/i.test(x.message))), diag(d, "pyright").map((x) => x.message)[0])
  const loud = diag(d, "pyright").filter((x) => x.severity <= vscode.DiagnosticSeverity.Warning).map((x) => String((x.code && x.code.value) || x.code)).filter((c) => /Missing|Unknown|Any|reportUnused|Unannotated|Implicit/.test(c))
  check("basedpyright is on standard", !loud.length, loud.join(" "))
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

  d = await open("bad.toml")
  check("tombi reports a TOML error", await until(30000, () => vscode.languages.getDiagnostics(d.uri).length), vscode.languages.getDiagnostics(d.uri).map((x) => x.source + ": " + x.message)[0])
  check("tombi is offline", procs().some((p) => /tombi.*--offline/.test(p)), procs().filter((p) => /tombi/.test(p))[0])
  d = await open("bad.sh")
  check("bash-ide reports shellcheck", await until(wsl ? 400000 : 40000, () => diag(d, "shellcheck").length), diag(d, "shellcheck").map((x) => x.message)[0])
  d = await open("bad.nu")
  check("nu reports an error", await until(40000, () => vscode.languages.getDiagnostics(d.uri).length), vscode.languages.getDiagnostics(d.uri).map((x) => x.message)[0])
  d = await open("bad.lua")
  check("lua reports an undefined global", await until(60000, () => diag(d, "lua").length), diag(d, "lua").map((x) => x.message)[0])
  d = await open("bad.yaml")
  check("yaml reports an error", await until(30000, () => diag(d, "yaml").length), diag(d, "yaml").map((x) => x.message)[0])
  d = await open("bad.json")
  check("json reports an error", await until(30000, () => vscode.languages.getDiagnostics(d.uri).length))

  for (const id of ["mtxr.sqltools", "mtxr.sqltools-driver-pg", "mongodb.mongodb-vscode", "graphql.vscode-graphql", "jeppeandersen.vscode-kafka"]) {
    const x = vscode.extensions.getExtension(id)
    let why = ""
    check(`${id} activates`, x && (await until(60000, async () => { try { await x.activate() } catch (e) { why = String(e) } return x.isActive })), why)
  }
  const gl = vscode.extensions.getExtension("gitlab.gitlab-workflow")
  check("GitLab Workflow activates", gl && (await until(40000, async () => { await gl.activate(); return gl.isActive })))
  check("GitLab Workflow has its commands", (await vscode.commands.getCommands(true)).filter((c) => /^gl\./.test(c)).length > 20)

  // debugpy: a real breakpoint
  let stopped
  vscode.debug.registerDebugAdapterTrackerFactory("*", { createDebugAdapterTracker: () => ({ onDidSendMessage: (m) => { if (m.type === "event" && m.event === "stopped") stopped = m.body.reason } }) })
  const prog = vscode.Uri.file(path.join(process.env.HOME, "w", "dbg.py"))
  vscode.debug.addBreakpoints([new vscode.SourceBreakpoint(new vscode.Location(prog, new vscode.Position(1, 0)))])
  const started = await vscode.debug.startDebugging(vscode.workspace.workspaceFolders[0], { type: "debugpy", request: "launch", name: "t", program: prog.fsPath, console: "internalConsole", python: "python3.12" })
  check("debugging starts", started)
  check("debugpy stops on a breakpoint", (await until(60000, () => stopped)) === "breakpoint", stopped)
  await vscode.debug.stopDebugging()

  let why
  try { await vscode.extensions.getExtension("ms-python.debugpy").activate() } catch (e) { why = String(e) }
  check("debugpy activates", !why, why)
  check("the extension host has our PATH", process.env.PATH.includes("/opt/twentyy/current/bin"), process.env.PATH)
  // Jupyter: a real kernel, chosen as "Python Environments" offers it
  const jupyter = await vscode.extensions.getExtension("ms-toolsai.jupyter").activate()
  const python = await vscode.extensions.getExtension("ms-python.python").activate()
  await python.environments.refreshEnvironments()
  for (const v of ["3.12", "3.11", "3.13", "3.10"]) {
    const minor = +v.split(".")[1]
    // 3.12 is the base image's, with torch; ours is not offered. Ubuntu's alone
    // cannot run a notebook, so there it is ours.
    const own = process.env.TWENTYY_PYTHON
    const pick = () => python.environments.known.find((e) => e.version && e.version.major === 3 && e.version.minor === minor && (minor !== 12 || e.path === own))
    check(`VS Code finds Python ${v}`, await until(30000, pick), pick() ? pick().path : python.environments.known.map((e) => e.path).join(" "))
    if (!pick()) continue
    const nbUri = vscode.Uri.file(path.join(process.env.HOME, "w", `nb${v}.ipynb`))
    let nb, why = ""
    const t0 = Date.now()
    await until(60000, async () => { try { nb = await jupyter.openNotebook(nbUri, pick()); return true } catch (e) { why = e.message || String(e) } })
    if (!nb) { check(`notebook opens on ${v}`, false, why); continue }
    const text = () => nb.getCells().flatMap((c) => c.outputs).flatMap((o) => o.items).map((i) => Buffer.from(i.data).toString()).join("|")
    cmd("notebook.execute").then(undefined, () => {})
    const good = await until(90000, () => text().includes(`answer 42 on ${v}`))
    await sleep(6000) // gates/browser.py looks for the widget
    if (v === "3.12") check("3.12 is the default", python.environments.getActiveEnvironmentPath().path === own, python.environments.getActiveEnvironmentPath().path)
    if (v === "3.12" && !wsl) check("and it is the base's Python, with its torch", text().includes("/usr/bin/python3") && text().includes("2.7.0-standin"), text().slice(0, 200))
    check(`notebook runs on ${v}`, good, good ? `${Date.now() - t0} ms` : text())
  }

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
