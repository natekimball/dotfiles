return {
  "folke/snacks.nvim",
  -- snacks must load at startup: the notifier only intercepts vim.notify if
  -- it is already set up, and the image module hooks filetypes on load. With
  -- only `keys`, neither ran until <leader>lg was pressed.
  lazy = false,
  priority = 1000,
  init = function()
    -- inside tmux, snacks' XTVERSION query (\e[>q) is answered by tmux itself,
    -- so ghostty is never detected and images fall back to a cursor-hover float
    -- instead of rendering inline. Tell snacks the outer terminal explicitly.
    if vim.env.TMUX and not vim.env.SNACKS_GHOSTTY then
      local ok, out = pcall(vim.fn.system, { "tmux", "display-message", "-p", "#{client_termname}" })
      if ok and out:find("ghostty") then
        vim.env.SNACKS_GHOSTTY = "1"
      end
    end
  end,
  config = function(_, opts)
    require("snacks").setup(opts)
    -- snacks bug: when the cursor enters a concealed image block, the image is
    -- hidden by re-rendering its extmarks without virt_text/conceal, but the
    -- conceal_lines mark covering source lines past the image height is kept.
    -- Only the first rows plus the cursor line were visible while editing.
    local placement = require("snacks.image.placement")
    local render = placement._render
    placement._render = function(self, extmarks)
      if self.hidden then
        for _, e in ipairs(extmarks) do
          e.conceal_lines = nil
        end
      end
      return render(self, extmarks)
    end
  end,
  keys = {
    { "<leader>lg", function() Snacks.lazygit() end, desc = "Lazygit" },
  },
  opts = {
    lazygit = { enabled = true },
    -- routes vim.notify through snacks so plugin messages (mason installs,
    -- treesitter parser downloads) show as toasts instead of command-line
    -- output that forces a "Press ENTER" prompt
    notifier = { enabled = true },
    styles = {
      -- INFO: show top right of screen
      snacks_image = {
        relative = "editor",
        col = -1,
      },
    },
    ---@class snacks.image.Config
    ---@field enabled? boolean enable image viewer
    ---@field wo? vim.wo|{} options for windows showing the image
    ---@field bo? vim.bo|{} options for the image buffer
    ---@field formats? string[]
    --- Resolves a reference to an image with src in a file (currently markdown only).
    --- Return the absolute path or url to the image.
    --- When `nil`, the path is resolved relative to the file.
    ---@field resolve? fun(file: string, src: string): string?
    ---@field convert? snacks.image.convert.Config   },
    image = {
      formats = {
        "png",
        "jpg",
        "jpeg",
        "gif",
        "bmp",
        "webp",
        "tiff",
        "heic",
        "avif",
        "mp4",
        "mov",
        "avi",
        "mkv",
        "webm",
        "pdf",
        "icns",
      },
      force = false, -- try displaying the image, even if the terminal does not support it
      doc = {
        -- enable image viewer for documents
        -- a treesitter parser must be available for the enabled languages.
        enabled = true,
        -- render the image inline in the buffer
        -- if your env doesn't support unicode placeholders, this will be disabled
        -- takes precedence over `opts.float` on supported terminals
        inline = true,
        -- render the image in a floating window
        -- only used if `opts.inline` is disabled
        float = true,
        max_width = 80,
        max_height = 40,
        -- Set to `true`, to conceal the image text when rendering inline.
        -- (experimental)
        ---@param lang string tree-sitter language
        ---@param type snacks.image.Type image type
        conceal = function(lang, type)
          -- replace math and mermaid source with the rendered image; the
          -- source reappears while the cursor is inside the block
          return type == "math" or type == "chart"
        end,
      },
      img_dirs = { "img", "images", "assets", "static", "public", "media", "attachments" },
      -- window options applied to windows displaying image buffers
      -- an image buffer is a buffer with `filetype=image`
      wo = {
        wrap = false,
        number = false,
        relativenumber = false,
        cursorcolumn = false,
        signcolumn = "no",
        foldcolumn = "0",
        list = false,
        spell = false,
        statuscolumn = "",
      },
      cache = vim.fn.stdpath("cache") .. "/snacks/image",
      debug = {
        request = false,
        convert = false,
        placement = false,
      },
      env = {},
      -- icons used to show where an inline image is located that is
      -- rendered below the text.
      icons = {
        math = "󰪚 ",
        chart = "󰄧 ",
        image = " ",
      },
      ---@class snacks.image.convert.Config
      convert = {
        notify = false, -- show a notification on error
        ---@type snacks.image.args
        mermaid = function()
          local theme = vim.o.background == "light" and "neutral" or "dark"
          return { "-i", "{src}", "-o", "{file}", "-b", "transparent", "-t", theme, "-s", "{scale}" }
        end,
        ---@type table<string,snacks.image.args>
        magick = {
          default = { "{src}[0]", "-scale", "1920x1080>" }, -- default for raster images
          vector = { "-density", 192, "{src}[{page}]" }, -- used by vector images like svg
          math = { "-density", 192, "{src}[{page}]", "-trim" },
          pdf = { "-density", 192, "{src}[{page}]", "-background", "white", "-alpha", "remove", "-trim" },
        },
      },
      math = {
        enabled = true, -- enable math expression rendering
        -- in the templates below, `${header}` comes from any section in your document,
        -- between a start/end header comment. Comment syntax is language-specific.
        -- * start comment: `// snacks: header start`
        -- * end comment:   `// snacks: header end`
        typst = {
          tpl = [[
            #set page(width: auto, height: auto, margin: (x: 2pt, y: 2pt))
            #show math.equation.where(block: false): set text(top-edge: "bounds", bottom-edge: "bounds")
            #set text(size: 12pt, fill: rgb("${color}"))
            ${header}
            ${content}]],
        },
        latex = {
          font_size = "Large", -- see https://www.sascha-frank.com/latex-font-size.html
          -- for latex documents, the doc packages are included automatically,
          -- but you can add more packages here. Useful for markdown documents.
          packages = { "amsmath", "amssymb", "amsfonts", "amscd", "mathtools" },
          tpl = [[
            \documentclass[preview,border=0pt,varwidth,12pt]{standalone}
            \usepackage{${packages}}
            \begin{document}
            ${header}
            { \${font_size} \selectfont
              \color[HTML]{${color}}
            ${content}}
            \end{document}]],
        },
      },
    },
  },
}
