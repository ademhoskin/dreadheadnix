-- VS Code Dark Modern via Mofiqul/vscode.nvim. The plugin's only dark style
-- is `style = "dark"` (its palette follows Dark+, which Dark Modern inherits);
-- terminal_colors keeps :terminal on the kitty palette.
return {
  {
    "Mofiqul/vscode.nvim",
    lazy = false,
    priority = 1000,
    opts = {
      style = "dark",
      transparent = true,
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
