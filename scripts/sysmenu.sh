#!/usr/bin/env bash
# wofi menus for the desktop bar: power, Wi-Fi, Bluetooth, volume and
# brightness. The Bluetooth menu can scan for and pair a new device, not just
# toggle the adapter or reconnect a paired one.
#
# Installed as `sysmenu` by nixos/configuration.nix, which also supplies wofi,
# nmcli, bluetoothctl, hyprctl and kitty on PATH. Each subcommand lists
# choices, lets wofi pick one, then acts on it.
#
# Two deliberate rules:
#   * Dismissing wofi (Escape) is not an error. It prints nothing and exits
#     non-zero; every menu treats that as "do nothing".
#   * Secrets never go through wofi. A Wi-Fi passphrase is typed into a real
#     terminal via `nmcli --ask`, because wofi echoes input and keeps history.
set -euo pipefail

usage() {
  cat <<'EOF'
usage: sysmenu <power|wifi|bluetooth|volume|brightness>

  power      suspend, log out of Hyprland, reboot or shut down
  wifi       connect to a visible network, or open nmcli's prompt
  bluetooth  scan for and pair a device, toggle the adapter, or
             connect/disconnect a paired device
  volume     mute the speakers or microphone, or set a volume preset
  brightness set a screen brightness preset
EOF
}

# Pick one line. Escape dismisses wofi: it exits non-zero with no output,
# which is a normal outcome here, not an error.
pick() {
  local prompt=$1
  shift
  printf '%s\n' "$@" | wofi --dmenu --prompt "$prompt" --width 380 --lines 12 || true
}

# The preset menus list far more rows than the short ones.
pick_tall() {
  local prompt=$1
  shift
  printf '%s\n' "$@" | wofi --dmenu --prompt "$prompt" --width 380 --lines 16 || true
}

power() {
  local choice
  choice=$(pick "Power" "Suspend" "Log out" "Reboot" "Shut down")
  case $choice in
    Suspend) systemctl suspend ;;
    "Log out") hyprctl dispatch exit ;;
    Reboot) systemctl reboot ;;
    "Shut down") systemctl poweroff ;;
  esac
}

# `nmcli -t -f SSID --escape no` prints exactly one raw field per line, so an
# SSID containing ':' survives. Duplicates are dropped but order is kept,
# which leaves the connected network (listed first) at the top.
wifi_ssids() {
  nmcli --escape no -t -f SSID device wifi list --rescan yes 2>/dev/null |
    awk 'NF && !seen[$0]++'
}

wifi() {
  local choice
  local -a ssids
  mapfile -t ssids < <(wifi_ssids)

  if ((${#ssids[@]} == 0)); then
    choice=$(pick "Wi-Fi" "Turn Wi-Fi on" "Open nmtui")
    case $choice in
      "Turn Wi-Fi on") nmcli radio wifi on ;;
      "Open nmtui") kitty -e nmtui ;;
    esac
    return 0
  fi

  choice=$(pick "Wi-Fi" "${ssids[@]}")
  [[ -n $choice ]] || return 0

  # A saved profile can be brought up silently. Anything else may need a
  # passphrase, so nmcli runs in kitty where it can ask.
  if nmcli --escape no -t -f NAME connection show | grep -Fxq -- "$choice"; then
    nmcli connection up id "$choice"
  else
    kitty -e nmcli --ask device wifi connect "$choice"
  fi
}

# Paired/known devices, one "Name (MAC)" per line. `bluetoothctl devices`
# emits "Device AA:BB:CC:DD:EE:FF Name", and read's last variable takes the
# rest of the line, so names with spaces are preserved.
bluetooth_devices() {
  local _ mac name
  while read -r _ mac name; do
    [[ -n $mac && -n $name ]] || continue
    printf '%s (%s)\n' "$name" "$mac"
  done < <(bluetoothctl devices 2>/dev/null)
}

# Bluez forgets unpaired devices when discovery stops, so scan in background.
bluetooth_stop_scan() {
  bluetoothctl scan off >/dev/null 2>&1 || true
  kill "$1" 2>/dev/null || true
  wait "$1" 2>/dev/null || true
}

bluetooth_scan() {
  local choice mac scan_pid
  local -a found

  bluetoothctl power on >/dev/null 2>&1 || true
  bluetoothctl --timeout 30 scan on >/dev/null 2>&1 &
  scan_pid=$!
  sleep 6
  mapfile -t found < <(bluetooth_devices)
  if ((${#found[@]} == 0)); then
    bluetooth_stop_scan "$scan_pid"
    return 0
  fi

  choice=$(pick "Pair device" "${found[@]}")
  mac=
  if [[ $choice =~ \(([0-9A-F:]{17})\)$ ]]; then
    mac=${BASH_REMATCH[1]}
  fi

  if [[ -n $mac ]]; then
    bluetoothctl pair "$mac" || echo "sysmenu: pair failed for $mac" >&2
    bluetoothctl trust "$mac" || true
    bluetoothctl connect "$mac" || echo "sysmenu: connect failed for $mac" >&2
  fi

  bluetooth_stop_scan "$scan_pid"
}

bluetooth() {
  local choice mac power_choice
  local -a devices

  if bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; then
    power_choice="Turn Bluetooth off"
  else
    power_choice="Turn Bluetooth on"
  fi

  mapfile -t devices < <(bluetooth_devices)
  choice=$(pick "Bluetooth" "$power_choice" "Scan for devices" "${devices[@]}")
  [[ -n $choice ]] || return 0

  case $choice in
    "Turn Bluetooth off") bluetoothctl power off ;;
    "Turn Bluetooth on") bluetoothctl power on ;;
    "Scan for devices") bluetooth_scan ;;
    *)
      if [[ $choice =~ \(([0-9A-F:]{17})\)$ ]]; then
        mac=${BASH_REMATCH[1]}
        if bluetoothctl info "$mac" 2>/dev/null | grep -q 'Connected: yes'; then
          bluetoothctl disconnect "$mac"
        else
          bluetoothctl connect "$mac"
        fi
      fi
      ;;
  esac
}

# Presets replace the scroll wheel in tablet mode. 150% is the cap the bar
# scrolls to, and the one these quiet speakers need.
volume() {
  local choice sink_toggle source_toggle n
  local -a choices

  if wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null | grep -q '\[MUTED\]'; then
    sink_toggle="Unmute"
  else
    sink_toggle="Mute"
  fi
  if wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null | grep -q '\[MUTED\]'; then
    source_toggle="Mic unmute"
  else
    source_toggle="Mic mute"
  fi

  choices=("$sink_toggle" "$source_toggle")
  for n in {0..100..10} 110 120 130 140 150; do
    choices+=("$n%")
  done

  choice=$(pick_tall "Volume" "${choices[@]}")
  case $choice in
    Mute | Unmute) wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle ;;
    "Mic mute" | "Mic unmute") wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle ;;
    *%) wpctl set-volume @DEFAULT_AUDIO_SINK@ "$choice" ;;
  esac
}

brightness() {
  local choice n
  local -a choices

  for n in {0..100..10}; do
    choices+=("$n%")
  done
  choices+=("Max")

  choice=$(pick_tall "Brightness" "${choices[@]}")
  case $choice in
    Max) brightnessctl -d intel_backlight set 100% ;;
    *%) brightnessctl -d intel_backlight set "$choice" ;;
  esac
}

case ${1:-} in
  power) power ;;
  wifi) wifi ;;
  bluetooth) bluetooth ;;
  volume) volume ;;
  brightness) brightness ;;
  -h | --help | "") usage ;;
  *)
    echo "sysmenu: unknown mode '$1'" >&2
    usage >&2
    exit 2
    ;;
esac
