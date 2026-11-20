# User environment — shell, editor, terminal, and the polyglot dev toolchain.
#
# This is a NixOS home-manager module (loaded by nixos/configuration.nix with
# useGlobalPkgs), not a standalone homeConfiguration, so it deliberately does
# not set home.username, home.homeDirectory, or nixpkgs.config — the system
# config owns those.
{ lib, pkgs, ... }:

let
  dotfiles = ../dotfiles;
  claude = ../claude;
  jcode = pkgs.callPackage ../pkgs/jcode.nix { };
  # Raster wallpaper, generated at build time (see the file header for why it
  # is not a committed image or an SVG).
  themeWallpaper = pkgs.callPackage ../pkgs/vaporwave-wallpaper.nix { };
in {
  home.stateVersion = "26.05";

  # --- Git ---
  programs.git = {
    enable = true;
    # userName/userEmail/extraConfig were renamed to settings.*; the old
    # spellings still work but warn on every evaluation.
    settings = {
      user = {
        name = "Adem Hoskin";
        email = "ademjhoskin@gmail.com";
      };
      init.defaultBranch = "main";
      pull.rebase = true;

      # delta was installed but never actually wired up, so it did nothing.
      # These are the three settings that make it do anything at all; the
      # diffFilter is what colours the diffs in `git add -p`.
      core.pager = "delta";
      interactive.diffFilter = "delta --color-only";
      delta = {
        navigate = true;
        line-numbers = true;
        # Bat ships this theme; it keeps `git diff` in the same family as the
        # editor and terminal instead of delta's own default.
        syntax-theme = "Catppuccin Mocha";
      };
    };
  };

  # --- Shell: zsh ---
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    # Both moved under a namespace; the enable* spellings are deprecated.
    autosuggestion.enable = true;
    syntaxHighlighting = {
      enable = true;
      # The upstream default for comments is black, which is invisible on
      # alacritty's #07030d. Amber keeps commented-out commands legible
      # without competing with the violet prompt.
      styles.comment = "fg=#ffd27a";
    };

    history = {
      size = 5000;
      save = 5000;
      path = "$HOME/.histfile";
      ignoreDups = true;
      ignoreAllDups = true;
      ignoreSpace = true;
      share = true;
    };

    shellAliases = {
      ls = "eza --icons --group-directories-first";
      ll = "eza -lh --icons --git --group-directories-first";
      la = "eza -lah --icons --git --group-directories-first";
      tree = "eza --tree --icons";
      top = "btop";
      jq = "jq -C";

      # cat keeps cat's output shape — no header, no line numbers, no pager —
      # but adds highlighting. bat drops colour on its own when the output is
      # not a terminal, so `cat f | grep x` still behaves.
      cat = "bat --style=plain --paging=never";
      # The paged, fully decorated version. This is the one for reading a file.
      catp = "bat";

      # This repo. On the installed system it is baked into the ISO and lands at
      # /etc/dreadheadnix; DREADHEADNIX overrides it for a dev checkout.
      cfg = ''catp "$DREADHEADNIX/nixos/configuration.nix"'';
      cfgh = ''catp "$DREADHEADNIX/home-manager/home.nix"'';
      cfgt = ''catp "$DREADHEADNIX/docs/toolchain.md"'';
      # Validate without switching: this builds the whole system, so a bad
      # option name or broken import fails here rather than at the next rebuild.
      # Pairs with `bs` — `cfg` then `bs` on a section.
      cfgcheck = ''nixos-rebuild build --flake "$DREADHEADNIX#inspiron"'';
    };

    initContent = ''
      # powerlevel10k prompt + the saved config
      source ${pkgs.zsh-powerlevel10k}/share/zsh-powerlevel10k/powerlevel10k.zsh-theme
      [[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

      # fzf-tab (tab completion with previews). The package installs under
      # share/fzf-tab, not share/zsh-fzf-tab — and because this is a plain
      # string, nothing catches a wrong path at build time; every new shell
      # would just print "no such file or directory".
      source ${pkgs.zsh-fzf-tab}/share/fzf-tab/fzf-tab.plugin.zsh

      # Both of these stop a pasted command from behaving nothing like it looks.
      # `#` is not a comment in an interactive shell without this, so a line
      # copied with a trailing comment passes the comment to the program as
      # arguments. And without magicequalsubst, `dd if=~/x` is not expanded —
      # the tilde only expands at the start of a word, not after `=`, so the
      # program receives a literal "~/x" and reports no such file.
      setopt interactive_comments
      setopt magicequalsubst

      # history + autosuggest-binding
      bindkey '^p' history-search-backward
      bindkey '^n' history-search-forward
      bindkey "^f" autosuggest-accept

      alias zii="zoxide query -i"

      # fzf + ripgrep — fuzzy search code and open in $EDITOR
      frg() {
        rg --line-number --no-heading --color=always "$@" | \
          fzf --ansi --delimiter : --preview "bat --color=always --highlight-line {2} {1}" | \
          awk -F: '{print $1 " +" $2}' | xargs -r ''${EDITOR:-nvim}
      }

      # Open a file at the first section heading matching a fixed string, and
      # highlight that line. Handy for long docs:
      #   bs docs/toolchain.md Languages
      #
      # bat has no +N convention — `bat +3 f` tries to open a file called "+3".
      # The line range (-r N:) is what actually starts the output at a line.
      bs() {
        if [ $# -lt 2 ]; then
          print -u2 'usage: bs <file> <heading text>'
          return 2
        fi
        local file=$1
        shift
        local line
        line=$(grep -nE '^#+[[:space:]]' "$file" | grep -F -- "$*" | head -n1 | cut -d: -f1)
        if [ -z "$line" ]; then
          print -u2 "bs: no heading matching '$*' in $file"
          return 1
        fi
        bat --highlight-line "$line" -r "$line:" "$file"
      }

      # Where the dreadheadnix repo lives. On the installed system it is baked
      # into the ISO at this path; override it for a development checkout.
      export DREADHEADNIX="''${DREADHEADNIX:-/etc/dreadheadnix}"

      export CC=clang
      export CXX=clang++

      # DeepSeek key for Minuet (native FIM endpoint). It cannot live in
      # home.sessionVariables (those are baked into the world-readable store at
      # build time) and this repo is public, so it is read from an untracked
      # file at shell start instead. After install:
      #   install -Dm600 /dev/null ~/.config/deepseek/env
      #   printf 'export DEEPSEEK_API_KEY=%s\n' '<key>' > ~/.config/deepseek/env
      [[ ! -r ~/.config/deepseek/env ]] || source ~/.config/deepseek/env
    '';
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };
  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
  };

  # --- Default applications ---
  #
  # Without this, nothing handles text/html or the http(s) schemes, and
  # clicking a link in another application silently does nothing rather than
  # failing loudly.
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = "google-chrome.desktop";
      "application/xhtml+xml" = "google-chrome.desktop";
      "x-scheme-handler/http" = "google-chrome.desktop";
      "x-scheme-handler/https" = "google-chrome.desktop";
      "x-scheme-handler/about" = "google-chrome.desktop";
      "x-scheme-handler/unknown" = "google-chrome.desktop";
    };
  };

  # --- Environment ---
  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
    # bat ships the Catppuccin themes, so `cat`/`catp` stay in the same family
    # as the terminal and Neovim instead of using Monokai Extended.
    BAT_THEME = "Catppuccin Mocha";

    # .NET CLI: no first-run banner and no telemetry. Read only by the SDK, so
    # they are harmless everywhere else.
    DOTNET_NOLOGO = "1";
    DOTNET_CLI_TELEMETRY_OPTOUT = "1";

    # Video decode flags live in the wrapper itself (see the google-chrome
    # override in nixos/configuration.nix), not in session variables: this
    # block only reaches shells and systemd user units, so Chrome started from
    # a keybind or wofi would never see anything set here.

    # DEEPSEEK_API_KEY is deliberately absent: home.sessionVariables are
    # evaluated at build time, so anything here lands in the world-readable
    # store. The shell sources it from ~/.config/deepseek/env instead — see the
    # sourcing block in zsh.initContent above.
  };

  # --- Cursor ---
  #
  # Bibata's Modern-Amber variant: the amber tips match the #ffd27a accent in
  # the palette, and the dark body stays legible on both the near-black
  # background and light windows. gtk.enable writes the GTK settings so
  # Wayland-native GTK apps agree with the session; Hyprland itself does not
  # read this (it is started by SDDM, not a home-manager session), so the same
  # theme is also exported in dotfiles/hypr/hyprland.conf.
  home.pointerCursor = {
    name = "Bibata-Modern-Amber";
    package = pkgs.bibata-cursors;
    size = 24;
    gtk.enable = true;
    x11.enable = true;
  };

  # --- Appearance: dark by default ---
  #
  # Adwaita-dark rather than a third-party theme: it is the one theme every
  # portal, libadwaita app and GTK file chooser understands, and being the
  # stock theme it never breaks on a toolkit update. The window chrome around
  # it is already the vaporwave palette; this only stops apps from painting
  # white.
  #
  # gtk.colorScheme writes gtk-application-prefer-dark-theme (GTK3/4) and the
  # portal hint; the dconf entry is what libadwaita and the GTK portal read,
  # so both are needed.
  gtk = {
    enable = true;
    theme = {
      name = "Adwaita-dark";
      package = pkgs.gnome-themes-extra;
    };
    iconTheme = {
      name = "Adwaita";
      package = pkgs.adwaita-icon-theme;
    };
    colorScheme = "dark";
  };

  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    gtk-theme = "Adwaita-dark";
  };

  # Qt: qt6ct is the platform theme (exported in hyprland.conf), and these
  # settings files are what it reads. The same values go into qt5ct because
  # Qt5 apps use that plugin; qt.style.name installs adwaita-qt/adwaita-qt6,
  # which are the style plugins the `adwaita-dark` name resolves to.
  qt = {
    enable = true;
    style.name = "adwaita-dark";
    qt5ctSettings.Appearance = {
      style = "adwaita-dark";
      icon_theme = "Adwaita";
      standard_dialogs = "xdgdesktopportal";
    };
    qt6ctSettings.Appearance = {
      style = "adwaita-dark";
      icon_theme = "Adwaita";
      standard_dialogs = "xdgdesktopportal";
    };
  };

  # --- Config from this repo ---
  #
  # Neovim's config is symlinked entry-by-entry rather than as one directory:
  # LazyVim rewrites lazyvim.json and lazy-lock.json at runtime, and a store
  # symlink is read-only, so a wholesale `".config/nvim".source = ...` makes
  # plugin and extras changes fail. Those two files are seeded as writable
  # copies instead. (The `lua` subtree is still symlinked whole — LazyVim only
  # reads from it.)
  home.file = {
    ".config/nvim/init.lua".source = "${dotfiles}/nvim/init.lua";
    ".config/nvim/lua".source = "${dotfiles}/nvim/lua";
    ".config/nvim/stylua.toml".source = "${dotfiles}/nvim/stylua.toml";
    ".config/nvim/.neoconf.json".source = "${dotfiles}/nvim/.neoconf.json";

    ".config/tmux/tmux.conf".source = "${dotfiles}/tmux/tmux.conf";
    ".config/hypr/hyprland.conf".source = "${dotfiles}/hypr/hyprland.conf";
    ".config/alacritty/alacritty.toml".source = "${dotfiles}/alacritty/alacritty.toml";
    ".config/kitty/kitty.conf".source = "${dotfiles}/kitty/kitty.conf";
    ".p10k.zsh".source = "${dotfiles}/p10k.zsh";

    # Waybar. Plain dotfiles rather than programs.waybar: the home-manager
    # module renders its attrs to JSON and a Nix string for the CSS, which
    # makes the click commands and colour values harder to read. Keeping the
    # real files here also means `waybar -c dotfiles/waybar/config.jsonc -s
    # dotfiles/waybar/style.css` tests exactly what ships, without a rebuild.
    # Hyprland starts the bar with `exec-once = waybar`.
    ".config/waybar/config.jsonc".source = "${dotfiles}/waybar/config.jsonc";
    ".config/waybar/style.css".source = "${dotfiles}/waybar/style.css";
    # wofi is the launcher, the clipboard picker and every sysmenu menu; one
    # stylesheet keeps all three on the bar's palette.
    ".config/wofi/style.css".source = "${dotfiles}/wofi/style.css";

    # btop (the top replacement). btop resolves color_theme relative to its
    # own themes/ directory, so the theme ships next to btop.conf rather than
    # in a shared theme tree.
    ".config/btop/btop.conf".source = "${dotfiles}/btop/btop.conf";
    ".config/btop/themes/vaporwave.theme".source = "${dotfiles}/btop/themes/vaporwave.theme";

    # The theme wallpaper, as a generated raster PNG. `wallpaper --default`
    # copies it into ~/Pictures/wallpapers and applies it, so the store path
    # stays read-only and the file that awww reads is a normal writable image.
    ".local/share/wallpapers/vaporwave-boot.png".source = themeWallpaper;

    # Wallpapers are deliberately NOT here. They live in ~/Pictures/wallpapers
    # and are applied by the `wallpaper` helper, so swapping one is a command
    # rather than a rebuild — and the repo does not carry a multi-megabyte
    # binary that has to be committed again for every change.

    # Global agent rules. Kept at ~/.claude/CLAUDE.md because agent harnesses
    # look there; ~/.claude itself stays a real writable path for their session
    # state. Claude Code is not installed — these rules are for jcode-compatible
    # harnesses that read CLAUDE.md.
    ".claude/CLAUDE.md".source = "${claude}/CLAUDE.md";

    # jcode skills. ~/.jcode stays a real writable directory for auth, sessions
    # and caches; only the skills subtree is a read-only store symlink. Edit a
    # skill here and rebuild, rather than editing the installed copy.
    ".jcode/skills".source = "${dotfiles}/jcode/skills";
  };

  # tpm — the tmux plugin manager that tmux.conf drives directly with
  # `run ~/.tmux/plugins/tpm/tpm` — is not packaged in nixpkgs. tmuxPlugins
  # carries cpu, fpp and others but no tpm, and it is not a top-level package
  # either. Clone it once instead of pinning a fetchFromGitHub hash for a
  # manager that then clones its own plugins at runtime.
  #
  # Ordered after linkGeneration and non-fatal: the clone reaches GitHub, and on
  # a fresh boot the network may not be up yet. That must not stop the dotfiles
  # from linking or fail the whole activation.
  home.activation.installTpm = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    if [ ! -f "$HOME/.tmux/plugins/tpm/tpm" ]; then
      run ${pkgs.git}/bin/git clone --depth 1 \
        https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm" \
        || _iWarn "tpm clone failed; re-run this service once online."
    fi
  '';

  # Seed the two LazyVim state files as writable copies, once.
  home.activation.seedLazyVimState = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/.config/nvim"
    for f in lazyvim.json lazy-lock.json; do
      if [ ! -e "$HOME/.config/nvim/$f" ]; then
        run cp ${dotfiles}/nvim/$f "$HOME/.config/nvim/$f"
        run chmod u+w "$HOME/.config/nvim/$f"
      fi
    done
  '';

  # --- Dev toolchain ---
  home.packages = with pkgs; [
    # core / shell
    neovim
    tmux
    ripgrep   # `frg` and Neovim's project search
    fd
    bat
    eza
    glow
    btop

    # jcode: pinned upstream release binary, patched for NixOS and wrapped with
    # --no-update so its self-updater cannot write into the store. See
    # pkgs/jcode.nix.
    jcode
    # git tooling. The package is `delta`; `git-delta` is not an attribute.
    delta
    lazygit
    gh
    just

    # C / C++
    clang
    clang-tools
    lld
    lldb
    gnumake
    cmake
    neocmakelsp   # LSP for CMakeLists.txt (LazyVim's lang.cmake extra)
    ninja
    pkg-config
    gdb
    valgrind
    doxygen
    # codelldb was here but is not an attribute in nixpkgs 26.05. Neovim's dap
    # setup will need a debug adapter configured another way if you want it.

    # Rust
    cargo
    rustc
    rustfmt
    clippy
    rust-analyzer

    # Go
    go
    gopls
    gofumpt
    gotools   # provides the goimports binary; `goimports` is not an attribute
    delve

    # Zig
    zig

    # D. LDC is the LLVM-based compiler: faster than dmd, and dub picks it up
    # as ldc2. dtools carries rdmd and dustmite; dfmt and dscanner are separate
    # toplevel attributes.
    ldc
    dub
    dtools
    dfmt
    dscanner
    serve-d   # language server

    # Java / Kotlin / .NET
    jdk21
    kotlin
    kotlin-language-server
    ktlint
    # .NET 11. `dotnet-sdk` is the 8.0 LTS that nixpkgs maps the bare name to;
    # 11 is still a release candidate in this pin (11.0.100-rc.1). The SDK
    # bundles the NativeAOT ILCompiler; `dotnet publish -p:PublishAot=true`
    # only needs clang and a linker from PATH, both already installed. Build
    # net8.0 projects from this SDK if needed; only the SDK is 11.
    dotnet-sdk_11

    # Nix. nixfmt-rfc-style is now the same package as nixfmt and warns.
    nil
    nixfmt

    # Node / JS
    nodejs   # provides npm
    bun
    # nodePackages was removed in 26.05 and now throws; these moved to the top
    # level.
    pnpm
    yarn

    # Python
    python3
    uv
    pipx
    black
    isort
    python3Packages.debugpy   # not top-level

    # OCaml
    ocaml
    opam
    dune_3

    # Formatting / linting
    prettier
    stylua
    shfmt
    shellcheck

    # --- Language servers ---
    #
    # One per language in docs/toolchain.md, so LazyVim's lang extras find
    # what they ask for on PATH. Without these, an editor requests an LSP,
    # finds nothing, and silently gives you no completions — which reads as
    # "the editor is bad" rather than "the server is missing".
    #
    # vtsls is the TS/JS server: it is what LazyVim's lang.typescript extra
    # selects. typescript-language-server wraps the same tsserver, so carrying
    # both would only duplicate the process.
    vtsls
    vscode-langservers-extracted   # json, css, html, eslint
    tailwindcss-language-server
    basedpyright                   # python; pyright is the slower sibling
    ruff                           # python lint + format + LSP, one binary
    lua-language-server
    zls                            # zig
    bash-language-server
    marksman                       # markdown
    sqls
    dockerfile-language-server
    jdt-language-server            # java
    csharp-ls                      # C# / .NET
    ocamlPackages.ocaml-lsp
    yaml-language-server

    # --- Debug adapters ---
    #
    # gdb, lldb, delve and debugpy are in the language blocks above. These are
    # the ones the other ecosystems need.
    vscode-js-debug                # node / chrome
    netcoredbg                     # .NET

    # Terraform / HCL (LazyVim's lang.terraform extra)
    terraform
    terraform-ls

    # Desktop: Discord is unfree, but nixpkgs.config.allowUnfree is set in
    # nixos/configuration.nix. The native client is what exposes the local
    # discord-ipc-0 socket that cord.nvim needs; a Discord tab in Chrome does
    # not, so Rich Presence has nowhere to connect.
    discord

    # misc
    awscli2
    subversion
    imv        # preview.nvim's PlantUML renderer
    plantuml
  ];
}
