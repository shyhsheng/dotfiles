return {
  "stevearc/aerial.nvim",
  opts = {
    -- 在大綱視窗上下移動時，主程式碼視窗自動跳轉到該 symbol
    autojump = true,

    -- 關閉大綱視窗後是否自動關閉（視習慣保留預設 false）
    close_on_select = false,

    -- 預設視窗寬度與位置
    layout = {
      default_direction = "prefer_right",
      min_width = 28,
    },

    -- 進階過濾：只顯示常見結構（可依需要刪除此區塊以顯示全部）
    filter_kind = {
      "Class",
      "Constructor",
      "Enum",
      "Function",
      "Interface",
      "Module",
      "Method",
      "Struct",
    },
  },
  -- keys = {
  --   { "<leader>cs", "<cmd>AerialToggle!<cr>", desc = "Aerial (Symbols)" },
  -- },
}

