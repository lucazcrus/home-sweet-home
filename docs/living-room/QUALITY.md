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

The active eight GLB files in `assets/living/` now come from that review. Fourteen scene
objects use them because the two armchairs and six dining chairs share templates. There is one active
room and one Godot project; this is an in-place asset replacement.

The source GLB requires `EXT_meshopt_compression`, which the pinned Godot 4.7.2
importer rejects. `tools/blender/build_living_room.py` decodes that transport
compression offline, extracts the eight templates and emits ordinary GLB files.
The app needs no decoder or network access to load them. The source export is
preserved unchanged, with its SHA-256 recorded in `data/living_assets.json`.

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
| **All reviewed furniture** | **320,756** | **75** | **14** |

The eight GLBs total 18,476,664 bytes before application packaging. Their
Godot imports enable distance LOD generation, tangent generation and shadow
meshes. Embedded texture handling uses mode 3 (lossless scene resources), so
Godot does not extract another set of source PNGs next to the GLBs. The
`scripts/living/living_import.gd` post-import step supplies mipmaps, including
renormalized normal levels, which Godot's embedded mode otherwise omits.
This happens once in the editor; there are no new texture downloads or
runtime texture-generation jobs. These are
resource counts and configuration checks, not a Mac FPS
measurement. The bounds remain 120,000 triangles for one template, 260,000 for
the seven living instances and at most 40 living surfaces. Dining has an
independent 80,000-triangle / 40-surface ceiling. Its replacement adds 62,520
triangles after removing the seven old dining GLBs. Preserving modeled
stitches is intentional at close range; a budget is not a measured frame rate.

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

Rack, buffet and pendant are deliberately still on their existing geometry.
Their reviewed source models exist, but installation first requires separating
the old fixed batches to prevent overlaps. Some original wall-mounted frames
and joinery still remain visible in a hidden-wall cutaway; their geometry is
part of that same pending separation.

## Regeneration and validation

Development dependencies are Python 3, NumPy, Pillow and
`meshoptimizer==0.2.30a0`. The Blender executable is not needed for this
preparation step:

```sh
python3 tools/blender/build_living_room.py
```

The process is deterministic and consumes only project files. The earlier
simplified generator has been replaced by this single preparation pipeline.

After the normal Godot import, run:

```sh
godot --headless --path . --script res://tests/test_living_quality.gd
```

This instantiates the production world and checks imported geometry counts,
bounds, material map/UV preservation, independent material instances,
multi-surface tinting, accent preservation and restoring authored colors.
The regular application/living-room suites also cover saved layouts and
placement behavior.

`tools/blender/render_living_room.py` can produce an engineering render of
the actual assets and now preserves their authored materials. Its Cycles
lighting is separate from the app, so such images must be labeled as asset
previews, not Godot screenshots or Mac performance validation.

Current Godot screenshots show the [living room by day](review-day.png),
[dining with the adjacent house](review-dining.png) and
[night editing with a partially closed curtain](review-forward-edit.png).
All three are **1440 × 900 Forward+/Vulkan software captures**, eight frames
after updating the reflection probe. See the consolidated
[validation report](../VALIDATION.md). These views support scene/material/UI
review, not Apple GPU speed or native Metal acceptance.

## Remaining visual acceptance

Evaluate the integrated Godot scene on the user's Mac in full-screen mode:
light fabric detail, grain at oblique angles, leather highlights, rug edges,
curtains at intermediate positions, editing while navigating, daytime and
nighttime contrast. Finer fibre rendering is deferred until these materials
and the real-device performance are satisfactory.
