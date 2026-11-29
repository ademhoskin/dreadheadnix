# User environment — shell, editor, terminal, and the polyglot dev toolchain.
#
# This is a NixOS home-manager module (loaded by nixos/configuration.nix with
# useGlobalPkgs), not a standalone homeConfiguration, so it deliberately does
# not set home.username, home.homeDirectory, or nixpkgs.config — the system
# config owns those.
{ lib, pkgs, ... }:

let
  dotfiles = ../dotfiles;
  jcode = pkgs.callPackage ../pkgs/jcode.nix { };
  # Raster wallpaper, generated at build time (see the file header for why it
  # is not a committed image or an SVG).
  themeWallpaper = pkgs.callPackage ../pkgs/onedark-wallpaper.nix { };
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
        syntax-theme = "OneHalfDark";
      };
    };
  };

  # --- Shell: nushell ---
  #
  # bash remains installed for POSIX scripts; this is the interactive shell.
  # Nushell's structured `ls`/`cat` are deliberately not aliased: they are the
  # reason to use nushell, and shadowing them would lose the typed output.
  programs.nushell = {
    enable = true;
    # stateVersion 26.05 predates the 26.11 default, so opt in explicitly or
    # home.sessionVariables (EDITOR, BAT_THEME) never reach the shell.
    loadSessionVariables = true;

    settings = {
      show_banner = false;
      edit_mode = "vi";
      history = {
        max_size = 5000;
        file_format = "sqlite";
        sync_on_enter = true;
      };
    };

    shellAliases = {
      ll = "eza -lh --icons --git --group-directories-first";
      la = "eza -lah --icons --git --group-directories-first";
      tree = "eza --tree --icons";
      top = "btop";
      jq = "^jq -C";

      # The paged, fully decorated file reader. nushell's own `cat` is left
      # alone so it keeps returning structured values.
      catp = "bat";
    };

    extraEnv = ''
      $env.DREADHEADNIX = if ($env.DREADHEADNIX? | is-empty) { "/etc/dreadheadnix" } else { $env.DREADHEADNIX }
      $env.CC = "clang"
      $env.CXX = "clang++"

      # API credentials come from sops-nix, which decrypts secrets/secrets.yaml
      # into /run/secrets at activation; never fall back to a plaintext file.
      # The guards keep a host without secrets (CI, or before bootstrap) booting.

      # Secrets need the age key restored before the first switch, and the `keys`
      # group is fixed at login: log out and back in, or run `newgrp keys`.
      # Later value changes only need a new shell.
      if ("/run/secrets/deepseek_api_key" | path exists) { $env.DEEPSEEK_API_KEY = (open --raw /run/secrets/deepseek_api_key | str trim) }
      if ("/run/secrets/openrouter_api_key" | path exists) { $env.OPENROUTER_API_KEY = (open --raw /run/secrets/openrouter_api_key | str trim) }
      if ("/run/secrets/anthropic_auth_token" | path exists) { $env.ANTHROPIC_AUTH_TOKEN = (open --raw /run/secrets/anthropic_auth_token | str trim) }
    '';

    extraConfig = ''
      # fzf + ripgrep — fuzzy search code and open in $EDITOR at the hit line.
      # fzf strips the ANSI codes rg emits, so the split sees plain path:line.
      def frg [...args: string] {
        let picked = (
          ^rg --line-number --no-heading --color=always ...$args
          | ^fzf --ansi --delimiter : --preview 'bat --color=always --highlight-line {2} {1}'
          | complete
        )
        if ($picked.stdout | is-empty) { return }
        let parts = ($picked.stdout | str trim | split row -n 3 ":")
        run-external $env.EDITOR $"+($parts.1)" $parts.0
      }

      # Open a file at the first section heading matching a fixed string, and
      # highlight that line:  bs docs/toolchain.md Languages
      # bat has no +N convention; the line range (-r N:) is what starts output
      # at a line. enumerate is 0-based, so add 1 for the file line number.
      def bs [file?: path, ...heading: string] {
        if ($file == null or ($heading | is-empty)) {
          if $nu.is-interactive {
            error make { msg: 'usage: bs <file> <heading text>' }
          } else {
            print -e 'usage: bs <file> <heading text>'
            exit 2
          }
        }
        let h = ($heading | str join ' ')
        let hits = (
          open --raw $file
          | lines
          | enumerate
          | where {|r| $r.item =~ '^#+\s' and ($r.item | str contains $h) }
        )
        if ($hits | is-empty) {
          error make { msg: $"bs: no heading matching '($h)' in ($file)" }
        }
        let n = (($hits | first | get index) + 1)
        ^bat --highlight-line $n -r $"($n):" $file
      }

      # This repo. On the installed system it is baked into the ISO and lands
      # at /etc/dreadheadnix; DREADHEADNIX overrides it for a dev checkout.
      def cfg [] { ^bat $"($env.DREADHEADNIX)/nixos/configuration.nix" }
      def cfgh [] { ^bat $"($env.DREADHEADNIX)/home-manager/home.nix" }
      def cfgt [] { ^bat $"($env.DREADHEADNIX)/docs/toolchain.md" }
      # Validate without switching: a bad option name or broken import fails
      # here rather than at the next rebuild. Pairs with `bs`.
      def cfgcheck [] { ^nixos-rebuild build --flake $"($env.DREADHEADNIX)#inspiron" }

      def zii [] { ^zoxide query -i }
    '';
  };

  # --- Prompt ---
  #
  # Starship rather than a hand-rolled prompt: it is the nushell integration
  # home-manager ships, and the palette matches the editor and terminal.
  programs.starship = {
    enable = true;
    enableNushellIntegration = true;
    settings = {
      add_newline = false;
      format = "$directory$git_branch$git_status$character";
      character = {
        success_symbol = "[❯](bold #23d18b)";
        error_symbol = "[❯](bold #f14c4c)";
      };
      directory = {
        style = "bold #0078d4";
        truncation_length = 3;
        truncate_to_repo = true;
      };
      git_branch = {
        style = "bold #bc3fbc";
        format = "[$branch]($style) ";
      };
      git_status = {
        style = "bold #e5e510";
        format = "([$all_status$ahead_behind]($style) )";
      };
    };
  };

  programs.fzf = {
    enable = true;
    enableNushellIntegration = true;
  };
  programs.zoxide = {
    enable = true;
    enableNushellIntegration = true;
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

      # imv is the Wayland-native viewer, so opening an image from a file
      # manager or a portal lands there instead of an unhandled MIME type.
      "image/png" = "imv.desktop";
      "image/jpeg" = "imv.desktop";
      "image/gif" = "imv.desktop";
      "image/webp" = "imv.desktop";
      "image/bmp" = "imv.desktop";
      "image/tiff" = "imv.desktop";
      "image/svg+xml" = "imv.desktop";
      "image/avif" = "imv.desktop";
    };
  };

  # --- Environment ---
  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
    # bat ships the OneHalfDark theme, the closest match to Dark Modern, so
    # `cat`/`catp` stay in the same family as the terminal and Neovim instead
    # of using Monokai Extended.
    BAT_THEME = "OneHalfDark";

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
    # store. The shell reads /run/secrets instead — see the guarded reads in
    # programs.nushell.extraEnv above.
  };

  # --- Cursor ---
  #
  # Bibata's Modern-Ice variant: the ice-blue tips match the #0078d4 accent
  # in the palette, and the dark body stays legible on both the dark
  # background and light windows. gtk.enable writes the GTK settings so
  # Wayland-native GTK apps agree with the session; Hyprland itself does not
  # read this (it is started by SDDM, not a home-manager session), so the same
  # theme is also exported in dotfiles/hypr/hyprland.lua.
  home.pointerCursor = {
    enable = true;
    name = "Bibata-Modern-Ice";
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
  # it is already the Dark Modern palette; this only stops apps from painting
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

  # Qt: qt6ct is the platform theme (exported in hyprland.lua), and these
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
    ".config/hypr/hyprland.lua".source = "${dotfiles}/hypr/hyprland.lua";
    ".config/kitty/kitty.conf".source = "${dotfiles}/kitty/kitty.conf";

    # Waybar. Plain dotfiles rather than programs.waybar: the home-manager
    # module renders its attrs to JSON and a Nix string for the CSS, which
    # makes the click commands and colour values harder to read. Keeping the
    # real files here also means `waybar -c dotfiles/waybar/config.jsonc -s
    # dotfiles/waybar/style.css` tests exactly what ships, without a rebuild.
    # Hyprland starts the bar with `hl.exec_cmd("waybar")`.
    ".config/waybar/config.jsonc".source = "${dotfiles}/waybar/config.jsonc";
    ".config/waybar/style.css".source = "${dotfiles}/waybar/style.css";
    # wofi is the launcher, the clipboard picker and every sysmenu menu; one
    # stylesheet keeps all three on the bar's palette.
    ".config/wofi/style.css".source = "${dotfiles}/wofi/style.css";

    # btop (the top replacement). btop resolves color_theme relative to its
    # own themes/ directory, so the theme ships next to btop.conf rather than
    # in a shared theme tree.
    ".config/btop/btop.conf".source = "${dotfiles}/btop/btop.conf";
    ".config/btop/themes/dark-modern.theme".source = "${dotfiles}/btop/themes/dark-modern.theme";

    # The theme wallpaper, as a generated raster PNG. `wallpaper --default`
    # copies it into ~/Pictures/wallpapers and applies it, so the store path
    # stays read-only and the file that awww reads is a normal writable image.
    ".local/share/wallpapers/onedark-boot.png".source = themeWallpaper;

    # Wallpapers are deliberately NOT here. They live in ~/Pictures/wallpapers
    # and are applied by the `wallpaper` helper, so swapping one is a command
    # rather than a rebuild — and the repo does not carry a multi-megabyte
    # binary that has to be committed again for every change.

    # jcode skills. ~/.jcode stays a real writable directory for auth, sessions
    # and caches; only the skills subtree is a read-only store symlink. Edit a
    # skill here and rebuild, rather than editing the installed copy.
    ".jcode/skills".source = "${dotfiles}/jcode/skills";

    # jcode startup context. The overlay is appended to every session's system
    # prompt, so it defines the root/worker operating model. The swarm prompt
    # replaces jcode's default delegation guidance and is appended to the swarm
    # tool description. Both are store links like the skills, so `/swarm-prompt
    # set` cannot write to them: edit here and rebuild instead.
    ".jcode/prompt-overlay.md".source = "${dotfiles}/jcode/prompt-overlay.md";
    ".jcode/swarm-prompt.md".source = "${dotfiles}/jcode/swarm-prompt.md";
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
  #
  # The long list lives in nix/dev-tools.nix so `nix develop` gets the same
  # binaries; only non-developer extras stay here.
  home.packages = (import ../nix/dev-tools.nix { inherit pkgs; }) ++ (with pkgs; [
    # jcode: pinned upstream release binary, patched for NixOS and wrapped with
    # --no-update so its self-updater cannot write into the store. See
    # pkgs/jcode.nix.
    jcode

    # Desktop: Discord is unfree, but nixpkgs.config.allowUnfree is set in
    # nixos/configuration.nix. The native client is what exposes the local
    # discord-ipc-0 socket that cord.nvim needs; a Discord tab in Chrome does
    # not, so Rich Presence has nowhere to connect.
    discord
    # Wayland-native image viewer; the default handler for image formats.
    imv
    fastfetch

    # Windows Server Core VM helper; the Python source stays in scripts/ so it
    # can be linted and run standalone. @virtioWin@ is substituted with the
    # virtio-win store path at build time; the wrapper execs it with python3.
    (pkgs.writeShellApplication {
      name = "win-core";
      runtimeInputs = with pkgs; [
        libvirt
        virt-manager
        virt-viewer
        xorriso
        openssh          # ssh + ssh-copy-id for `dev bootstrap`
        sshfs            # `dev mount`
        fuse3            # `dev umount` (fusermount3, also in sshfs's runtime)
        gnutar           # `dev sync` streams tar over ssh
      ];
      text = ''
        exec ${pkgs.python3}/bin/python3 ${pkgs.writeText "win-core.py"
          (builtins.replaceStrings [ "@virtioWin@" ] [ "${pkgs.virtio-win}" ]
            (builtins.readFile ../scripts/win-core.py))} "$@"
      '';
    })

    # Headless Windows access: xfreerdp for RDP; pwsh for host-side WinRM
    # sessions to the guest (the Enable-PSRemoting step in `win-core ps`),
    # not for anything run on the guest itself.
    freerdp
    powershell

    # snacks.image converts SVG/PDF via imagemagick+ghostscript;
    # utftex/latex2text back render-markdown unicode LaTeX math.
    imagemagick
    ghostscript
    libtexprintf
    python3Packages.pylatexenc
  ]);
}
