#!/usr/bin/env bash
#
# Run this from the dreadheadnix installer ISO, as root.
#
# It partitions and formats the target disk with disko, then installs the
# system from the copy of this repo baked into the ISO at /etc/dreadheadnix.
#
#   DESTROYS THE ENTIRE TARGET DISK. There is no undo and no dual-boot support.
#
set -euo pipefail

REPO="${REPO:-/etc/dreadheadnix}"
# Must match the git remote. The repo lands on the target as a store path with
# no .git, so this cannot be derived at runtime — it only ever appears in the
# printed update instructions.
REPO_SLUG="ademhoskin/dreadheadnix"
# The rehearsal overrides HOST so it can install a CI-only variant of the same
# config. The default is the no-secrets variant: nixos-install runs the
# activation script, and sops-nix needs the age key, which is not on the target.
HOST="${HOST:-inspironNoSecrets}"
FLAKE_ATTR="${REPO}#${HOST}"
DISK="${DISK:-/dev/nvme0n1}"
MOUNT="${MOUNT:-/mnt}"
SECRET_DIR="${MOUNT}/var/lib/nixos-secrets"
SECRET_FILE="${SECRET_DIR}/passwd"

log()  { printf '\033[1;31m[dreadheadnix]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[dreadheadnix] error:\033[0m %s\n' "$*" >&2; exit 1; }

# --- Preconditions -----------------------------------------------------------

[[ $EUID -eq 0 ]] || die "run this as root."

[[ -d "$REPO" ]] || die "$REPO not found. This script is meant to run from the
custom ISO, which bakes the repo in there. On a stock NixOS ISO, clone the repo
and point REPO at it: REPO=/path/to/dreadheadnix $0"

[[ -f "$REPO/flake.nix" ]] || die "$REPO has no flake.nix — the baked copy looks wrong."

[[ -b "$DISK" ]] || die "$DISK is not a block device. Set DISK=/dev/... and retry.
Available disks:
$(lsblk -dpno NAME,SIZE,MODEL)"

[[ -d /sys/firmware/efi ]] || die "not booted in UEFI mode; this layout assumes UEFI."

# Evaluate the target config before touching the disk. The flake's inputs are
# github: URLs, so this also proves the network is up — and it is much better to
# discover a broken config or a dead network now than after the disk is wiped.
log "Evaluating $FLAKE_ATTR (this fetches the flake's inputs)..."
# The flag is passed explicitly rather than relying on the ISO's nix.conf, so
# this also works if someone runs the script from a stock NixOS ISO with a
# cloned copy of the repo (which the REPO check above suggests).
nix eval --extra-experimental-features 'nix-command flakes' --raw \
  "${REPO}#nixosConfigurations.${HOST}.config.system.build.toplevel.drvPath" >/dev/null \
  || die "$FLAKE_ATTR failed to evaluate. Fix that before wiping the disk."

# --- Confirm the destructive step --------------------------------------------

log "Target disk : $DISK"
# FSTYPE, not FILESYSTEM — there is no FILESYSTEM column, and lsblk aborts the
# whole call on one bad name rather than dropping it. That matters more here
# than anywhere else: this is the preview shown immediately before an
# irreversible wipe, and an empty preview is worse than no preview.
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,MODEL "$DISK" || true
echo
log "Everything on $DISK will be erased."
read -r -p "Type the disk path again to confirm: " confirm
[[ "$confirm" == "$DISK" ]] || die "confirmation did not match; nothing was changed."

# --- User password -----------------------------------------------------------
#
# The repo is public, so no password (hashed or otherwise) is committed. The
# hash is generated here and written straight into the target's /var/lib, which
# is outside the repo. nixos/configuration.nix reads it via hashedPasswordFile.

echo
read -r -s -p "Password for dreadheadcoder: " pw1; echo
read -r -s -p "Repeat: " pw2; echo
[[ "$pw1" == "$pw2" ]] || die "passwords did not match."
[[ -n "$pw1" ]] || die "empty password refused."

hash_password() {
  if command -v mkpasswd >/dev/null 2>&1; then
    mkpasswd -m sha-512 -s
  elif command -v openssl >/dev/null 2>&1; then
    openssl passwd -6 -stdin
  else
    die "neither mkpasswd nor openssl is available to hash the password."
  fi
}

# Read from stdin so the password never reaches the process list.
pw_hash="$(printf '%s' "$pw1" | hash_password)"
unset pw1 pw2

# --- Partition, format, mount ------------------------------------------------

log "Partitioning $DISK with disko..."
# --argstr, not --arg: nix-build would read a bare /dev/vda as a path, and
# disko's `device` wants a string. The option type is (str), so --arg silently
# produces a path attr instead.
disko --mode destroy,format,mount "$REPO/nixos/disko.nix" \
  --argstr disk "$DISK" --yes-wipe-all-disks

# disko mounts the installed system by partition *label* (via
# /dev/disk/by-partlabel), so a label that failed to appear means an unbootable
# system rather than a cosmetic problem. Check before going further.
log "Verifying partition labels..."
for label in disk-main-ESP disk-main-root; do
  if [[ ! -e "/dev/disk/by-partlabel/${label}" ]]; then
    udevadm trigger --subsystem-match=block || true
    udevadm settle || true
    [[ -e "/dev/disk/by-partlabel/${label}" ]] || die "missing /dev/disk/by-partlabel/${label}.
The btrfs partition did not get its label, which would produce an unbootable
system. Nothing has been installed. Re-run disko, or switch the root partition
in nixos/disko.nix from \`size = \"100%\"\` to an explicit size."
  fi
done

# --- Install -----------------------------------------------------------------

mkdir -p "$SECRET_DIR"
printf '%s\n' "$pw_hash" > "$SECRET_FILE"
chmod 600 "$SECRET_FILE"
chmod 700 "$SECRET_DIR"
unset pw_hash

log "Installing NixOS from $FLAKE_ATTR (this fetches inputs and builds)..."
nixos-install \
  --flake "$FLAKE_ATTR" \
  --root "$MOUNT" \
  --no-root-password \
  --no-channel-copy

# --- Carry Wi-Fi credentials onto the target --------------------------------
#
# The live environment and the installed system both use NetworkManager (the
# target with iwd as its backend). It stores profiles as root-only keyfiles in
# /etc/NetworkManager/system-connections, a directory its systemd tmpfiles rule
# creates and nothing else manages — so a profile copied in here survives
# nixos-install and every later rebuild.
#
# Without this the target boots with no network at all: the Wi-Fi configured in
# the live session is ephemeral, and the first boot's home-manager activation
# clones tpm from GitHub. This is what lets the installed system reach the
# network on its own.
#
# It does not by itself guarantee that first activation succeeds — the service
# has no ordering against network-online, so Wi-Fi association can still lose
# the race. See the activation ordering in home-manager/home.nix. What it does
# is make a retry (or second boot) work, and make the machine usable without a
# trip through another TTY.
#
# The keyfiles hold the PSK in plaintext. They go to the target disk only —
# never into this repo, which is public.
NM_PROFILES=/etc/NetworkManager/system-connections
if compgen -G "$NM_PROFILES/*.nmconnection" >/dev/null; then
  log "Copying NetworkManager profiles to the target..."
  install -d -m700 "$MOUNT/etc/NetworkManager/system-connections"
  cp "$NM_PROFILES"/*.nmconnection "$MOUNT/etc/NetworkManager/system-connections/"
  chown root:root "$MOUNT"/etc/NetworkManager/system-connections/*.nmconnection
  chmod 600 "$MOUNT"/etc/NetworkManager/system-connections/*.nmconnection
else
  log "No NetworkManager profiles in the live environment; the target will boot offline."
fi

log "Done. Remove the USB and reboot."
log ""
log "After reboot, sign in as dreadheadcoder and run these in order:"
log ""
log "  1. Restore the age key (it decrypts secrets/secrets.yaml; it is not in"
log "     the repo):"
log "       install -Dm600 /dev/null ~/.config/sops/age/keys.txt"
log "       # paste the backup, then chmod 600 the file"
log ""
log "  2. Switch to #inspiron to enable sops secrets (also the offline rebuild):"
log "       sudo nixos-rebuild switch --flake ${REPO}#inspiron"
log "     To update to the latest push:"
log "       sudo nixos-rebuild switch --flake github:${REPO_SLUG}#inspiron"
log "     The installer installed #${HOST}, which defines no sops secrets, because"
log "     nixos-install cannot decrypt without the key. Then log out and back in"
log "     (or run 'newgrp keys') so the keys group is active."
log "     Minuet reads OPENROUTER_API_KEY from /run/secrets/openrouter_api_key; jcode"
log "     keeps its own login (jcode auth status)."
log ""
log "  3. Check the hardware — CI validates the config, not the machine:"
log "       lspci -k | grep -A3 -i network   # Wi-Fi"
log "       aplay -l                         # Intel SOF audio"
log "       pgrep -a iio-hyprland            # auto-rotation"
log "       hyprctl devices                  # touchscreen"
log ""
log "See the 'After install' section of README.md for the full checklist."
