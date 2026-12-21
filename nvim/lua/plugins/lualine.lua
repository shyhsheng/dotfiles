return {
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      -- full path (~ for $HOME), shortened by lualine only when it gets too long.
      -- lualine_c = { root_dir, diagnostics, filetype icon, pretty_path }
      opts.sections.lualine_c[4] = {
        "filename",
        path = 3,
        shorting_target = 40,
        symbols = { modified = " ●", readonly = " ", unnamed = "[No Name]" },
      }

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

      -- remove the clock
      opts.sections.lualine_z = {}
    end,
  },
}
