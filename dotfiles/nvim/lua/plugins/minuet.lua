-- DeepSeek AI completion via Minuet, on the direct API key.
-- Uses $DEEPSEEK_API_KEY, else /run/secrets/deepseek_api_key (sops-nix; see
-- home-manager/home.nix), else the key jcode already stores in its config dir.
local secret_file = "/run/secrets/deepseek_api_key"
local jcode_env_file = vim.fn.expand("~/.config/jcode/deepseek.env")

---@return string?
local function read_key(path)
  if vim.fn.filereadable(path) == 0 then
    return nil
  end
  local ok, lines = pcall(vim.fn.readfile, path)
  if not ok then
    return nil
  end
  for _, line in ipairs(lines) do
    local key = vim.trim((line:gsub("^DEEPSEEK_API_KEY=", "")))
    if key ~= "" and key ~= line then
      return key
    end
  end
  local first = vim.trim(lines[1] or "")
  return first ~= "" and first or nil
end

---@return string?
local function deepseek_api_key()
  local env = vim.env.DEEPSEEK_API_KEY
  if env and env ~= "" then
    return env
  end
  return read_key(secret_file) or read_key(jcode_env_file)
end

return {
  {
    "milanglacier/minuet-ai.nvim",
    lazy = false, -- must load at startup so the blink source registers
    main = "minuet", -- dir name is minuet-ai.nvim, so lazy can't derive the module
    opts = {
      provider = "openai_compatible",
      provider_options = {
        openai_compatible = {
          name = "DeepSeek",
          api_key = deepseek_api_key,
          model = "deepseek-flash",
          end_point = "https://api.deepseek.com/v1/chat/completions",
          stream = true,
          optional = {
            max_tokens = 256,
            -- Thinking mode fixes top_p to the 0.95-1.0 range for deepseek-flash.
            top_p = 0.95,
            -- Flash thinks at high effort by default; autocomplete wants low.
            reasoning_effort = "low",
            thinking = { type = "enabled" },
          },
        },
      },
      -- Inline ghost-text suggestions, supermaven-style. <Tab> is deliberately
      -- NOT the accept key: it belongs to LazyVim/blink for snippet jumps and
      -- indentation. Minuet has no word-level accept, so <A-w> is not bound —
      -- the finest granularity it exposes is one line.
      virtualtext = {
        auto_trigger_ft = { "*" },
        keymap = {
          accept = "<S-Tab>",
          accept_line = "<A-y>",
          accept_n_lines = "<A-z>",
          next = "<A-n>",
          prev = "<A-p>",
          dismiss = "<A-e>",
        },
      },
    },
  },
  {
    -- register minuet as a blink.cmp source
    "saghen/blink.cmp",
    optional = true,
    -- LazyVim lists "sources.default" in blink's opts_extend, so this list is
    -- appended to LazyVim's own sources instead of replacing it. Only "minuet"
    -- belongs here; listing "lsp", "path", ... again just duplicates entries
    -- (blink deduplicates before use, but the config would be lying).
    opts = {
      sources = {
        default = { "minuet" },
        providers = {
          minuet = {
            name = "minuet",
            module = "minuet.blink",
            async = true,
            timeout_ms = 3000,
            score_offset = 50,
          },
        },
      },
      completion = {
        trigger = {
          prefetch_on_insert = false,
        },
      },
      -- blink installs buffer-local insert-mode mappings on InsertEnter, which
      -- overwrites minuet's global <S-Tab>. Fall back to the key itself when
      -- blink has nothing to accept, so minuet still sees it.
      keymap = {
        ["<S-Tab>"] = {
          function(cmp)
            -- is_menu_visible(), not is_visible(): the latter is also true
            -- when only minuet's ghost text is showing, and cmp.accept()
            -- would then try to accept a menu item that does not exist.
            if cmp.is_menu_visible() then
              return cmp.accept()
            end
            return false
          end,
          "snippet_backward",
          "fallback",
        },
      },
    },
  },
}
