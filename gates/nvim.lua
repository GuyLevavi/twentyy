-- Driven by gates/nvim.sh. A coroutine over timers, so nvim's main loop keeps
-- running: real keys, real UI, the same order a person would hit things.
local out, failed = {}, false

local function flush()
  vim.fn.writefile(out, vim.env.RESULT)
end
local function check(name, ok, detail)
  if not ok then failed = true end
  detail = detail and tostring(detail) or ""
  out[#out + 1] = (ok and "ok   " or "FAIL ") .. name .. (detail ~= "" and "  (" .. detail:sub(1, 400):gsub("\n", " | ") .. ")" or "")
  flush()
end

-- What vim.notify was asked to show. Read from the notifier's own history:
-- wrapping vim.notify is itself something noice warns about.
local function notes()
  local t = {}
  for _, m in ipairs(Snacks.notifier.get_history()) do
    t[#t + 1] = { level = m.level, msg = type(m.msg) == "table" and table.concat(m.msg, "\n") or tostring(m.msg) }
  end
  return t
end

local co
local function sleep(ms)
  vim.defer_fn(function() assert(coroutine.resume(co)) end, ms)
  coroutine.yield()
end
local function wait(ms, cond)
  local deadline = vim.uv.now() + ms
  while vim.uv.now() < deadline do
    local ok, v = pcall(cond)
    if ok and v then return v end
    sleep(100)
  end
  return false
end
local function keys(k)
  vim.api.nvim_input(k)
  sleep(300)
end
local function clients()
  local names = vim.tbl_map(function(c) return c.name end, vim.lsp.get_clients({ bufnr = 0 }))
  table.sort(names)
  return table.concat(names, ",")
end
local function attached(name)
  return wait(20000, function() return ("," .. clients() .. ","):find("," .. name .. ",", 1, true) end)
end
local function picker()
  return Snacks.picker.get()[1]
end
local function items(p)
  local t = {}
  for _, it in ipairs(p:items()) do t[#t + 1] = (it.file or "") .. " " .. (it.text or "") end
  return table.concat(t, " ; ")
end

local function run()
  -- 1. startup
  check("VeryLazy fires", wait(20000, function() return vim.g.did_very_lazy or package.loaded["which-key"] end))
  sleep(1500)
  local root = "/opt/twentyy/current/share/nvim/plugins/"
  local Config = require("lazy.core.config")
  local stray, n = {}, 0
  for name, p in pairs(Config.plugins) do
    n = n + 1
    if p.dir:sub(1, #root) ~= root or vim.fn.isdirectory(p.dir) == 0 then stray[#stray + 1] = name .. "=" .. p.dir end
  end
  check("every plugin comes from the release", #stray == 0 and n > 30, #stray > 0 and table.concat(stray, " ") or n .. " plugins")
  check("lockfile is not in the config dir", not vim.startswith(Config.options.lockfile, vim.fn.stdpath("config")))
  check("lazyvim.json is not in the config dir", LazyVim.config.json.path == vim.fn.stdpath("state") .. "/lazyvim.json")
  check("no mason", not LazyVim.has("mason.nvim"))

  -- 2. the first file search and the first grep, with real keys
  vim.cmd.edit("t.lua")
  sleep(500)
  keys("<Space><Space>")
  check("first file search opens", wait(8000, picker) ~= false)
  keys("found")
  check("file search finds sub/found.txt", wait(8000, function() return items(picker()):find("sub/found.txt", 1, true) end), picker() and items(picker()))
  keys("<Esc>")
  keys("<Esc>")
  wait(3000, function() return not picker() end)
  keys("<Space>/")
  check("first grep opens", wait(8000, picker) ~= false)
  keys("needle_in")
  check("grep finds the needle", wait(8000, function() return items(picker()):find("sub/found.txt", 1, true) end), picker() and items(picker()))
  keys("<Esc>")
  keys("<Esc>")
  wait(3000, function() return not picker() end)
  keys("<Space>e")
  check("explorer opens", wait(5000, function() return #Snacks.picker.get({ source = "explorer" }) > 0 end) ~= false)
  for _, p in ipairs(Snacks.picker.get()) do p:close() end
  sleep(300)
  vim.cmd.stopinsert()

  -- 3. tree-sitter
  check("tree-sitter CLI found", vim.fn.executable("tree-sitter") == 1, vim.fn.exepath("tree-sitter"))
  require("lazy").load({ plugins = { "nvim-treesitter" } })
  local opts = require("lazy.core.plugin").values(Config.plugins["nvim-treesitter"], "opts", false)
  local missing = vim.tbl_filter(function(l) return not LazyVim.treesitter.have(l) end, opts.ensure_installed)
  check("no Nix support", not vim.tbl_contains(opts.ensure_installed, "nix") and vim.fn.executable("nixd") == 0)
  check("every wanted parser is installed", #missing == 0 and #opts.ensure_installed > 25, #opts.ensure_installed .. " wanted, missing: " .. table.concat(missing, ","))
  -- What LazyVim asks for before we filter: nothing may have been dropped.
  local all = {}
  for _, f in ipairs(vim.fn.glob("/opt/twentyy/current/share/nvim/site/parser/*.so", true, true)) do all[#all + 1] = vim.fn.fnamemodify(f, ":t:r") end
  local raw = { "bash", "c", "diff", "html", "javascript", "jsdoc", "json", "json5", "lua", "luadoc", "luap", "markdown", "markdown_inline", "ninja", "nu", "printf", "python", "query", "regex", "rst", "toml", "tsx", "typescript", "vim", "vimdoc", "xml", "yaml" }
  local lost = vim.tbl_filter(function(l) return not vim.tbl_contains(all, l) end, raw)
  check("LazyVim's own list is fully shipped", #lost == 0, table.concat(lost, ","))
  local noq = {}
  for _, l in ipairs(all) do
    local ok, q = pcall(vim.treesitter.query.get, l, "highlights")
    if not ok or not q or not pcall(vim.treesitter.language.add, l) then noq[#noq + 1] = l .. (ok and "" or ":" .. tostring(q):sub(1, 80)) end
  end
  check("every shipped parser loads with its highlights", #noq == 0, #noq > 0 and table.concat(noq, " ") or #all .. " parsers")

  -- 4. each language: highlighting and its server
  for _, c in ipairs({
    { "t.lua", "lua_ls" },
    { "t.md", "markdown_oxide" },
    { "t.py", "basedpyright" },
    { "t.py", "ruff" },
    { "t.nu", "nushell" },
    { "t.yaml", "yamlls" },
    { "t.json", "jsonls" },
    { "t.toml", "tombi" },
    { "t.sh", "bashls" },
  }) do
    vim.cmd.edit(c[1])
    sleep(300)
    check(c[1] .. " highlighter active", vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil)
    check(c[1] .. " " .. c[2] .. " attaches", attached(c[2]) ~= false, clients())
  end
  vim.cmd.edit("t.md")
  check("render-markdown loads", wait(3000, function() return package.loaded["render-markdown"] end) ~= false)

  do
    vim.cmd.edit("ugly.py")
    attached("basedpyright")
    wait(8000, function() return #vim.diagnostic.get(0) > 0 end)
    sleep(2500)
    local codes = {}
    for _, d in ipairs(vim.diagnostic.get(0)) do
      if (d.source or ""):lower():find("pyright") then codes[#codes + 1] = tostring(d.code) end
    end
    table.sort(codes)
    check("basedpyright is on standard: the real error only", table.concat(codes, ",") == "reportAssignmentType", table.concat(codes, ","))
    vim.api.nvim_buf_set_lines(0, 0, 0, false, { "z  =  {  'a':1  }" })
    vim.cmd("silent write")
    sleep(1500)
    check("no format on save", vim.fn.readfile("ugly.py")[1] == "z  =  {  'a':1  }", vim.fn.readfile("ugly.py")[1])
    vim.bo.modified = false
  end

  -- 5. completion: the Rust matcher is the shipped one
  require("lazy").load({ plugins = { "blink.cmp" } })
  vim.cmd.edit("t.py")
  keys("Goo")
  keys("<C-Space>")
  sleep(1500)
  keys("<Esc>")
  keys("<Esc>")
  vim.cmd("silent! undo")
  vim.bo.modified = false
  local fuzzy = require("blink.cmp.fuzzy")
  check("blink uses its Rust matcher", fuzzy.implementation_type == "rust", fuzzy.implementation_type)
  local srcs = table.concat(require("blink.cmp.config").sources.default, ",")
  check("blink sources", srcs == "lsp,path,snippets", srcs)

  -- typing in insert mode must not raise a progress popup per keystroke
  do
    vim.cmd.edit("t.py")
    attached("basedpyright")
    sleep(1500)
    local seen, raw = 0, 0
    local Manager = require("noice.message.manager")
    local prog = require("noice.lsp.progress")
    local id = vim.api.nvim_create_autocmd("LspProgress", { callback = function() raw = raw + 1 end })
    keys("Go")
    for c in ("zeta = undefined_name + 1"):gmatch(".") do
      vim.api.nvim_input(c == " " and "<Space>" or c)
      sleep(120)
      for _, win in ipairs(vim.api.nvim_list_wins()) do
        local ok, lines = pcall(vim.api.nvim_buf_get_lines, vim.api.nvim_win_get_buf(win), 0, -1, false)
        local cfg = vim.api.nvim_win_get_config(win)
        if ok and cfg.relative ~= "" and table.concat(lines, " "):find("basedpyright", 1, true) then seen = seen + 1 end
      end
    end
    vim.api.nvim_del_autocmd(id)
    keys("<Esc>")
    check("no basedpyright popup while typing", seen == 0, seen .. " frames, " .. raw .. " progress events")
    vim.cmd("silent! undo")
    vim.bo.modified = false
    local _, _ = Manager, prog
  end
  check("colorscheme is catppuccin-mocha", vim.g.colors_name == "catppuccin-mocha", vim.g.colors_name)
  do -- mini.surround, LazyVim's gs* keys
    vim.cmd("enew!")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "word" })
    keys("0gsaiw)")
    sleep(500)
    check("gsa adds a surround", vim.api.nvim_get_current_line() == "(word)", vim.api.nvim_get_current_line())
    vim.bo.modified = false
  end

  -- 6. clipboard
  check("clipboard is OSC 52", type(vim.g.clipboard) == "table" and vim.g.clipboard.name == "OSC 52")
  check("yank-only clipboard", vim.o.clipboard == "")
  vim.fn.setreg("+", "abc")
  check("paste returns the last copy", vim.fn.getreg("+") == "abc")

  -- 7. the debugger
  vim.cmd.edit("t.py")
  local dap = require("dap")
  local stopped
  dap.listeners.after.event_stopped["gate"] = function(_, body) stopped = body.reason end
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  dap.toggle_breakpoint()
  dap.run({
    type = "python", request = "launch", name = "t", console = "internalConsole",
    program = vim.env.HOME .. "/w/t.py", python = { vim.fn.exepath("python3.11") },
  })
  wait(30000, function() return stopped end)
  check("debugpy stops on a breakpoint", stopped == "breakpoint", stopped)
  sleep(1500) -- let the stack trace request finish before ending the session
  if stopped then dap.terminate() end
  sleep(1000)

  -- 8. commands that would download are notices
  vim.cmd("TSUpdate")
  vim.cmd("Lazy sync")
  sleep(1000)
  local got = 0
  for _, m in ipairs(notes()) do
    if m.msg:find("come with the twentyy release", 1, true) then got = got + 1 end
  end
  check(":TSUpdate and :Lazy sync are notices", got == 2, got .. " of 2")

  -- 9. health
  for _, h in ipairs({ "lazy", "nvim-treesitter" }) do
    vim.cmd("checkhealth " .. h)
    sleep(1500)
    local errs = {}
    for _, l in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
      -- Read-only is the point.
      if l:find("ERROR", 1, true) and not l:find("is not writable", 1, true) then errs[#errs + 1] = vim.trim(l) end
    end
    vim.g["health_" .. h:gsub("%W", "_")] = errs
    check("checkhealth " .. h, #errs == 0, table.concat(errs, " ; "))
    vim.cmd("bwipeout!")
  end

  -- 10. nothing complained along the way
  local loud = {}
  for _, m in ipairs(notes()) do
    if m.level == "warn" or m.level == "error" then loud[#loud + 1] = m.msg end
  end
  check("no message at WARN or above", #loud == 0, table.concat(loud, " || "))
  -- And prove that a warning would have been seen.
  vim.notify("gate probe", vim.log.levels.WARN)
  check("the gate sees warnings", wait(3000, function()
    for _, m in ipairs(notes()) do if m.level == "warn" and m.msg == "gate probe" then return true end end
  end) ~= false)
  local msgs = vim.api.nvim_exec2("messages", { output = true }).output
  check("no error in :messages", not (msgs:find("E%d+:") or msgs:find("Error")), msgs)
end

local function start()
  co = coroutine.create(function()
    local ok, err = xpcall(run, debug.traceback)
    if not ok then check("the gate itself ran", false, err) end
    out[#out + 1] = failed and "RESULT: FAIL" or "RESULT: ok"
    flush()
    vim.cmd("qa!")
  end)
  assert(coroutine.resume(co))
end
vim.defer_fn(start, 500)
