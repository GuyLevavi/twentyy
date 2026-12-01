-- Everything else is Tokyo Night.
return {
  {
    "catppuccin/nvim",
    name = "catppuccin",
    -- It compiles itself into a cache that several starting nvims would write at
    -- once, and read half of. Each gets its own, gone when it exits.
    opts = function(_, opts)
      opts.compile_path = vim.fn.tempname()
    end,
  },
  { "LazyVim/LazyVim", opts = { colorscheme = "catppuccin-mocha" } },
}
