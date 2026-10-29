return {
  {
    "lewis6991/gitsigns.nvim",
    opts = function(_, opts)
      -- 開啟行號高亮（新增行號變亮綠、修改變亮藍、刪除變亮紅）
      opts.numhl = true

      -- 記住 LazyVim 原本的設定
      local default_on_attach = opts.on_attach

      opts.on_attach = function(bufnr)
        -- 1. 先載入 LazyVim 原本的所有預設按鍵
        if default_on_attach then
          default_on_attach(bufnr)
        end

        -- 2. 覆寫 ]h 與 [h：
        --    - 平常移動時自動彈出浮動預覽 ({ preview = true })
        --    - 若已開啟「全部 Hunk 展開模式 (unified)」，則只跳轉不重複彈出浮動視窗
        local gs = package.loaded.gitsigns
        local unified = require("gitsigns.unified")

        vim.keymap.set("n", "]h", function()
          if vim.wo.diff then
            vim.cmd.normal({ "]c", bang = true })
          else
            gs.nav_hunk("next", { preview = not unified.is_active(bufnr) })
          end
        end, { buffer = bufnr, desc = "Next Hunk" })

        vim.keymap.set("n", "[h", function()
          if vim.wo.diff then
            vim.cmd.normal({ "[c", bang = true })
          else
            gs.nav_hunk("prev", { preview = not unified.is_active(bufnr) })
          end
        end, { buffer = bufnr, desc = "Prev Hunk" })

        -- 3. 一次 Toggle 整份檔案的所有 Hunks（Inline 展開所有刪改 + 整行底色 + 字元差異高亮）
        vim.keymap.set("n", "<leader>ght", function()
          local is_open = unified.is_active(bufnr)
          gs.diffthis(nil, { unified = true })
          gs.toggle_linehl(not is_open)
          gs.toggle_word_diff(not is_open)
        end, { buffer = bufnr, desc = "Toggle All Hunks Inline" })

        -- 4. Reset Hunk / Reset Buffer（支援 Normal 整塊還原 & Visual 選取局部行還原）
        vim.keymap.set({ "n", "x" }, "<leader>ghr", ":Gitsigns reset_hunk<CR>", { buffer = bufnr, silent = true, desc = "Reset Hunk" })
        vim.keymap.set("n", "<leader>ghR", gs.reset_buffer, { buffer = bufnr, desc = "Reset Buffer" })
      end
    end,
  }
}
