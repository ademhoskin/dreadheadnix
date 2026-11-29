#!/usr/bin/env bash
# Hermetic test for scripts/wallpaper.sh: fake awww and mpvpaper on PATH, run
# the real script against a temp HOME, and assert the live/still behaviour.
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
script=$repo/scripts/wallpaper.sh

tmp=$(mktemp -d)
cleanup() {
  local p
  if [[ -f $tmp/spawned ]]; then
    while IFS= read -r p; do
      kill "$p" 2>/dev/null || true
    done <"$tmp/spawned"
  fi
  if [[ -f $tmp/daemon-pids ]]; then
    while IFS= read -r p; do
      kill "$p" 2>/dev/null || true
    done <"$tmp/daemon-pids"
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT

mkdir -p "$tmp/home" "$tmp/config" "$tmp/bin" "$tmp/pics"
export HOME=$tmp/home
export XDG_CONFIG_HOME=$tmp/config
export WALLPAPER_DIR=$tmp/pics
export PATH="$tmp/bin:$PATH"
export FAKE_DIR=$tmp
cd "$tmp"
: >"$tmp/spawned"

# awww query succeeds only while the fake daemon's marker file exists, so the
# script's ensure_daemon polling works without a real compositor.
cat >"$tmp/bin/awww" <<'EOF'
#!/usr/bin/env bash
printf 'awww %s\n' "$*" >>"$FAKE_DIR/awww.log"
case $1 in
  query) [[ -f $FAKE_DIR/daemon ]] ;;
  kill) rm -f "$FAKE_DIR/daemon" ;;
  *) exit 0 ;;
esac
EOF

cat >"$tmp/bin/awww-daemon" <<'EOF'
#!/usr/bin/env bash
: >"$FAKE_DIR/daemon"
printf '%s\n' "$$" >>"$FAKE_DIR/daemon-pids"
exec sleep 300
EOF

cat >"$tmp/bin/mpvpaper" <<'EOF'
#!/usr/bin/env bash
printf 'mpvpaper %s\n' "$*" >>"$FAKE_DIR/mpvpaper.log"
exec sleep 300
EOF
chmod +x "$tmp/bin/awww" "$tmp/bin/awww-daemon" "$tmp/bin/mpvpaper"

expect_ok() {
  "$@" || { echo "FAIL: expected success: $*" >&2; exit 1; }
}
expect_fail() {
  if "$@"; then
    echo "FAIL: expected failure: $*" >&2
    exit 1
  fi
}
assert() {
  local desc=$1
  shift
  if ! "$@"; then
    echo "FAIL: $desc" >&2
    exit 1
  fi
  echo "ok: $desc"
}
assert_not() {
  local desc=$1
  shift
  if "$@"; then
    echo "FAIL: $desc" >&2
    exit 1
  fi
  echo "ok: $desc"
}
log_has() {
  grep -qF "$2" "$tmp/$1"
}
log_lacks() {
  ! grep -qF "$2" "$tmp/$1"
}
record_pid() {
  printf '%s\n' "$1" >>"$tmp/spawned"
}
# The fakes log asynchronously after being backgrounded, so poll briefly
# instead of asserting immediately.
wait_for() {
  local desc=$1
  shift
  for _ in $(seq 1 50); do
    if "$@"; then
      echo "ok: $desc"
      return 0
    fi
    sleep 0.1
  done
  echo "FAIL: $desc" >&2
  exit 1
}
# Like wait_for, but for line counts: the count must be re-read on each poll.
wait_for_lines() {
  local file=$1 want=$2 desc=$3
  for _ in $(seq 1 50); do
    if [[ $(wc -l <"$file") -eq $want ]]; then
      echo "ok: $desc"
      return 0
    fi
    sleep 0.1
  done
  echo "FAIL: $desc" >&2
  exit 1
}

: >"$WALLPAPER_DIR/still.png"
: >"$WALLPAPER_DIR/clip.mp4"
: >"$tmp/awww.log"
: >"$tmp/mpvpaper.log"

# 1. A bare image path still installs and applies through awww.
bash "$script" "$WALLPAPER_DIR/still.png"
assert "still.png writes current" test "$(cat "$XDG_CONFIG_HOME/awww/current")" = "$WALLPAPER_DIR/still.png"
assert "still.png calls awww img" log_has awww.log "img $WALLPAPER_DIR/still.png"
expect_ok "$tmp/bin/awww" query

# 2. A bare video path goes live: the awww daemon is killed, mpvpaper starts.
: >"$tmp/awww.log"
bash "$script" "$WALLPAPER_DIR/clip.mp4"
assert "clip.mp4 kills the awww daemon" log_has awww.log "awww kill"
assert "clip.mp4 never calls awww img" log_lacks awww.log "awww img"
wait_for "mpvpaper gets the documented flags" \
  log_has mpvpaper.log "mpvpaper -p -a MAX -o loop no-audio hwdec=auto-safe panscan=1.0 ALL $WALLPAPER_DIR/clip.mp4"
assert "live state records the video" test "$(cat "$XDG_CONFIG_HOME/awww/live")" = "$WALLPAPER_DIR/clip.mp4"
live1=$(<"$XDG_CONFIG_HOME/awww/live.pid")
record_pid "$live1"
assert "mpvpaper process is alive" kill -0 "$live1"
expect_fail "$tmp/bin/awww" query

# 3. --still kills the recorded pid, clears live state, re-applies the image.
: >"$tmp/awww.log"
bash "$script" --still
assert_not "--still killed the live pid" kill -0 "$live1" 2>/dev/null
assert "--still removed live state" test ! -e "$XDG_CONFIG_HOME/awww/live"
assert "--still removed the pidfile" test ! -e "$XDG_CONFIG_HOME/awww/live.pid"
assert "--still re-applied the still image" log_has awww.log "img $WALLPAPER_DIR/still.png"
expect_ok "$tmp/bin/awww" query

# 4. A second --live kills the first pid before starting a new one.
: >"$tmp/mpvpaper.log"
bash "$script" --live "$WALLPAPER_DIR/clip.mp4"
live2=$(<"$XDG_CONFIG_HOME/awww/live.pid")
record_pid "$live2"
assert "first live pid is alive" kill -0 "$live2"
bash "$script" --live "$WALLPAPER_DIR/clip.mp4"
live3=$(<"$XDG_CONFIG_HOME/awww/live.pid")
record_pid "$live3"
assert_not "second --live killed the first pid" kill -0 "$live2" 2>/dev/null
assert "second --live started a new pid" kill -0 "$live3"
wait_for_lines "$tmp/mpvpaper.log" 2 "mpvpaper ran twice"

# 5. --restore prefers live state and kills the daemon Hyprland started.
: >"$tmp/awww.log"
: >"$tmp/daemon" # pretend Hyprland execed awww-daemon at login
bash "$script" --restore
live4=$(<"$XDG_CONFIG_HOME/awww/live.pid")
record_pid "$live4"
assert "--restore relaunched mpvpaper" kill -0 "$live4"
assert "--restore killed the fresh awww daemon" test ! -e "$tmp/daemon"
assert "--restore never applied a still image" log_lacks awww.log "awww img"
assert_not "--restore stopped the previous live pid" kill -0 "$live3" 2>/dev/null

# 6. --restore falls back to stills once the live state is cleared.
bash "$script" --still
: >"$tmp/awww.log"
bash "$script" --restore
assert "--restore applied the remembered still" log_has awww.log "img $WALLPAPER_DIR/still.png"
expect_ok "$tmp/bin/awww" query

# 7. --list shows images and videos side by side.
listing=$(bash "$script" --list)
assert "--list shows the image" grep -qxF still.png <<<"$listing"
assert "--list shows the video" grep -qxF clip.mp4 <<<"$listing"

# 8. A stale pidfile must not break --still.
sleep 300 &
stale=$!
record_pid "$stale"
kill "$stale" 2>/dev/null || true
printf '%s\n' "$stale" >"$XDG_CONFIG_HOME/awww/live.pid"
bash "$script" --still
assert "--still survived a stale pidfile" test ! -e "$XDG_CONFIG_HOME/awww/live.pid"

# 9. WALLPAPER_LIVE_MPV_OPTS overrides the default mpvpaper option string.
: >"$tmp/mpvpaper.log"
WALLPAPER_LIVE_MPV_OPTS="loop no-audio" bash "$script" --live "$WALLPAPER_DIR/clip.mp4"
live5=$(<"$XDG_CONFIG_HOME/awww/live.pid")
record_pid "$live5"
wait_for "WALLPAPER_LIVE_MPV_OPTS overrides the defaults" \
  log_has mpvpaper.log "mpvpaper -p -a MAX -o loop no-audio ALL $WALLPAPER_DIR/clip.mp4"

# 10. --live with a missing file fails without touching state.
rm -f "$XDG_CONFIG_HOME/awww/live" "$XDG_CONFIG_HOME/awww/live.pid"
expect_fail bash "$script" --live "$tmp/does-not-exist.mp4"
assert "--live failure left no live state" test ! -e "$XDG_CONFIG_HOME/awww/live.pid"

echo "wallpaper-test: all assertions passed"
