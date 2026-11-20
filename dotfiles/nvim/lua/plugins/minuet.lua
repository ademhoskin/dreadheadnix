-- DeepSeek AI completion via Minuet
-- Needs: DEEPSEEK_API_KEY env var (get one at platform.deepseek.com). zsh
-- sources it at shell start from ~/.config/deepseek/env (see the
-- zsh.initContent block in home-manager/home.nix); the repo is public, so the
-- key cannot live here or in home.sessionVariables.
-- Model: deepseek-flash (V4.1 Flash, released 2026-09-10). Replaces the old
-- deepseek-v4-pro pin — as of 2026-09-14 12:00 CST DeepSeek reroutes v4-pro
-- requests to V4.1 Flash anyway, and Flash is ~3x cheaper with a higher
-- concurrency cap (2500 vs 500). The API ID is `deepseek-flash`;
-- `deepseek-v4.1-flash` is rejected. Verified against /beta/completions.
return {
  {
    "milanglacier/minuet-ai.nvim",
    lazy = false, -- must load at startup so the blink source registers
    main = "minuet", -- dir name is minuet-ai.nvim, so lazy can't derive the module
    opts = {
      provider = "openai_fim_compatible",
      provider_options = {
        openai_fim_compatible = {
          name = "Deepseek",
          api_key = "DEEPSEEK_API_KEY",
          model = "deepseek-flash",
          end_point = "https://api.deepseek.com/beta/completions",
          stream = true,
          optional = {
            max_tokens = 256,
            stop = { "\n\n" },
            top_p = 0.9,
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
