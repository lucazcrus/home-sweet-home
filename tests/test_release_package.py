#!/usr/bin/env python3
"""Release invariants and failed-export preservation; Godot itself is tested separately."""

from __future__ import annotations

import hashlib
import importlib.util
import os
import plistlib
import shutil
import stat
import struct
import subprocess
import tempfile
import unittest
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


PROJECT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("home_package", PROJECT / "tools/verify-macos-package.py")
PACKAGE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PACKAGE)


class ReleasePackageTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary = tempfile.TemporaryDirectory(prefix="home package ")
        self.addCleanup(self.temporary.cleanup)
        self.directory = Path(self.temporary.name)
        self.repository = self.directory / "checkout"
        self.repository.mkdir()
        (self.repository / "project.godot").write_text('[application]\nconfig/version="0.5.7"\n')
        for filename, source in PACKAGE.EXTRAS.items():
            path = self.repository / source
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("#!/bin/bash\nexit 0\n" if filename.endswith((".sh", ".command")) else filename + "\n")
            if filename.endswith((".sh", ".command")):
                path.chmod(0o755)
        self.archive = self.directory / "Home-macOS.zip"
        self.base_archive = self.directory / "base-export.zip"
        self.plist = {
            "CFBundleIdentifier": PACKAGE.BUNDLE_ID,
            "CFBundleExecutable": "Home",
            "CFBundleShortVersionString": "0.5.7",
            "CFBundleVersion": "0.5.7",
            "CFBundleIconFile": "icon.icns",
        }

    def make_archive(self, path=None, *, extras=True, plist=None, stale_updater=False, extra_path=None, executable=True) -> None:
        fat = struct.pack(">II", 0xCAFEBABE, 2)
        fat += struct.pack(">IIIII", 0x01000007, 3, 48, 1, 0)
        fat += struct.pack(">IIIII", 0x0100000C, 0, 49, 1, 0)
        entries = {
            "Home.app/Contents/Info.plist": (plistlib.dumps(plist or self.plist), 0o644),
            "Home.app/Contents/MacOS/Home": (fat + b"xx", 0o755 if executable else 0o644),
            "Home.app/Contents/Resources/icon.icns": (b"icnsfixture", 0o644),
            "Home.app/Contents/Resources/Home.pck": (b"GDPCfixture", 0o644),
        }
        if extras:
            for filename, canonical in PACKAGE.EXTRAS.items():
                entries[filename] = ((self.repository / canonical).read_bytes(), 0o755 if filename.endswith((".sh", ".command")) else 0o644)
        if stale_updater:
            entries["check-updates.sh"] = (b"#!/bin/bash\n# stale wrapper\n", 0o755)
        if extra_path:
            entries[extra_path] = (b"unexpected", 0o644)
        with ZipFile(path or self.archive, "w", ZIP_DEFLATED) as archive:
            for name, (contents, mode) in entries.items():
                info = ZipInfo(name)
                info.create_system = 3
                info.external_attr = (stat.S_IFREG | mode) << 16
                info.compress_type = ZIP_DEFLATED
                archive.writestr(info, contents)

    def test_valid_package_preserves_identity_and_canonical_files(self) -> None:
        self.make_archive()
        extracted_pack = self.directory / "runtime/Home.pck"
        result = PACKAGE.verify_package(self.archive, self.repository, extracted_pack)
        self.assertEqual(result["version"], "0.5.7")
        self.assertEqual(result["bundle_identifier"], "work.lucascruz.home")
        self.assertEqual(extracted_pack.read_bytes(), b"GDPCfixture")

    def test_rejects_wrong_identity_or_release_version(self) -> None:
        for key in ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion"):
            with self.subTest(key=key):
                self.make_archive(plist={**self.plist, key: "wrong"})
                with self.assertRaisesRegex(ValueError, key):
                    PACKAGE.verify_package(self.archive, self.repository)

    def test_rejects_stale_updater_and_lost_executable_permission(self) -> None:
        for options in ({"stale_updater": True}, {"executable": False}):
            with self.subTest(options=options):
                self.make_archive(**options)
                with self.assertRaises(ValueError):
                    PACKAGE.verify_package(self.archive, self.repository)

    def test_rejects_source_bundle_or_escaping_paths_in_binary_zip(self) -> None:
        for extra_path in ("Home-source.bundle", "../outside", "Home.app/../../outside"):
            with self.subTest(path=extra_path):
                self.make_archive(extra_path=extra_path)
                with self.assertRaises(ValueError):
                    PACKAGE.verify_package(self.archive, self.repository)

    def prepare_exporter(self) -> dict[str, str]:
        tools = self.repository / "tools"
        for filename in ("export-home-macos.sh", "verify-macos-package.py"):
            shutil.copy2(PROJECT / "tools" / filename, tools / filename)
        (tools / "validate-godot.sh").write_text('#!/bin/bash\nset -eu\nprintf "validated\\n" >> "$VALIDATION_MARKER"\n')
        fake_godot = self.directory / "fake-godot"
        fake_godot.write_text('''#!/usr/bin/env python3
import os, shutil, sys
args = sys.argv[1:]
scenario = os.environ.get("EXPORT_SCENARIO", "success")
if "--export-release" in args:
    if scenario == "export-script-error":
        print("SCRIPT ERROR: Failed to compile exported script")
    elif scenario == "export-error":
        print("ERROR: Cannot export project")
    else:
        shutil.copyfile(os.environ["FIXTURE_ARCHIVE"], args[-1])
elif "--main-pack" in args:
    if scenario == "runtime-error":
        print("ERROR: Missing exported resource")
    elif scenario != "incomplete-runtime":
        print("Home exported runtime verified.")
else:
    sys.exit(9)
''')
        fake_godot.chmod(0o755)
        self.make_archive(self.base_archive, extras=False)
        return {
            **os.environ,
            "GODOT_BIN": str(fake_godot),
            "FIXTURE_ARCHIVE": str(self.base_archive),
            "VALIDATION_MARKER": str(self.directory / "validation-ran"),
        }

    @unittest.skipIf(os.uname().sysname == "Darwin", "Fixtures are not natively signed applications")
    def test_zero_exit_export_or_runtime_error_preserves_previous_release(self) -> None:
        environment = self.prepare_exporter()
        output = self.directory / "published/Home-macOS.zip"
        output.parent.mkdir()
        for scenario in ("export-script-error", "export-error", "runtime-error", "incomplete-runtime"):
            with self.subTest(scenario=scenario):
                output.write_bytes(b"previous verified release")
                output.with_suffix(".zip.sha256").write_bytes(b"previous checksum")
                result = subprocess.run(
                    ["bash", str(self.repository / "tools/export-home-macos.sh"), str(output), "--validated"],
                    env={**environment, "EXPORT_SCENARIO": scenario}, capture_output=True, text=True, timeout=20,
                )
                self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertEqual(output.read_bytes(), b"previous verified release")
                self.assertEqual(output.with_suffix(".zip.sha256").read_bytes(), b"previous checksum")

    @unittest.skipIf(os.uname().sysname == "Darwin", "Fixtures are not natively signed applications")
    def test_default_export_validates_once_and_emits_one_package_with_checksum(self) -> None:
        environment = self.prepare_exporter()
        output = self.directory / "published/Home-macOS.zip"
        result = subprocess.run(
            ["bash", str(self.repository / "tools/export-home-macos.sh"), str(output)],
            env=environment, capture_output=True, text=True, timeout=20,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(Path(environment["VALIDATION_MARKER"]).read_text(), "validated\n")
        PACKAGE.verify_package(output, self.repository)
        checksum = output.with_suffix(".zip.sha256").read_text().split()
        self.assertEqual(checksum, [hashlib.sha256(output.read_bytes()).hexdigest(), "Home-macOS.zip"])
        self.assertEqual(sorted(path.name for path in output.parent.iterdir()), ["Home-macOS.zip", "Home-macOS.zip.sha256"])

    @unittest.skipIf(os.uname().sysname == "Darwin", "Native verification uses the real signed app in the macOS release job")
    def test_native_verification_argument_order_and_failure_preserve_release(self) -> None:
        # Exercise the exporter's Darwin branch with fixture-only shell tools.
        # This checks command routing and failure preservation; the macOS CI
        # still runs real codesign/lipo against the exported universal app.
        # Apple's -verify_arch treats every following token as an architecture,
        # so placing the executable last caused release run 48991619894 to fail.
        environment = self.prepare_exporter()
        output = self.directory / "published/Home-macOS.zip"
        output.parent.mkdir()
        arguments = self.directory / "native-lipo-arguments"
        harness = r'''
function uname() { printf '%s\n' Darwin; }
function /usr/bin/codesign() {
  [[ "$#" -eq 4 && "$1" == --verify && "$2" == --deep && "$3" == --strict && -d "$4" ]] || return 91
  [[ "$NATIVE_SCENARIO" != signature-error ]]
}
function /usr/bin/lipo() {
  [[ "$#" -eq 4 && -f "$1" && "$2" == -verify_arch && "$3" == arm64 && "$4" == x86_64 ]] || return 92
  printf '%s\n' "$@" > "$NATIVE_ARGUMENTS"
  [[ "$NATIVE_SCENARIO" != architecture-error ]]
}
source "$1" "$2" --validated
'''
        for scenario in ("success", "signature-error", "architecture-error"):
            with self.subTest(scenario=scenario):
                output.write_bytes(b"previous verified release")
                output.with_suffix(".zip.sha256").write_bytes(b"previous checksum")
                arguments.unlink(missing_ok=True)
                result = subprocess.run(
                    ["bash", "-c", harness, "native-export-fixture", str(self.repository / "tools/export-home-macos.sh"), str(output)],
                    env={**environment, "NATIVE_SCENARIO": scenario, "NATIVE_ARGUMENTS": str(arguments)},
                    capture_output=True, text=True, timeout=20,
                )
                if scenario == "success":
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                    PACKAGE.verify_package(output, self.repository)
                    self.assertEqual(arguments.read_text().splitlines()[1:], ["-verify_arch", "arm64", "x86_64"])
                else:
                    self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                    self.assertEqual(output.read_bytes(), b"previous verified release")
                    self.assertEqual(output.with_suffix(".zip.sha256").read_bytes(), b"previous checksum")
                    self.assertEqual(arguments.exists(), scenario == "architecture-error")


if __name__ == "__main__":
    unittest.main()
