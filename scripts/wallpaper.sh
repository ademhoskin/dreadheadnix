#!/usr/bin/env bash
# Set, remember, or restore the desktop wallpaper.
#
# nixpkgs 26.05 still exposes the package as `swww`, but the binaries are
# `awww`/`awww-daemon` after the upstream rename. Calling `swww` would fail
# with "command not found" and leave the session with no wallpaper.
set -euo pipefail

wallpaper_dir=${WALLPAPER_DIR:-"$HOME/Pictures/wallpapers"}
state_file="${XDG_CONFIG_HOME:-$HOME/.config}/awww/current"

usage() {
  cat <<'EOF'
usage:
  wallpaper <image>     copy <image> into ~/Pictures/wallpapers and apply it
                        (an .svg is rendered to a 4K PNG instead of copied)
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

case ${1:-} in
  -h | --help | "")
    usage
    ;;
  -l | --list)
    images | while IFS= read -r -d '' image; do
      basename -- "$image"
    done | sort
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
    # Nothing to restore is not an error: a fresh account has no wallpapers.
    ;;
  *)
    if [[ ! -f $1 ]]; then
      echo "wallpaper: not a file: $1" >&2
      exit 1
    fi

    mkdir -p "$wallpaper_dir"
    case ${1,,} in
      *.svg)
        # awww cannot display SVG; render it at the panel's native resolution
        # so the result is crisp without a second scaling step. The source
        # stays where it is (usually a read-only store path).
        image="$wallpaper_dir/$(basename -- "${1%.*}").png"
        rsvg-convert -w 3840 -h 2400 -o "$image" "$1"
        ;;
      *)
        image="$wallpaper_dir/$(basename -- "$1")"
        if [[ ! -e $image ]] || ! cmp -s -- "$1" "$image"; then
          install -m644 -- "$1" "$image"
        fi
        ;;
    esac

    apply "$image"
    ;;
esac
