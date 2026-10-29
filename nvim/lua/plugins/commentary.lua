return {
    "numToStr/Comment.nvim",
    config = function()
        -- Neovim 0.12+ changed vim.treesitter.get_parser() to return (nil, err)
        -- instead of throwing when no parser is installed, causing Comment.nvim's
        -- ft.calculate() to index a nil parser and print "[Comment.nvim] nil".
        local ft = require("Comment.ft")
        ft.calculate = function(ctx)
            local ok, parser = pcall(vim.treesitter.get_parser, vim.api.nvim_get_current_buf())
            if not ok or not parser then
                return ft.get(vim.bo.filetype, ctx.ctype)
            end
            local lang = ft.contains(parser, {
                ctx.range.srow - 1,
                ctx.range.scol,
                ctx.range.erow - 1,
                ctx.range.ecol,
            }):lang()
            return ft.get(lang, ctx.ctype) or ft.get(vim.bo.filetype, ctx.ctype)
        end

        require("Comment").setup({
            toggler = {
                line = "<Leader>c", -- Normal 模式，註解目前行
            },
            opleader = {
                line = "<Leader>c", -- Visual 模式用 gc 選取區塊
            },
        })
    end,
    lazy = false, -- 如果你希望立即生效可以設 false
}
