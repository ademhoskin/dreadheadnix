-- Frutiger Zen: catppuccin mocha with the palette from dotfiles/alacritty and tmux.
--
-- The palette is applied through catppuccin's color_overrides so every
-- highlight group, integration, and terminal colour is derived from it. base,
-- mantle and crust are the layered backgrounds; surface0-2 are the raised
-- layers; overlay0 replaces the muted foreground.
return {
  {
    "catppuccin/nvim",
    name = "catppuccin",
    lazy = false,
    priority = 1000,
    opts = {
      flavour = "mocha",
      transparent_background = false,
      term_colors = true,
      styles = {
        comments = { "italic" },
      },
      color_overrides = {
        mocha = {
          base = "#06171c",
          mantle = "#04121a",
          crust = "#030d12",
          surface0 = "#0c2830",
          surface1 = "#123741",
          surface2 = "#1b4a55",
          text = "#e6f6f3",
          subtext1 = "#c3dcd9",
          subtext0 = "#a5c4c1",
          overlay0 = "#89aaa8",
          blue = "#6cc7f0",
          sapphire = "#7fe3d4",
          teal = "#7fe3d4",
          green = "#a9e5a0",
          yellow = "#f0e2a6",
          red = "#ff9aa8",
          mauve = "#9ad9d1",
          pink = "#f0c4c9",
        },
      },
    },
  },
  {
    "LazyVim/LazyVim",
    opts = {
      colorscheme = "catppuccin",
    },
  },
}
