-- VS Code Dark+, matching the palette in dotfiles/alacritty and tmux.
--
-- vscode.nvim's dark background is #1F1F1F; alacritty and tmux use #1E1E1E.
-- One channel apart is invisible at these sizes, and keeping the plugin's own
-- scheme is less brittle than patching its highlight groups after load.
return {
  {
    "Mofiqul/vscode.nvim",
    lazy = false,
    priority = 1000,
    opts = {
      style = "dark",
      transparent = false,
      italic_comments = true,
      italic_inlayhints = true,
      terminal_colors = true,
    },
  },
  {
    "LazyVim/LazyVim",
    opts = {
      colorscheme = "vscode",
    },
  },
}
