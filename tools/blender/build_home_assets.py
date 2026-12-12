#!/usr/bin/env python3
"""Regenerate the single Home project's authored runtime assets, offline.

Requires NumPy, Pillow and meshoptimizer==0.2.30a0. Immutable inputs remain in
assets/imported; every output replaces its canonical path. Godot import follows
once all preparation processes finish. No Blender or network is required here.
"""
from pathlib import Path
import subprocess
import sys


def main() -> None:
    scripts = Path(__file__).resolve().parent
    for filename in ["build_living_room.py", "build_media_device.py", "build_kitchen.py",
                     "build_private_rooms.py", "build_outdoor_rooms.py",
                     "build_primary_bath.py", "build_powder_rooms.py", "build_closet.py",
                     "build_bathroom_context.py"]:
        print(f"Preparing {filename}", flush=True)
        subprocess.run([sys.executable, str(scripts / filename)], cwd=scripts.parents[1], check=True)
    print("Home assets prepared. Run the Godot import and validation gate next.")


if __name__ == "__main__":
    main()
