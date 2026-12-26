# Toolchain

Every tool here comes from nixpkgs — nothing is vendored. They are declared in
`nix/dev-tools.nix`, which both `home-manager/home.nix` and the flake's
`devShells.default` import, so this page describes the profile and `nix develop`
alike.

The point of the "wired in" lines is to know what breaks if you remove
something. Several tools are referenced by config elsewhere in this repo, and a
few are installed but do nothing on their own.

## Shell

| Tool | Use | Wired in |
| --- | --- | --- |
| **bash** | The login and interactive shell | `programs.bash` sets up aliases, history, vi editing, env and helper functions |
| **ble.sh** | Line editor: syntax highlighting, inline autosuggestion, menu completion | `programs.bash.bashrcExtra` sources it; `initExtra` attaches it |
| **starship** | Prompt | `programs.starship.enableBashIntegration` |
| **fzf** | Fuzzy finder | Package and env from `programs.fzf`; key bindings and completion via ble.sh's `contrib/integration/fzf-*`; also used by `frg` |
| **zoxide** | `cd` that learns | `programs.zoxide.enableBashIntegration`; `zii` function |

Bash is plain, with no framework. `programs.bash` sets the aliases and history,
`initExtra` turns on vi editing and attaches ble.sh, and `bashrcExtra` carries
the environment and functions for interactive shells and the commands they
launch. `bashrcExtra` sources `ble.sh` before everything else and also sources
`hm-session-vars.sh`, so every terminal gets `EDITOR` and `BAT_THEME` rather
than only login shells.

### Things that are easy to miss

**The prompt is starship, configured in `home.nix`.** The format and the One
Dark colours live in `programs.starship.settings`, so there is no separate
prompt file to edit.

**`frg` and `bs` are the custom functions.** `frg` glues ripgrep, fzf, bat and
`$EDITOR` together:

```sh
frg <pattern>          # search, preview with bat, open the hit in $EDITOR
bs <file> <heading>    # open a file at the first heading matching the text
```

**Editing is vi-style.** `set -o vi` in `programs.bash.initExtra` for
interactive shells, enhanced by ble.sh.

**`DREADHEADNIX` points at this repo.** It is exported in
`programs.bash.bashrcExtra` and defaults to `/etc/dreadheadnix`, where the ISO
bakes it in on the installed system; export `DREADHEADNIX` yourself for a
development checkout.

```sh
cfg         # page nixos/configuration.nix
cfgh        # page home-manager/home.nix
cfgt        # page this file
cfgcheck    # build the config without switching to it
```

`cfgcheck` is the one worth knowing: `nixos-rebuild build` builds the whole
system and writes a `result` symlink, so a bad option name or broken import
fails immediately rather than at the next rebuild. It does not need root.

To then switch for real, either build from the installed snapshot (offline, and
idempotent — useful as a rollback):

```sh
sudo nixos-rebuild switch --flake "$DREADHEADNIX#inspiron"
```

or move forward to the latest push:

```sh
sudo nixos-rebuild switch --flake github:ademhoskin/dreadheadnix#inspiron
```

These compose with `bs` — `cfg`, then `bs` on a section of the file.

**`EDITOR` is `nvim`.** `git commit` and `frg` both use it.

## Search and files

| Tool | Use | Wired in |
| --- | --- | --- |
| **ripgrep** (`rg`) | Fast recursive grep | `frg`; Neovim's project search |
| **fd** | Friendlier `find` | Nothing — standalone |
| **bat** | Paged file reader with syntax highlighting | `catp` alias, `bs`, the fzf preview in `frg` |
| **eza** | Modern `ls` | `ll`, `la`, `tree` aliases; native `ls` left alone |
| **glow** | Markdown renderer in the terminal | Nothing — standalone |
| **btop** | `top` replacement | The `top` alias |

Note the aliases are *replacements*: `ll`, `la` and `tree` run `eza`, while
`ls` remains NixOS's colorized coreutils alias. The real binaries are still
there if you need them.

### Reading files with bat

A single alias, because `cat` is left unaliased:

```sh
catp file       # paged and fully decorated; use this to read a file
```

`cat` is not aliased and prints the raw file. `BAT_THEME` is set to `ansi`
so `catp` follows the terminal's Modus Vivendi Tinted ANSI palette; delta's
`syntax-theme` is `ansi` for the same reason.

**Jumping to a section.** `bs` opens a file at the first heading matching a
string and highlights that line:

```sh
bs docs/toolchain.md Shell
bs README.md Install
```

It scans heading lines, then narrows to a substring match, so the search term
is not treated as a regex.

Worth knowing: **bat has no `+N` convention.** `bat +3 file` tries to open a
file literally named `+3` and fails with "No such file or directory". The line
range is what starts output at a line:

```sh
bat -r 40: file            # start at line 40
bat -r 40:60 file          # lines 40 to 60
bat -H 40 -r 40: file      # start at 40, with 40 highlighted
```

`-H` (`--highlight-line`) accepts the same `N:M` ranges as `-r`.

## Git

| Tool | Use | Wired in |
| --- | --- | --- |
| **git** | VCS | `programs.git.settings` |
| **delta** | Syntax-highlighted diffs | `core.pager`, `interactive.diffFilter` |
| **lazygit** | TUI for git | Nothing — run `lazygit` yourself |
| **gh** | GitHub CLI | Nothing; also how CI pushes here |

`delta` is worth calling out: it was installed for a long time without ever being
referenced, which meant it did nothing at all. The three settings that make it
work are the pager, the `diffFilter` (this is what colours `git add -p`), and
`delta.navigate`.

`pull.rebase = true` is set globally, so `git pull` rebases rather than merges.

## Terminals and multiplexing

| Tool | Use | Wired in |
| --- | --- | --- |
| **tmux** | Terminal multiplexer | `dotfiles/tmux/tmux.conf`, plugins via tpm |
| **kitty** | Default terminal; natively speaks the kitty graphics protocol for inline images, and 0.50+ has Wayland touchscreen support | `dotfiles/kitty/kitty.conf`; `$terminal` in Hyprland points at it |

tmux's prefix is **`Ctrl-A`**, not the default `Ctrl-B`. `base-index` is 1, so
windows start at 1. Copy mode uses vi keys: `v` starts a selection, `C-v`
switches to a block, and `y` or `Enter` yanks. Every yank is piped to `wl-copy`,
so it also reaches the Wayland clipboard. tpm is cloned at activation rather
than packaged — see the comment in `home-manager/home.nix` for why.
`tmux-sensible` forces `status-keys` back to emacs when tpm sources it, so the
vi command-prompt override is the last line in `tmux.conf`, after `run`.

## Fonts and wallpaper

Fonts are system-wide in `nixos/configuration.nix`, so SDDM and the Hyprland
session see them too, not just shells. Iosevka Nerd Font is the
monospace/terminal face. Noto Sans/Serif/Mono, Noto Color Emoji, DejaVu,
Liberation, Symbols Nerd Font and Font Awesome cover everything outside the
Nerd Font glyph set. Verify after a rebuild:

```sh
fc-match monospace          # expect Iosevka Nerd Font
fc-list | grep -i 'Noto Color Emoji'
```

For a font nixpkgs does not package, drop it in `~/.local/share/fonts` and run
`fc-cache -f`. It stays outside the store and survives rebuilds.

The theme wallpaper is a raster PNG generated at build time by
`pkgs/modus-wallpaper.nix` — a dark Modus Vivendi Tinted backdrop, ImageMagick,
3840x2400 — and symlinked to
`~/.local/share/wallpapers/modus-boot.png`. `wallpaper <image>` copies
raster images into `~/Pictures/wallpapers`, applies the result through the
`awww` daemon (the renamed `swww`), and records it in
`~/.config/awww/current`. `wallpaper --default` installs the shipped theme
image:

```sh
wallpaper --default
wallpaper ~/Downloads/foo.jpg
wallpaper --list
wallpaper --random
wallpaper --restore     # what Hyprland runs at login
```

The binaries are `awww`/`awww-daemon`; nixpkgs' `swww` is only a deprecated
alias for the package that warns and resolves to `awww`.

## Editors

| Tool | Use | Wired in |
| --- | --- | --- |
| **Neovim** + LazyVim | The editor | `dotfiles/nvim/` |

LazyVim's `lazyvim.json` and `lazy-lock.json` are seeded as writable copies
rather than symlinks, because LazyVim rewrites both at runtime and a store
symlink is read-only. The `lua` subtree is symlinked whole — LazyVim only reads
it.

`config.lsp` defines `:LspInfo`, `:LspStart`, `:LspStop` and `:LspRestart`.
Neovim does not ship them, and `nvim-lspconfig` removed its copies, so without
this file LazyVim's `<leader>cl` mapping fails silently.

**AI completion is Minuet**, configured in
`dotfiles/nvim/lua/plugins/minuet.lua` against OpenRouter's chat API.
`<S-Tab>` accepts the whole suggestion, `<A-y>` one line, `<A-z>` N lines,
`<A-n>`/`<A-p>` cycle, `<A-e>` dismiss. `<Tab>` stays with LazyVim for snippet
jumps and indentation. Minuet has no word-level accept, so there is no `<A-w>`
binding.

## Languages

Each entry is the compiler, the language server and the formatter. Neovim
consumes the LSPs through LazyVim's language extras; D has no LazyVim extra,
so `serve-d` is installed but has to be attached through `lspconfig` by hand.

| Language | Compiler / runtime | LSP | Formatter | Debugger |
| --- | --- | --- | --- | --- |
| C / C++ | `clang`, `lld` | `clang-tools` (clangd) | `clang-format` | `gdb`, `lldb` |
| Rust | `cargo`, `rustc` | `rust-analyzer` | `rustfmt` | `lldb` |
| Go | `go` | `gopls` | `gofumpt`, `gotools` | `delve` |
| Zig | `zig` | `zls` | `zig fmt` | `gdb` |
| D | `ldc` (ldc2), `dub` | `serve-d` | `dfmt` | `gdb` |
| Java | `jdk21` | `jdt-language-server` | — | `jdt-language-server` |
| Kotlin | `kotlin` | `kotlin-language-server` | `ktlint` | — (adapter not packaged) |
| .NET / C# | `dotnet-sdk` | `csharp-ls` | — | `netcoredbg` |
| Terraform / HCL | `terraform` | `terraform-ls` | `terraform fmt` | — |
| Node / JS / TS | `nodejs`, `bun`, `pnpm`, `yarn` | `vtsls` | `prettier` | `vscode-js-debug` |
| Python | `python3`, `uv`, `pipx` | `basedpyright` | `ruff`, `black`, `isort` | `python3Packages.debugpy` |
| OCaml | `ocaml`, `opam`, `dune_3` | `ocamlPackages.ocaml-lsp` | — | — |
| Nix | — | `nil` | `nixfmt` | — |
| Lua | — | `lua-language-server` | `stylua` | — |
| Shell | — | `bash-language-server` | `shfmt`, `shellcheck` | — |
| YAML | — | `yaml-language-server` | — | — |
| JSON / CSS / HTML | — | `vscode-langservers-extracted` | `prettier` | — |
| Markdown | — | `marksman` | — | — |
| SQL | — | `sqls` | — | — |
| Docker | — | `dockerfile-language-server` | — | — |
| CMake | `cmake`, `ninja` | `neocmakelsp` | — | — |
| Build systems | `gnumake`, `cmake`, `ninja`, `pkg-config` | — | — |
| Debugging | `gdb`, `valgrind`, `delve`, `lldb` | — | — |

Notes:

- **`vtsls` is the only TypeScript server.** It is what LazyVim's
  `lang.typescript` extra selects. `typescript-language-server` would be a
  second process wrapping the same tsserver, so it is not installed.
- **`ruff` does lint, format and LSP in one binary**, which overlaps `black` and
  `isort`. All three are installed; point your hooks at whichever you prefer
  rather than assuming one shadows the other.
- **`nodejs` provides `npm`** — there is no separate `npm` package.
- **Kotlin has no debug adapter here.** `kotlin-debug-adapter` is not a
  nixpkgs attribute, so LazyVim's Kotlin DAP configuration will not
  launch. The LSP and `ktlint` work.
- Debuggers are DAP adapters. LazyVim's `dap.core` extra drives them; the
  adapters (`gdb`, `lldb`, `delve`, `debugpy`, `vscode-js-debug`, `netcoredbg`)
  are on `PATH`.

### Package name ≠ binary name

Editors search `PATH` for a **binary**, not a nixpkgs attribute. Most match, but
these do not — and when one doesn't, the symptom is "the LSP doesn't work" with
nothing in any log:

| Package | Binary the editor looks for |
| --- | --- |
| `basedpyright` | `basedpyright-langserver` |
| `ocamlPackages.ocaml-lsp` | `ocamllsp` |
| `jdt-language-server` | `jdtls` |
| `dockerfile-language-server` | `docker-langserver` |
| `vscode-langservers-extracted` | `vscode-json-language-server`, `vscode-css-language-server`, `vscode-html-language-server`, `vscode-eslint-language-server` |
| `ruff` | `ruff` (serve with `ruff server`) |

Everything else in the table above installs a binary of the same name:
`clangd`, `rust-analyzer`, `gopls`, `zls`, `vtsls`,
`tailwindcss-language-server`, `lua-language-server`,
`bash-language-server`, `yaml-language-server`, `marksman`, `sqls`, `nil`,
`csharp-ls`, `kotlin-language-server`, `terraform-ls`, `neocmakelsp`.

When adding a server, confirm the binary rather than the attribute:

```sh
command -v basedpyright-langserver
nix-locate --top-level bin/basedpyright-langserver   # or check the package
```
- **`gotools` is what provides the `goimports` binary.** The attribute `goimports`
  does not exist.
- **`python3Packages.debugpy`**, not `debugpy`.
- `rustup` is *not* used; the Rust toolchain comes from nixpkgs, so
  `rustup toolchain install` will not behave as expected.

## AI

| Tool | Use | Wired in |
| --- | --- | --- |
| **Minuet** | Inline AI completion in Neovim | `dotfiles/nvim/lua/plugins/minuet.lua` |
| **jcode** | Coding agent harness | `pkgs/jcode.nix`; skills from `dotfiles/jcode/skills` |

The credential is **not** in the repo. It is stored in `secrets/secrets.yaml`
encrypted with sops/age, and sops-nix decrypts it at activation to
`/run/secrets/openrouter_api_key`; bash reads that path at shell start.
Minuet prefers **`OPENROUTER_API_KEY`** and reads the file itself when it is
unset. Edit the secret with
`sops secrets/secrets.yaml`; the age key lives outside the tree at
`~/.config/sops/age/keys.txt`.

### jcode

There is no `jcode` attribute in nixpkgs. `pkgs/jcode.nix` pins the
upstream v1.1.2 Linux release tarball, patches its glibc/libgcc paths for
NixOS, and wraps it with `--no-update` because the store is immutable. Bumping
jcode means changing both the version and the `fetchurl` hash in that file.

The operator's skills live in `dotfiles/jcode/skills` and are symlinked to
`~/.jcode/skills`. `/skills` inside jcode lists what loaded; a skill is invoked
as `/<name>`. `reverse-engineer-anything` comes from the MIT-licensed
`rea-agents@6.8.0` package; it supplies instructions only, so install the REA
MCP server separately on machines that need it.

jcode keeps its own login rather than reading `DEEPSEEK_API_KEY`. `jcode auth
status` should report `deepseek` available; if it does not, run `jcode login`
(or accept jcode's consent-gated import of the pi login).

## Neovim extras

| Plugin | Use | Wired in |
| --- | --- | --- |
| **Cord** | Discord Rich Presence | `dotfiles/nvim/lua/plugins/cord.lua` |

Cord starts with defaults and needs no Discord application ID; it is cosmetic,
stays silent when Discord is not running, and hooks nothing into editing.

## Adding or removing a tool

Add it to `home.packages` in `home-manager/home.nix`. If a `programs.<name>`
module exists, prefer it — it also creates the config file, which hand-writing
a dotfile would duplicate.

Before removing anything, check the "wired in" line above. The ones that break
something silently are `ripgrep` and `bat` (used by `frg`), `fzf` and `zoxide`
(hooked into bash), and anything a `programs.*` module manages.

Verify an attribute exists before adding it — several plausible names are not
packages in nixpkgs, including `git-delta`, `goimports`, `debugpy`, `codelldb`,
and `tmuxPlugins.tpm`. The `nodePackages` set has been removed; its packages
moved to the top level. `codelldb` is available as
`vscode-extensions.vadimcn.vscode-lldb` (the `.adapter` output) if you need that
debug adapter. This is the class of error the eval step catches. On a machine
with Nix, run that eval locally without building anything:

```sh
nix eval --raw .#nixosConfigurations.inspiron.config.system.build.toplevel.drvPath > /dev/null
```

CI still builds and rehearses the ISO; a local eval only proves it evaluates.
