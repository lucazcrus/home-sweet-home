# Blender to Godot asset pipeline

The migration foundation is tested with **Godot 4.7.2 stable** and **Blender 4.3.2**.
Godot 4.7.2 is the pinned, tested version, not a claim about the newest release.
The first shipping target is macOS. iPad and iPhone distribution is deferred.

## Asset contract

- Work in meters with one Blender unit equal to one meter. Apply object scale and
  rotation before export; keep intentional placement and hinge pivots.
- Export glTF 2.0 binary (`.glb`) with Y-up enabled. Blender's glTF exporter handles
  the axis conversion. Godot uses Y-up; its camera looks toward -Z.
- Give objects, materials and animation actions stable names. Keep movable or
  animated pieces separate from static geometry.
- Use Principled BSDF-compatible PBR materials. Bake procedural texture networks
  into image maps when needed; arbitrary Blender nodes are not equivalent Godot
  shaders. Texture resolution is chosen from measured use, not a fixed 8K target.
- Triangulate before export for predictable topology, and export normals/tangents
  when materials need normal mapping. Use backface culling for closed geometry.
- Keep production lighting in Godot so the result is evaluated in the runtime.
- Commit the source asset or its reproducible generator and the exported GLB.
  Store editable `.blend` files outside the application import tree, or in a directory containing `.gdignore`. Running the app
  must not require Blender or any development tools on the second Mac.
- Add interaction scripts, collision shapes and material overrides in a wrapper
  `.tscn`, not inside the generated import cache. Reimporting the GLB must retain
  the behavior and stable identity of the object.

## Reproducible smoke fixture

This small asset verifies the pipeline independently of the old web geometry and
of the living-room artwork. It is not the redesigned room or a visual
quality benchmark.

From the repository root:

```bash
blender --background --factory-startup --python tools/blender/create_pipeline_fixture.py
godot --headless --path . --editor --quit
```

On macOS, use the installed applications' binaries if they are not in `PATH`:

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python tools/blender/create_pipeline_fixture.py
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --editor --quit
```

The generator writes `assets/pipeline/hinged_panel.glb`. Its panel is exactly
**1 × 1 × 0.04 meters** before the small edge bevel, with a hinge at its left edge.
The `Panel_Clay` and `Handle_Metal` materials use PBR properties. The named `Open`
animation turns the hinge 90 degrees in one second, sampled at 30 Hz.

`scenes/labs/pipeline_fixture.tscn` wraps the imported scene. Its controller exposes:

```gdscript
fixture.get_animation_names()
fixture.set_open(true)          # Smoothly open.
fixture.set_open(false)         # Reverse smoothly, including mid-animation.
fixture.set_open(true, true)    # Immediate endpoint, useful for assertions.
fixture.get_open_amount()      # 0.0 closed to 1.0 open.
```

The wrapper scrubs the imported animation with a reversible Tween; it does not
reimplement the model's rotation. Headless assertions can inspect animation names,
panel bounds, material slots, hinge transforms and both endpoints. An animated
smoke check should also await frames, interrupt opening with closing, and verify
the final amount returns to zero. No active room layout is changed by this asset.

During foundation validation, two exports with Blender 4.3.2 produced the same
33,880-byte GLB (SHA-256
`6c6b23f19d94f857b1e07a7cd5cea05c2b1560317368f07778f34541c5934dcf`).
An isolated Godot 4.7.2 headless run verified wrapper loading, the `Open` clip,
the named panel, dimensions and Y-up conversion, the 90-degree endpoint, pose
restoration, timed movement and reversal during movement. These checks validate
this fixture's geometry, material definitions and animation path, not a production
fabric material or Blender cloth simulation.

## Active living-room assets

The six production GLBs in `assets/living/` reuse the reviewed furniture from
`assets/imported/living/furniture.glb`. That source uses required meshopt
compression, which the Godot importer does not accept. Prepare the ordinary
GLBs with Python 3, NumPy, Pillow and `meshoptimizer==0.2.30a0`:

```bash
python3 tools/blender/build_living_room.py
godot --headless --path . --editor --quit
godot --headless --path . --script res://tests/test_living_quality.gd
```

The preparation script runs in Python, not Blender. It preserves the authored
geometry and PBR finishes, with the documented fabric treatment and clearance
corrections. The seven instances total **245,840 triangles and 35 material
surfaces**. Current bounds are 120,000 triangles per template and 260,000 for
the set; native Mac performance still requires device validation.

The GLB imports embed their textures and use
`scripts/living/living_import.gd` to create mipmaps once in the editor. Do not
replace this with a runtime texture-generation step. The provenance, tint
contract and detailed resource budget are in `docs/living-room/QUALITY.md`.

## macOS export

Install **4.7.2 export templates** with Editor → Manage Export Templates. The
checked-in `macOS` preset exports a Universal 2 app (Intel and Apple Silicon) as
`builds/Home-macOS.zip`, using built-in ad-hoc signing and no notarization.

```bash
mkdir -p builds
godot --headless --path . --export-release macOS builds/Home-macOS.zip
```

The output ZIP contains the standalone `.app`; the other Mac does not need Godot.
The ZIP can be produced on Linux, but creating a DMG requires macOS. Ad-hoc signing
does not provide Apple notarization, so a downloaded build can require the normal
first-open approval in macOS. No developer credentials are stored in the preset.
Packaged assets use `res://`; saves belong in `user://`, not alongside the app.

## What validation proves

Linux headless checks validate import, GDScript, model transforms, animation data
and non-visual behavior. They do **not** measure Mac frame rate, Metal rendering,
thermal behavior or mouse/trackpad feel. Inspect and run the export on both real
Macs before claiming platform performance. Keep the hardware, OS, renderer and
resolution next to any recorded performance sample.

## Primary references

- [Godot 4.7.2 release and matching downloads](https://godotengine.org/download/archive/4.7.2-stable/)
- [Available 3D formats and Blender import](https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html)
- [Model export conventions](https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/importing_3d_scenes/model_export_considerations.html)
- [Import settings, animations and inherited scenes](https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/importing_3d_scenes/import_configuration.html)
- [macOS export and signing](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_macos.html)
- [Command line workflow](https://docs.godotengine.org/en/4.7/tutorials/editor/command_line_tutorial.html)
