return {
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      opts.sections.lualine_y = {
        { "progress", separator = " ", padding = { left = 1, right = 0 } },
        {
          function()
            return "(" .. vim.fn.line("$") .. "L)"
          end,
          separator = " ",
          padding = { left = 0, right = 0 },
        },
        { "location", padding = { left = 0, right = 1 } },
      }
    end,
  },
}
