#!/usr/bin/env python3
"""Capture the actual application on Linux with an isolated virtual display.

Requires Xvfb, xauth and the pinned Godot binary. No source/user layout is changed.
Use --software only for rendering inspection; it is not a Mac performance sample.
On a graphical Mac run capture-home.gd directly with the same preview arguments.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import secrets
import shutil
import socket
import subprocess
import tempfile
import time


ROOT = Path(__file__).resolve().parents[1]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scene")
    parser.add_argument("output", type=Path)
    parser.add_argument("--preset", default="day", choices=["day", "evening", "night"])
    parser.add_argument("--weather", default="clear", choices=["clear", "overcast", "rain"])
    parser.add_argument("--bath-interactions", action="store_true", help="Show the real shower closed, vanity drawer open and faucet running.")
    parser.add_argument("--fixture-state", action="append", default=[], metavar="ID=on|off", help="Set an authored fixture state through the production controller; repeat for multiple fixtures.")
    parser.add_argument("--room-settings", action="store_true")
    parser.add_argument("--renderer", default="forward_plus", choices=["forward_plus", "gl_compatibility"])
    parser.add_argument("--frames", default=10, type=int)
    parser.add_argument("--quality", default="detailed", choices=["detailed", "balanced", "quiet"])
    parser.add_argument("--performance-panel", action="store_true")
    parser.add_argument("--resolution", default="1440x900", choices=["1440x900", "1000x680"])
    parser.add_argument("--software", action="store_true")
    parser.add_argument("--clean", action="store_true")
    parser.add_argument("--diagnostic", choices=["untextured-filter"], help="Reproduce the known untextured anisotropic sampling defect for renderer comparison.")
    parser.add_argument("--timeout", type=int, default=150)
    args = parser.parse_args()
    output = args.output.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    local_tools = ROOT.parent / ".tools"
    xvfb = os.environ.get("XVFB_BIN") or shutil.which("Xvfb") or str(local_tools / "xvfb-root/usr/bin/Xvfb")
    godot = os.environ.get("GODOT_BIN") or shutil.which("godot")
    if not godot or not Path(xvfb).exists() or not shutil.which("xauth"):
        raise SystemExit("Install Godot, Xvfb and xauth, or set GODOT_BIN and XVFB_BIN.")
    # Select a free display, rather than kill or borrow another capture's server.
    display = next((number for number in range(93, 130)
                    if not Path(f"/tmp/.X{number}-lock").exists()
                    and not Path(f"/tmp/.X11-unix/X{number}").exists()), None)
    if display is None:
        raise SystemExit("No free preview display is available.")
    environment = dict(os.environ)
    if args.software:
        environment.update(LIBGL_ALWAYS_SOFTWARE="1", LP_NUM_THREADS="4")
        mesa = local_tools / "mesa-vulkan/usr"
        icd = mesa / "share/vulkan/icd.d/lvp_icd.json"
        if icd.exists():
            environment["VK_ICD_FILENAMES"] = str(icd)
            library = str(mesa / "lib/x86_64-linux-gnu")
            environment["LD_LIBRARY_PATH"] = library + (":" + environment["LD_LIBRARY_PATH"] if environment.get("LD_LIBRARY_PATH") else "")
    with tempfile.TemporaryDirectory(prefix="home-preview-") as temporary:
        authority = Path(temporary) / "Xauthority"
        authority.touch(mode=0o600)
        display_name = f"127.0.0.1:{display}"
        subprocess.run(["xauth", "-f", str(authority), "add", display_name, "MIT-MAGIC-COOKIE-1", secrets.token_hex(16)], check=True, capture_output=True)
        environment.update(DISPLAY=display_name, XAUTHORITY=str(authority))
        with output.with_suffix(".xvfb.log").open("w") as display_log, output.with_suffix(".log").open("w") as engine_log:
            server = subprocess.Popen([xvfb, f":{display}", "-screen", "0", args.resolution + "x24", "-listen", "tcp", "-auth", str(authority), "-noreset"], stdout=display_log, stderr=subprocess.STDOUT, env=environment)
            try:
                deadline = time.monotonic() + 8
                while True:
                    if server.poll() is not None:
                        raise RuntimeError("The isolated preview display failed to start; inspect its log.")
                    try:
                        with socket.create_connection(("127.0.0.1", 6000 + display), timeout=0.2):
                            break
                    except OSError:
                        if time.monotonic() > deadline:
                            raise RuntimeError("The preview display did not become ready.")
                        time.sleep(0.1)
                command = [godot, "--path", str(ROOT), "--rendering-method", args.renderer, "--audio-driver", "Dummy",
                           "--resolution", args.resolution, "--windowed", "--script", "res://tools/capture-home.gd", "--",
                           "--no-save", "--no-restore", f"--preview-scene={args.scene}",
                           f"--preview-preset={args.preset}", f"--preview-output={output}", f"--preview-frames={args.frames}",
                           f"--preview-quality={args.quality}", f"--preview-weather={args.weather}"]
                if args.bath_interactions:
                    command.append("--preview-bath-interactions")
                for state in args.fixture_state:
                    identity, separator, active = state.partition("=")
                    if not separator or not identity or active not in ("on", "off"):
                        raise ValueError("--fixture-state requires an existing fixture ID followed by =on or =off")
                    command.append(f"--preview-fixture={identity}={active}")
                if args.room_settings:
                    command.append("--preview-room-settings")
                if args.performance_panel:
                    command.append("--preview-performance")
                if args.clean:
                    command.append("--preview-clean")
                if args.diagnostic:
                    command.append(f"--preview-diagnostic={args.diagnostic}")
                result = subprocess.run(command, stdout=engine_log, stderr=subprocess.STDOUT, env=environment, timeout=args.timeout)
            finally:
                server.terminate()
                try:
                    server.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    server.kill()
                    server.wait()
    log = output.with_suffix(".log").read_text()
    for line in log.splitlines():
        if line.startswith(("{", "ERROR:", "SCRIPT ERROR:")):
            print(line)
    failed = result.returncode != 0 or not output.is_file() or any(line.startswith(("ERROR:", "SCRIPT ERROR:")) for line in log.splitlines())
    print(json.dumps({"capture_ok": not failed, "software": args.software, "engine_log": str(output.with_suffix('.log'))}))
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
