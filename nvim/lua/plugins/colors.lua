return {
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
