return {
  "MeanderingProgrammer/render-markdown.nvim",
  dependencies = { "nvim-treesitter/nvim-treesitter", "nvim-tree/nvim-web-devicons" },
  ft = { "markdown" },
  opts = {
    code = {
      -- the default "hide" conceals the ``` fence lines, and snacks.image
      -- anchors inline mermaid/math images as virtual lines under the closing
      -- fence, so they were concealed along with it
      border = "thin",
      -- snacks.image overlays the rendered diagram onto the block starting at
      -- the ```mermaid line; the language label drawn there covered its top row
      disable = { "mermaid" },
    },
  },
  keys = {
    { "<leader>mr", "<CMD>RenderMarkdown toggle<CR>", ft = "markdown", desc = "Toggle markdown render" },
  },
}
