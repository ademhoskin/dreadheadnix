-- Discord Rich Presence (vyfor/cord.nvim).
--
-- Cord starts itself with defaults and needs no Discord application: the
-- `lazyvim` client id selects the icon/asset set it already ships. Only the
-- deviations are set here.
--
-- Presence is cosmetic and must never get in the way: log_level stays at OFF
-- (the default) so a missing Discord socket is silent, and nothing here hooks
-- into editing. If Discord is not running the plugin simply has nothing to
-- talk to.
return {
  "vyfor/cord.nvim",
  opts = {
    editor = {
      -- The `neovim` client id, not `lazyvim`: Discord shows the name of the
      -- application the id belongs to, so this is what makes the presence read
      -- "Neovim" instead of "LazyVim". LazyVim is still the config; only the
      -- advertised app name and icon change.
      client = "neovim",
      tooltip = "NixOS · LazyVim",
    },
    display = {
      -- Same family as the colorscheme; cord's icon packs are fixed, so this
      -- picks the closest one rather than trying to match the exact palette.
      theme = "catppuccin",
      flavor = "dark",
      view = "full",
    },
  },
}
