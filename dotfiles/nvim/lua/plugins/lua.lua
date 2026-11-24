-- Lua tooling for editing this Neovim config.
--
-- Two separate mechanisms fix "undefined global" here, and it is worth not
-- confusing them:
--
--   lazydev.nvim  injects REAL type definitions into lua_ls. The global
--                 becomes *known* -- you get completion, hover and go-to
--                 definition on `Snacks.picker()`.
--
--   Lua.diagnostics.globals
--                 only MUTES the warning. The global stays unknown; you have
--                 merely stopped being told about it.
--
-- Reach for lazydev first. The globals list below is a backstop for names
-- that ship no type definitions -- suppressing a diagnostic you could have
-- actually fixed is how a config fills up with silenced warnings nobody
-- understands.

return {
  {
    "folke/lazydev.nvim",
    ft = "lua",
    opts = {
      library = {
        { path = "${3rd}/luv/library", words = { "vim%.uv" } },

        -- LazyVim's own runtime + its deprecated `Utils` alias.
        { path = "LazyVim", words = { "LazyVim", "Utils" } },

        { path = "snacks.nvim", words = { "Snacks" } },

        -- LazyVim ships this entry as `words = { "LazyVim" }`, which the
        -- LazyVim entry above already covers. So lazy.nvim's library was
        -- never actually injected into lua_ls, and `Lazy` was reported
        -- undefined. The word has to be `Lazy` for the entry to do anything.
        { path = "lazy.nvim", words = { "Lazy" } },

        { path = "nvim-lspconfig", words = { "lspconfig.settings" } },
      },
    },
  },

  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        lua_ls = {
          settings = {
            Lua = {
              diagnostics = {
                -- Backstop only. Anything lazydev can cover, let lazydev
                -- cover -- these are names with no shipped definitions.
                globals = { "Snacks", "LazyVim", "Lazy", "Utils" },
              },
            },
          },
        },
      },
    },
  },
}
