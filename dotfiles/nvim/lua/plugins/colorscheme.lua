-- Modus Vivendi Tinted via miikanissi/modus-themes.nvim. Pinning the style and
-- variant keeps dark mode fixed regardless of background; transparent lets the
-- kitty background show through.
return {
  {
    "miikanissi/modus-themes.nvim",
    lazy = false,
    priority = 1000,
    opts = {
      style = "modus_vivendi",
      variants = {
        modus_vivendi = "tinted",
      },
      transparent = true,
    },
  },
  {
    "LazyVim/LazyVim",
    opts = {
      colorscheme = "modus_vivendi",
    },
  },
}
