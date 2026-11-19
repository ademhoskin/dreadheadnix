-- Vaporwave: catppuccin mocha with the palette from dotfiles/alacritty,
-- tmux, bottom and p10k.zsh.
--
-- The palette is applied through catppuccin's color_overrides so every
-- highlight group, integration, and terminal colour is derived from it. base,
-- mantle and crust are the layered backgrounds; surface0-2 are the raised
-- layers; overlay0 replaces the muted foreground.
--
--   base #07030d  mantle #05020a  crust #030106
--   surface0 #140a1e  surface1 #241236  surface2 #33194d
--   text #f6ecf8  muted #a78bb8
--   violet #b967ff  magenta #ff4fa3  orange #ff7a2d  amber #ffd27a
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
          base = "#07030d",
          mantle = "#05020a",
          crust = "#030106",
          surface0 = "#140a1e",
          surface1 = "#241236",
          surface2 = "#33194d",
          text = "#f6ecf8",
          subtext1 = "#dcc9e6",
          subtext0 = "#c6acd4",
          overlay0 = "#a78bb8",
          blue = "#8f7bff",
          sapphire = "#b967ff",
          teal = "#6fe3e1",
          green = "#7ee2a8",
          yellow = "#ffd27a",
          red = "#ff6b81",
          peach = "#ff7a2d",
          mauve = "#b967ff",
          pink = "#ff4fa3",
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
