# Windows Server Core in a VM

`win-core` (installed by home-manager from `scripts/win-core.py`) manages a
Windows Server Core VM under `qemu:///system`, with no sudo. It relies on the
`libvirtd`/`kvm` groups and polkit, which this laptop's configuration grants.

## Setup

```sh
win-core setup
```

Checks `/dev/kvm` and `qemu:///system` access, starts the `default` network
and storage pool if they are down, and prints their state.

## The ISO

Windows Server is not in this repo and must be downloaded from Microsoft's
evaluation center (`*.iso` is gitignored):

- Server 2022: <https://www.microsoft.com/en-us/evalcenter/download-windows-server-2022>
- Server 2025: <https://www.microsoft.com/en-us/evalcenter/download-windows-server-2025>

Grab the **ISO** download, not the VHD. The evaluation key is on the same page.

## Create and install

```sh
win-core create "$HOME/isos/Windows Server 2022 SERVER_EVAL_x64FRE.en-us.iso"
# options: --name --memory --vcpus --disk-gib --dry-run
```

This uploads the ISO into the `default` pool, but only when the cached
`win-core-install.iso` volume is missing or its size differs from the source
ISO (a different ISO with the same byte size is wrongly reused). It packs the
nixpkgs `virtio-win` driver tree into a second CD-ROM, and runs `virt-install`
(UEFI, q35, 64 GiB qcow2). The install disk is SATA and the NIC e1000e on
purpose: Windows Setup needs no third-party drivers.

Then:

```sh
win-core vnc     # graphical console for Setup
```

In Setup, pick a **Core** edition (no Desktop Experience), and set the local
Administrator password. First boot after install reboots once; just reconnect.

## Headless access

After Setup finishes, get the PowerShell block that enables RDP, the OpenSSH
server and the EMS serial console, and run it in the guest (`win-core vnc`,
then a guest cmd prompt):

```sh
win-core ps      # prints the block
```

Reboot the guest once EMS is on. Then from the host:

```sh
win-core ip      # DHCP lease from the default (192.168.122.0/24) network
win-core ssh     # ssh Administrator@<ip>
win-core console # EMS over the serial console (works when RDP/SSH cannot)
```

RDP with the installed `xfreerdp`:

```sh
xfreerdp /v:$(win-core ip) /u:Administrator /dynamic-resolution
```

## virtio drivers

The second CD-ROM is the virtio-win ISO. In the guest, run
`E:\virtio-win-guest-tools.exe` (`win-core drivers` prints this). Switching
the disk/NIC to virtio afterwards is optional; the defaults already work.

## Snapshots

```sh
win-core snapshot before-updates
win-core status   # see running state
```

Internal qcow2 snapshots via `virsh snapshot-create-as`. Revert with
`virsh -c qemu:///system snapshot-revert win-core <name>`; `destroy`
also works on a snapshotted VM (it drops the snapshot metadata).

## Kernel debugging

`win-core ps` also shows the optional `bcdedit /debug on` block pointing
WinDbg's network transport at 192.168.122.1:50000 (the host side of the
libvirt NAT). WinDbg is Windows-only, so this needs another Windows machine
or VM: the debugger host forwards UDP 50000 to 192.168.122.1, or the Windows
debugger VM sits on the same `default` network. KDNET over NAT is limited;
for serious work consider a second NIC bridged to a local network.

## Cleanup

```sh
win-core shutdown      # graceful
win-core destroy       # typed confirmation, undefines and deletes the disk
```

`destroy` removes the domain and its disk volume but leaves the cached
virtio-win.iso and the uploaded install ISO volume in the pool.
