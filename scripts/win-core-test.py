#!/usr/bin/env python3
"""Hermetic regression tests for win-core.py.

Fake virsh/virt-install/xorriso on PATH record their argv; nothing reaches a
real libvirt daemon and no state is created.
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SCRIPT = REPO / "scripts" / "win-core.py"
KVM_DEV = os.environ.get("WIN_CORE_KVM_DEV", "/dev/kvm")

# only the create path reaches win-core's /dev/kvm check; destroy and the
# early-abort tests never need it
requires_kvm = unittest.skipUnless(Path(KVM_DEV).exists(),
                                 f"{KVM_DEV} not present, cannot run")


def fake_header():
    return (
        "#!/usr/bin/env python3\n"
        "import json, os, sys, time\n"
        "args = sys.argv[1:]\n"
        "name = os.path.basename(sys.argv[0])\n"
        "seq = str(time.monotonic_ns())\n"
        "for log in (name + '.log', 'all.log'):\n"
        "    with open(os.path.join(os.environ['CALLS'], log), 'a') as f:\n"
        "        f.write(json.dumps([seq, name, args]) + '\\n')\n"
    )


FAKE_VIRSH = fake_header() + """
cmd = args[2] if len(args) > 2 else ''
if cmd in ('net-list', 'pool-list'):
    if '--name' in args:
        print('default')
    else:
        print('Name\\n----\\ndefault active')
    sys.exit(0)
if cmd == 'vol-info':
    # win-core.qcow2 does not exist unless the scenario opts in; virtio-win.iso
    # exists unless the scenario opts out.
    vol = args[5] if len(args) > 5 else ''
    if vol == 'win-core.qcow2':
        sys.exit(0 if os.environ.get('VIRSH_VOL_QCOW2_EXISTS') else 1)
    if vol == 'win-core-install.iso':
        sys.exit(0 if os.environ.get('VIRSH_VOL_INSTALL_EXISTS') else 1)
    if vol == 'virtio-win.iso':
        sys.exit(1 if os.environ.get('VIRSH_VOL_INFO_FAIL') else 0)
    sys.exit(1)
if cmd == 'vol-path':
    vol = args[5] if len(args) > 5 else ''
    if vol == 'win-core-install.iso' and os.environ.get('VIRSH_VOL_INSTALL_EXISTS'):
        print(os.path.join(os.environ['WIN_CORE_POOL_DIR'], vol))
        sys.exit(0)
    sys.exit(1)
if cmd == 'dominfo':
    sys.exit(0 if os.environ.get('VIRSH_DOM_EXISTS') else 1)
sys.exit(0)
"""

FAKE_VIRT_INSTALL = fake_header() + """
if '--print-xml' in args:
    print("<domain type='kvm'><name>fake</name></domain>")
sys.exit(0)
"""

FAKE_XORRISO = fake_header() + "\nsys.exit(0)\n"


class WinCoreTest(unittest.TestCase):
    def setUp(self):
        self.work = Path(tempfile.mkdtemp(prefix="win-core-test."))
        self.addCleanup(shutil.rmtree, self.work, ignore_errors=True)
        self.bin = self.work / "bin"
        self.bin.mkdir()
        for name, src in (("virsh", FAKE_VIRSH),
                         ("virt-install", FAKE_VIRT_INSTALL),
                         ("xorriso", FAKE_XORRISO)):
            path = self.bin / name
            path.write_text(src)
            path.chmod(0o755)
        (self.work / "virtio-dir").mkdir()
        (self.work / "server.iso").write_text("data\n")
        (self.work / "pool").mkdir()

    def run_cmd(self, calls, *args, stdin=None):
        env = dict(os.environ, **{
            "PATH": f"{self.bin}:{os.environ['PATH']}",
            "HOME": str(self.work / "home"),
            "XDG_CONFIG_HOME": str(self.work / "xdg"),
            "XDG_CACHE_HOME": str(self.work / "xdg-cache"),
            "CALLS": str(calls),
            "WIN_CORE_VIRTIO_WIN": str(self.work / "virtio-dir"),
            "WIN_CORE_NAME": "win-core",
            "WIN_CORE_POOL_DIR": str(self.work / "pool"),
            "WIN_CORE_KVM_DEV": KVM_DEV,
            "TMPDIR": str(self.work),
        })
        (self.work / "home").mkdir(exist_ok=True)
        return subprocess.run([sys.executable, str(SCRIPT), *args],
                              env=env, text=True, capture_output=True,
                              input=stdin)

    def scenario(self, name):
        calls = self.work / f"calls-{name}"
        shutil.rmtree(calls, ignore_errors=True)
        calls.mkdir()
        return calls

    def tool_calls(self, calls, tool):
        log = calls / f"{tool}.log"
        if not log.exists():
            return []
        return [json.loads(line)[2] for line in log.read_text().splitlines()]

    def argv(self, calls, tool):
        calls_ = self.tool_calls(calls, tool)
        self.assertEqual(len(calls_), 1, f"expected one {tool} call: {calls_}")
        return calls_[0]

    def all_calls(self, calls):
        log = calls / "all.log"
        if not log.exists():
            return []
        return [json.loads(line)[1:3] for line in log.read_text().splitlines()]

    def assert_clean_forwarding(self, args):
        for prev, arg in zip(args, args[1:]):
            if not prev.startswith("-") and not arg.startswith("-"):
                self.fail(f"virt-install got bare positional args: {args}")

    def assert_flag_value(self, args, flag, value):
        # multiple --disk flags are expected; the value must ride one of them
        idxs = [i for i, a in enumerate(args) if a == flag]
        self.assertTrue(idxs, f"no {flag} in {args}")
        matches = [args[i + 1] for i in idxs
                   if i + 1 < len(args) and value in args[i + 1]]
        self.assertEqual(len(matches), 1, f"{value} not a lone {flag} value: {args}")

    def assert_cdrom_shape(self, args):
        self.assertEqual(args.count("--cdrom"), 1)
        self.assertEqual(sum(1 for a in args if "device=cdrom" in a), 1)
        self.assertRegex(
            [a for a in args if "device=cdrom" in a][0],
            r"^path=[^,]*,device=cdrom,bus=sata$")

    @requires_kvm
    def test_dry_run(self):
        calls = self.scenario("dryrun")
        res = self.run_cmd(calls, "create", str(self.work / "server.iso"), "--dry-run")
        self.assertEqual(res.returncode, 0, res.stderr)
        args = self.argv(calls, "virt-install")
        self.assertIn("net default: active", res.stdout)
        self.assertIn("pool default: active", res.stdout)
        self.assertIn("--print-xml", args)
        self.assertIn("<domain", res.stdout)
        mutating = ("vol-create-as", "vol-upload", "vol-delete", "define")
        for virsh_call in self.tool_calls(calls, "virsh"):
            self.assertNotIn(virsh_call[2], mutating,
                             f"dry run recorded mutating virsh call: {virsh_call}")
        self.assertFalse((calls / "xorriso.log").exists())
        self.assert_clean_forwarding(args)
        self.assert_cdrom_shape(args)
        self.assert_flag_value(args, "--cdrom", str(self.work / "server.iso"))
        self.assert_flag_value(args, "--disk", str(self.work / "pool" / "virtio-win.iso"))
        disks = [a for a in args if a.startswith("path=") and ",size=" in a]
        self.assertEqual(len(disks), 1)
        disk = disks[0].split(",")[0][len("path="):]
        self.assertNotIn(str(self.work / "pool"), disk)
        self.assertIn(str(self.work), disk)
        self.assertFalse(list(self.work.glob("win-core-dryrun.*")))
        self.assertIn("dry run: nothing was created or uploaded", res.stdout)

    def test_missing_iso(self):
        calls = self.scenario("missingiso")
        res = self.run_cmd(calls, "create", str(self.work / "no-such.iso"), "--dry-run")
        self.assertNotEqual(res.returncode, 0)
        self.assertFalse((calls / "virt-install.log").exists())

    def test_unknown_option(self):
        calls = self.scenario("badopt")
        res = self.run_cmd(calls, "create", str(self.work / "server.iso"), "--bogus")
        self.assertNotEqual(res.returncode, 0)
        self.assertIn("unknown option --bogus", res.stderr)
        self.assertFalse((calls / "virt-install.log").exists())

    @requires_kvm
    def test_real_create(self):
        calls = self.scenario("realcreate")
        res = self.run_cmd(calls, "create", str(self.work / "server.iso"))
        self.assertEqual(res.returncode, 0, res.stderr)
        args = self.argv(calls, "virt-install")
        self.assertIn("net default: active", res.stdout)
        self.assertIn("pool default: active", res.stdout)
        self.assertNotIn("--print-xml", args)
        self.assertIn("--noautoconsole", args)
        self.assertEqual(args[args.index("--events") + 1], "on_reboot=restart")
        self.assert_clean_forwarding(args)
        self.assert_cdrom_shape(args)
        self.assert_flag_value(args, "--cdrom",
                               str(self.work / "pool" / "win-core-install.iso"))
        self.assert_flag_value(args, "--disk", str(self.work / "pool" / "virtio-win.iso"))
        self.assertIn("vol=default/win-core.qcow2,format=qcow2,bus=sata", args)
        self.assertFalse(any(",size=" in a for a in args))
        virsh_calls = self.tool_calls(calls, "virsh")
        creates = [c for c in virsh_calls if c[2:6] == ["vol-create-as", "default",
                                                        "win-core.qcow2", "64G"]]
        self.assertEqual(len(creates), 1, virsh_calls)
        self.assertIn(["vol-create-as", "default", "win-core-install.iso", "5",
                       "--format", "raw"], [c[2:] for c in virsh_calls])
        # the install ISO must be uploaded before virt-install runs
        all_calls = self.all_calls(calls)
        upload_pos = next(i for i, (tool, a) in enumerate(all_calls)
                         if tool == "virsh" and a[2] == "vol-upload")
        install_pos = next(i for i, (tool, _) in enumerate(all_calls)
                           if tool == "virt-install")
        self.assertLess(upload_pos, install_pos)

    @requires_kvm
    def test_existing_volume_reused(self):
        calls = self.scenario("volexists")
        os.environ["VIRSH_VOL_QCOW2_EXISTS"] = "1"
        try:
            res = self.run_cmd(calls, "create", str(self.work / "server.iso"))
        finally:
            del os.environ["VIRSH_VOL_QCOW2_EXISTS"]
        self.assertEqual(res.returncode, 0, res.stderr)
        virsh_calls = self.tool_calls(calls, "virsh")
        self.assertFalse([c for c in virsh_calls
                          if c[2:5] == ["vol-create-as", "default", "win-core.qcow2"]])
        self.assertIn("vol=default/win-core.qcow2,format=qcow2,bus=sata",
                      self.argv(calls, "virt-install"))

    @requires_kvm
    def test_virtio_pack(self):
        calls = self.scenario("xorrisobranch")
        os.environ["VIRSH_VOL_INFO_FAIL"] = "1"
        try:
            res = self.run_cmd(calls, "create", str(self.work / "server.iso"),
                               "--dry-run")
        finally:
            del os.environ["VIRSH_VOL_INFO_FAIL"]
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("--print-xml", self.argv(calls, "virt-install"))
        self.assertTrue((calls / "xorriso.log").exists())
        xargs = self.argv(calls, "xorriso")
        tmp_iso = xargs[xargs.index("-o") + 1]
        self.assertIn(str(self.work), tmp_iso)
        self.assertFalse(Path(tmp_iso).exists(), f"temp virtio ISO leaked at {tmp_iso}")
        self.assertFalse(list(self.work.glob("virtio-win.*.iso")))

    @requires_kvm
    def test_create_reuses_cached_install_iso(self):
        calls = self.scenario("cachediso")
        os.environ["VIRSH_VOL_INSTALL_EXISTS"] = "1"
        cached = self.work / "pool" / "win-core-install.iso"
        cached.write_text("data\n")  # same size as the source ISO
        try:
            res = self.run_cmd(calls, "create", str(self.work / "server.iso"))
        finally:
            del os.environ["VIRSH_VOL_INSTALL_EXISTS"]
        self.assertEqual(res.returncode, 0, res.stderr)
        virsh_calls = [c[2:] for c in self.tool_calls(calls, "virsh")]
        self.assertFalse([c for c in virsh_calls
                          if c[0] in ("vol-create-as", "vol-upload", "vol-delete")
                          and "win-core-install.iso" in c],
                         virsh_calls)
        self.assertNotIn("uploading install ISO to pool...", res.stdout)
        self.assert_flag_value(self.argv(calls, "virt-install"), "--cdrom", str(cached))

    @requires_kvm
    def test_create_reuploads_on_size_mismatch(self):
        calls = self.scenario("isomismatch")
        os.environ["VIRSH_VOL_INSTALL_EXISTS"] = "1"
        (self.work / "pool" / "win-core-install.iso").write_text("stale!!")
        try:
            res = self.run_cmd(calls, "create", str(self.work / "server.iso"))
        finally:
            del os.environ["VIRSH_VOL_INSTALL_EXISTS"]
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("uploading install ISO to pool...", res.stdout)
        virsh_calls = [c[2:] for c in self.tool_calls(calls, "virsh")]
        self.assertIn(["vol-delete", "--pool", "default", "win-core-install.iso"],
                      virsh_calls)
        self.assertIn(["vol-create-as", "default", "win-core-install.iso", "5",
                       "--format", "raw"], virsh_calls)
        self.assertTrue([c for c in virsh_calls
                         if c[0] == "vol-upload"
                         and c[3] == "win-core-install.iso"], virsh_calls)

    @requires_kvm
    def test_domain_already_exists(self):
        calls = self.scenario("domexists")
        os.environ["VIRSH_DOM_EXISTS"] = "1"
        try:
            res = self.run_cmd(calls, "create", str(self.work / "server.iso"))
        finally:
            del os.environ["VIRSH_DOM_EXISTS"]
        self.assertNotEqual(res.returncode, 0)
        self.assertIn("domain 'win-core' already exists", res.stderr)
        self.assertFalse((calls / "virt-install.log").exists())
        virsh_calls = [c[2:] for c in self.tool_calls(calls, "virsh")]
        self.assertFalse([c for c in virsh_calls if c[0] == "vol-upload"], virsh_calls)

    @requires_kvm
    def test_real_create_packs_virtio(self):
        calls = self.scenario("realvirtio")
        os.environ["VIRSH_VOL_INFO_FAIL"] = "1"
        try:
            res = self.run_cmd(calls, "create", str(self.work / "server.iso"))
        finally:
            del os.environ["VIRSH_VOL_INFO_FAIL"]
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertTrue((calls / "xorriso.log").exists())
        xargs = self.argv(calls, "xorriso")
        tmp_iso = xargs[xargs.index("-o") + 1]
        self.assertIn(str(self.work), tmp_iso)
        self.assertFalse(Path(tmp_iso).exists(),
                         f"temp virtio ISO leaked at {tmp_iso}")
        self.assertFalse(list(self.work.glob("virtio-win.*.iso")))
        virsh_calls = [c[2:] for c in self.tool_calls(calls, "virsh")]
        self.assertTrue([c for c in virsh_calls
                         if c[0] == "vol-upload" and c[3] == "virtio-win.iso"],
                        virsh_calls)

    def test_destroy_ok(self):
        calls = self.scenario("destroyok")
        res = self.run_cmd(calls, "destroy", stdin="win-core\n")
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("destroyed 'win-core'", res.stdout)
        virsh_calls = self.tool_calls(calls, "virsh")
        undefines = [c for c in virsh_calls if c[2] == "undefine"]
        self.assertTrue(undefines, virsh_calls)
        self.assertEqual(undefines[0],
                         ["-c", "qemu:///system", "undefine", "win-core",
                          "--nvram", "--snapshots-metadata"])
        self.assertFalse([c for c in virsh_calls if "--remove-all-storage" in c])
        deletes = [c for c in virsh_calls
                   if c[2:5] == ["vol-delete", "--pool", "default"]
                   and c[5] == "win-core.qcow2"]
        self.assertEqual(len(deletes), 1, virsh_calls)

    def test_destroy_wrong_confirmation(self):
        calls = self.scenario("destroywrong")
        res = self.run_cmd(calls, "destroy", stdin="nope\n")
        self.assertNotEqual(res.returncode, 0)
        self.assertIn("aborted", res.stderr)
        self.assertFalse([c for c in self.tool_calls(calls, "virsh")
                          if c[2] == "undefine"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
