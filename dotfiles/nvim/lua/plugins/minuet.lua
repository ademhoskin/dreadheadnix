-- OpenRouter AI completion via Minuet.
-- Uses $OPENROUTER_API_KEY, else reads /run/secrets/openrouter_api_key
-- directly (sops-nix; see home-manager/home.nix).
local key_file = "/run/secrets/openrouter_api_key"

---@return string?
local function openrouter_api_key()
  local env = vim.env.OPENROUTER_API_KEY
  if env and env ~= "" then
    return env
  end
  if vim.fn.filereadable(key_file) == 0 then
    return nil
  end
  local ok, lines = pcall(vim.fn.readfile, key_file)
  if not ok then
    return nil
  end
  local key = vim.trim(lines[1] or "")
  return key ~= "" and key or nil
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
          name = "Openrouter",
          api_key = openrouter_api_key,
          model = "deepseek/deepseek-v4.1-flash-1017",
          end_point = "https://openrouter.ai/api/v1/chat/completions",
          stream = true,
          optional = {
            max_tokens = 256,
            top_p = 0.9,
            provider = { sort = "throughput" },
            -- V4.1 Flash thinks by default; that costs first-token latency.
            reasoning = { effort = "none" },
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
