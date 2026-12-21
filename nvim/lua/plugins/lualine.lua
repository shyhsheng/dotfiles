-- Per-window filename shown in the winbar (also for splits)
local winbar = {
  lualine_c = {
    { "filetype", icon_only = true, separator = "", padding = { left = 1, right = 0 } },
    { "filename", path = 0, symbols = { modified = " ●", readonly = " ", unnamed = "[No Name]" } },
  },
}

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

      opts.winbar = winbar
      opts.inactive_winbar = winbar
      opts.options.disabled_filetypes.winbar = {
        "neo-tree",
        "dashboard",
        "alpha",
        "ministarter",
        "snacks_dashboard",
        "snacks_picker_list",
        "snacks_picker_input",
        "trouble",
        "qf",
        "help",
        "aerial",
        "Outline",
      }
    end,
  },
}
