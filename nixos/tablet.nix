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
  # Waybar's slab is the reference — near-black aubergine baseplate, raised
  # keycaps, violet press, orange special press. wvkbd 0.19 has no per-surface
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
      --bg 140a1e \
      --fg 241236 --fg-sp 33194d \
      --press b967ff --press-sp ff7a2d \
      --text f6ecf8 --text-sp f6ecf8 \
      --fn "JetBrainsMono Nerd Font 14" \
      -H 360 -L 240 \
      "$@"
  '';

  # Toggle used by the Hyprland bind. wvkbd's own SIGRTMIN handler is the
  # toggle; the SIGRTMIN+8 spelling that used to live in hyprland.conf was a
  # different realtime signal, so the running keyboard never saw it and every
  # press spawned another copy.
  osk = pkgs.writeShellScriptBin "osk" ''
    set -eu
    if ${pkgs.procps}/bin/pgrep -x wvkbd-mobintl >/dev/null 2>&1; then
      ${pkgs.procps}/bin/pkill -RTMIN -x wvkbd-mobintl
    else
      exec ${wvkbd-themed}/bin/wvkbd-mobintl
    fi
  '';
in
{
  # Exposes the accelerometer over D-Bus as net.hadess.SensorProxy and pulls in
  # hid-sensor-hub for the initrd. On this Dell the sensor is in the base rather
  # than the display, so the naive orientation mapping can come out rotated;
  # iio-hyprland exposes --transform for exactly that correction.
  hardware.sensor.iio.enable = true;

  # Adds pkgs.iio-hyprland to the system PATH. It is a package, not a service,
  # so it is launched from hyprland.conf with `exec-once = iio-hyprland`.
  # It rotates touch and stylus devices alongside the monitor — rotating the
  # monitor alone would leave touch input in the original orientation.
  programs.iio-hyprland.enable = true;

  # On-screen keyboard for tablet mode: `osk` toggles the themed wvkbd-mobintl
  # (mobile international layout). There is no NixOS module.
  #
  # Note: wvkbd's --auto flag needs zwp_input_method_v2, which Hyprland does not
  # implement, so it is driven manually rather than automatically.
  environment.systemPackages = [ wvkbd-themed osk ];
}
