return {
  {
    "folke/noice.nvim",
    -- A function: a routes table would merge into LazyVim's by index.
    opts = function(_, opts)
      opts.routes = opts.routes or {}
      -- basedpyright opens and closes a progress item on every keystroke.
      table.insert(opts.routes, {
        filter = {
          event = "lsp",
          kind = "progress",
          cond = function(m)
            return vim.tbl_get(m.opts, "progress", "client") == "basedpyright"
          end,
        },
        opts = { skip = true },
      })
    end,
  },
}
