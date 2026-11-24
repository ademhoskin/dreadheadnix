return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        -- run the Nix binary; Mason's copy would shadow it on PATH
        asm_lsp = { mason = false },
      },
    },
  },
}
