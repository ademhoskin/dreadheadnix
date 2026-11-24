-- Three language servers that silently fail on this machine, and why.
--
-- LazyVim prepends ~/.local/share/nvim/mason/bin to PATH, so Mason's copies
-- win even when a working Nix package is installed. Both .NET servers then
-- break in ways Neovim only reports as "client quit":
--
--   mason csharp-ls   framework-dependent apphost. It looks for DOTNET_ROOT or
--                     /usr/share/dotnet and finds neither (NixOS has no
--                     /usr/share/dotnet), so it exits 131 before the LSP
--                     handshake.
--
--   mason marksman    self-contained, but its process inherits no ICU search
--                     path, and .NET FailFasts with "Couldn't find a valid ICU
--                     package". The Nix wrapper injects the right libicu; the
--                     Mason binary cannot.
--
--   ocamllsp          perfectly fine, but LazyVim has no lang.ocaml extra, so
--                     nothing ever registers it.
--
-- Fixes: run the Nix-packaged marksman and ocamllsp directly (their wrappers
-- carry the runtime and ICU), and run Mason's csharp-ls against a GC-rooted
-- .NET 11 SDK. The SDK lives outside the store profile so it survives
-- `nix-collect-garbage`; recreate it with:
--
--   nix build --out-link ~/.local/state/narwhal/dotnet nixpkgs#dotnet-sdk_11
--
-- The project targets net11.0, and csharp-ls itself is built for net10.0, so
-- the server needs DOTNET_ROLL_FORWARD=LatestMajor plus the prerelease flag to
-- run on an rc runtime. PATH is extended as well: csharp-ls shells out to
-- `dotnet` for MSBuild, and this machine's default dotnet is 8.0.

local function profile_bin(name)
  local candidates = {
    "/etc/profiles/per-user/" .. (vim.env.USER or "") .. "/bin/" .. name,
    (vim.env.HOME or "") .. "/.nix-profile/bin/" .. name,
  }
  for _, path in ipairs(candidates) do
    if vim.fn.executable(path) == 1 then
      return path
    end
  end
  return nil
end

local dotnet_sdk = vim.fn.expand("~/.local/state/narwhal/dotnet")
local have_dotnet = vim.fn.isdirectory(dotnet_sdk .. "/share/dotnet") == 1
local mason_bin = vim.fn.stdpath("data") .. "/mason/bin"

return {
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      opts.servers = opts.servers or {}

      -- Nix-packaged servers: their wrappers set DOTNET_ROOT / LD_LIBRARY_PATH.
      -- `mason = false` is required: LazyVim otherwise defers enabling to
      -- mason-lspconfig, which only enables servers *it* installed.
      for _, name in ipairs({ "marksman", "ocamllsp" }) do
        local path = profile_bin(name)
        if path then
          local cmd = { path }
          if name == "marksman" then
            table.insert(cmd, "server")
          end
          opts.servers[name] = vim.tbl_deep_extend("force", opts.servers[name] or {}, {
            cmd = cmd,
            mason = false,
          })
        end
      end

      if have_dotnet then
        opts.servers.csharp_ls = vim.tbl_deep_extend("force", opts.servers.csharp_ls or {}, {
          cmd = { mason_bin .. "/csharp-ls" },
          cmd_env = {
            DOTNET_ROOT = dotnet_sdk .. "/share/dotnet",
            DOTNET_ROLL_FORWARD = "LatestMajor",
            DOTNET_ROLL_FORWARD_TO_PRERELEASE = "1",
            PATH = dotnet_sdk .. "/bin:" .. vim.env.PATH,
          },
        })
      end

      return opts
    end,
  },
}
