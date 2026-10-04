-- LSP lifecycle commands.
--
-- Neovim does NOT ship :LspInfo / :LspStart / :LspStop / :LspRestart. Those
-- came from nvim-lspconfig and were removed once nvim 0.11 introduced
-- vim.lsp.config / vim.lsp.enable. :LspInfo's official replacement is
-- `:checkhealth lsp`; the others have no replacement at all.
--
-- Verified on this build (nvim 0.12.5, headless):
--     vim.fn.exists(":LspRestart") == 0   -- and the same for the other three
--
-- Defining them here also repairs LazyVim's own <leader>cl keymap, which is
-- bound to <cmd>LspInfo<cr> and has therefore been failing silently.
--
-- ---------------------------------------------------------------------------
-- WHY RESTART IS SUBTLER THAN IT LOOKS
-- ---------------------------------------------------------------------------
-- client:stop() kills the process, but NOTHING respawns the server on its
-- own. A new one starts only when the FileType autocmd fires again -- on
-- :edit, on opening another file of that type, or via vim.lsp.enable(),
-- which runs `doautoall nvim.lsp.enable FileType`.
--
-- Two traps, both silent:
--
--   1. lsp_enable_callback() consults lsp.start(), which REUSES an existing
--      matching client. If you did not stop it first, the "restart" finds
--      the old client and spawns nothing. It looks like it worked.
--
--   2. client:stop() returns immediately; the client stays in
--      get_clients() until the OS process actually exits. Re-trigger
--      FileType in the same tick and trap 1 fires anyway.
--
-- (2) is why a fixed sleep appears in most restart snippets. A sleep is a
-- guess about how long a process takes to die; polling get_clients() until
-- it is genuinely empty is a fact. That is what wait_gone() below does.
--
-- Restarting is still not always enough: clangd keeps a background index on
-- disk under <root>/.cache/clangd, which survives the process. New flags,
-- stale index. Wiping it is a separate, per-server concern -- see the
-- ClangdReset command in lua/plugins/clangd.lua.

local M = {}

--- @param msg string
--- @param level? integer
local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "lsp" })
end

--- Active clients, optionally filtered to one server name.
--- @param name? string
local function clients(name)
  --- @type vim.lsp.Client[] | vim.lsp.get_clients.Filter
  return vim.lsp.get_clients(name and { name = name } or {})
end

--- Poll until no client in `names` remains, then call `cb`.
---
--- This is the honest replacement for `vim.defer_fn(fn, 300)`: instead of
--- guessing how long a process takes to die, ask Neovim. Bounded at ~2s so a
--- wedged server cannot hang the editor.
--- @param names table<string, boolean>
--- @param cb fun()
--- @param tries? integer
local function wait_gone(names, cb, tries)
  tries = tries or 0
  for _, c in ipairs(vim.lsp.get_clients()) do
    if names[c.name] then
      if tries >= 100 then
        notify("timed out waiting for exit: " .. c.name, vim.log.levels.WARN)
        return cb()
      end
      return vim.defer_fn(function()
        wait_gone(names, cb, tries + 1)
      end, 20)
    end
  end
  cb()
end

--- @param name? string
function M.info(name)
  local cs = clients(name)
  if #cs == 0 then
    return notify("no active LSP clients")
  end
  local lines = {}
  for _, c in ipairs(cs) do
    lines[#lines + 1] = string.format(
      "%-18s id=%-4d root=%s",
      c.name,
      c.id,
      c.config.root_dir or "-"
    )
  end
  table.sort(lines)
  notify(table.concat(lines, "\n"))
end

--- @param name? string
function M.stop(name)
  local cs = clients(name)
  if #cs == 0 then
    return notify("no active client" .. (name and (": " .. name) or "s"), vim.log.levels.WARN)
  end
  for _, c in ipairs(cs) do
    c:stop()
  end

  local names = {}
  for _, c in ipairs(cs) do
    names[c.name] = true
  end
  wait_gone(names, function()
    notify("stopped: " .. table.concat(vim.tbl_keys(names), ", "))
  end)
end

--- Stop, wait for the processes to actually exit, then let the FileType
--- autocmd respawn them. `force` skips waiting on in-flight requests.
--- @param name? string
--- @param force? boolean
function M.restart(name, force)
  local cs = clients(name)
  if #cs == 0 then
    return notify("no active client" .. (name and (": " .. name) or "s"), vim.log.levels.WARN)
  end

  local names = {}
  for _, c in ipairs(cs) do
    names[c.name] = true
    c:stop(force)
  end

  -- Only now is it safe to re-trigger FileType: the clients are gone, so
  -- lsp.start() cannot reuse a dying one. vim.lsp.enable() is what re-fires
  -- the autocmd -- the servers are already in _enabled_configs, so this is
  -- purely a re-trigger, not a re-registration.
  wait_gone(names, function()
    vim.cmd("silent! edit")
    for n in pairs(names) do
      pcall(vim.lsp.enable, n)
    end
    notify("restarted: " .. table.concat(vim.tbl_keys(names), ", "))
  end)
end

--- Enable and start a server by name.
--- @param name? string
function M.start(name)
  if not name or name == "" then
    return notify("usage: :LspStart <server>", vim.log.levels.ERROR)
  end
  vim.lsp.enable(name)
  vim.cmd("silent! edit")
  notify("enabled: " .. name)
end

local function opt_name(args)
  return args.args ~= "" and args.args or nil
end

vim.api.nvim_create_user_command("LspInfo", function(a)
  M.info(opt_name(a))
end, { nargs = "?", desc = "Show active LSP clients" })

vim.api.nvim_create_user_command("LspStop", function(a)
  M.stop(opt_name(a))
end, { nargs = "?", desc = "Stop LSP clients" })

vim.api.nvim_create_user_command("LspRestart", function(a)
  M.restart(opt_name(a))
end, { nargs = "?", desc = "Restart LSP clients (keep on-disk index)" })

vim.api.nvim_create_user_command("LspStart", function(a)
  M.start(a.args)
end, { nargs = "?", desc = "Enable and start an LSP server" })

return M
