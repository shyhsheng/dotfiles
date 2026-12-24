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

-- Per-theme palettes for line numbers (above / current / below) and bufferline
-- contrast, applied after every :colorscheme.
-- key = prefix of vim.g.colors_name (e.g. "kanagawa" matches kanagawa-wave).
local palettes = {
  tokyonight = {
    nr_above = "#7aa2f7",
    nr_current = "#ff9e64",
    nr_below = "#bb9af7",
    bl_fill = "#16161e",
    bl_bg = "#1e2233",
    bl_fg = "#737aa2",
    bl_sel_bg = "#3b4261",
    bl_sel_fg = "#ff9e64",
    bl_mod = "#f7768e",
  },
  catppuccin = {
    nr_above = "#89b4fa",
    nr_current = "#fab387",
    nr_below = "#cba6f7",
    bl_fill = "#11111b",
    bl_bg = "#181825",
    bl_fg = "#7f849c",
    bl_sel_bg = "#313244",
    bl_sel_fg = "#fab387",
    bl_mod = "#f38ba8",
  },
  kanagawa = {
    nr_above = "#7e9cd8",
    nr_current = "#ffa066",
    nr_below = "#957fb8",
    bl_fill = "#16161d",
    bl_bg = "#1f1f28",
    bl_fg = "#727169",
    bl_sel_bg = "#363646",
    bl_sel_fg = "#ffa066",
    bl_mod = "#e82424",
  },
}

local function apply_palette(p)
  -- Line numbers: distinct colors for above / current / below
  vim.api.nvim_set_hl(0, "LineNr", { fg = p.bl_fg })
  vim.api.nvim_set_hl(0, "LineNrAbove", { fg = p.nr_above })
  vim.api.nvim_set_hl(0, "LineNrBelow", { fg = p.nr_below })
  vim.api.nvim_set_hl(0, "CursorLineNr", { fg = p.nr_current, bold = true })

  -- Bufferline: clear contrast between bar fill, unselected tabs, and active tab
  vim.api.nvim_set_hl(0, "BufferLineFill", { fg = p.bl_fg, bg = p.bl_fill })
  vim.api.nvim_set_hl(0, "BufferLineBackground", { fg = p.bl_fg, bg = p.bl_bg })
  vim.api.nvim_set_hl(0, "BufferLineBufferVisible", { fg = p.bl_fg, bg = p.bl_bg })
  vim.api.nvim_set_hl(0, "BufferLineCloseButton", { fg = p.bl_fg, bg = p.bl_bg })
  vim.api.nvim_set_hl(0, "BufferLineCloseButtonVisible", { fg = p.bl_fg, bg = p.bl_bg })
  vim.api.nvim_set_hl(0, "BufferLineModified", { fg = p.bl_mod, bg = p.bl_bg })
  vim.api.nvim_set_hl(0, "BufferLineModifiedVisible", { fg = p.bl_mod, bg = p.bl_bg })
  vim.api.nvim_set_hl(0, "BufferLineSeparator", { fg = p.bl_fill, bg = p.bl_bg })
  vim.api.nvim_set_hl(0, "BufferLineSeparatorVisible", { fg = p.bl_fill, bg = p.bl_bg })

  -- Keep icon/selected groups on matching backgrounds so slant tabs have no seams
  for hl_name in pairs(vim.api.nvim_get_hl(0, {})) do
    if hl_name:match("^BufferLine.*Selected$") then
      local hl = vim.api.nvim_get_hl(0, { name = hl_name, link = false })
      hl.bg = p.bl_sel_bg
      vim.api.nvim_set_hl(0, hl_name, hl)
    elseif hl_name:match("^BufferLineDevIcon") then
      local hl = vim.api.nvim_get_hl(0, { name = hl_name, link = false })
      hl.bg = p.bl_bg
      vim.api.nvim_set_hl(0, hl_name, hl)
    end
  end
  vim.api.nvim_set_hl(0, "BufferLineBufferSelected", { fg = p.bl_sel_fg, bg = p.bl_sel_bg, bold = true })
  vim.api.nvim_set_hl(0, "BufferLineIndicatorSelected", { fg = p.bl_sel_fg, bg = p.bl_sel_bg })
  vim.api.nvim_set_hl(0, "BufferLineCloseButtonSelected", { fg = p.bl_sel_fg, bg = p.bl_sel_bg })
  vim.api.nvim_set_hl(0, "BufferLineModifiedSelected", { fg = p.bl_mod, bg = p.bl_sel_bg })
  vim.api.nvim_set_hl(0, "BufferLineSeparatorSelected", { fg = p.bl_fill, bg = p.bl_sel_bg })
end

local function apply_overrides(name)
  for prefix, p in pairs(palettes) do
    if name:find("^" .. prefix) then
      -- run after bufferline's own ColorScheme handler
      vim.schedule(function()
        apply_palette(p)
      end)
      break
    end
  end
end

local group = vim.api.nvim_create_augroup("user_colorscheme", { clear = true })
vim.api.nvim_create_autocmd("ColorScheme", {
  group = group,
  callback = function(ev)
    save(ev.match)
    apply_overrides(ev.match)
  end,
})
-- bufferline is lazy-loaded after the first colorscheme: re-apply once it exists
vim.api.nvim_create_autocmd("User", {
  group = group,
  pattern = "LazyLoad",
  callback = function(ev)
    if ev.data == "bufferline.nvim" and vim.g.colors_name then
      -- bufferline defines its highlight groups asynchronously after setup
      vim.defer_fn(function()
        apply_overrides(vim.g.colors_name)
      end, 100)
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
