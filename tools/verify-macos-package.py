#!/usr/bin/env python3
"""Verify the distributed Home ZIP and prepare a check of its exported PCK."""

from __future__ import annotations

import argparse
import hashlib
import json
import plistlib
import re
import shutil
import stat
import struct
import sys
from pathlib import Path, PurePosixPath
from zipfile import BadZipFile, ZipFile


BUNDLE_ID = "work.lucascruz.home"
EXTRAS = {
    "Install-Home.command": "tools/macos/Install-Home.command",
    "check-updates.sh": "assets/platform/check-updates.sh",
    "LEIA-ME-macOS.txt": "docs/LEIA-ME-macOS.txt",
    "THIRD_PARTY_NOTICES.txt": "docs/THIRD_PARTY_NOTICES.txt",
}


def project_version(repository: Path) -> str:
    match = re.search(r'^config/version="(\d+\.\d+\.\d+)"$', (repository / "project.godot").read_text(), re.M)
    if not match:
        raise ValueError("project.godot must define a major.minor.patch version")
    return match.group(1)


def verify_package(archive_path: Path, repository: Path, pck_output: Path | None = None) -> dict[str, str]:
    expected_version = project_version(repository)
    with ZipFile(archive_path) as archive:
        entries = archive.infolist()
        names = [entry.filename for entry in entries]
        if len(names) != len(set(names)):
            raise ValueError("The release ZIP contains duplicate paths")
        for entry in entries:
            path = PurePosixPath(entry.filename)
            if path.is_absolute() or ".." in path.parts or "\\" in entry.filename:
                raise ValueError(f"Unsafe archive path: {entry.filename}")
            if not path.parts or path.parts[0] not in {"Home.app", *EXTRAS}:
                raise ValueError(f"Unexpected release file: {entry.filename}")
            if stat.S_ISLNK(entry.external_attr >> 16):
                raise ValueError(f"Unexpected symbolic link: {entry.filename}")
        bad_file = archive.testzip()
        if bad_file:
            raise ValueError(f"ZIP integrity failed: {bad_file}")
        plist = plistlib.loads(archive.read("Home.app/Contents/Info.plist"))
        for key, expected in {
            "CFBundleIdentifier": BUNDLE_ID,
            "CFBundleExecutable": "Home",
            "CFBundleShortVersionString": expected_version,
            "CFBundleVersion": expected_version,
        }.items():
            if plist.get(key) != expected:
                raise ValueError(f"{key}: expected {expected!r}, found {plist.get(key)!r}")
        executable = archive.getinfo("Home.app/Contents/MacOS/Home")
        if not (executable.external_attr >> 16) & 0o111:
            raise ValueError("Home's executable lost its executable permission")
        with archive.open(executable) as stream:
            header = stream.read(8)
            magic, count = struct.unpack(">II", header)
            if magic not in (0xCAFEBABE, 0xCAFEBABF) or not 1 <= count <= 8:
                raise ValueError("Home must be a universal macOS executable")
            stride = 20 if magic == 0xCAFEBABE else 32
            architectures = {struct.unpack(">I", stream.read(stride)[:4])[0] for _ in range(count)}
            if not {0x01000007, 0x0100000C}.issubset(architectures):
                raise ValueError("The executable must contain Intel and Apple Silicon architectures")
        icon_name = plist.get("CFBundleIconFile", "")
        if not icon_name or PurePosixPath(icon_name).name != icon_name:
            raise ValueError("Home must declare an icon inside its signed bundle")
        if not icon_name.endswith(".icns"):
            icon_name += ".icns"
        if not archive.read(f"Home.app/Contents/Resources/{icon_name}").startswith(b"icns"):
            raise ValueError("The bundled Mac icon is missing or invalid")
        pck_name = "Home.app/Contents/Resources/Home.pck"
        with archive.open(pck_name) as stream:
            if stream.read(4) != b"GDPC":
                raise ValueError("The exported Godot pack is missing or invalid")
        for filename, canonical_path in EXTRAS.items():
            if archive.read(filename) != (repository / canonical_path).read_bytes():
                raise ValueError(f"{filename} does not match its canonical project file")
            if filename.endswith((".command", ".sh")) and not (archive.getinfo(filename).external_attr >> 16) & 0o111:
                raise ValueError(f"{filename} must remain executable after extraction")
        if pck_output:
            pck_output.parent.mkdir(parents=True, exist_ok=True)
            with archive.open(pck_name) as source, pck_output.open("wb") as destination:
                shutil.copyfileobj(source, destination)
    return {"version": expected_version, "bundle_identifier": BUNDLE_ID, "architectures": "arm64,x86_64"}


def runtime_check_source(repository: Path) -> str:
    """The external script runs against the exported pack in an empty directory."""
    version = json.dumps(project_version(repository))
    updater_hash = json.dumps(hashlib.sha256((repository / EXTRAS["check-updates.sh"]).read_bytes()).hexdigest())
    return f'''extends SceneTree

func _initialize() -> void:
    _run.call_deferred()

func _run() -> void:
    if str(ProjectSettings.get_setting("application/config/version", "")) != {version}:
        push_error("The exported runtime has an unexpected version.")
        quit(1)
        return
    if FileAccess.get_sha256("res://assets/platform/check-updates.sh") != {updater_hash}:
        push_error("The exported runtime is missing the current updater script.")
        quit(1)
        return
    for path in ["res://scripts/ui/home_hud.gd", "res://scripts/camera/orbit_camera.gd", "res://scripts/platform/app_updates.gd", "res://scripts/platform/graphics_preferences.gd", "res://scripts/platform/performance_recorder.gd", "res://assets/living/living-sofa.glb", "res://assets/materials/linen_normal.png", "res://assets/kitchen/kitchen-fittings.glb", "res://assets/bedrooms/suite-bed.glb", "res://assets/bedrooms/guest-bed.glb", "res://assets/office/office-door.glb", "res://assets/garden/winter-tree.glb", "res://assets/garage/volvo.glb", "res://assets/bathrooms/primary-vanity.glb", "res://assets/bathrooms/primary-shower.glb", "res://assets/bathrooms/office-powder-fittings.glb", "res://assets/bathrooms/guest-powder-fittings.glb", "res://assets/bathrooms/closet-fittings.glb", "res://scripts/world/planar_mirror.gdshader", "res://assets/bathrooms/patio-context.glb"]:
        if not ResourceLoader.exists(path):
            push_error("Missing exported resource: " + path)
            quit(1)
            return
    for path in ["res://scripts/world/home_weather.gd", "res://scripts/world/rainfall.gdshader", "res://scripts/world/home_vegetation.gd", "res://scripts/world/vegetation_wind.gdshader", "res://scripts/interaction/home_fixtures.gd", "res://scripts/interaction/basin_water.gdshader", "res://assets/bathrooms/primary-shower-door.glb", "res://assets/bathrooms/primary-vanity-drawer.glb"]:
        if not ResourceLoader.exists(path):
            push_error("Missing exported environment resource: " + path)
            quit(1)
            return
    var scene_path := str(ProjectSettings.get_setting("application/run/main_scene", ""))
    if change_scene_to_file(scene_path) != OK:
        push_error("The exported Home scene could not start.")
        quit(1)
        return
    for _frame in 120:
        await process_frame
    if current_scene == null:
        push_error("The exported Home scene did not remain open.")
        quit(1)
        return
    if not current_scene.get("_world_ready"):
        push_error("The exported Home scene did not finish building every room.")
        quit(1)
        return
    if current_scene.get("_graphics") == null or current_scene.get("_performance_recorder") == null:
        push_error("The exported runtime is missing graphics or local recording services.")
        quit(1)
        return
    if current_scene._graphics.get_profile() != "detailed" or current_scene._performance_recorder.is_processing():
        push_error("The exported runtime has unexpected default rendering/recording state.")
        quit(1)
        return
    if current_scene.get("_weather") == null or current_scene.get("_vegetation") == null or current_scene.get("_fixtures") == null:
        push_error("The exported runtime is missing weather, vegetation or interactive fittings.")
        quit(1)
        return
    if current_scene._fixtures.get_states().size() != 9 or current_scene._weather.get_weather() != "clear":
        push_error("The exported environment has unexpected fixture or weather defaults.")
        quit(1)
        return
    var cabinetry := {{"kitchen-island-drawer-upper": true, "closet-drawer-upper": true}}
    if not current_scene._fixtures.apply_states(cabinetry, true):
        push_error("The exported cabinetry could not open using its authored clearances.")
        quit(1)
        return
    if not current_scene.world.get_node("kitchen-island-drawer-upper").position.is_equal_approx(Vector3(-0.34, 0, 0)) or not current_scene.world.get_node("closet-drawer-upper").position.is_equal_approx(Vector3(0, 0, 0.28)):
        push_error("The exported cabinetry did not reach its authored open poses.")
        quit(1)
        return
    current_scene.set_weather("rain", false, true)
    if current_scene._weather.get_dynamic_bounds().size() != 3:
        push_error("The exported rain regions did not bind to the house.")
        quit(1)
        return
    current_scene.queue_free()
    await process_frame
    await process_frame
    print("Home exported runtime verified.")
    quit(0)
'''


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--repository", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--pck-output", type=Path)
    parser.add_argument("--runtime-check-output", type=Path)
    args = parser.parse_args()
    try:
        report = verify_package(args.archive, args.repository, args.pck_output)
        if args.runtime_check_output:
            args.runtime_check_output.write_text(runtime_check_source(args.repository))
        print("Home package verified: " + json.dumps(report, sort_keys=True))
        return 0
    except (BadZipFile, KeyError, OSError, ValueError, struct.error) as error:
        print(f"Home package verification failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
