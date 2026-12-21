-- Colorscheme management
--
--   * Add a theme: append a spec below (keep `lazy = true`; LazyVim loads it
--     on :colorscheme) and, if you like, per-theme tweaks in `overrides`.
--   * Switch theme: <leader>uC (LazyVim picker with live preview).
--   * The last choice is persisted to stdpath("state")/colorscheme and
--     restored on the next start.
--
-- tokyonight / catppuccin plugins themselves come from LazyVim; only options
-- go here. Selected-buffer colors for bufferline are handled by `overrides`.

local state_file = vim.fn.stdpath("state") .. "/colorscheme"
local default_scheme = "tokyonight"

local function read_saved()
  local f = io.open(state_file, "r")
  if not f then
    return default_scheme
  end
  local name = vim.trim(f:read("*a") or "")
  f:close()
  return name ~= "" and name or default_scheme
end

local function save(name)
  local f = io.open(state_file, "w")
  if f then
    f:write(name)
    f:close()
  end
end

-- Per-theme tweaks, applied after every :colorscheme.
-- key = prefix of vim.g.colors_name (e.g. "kanagawa" matches kanagawa-wave).
local accent = "#ff9e64"
local function bufferline_selected(bg)
  return function()
    bg = bg or vim.api.nvim_get_hl(0, { name = "Normal", link = false }).bg
    vim.api.nvim_set_hl(0, "BufferLineBufferSelected", { fg = accent, bg = bg, bold = true })
    vim.api.nvim_set_hl(0, "BufferLineIndicatorSelected", { fg = accent, bg = bg })
    vim.api.nvim_set_hl(0, "BufferLineModifiedSelected", { fg = "#f7768e", bg = bg })
  end
end

local overrides = {
  tokyonight = bufferline_selected("#1f2335"),
  catppuccin = bufferline_selected(),
  kanagawa = bufferline_selected(),
}

vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("user_colorscheme", { clear = true }),
  callback = function(ev)
    local name = ev.match
    save(name)
    for prefix, fn in pairs(overrides) do
      if name:find("^" .. prefix) then
        -- run after bufferline's own ColorScheme handler
        vim.schedule(fn)
        break
      end
    end
  end,
})

return {
  { "LazyVim/LazyVim", opts = { colorscheme = read_saved() } },

  { "rebelot/kanagawa.nvim", lazy = true },

  {
    "folke/tokyonight.nvim",
    opts = {
      on_colors = function(colors)
        -- 可選：如果你想改 palette
      end,
      on_highlights = function(hl, c)
        --  Visual
        hl.Visual = { bg = "#3d59a1" }

        --  Illuminate
        hl.IlluminatedWordText = { bg = "#545c8c", underline = true }
        hl.IlluminatedWordRead = { bg = "#545c8c", underline = true }
        hl.IlluminatedWordWrite = { bg = "#545c8c", underline = true }
        hl.WinSeparator = {
          fg = "#ff9e64",
          bg = "NONE",
          -- bold = true,
        }

        -- Diff & GitSigns：提高新增（綠底）、修改（藍底）、刪除（紅底）的辨識度
        hl.DiffAdd = { bg = "#1e4933" }
        hl.DiffChange = { bg = "#253b6e" }
        hl.DiffDelete = { bg = "#522839" }
        hl.DiffText = { bg = "#3b5998", bold = true }

        hl.GitSignsAdd = { fg = "#4fd6be", bold = true }
        hl.GitSignsChange = { fg = "#7aa2f7", bold = true }
        hl.GitSignsDelete = { fg = "#f7768e", bold = true }

        hl.GitSignsAddNr = { fg = "#4fd6be", bold = true }
        hl.GitSignsChangeNr = { fg = "#7aa2f7", bold = true }
        hl.GitSignsDeleteNr = { fg = "#f7768e", bold = true }

        hl.GitSignsAddLn = { bg = "#1e4933" }
        hl.GitSignsChangeLn = { bg = "#253b6e" }
        hl.GitSignsDeleteVirtLn = { bg = "#522839" }
      end,
    },
  },
}
