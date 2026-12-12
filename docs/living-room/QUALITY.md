# Living-room quality reference and authored assets

## Direction

The December 11 reference clip shows a small desk scene with readable wood
grain, rounded product edges, distinct metal/glass/fabric responses and three
lighting moods. Home uses that as a quality target for an interactive room.
It does not establish the reference's renderer, device, frame rate or cost.

The living room is the first place to evaluate the complete result: camera
movement, close-up material detail, lighting, movable furniture and curtains.
The user's Mac evaluation remains authoritative for appearance and performance.

## Reuse of the original project

The original local work was preserved in commit
`7f52da2f8058088a1c78a056a194e92634ce25ea`. Its reviewed Blender export is
`assets/imported/living/furniture.glb`; the review source and images remain in
`assets/blender/reviews/sala/`. The original review includes more complete
upholstery, leather, wood grain, book/pottery details, wool loops and lamp
finishes than the initial Godot models.

Eleven furniture GLBs in `assets/living/` now come from that review. Eight
movable templates serve fourteen stable scene objects, because the two armchairs
and six dining chairs share templates. Three fixed templates supply the TV rack,
dining buffet and pendant. There is one active room and one Godot project; these
are in-place asset replacements.

The source GLB requires `EXT_meshopt_compression`, which the pinned Godot 4.7.2
importer rejects. `tools/blender/build_living_room.py` decodes that transport
compression offline, extracts the eleven templates and emits ordinary GLB files.
The same generation command partitions the original fixed batch so replacements
never overlap their old geometry. The app needs no decoder or network access to
load them. The source export is preserved unchanged, with its SHA-256 recorded in
`data/living_assets.json` and `data/living_fixed_assets.json`.

## Preserved and adapted

- Geometry, authored normals, directional UVs, baked normal/roughness maps
  and distinct material slots are retained.
- Linen, cushion wool and throw albedo keep their average dye color and fine
  weave, with subdued low-frequency color variation. The previous broad
  noise read as dirty patches in the actual Godot view. A periodic frequency
  filter avoids adding a seam to the repeating fabric. Wood, leather and the
  designed rug border do not receive this treatment.
- The broad color of tintable maps is moved into the material factor in linear
  light. This preserves the prepared appearance up to PNG quantization and
  allows recoloring without flattening the original pattern.
- Runtime material copies keep tint changes local to the selected object.
  Both leather parts and both wood grain directions respond together;
  thread, metal, books and pottery remain independent.
- A small, light-dependent rim response approximates fabric sheen in Godot.
  It does not create simulated hairs. The source rug already includes modeled
  wool loops around its edges. Fabric normal strength is reduced to 28% and
  rug normal strength to 45% of the authored value to avoid sparkling at room
  distance while retaining close-up weave.
- IDs, saved positions, rotations and compound collision metadata are retained.
  Sofa depth is fitted by 6.6% to the existing rear-console clearance, with a
  0.2% width correction. Coffee-table feet receive a 3.1 mm floor correction.
- The dining table and six chairs retain their exact source IDs, positions,
  rotations and nominal envelopes. Their template roots receive a 1 mm floor
  correction for source quantization. Compound colliders follow the revised
  splayed feet and curved backs while leaving real openings unobstructed.

## Geometry and material budget

| Asset | Triangles per template | Material surfaces | Runtime instances |
|---|---:|---:|---:|
| Sofa | 111,224 | 8 | 1 |
| Armchair | 40,756 | 6 | 2 |
| Coffee table and accessories | 10,688 | 7 | 1 |
| Side table | 4,048 | 2 | 1 |
| Rug | 29,692 | 3 | 1 |
| Lamp | 8,676 | 3 | 1 |
| **Instanced living set** | **245,840** | **35** | **7** |
| Dining table and vase | 9,492 | 4 | 1 |
| Dining chair | 10,904 | 6 | 6 |
| **Instanced dining set** | **74,916** | **40** | **7** |
| **Reviewed movable furniture** | **320,756** | **75** | **14** |
| Fixed TV rack | 27,832 | 5 | 1 |
| Fixed dining buffet | 29,280 | 5 | 1 |
| Fixed woven pendant | 49,860 | 4 | 1 |
| **Reviewed fixed set** | **106,972** | **14** | **3** |
| **All reviewed furniture and pendant** | **427,728** | **89** | **17** |

The eight movable GLBs total 18,476,664 bytes; the three fixed GLBs add
7,859,504 bytes before application packaging. The table counts these authored
templates; original static context, procedural architecture, curtains and device
visuals have separate budgets. Their Godot imports enable distance LOD generation,
tangent generation and shadow meshes. Embedded texture handling uses mode 3 (lossless scene resources), so
Godot does not extract another set of source PNGs next to the GLBs. The
`scripts/living/living_import.gd` post-import step supplies mipmaps, including
renormalized normal levels, which Godot's embedded mode otherwise omits.
This happens once in the editor; there are no new texture downloads or
runtime texture-generation jobs. These are
resource counts and configuration checks, not a Mac FPS
measurement. The bounds remain 120,000 triangles for one template, 260,000 for
the seven living instances and at most 40 living surfaces. Dining has an
independent 80,000-triangle / 40-surface ceiling. Its replacement adds 62,520
triangles after removing the seven old dining GLBs. The fixed set has an
independent 110,000-triangle / 14-surface ceiling. The prepared fixed assets and static
subtraction add 93,452 triangles after removing the old rack, buffet, pendant,
600 baked media triangles and four redundant print faces. The new interactive
TV and soundbar have a separate runtime geometry budget. Preserving modeled stitches and woven reeds is intentional at close
range; a budget is not a measured frame rate.

## Fixed joinery, pendant and wall context

`data/living_fixed_assets.json` supplies the three fixed wrappers and their
original meter-space placements. The rack remains at `(6.75, 0.13, 17.39)`, the
buffet at `(8.39, 0.08, 13.04)` and the pendant at `(8.05, 2.25, 14.60)`.
Their yaw values are −90°, −180° and 0° respectively. Existing movable IDs and
saved layouts are unchanged. The runtime suppresses only the six exact original
rack signatures recorded in the manifest; the wooden TV panel and its indirect
light strip remain in place.

The rack and buffet preserve the review's oak, cane and metal finishes, with
instance-owned material overrides. Each uses eleven authored box colliders for
the cabinet shell, plinth and feet; the floor gaps remain open and the cane weave
does not create thousands of collision triangles. The pendant has no blocking
collider. Its `living-pendant` interaction uses a separate hit area. Its weave is
actual geometry with four authored PBR colors, while the two cabinets preserve
five unique embedded images each, including a shared cane normal map.

The immutable `assets/imported/living/fixed-living-source.glb` stores the original
migration batch. `tools/blender/build_living_fixed.py`, called by the single room
generator, partitions only complete triangles in bounded source regions. It
fails if a triangle crosses a selection boundary or the expected source count
changes. Positions, normals, UVs and colors of retained triangles are copied
exactly; regeneration never consumes its own filtered output.

| Original fixed-batch disposition | Triangles | Surfaces in output |
|---|---:|---:|
| Residual decor, console accessories, buffet vase and TV backlight | 2,460 | 5 |
| Original frames, dining shelves, books and plants | 15,992 | 3 |
| Removed old buffet and pendant | 12,844 | — |
| Removed baked TV and placeholder soundbar | 600 | — |
| Removed old print faces, restored by the existing SVG | 4 | — |
| **Accounted original geometry** | **31,900** | — |

The original TV and short placeholder soundbar contributed 300 triangles each
inside `Surface_0`, despite sharing its wood material name. Their exact dark
components are removed before the interactive devices are added. The separate
300-triangle TV backlight in `Surface_5` remains intact, as does the TV panel.
The manifest records both media selection bounds and their removed counts.

The residual remains `assets/legacy/fixed-living.glb`. The frames and upper
joinery now live in `assets/living/living-wall-details.glb`, with their original
linear vertex colors and material properties. Its `wall_detail` category follows
room isolation and disappears when walls are hidden; the existing SVG print
faces follow the same presentation. Freestanding decor remains visible. The
wall partition keeps two rigid collision surfaces and excludes foliage from
physics. The visual wall cutaway retains physical obstacles, as elsewhere in the
house.

## Architecture, window and curtain finish

`living_architecture.gd` derives finishes from the existing source geometry.
It adds 278 triangles in seven surfaces, no colliders and no continuous update:

- The porcelain module remains 0.90 m, with analytically filtered 1.8 mm joints.
  The finish lies 0.8 mm above the original floor and retains its footprint.
- Skirting follows only actual walls; the kitchen/hall opening remains free.
- The window remains one fixed pane with perimeter profiles, gasket and bead.
  There are no new mullions, walls or replacement sill. Its visual surface is
  transparent; the original box collider and dimensions remain intact.
- Ceiling joints disappear with the roof. Skirting, frame and curtain follow
  the appropriate wall/room presentation.

Living isolation now shows the existing front garden, paving and planting.
The original sill comes from `facade-details.glb`. The migration's static
GLBs contained linear vertex colors but imported with that material flag off;
instance-owned overrides restore the original foliage, wood, stone and pottery
colors. Movable furniture retains its independent material/tint path.

The curtain uses 15,360 fabric triangles and 612 triangles in 51 hardware
instances, for **15,972 triangles and three surfaces**. Its origin is
`(8.145, 4.40, 19.72)`, in the existing recess behind the lintel. The hem is
20 mm above the floor; the fabric clears the right jamb by 15 mm. Dense pose
sampling and actual furniture bounds confirm that it clears the two armchairs
without moving them. Improved normals, restrained pleats, header, hem and
moving carriers accompany the original reversible animation and undo behavior.
There is no cloth simulation or continuous movement while stationary.

## Regeneration and validation

Development dependencies are Python 3, NumPy, Pillow and
`meshoptimizer==0.2.30a0`. The Blender executable is not needed for this
preparation step:

```sh
python3 tools/blender/build_living_room.py
```

The process is deterministic and consumes only project files. The earlier
simplified generator has been replaced by this single preparation pipeline. It
builds all eleven furniture templates, both manifests and the two static
partitions. Source inputs are preserved under `assets/imported/`, outside the
application import tree; regeneration needs no historical Git checkout. Repeated
outputs were compared byte for byte, including both static partitions.

After the normal Godot import, run:

```sh
godot --headless --path . --script res://tests/test_living_quality.gd
godot --headless --path . --script res://tests/test_living_fixed_assets.gd
godot --headless --path . --script res://tests/test_living_context.gd -- --no-save --no-restore
```

This instantiates the production world and checks imported geometry counts,
bounds, material map/UV preservation, independent material instances,
multi-surface tinting, accent preservation and restoring authored colors.
The fixed-asset suite passed 110 checks of real imported bounds, geometry
budgets, map/mipmap preservation, source partitioning, absence of obsolete rack
bodies, absence of baked TV/soundbar duplicates, preserved TV backlight, the
22 cabinet boxes, original wall colors, shelving physics and cutaway visibility. The context suite passed 33 checks, including foliage in both static
partitions and independent material overrides. The regular application/living-room
suites also cover saved layouts and placement behavior. These checks validate
resources and behavior; they do not measure rendering on an Apple GPU.

`tools/blender/render_living_room.py` can produce an engineering render of
the actual assets and now preserves their authored materials. Its Cycles
lighting is separate from the app, so such images must be labeled as asset
previews, not Godot screenshots or Mac performance validation.

The current fixed-asset/device review is shown in [TV and soundbar on](review-media-on.png)
and [reviewed dining fixtures](review-dining.png). These are actual **1440 × 900
Forward+/Vulkan software captures**. Previous day and editing captures document
the preceding finishing pass, before the fixed replacements.

Local probe reflections are temporarily disabled in the production configuration
(`home/rendering/local_reflections=false`). Repeated Forward+ captures showed
large black artifacts with the probe enabled. Disabling only that probe removed
them; changing light radii, pendant shadows, probe shadows/parallax, low glass
roughness and capture settling time did not. Sky reflections, lighting profiles,
soft direct shadows, geometry and source materials remain active. This is a
bounded fallback pending native inspection and a verified renderer fix; it is
not a claim that the engine's internal cause has been established.

See the consolidated [validation report](../VALIDATION.md). These views support
scene/material/UI review, not Apple GPU speed or native Metal acceptance.

## Remaining visual acceptance

Evaluate the integrated Godot scene on the user's Mac in full-screen mode:
light fabric detail, grain at oblique angles, leather highlights, rug edges,
curtains at intermediate positions, cane cabinet fronts, the woven pendant,
wall-detail cutaways, editing while navigating, daytime and nighttime contrast.
Finer fibre rendering is deferred until these materials and the real-device
performance are satisfactory.
