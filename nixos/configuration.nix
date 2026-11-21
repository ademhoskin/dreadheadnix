# dreadheadnix — the laptop.
#   nixos-install  --flake /etc/dreadheadnix#inspiron
#   nixos-rebuild switch --flake /etc/dreadheadnix#inspiron
{ config, lib, pkgs, inputs, ... }:

let
  # Home Manager's fixed backup suffix (backupFileExtension) collides the
  # second time a managed path is replaced by a real file: activation then
  # aborts on "would be clobbered by backing up". That happens here because
  # `jcode setup-hotkey` rewrites ~/.config/hypr/hyprland.conf at runtime.
  # A timestamped backup keeps repeated replacements survivable.
  hmBackup = pkgs.writeShellScript "hm-backup" ''
    exec ${pkgs.coreutils}/bin/mv -- "$1" "$1.$(${pkgs.coreutils}/bin/date +%Y%m%d%H%M%S).bak"
  '';

  # The generated wallpaper and the greeter theme built on it. Both are needed
  # here because SDDM runs before any home-manager profile is loaded: the
  # greeter can only see store paths baked into the system closure.
  themeWallpaper = pkgs.callPackage ../pkgs/vaporwave-wallpaper.nix { };
  sddmTheme = pkgs.callPackage ../pkgs/sddm-vaporwave.nix { inherit themeWallpaper; };
in
{
  imports = [
    ./hardware.nix
    ./disko.nix
    ./tablet.nix

    inputs.home-manager.nixosModules.home-manager
  ];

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

    # iwd as NetworkManager's Wi-Fi backend — what this machine ran on Arch.
    # The concrete difference is WPS: NetworkManager has no WPS command at any
    # version, while iwd exposes `iwctl wsc <device> push-button`. It also
    # replaces wpa_supplicant for association itself.
    #
    # Weaker than wpa_supplicant on enterprise 802.1X (eduroam and similar) and
    # on some older hardware; fine for WPA2/WPA3 home networks.
    wireless.iwd.enable = true;
    networkmanager.wifi.backend = "iwd";
  };

  # --- Time ---
  # New York wall clock. NixOS keeps the hardware clock in UTC and applies the
  # offset here, so the RTC is unaffected by travel or DST.
  time.timeZone = "America/New_York";

  # --- User ---
  programs.zsh.enable = true;
  environment.shells = with pkgs; [ bash zsh ];
  users.defaultUserShell = pkgs.zsh;

  users.users.dreadheadcoder = {
    isNormalUser = true;
    description = "Adem Hoskin";
    shell = pkgs.zsh;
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
    # The waybar slab on the generated wallpaper; see dotfiles/sddm/vaporwave.conf
    # and pkgs/sddm-vaporwave.nix. A path rather than a theme name because the
    # theme lives in the store and is not part of sddm's own theme directory.
    theme = "${sddmTheme}/share/sddm/themes/vaporwave";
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
    jack.enable = true;
    wireplumber.enable = true;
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

  # Writable by the operator, traversable by minidlna.
  systemd.tmpfiles.rules = [
    "d /srv/media 0755 dreadheadcoder users -"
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

    # JetBrainsMono NF is the terminal/editor face. The rest are fallbacks so
    # glyphs outside the Nerd Font set — emoji, CJK punctuation, symbols in
    # waybar/wofi, PDF text — render as glyphs instead of boxes.
    fontconfig.defaultFonts = {
      monospace = [ "JetBrainsMono Nerd Font" "Noto Sans Mono" "DejaVu Sans Mono" ];
      sansSerif = [ "Noto Sans" "DejaVu Sans" "Liberation Sans" ];
      serif = [ "Noto Serif" "DejaVu Serif" "Liberation Serif" ];
      emoji = [ "Noto Color Emoji" ];
    };

    packages = with pkgs; [
      nerd-fonts.jetbrains-mono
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

    alacritty
    # The image-capable terminal. Alacritty has no inline-image protocol;
    # kitty implements its own, which is what makes `kitten icat` work.
    kitty
    kdePackages.dolphin
    # Wallpaper daemon. nixpkgs 26.05 renamed the attribute to `awww` and the
    # binaries followed; the old `swww` spelling is a deprecated alias that
    # evaluates with a warning.
    awww
    (writeShellApplication {
      name = "wallpaper";
      runtimeInputs = with pkgs; [ awww coreutils findutils ];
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
        alacritty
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
