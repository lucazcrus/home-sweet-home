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
  node or `.tscn`, not inside the generated import cache. Reimporting the GLB must retain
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

Eleven production furniture GLBs in `assets/living/` reuse the reviewed export
`assets/imported/living/furniture.glb`. Eight movable templates serve fourteen
stable furniture IDs; the other three supply the fixed TV rack, dining buffet
and woven pendant. That source uses required meshopt compression, which the
Godot importer does not accept. Prepare ordinary GLBs with Python 3, NumPy,
Pillow and `meshoptimizer==0.2.30a0`:

```bash
python3 tools/blender/build_living_room.py
godot --headless --path . --editor --quit
godot --headless --path . --script res://tests/test_living_quality.gd
godot --headless --path . --script res://tests/test_living_fixed_assets.gd
godot --headless --path . --script res://tests/test_living_context.gd -- --no-save --no-restore
```

The preparation script runs in Python, without Blender or network access. It
preserves authored geometry and PBR finishes, with the documented fabric treatment
and clearance corrections. It calls `tools/blender/build_living_fixed.py` as part
of the same generation command; there is one project and one active pipeline.

| Runtime set | Triangles | Material surfaces | Ceiling |
|---|---:|---:|---|
| Seven living furniture instances | 245,840 | 35 | 260,000 triangles / 40 surfaces |
| Dining table and six chairs | 74,916 | 40 | 80,000 triangles / 40 surfaces |
| Fixed rack, buffet and pendant | 106,972 | 14 | 110,000 triangles / 14 surfaces |

A single reviewed living-room template remains below 120,000 triangles. These are geometry
budgets before imported LODs; native Mac performance requires device validation.
Original context, curtains, architecture and device visuals are outside these
furniture budgets.

The GLB imports embed their textures and use
`scripts/living/living_import.gd` to create mipmaps once in the editor. Do not
replace this with a runtime texture-generation step. The fixed cabinet finishes
retain five unique images each; the pendant's detailed reeds use four PBR color
materials without texture maps. Runtime material overrides remain independent.
The provenance, tint contract and full resource budget are in
[`docs/living-room/QUALITY.md`](living-room/QUALITY.md).

### Fixed replacements and original context

`data/living_fixed_assets.json` records fixed asset paths, positions, rotations,
local bounds, triangle/surface counts, hashes and collision metadata. Its three
`assets` entries are `tv-rack`, `dining-buffet` and `dining-pendant`; they do not
become movable furniture or change existing saved poses. Cabinet collision uses
eleven box parts per cabinet, preserving floor gaps without collision on every
strand of cane. The pendant has no blocking collider and exposes the separate
`living-pendant` interaction identity.

The same manifest records six exact `replaced_architecture` signatures. The
world builder suppresses those original rack boxes at runtime, preserving the
TV backing panel and light strip. Do not remove unrelated model objects or add
reviewed fixed meshes on top of their predecessors.

`assets/imported/living/fixed-living-source.glb` preserves the original static
migration batch as an immutable authoring input. It sits outside the application
import tree, alongside the reviewed source. The generator always starts from
that input, never a previously filtered runtime file or a historical Git revision.
It selects complete triangles in disjoint bounded regions, rejects boundary
crossings, checks expected counts and copies each retained attribute exactly.

The original 31,900 triangles are accounted for as follows:

- `assets/legacy/fixed-living.glb`: 2,460 triangles in five surfaces, retaining
  freestanding decor, console accessories, the buffet vase and TV backlight.
- `assets/living/living-wall-details.glb`: 15,992 triangles in three surfaces,
  retaining the original frames, upper shelves, books and plants.
- Removed old buffet and pendant: 12,844 triangles. Their reviewed replacements
  are loaded from the fixed manifest.
- Removed baked TV and placeholder soundbar: 600 triangles, exactly 300 for
  each component in `Surface_0`. Their interactive actors supply the visuals;
  the original `Surface_5` backlight remains intact.
- Removed untextured print faces: four triangles. The existing SVG supplies the
  two original prints inside their preserved frames.

The manifest's separate `wall_details` entry uses `category: wall_detail` and the
legacy material profile. The world builder restores its original linear vertex
colors and hides it with hidden walls or another isolated room. The SVG prints
follow their frames; freestanding decor remains visible. Two rigid mesh collision
surfaces remain, while `VisualOnly_Foliage_3` stays visual only. Wall cutaways keep
physical obstacles intact.

The prepared fixed assets and static subtraction add 93,452 triangles after
removing the old fixed geometry, 600 baked media triangles and duplicate print
faces. The new interactive media actors have a separate runtime budget. Moving
wall details between batches adds no triangles.
Both static partitions were regenerated and compared byte for byte. The fixed
suite passed 110 Godot checks of actual imports, geometry budgets, maps/mipmaps,
anchors, collision, wall visibility, removal of baked media duplicates and
preserved TV backlight; the context suite passed 33 checks,
including original leaf colors in both partitions. These results establish
resource and behavior correctness, not Apple GPU frame rate.

## Other reviewed rooms — 0.8

The kitchen, primary bedroom, guest bedroom, office, winter garden and garage
now use their recovered reviewed sources in the same root project. Three
manifests extend the existing living-room contract:

| Manifest | Runtime assets | Preparation |
| --- | --- | --- |
| `data/kitchen_assets.json` | `assets/kitchen/` | `tools/blender/build_kitchen.py` |
| `data/private_room_assets.json` | `assets/bedrooms/`, `assets/office/` | `tools/blender/build_private_rooms.py` |
| `data/outdoor_assets.json` | `assets/garden/`, `assets/garage/` | `tools/blender/build_outdoor_rooms.py` |

The generators share the existing offline Meshopt decoder, import settings and
texture-mipmap preparation. They preserve the reviewed geometry, normal maps,
directional UVs and material roles. The private-room pipeline also applies the
documented restrained treatment to bedding color maps and normalizes editable
tint maps in linear light. Original compressed inputs remain unchanged and
excluded from the application's import tree.

```bash
python3 tools/blender/build_kitchen.py
python3 tools/blender/build_private_rooms.py
python3 tools/blender/build_outdoor_rooms.py
godot --headless --path . --editor --quit
godot --headless --path . --script res://tests/test_kitchen_assets.gd -- --no-save --no-restore
godot --headless --path . --script res://tests/test_private_room_assets.gd -- --no-save --no-restore
godot --headless --path . --script res://tests/test_outdoor_assets.gd -- --no-save --no-restore
godot --headless --path . --script res://tests/test_room_presentation.gd -- --no-save --no-restore
```

### Replacement contract

`objects` maps existing movable furniture IDs to prepared GLBs, independent tint
slots and compound collision parts. `assets` describes fixed placements.
`replaced_architecture` uses exact source signatures; `replaced_static` maps an
old static path to its residual or uses an empty replacement to suppress a
complete old batch. These fields are processed before the house is built, so
the reviewed assembly does not sit on top of its predecessor.

`light_fixtures` supplies geometry-specific patches to existing fixture IDs.
The world resolves the final asset paths before the light factory inspects
actual vertices and binds a target. The reviewed kitchen's lower niche strip
and hood lenses therefore follow their real locations. Fixed diffusers use the
canonical `light` material, and movable shades use `lampshade`; runtime lighting
owns independent emission and power. These fixture patches are distinct from
saved `environment.light_overrides`, which remain per-ID booleans.

The office door is prepared separately while preserving its original hinge,
`Open` animation and 84.6° endpoint. Its collision follows the animated leaf.
The primary headboard residual and winter-garden frame partition copy retained
attributes exactly and reject source triangles crossing removal boundaries.
The two restored garden fixture bodies are counted separately from preserved
geometry. Replacement provenance and hashes are stored beside each manifest.

### Measured resource sets

| Set | Triangles | Material surfaces | Scope |
| --- | ---: | ---: | --- |
| Kitchen | 116,452 | 51 | Reviewed fixed assembly, three hollow moving island drawers and three shared stools |
| Primary bedroom | 235,528 | 47 | Furniture, headboard and retained room context |
| Guest bedroom | 61,472 | 12 | Bed and nightstand |
| Office | 207,720 | 68 | Furniture, fixed fittings and reviewed animated door |
| Winter garden | 377,165 | 38 | Reviewed planting, tree, stonework and gravel |
| Garage | 366,990 | 48 | Two complete reviewed cars |

These sets exclude shared architecture and ceilings. The garden's separate
580-triangle context contains its preserved frame and restored fixtures. The
largest private-room template is the 171,416-triangle primary bed. Limits are
per manifest; the earlier living-room limits do not imply a 120,000-triangle
limit for every asset in the house.

Three kitchen stools share five meshes. Paired bedroom lamps and nightstands
share their templates while keeping editable colors and power independent.
Car surfaces are batched only when their authored materials match. The cars
retain PBR color/roughness/metal/glass factors and contain no source image
textures; they should not be described as newly textured cars.

Compound boxes describe cabinetry, furniture and vehicles. The kitchen keeps
its real sink opening and island knee recess; the office keeps its L-shaped
desk opening; the garage keeps the central aisle. There is no collision per
leaf or pebble, and small gravel does not cast individual shadows. Native
frame rate and memory remain unmeasured.

### Retained architecture and presentation

`scripts/world/room_materials.gd` preserves reviewed PBR maps and adds metric
finishes to the original architectural boxes. Wood and porcelain floors keep
their source color, slab dimensions and physical collision. Architectural
glass transmits direct sun while remaining solid to the walker. Six bounded
daylight fills at existing openings have no additional shadow maps and remain
independent of the living curtain.

Bathrooms and the corridor retain their original modeled geometry. Two
verified legacy surfaces receive targeted detail: the office powder-room wood
vanity and the hallway's white ceiling profile. The guest powder-room batch
named `oak` also contains an ivory door and dark handle; it deliberately avoids
an indiscriminate wood-texture override. Ceramics, mirrors and fixture glow
keep their original material roles.

The two kitchen glass materials use ordinary Alpha to respect the source's
uniform-alpha `BLEND` intent, without changing opacity or roughness.

A separate sampling regression produced black fragments on untextured kitchen
finishes and car paint in the inspected software renderer. Changing only the
texture filter removed those fragments in actual engine captures. Both
`HomeRoomMaterials.apply_authored` and the reviewed living-material preparation
now use anisotropic mipmapped filtering only when an actual albedo map exists.
Scalar-only finishes use linear mipmapped filtering, avoiding anisotropic
sampling of the fallback white texture with constant UVs. This preserves source
color, opacity, roughness, metallic response, normal lighting and the real maps;
it does not replace surfaces with white or unshaded materials.

The room-presentation regression compares three actual kitchen materials and
both car paints against their imported PBR values. It also verifies that the
primary bed and living rug retain every authored albedo, normal, roughness,
metallic and AO map and their anisotropic filtering. The suite passes 191
checks. This room integration and the observed sampling correction are complete.
The final consolidated gate passed 1,991 distinct checks across 18 suites and
the 70-check slow-frame repeat, with no failures. The universal export and its
isolated packaged startup also passed; publication and native Mac review remain
pending. Local reflection probes remain disabled in the
production configuration. [Six actual production captures](rooms/README.md)
document the integrated rooms in Forward+ with software Vulkan at 1440 × 900;
they do not establish native Metal appearance or performance.

Detailed source accounting and individual engine results are in
[kitchen/QUALITY.md](kitchen/QUALITY.md),
[private-rooms/QUALITY.md](private-rooms/QUALITY.md), and
[outdoors/QUALITY.md](outdoors/QUALITY.md). The room-presentation suite also
checks actual visibility context, six daylight sources and supported walking
entry in all thirteen rooms. It does not claim every route has been walked.

## macOS export

Install **4.7.2 export templates** with Editor → Manage Export Templates. The
checked-in `macOS` preset exports a Universal 2 app (Intel and Apple Silicon) as
`builds/Home-macOS.zip`, using built-in ad-hoc signing and no notarization.

```bash
bash tools/export-home-macos.sh builds/Home-macOS.zip
```

The canonical exporter runs the relevant gate and packages the standalone
`.app`, installer, updater and instructions; the other Mac does not need Godot.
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
