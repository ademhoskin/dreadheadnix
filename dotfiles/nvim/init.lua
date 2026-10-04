-- bootstrap lazy.nvim, LazyVim and your plugins
require("config.lazy")

-- nvim does not ship the LSP lifecycle commands (:LspInfo/:LspStart/
-- :LspStop/:LspRestart); nvim-lspconfig removed them. Define them.
require("config.lsp")
