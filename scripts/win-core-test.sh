#!/usr/bin/env bash
set -euo pipefail

# Hermetic regression test for win-core create --dry-run.
# Fakes virsh/virt-install/xorriso on PATH record their argv; nothing reaches
# a real libvirt daemon and no state is created.

REPO=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT=$REPO/scripts/win-core.sh

# cmd_setup probes the host KVM device before anything else; it is the only
# host dependency this test cannot stub.
[ -e /dev/kvm ] || { echo "FAIL: /dev/kvm not present, cannot run" >&2; exit 1; }

WORK=$(mktemp -d)
trap '[ -z "${WIN_CORE_TEST_DEBUG:-}" ] && rm -rf "$WORK" || true' EXIT
BIN=$WORK/bin
mkdir -p "$BIN"

cat > "$BIN/virsh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
echo "virsh $*" >> "$CALLS/virsh.log"
cmd=${3:-}
case $cmd in
  net-list|pool-list)
    if [[ " $* " == *" --name "* ]]; then
      echo default
    else
      printf 'Name\n----\ndefault active\n'
    fi
    ;;
  vol-info)
    # win-core.qcow2 does not exist unless the scenario opts in; virtio-win.iso
    # exists unless the scenario opts out.
    case ${6:-} in
      win-core.qcow2) [ -n "${VIRSH_VOL_QCOW2_EXISTS:-}" ] ;;
      virtio-win.iso) [ -z "${VIRSH_VOL_INFO_FAIL:-}" ] ;;
    esac
    ;;
  dominfo) exit 1 ;;
  *) exit 0 ;;
esac
EOF

cat > "$BIN/virt-install" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
printf '%s\n' "$@" >> "$CALLS/virt-install.log"
exit 0
EOF

cat > "$BIN/xorriso" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
echo "xorriso $*" >> "$CALLS/xorriso.log"
exit 0
EOF
chmod +x "$BIN"/*

run() {
  local name=$1
  shift
  CALLS=$WORK/calls-$name
  rm -rf "$CALLS"
  mkdir -p "$CALLS"
  (
    cd "$WORK"
    export PATH=$BIN:$PATH
    export CALLS
    export WIN_CORE_VIRTIO_WIN=$WORK/virtio-dir
    export WIN_CORE_NAME=win-core
    export WIN_CORE_POOL_DIR=$WORK/pool
    export TMPDIR=$WORK
    bash "$SCRIPT" "$@"
  ) >"$WORK/out-$name.log" 2>&1
}

# virt-install argv must be strict flag/value pairs: every argument is either a
# flag (leading '-') or the value directly following one. A leaked positional
# (the old re-appended CD-ROM paths) makes two consecutive non-flags.
assert_clean_forwarding() {
  local log=$1
  awk 'NR > 1 && $0 !~ /^-/ && prev !~ /^-/ { bad = 1 }
       { prev = $0 }
       END { exit bad }' "$log" \
    || { echo "FAIL: virt-install got bare positional args:"; cat "$log"; return 1; }
}

assert_path_count() {
  # Each path must appear the expected number of times and every occurrence
  # must be the value directly following a --cdrom flag (never a bare positional).
  local log=$1 path=$2 want=$3 got
  got=$(grep -Fxc -- "$path" "$log")
  [ "$got" -eq "$want" ] \
    || { echo "FAIL: '$path' appears $got times in $(basename "$log"), want $want"; return 1; }
  awk -v p="$path" 'prev == "--cdrom" && $0 == p { n++ } { prev = $0 }
       END { exit !(n == got) }' got="$got" "$log" \
    || { echo "FAIL: '$path' appears outside a --cdrom value"; return 1; }
}

assert_fail() {
  local name=$1
  if run "$name" "${@:2}"; then
    echo "FAIL: '$*' unexpectedly succeeded"; return 1
  fi
  return 0
}

# 1. dry run: --print-xml reaches virt-install, nothing is created
mkdir -p "$WORK/virtio-dir"
echo data > "$WORK/server.iso"
run dryrun create "$WORK/server.iso" --dry-run
grep -qx -- '--print-xml' "$WORK/calls-dryrun/virt-install.log" \
  || { echo "FAIL: virt-install argv lacks --print-xml"; exit 1; }
if grep -Eq 'vol-create-as|vol-upload|define|vol-delete' "$WORK/calls-dryrun/virsh.log"; then
  echo "FAIL: dry run recorded mutating virsh calls:"; cat "$WORK/calls-dryrun/virsh.log"; exit 1
fi
[ ! -e "$WORK/calls-dryrun/xorriso.log" ] \
  || { echo "FAIL: dry run invoked xorriso"; exit 1; }
assert_clean_forwarding "$WORK/calls-dryrun/virt-install.log"
assert_path_count "$WORK/calls-dryrun/virt-install.log" "$WORK/server.iso" 1
assert_path_count "$WORK/calls-dryrun/virt-install.log" "$WORK/pool/virtio-win.iso" 1
# --disk must not target the libvirt pool: virt-install creates a volume there
# even for --print-xml, so the dry run points it at a scratch dir it removes.
DISK=$(sed -n 's/^path=\([^,]*\),.*/\1/p' "$WORK/calls-dryrun/virt-install.log")
case $DISK in "$WORK/pool"/*)
  echo "FAIL: dry run --disk targets the pool dir ($DISK)"; exit 1 ;; esac
case $DISK in "$WORK"/*) ;; *)
  echo "FAIL: dry run --disk outside TMPDIR: $DISK"; exit 1 ;; esac
compgen -G "$WORK/win-core-dryrun.*" > /dev/null \
  && { echo "FAIL: dry run scratch dir left in TMPDIR"; ls -d "$WORK"/win-core-dryrun.*; exit 1; }
echo "ok: dry run passes --print-xml, forwards no extra positionals, disk and ISOs stay out of the pool"

# 2. dry run with a missing ISO fails before virt-install
assert_fail missingiso create "$WORK/no-such.iso" --dry-run
if [ -e "$WORK/calls-missingiso/virt-install.log" ]; then
  echo "FAIL: virt-install invoked for missing ISO"; exit 1
fi
echo "ok: missing ISO exits non-zero without virt-install"

# 3. unknown option exits non-zero
assert_fail badopt create "$WORK/server.iso" --bogus
if [ -e "$WORK/calls-badopt/virt-install.log" ]; then
  echo "FAIL: virt-install invoked for unknown option"; exit 1
fi
echo "ok: unknown option exits non-zero"

# 4. real create: both CD-ROMs, no --print-xml
run realcreate create "$WORK/server.iso"
if grep -qx -- '--print-xml' "$WORK/calls-realcreate/virt-install.log"; then
  echo "FAIL: --print-xml leaked into non-dry-run"; exit 1
fi
[ "$(grep -c -- '--cdrom' "$WORK/calls-realcreate/virt-install.log")" -eq 2 ] \
  || { echo "FAIL: expected two --cdrom args"; cat "$WORK/calls-realcreate/virt-install.log"; exit 1; }
grep -qx -- '--noautoconsole' "$WORK/calls-realcreate/virt-install.log" \
  || { echo "FAIL: --noautoconsole missing"; exit 1; }
assert_clean_forwarding "$WORK/calls-realcreate/virt-install.log"
assert_path_count "$WORK/calls-realcreate/virt-install.log" "$WORK/pool/win-core-install.iso" 1
assert_path_count "$WORK/calls-realcreate/virt-install.log" "$WORK/pool/virtio-win.iso" 1
grep -qx -- 'vol=default/win-core.qcow2,format=qcow2,bus=sata' \
  "$WORK/calls-realcreate/virt-install.log" \
  || { echo "FAIL: real create --disk is not the managed pool volume:"; grep -A1 -- '--disk' "$WORK/calls-realcreate/virt-install.log"; exit 1; }
grep -q -- ',size=' "$WORK/calls-realcreate/virt-install.log" \
  && { echo "FAIL: real create --disk still carries size=": grep -- '--disk' -A1 "$WORK/calls-realcreate/virt-install.log"; exit 1; }
grep -q -- 'vol-create-as default win-core.qcow2 64G --format qcow2' "$WORK/calls-realcreate/virsh.log" \
  || { echo "FAIL: disk volume not pre-created:"; cat "$WORK/calls-realcreate/virsh.log"; exit 1; }
[ "$(grep -c -- 'vol-create-as default win-core.qcow2' "$WORK/calls-realcreate/virsh.log")" -eq 1 ] \
  || { echo "FAIL: expected exactly one disk vol-create-as"; exit 1; }
# The install ISO lives outside the pool, so it must be uploaded as a volume
# before virt-install runs.
grep -q -- 'vol-create-as default win-core-install.iso 5 --format raw' "$WORK/calls-realcreate/virsh.log" \
  || { echo "FAIL: install ISO not created as a pool volume:"; cat "$WORK/calls-realcreate/virsh.log"; exit 1; }
grep -q -- 'vol-upload --pool default win-core-install.iso' "$WORK/calls-realcreate/virsh.log" \
  || { echo "FAIL: install ISO not uploaded:"; cat "$WORK/calls-realcreate/virsh.log"; exit 1; }
echo "ok: create pre-creates the disk volume and passes both CD-ROMs without --print-xml"

# 5. real create with the disk volume already present: no second vol-create-as
VIRSH_VOL_QCOW2_EXISTS=1 run volexists create "$WORK/server.iso"
grep -q -- 'vol-create-as default win-core.qcow2' "$WORK/calls-volexists/virsh.log" \
  && { echo "FAIL: re-created an existing disk volume:"; cat "$WORK/calls-volexists/virsh.log"; exit 1; }
grep -qx -- 'vol=default/win-core.qcow2,format=qcow2,bus=sata' \
  "$WORK/calls-volexists/virt-install.log" \
  || { echo "FAIL: existing-volume create --disk is wrong"; exit 1; }
echo "ok: existing disk volume is reused, not re-created"

# 6. dry run with no cached virtio-win.iso volume: xorriso packs a temp ISO
# that is removed even though the run prints XML and exits 0
(
  export VIRSH_VOL_INFO_FAIL=1
  run xorrisobranch create "$WORK/server.iso" --dry-run
)
grep -qx -- '--print-xml' "$WORK/calls-xorrisobranch/virt-install.log" \
  || { echo "FAIL: xorriso branch lost --print-xml"; exit 1; }
[ -e "$WORK/calls-xorrisobranch/xorriso.log" ] \
  || { echo "FAIL: xorriso not invoked when volume is missing"; exit 1; }
TMP_ISO=$(sed -n 's/^xorriso .* -o \([^ ]*\) .*/\1/p' "$WORK/calls-xorrisobranch/xorriso.log")
case $TMP_ISO in "$WORK"/*) ;; *)
  echo "FAIL: temp virtio ISO '$TMP_ISO' not created under TMPDIR"; exit 1 ;; esac
[ ! -e "$TMP_ISO" ] \
  || { echo "FAIL: temp virtio ISO leaked at '$TMP_ISO'"; exit 1; }
compgen -G "$WORK/virtio-win.*.iso" > /dev/null \
  && { echo "FAIL: virtio-win.*.iso left in TMPDIR"; ls "$WORK"/virtio-win.*.iso; exit 1; }
echo "ok: xorriso branch packs, prints XML, and cleans up the temp ISO"

# 7. destroy: undefine --nvram without --remove-all-storage, disk deleted as a
#    managed pool volume via vol-delete (rootless), wrong confirmation aborts
#    before any undefine
mkdir -p "$WORK/pool"
echo win-core | run destroyok destroy
UNDEF=$(grep -- '--nvram' "$WORK/calls-destroyok/virsh.log" | grep -- undefine) || true
[ -n "$UNDEF" ] || { echo "FAIL: no 'undefine --nvram' call"; cat "$WORK/calls-destroyok/virsh.log"; exit 1; }
grep -q -- 'undefine win-core --nvram --snapshots-metadata' "$WORK/calls-destroyok/virsh.log" \
  || { echo "FAIL: undefine missing --snapshots-metadata"; cat "$WORK/calls-destroyok/virsh.log"; exit 1; }
grep -q -- '--remove-all-storage' "$WORK/calls-destroyok/virsh.log" \
  && { echo "FAIL: --remove-all-storage still used"; exit 1; }
grep -q -- 'vol-delete --pool default win-core.qcow2' "$WORK/calls-destroyok/virsh.log" \
  || { echo "FAIL: destroy does not vol-delete the pool volume"; cat "$WORK/calls-destroyok/virsh.log"; exit 1; }
VOLDEL=$(grep -c -- 'vol-delete --pool default win-core.qcow2' "$WORK/calls-destroyok/virsh.log")
[ "$VOLDEL" -eq 1 ] \
  || { echo "FAIL: expected exactly one vol-delete call, got $VOLDEL"; exit 1; }
assert_fail destroywrong < <(echo nope) destroy
if [ -e "$WORK/calls-destroywrong/virsh.log" ] \
  && grep -q -- undefine "$WORK/calls-destroywrong/virsh.log"; then
  echo "FAIL: undefine called after wrong confirmation"; exit 1
fi
echo "ok: destroy uses --nvram, vol-deletes the disk, wrong confirmation aborts"

echo "all win-core regression tests passed"
