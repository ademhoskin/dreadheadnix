# dreadheadnix — the laptop.
#   nixos-install  --flake /etc/dreadheadnix#inspironNoSecrets
#   nixos-rebuild switch --flake /etc/dreadheadnix#inspiron
{ lib, pkgs, inputs, secretsEnable ? true, ... }:

let
  # Home Manager's fixed backup suffix (backupFileExtension) collides the
  # second time a managed path is replaced by a real file: activation then
  # aborts on "would be clobbered by backing up". That happens here because
  # `jcode setup-hotkey` cannot rewrite ~/.config/hypr/hyprland.lua (jcode
  # 1.1.2 only knows hyprland.conf), so the managed block is checked in here.
  # A timestamped backup keeps repeated replacements survivable.
  hmBackup = pkgs.writeShellScript "hm-backup" ''
    exec ${pkgs.coreutils}/bin/mv -- "$1" "$1.$(${pkgs.coreutils}/bin/date +%Y%m%d%H%M%S).bak"
  '';

  # The generated wallpaper and the greeter theme built on it. Both are needed
  # here because SDDM runs before any home-manager profile is loaded: the
  # greeter can only see store paths baked into the system closure.
  themeWallpaper = pkgs.callPackage ../pkgs/modus-wallpaper.nix { };
  sddmTheme = pkgs.callPackage ../pkgs/sddm-modus-vivendi-tinted.nix { inherit themeWallpaper; };
in
{
  imports = [
    ./hardware.nix
    ./disko.nix
    ./tablet.nix

    inputs.home-manager.nixosModules.home-manager
    # Imported unconditionally; the secrets themselves gate on secretsEnable.
    inputs.sops-nix.nixosModules.sops
  ] ++ lib.optional secretsEnable {
    # Decrypted at activation with the age key; without it activation fails, so install uses `inspironNoSecrets`.
    sops = {
      age.keyFile = "/home/dreadheadcoder/.config/sops/age/keys.txt";
      defaultSopsFile = ../secrets/secrets.yaml;

      secrets = {
        deepseek_api_key = { owner = "dreadheadcoder"; mode = "0400"; };
        openrouter_api_key = { owner = "dreadheadcoder"; mode = "0400"; };
        anthropic_auth_token = { owner = "dreadheadcoder"; mode = "0400"; };
      };
    };

    # sops-nix puts /run/secrets.d at root:keys 0751, so the user needs the
    # group to traverse it and reach the generated /run/secrets symlinks.
    users.users.dreadheadcoder.extraGroups = [ "keys" ];
  };

  nixpkgs.config.allowUnfree = true;

  # See pkgs/tmux.nix: nixpkgs' tmux drops the APC sequences that carry kitty
  # graphics, so inline images cannot survive a pane. `tmux = prev.tmux` is
  # passed explicitly because resolving it from the final package set would be
  # the overlay's own definition of tmux and recurse.
  nixpkgs.overlays = [
    (final: prev: {
      tmux = final.callPackage ../pkgs/tmux.nix {
        tmux = prev.tmux;
        tmux-src = inputs.tmux-src;
      };
    })
  ];

  nix = {
    settings = {
      experimental-features = [ "nix-command" "flakes" ];
      auto-optimise-store = true;
    };
    # The flake is the source of truth; a channel profile would just go stale.
    channel.enable = false;
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 30d";
    };
  };

  boot.loader.systemd-boot = {
    enable = true;
    # A 1 GiB ESP will not hold many generations; prune rather than fill /boot.
    configurationLimit = 10;
    editor = false;
  };
  boot.loader.efi = {
    # Needed for a real NVRAM boot entry (without it Dell firmware may not list
    # NixOS in the boot order) and for fwupd capsule updates.
    canTouchEfiVariables = true;
    efiSysMountPoint = "/boot";
  };

  zramSwap = {
    enable = true;
    memoryPercent = 50;
  };

  # RAM-backed /tmp. Capped so a runaway build cannot eat all memory.
  boot.tmp.useTmpfs = true;
  boot.tmp.tmpfsSize = "4G";

  networking = {
    hostName = "inspiron";
    networkmanager.enable = true;

    # wpa_supplicant rather than iwd: better supported on this AX211; WPS via `wpa_cli wps_pbc`.
    wireless.iwd.enable = false;
    networkmanager.wifi.backend = "wpa_supplicant";
  };

  # --- Time ---
  # New York wall clock. NixOS keeps the hardware clock in UTC and applies the
  # offset here, so the RTC is unaffected by travel or DST.
  time.timeZone = "America/New_York";

  # --- User ---
  environment.shells = with pkgs; [ bashInteractive ];

  users.users.dreadheadcoder = {
    isNormalUser = true;
    description = "Adem Hoskin";
    shell = pkgs.bashInteractive;
    extraGroups = [
      "wheel"
      "networkmanager"
      "audio"
      "video"
      "docker"
      "libvirtd"
      "kvm"
      "input"
      "render"
    ];
    # The hash is generated at install time by ./install.sh and written outside
    # the repo. This repo is public — a plaintext or default password here would
    # hand out a working wheel-group credential to anyone who reads it.
    hashedPasswordFile = "/var/lib/nixos-secrets/passwd";
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPHyO66WwXWsIQi4Tn4Dy/XlO7m3jkfrsv+og2IqXd2L ademjhoskin@gmail.com"
    ];
  };

  # --- Desktop ---
  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
    # The waybar slab on the generated wallpaper; see dotfiles/sddm/modus-vivendi-tinted.conf
    # and pkgs/sddm-modus-vivendi-tinted.nix. A path rather than a theme name
    # because the theme lives in the store and is not part of sddm's own dir.
    theme = "${sddmTheme}/share/sddm/themes/modus-vivendi-tinted";
    # sddm-astronaut is QML: it imports QtMultimedia (video backgrounds) and
    # QtQuick.Effects, and offers a virtual keyboard. Listing the modules here
    # puts them on the greeter's QML import path even though our theme only
    # uses the static-image path.
    extraPackages = with pkgs.qt6; [ qtmultimedia qtsvg qtvirtualkeyboard ];
  };
  # SDDM appends ".desktop" to this; nothing sets it for us, and without it
  # SDDM picks its own default session.
  services.displayManager.defaultSession = "hyprland";
  programs.hyprland.enable = true;

  security.polkit.enable = true;
  security.rtkit.enable = true;

  # --- Audio ---
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    wireplumber.enable = true;
    # Keep Bluetooth headsets on A2DP stereo: with autoswitch off no headset mic
    # is exposed, so apps use the laptop mic instead of pulling the card into
    # mono call mode.
    wireplumber.extraConfig."51-bluetooth-no-autoswitch" = {
      "wireplumber.settings" = {
        "bluetooth.autoswitch-to-headset-profile" = false;
      };
    };
  };

  # --- Gaming ---
  # Steam carries Valve's Proton, which is the supported way to run Windows
  # games and .exe files here. The module also enables 32-bit graphics and
  # 32-bit PipeWire ALSA, both required by Proton. GE-Proton is the fallback
  # for titles that stock Proton mishandles.
  programs.steam = {
    enable = true;
    extraCompatPackages = [ pkgs.proton-ge-bin ];
  };

  # --- Media ---
  #
  # DLNA for the Roku. Roku's "Media Player" channel browses UPnP/DLNA servers,
  # so this is how files get onto the TV without a proprietary protocol (Roku
  # has no Google Cast, and its AirPlay support is model-dependent).
  #
  # /srv/media rather than a home directory: minidlna runs as its own
  # unprivileged user, and a home directory is mode 0700. The module relaxes
  # ProtectHome for /home paths, but it cannot fix permissions, so the daemon
  # still would not be able to read the files.
  services.minidlna = {
    enable = true;
    openFirewall = true;   # SSDP 1900/udp + HTTP 8200/tcp
    settings = {
      friendly_name = "dreadheadnix";
      media_dir = [ "/srv/media" ];   # untyped: audio, video and pictures
      # Pick up files added after startup without a rescan.
      inotify = "yes";
    };
  };

  # SilverBullet note server. The module's ExecStartPre mkdirs spaceDir as
  # root, so tmpfiles creates it owned by the operator first.
  services.silverbullet = {
    enable = true;
    # nixpkgs' silverbullet is 2.12.1, which predates the MCP endpoint.
    package = pkgs.callPackage ../pkgs/silverbullet.nix { };
    spaceDir = "/home/dreadheadcoder/silverbullet";
    user = "dreadheadcoder";
    group = "users";
    listenAddress = "127.0.0.1";
    listenPort = 3000;
  };

  # The module sets no systemd path; runtime Chrome detection needs chromium and
  # managed revisions need git.
  systemd.services.silverbullet = {
    path = with pkgs; [ chromium git ];
    environment.SB_CHROME_PATH = "${pkgs.chromium}/bin/chromium";
  };

  # Operator-owned data dirs; minidlna needs to traverse /srv/media.
  systemd.tmpfiles.rules = [
    "d /srv/media 0755 dreadheadcoder users -"
    "d /home/dreadheadcoder/silverbullet 0755 dreadheadcoder users -"
  ];

  # --- Peripherals and services ---
  services.printing.enable = true;
  services.avahi = {
    enable = true;
    # nssmdns was renamed; nssmdns4 is the current spelling.
    nssmdns4 = true;
    openFirewall = true;
  };

  virtualisation.libvirtd.enable = true;
  programs.virt-manager.enable = true;
  virtualisation.docker.enable = true;
  virtualisation.podman.enable = true;

  # Lets prebuilt/FHS binaries (rustup, bun, LSP servers fetched by Mason) run.
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [ zlib stdenv.cc.cc.lib openssl ncurses ];
  };

  fonts = {
    fontconfig.enable = true;

    # Iosevka NF is the terminal and editor face. The rest are fallbacks so
    # glyphs outside the Nerd Font set — emoji, CJK punctuation, symbols in
    # waybar/wofi, PDF text — render as glyphs instead of boxes.
    fontconfig.defaultFonts = {
      monospace = [ "Iosevka Nerd Font" "Noto Sans Mono" "DejaVu Sans Mono" ];
      sansSerif = [ "Noto Sans" "DejaVu Sans" "Liberation Sans" ];
      serif = [ "Noto Serif" "DejaVu Serif" "Liberation Serif" ];
      emoji = [ "Noto Color Emoji" ];
    };

    packages = with pkgs; [
      nerd-fonts.iosevka
      nerd-fonts.symbols-only   # icon fallback for waybar/wofi
      noto-fonts
      noto-fonts-color-emoji
      dejavu_fonts
      liberation_ttf
      font-awesome
    ];
  };

  # Needed by the Hyprland session (autostart and binds) before the user
  # environment exists, so these live on the system PATH rather than in
  # home-manager.
  environment.systemPackages = with pkgs; [
    git
    curl
    wget
    jq

    # The terminal. Kitty speaks the kitty graphics protocol for inline images.
    kitty
    kdePackages.dolphin
    # Dolphin's archive integration. Ark supplies the right-click Compress and
    # Extract actions plus the archive part; kio-extras, already a Dolphin
    # dependency, lets Dolphin browse archives as folders. `rar` is unfree and
    # only needed to create .rar files, unrar above extracts them.
    kdePackages.ark
    rar
    # Wallpaper daemon. nixos-unstable renamed the attribute to `awww` and the
    # binaries followed; the old `swww` spelling is a deprecated alias that
    # evaluates with a warning.
    awww
    (writeShellApplication {
      name = "wallpaper";
      runtimeInputs = with pkgs; [ awww coreutils findutils mpvpaper ];
      text = builtins.readFile ../scripts/wallpaper.sh;
    })
    # Menus behind the bar's network, Bluetooth and power modules (and the
    # SUPER+SHIFT+P keybind). wofi, nmcli and bluetoothctl are only on PATH
    # inside the wrapper, which is why they are listed here even though wofi
    # is also installed above.
    (writeShellApplication {
      name = "sysmenu";
      runtimeInputs = with pkgs; [
        wofi
        networkmanager
        bluez
        systemd
        hyprland
        kitty
        gawk
        gnugrep
      ];
      text = builtins.readFile ../scripts/sysmenu.sh;
    })
    waybar
    wofi
    cliphist
    wl-clipboard
    hyprshot
    brightnessctl
    qt6Packages.qt6ct
    # BitTorrent client (Qt, matches the Dolphin/Qt desktop).
    qbittorrent

    # Browser. Google Chrome, with VA-API hardware decode switched on. The
    # nixpkgs wrapper already links libva and sets the driver runpath, but it
    # takes libva support for granted rather than enabling the decoder, so
    # without these feature flags video decodes on the CPU.
    (google-chrome.override {
      commandLineArgs = "--enable-features=VaapiVideoDecodeLinuxGL,VaapiVideoDecoder";
    })

    qemu
    qemu-utils
    virt-viewer

    zip
    p7zip
    unzip
    unrar

    # Run a Windows .exe from a terminal without Steam. umu supplies the Steam
    # runtime Proton needs, and PROTONPATH points at the same GE-Proton the
    # Steam configuration uses. The prefix defaults to ~/Games/umu/umu-default
    # and is created on first run.
    umu-launcher
    (writeShellApplication {
      name = "proton-run";
      runtimeInputs = [ umu-launcher ];
      text = ''
        export PROTONPATH=${proton-ge-bin.steamcompattool}
        exec umu-run "$@"
      '';
    })
  ];

  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
    };
  };

  # The repo, on the installed system. nixos/installer.nix sets this for the
  # live ISO, but that module is only imported by `installer`/`installerTest` —
  # without this entry here, nixos-install copies nothing to the target and
  # `nixos-rebuild switch --flake /etc/dreadheadnix#inspiron` fails with "path
  # does not exist". This is what makes post-install updates work with no clone.
  environment.etc."dreadheadnix".source = inputs.self.outPath;

  # --- Home Manager ---
  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupCommand = "${hmBackup}";
    users.dreadheadcoder = import ../home-manager/home.nix;
  };

  system.stateVersion = "26.05";
}
