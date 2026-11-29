#!/usr/bin/env bash
set -euo pipefail

# Rootless Windows Server Core VM helper over qemu:///system.
# The install disk/NIC stay SATA/e1000e so Windows Setup needs no drivers.
# @virtioWin@ is substituted with the virtio-win store path at build time.

URI=qemu:///system
NET=default
POOL=default
POOL_DIR=${WIN_CORE_POOL_DIR:-/var/lib/libvirt/images}
VIRTIO_WIN_DIR=${WIN_CORE_VIRTIO_WIN:-@virtioWin@}
NAME=${WIN_CORE_NAME:-win-core}
MEMORY=8192
VCPUS=4
DISK_GIB=64
DRY_RUN=0

die() { echo "win-core: $*" >&2; exit 1; }
usage() {
  cat <<'EOF'
win-core - rootless Windows Server Core VM on qemu:///system

  win-core setup
  win-core create <server-iso> [--name NAME] [--memory MIB] [--vcpus N]
                  [--disk-gib GIB] [--dry-run]
  win-core start | shutdown | status | ps | drivers
  win-core destroy     (typed confirmation, removes disk storage)
  win-core vnc         (virt-viewer)
  win-core console     (EMS serial console)
  win-core ip
  win-core ssh
  win-core snapshot [name]
EOF
}

virsh_c() { virsh -c "$URI" "$@"; }

cmd_setup() {
  [ -e /dev/kvm ] || die "/dev/kvm not present (KVM disabled in BIOS?)"
  virsh_c uri >/dev/null 2>&1 || die "cannot connect to $URI (libvirt or polkit)"
  if ! virsh_c net-list --all --name | grep -qx "$NET"; then
    die "network '$NET' is missing; libvirt install is incomplete"
  fi
  if ! virsh_c net-list --name | grep -qx "$NET"; then
    virsh_c net-start "$NET"
    virsh_c net-autostart "$NET"
  fi
  if ! virsh_c pool-list --all --name | grep -qx "$POOL"; then
    virsh_c pool-define-as "$POOL" dir --target "$POOL_DIR"
    virsh_c pool-build "$POOL"
    virsh_c pool-start "$POOL"
    virsh_c pool-autostart "$POOL"
  elif ! virsh_c pool-list --name | grep -qx "$POOL"; then
    virsh_c pool-start "$POOL"
  fi
  echo "net $NET: $(virsh_c net-list --all | awk -v n="$NET" '$1==n {print $2}')"
  echo "pool $POOL: $(virsh_c pool-list --all | awk -v n="$POOL" '$1==n {print $2}')"
}

vol_exists() { virsh_c vol-info --pool "$POOL" "$1" >/dev/null 2>&1; }

vol_upload() {
  local vol=$1 path=$2 size
  size=$(stat -c %s -- "$path")
  if vol_exists "$vol"; then virsh_c vol-delete --pool "$POOL" "$vol"; fi
  virsh_c vol-create-as "$POOL" "$vol" "$size" --format raw
  virsh_c vol-upload --pool "$POOL" "$vol" "$path"
}

install_cmd() {
  local iso=$1 virtio=$2 disk
  shift 2
  if [ "$DRY_RUN" = 1 ]; then
    disk="path=$POOL_DIR/$NAME.qcow2,size=$DISK_GIB,format=qcow2,bus=sata"
  else
    disk="vol=$POOL/$NAME.qcow2,format=qcow2,bus=sata"
  fi
  local -a args=(
    --connect "$URI"
    --name "$NAME"
    --memory "$MEMORY"
    --vcpus "$VCPUS"
    --cpu host-passthrough
    --machine q35
    --boot uefi
    --disk "$disk"
    --cdrom "$iso"
    --cdrom "$virtio"
    --network "network=$NET,model=e1000e"
    --graphics "vnc,listen=127.0.0.1"
    --video vga
    --serial pty
    --osinfo win2k22
    --noautoconsole
  )
  virt-install "${args[@]}" "$@"
}

cmd_create() {
  local iso="" opt
  while [ $# -gt 0 ]; do
    opt=$1
    shift
    case $opt in
      --dry-run) DRY_RUN=1 ;;
      --name) NAME=${1:?--name needs a value}; shift ;;
      --memory) MEMORY=${1:?--memory needs a value}; shift ;;
      --vcpus) VCPUS=${1:?--vcpus needs a value}; shift ;;
      --disk-gib) DISK_GIB=${1:?--disk-gib needs a value}; shift ;;
      -*) die "unknown option $opt" ;;
      *) iso=$opt ;;
    esac
  done
  [ -n "$iso" ] || die "usage: win-core create <server-iso> [options]"
  [ -f "$iso" ] && [ -r "$iso" ] || die "cannot read ISO: $iso"
  cmd_setup

  local iso_path virtio_iso="$POOL_DIR/virtio-win.iso"
  case $iso in
    "$POOL_DIR"/*) iso_path=$iso ;;
    *) iso_path="$POOL_DIR/win-core-install.iso" ;;
  esac

  if virsh_c dominfo "$NAME" >/dev/null 2>&1; then
    die "domain '$NAME' already exists"
  fi

  if [ "$DRY_RUN" = 1 ]; then
    (
      # Print-only: virt-install validates --cdrom paths even for --print-xml
      # and creates a disk volume for any path inside a libvirt pool, so the
      # dry run points --disk at a scratch dir removed however it exits.
      real_pool=$POOL_DIR
      POOL_DIR=$(mktemp -d --tmpdir win-core-dryrun.XXXXXX)
      tmp_iso=""
      trap 'rm -rf -- "$POOL_DIR"; rm -f -- "$tmp_iso"' EXIT
      virtio_src="$real_pool/virtio-win.iso"
      if ! vol_exists virtio-win.iso; then
        tmp_iso=$(mktemp --tmpdir virtio-win.XXXXXX.iso)
        virtio_src=$tmp_iso
        xorriso -as mkisofs -quiet -r -J -V virtio-win -o "$virtio_src" "$VIRTIO_WIN_DIR"
      fi
      install_cmd "$iso" "$virtio_src" --print-xml
    )
    echo "dry run: nothing was created or uploaded"
    return
  fi

  if [ "$iso_path" != "$iso" ]; then
    echo "uploading install ISO to pool..."
    vol_upload win-core-install.iso "$iso"
  fi
  if ! vol_exists virtio-win.iso; then
    (
      local tmp
      tmp=$(mktemp --tmpdir virtio-win.XXXXXX.iso)
      trap 'rm -f -- "$tmp"' EXIT
      echo "packing virtio-win drivers into an ISO..."
      xorriso -as mkisofs -quiet -r -J -V virtio-win -o "$tmp" "$VIRTIO_WIN_DIR"
      vol_upload virtio-win.iso "$tmp"
    )
  fi

  if ! vol_exists "$NAME.qcow2"; then
    virsh_c vol-create-as "$POOL" "$NAME.qcow2" "${DISK_GIB}G" --format qcow2
  fi

  install_cmd "$iso_path" "$virtio_iso"
  echo
  echo "Next steps:"
  echo "  win-core vnc            graphical console for Windows Setup"
  echo "  choose 'Standard ... Core' (no Desktop Experience) edition"
  echo "  set the local Administrator password when prompted"
  echo "  after install: win-core ps, then win-core ssh / win-core vnc"
}

domain_ip() {
  local ip
  ip=$(virsh_c domifaddr --source lease "$NAME" 2>/dev/null \
    | awk 'NR>2 {print $4}' | cut -d/ -f1 | head -n1)
  [ -n "$ip" ] || die "no lease for '$NAME'; is it running and networked?"
  echo "$ip"
}

cmd_ps() {
  cat <<'EOF'
Post-install PowerShell (run as Administrator on the guest):

  Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 0
  Enable-NetFirewallRule -DisplayGroup 'Remote Desktop'
  Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
  Set-Service sshd -StartupType Automatic
  Start-Service sshd
  New-NetFirewallRule -DisplayName sshd -Enabled True -Direction Inbound -Protocol TCP -LocalPort 22
  bcdedit /ems on
  bcdedit /emssettings EMSPORT:1 EMSBAUDRATE:115200

Optional, if you also want WinRM from this host:

  Enable-PSRemoting -SkipNetworkProfileCheck -Force

Optional kernel debugging (host side runs WinDbg on 192.168.122.1:50000):

  bcdedit /debug on
  bcdedit /dbgsettings net hostip:192.168.122.1 port:50000 key:1.1.1.1

Reboot after changing EMS/debug settings for them to take effect.
EOF
}

cmd_drivers() {
  cat <<'EOF'
The second CD-ROM is virtio-win. Inside the guest, run:

  E:\virtio-win-guest-tools.exe

That installs all virtio drivers plus the QEMU guest agent. The install
disk (SATA) and NIC (e1000e) work without them; switching to virtio
disk/NIC afterwards is optional (edit the domain XML with virsh).
EOF
}

cmd_destroy() {
  printf "This deletes '%s' AND its disk storage. Type the name to confirm: " "$NAME"
  local reply
  read -r reply
  [ "$reply" = "$NAME" ] || die "aborted"
  virsh_c shutdown "$NAME" >/dev/null 2>&1 || true
  virsh_c destroy "$NAME" >/dev/null 2>&1 || true
  virsh_c undefine "$NAME" --nvram --snapshots-metadata
  virsh_c vol-delete --pool "$POOL" "$NAME.qcow2" || true
  echo "destroyed '$NAME'"
}

case ${1:-help} in
  setup) cmd_setup ;;
  create) shift; cmd_create "$@" ;;
  start) virsh_c start "$NAME" ;;
  shutdown) virsh_c shutdown "$NAME" ;;
  destroy) cmd_destroy ;;
  status) virsh_c dominfo "$NAME" ;;
  vnc) virt-viewer --connect "$URI" "$NAME" ;;
  console) virsh_c console "$NAME" ;;
  ip) domain_ip ;;
  ssh) exec ssh -o StrictHostKeyChecking=accept-new "Administrator@$(domain_ip)" ;;
  ps) cmd_ps ;;
  drivers) cmd_drivers ;;
  snapshot)
    shift
    if [ $# -gt 0 ]; then
      virsh_c snapshot-create-as "$NAME" "$1"
    else
      virsh_c snapshot-create-as "$NAME" "snap-$(date +%Y%m%d-%H%M%S)"
    fi
    ;;
  help|-h|--help) usage ;;
  *) usage >&2; exit 2 ;;
esac
