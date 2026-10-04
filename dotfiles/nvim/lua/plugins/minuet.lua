-- DeepSeek AI completion via Minuet
-- Needs: DEEPSEEK_API_KEY env var (get one at platform.deepseek.com)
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
      -- inline ghost-text suggestions, supermaven-style
      virtualtext = {
        auto_trigger_ft = { "*" },
        keymap = {
          accept = "<Tab>",
          accept_line = "<A-y>",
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
    },
  },
}
