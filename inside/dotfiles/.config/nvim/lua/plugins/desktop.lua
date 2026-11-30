-- Carried over from the desktop config, so the two editors behave the same.
return {
  -- Manual completion: the menu opens on <C-Space>, never on its own, which
  -- also saves a redraw per keystroke over a slow exec stream. A function,
  -- not a table: sources.default is opts_extend'ed, so a table would append.
  {
    "saghen/blink.cmp",
    opts = function(_, opts)
      opts.sources.default = { "lsp", "path", "snippets" }
      opts.completion.menu.auto_show = false
      opts.completion.ghost_text.enabled = false
    end,
  },

  {
    "neovim/nvim-lspconfig",
    opts = { inlay_hints = { enabled = false } },
  },

  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      opts.sections.lualine_y = { "progress" }
      opts.sections.lualine_z = { "location" }
      table.insert(opts.sections.lualine_x, "encoding")
    end,
  },

  -- Not the lang.markdown extra, which would add marksman, markdownlint and
  -- prettier. No snacks.image: image protocols do not survive tmux plus
  -- `runai exec`.
  {
    "MeanderingProgrammer/render-markdown.nvim",
    ft = { "markdown" },
    opts = {
      render_modes = true, -- render in insert too; anti_conceal keeps the cursor line raw
      code = { sign = false, width = "block", right_pad = 1 },
      heading = { sign = false, icons = {} },
      pipe_table = { preset = "round" },
      latex = { enabled = false },
    },
    config = function(_, opts)
      require("render-markdown").setup(opts)
      Snacks.toggle({
        name = "Render Markdown",
        get = require("render-markdown").get,
        set = require("render-markdown").set,
      }):map("<leader>um")
    end,
  },
}
