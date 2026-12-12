#!/usr/bin/env python3
"""Exercise the real updater transaction on Linux with native-tool test doubles.

The doubles are disabled by the runtime on macOS. This suite verifies control
flow, files, XML, locking and rollback; it does not claim Gatekeeper/launchd or
Dock behavior has been validated on a physical Mac.
"""
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "assets/platform/check-updates.sh"
BUNDLE = "work.lucascruz.home"
LABEL = BUNDLE + ".updater"

MOCK = r'''#!/usr/bin/env python3
import json, os, plistlib, shutil, sys
from pathlib import Path
name=Path(sys.argv[0]).name
args=sys.argv[1:]
state=Path(os.environ["HOME_TEST_STATE"])
state.mkdir(exist_ok=True)
if name == "PlistBuddy":
    data=plistlib.loads(Path(args[-1]).read_bytes())
    print(data[args[1].removeprefix("Print ")]); sys.exit(0)
if name == "plutil":
    path=Path(args[-1])
    if args[0]=="-create":
        path.write_bytes(plistlib.dumps({})); sys.exit(0)
    if args[0]=="-extract":
        raw=path.read_bytes()
        data=json.loads(raw) if raw.lstrip().startswith(b"{") else plistlib.loads(raw)
        for part in args[1].split("."):
            data=data[int(part)] if isinstance(data,list) else data[part]
        print(data); sys.exit(0)
    data=plistlib.loads(path.read_bytes())
    if args[0]=="-lint": sys.exit(0)
    if args[0]=="-insert":
        key,kind,value=args[1:4]
        value={"-string":lambda x:x,"-json":json.loads,"-bool":lambda x:x.lower() in ("yes","true","1"),"-integer":int}[kind](value)
        target=data
        parts=key.split(".")
        for part in parts[:-1]: target=target[int(part)] if isinstance(target,list) else target[part]
        if isinstance(target,list): target.insert(int(parts[-1]),value)
        else: target[parts[-1]]=value
        path.write_bytes(plistlib.dumps(data)); sys.exit(0)
    sys.exit(2)
if name=="codesign":
    data=plistlib.loads((Path(args[-1])/"Contents/Info.plist").read_bytes())
    sys.exit(0 if data.get("MockSignatureValid",True) else 1)
if name=="ditto":
    shutil.copytree(args[0],args[1]); sys.exit(0)
if name=="pgrep":
    (state/"process-pattern").write_text(args[-1])
    sys.exit(0 if os.environ.get("HOME_TEST_RUNNING")=="1" else 1)
if name=="launchctl":
    with (state/"launchctl-calls").open("a") as f: f.write(json.dumps(args)+"\n")
    loaded=state/"agent-loaded"
    if args[0]=="print": sys.exit(0 if loaded.exists() else 1)
    if args[0]=="bootout": loaded.unlink(missing_ok=True); sys.exit(0)
    if args[0]=="bootstrap":
        plistlib.loads(Path(args[-1]).read_bytes())
        loaded.write_text(args[-1]); sys.exit(0)
    sys.exit(2)
if name=="stat":
    print(int(Path(args[-1]).stat().st_mtime)); sys.exit(0)
if name=="mv":
    source,dest=map(Path,args[-2:])
    if os.environ.get("HOME_TEST_FAIL_SWAP")=="1" and source.name==".Home-update-staging.app" and dest.name=="Home.app": sys.exit(1)
    os.rename(source,dest); sys.exit(0)
if name=="curl":
    destination=Path(args[args.index("-o")+1])
    url=next(a for a in args if a.startswith("https://"))
    with (state/"network-calls").open("a") as f: f.write(url+"\n")
    if url.endswith("/releases/latest"): destination.write_text(json.dumps({"tag_name":os.environ["HOME_TEST_TAG"]}))
    elif url.endswith(".sha256"): shutil.copyfile(os.environ["HOME_TEST_SHA"],destination)
    else: shutil.copyfile(os.environ["HOME_TEST_ZIP"],destination)
    sys.exit(0)
sys.exit(2)
'''


@unittest.skipUnless(sys.platform.startswith("linux"), "Native tool mocks are intentionally disabled on macOS")
class UpdaterTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="home-updater-tests-")
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.user_dir = self.base / "Lucas & Fernanda [Mac]"
        self.user_dir.mkdir()
        self.app = self.user_dir / "Applications/Home.app"
        self.data = self.user_dir / "Library/Application Support/HomeSweetHome/updater"
        self.tools = self.base / "tools"
        self.tools.mkdir()
        self.state = self.base / "state"
        self.state.mkdir()
        for name in ("PlistBuddy", "plutil", "codesign", "ditto", "pgrep", "launchctl", "stat", "mv", "curl"):
            path = self.tools / name
            path.write_text(MOCK)
            path.chmod(0o700)
        for name in ("shasum", "unzip"):
            (self.tools / name).symlink_to(shutil.which(name))
        self.bundle(self.app, "0.4.8")
        self.zip = self.base / "release.zip"
        self.sha = self.base / "release.sha256"
        self.env = dict(os.environ, HOME_UPDATER_TEST_USER_DIR=str(self.user_dir), HOME_APP_PATH=str(self.app),
                        HOME_UPDATER_TEST_MODE="1", HOME_UPDATER_TEST_BIN=str(self.tools),
                        HOME_TEST_STATE=str(self.state), HOME_TEST_TAG="v0.4.9",
                        HOME_TEST_ZIP=str(self.zip), HOME_TEST_SHA=str(self.sha))
        self.release("0.4.9")

    def bundle(self, path, version, identifier=BUNDLE, signature=True):
        (path / "Contents/MacOS").mkdir(parents=True)
        (path / "Contents/MacOS/Home").write_text("fixture executable")
        (path / "Contents/Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": identifier, "CFBundleShortVersionString": version,
            "CFBundleExecutable": "Home", "MockSignatureValid": signature,
        }))

    def release(self, version, identifier=BUNDLE, signature=True, traversal=False):
        release_dir = self.base / "release"
        if release_dir.exists(): shutil.rmtree(release_dir)
        self.bundle(release_dir / "Home.app", version, identifier, signature)
        with zipfile.ZipFile(self.zip, "w") as archive:
            for path in release_dir.rglob("*"):
                if path.is_file(): archive.write(path, path.relative_to(release_dir))
            if traversal: archive.writestr("Home.app/../../escape", "do not extract")
        self.sha.write_text(hashlib.sha256(self.zip.read_bytes()).hexdigest() + "  Home-macOS.zip\n")
        self.env["HOME_TEST_TAG"] = "v" + version

    def run_updater(self, *args, expected=0, extra=None):
        env = dict(self.env, **(extra or {}))
        result = subprocess.run(["/bin/bash", str(SCRIPT), *map(str, args)], env=env,
                                text=True, capture_output=True, timeout=20)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        return result

    def version(self, app=None):
        return plistlib.loads(((app or self.app) / "Contents/Info.plist").read_bytes())["CFBundleShortVersionString"]

    def assert_clean(self):
        self.assertFalse((self.data / "update.lock").exists())
        self.assertFalse((self.data / "transaction").exists())
        self.assertFalse((self.app.parent / ".Home-update-staging.app").exists())
        self.assertFalse((self.app.parent / ".Home-update-previous.app").exists())

    def test_updates_same_application_and_preserves_user_layout(self):
        self.data.parent.mkdir(parents=True)
        layout = self.data.parent / "layout.json"
        layout.write_text('{"keep":"personal layout"}')
        self.run_updater()
        self.assertEqual(self.version(), "0.4.9")
        self.assertEqual(layout.read_text(), '{"keep":"personal layout"}')
        self.assertEqual(list(self.app.parent.glob("*.app")), [self.app])
        self.assert_clean()

    def test_leading_zero_versions_are_decimal(self):
        self.release("00.04.09")
        self.run_updater()
        self.assertEqual(self.version(), "00.04.09")
        self.assert_clean()

    def test_running_application_is_not_replaced_or_downloaded(self):
        self.run_updater(extra={"HOME_TEST_RUNNING": "1"})
        self.assertEqual(self.version(), "0.4.8")
        self.assertFalse((self.state / "network-calls").exists())
        pattern = (self.state / "process-pattern").read_text()
        self.assertIn(r"\[Mac\]", pattern)
        self.assertTrue(pattern.startswith("^"))
        self.assertTrue(pattern.endswith("([[:space:]]|$)"))

    def test_checksum_mismatch_keeps_previous_application(self):
        self.sha.write_text("0" * 64 + "  Home-macOS.zip\n")
        self.run_updater()
        self.assertEqual(self.version(), "0.4.8")
        self.assert_clean()

    def test_wrong_bundle_and_bad_signature_are_rejected(self):
        for identifier, signature in (("another.app", True), (BUNDLE, False)):
            with self.subTest(identifier=identifier, signature=signature):
                self.release("0.4.9", identifier, signature)
                self.run_updater()
                self.assertEqual(self.version(), "0.4.8")
                self.assert_clean()

    def test_archive_path_traversal_is_rejected(self):
        self.release("0.4.9", traversal=True)
        self.run_updater()
        self.assertEqual(self.version(), "0.4.8")
        self.assertFalse((self.base / "escape").exists())
        self.assert_clean()

    def test_failed_swap_restores_previous_application(self):
        self.run_updater(extra={"HOME_TEST_FAIL_SWAP": "1"})
        self.assertEqual(self.version(), "0.4.8")
        self.assert_clean()

    def test_interrupted_swap_recovers_backup_before_next_check(self):
        self.data.mkdir(parents=True)
        backup = self.app.parent / ".Home-update-previous.app"
        self.app.rename(backup)
        stage = self.app.parent / ".Home-update-staging.app"
        stage.mkdir()
        (self.data / "transaction").write_text("home-update-v1\n" + str(self.app) + "\n")
        self.release("0.4.8")
        self.run_updater()
        self.assertEqual(self.version(), "0.4.8")
        self.assert_clean()

    def test_live_lock_prevents_concurrent_update(self):
        lock = self.data / "update.lock"
        lock.mkdir(parents=True)
        (lock / "pid").write_text(str(os.getpid()) + "\n")
        self.run_updater()
        self.assertTrue(lock.exists())
        self.assertEqual(self.version(), "0.4.8")
        self.assertFalse((self.state / "network-calls").exists())

    def test_dead_lock_is_recovered(self):
        lock = self.data / "update.lock"
        lock.mkdir(parents=True)
        (lock / "pid").write_text("999999999\n")
        self.run_updater()
        self.assertEqual(self.version(), "0.4.9")
        self.assert_clean()

    def test_installs_one_agent_with_escaped_paths_and_refreshes_script(self):
        self.run_updater("--install-agent", self.app)
        agent = self.user_dir / "Library/LaunchAgents" / (LABEL + ".plist")
        payload = plistlib.loads(agent.read_bytes())
        self.assertEqual(payload["EnvironmentVariables"]["HOME_APP_PATH"], str(self.app))
        self.assertEqual(payload["ProgramArguments"], ["/bin/bash", str(self.data / "check-updates.sh")])
        self.assertEqual(payload["StartInterval"], 21600)
        self.assertTrue(payload["RunAtLoad"])
        self.assertEqual((self.data / "check-updates.sh").read_bytes(), SCRIPT.read_bytes())
        self.run_updater("--install-agent", self.app)
        calls = [json.loads(line) for line in (self.state / "launchctl-calls").read_text().splitlines()]
        self.assertEqual(sum(args[0] == "bootstrap" for args in calls), 1)
        self.assertEqual(list(agent.parent.glob("*.plist")), [agent])
        self.assert_clean()

    def test_downloads_path_is_not_registered(self):
        downloaded = self.user_dir / "Downloads/Home.app"
        self.bundle(downloaded, "0.4.9")
        self.run_updater("--install-agent", downloaded)
        self.assertFalse((self.user_dir / "Library/LaunchAgents" / (LABEL + ".plist")).exists())
        self.assertEqual(self.version(), "0.4.8")

    def test_native_plist_validation_does_not_install_an_agent(self):
        self.run_updater("--validate-agent-plist")
        self.assertFalse(self.data.exists())
        self.assertFalse((self.user_dir / "Library/LaunchAgents").exists())

    def test_installer_reuses_existing_path_and_does_not_downgrade(self):
        self.run_updater("--install-package", self.base / "release/Home.app")
        self.assertEqual(self.version(), "0.4.9")
        self.release("0.4.7")
        self.run_updater("--install-package", self.base / "release/Home.app")
        self.assertEqual(self.version(), "0.4.9")
        self.assertEqual(list(self.app.parent.glob("*.app")), [self.app])
        self.assert_clean()


if __name__ == "__main__":
    unittest.main(verbosity=2)
