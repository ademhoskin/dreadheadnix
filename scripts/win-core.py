#!/usr/bin/env python3
"""win-core - rootless Windows Server Core VM helper over qemu:///system.

The install disk/NIC stay SATA/e1000e so Windows Setup needs no drivers.
@virtioWin@ is substituted with the virtio-win store path at build time.
"""

import base64
import os
import shutil
import subprocess
import sys
import tempfile
import time
from datetime import datetime
from pathlib import Path

URI = "qemu:///system"
NET = "default"
POOL = "default"
POOL_DIR = os.environ.get("WIN_CORE_POOL_DIR", "/var/lib/libvirt/images").rstrip("/")
KVM_DEV = os.environ.get("WIN_CORE_KVM_DEV", "/dev/kvm")
VIRTIO_WIN_DIR = os.environ.get("WIN_CORE_VIRTIO_WIN", "@virtioWin@")
NAME = os.environ.get("WIN_CORE_NAME", "win-core")
SSH_USER = os.environ.get("WIN_CORE_SSH_USER", "Administrator")
MEMORY = 8192
VCPUS = 4
DISK_GIB = 64
DRY_RUN = False

USAGE = """win-core - rootless Windows Server Core VM on qemu:///system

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

  win-core dev bootstrap [--toolchains git,rg,fd,fzf,node,python,rust]
                        [--user USER]
  win-core dev mount [--source C:/dev] [--mountpoint DIR]
  win-core dev umount [--mountpoint DIR]
  win-core dev sync SRC [--dest C:/dev/<basename>] [--watch]
  win-core dev exec [--cwd C:/dev/<basename>] -- CMD...

Environment: WIN_CORE_NAME, WIN_CORE_SSH_USER override the domain and the
SSH login user (default Administrator).
"""

DEV_USAGE = """win-core dev - host-side dev workflow for the guest

  win-core dev bootstrap [--toolchains git,rg,fd,fzf,node,python,rust]
                         [--user USER]
  win-core dev mount [--source C:/dev] [--mountpoint DIR]
  win-core dev umount [--mountpoint DIR]
  win-core dev sync SRC [--dest C:/dev/<basename>] [--watch]
  win-core dev exec [--cwd C:/dev/<basename>] -- CMD...

The guest is disposable compute: the editor and repo stay on the host, and
commands reach the guest over SSH at <user>@<lease ip>.
"""


def die(msg, code=1):
    print(f"win-core: {msg}", file=sys.stderr)
    raise SystemExit(code)


def run(cmd, *, check=True, capture=True):
    """Run cmd with an argv list; on failure surface stderr and exit with its code."""
    kwargs = {"text": True, "stdout": subprocess.PIPE, "stderr": subprocess.PIPE} if capture else {}
    proc = subprocess.run(cmd, **kwargs)
    if check and proc.returncode != 0:
        if capture and proc.stderr:
            sys.stderr.write(proc.stderr)
        raise SystemExit(proc.returncode)
    return proc


def virsh(*args, **kwargs):
    return run(["virsh", "-c", URI, *args], **kwargs)


def list_state(kind):
    """Second column of the `virsh {net,pool}-list --all` row for NET/POOL."""
    out = virsh(f"{kind}-list", "--all").stdout.splitlines()
    for line in out[2:]:
        cols = line.split()
        if cols and cols[0] == (NET if kind == "net" else POOL):
            return cols[1]
    return ""


def cmd_setup():
    if not Path(KVM_DEV).exists():
        die("/dev/kvm not present (KVM disabled in BIOS?)")
    if virsh("uri").returncode != 0:
        die(f"cannot connect to {URI} (libvirt or polkit)")
    names = virsh("net-list", "--all", "--name").stdout.splitlines()
    if NET not in names:
        die(f"network '{NET}' is missing; libvirt install is incomplete")
    if NET not in virsh("net-list", "--name").stdout.splitlines():
        virsh("net-start", NET, capture=False)
        virsh("net-autostart", NET, capture=False)
    names = virsh("pool-list", "--all", "--name").stdout.splitlines()
    if POOL not in names:
        virsh("pool-define-as", POOL, "dir", "--target", POOL_DIR, capture=False)
        virsh("pool-build", POOL, capture=False)
        virsh("pool-start", POOL, capture=False)
        virsh("pool-autostart", POOL, capture=False)
    elif POOL not in virsh("pool-list", "--name").stdout.splitlines():
        virsh("pool-start", POOL, capture=False)
    print(f"net {NET}: {list_state('net')}")
    print(f"pool {POOL}: {list_state('pool')}")


def vol_exists(vol):
    return virsh("vol-info", "--pool", POOL, vol, check=False).returncode == 0


def vol_bytes(vol):
    """Size of a volume's backing file, or None if the volume is missing."""
    proc = virsh("vol-path", "--pool", POOL, vol, check=False)
    if proc.returncode != 0:
        return None
    try:
        return os.stat(proc.stdout.strip()).st_size
    except OSError:
        return None


def vol_upload(vol, path):
    size = os.stat(path).st_size
    if vol_exists(vol):
        virsh("vol-delete", "--pool", POOL, vol, capture=False)
    virsh("vol-create-as", POOL, vol, str(size), "--format", "raw", capture=False)
    virsh("vol-upload", "--pool", POOL, vol, path)


def pack_virtio_iso(dest):
    run(["xorriso", "-as", "mkisofs", "-quiet", "-r", "-J", "-V", "virtio-win",
         "-o", str(dest), VIRTIO_WIN_DIR])


def install_cmd(iso, virtio, *extra):
    if DRY_RUN:
        disk = f"path={POOL_DIR}/{NAME}.qcow2,size={DISK_GIB},format=qcow2,bus=sata"
    else:
        disk = f"vol={POOL}/{NAME}.qcow2,format=qcow2,bus=sata"
    args = [
        "--connect", URI,
        "--name", NAME,
        "--memory", str(MEMORY),
        "--vcpus", str(VCPUS),
        "--cpu", "host-passthrough",
        "--machine", "q35",
        "--boot", "uefi",
        "--disk", disk,
        "--cdrom", iso,
        "--disk", f"path={virtio},device=cdrom,bus=sata",
        "--network", f"network={NET},model=e1000e",
        "--graphics", "vnc,listen=127.0.0.1",
        "--video", "vga",
        "--serial", "pty",
        "--osinfo", "win2k22",
        "--noautoconsole",
        # Windows Setup reboots mid-install, so the domain must survive it.
        "--events", "on_reboot=restart",
    ]
    run(["virt-install", *args, *extra], capture=False)


def cmd_create(argv):
    global NAME, MEMORY, VCPUS, DISK_GIB, DRY_RUN, POOL_DIR
    iso = ""
    it = iter(argv)
    for opt in it:
        if opt == "--dry-run":
            DRY_RUN = True
        elif opt in ("--name", "--memory", "--vcpus", "--disk-gib"):
            value = next(it, None)
            if value is None:
                die(f"{opt} needs a value")
            if opt == "--name":
                NAME = value
            elif opt == "--memory":
                MEMORY = value
            elif opt == "--vcpus":
                VCPUS = value
            else:
                DISK_GIB = value
        elif opt.startswith("-"):
            die(f"unknown option {opt}")
        else:
            iso = opt
    if not iso:
        die("usage: win-core create <server-iso> [options]")
    if not (os.path.isfile(iso) and os.access(iso, os.R_OK)):
        die(f"cannot read ISO: {iso}")
    cmd_setup()

    virtio_iso = f"{POOL_DIR}/virtio-win.iso"
    if iso.startswith(POOL_DIR + "/"):
        iso_path = iso
    else:
        iso_path = f"{POOL_DIR}/win-core-install.iso"

    if virsh("dominfo", NAME, check=False).returncode == 0:
        die(f"domain '{NAME}' already exists")

    if DRY_RUN:
        # Print-only: virt-install validates --cdrom paths even for --print-xml
        # and creates a disk volume for any path inside a libvirt pool, so the
        # dry run points --disk at a scratch dir removed however it exits.
        real_pool = POOL_DIR
        scratch = tempfile.mkdtemp(prefix="win-core-dryrun.", dir=tempfile.gettempdir())
        tmp_iso = None
        try:
            POOL_DIR = scratch
            virtio_src = f"{real_pool}/virtio-win.iso"
            if not vol_exists("virtio-win.iso"):
                fd, tmp_iso = tempfile.mkstemp(prefix="virtio-win.",
                                               suffix=".iso",
                                               dir=tempfile.gettempdir())
                os.close(fd)
                virtio_src = tmp_iso
                pack_virtio_iso(tmp_iso)
            install_cmd(iso, virtio_src, "--print-xml")
        finally:
            shutil.rmtree(scratch, ignore_errors=True)
            if tmp_iso:
                Path(tmp_iso).unlink(missing_ok=True)
        print("dry run: nothing was created or uploaded")
        return

    if iso_path != iso and vol_bytes("win-core-install.iso") != os.stat(iso).st_size:
        # other domains may be booted from the cached ISO, so only replace
        # it when it is missing or a different size than the source
        print("uploading install ISO to pool...")
        vol_upload("win-core-install.iso", iso)
    if not vol_exists("virtio-win.iso"):
        fd, tmp = tempfile.mkstemp(prefix="virtio-win.", suffix=".iso",
                                   dir=tempfile.gettempdir())
        os.close(fd)
        try:
            print("packing virtio-win drivers into an ISO...")
            pack_virtio_iso(tmp)
            vol_upload("virtio-win.iso", tmp)
        finally:
            Path(tmp).unlink(missing_ok=True)

    if not vol_exists(f"{NAME}.qcow2"):
        virsh("vol-create-as", POOL, f"{NAME}.qcow2", f"{DISK_GIB}G",
              "--format", "qcow2", capture=False)

    install_cmd(iso_path, virtio_iso)
    print()
    print("Next steps:")
    print("  win-core vnc            graphical console for Windows Setup")
    print("  choose 'Standard ... Core' (no Desktop Experience) edition")
    print("  set the local Administrator password when prompted")
    print("  after install: win-core ps, then win-core ssh / win-core vnc")


PS_TEXT = """Post-install PowerShell (run as Administrator on the guest):

  Set-ItemProperty 'HKLM:\\SYSTEM\\CurrentControlSet\\Control\\Terminal Server' -Name fDenyTSConnections -Value 0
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
"""

DRIVERS_TEXT = """The second CD-ROM is virtio-win. Inside the guest, run:

  E:\\virtio-win-guest-tools.exe

That installs all virtio drivers plus the QEMU guest agent. The install
disk (SATA) and NIC (e1000e) work without them; switching to virtio
disk/NIC afterwards is optional (edit the domain XML with virsh).
"""


def lease_ip():
    """DHCP lease IPv4 of the domain, or None when virsh reports none."""
    out = virsh("domifaddr", "--source", "lease", NAME, check=False,
                capture=True).stdout
    for line in out.splitlines()[2:]:
        cols = line.split()
        if len(cols) >= 4 and cols[3].split("/")[0]:
            return cols[3].split("/")[0]
    return None


def domain_ip():
    ip = lease_ip()
    if not ip:
        die(f"no lease for '{NAME}'; is it running and networked?")
    print(ip)


def ps_encode(script):
    """PowerShell EncodedCommand payload: base64 of the script in UTF-16LE."""
    return base64.b64encode(script.encode("utf-16-le")).decode("ascii")


def ps_quote(text):
    return "'" + text.replace("'", "''") + "'"


def ps_run(ip, script):
    """Run a PowerShell script on the guest; surface stderr, propagate rc."""
    return run(["ssh", f"{SSH_USER}@{ip}", "powershell", "-NoProfile",
                "-ExecutionPolicy", "Bypass", "-EncodedCommand",
                ps_encode(script)], capture=True)


def dev_target():
    """Resolve and announce the guest SSH target; dies when there is no lease."""
    ip = lease_ip()
    if not ip:
        die(f"no lease for '{NAME}'; is it running and networked?")
    print(f"target: {SSH_USER}@{ip}")
    return ip


def ssh_ok(ip):
    return subprocess.run(
        ["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=5",
         f"{SSH_USER}@{ip}", "true"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0


BOOTSTRAP_TOOLS = {
    "git": "git",
    "rg": "ripgrep",
    "fd": "fd",
    "fzf": "fzf",
    "node": "nodejs",
    "python": "python",
    "rust": "rustup",
}


def ps_bootstrap(packages):
    installs = " ".join(packages)
    names = ",".join(ps_quote(p) for p in packages)
    return rf"""$ErrorActionPreference = 'Stop'
Set-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem -Name LongPathsEnabled -Value 1
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned -Force
if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {{
    irm get.scoop.sh | iex
}}
scoop install {installs}
foreach ($t in @({names})) {{
    & $t --version
}}
"""


def dev_bootstrap(argv):
    global SSH_USER
    toolchains = set(BOOTSTRAP_TOOLS)
    it = iter(argv)
    for opt in it:
        if opt == "--help":
            print(DEV_USAGE, end="")
            return
        if opt == "--toolchains":
            value = next(it, None)
            if not value:
                die("--toolchains needs a comma-separated list")
            toolchains = {t.strip() for t in value.split(",") if t.strip()}
        elif opt == "--user":
            value = next(it, None)
            if not value:
                die("--user needs a name")
            SSH_USER = value
        elif opt.startswith("-"):
            die(f"unknown option {opt}")
    unknown = toolchains - set(BOOTSTRAP_TOOLS)
    if unknown:
        die(f"unknown toolchains: {','.join(sorted(unknown))}; "
            f"choose from {','.join(sorted(BOOTSTRAP_TOOLS))}")
    packages = [BOOTSTRAP_TOOLS[t] for t in sorted(toolchains)]
    ip = dev_target()
    if not ssh_ok(ip):
        # needs the operator's password/key passphrase, so it inherits the tty
        print("no working SSH key yet; running ssh-copy-id (interactive, "
              "enter the guest password when asked)")
        run(["ssh-copy-id", f"{SSH_USER}@{ip}"], capture=False)
    print("provisioning over SSH...")
    ps_run(ip, ps_bootstrap(packages))
    print(f"bootstrap done: {SSH_USER}@{ip}")


def default_mountpoint(source):
    name = source.rstrip("/").split("/")[-1].replace(":", "") or "dev"
    return Path.home() / "mnt" / name


def dev_mount(argv):
    source = "C:/dev"
    mountpoint = None
    it = iter(argv)
    for opt in it:
        if opt == "--help":
            print(DEV_USAGE, end="")
            return
        if opt == "--source":
            source = next(it, None)
            if not source:
                die("--source needs a path")
        elif opt == "--mountpoint":
            mountpoint = next(it, None)
            if not mountpoint:
                die("--mountpoint needs a path")
        elif opt.startswith("-"):
            die(f"unknown option {opt}")
    mountpoint = Path(mountpoint) if mountpoint else default_mountpoint(source)
    if os.path.ismount(mountpoint):
        die(f"{mountpoint} is already a mountpoint")
    ip = dev_target()
    mountpoint.mkdir(parents=True, exist_ok=True)
    run(["sshfs", "-o", "reconnect,ServerAliveInterval=15,ServerAliveCountMax=3",
         f"{SSH_USER}@{ip}:/{source}", str(mountpoint)], capture=True)
    print(mountpoint)


def dev_umount(argv):
    mountpoint = None
    it = iter(argv)
    for opt in it:
        if opt == "--help":
            print(DEV_USAGE, end="")
            return
        if opt == "--mountpoint":
            mountpoint = next(it, None)
            if not mountpoint:
                die("--mountpoint needs a path")
        elif opt.startswith("-"):
            die(f"unknown option {opt}")
    mountpoint = Path(mountpoint) if mountpoint else Path.home() / "mnt"
    # sshfs 3.x unmounts via fuse3's fusermount3; plain fusermount is fuse2
    fusermount = shutil.which("fusermount3") or shutil.which("fusermount")
    if fusermount is None:
        die("no fusermount3/fusermount (sshfs/FUSE not available on this host)")
    run([fusermount, "-u", str(mountpoint)], capture=False)
    print(f"unmounted {mountpoint}")


def tree_sigmas(src):
    """Cheap change signature of a tree: (path, mtime, size) for each file."""
    sig = []
    for root, _, files in os.walk(src):
        for f in files:
            p = Path(root) / f
            try:
                st = p.stat()
            except OSError:
                continue
            sig.append((str(p), st.st_mtime_ns, st.st_size))
    return sig


def dev_sync_once(ip, src, dest):
    ps_run(ip, f"New-Item -ItemType Directory -Force -Path {ps_quote(dest)} | Out-Null")
    tar = subprocess.Popen(["tar", "-C", str(src), "-cf", "-", "."],
                           stdout=subprocess.PIPE)
    try:
        ssh = subprocess.run(
            ["ssh", f"{SSH_USER}@{ip}",
             f"tar -xf - -C {dest}"],
            stdin=tar.stdout, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            text=True)
    finally:
        tar.stdout.close()
        tar_rc = tar.wait()
    if tar_rc != 0 or ssh.returncode != 0:
        if ssh.stderr:
            sys.stderr.write(ssh.stderr)
        raise SystemExit(ssh.returncode or tar_rc)
    print(f"synced {src} -> {SSH_USER}@{ip}:{dest}")


def dev_sync(argv):
    src = None
    dest = None
    watch = False
    it = iter(argv)
    for opt in it:
        if opt == "--help":
            print(DEV_USAGE, end="")
            return
        if opt == "--dest":
            dest = next(it, None)
            if not dest:
                die("--dest needs a path")
        elif opt == "--watch":
            watch = True
        elif opt.startswith("-"):
            die(f"unknown option {opt}")
        elif src is None:
            src = opt
        else:
            die(f"unexpected argument {opt}")
    if src is None:
        die("usage: win-core dev sync SRC [--dest PATH] [--watch]")
    src = Path(src)
    if not src.is_dir():
        die(f"not a directory: {src}")
    dest = dest or f"C:/dev/{src.resolve().name}"
    ip = dev_target()
    if not watch:
        dev_sync_once(ip, src, dest)
        return
    print(f"watching {src}; Ctrl-C to stop")
    sigmas = tree_sigmas(src)
    dev_sync_once(ip, src, dest)
    try:
        while True:
            time.sleep(2)
            fresh = tree_sigmas(src)
            if fresh == sigmas:
                continue
            sigmas = fresh
            try:
                dev_sync_once(ip, src, dest)
            except SystemExit:
                print("sync failed (SSH hiccup?); retrying on next change")
    except KeyboardInterrupt:
        print("\nstopped")


def dev_exec(argv):
    cwd = None
    cmd = []
    it = iter(argv)
    for opt in it:
        if opt == "--help":
            print(DEV_USAGE, end="")
            return
        if opt == "--cwd":
            cwd = next(it, None)
            if not cwd:
                die("--cwd needs a path")
        elif opt == "--":
            cmd = list(it)
            break
        elif opt.startswith("-"):
            die(f"unknown option {opt}")
        else:
            cmd.append(opt)
    if not cmd:
        die("usage: win-core dev exec [--cwd PATH] -- CMD...")
    cwd = cwd or f"C:/dev/{Path.cwd().name}"
    lines = [f"Set-Location -LiteralPath {ps_quote(cwd)}",
             "& " + " ".join(ps_quote(a) for a in cmd)]
    ip = dev_target()
    proc = subprocess.run(
        ["ssh", f"{SSH_USER}@{ip}", "powershell", "-NoProfile",
         "-ExecutionPolicy", "Bypass", "-EncodedCommand",
         ps_encode("\n".join(lines) + "\n")])
    raise SystemExit(proc.returncode)


def cmd_dev(argv):
    if not argv or argv[0] in ("help", "-h", "--help"):
        print(DEV_USAGE, end="")
        return
    sub = argv[0]
    rest = argv[1:]
    if sub == "bootstrap":
        dev_bootstrap(rest)
    elif sub == "mount":
        dev_mount(rest)
    elif sub == "umount":
        dev_umount(rest)
    elif sub == "sync":
        dev_sync(rest)
    elif sub == "exec":
        dev_exec(rest)
    else:
        print(DEV_USAGE, file=sys.stderr, end="")
        raise SystemExit(2)


def cmd_destroy():
    print(f"This deletes '{NAME}' AND its disk storage. "
          "Type the name to confirm: ", end="", flush=True)
    try:
        reply = sys.stdin.readline().rstrip("\n")
    except EOFError:
        reply = ""
    if reply != NAME:
        die("aborted")
    virsh("shutdown", NAME, check=False, capture=True)
    virsh("destroy", NAME, check=False, capture=True)
    virsh("undefine", NAME, "--nvram", "--snapshots-metadata")
    virsh("vol-delete", "--pool", POOL, f"{NAME}.qcow2", check=False, capture=False)
    print(f"destroyed '{NAME}'")


def main(argv):
    global NAME
    cmd = argv[1] if len(argv) > 1 else "help"
    if cmd == "setup":
        cmd_setup()
    elif cmd == "create":
        cmd_create(argv[2:])
    elif cmd == "start":
        virsh("start", NAME, capture=False)
    elif cmd == "shutdown":
        virsh("shutdown", NAME, capture=False)
    elif cmd == "destroy":
        cmd_destroy()
    elif cmd == "status":
        virsh("dominfo", NAME, capture=False)
    elif cmd == "vnc":
        run(["virt-viewer", "--connect", URI, NAME], capture=False)
    elif cmd == "console":
        virsh("console", NAME, capture=False)
    elif cmd == "ip":
        domain_ip()
    elif cmd == "dev":
        cmd_dev(argv[2:])
    elif cmd == "ssh":
        # capture the IP without printing it, like $(domain_ip)
        out = virsh("domifaddr", "--source", "lease", NAME, check=False).stdout
        ip = ""
        for line in out.splitlines()[2:]:
            cols = line.split()
            if len(cols) >= 4 and cols[3].split("/")[0]:
                ip = cols[3].split("/")[0]
                break
        if not ip:
            die(f"no lease for '{NAME}'; is it running and networked?")
        os.execvp("ssh", ["ssh", "-o", "StrictHostKeyChecking=accept-new",
                          f"Administrator@{ip}"])
    elif cmd == "ps":
        print(PS_TEXT, end="")
    elif cmd == "drivers":
        print(DRIVERS_TEXT, end="")
    elif cmd == "snapshot":
        snap = argv[2] if len(argv) > 2 else datetime.now().strftime("snap-%Y%m%d-%H%M%S")
        virsh("snapshot-create-as", NAME, snap, capture=False)
    elif cmd in ("help", "-h", "--help"):
        print(USAGE, end="")
    else:
        print(USAGE, file=sys.stderr, end="")
        raise SystemExit(2)


if __name__ == "__main__":
    main(sys.argv)
