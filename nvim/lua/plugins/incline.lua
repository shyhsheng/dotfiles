-- Per-window filename label (floating), so splits are labelled independently.
return {
  {
    "b0o/incline.nvim",
    event = "VeryLazy",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = {
      hide = { cursorline = false },
      window = { padding = 1, margin = { horizontal = 1, vertical = 0 } },
      render = function(props)
        local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(props.buf), ":t")
        if name == "" then
          name = "[No Name]"
        end
        local icon, color = require("nvim-web-devicons").get_icon_color(name)
        local modified = vim.bo[props.buf].modified
        return {
          icon and { icon, " ", guifg = color } or "",
          { name, gui = modified and "bold,italic" or "bold" },
          modified and { " ●" } or "",
        }
      end,
    },
  },
}
