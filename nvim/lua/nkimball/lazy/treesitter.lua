return {
  "nvim-treesitter/nvim-treesitter",
  branch = "main",
  lazy = false, -- the main branch does not support lazy-loading
  build = ":TSUpdate",
  config = function()
    -- nvim-treesitter shells out to the tree-sitter CLI to build parsers.
    -- Neovim launched without a login shell (a desktop entry, or a tmux
    -- server predating the PATH change) misses these, and the build fails
    -- with: Error during "tree-sitter build": ENOENT ... 'tree-sitter'
    for _, dir in ipairs({
      vim.fn.expand("~/.local/bin"), -- install.sh puts it here on Linux
      "/opt/homebrew/bin",           -- brew on Apple silicon
      "/usr/local/bin",              -- brew on Intel
    }) do
      if vim.fn.isdirectory(dir) == 1 and not (":" .. vim.env.PATH .. ":"):find(":" .. dir .. ":", 1, true) then
        vim.env.PATH = dir .. ":" .. vim.env.PATH
      end
    end

    local ts = require("nvim-treesitter")

    ts.setup()

    -- installed up front; no-op once the parsers are present
    -- latex/typst/markdown back snacks.image math + document rendering
    ts.install({
      "c", "lua", "vim", "vimdoc", "python", "rust",
      "markdown", "markdown_inline", "latex", "typst",
    })

    -- the main branch ships no `highlight`/`indent` options: both are enabled
    -- per-buffer against Neovim's built-in treesitter runtime.
    local function enable(buf, lang)
      if not vim.api.nvim_buf_is_valid(buf) then
        return
      end
      if not pcall(vim.treesitter.start, buf, lang) then
        return
      end
      vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end

    vim.api.nvim_create_autocmd("FileType", {
      callback = function(ev)
        local lang = vim.treesitter.language.get_lang(ev.match)
        if not lang then
          return
        end

        if vim.tbl_contains(ts.get_installed(), lang) then
          enable(ev.buf, lang)
        elseif vim.tbl_contains(ts.get_available(), lang) then
          -- auto_install: fetch on demand, then turn it on
          ts.install(lang):await(function()
            vim.schedule(function()
              enable(ev.buf, lang)
            end)
          end)
        end
      end,
    })
  end,
}
