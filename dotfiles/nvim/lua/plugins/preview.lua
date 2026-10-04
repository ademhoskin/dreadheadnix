return {
  {
    "itaranto/preview.nvim",
    -- GitLab source: https://gitlab.com/itaranto/preview.nvim
    url = "https://gitlab.com/itaranto/preview.nvim.git",
    version = "*",
    cmd = { "PreviewFile" },
    ft = { "plantuml", "puml" },
    config = function()
      require("preview").setup({
        previewers_by_ft = {
          plantuml = {
            name = "plantuml_png",
            renderer = {
              type = "imv",
              opts = { ext = "png" },
            },
          },
        },
        render_on_write = true,
      })
    end,
  },
}
