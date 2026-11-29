-- The release is the only source of plugins, parsers and language servers.
local site = "/opt/twentyy/current/share/nvim/site"

local function shipped(langs)
  return vim.tbl_filter(function(lang)
    return vim.uv.fs_stat(site .. "/parser/" .. lang .. ".so") ~= nil
  end, langs)
end

-- Overridden after the plugins define them, so typing one is a notice and not
-- a failed download.
vim.api.nvim_create_autocmd("User", {
  pattern = "VeryLazy",
  callback = function()
    vim.schedule(function()
      local function notice()
        vim.notify("Plugins and parsers come with the twentyy release", vim.log.levels.INFO)
      end
      for _, cmd in ipairs({ "TSUpdate", "TSInstall", "TSInstallFromGrammar", "TSUninstall" }) do
        vim.api.nvim_create_user_command(cmd, notice, { nargs = "*", bang = true, force = true })
      end
      local lazy_cmd = require("lazy.view.commands").commands
      for _, name in ipairs({ "sync", "update", "install", "check", "restore", "clean", "build" }) do
        lazy_cmd[name] = notice
      end
    end)
  end,
})

return {
  { "mason-org/mason.nvim", enabled = false },
  { "mason-org/mason-lspconfig.nvim", enabled = false },
  { "jay-babu/mason-nvim-dap.nvim", enabled = false },

  {
    "nvim-treesitter/nvim-treesitter",
    build = false,
    opts = function(_, opts)
      opts.install_dir = site
      -- LazyVim compiles whatever it wants and cannot find; offline that is
      -- the "tree-sitter CLI not found" error.
      opts.ensure_installed = shipped(opts.ensure_installed or {})
    end,
  },

  {
    "saghen/blink.cmp",
    build = false,
    opts = { fuzzy = { implementation = "prefer_rust", prebuilt_binaries = { download = false } } },
  },

  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      opts.inlay_hints = { enabled = false }
      opts.servers = vim.tbl_deep_extend("force", opts.servers or {}, {
        nil_ls = { enabled = false },
        nixd = {},
        bashls = {},
        markdown_oxide = {},
        -- taplo fetches the schemastore.org catalog on start, before it reads
        -- any setting that says not to. tombi has the common schemas built in.
        taplo = { enabled = false },
        tombi = { cmd = { "tombi", "lsp", "--offline" } },
      })
      -- Servers a project brings along (they must match its toolchain).
      for server, bin in pairs({
        clangd = "clangd",
        rust_analyzer = "rust-analyzer",
        gopls = "gopls",
        ts_ls = "typescript-language-server",
        jdtls = "jdtls",
      }) do
        if vim.fn.executable(bin) == 1 then
          opts.servers[server] = opts.servers[server] or {}
        end
      end
    end,
  },
}
