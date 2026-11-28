-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- Or remove existing autocmds by their group name (which is prefixed with `lazyvim_` for the defaults)
-- e.g. vim.api.nvim_del_augroup_by_name("lazyvim_wrap_spell")

-- Reload files that changed on disk.
--
-- Neovim does not watch the filesystem. A buffer edited outside this session --
-- a git checkout, a formatter, a build step, another editor -- silently goes
-- stale, and the next :w overwrites the newer file with the older buffer.
-- `checktime` compares each buffer's mtime against disk and reloads the ones
-- that moved.
--
-- The trigger set is the whole point, not boilerplate:
--
--   FocusGained  you tabbed back to the terminal. The common case, and the one
--                that catches "I ran a formatter in another pane".
--   TermClose    a :terminal job finished, so it may have written files.
--   TermLeave    you left terminal mode.
--   CursorHold   catches edits made by something running in the background -- a
--                watcher, a build, an agent -- while you sit still in a buffer.
--
-- BufEnter is deliberately ABSENT. It fires on every buffer switch, so a stale
-- buffer holding unsaved changes raises "[O]k to reload?" on every jump, which
-- is more disruptive than the staleness it would fix. If you want it, add it --
-- but expect the prompts.
--
-- Note checktime only RELOADS clean buffers. If you have unsaved changes and
-- the file moved underneath you, Neovim asks instead of discarding your work,
-- which is the correct default.
vim.opt.autoread = true

-- Poll: autocmds can miss a change while idle (headless panes never fire
-- FocusGained). A bare uv timer handle is unreferenced once this module returns,
-- so luv collects it; deferring recursively keeps the timer alive via the callback.
local function poll_checktime()
  vim.defer_fn(function()
    vim.cmd("silent! checktime")
    poll_checktime()
  end, 1000)
end
poll_checktime()

vim.api.nvim_create_autocmd({ "FocusGained", "TermClose", "TermLeave", "CursorHold" }, {
  group = vim.api.nvim_create_augroup("ReloadChangedFiles", { clear = true }),
  command = "checktime",
})
