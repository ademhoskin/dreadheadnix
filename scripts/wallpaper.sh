#!/usr/bin/env bash
# Set, remember, or restore the desktop wallpaper.
#
# This script is installed as `wallpaper`; the daemon and client it drives are
# `awww`/`awww-daemon` after the upstream rename. nixpkgs' `swww` is only a
# deprecated alias for the package, so the commands below call `awww`.
set -euo pipefail

wallpaper_dir=${WALLPAPER_DIR:-"$HOME/Pictures/wallpapers"}
# Raster wallpapers shipped by home-manager. The theme image is generated at
# build time by pkgs/onedark-wallpaper.nix into this read-only store path.
seed_dir="${XDG_DATA_HOME:-$HOME/.local/share}/wallpapers"
seed_image="$seed_dir/onedark-boot.png"
state_file="${XDG_CONFIG_HOME:-$HOME/.config}/awww/current"

usage() {
  cat <<'EOF'
usage:
  wallpaper <image>     copy <image> into ~/Pictures/wallpapers and apply it
  wallpaper --default   apply the shipped One Dark wallpaper
  wallpaper --list      list installed wallpapers
  wallpaper --random    apply a random installed wallpaper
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

case ${1:-} in
  -h | --help | "")
    usage
    ;;
  -l | --list)
    images | while IFS= read -r -d '' image; do
      basename -- "$image"
    done | sort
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
    if [[ -f $state_file ]]; then
      image=$(<"$state_file")
      if [[ -f $image ]]; then
        apply "$image"
        exit 0
      fi
    fi

    # No remembered image yet: fall back to the first one installed, if any.
    if [[ -d $wallpaper_dir ]]; then
      while IFS= read -r -d '' image; do
        apply "$image"
        exit 0
      done < <(images)
    fi

    # Fresh account with nothing installed: use the shipped theme wallpaper.
    if [[ -f $seed_image ]]; then
      install_and_apply "$seed_image"
      exit 0
    fi
    # Nothing to restore is not an error: a fresh account has no wallpapers.
    ;;
  *)
    if [[ ! -f $1 ]]; then
      echo "wallpaper: not a file: $1" >&2
      exit 1
    fi
    install_and_apply "$1"
    ;;
esac
