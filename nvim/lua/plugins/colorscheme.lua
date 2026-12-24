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

-- Per-theme palettes for line numbers (gutter + above / current / below) and
-- bufferline contrast, applied after every :colorscheme.
-- key = prefix of vim.g.colors_name (e.g. "kanagawa" matches kanagawa-wave).
local palettes = {
  tokyonight = {
    gutter_bg = "#1b1e2d",
    cursor_nr_bg = "#3d59a1",
    cursor_line_bg = "#323854",
    nr_above = "#7aa2f7",
    nr_current = "#ffc777",
    nr_below = "#bb9af7",
    bl_fill = "#16161e",
    bl_bg = "#1e2233",
    bl_fg = "#737aa2",
    bl_sel_bg = "#3b4261",
    bl_sel_fg = "#ff9e64",
    bl_mod = "#f7768e",
  },
  catppuccin = {
    gutter_bg = "#181825",
    cursor_nr_bg = "#45475a",
    cursor_line_bg = "#313244",
    nr_above = "#89b4fa",
    nr_current = "#f9e2af",
    nr_below = "#cba6f7",
    bl_fill = "#11111b",
    bl_bg = "#181825",
    bl_fg = "#7f849c",
    bl_sel_bg = "#313244",
    bl_sel_fg = "#fab387",
    bl_mod = "#f38ba8",
  },
  kanagawa = {
    gutter_bg = "#16161d",
    cursor_nr_bg = "#2d4f67",
    cursor_line_bg = "#2d2d3d",
    nr_above = "#7e9cd8",
    nr_current = "#e6c384",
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
  -- Line numbers & gutter: distinct background from editor + above/current/below colors
  vim.api.nvim_set_hl(0, "LineNr", { fg = p.bl_fg, bg = p.gutter_bg })
  vim.api.nvim_set_hl(0, "LineNrAbove", { fg = p.nr_above, bg = p.gutter_bg })
  vim.api.nvim_set_hl(0, "LineNrBelow", { fg = p.nr_below, bg = p.gutter_bg })
  vim.api.nvim_set_hl(0, "SignColumn", { bg = p.gutter_bg })
  vim.api.nvim_set_hl(0, "FoldColumn", { fg = p.bl_fg, bg = p.gutter_bg })
  vim.api.nvim_set_hl(0, "CursorLine", { bg = p.cursor_line_bg })
  vim.api.nvim_set_hl(0, "CursorLineNr", { fg = p.nr_current, bg = p.cursor_nr_bg, bold = true })
  vim.api.nvim_set_hl(0, "CursorLineSign", { bg = p.cursor_nr_bg })
  vim.api.nvim_set_hl(0, "CursorLineFold", { fg = p.nr_current, bg = p.cursor_nr_bg })

  -- Bufferline: update its own highlight config + reset icon cache so dynamically
  -- generated icon groups (MiniIcons / DevIcon) inherit the right tab backgrounds
  local ok_cfg, bl_cfg = pcall(require, "bufferline.config")
  local ok_hl, bl_hl = pcall(require, "bufferline.highlights")
  if ok_cfg and ok_hl and bl_cfg.highlights then
    local hls = bl_cfg.highlights
    local patch = {
      fill = { fg = p.bl_fg, bg = p.bl_fill },
      background = { fg = p.bl_fg, bg = p.bl_bg },
      buffer_visible = { fg = p.bl_fg, bg = p.bl_bg },
      close_button = { fg = p.bl_fg, bg = p.bl_bg },
      close_button_visible = { fg = p.bl_fg, bg = p.bl_bg },
      modified = { fg = p.bl_mod, bg = p.bl_bg },
      modified_visible = { fg = p.bl_mod, bg = p.bl_bg },
      separator = { fg = p.bl_fill, bg = p.bl_bg },
      separator_visible = { fg = p.bl_fill, bg = p.bl_bg },
      buffer_selected = { fg = p.bl_sel_fg, bg = p.bl_sel_bg, bold = true, italic = false },
      indicator_selected = { fg = p.bl_sel_fg, bg = p.bl_sel_bg },
      close_button_selected = { fg = p.bl_sel_fg, bg = p.bl_sel_bg },
      modified_selected = { fg = p.bl_mod, bg = p.bl_sel_bg },
      separator_selected = { fg = p.bl_fill, bg = p.bl_sel_bg },
    }
    for key, def in pairs(hls) do
      if type(def) == "table" then
        def.default = false
        if key:match("_selected$") then
          def.bg = p.bl_sel_bg
        elseif key:match("_visible$") then
          def.bg = p.bl_bg
        elseif key ~= "fill" and not key:match("^offset") then
          def.bg = p.bl_bg
        end
      end
    end
    for key, attrs in pairs(patch) do
      hls[key] = vim.tbl_extend("force", hls[key] or {}, attrs)
    end
    bl_hl.reset_icon_hl_cache()
    bl_hl.set_all(bl_cfg)
    vim.cmd("redrawtabline")
  end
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
