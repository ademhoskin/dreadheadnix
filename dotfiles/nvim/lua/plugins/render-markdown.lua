return {
  "MeanderingProgrammer/render-markdown.nvim",
  ft = { "markdown" },
  dependencies = {
    "nvim-treesitter/nvim-treesitter",
    "nvim-mini/mini.icons",
  },
  opts = {
    preset = "lazy",
    -- preset lazy disables checkboxes and heading icons/signs; re-enable
    checkbox = { enabled = true },
    heading = {
      sign = true,
      icons = { "󰲡 ", "󰲣 ", "󰲥 ", "󰲧 ", "󰲩 ", "󰲫 " },
    },
    -- keep org buffers to orgmode
    file_types = { "markdown" },
    latex = {
      enabled = true,
      converter = { "utftex", "latex2text" },
    },
  },
}
