# 2-in-1 support: automatic screen rotation and an on-screen keyboard.
#
# Hyprland has no built-in auto-rotation, so this is the standard two-piece
# stack: iio-sensor-proxy reads the accelerometer, iio-hyprland listens on
# D-Bus and rotates the display. nixpkgs ships modules for both — notably
# programs.iio-hyprland, which also turns on hardware.sensor.iio for us
# (spelled out below anyway, since it is the load-bearing half).
{ pkgs, ... }:

let
  # wvkbd with the session palette baked into its command line. Only theme and
  # size flags: the layout stays the stock mobile-international one.
  #
  # Waybar's slab is the reference: dark baseplate, raised keycaps, blue press,
  # purple special press. wvkbd 0.19 has no per-surface
  # alpha (only --alpha for every colour) and no corner radius, so the keys are
  # opaque; translucency without the compositor's blur would only smear the
  # window behind the keyboard. Heights are pixels for the 1920x1200 panel:
  # 360 portrait, 240 landscape, roughly a phone keyboard's share of the
  # screen.
  #
  # The wrapper keeps the name wvkbd-mobintl and execs the real binary, so the
  # running process is still named wvkbd-mobintl and the toggle below can find
  # it with pgrep.
  wvkbd-themed = pkgs.writeShellScriptBin "wvkbd-mobintl" ''
    exec ${pkgs.wvkbd}/bin/wvkbd-mobintl \
      --bg 21252b \
      --fg 2c313c --fg-sp 3e4451 \
      --press 61afef --press-sp c678dd \
      --text abb2bf --text-sp abb2bf \
      --fn "Iosevka Nerd Font 14" \
      -H 360 -L 240 \
      "$@"
  '';

  # The on-screen keyboard entry point: `osk [show|hide|toggle]`, toggle by
  # default (Hyprland bind and Waybar button). wvkbd's SIGRTMIN handler flips
  # visibility; SIGUSR2 unconditionally shows (useful after a flip to hidden).
  # wvkbd is started detached so callers never block on a Wayland client.
  osk = pkgs.writeShellScriptBin "osk" ''
    set -eu
    start_wvkbd() {
      ${pkgs.util-linux}/bin/setsid ${wvkbd-themed}/bin/wvkbd-mobintl >/dev/null 2>&1 &
    }
    case "''${1:-toggle}" in
      show)
        if ${pkgs.procps}/bin/pgrep -x wvkbd-mobintl >/dev/null 2>&1; then
          ${pkgs.procps}/bin/pkill -USR2 -x wvkbd-mobintl
        else
          start_wvkbd
        fi
        ;;
      hide)
        ${pkgs.procps}/bin/pkill -x wvkbd-mobintl || true
        ;;
      toggle)
        if ${pkgs.procps}/bin/pgrep -x wvkbd-mobintl >/dev/null 2>&1; then
          ${pkgs.procps}/bin/pkill -RTMIN -x wvkbd-mobintl
        else
          start_wvkbd
        fi
        ;;
      *)
        echo "usage: osk [show|hide|toggle]" >&2
        exit 2
        ;;
    esac
  '';

  # Watches the "Intel HID switches" device for SW_TABLET_MODE and maps lid
  # folds to osk show/hide. Readable unprivileged via the input group.
  tablet-osk = pkgs.callPackage ../pkgs/tablet-osk { };

in
{
  # Exposes the accelerometer over D-Bus as net.hadess.SensorProxy and pulls in
  # hid-sensor-hub for the initrd. On this Dell the sensor is in the base rather
  # than the display, so the naive orientation mapping can come out rotated;
  # iio-hyprland exposes --transform for exactly that correction.
  hardware.sensor.iio.enable = true;

  # Adds pkgs.iio-hyprland to the system PATH. It is a package, not a service,
  # so it is launched from hyprland.lua with `hl.exec_cmd("iio-hyprland")`.
  # It rotates touch and stylus devices alongside the monitor — rotating the
  # monitor alone would leave touch input in the original orientation.
  programs.iio-hyprland.enable = true;

  # On-screen keyboard for tablet mode: hyprland.lua starts the tablet-osk
  # watcher at session start, `osk` starts the themed wvkbd and drives its
  # visibility, and the watcher maps lid folds to `osk show`/`osk hide`.
  #
  # Note: wvkbd's --auto flag needs zwp_input_method_v2, which Hyprland does not
  # implement, so it is driven manually rather than automatically.
  environment.systemPackages = [ wvkbd-themed osk tablet-osk ];
}
