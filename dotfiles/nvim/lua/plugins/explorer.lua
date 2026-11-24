return {
  "folke/snacks.nvim",
  opts = {
    image = {
      enabled = true,
      doc = { enabled = true, inline = true, float = true },
      -- math renders as unicode via render-markdown; avoids requiring TeX
      math = { enabled = false },
    },
    picker = {
      sources = {
        explorer = {
          -- width 0 and height 0 are full size in snacks layouts
          layout = { preset = "sidebar", layout = { width = 0, min_width = 0, position = "float" } },
        },
      },
    },
  },
}
