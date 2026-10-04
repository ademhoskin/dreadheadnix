-- clangd LSP controls.
--
-- Neovim 0.10/0.11 shipped :LspRestart, but this build does not define it (nor
-- :LspInfo / :LspStop / :LspStart — verified with vim.fn.exists() after an
-- explicit require("vim.lsp")). So the restart logic below is implemented
-- directly against vim.lsp.get_clients() rather than shelling out to a command
-- that may not be there.

local function clangd_roots()
  local roots = vim.lsp.buf.list_workspace_folders()
  if #roots == 0 then roots = { vim.fn.getcwd() } end
  return roots
end

--- Restart every clangd client.
--- @param wipe_index boolean Also delete clangd's on-disk background index.
---
--- Why wipe_index matters: clangd keeps a persistent background index in
--- .cache/clangd. A plain restart REUSES that index, so after you change
--- .clangd or CMakeLists.txt (and therefore compile_commands.json) you keep
--- getting answers computed from the old flags. That is exactly the failure
--- that makes "I restarted and it didn't help" happen. The hard reset is the
--- one that actually clears it.
local function restart_clangd(wipe_index)
  local clients = vim.lsp.get_clients({ name = "clangd" })
  local n = #clients

  for _, client in ipairs(clients) do
    client:stop(true) -- force: don't wait on in-flight requests
  end

  if wipe_index then
    for _, root in ipairs(clangd_roots()) do
      vim.fn.delete(root .. "/.cache/clangd", "rf")
    end
  end

  -- Let the clients actually tear down before re-triggering, otherwise the
  -- FileType autocmd can race the old client and reattach to a dying server.
  vim.defer_fn(function()
    vim.cmd("silent! edit")
    vim.notify(
      string.format("clangd: restarted %d client(s)%s", n, wipe_index and ", index wiped" or ""),
      vim.log.levels.INFO
    )
  end, 300)
end

vim.api.nvim_create_user_command("ClangdRestart", function()
  restart_clangd(false)
end, { desc = "Restart clangd (keeps background index)" })

vim.api.nvim_create_user_command("ClangdReset", function()
  restart_clangd(true)
end, { desc = "Restart clangd and wipe its background index" })

vim.api.nvim_create_user_command("ClangdLog", function()
  vim.cmd("edit " .. vim.lsp.get_log_path())
end, { desc = "Open the LSP log" })

return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        clangd = {
          -- clangd 21+ requires --function-arg-placeholders=<bool>, not bare flag
          -- LazyVim's default passes it bare which logs an error and is ignored
          mason = false, -- managed via system/mason, don't reinstall
        },
      },
    },
  },
  {
    "p00f/clangd_extensions.nvim",
    opts = {
      inlay_hints = {
        -- keep inlay hints, just fix the server args
      },
      server = {
        cmd = {
          "clangd",
          "--background-index",
          "--clang-tidy",
          "--header-insertion=iwyu",
          "--completion-style=detailed",
          "--function-arg-placeholders=true",
          "--fallback-style=llvm",
        },
      },
    },
    keys = {
      { "<leader>cR", "<cmd>ClangdRestart<cr>", desc = "Restart clangd" },
      { "<leader>cX", "<cmd>ClangdReset<cr>", desc = "Clangd hard reset (wipe index)" },
      { "<leader>cG", "<cmd>ClangdLog<cr>", desc = "clangd log" },
    },
  },
}
