return {
  "lervag/vimtex",
  lazy = false,
  config = function()
    vim.g.vimtex_view_method = "skim"
    vim.g.vimtex_compiler_method = "latexmk"
    vim.g.vimtex_view_skim_activate = 1
    -- cmp integration: add vimtex source when lsp is loaded
    local ok, cmp = pcall(require, "cmp")
    if ok then
      cmp.setup.filetype({ "tex", "latex" }, {
        sources = cmp.config.sources({
          { name = "omni" },
          { name = "nvim_lsp" },
          { name = "luasnip", keyword_length = 2 },
          { name = "buffer",  keyword_length = 3 },
        }),
      })
    end
  end,
}
