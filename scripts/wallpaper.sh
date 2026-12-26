#!/usr/bin/env bash
# Set, remember, or restore the desktop wallpaper.
#
# This script is installed as `wallpaper`; the daemon and client it drives are
# `awww`/`awww-daemon` after the upstream rename. nixpkgs' `swww` is only a
# deprecated alias for the package, so the commands below call `awww`.
# Live wallpapers instead play through mpvpaper on the background layer.
set -euo pipefail

wallpaper_dir=${WALLPAPER_DIR:-"$HOME/Pictures/wallpapers"}
# Raster wallpapers shipped by home-manager. The theme image is generated at
# build time by pkgs/modus-wallpaper.nix into this read-only store path.
seed_dir="${XDG_DATA_HOME:-$HOME/.local/share}/wallpapers"
seed_image="$seed_dir/modus-boot.png"
state_dir="${XDG_CONFIG_HOME:-$HOME/.config}/awww"
state_file="$state_dir/current"
live_file="$state_dir/live"
live_pid_file="$state_dir/live.pid"
# Cover mode by default: 16:9 sources on this 16:10 panel would letterbox.
live_mpv_opts=${WALLPAPER_LIVE_MPV_OPTS:-"loop no-audio hwdec=auto-safe panscan=1.0"}

usage() {
  cat <<'EOF'
usage:
  wallpaper <image>     copy <image> into ~/Pictures/wallpapers and apply it
  wallpaper <video>     play <video> (.mp4/.webm/.mkv/.mov) as a live wallpaper
  wallpaper --live <v>   the same, by explicit flag
  wallpaper --still     stop the live wallpaper and restore the last image
  wallpaper --default   apply the shipped Modus Vivendi Tinted wallpaper
  wallpaper --list      list installed wallpapers (images and videos)
  wallpaper --random    apply a random installed image
  wallpaper --restore   reapply the last wallpaper (run at login)
EOF
}

# NUL-separated so names with spaces or newlines survive the pipeline.
images() {
  if [[ -d $wallpaper_dir ]]; then
    find "$wallpaper_dir" -maxdepth 1 -type f \
      \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' \
         -o -iname '*.webp' -o -iname '*.gif' \) \
      -print0
  fi
}

is_video() {
  local ext=${1##*.}
  case ${ext,,} in
    mp4 | webm | mkv | mov) return 0 ;;
    *) return 1 ;;
  esac
}

# Stop the mpvpaper recorded in the pidfile and forget the live state. A stale
# or missing pidfile is normal after a reboot and must not fail the caller.
kill_live() {
  if [[ -f $live_pid_file ]]; then
    local pid
    pid=$(<"$live_pid_file")
    if [[ $pid =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
      for _ in $(seq 1 50); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.1
      done
    fi
  fi
  rm -f "$live_pid_file" "$live_file"
}

# mpvpaper owns the background layer directly, so the awww daemon it replaces
# is stopped first.
start_live() {
  local video=$1

  awww kill >/dev/null 2>&1 || true
  kill_live
  mkdir -p "$state_dir"
  mpvpaper -p -a MAX -o "$live_mpv_opts" ALL "$video" >/dev/null 2>&1 &
  printf '%s\n' "$!" >"$live_pid_file"
  printf '%s\n' "$video" >"$live_file"
}

ensure_daemon() {
  if awww query >/dev/null 2>&1; then
    return 0
  fi

  awww-daemon >/dev/null 2>&1 &
  for _ in $(seq 1 50); do
    if awww query >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.1
  done

  echo "wallpaper: awww-daemon did not start; is Hyprland running?" >&2
  return 1
}

apply() {
  local image=$1

  ensure_daemon
  awww img "$image" --transition-type fade --transition-duration 0.6

  mkdir -p "${state_file%/*}"
  printf '%s\n' "$image" >"$state_file"
}

# Install a raster image into the wallpaper directory and apply it. The store
# copy is read-only and may be a symlink, so install(1) copies rather than
# moves.
install_and_apply() {
  local source=$1
  local image

  mkdir -p "$wallpaper_dir"
  image="$wallpaper_dir/$(basename -- "$source")"
  if [[ ! -e $image ]] || ! cmp -s -- "$source" "$image"; then
    install -m644 -- "$source" "$image"
  fi
  apply "$image"
}

# Apply the remembered still image, falling back to the first installed one
# and then the shipped default. Nothing to restore is not an error.
restore_still() {
  local image

  if [[ -f $state_file ]]; then
    image=$(<"$state_file")
    if [[ -f $image ]]; then
      apply "$image"
      return 0
    fi
  fi

  if [[ -d $wallpaper_dir ]]; then
    while IFS= read -r -d '' image; do
      apply "$image"
      return 0
    done < <(images)
  fi

  if [[ -f $seed_image ]]; then
    install_and_apply "$seed_image"
    return 0
  fi
}

case ${1:-} in
  -h | --help | "")
    usage
    ;;
  -l | --list)
    {
      images
      if [[ -d $wallpaper_dir ]]; then
        find "$wallpaper_dir" -maxdepth 1 -type f \
          \( -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' \
             -o -iname '*.mov' \) -print0
      fi
    } | while IFS= read -r -d '' entry; do
      basename -- "$entry"
    done | sort
    ;;
  --live)
    if [[ -z ${2:-} || ! -f $2 ]]; then
      echo "wallpaper: not a file: ${2:-}" >&2
      exit 1
    fi
    start_live "$2"
    ;;
  --still)
    kill_live
    restore_still
    ;;
  --default)
    if [[ ! -f $seed_image ]]; then
      echo "wallpaper: shipped wallpaper missing: $seed_image" >&2
      exit 1
    fi
    install_and_apply "$seed_image"
    ;;
  --random)
    mapfile -d '' wallpapers < <(images)
    if ((${#wallpapers[@]} == 0)); then
      echo "wallpaper: no images in $wallpaper_dir" >&2
      exit 1
    fi
    apply "${wallpapers[RANDOM % ${#wallpapers[@]}]}"
    ;;
  --restore)
    if [[ -f $live_file ]]; then
      image=$(<"$live_file")
      if [[ -f $image ]]; then
        # Live state wins: the awww-daemon Hyprland started must yield.
        start_live "$image"
        exit 0
      fi
      rm -f "$live_file"
    fi
    restore_still
    ;;
  *)
    if [[ ! -f $1 ]]; then
      echo "wallpaper: not a file: $1" >&2
      exit 1
    fi
    if is_video "$1"; then
      start_live "$1"
    else
      install_and_apply "$1"
    fi
    ;;
esac
