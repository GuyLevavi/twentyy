-- Everything else is Tokyo Night.
return {
  {
    "LazyVim/LazyVim",
    opts = {
      -- catppuccin compiles itself into the cache on its first load, and a
      -- second nvim starting at that moment reads half a file.
      colorscheme = function()
        for _ = 1, 20 do
          if pcall(vim.cmd.colorscheme, "catppuccin-mocha") then
            return
          end
          vim.uv.sleep(100)
        end
        vim.cmd.colorscheme("catppuccin-mocha")
      end,
    },
  },
}
