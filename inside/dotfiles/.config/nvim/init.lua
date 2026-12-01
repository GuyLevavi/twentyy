-- A link into the twentyy repo: edit it there.
--
-- Nothing here may reach the network. Plugins, parsers and queries are in the
-- release, under names that never change; see gates/nvim-offline.sh outside.
local share = "/opt/twentyy/current/share/nvim"
local plugins = share .. "/plugins"
local state = vim.fn.stdpath("state")
vim.fn.mkdir(state, "p")

-- Both are written next to the config by default, which in a pod is a link
-- into a read-only checkout.
vim.g.lazyvim_json = state .. "/lazyvim.json"

-- A pod's shell may lack them when nvim is started without one.
for _, dir in ipairs({ "/opt/twentyy/current/bin", "/opt/twentyy/repo/bin" }) do
  if not (":" .. vim.env.PATH .. ":"):find(":" .. dir .. ":", 1, true) then
    vim.env.PATH = dir .. ":" .. vim.env.PATH
  end
end

vim.g.loaded_perl_provider = 0
vim.g.loaded_ruby_provider = 0
vim.g.loaded_node_provider = 0
vim.g.loaded_python3_provider = 0

-- OSC 52 wherever there is no display server (WSL keeps its own provider).
-- Paste answers from what we last copied: WezTerm refuses OSC 52 reads.
if vim.env.SSH_TTY or (vim.fn.has("wsl") == 0 and not (vim.env.WAYLAND_DISPLAY or vim.env.DISPLAY)) then
  local osc52 = require("vim.ui.clipboard.osc52")
  local last = { ["+"] = { { "" }, "v" }, ["*"] = { { "" }, "v" } }
  local function copy(reg)
    local send = osc52.copy(reg)
    return function(lines, regtype)
      last[reg] = { lines, regtype }
      send(lines, regtype)
    end
  end
  vim.g.clipboard = {
    name = "OSC 52",
    copy = { ["+"] = copy("+"), ["*"] = copy("*") },
    paste = {
      ["+"] = function() return last["+"] end,
      ["*"] = function() return last["*"] end,
    },
  }
end

vim.opt.rtp:prepend(plugins .. "/lazy.nvim")
require("lazy").setup({
  spec = {
    { "LazyVim/LazyVim", import = "lazyvim.plugins" },
    { import = "lazyvim.plugins.extras.coding.blink" },
    { import = "lazyvim.plugins.extras.coding.mini-surround" },
    { import = "lazyvim.plugins.extras.editor.snacks_picker" },
    { import = "lazyvim.plugins.extras.editor.snacks_explorer" },
    { import = "lazyvim.plugins.extras.dap.core" },
    { import = "lazyvim.plugins.extras.lang.json" },
    { import = "lazyvim.plugins.extras.lang.nushell" },
    { import = "lazyvim.plugins.extras.lang.python" },
    { import = "lazyvim.plugins.extras.lang.toml" },
    { import = "lazyvim.plugins.extras.lang.yaml" },
    { import = "plugins" },
  },
  -- Every spec resolves inside the release; a missing one is an error, never
  -- a clone.
  dev = { path = plugins, patterns = { "" }, fallback = false },
  install = { missing = false, colorscheme = { "catppuccin-mocha" } },
  lockfile = state .. "/lazy-lock.json",
  checker = { enabled = false },
  change_detection = { enabled = false },
  rocks = { enabled = false },
  pkg = { enabled = false }, -- only for plugins that bring dependencies along
  -- No bytecode cache. nvim writes it in place, and it starts cold in every pod
  -- (caches are not on the PVC), so several nvims at once read halves of it and
  -- die. Costs about 0.1 s a start.
  performance = { cache = { enabled = false }, reset_packpath = false, rtp = { reset = false } },
})
