# dreadheadnix

A NixOS configuration for a **Dell Inspiron 16 7630 2-in-1** (Intel 13th gen, Iris Xe, Intel AX211 Wi-Fi, touchscreen, 360° hinge).

Flake + home-manager + disko. Hyprland as the desktop, Neovim (LazyVim) as the editor. The installer is a **custom ISO with this repo baked in**, built by GitHub Actions, so installing is: boot the USB, run one command.

## Install

### 1. Flash a USB

```sh
./scripts/flash-usb.sh
```

This downloads the newest ISO, verifies its published checksum, lists removable disks, refuses to touch the disk holding `/`, and makes you type the device path back before writing.

The ISO it fetches **has already been installed successfully in a VM**. CI publishes a release only after the install rehearsal passes, so the download URL never serves an image that cannot install:

```
https://github.com/ademhoskin/dreadheadnix/releases/latest/download/dreadheadnix.iso
```

Use `-i ./local.iso` for a locally built image, or `-d /dev/sdX` to skip discovery. To do it by hand instead:

```sh
curl -fLO https://github.com/ademhoskin/dreadheadnix/releases/latest/download/dreadheadnix.iso
sudo dd if=dreadheadnix.iso of=/dev/sdX bs=4M status=progress oflag=sync
```

Building locally works too, if you have Nix: `nix build .#nixosConfigurations.installer.config.system.build.isoImage`

### 2. Boot the laptop from it and install

The live environment has NetworkManager, so `nmtui` gets you on Wi-Fi:

```sh
nmtui
sudo /etc/dreadheadnix/install.sh
```

`install.sh` shows you the target disk, makes you type the device path back to confirm, asks for your account password, then partitions with disko and runs `nixos-install`. **It erases the whole disk.**

It installs the **no-secrets** variant (`inspironNoSecrets`). `nixos-install` runs the activation script, and sops-nix cannot decrypt without the age key, which is not on a fresh target yet. Secrets are switched on after the first boot.

Override the defaults if needed: `DISK=/dev/nvme0n1 MOUNT=/mnt sudo -E /etc/dreadheadnix/install.sh`

### 3. Reboot, restore the age key, enable secrets

```sh
sudo reboot
```

Restore the age key first (see [After install](#after-install)), then switch to the secrets-enabled output:

```sh
sudo nixos-rebuild switch --flake /etc/dreadheadnix#inspiron
```

The repo is baked into the installed system too, at `/etc/dreadheadnix` — but as
a **frozen store path**, not a checkout. It is the commit the ISO was built from,
so rebuilding from it is idempotent rather than an update.

Rebuild from it when you want known-good, offline, or to roll back:

```sh
sudo nixos-rebuild switch --flake /etc/dreadheadnix#inspiron
```

Update to the latest push by pointing at something that moves:

```sh
sudo nixos-rebuild switch --flake github:ademhoskin/dreadheadnix#inspiron
```

## Rehearse it first

disko is whole-disk destructive and there is no undo, so test the flow in a VM before touching real hardware. Boot the ISO in QEMU and install onto a throwaway disk:

```sh
./scripts/qemu-run.sh --cdrom ./dreadheadnix.iso --disk ./test.qcow2 --ram 8192
```

Then run `install.sh` inside the VM against `/dev/vda`, not `/dev/nvme0n1` — `qemu-run.sh` attaches disks as virtio-blk, so the guest sees `vda` where the laptop has `nvme0n1`. (The CI rehearsal attaches its disk as NVMe instead, so there it is `/dev/nvme0n1` and matches the laptop exactly.)

## Windows in a VM

This laptop also runs a Windows Server Core guest rootlessly (no sudo), managed by the installed `win-core` command. See [docs/windows-core.md](docs/windows-core.md).

## What CI actually checks

Two jobs, and they check very different things.

**`build-iso`** evaluates the whole configuration and builds the ISO. This is where a wrong option name or a broken module import fails — worth having, because there is no Nix on the development machine, so nothing else evaluates it.

**`install-test`** is the one that matters for safety. It boots the ISO under UEFI in QEMU against a blank disk, runs `install.sh` for real, then reboots into the installed system and asserts it came up. It is the only thing that ever executes `install.sh`, which is otherwise the most dangerous file here with zero coverage.

It uses two CI-only flake outputs, `installerTest` and `inspironTest`, which differ from the real ones only in SSH policy and hostname — that is how the job gets a shell to drive the install with, and the hostname is how it proves it reached the installed system rather than the live image. The disk layout, `install.sh`, `nixos-install` and the bootloader are identical, so the rehearsal exercises the same code path you will.

The rehearsal installs `inspironTest`, which has secrets **off** — so it covers the no-secrets install output and not the `#inspiron` activation path that decrypts sops secrets. That path is only exercised on real hardware after the age key is restored; there is deliberately no CI secrets-on harness.

A green `build-iso` means "this should install". A green `install-test` means "this does install". Neither says anything about the hardware — only the laptop can tell you that.

## Repo layout

| Path | Purpose |
| --- | --- |
| `flake.nix` | Inputs and the systems: `inspiron` (laptop, secrets on), `inspironNoSecrets` (what `install.sh` installs) and `installer` (the ISO) |
| `nixos/configuration.nix` | The laptop: users, services, desktop, home-manager wiring |
| `nixos/hardware.nix` | Intel 13th gen laptop specifics — firmware, microcode, VA-API, initrd modules |
| `nixos/disko.nix` | Disk layout: GPT, 1 GiB ESP, Btrfs with `@root`/`@home`/`@nix`/`@log` |
| `nixos/tablet.nix` | 2-in-1 support: accelerometer rotation + on-screen keyboard |
| `nixos/installer.nix` | The custom ISO: bakes the repo in at `/etc/dreadheadnix` |
| `home-manager/home.nix` | Shell (bash), git, starship, Neovim, jcode, dev toolchain |
| `pkgs/jcode.nix` | Pinned jcode release binary, patched for NixOS |
| `pkgs/tmux.nix` | tmux from master, over nixpkgs' 3.8, so pane images work |
| `pkgs/sddm-modus-vivendi-tinted.nix` | sddm-astronaut with the Modus Vivendi Tinted palette and generated wallpaper, as the greeter theme |
| `docs/toolchain.md` | Every dev tool: what it is, how to use it, and what it's wired into |
| `docs/windows-core.md` | Windows Server Core VM via `win-core`: rootless KVM, install, SSH/RDP/EMS, virtio, snapshots |
| `scripts/win-core.py` | Installed as `win-core`: rootless Windows Server Core VM helper |
| `install.sh` | Runs on the ISO: disko, then `nixos-install` |
| `scripts/flash-usb.sh` | Downloads the published ISO, verifies it, writes it to a USB |
| `scripts/wallpaper.sh` | Installed as `wallpaper`: apply/list/randomise/restore the desktop image |
| `scripts/sysmenu.sh` | Installed as `sysmenu`: wofi menus for power, Wi-Fi and Bluetooth |
| `dotfiles/` | Hyprland, waybar, wofi, kitty, tmux, btop, sddm, nvim, wallpaper art, agent rules, jcode skills (bash and starship config live in `home.nix`) |
| `.github/workflows/iso.yml` | Builds and uploads the ISO |

## Dev shell

`nix develop` gives the same toolchain the home-manager profile installs,
because both read the list in `nix/dev-tools.nix`. So `nix develop -c nvim`
starts the editor with the same language servers, formatters and compilers as
the installed system.

## Editor and terminal

**Neovim** (LazyVim) is the editor. `dotfiles/nvim/` holds the config. Its
`lazyvim.json` and `lazy-lock.json` are seeded as *writable* copies on first
activation rather than symlinked, because LazyVim rewrites both at runtime and a
read-only store path would break plugin changes. That is also why
`~/.config/nvim` is symlinked file-by-file rather than as a whole directory.

`config.lsp` restores `:LspInfo`, `:LspStart`, `:LspStop` and `:LspRestart`.
Neovim does not ship them, and `nvim-lspconfig` removed its copies.

AI completion is **Minuet**, configured in
`dotfiles/nvim/lua/plugins/minuet.lua` against OpenRouter's chat API.
`<Tab>` stays with LazyVim for snippet jumps and indentation. `<S-Tab>` accepts
the whole suggestion, `<A-y>` one line, `<A-z>` N lines, `<A-n>`/`<A-p>` cycle,
and `<A-e>` dismisses. Minuet has no word-level accept, so there is no `<A-w>`
binding.

**jcode** is the coding-agent harness, packaged from the upstream v1.1.2 Linux
release in `pkgs/jcode.nix` and wrapped with `--no-update` so it cannot try to
write into the Nix store. Its skills are in `dotfiles/jcode/skills`, symlinked
to `~/.jcode/skills`; run `jcode` then `/skills` to see them. jcode keeps its
own login; Minuet reads `OPENROUTER_API_KEY`, falling back to that file.

**Kitty** is the terminal that `Super+Return` opens, because it natively
speaks the kitty graphics protocol and can draw images inline
(`kitten icat shot.png`), and 0.50+ has Wayland touchscreen support
(tap=click, swipe=scroll, hold-drag=select). It uses the Modus Vivendi Tinted
palette; `$terminal` in `dotfiles/hypr/hyprland.lua` selects the default, and
`dotfiles/kitty/kitty.conf` is symlinked to `~/.config/kitty/`.

## Desktop bar

**Waybar** sits at the top of the Hyprland session: workspaces and the focused
window on the left, the clock in the middle, and the tray, idle inhibitor,
volume, Wi-Fi, Bluetooth, brightness, CPU temperature, battery and power button
on the right. `dotfiles/waybar/config.jsonc` and `style.css` are symlinked to
`~/.config/waybar/`, and `hl.exec_cmd("waybar")` in `dotfiles/hypr/hyprland.lua`
starts it.

The bar uses one font, Iosevka Nerd Font, for both text and icons, on a
floating slab of dark slate glass: rounded corners, a faint neutral border and
a single selection-blue active pill, with Hyprland's blur layer rule behind it.
The palette is shared with kitty, tmux, btop and Neovim.
Module backends are the ones the machine
actually runs: `wpctl` for audio (there is no `pactl`), NetworkManager for
Wi-Fi, `bluetoothctl` for Bluetooth, and sysfs for the battery, backlight and
CPU package sensor.

Clicks and scrolls:

| Module | Action |
| --- | --- |
| Workspaces | Click to switch, wheel to walk workspaces |
| Clock | Hover for the date and a month calendar |
| Volume | Click to mute, wheel to change volume (capped at 150%) |
| Network | Click for `sysmenu wifi` |
| Bluetooth | Click for `sysmenu bluetooth` |
| Brightness | Wheel to change it |
| Power | Click for `sysmenu power` |

`sysmenu` is `scripts/sysmenu.sh`, installed by `nixos/configuration.nix` with
its own `PATH`. The Bluetooth menu can also scan for new devices and pair the
one you pick. A Wi-Fi network that needs a passphrase opens
`nmcli --ask` in kitty rather than asking through wofi, so the secret is
never echoed or kept in wofi's history. `dotfiles/wofi/style.css` gives wofi
the same font and palette as the bar, so the launcher and these menus do not
fall back to the stock GTK theme.

Keybinds: `Super+W` opens Chrome, `Super+B` reloads a running waybar after a
rebuild (the running process keeps the old store paths open, so the new files
only take effect on reload), and `Super+Shift+P` opens the power menu. To try
config changes without switching:

```sh
waybar -c dotfiles/waybar/config.jsonc -s dotfiles/waybar/style.css
```

## Fonts and wallpaper

Fonts are system-wide in `nixos/configuration.nix`, so SDDM and the Hyprland
session get them too. Iosevka Nerd Font is the monospace face; Noto
Sans/Serif/Mono, Noto Color Emoji, DejaVu, Liberation, Symbols Nerd Font and
Font Awesome cover everything outside the Nerd Font glyph set.

```sh
fc-match monospace              # expect Iosevka Nerd Font
fc-list | grep -i 'Noto Color Emoji'
```

A font nixpkgs does not package (SF Mono, for example) can be dropped into
`~/.local/share/fonts` and picked up with `fc-cache -f`. It stays outside the
store and survives rebuilds.

The theme wallpaper is a **raster PNG generated at build time**, not a
committed image or an SVG: `pkgs/modus-wallpaper.nix` draws a dark
Modus Vivendi Tinted backdrop with ImageMagick and emits a 3840x2400 PNG.
Home-manager symlinks it to `~/.local/share/wallpapers/modus-boot.png`.
Because the store path is read-only, `wallpaper` copies it into
`~/Pictures/wallpapers` before applying it through the `awww` daemon (the
renamed `swww`), and remembers the result in `~/.config/awww/current`:

```sh
wallpaper --default                                    # the shipped theme image
wallpaper ~/Downloads/foo.jpg                          # install and apply
wallpaper --list                                       # what is installed
wallpaper --random                                     # pick one
wallpaper --restore                                    # what Hyprland runs at login
```

The binaries are `awww`/`awww-daemon`; nixpkgs' `swww` is only a deprecated
alias for the package that warns and resolves to `awww`, so scripts call
`awww` directly. Swapping an image is a command, not a rebuild or a commit.

## 2-in-1 notes

- **Rotation** comes from `iio-sensor-proxy` plus `iio-hyprland`, which rotates the display *and* the touch/stylus devices together. On this Dell the accelerometer is in the base rather than the display; if rotation comes out inverted, change the `hl.exec_cmd("iio-hyprland")` call in `dotfiles/hypr/hyprland.lua` to `hl.exec_cmd("iio-hyprland --transform 3,0,1,2")`.
- **On-screen keyboard**: `Super+Escape` and the Waybar keyboard button (`custom/keyboard`) toggle `wvkbd`. Folding the lid back into tablet mode auto-shows it and folding it back out hides it via the `SW_TABLET_MODE` switch, not `zwp_input_method_v2`.
- Disabling the physical keyboard when the lid is folded back is not configured. That needs udev/libinput plumbing on the hinge sensor.

## Agent rules

jcode is the agent harness. Its global rules live in
`dotfiles/jcode/prompt-overlay.md`, symlinked to `~/.jcode/prompt-overlay.md`
and appended to every session's system prompt. They cover code style,
commenting, doc-comment conventions, commit format and reporting for every
project, not just this one.

The repo-specific rules are in `CLAUDE.md`, with `AGENTS.md` as a symlink to it
so jcode loads them from the repo root.

`~/.jcode` itself is **not** symlinked, so harness session state stays
writable.

## Secrets

This repo is **private**, but nothing secret goes in it in plaintext anyway.

- The account password is hashed at install time by `install.sh` and written to `/var/lib/nixos-secrets/passwd` on the target. `nixos/configuration.nix` points at it via `hashedPasswordFile`.
- API credentials live in `secrets/secrets.yaml`, encrypted with
  [sops](https://github.com/getsops/sops) and
  [age](https://github.com/FiloSottile/age). The age private key is **not** in
  the repo: it sits at `~/.config/sops/age/keys.txt` (mode `0600`).

  **Back that key up.** It is the only thing that can decrypt the committed
  secret file; lose it and the secrets are unrecoverable, even though the
  ciphertext stays in git.

  Edit the file in place, never by hand:

  ```sh
  sops secrets/secrets.yaml
  ```

  sops-nix decrypts it at activation and the values appear at
  `/run/secrets/<name>` (`deepseek_api_key`, `openrouter_api_key`,
  `anthropic_auth_token`). Bash reads them at shell
  start; nothing is baked into the world-readable store.

  A switch or boot with secrets enabled needs the age key present at
  `/home/dreadheadcoder/.config/sops/age/keys.txt`. Evaluation succeeds without
  it; activation fails. That is why `install.sh` installs `inspironNoSecrets`
  and the key is restored before switching to `#inspiron`. The CI-only
  `inspironTest` output always uses `secretsEnable = false`.

## After install

### 1. Required: restore the age key

Nothing decrypts without the age key, and the repo only carries ciphertext. The installer leaves it out and installs `inspironNoSecrets`, so secrets stay off until you do this. Copy the key back from wherever you backed it up:

```sh
install -Dm600 /dev/null ~/.config/sops/age/keys.txt
# paste the backup, or copy it into place, then:
chmod 600 ~/.config/sops/age/keys.txt
```

Then switch to the secrets-enabled output:

```sh
sudo nixos-rebuild switch --flake /etc/dreadheadnix#inspiron
```

That switch adds you to the `keys` group. Supplementary groups are fixed at login, so log out and back in (or run `newgrp keys`) before a shell can reach `/run/secrets`; later secret value changes only need a new shell.

After it, `/run/secrets/openrouter_api_key` should exist and a new shell should have `OPENROUTER_API_KEY`, which `dotfiles/nvim/lua/plugins/minuet.lua` prefers, falling back to the file itself. jcode keeps its own login; check it with `jcode auth status`.

### 2. Rebuild offline, or move forward

```sh
sudo nixos-rebuild switch --flake /etc/dreadheadnix#inspiron
```

That is **not an update.** `/etc/dreadheadnix` is a store path baked into the ISO, frozen at the commit it was built from. Rebuilding from it is idempotent, and it works with no network — which makes it the fallback when a newer build breaks something.

To actually move forward, point at something that moves:

```sh
sudo nixos-rebuild switch --flake github:ademhoskin/dreadheadnix#inspiron
```

### 3. Verify the hardware

CI proves the config evaluates. It cannot prove any of this, because it has no Dell:

```sh
lspci -k | grep -A3 -i network   # Wi-Fi: expect AX211 with iwlwifi in use
aplay -l                         # audio: expect a SOF device, not "no soundcards"
bluetoothctl show                # expect a controller, not "No default controller"
hyprctl devices                  # touchscreen: expect a touch entry
pgrep -a iio-hyprland            # rotation listener is running
systemctl suspend                # suspend: should resume on the power button
sudo fwupdmgr get-devices        # firmware: devices listed for capsule updates
```

Then fold the lid back and check the screen rotates, and press `Super+Escape` for the on-screen keyboard.

If rotation comes out **inverted**, the accelerometer is in the base rather than the display. Change the `hl.exec_cmd("iio-hyprland")` call in `dotfiles/hypr/hyprland.lua` to:

```
hl.exec_cmd("iio-hyprland --transform 3,0,1,2")
```

Webcam is the one item with no reliable way to check from here — try any video app.

## Known gaps

- **Webcam** is unverified. Some 13th-gen Dells route the camera through IPU6, which needs extra configuration.
- **Hibernation** is not set up. `zramSwap` covers memory pressure, and `criticalPowerAction` is `PowerOff` because there is no disk swap to hibernate into. Adding a swap partition would enable it.
- The two `hl.window_rule({...})` calls in `dotfiles/hypr/hyprland.lua` use Hyprland 0.57's Lua matcher/effect tables. Older v1 spellings are rejected at startup, so do not simplify them back.
