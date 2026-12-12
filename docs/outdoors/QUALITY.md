# Winter garden and garage — reviewed assets

Home 0.8 integrates the existing garden and complete vehicle reviews in the
single Godot house. This is preparation of the project's authored models, not a
new garden layout or a separate scene/application.

## What changed

The winter garden now uses its reviewed leaf shapes and veins, bark, mixed
stones, chipped masonry faces, wooden bed border and five original stepping
stones. The existing tree, bed and paths retain their positions and meter scale.
The old static landscaping is removed before these assets are added.

Both parked cars now use the complete reviewed models rather than the earlier
procedural batch. Body panels, wheels, grille details, window shapes, trim and
interiors are retained. Their original anchors remain `(1.75, 0.055, 17.58)` for
the Tiggo and `(4.38, 0.055, 17.58)` for the Volvo, without added scale or rotation.
The garage floor, canopy, facade and existing lights are unchanged by this asset
replacement.

The original garden sliding frame/handle and its linear vertex colors remain.
The two garden fixtures described in the original project source were absent
from the migration's static batch. Their small physical bodies and lenses are
restored at the original dimensions and positions. They use the existing
`winter-floor-spot` and `winter-wall-spot` identities, so each can be independently
switched and saved by the same interaction system as the household lights.

## Resource and collision budget

These counts describe full-detail imported geometry before Godot's distance
LODs. They are not FPS measurements.

| Component | Triangles | Material surfaces | Collision boxes |
| --- | ---: | ---: | ---: |
| Garden border/tropical planting | 141,860 | 11 | 0 |
| Bed, wood borders and stepping stones | 1,654 | 11 | 10 |
| Tree canopy and trunk | 58,782 | 2 | 1 |
| Stone wall and recessed joints | 17,934 | 8 | 1 |
| Small mixed gravel | 156,935 | 6 | 0 |
| **Reviewed garden total** | **377,165** | **38** | **12** |
| Complete Tiggo | 193,428 | 25 | 8 |
| Complete Volvo | 173,562 | 23 | 8 |
| **Reviewed garage total** | **366,990** | **48** | **16** |

Garden source maps retain their authored UV scale and embedded image data.
The preparation script uses the existing import setup for mipmaps, tangents,
distance LODs and shadow meshes. The cars use authored PBR color, roughness,
metal and glass factors; their source models contain no image textures. Do not
describe them as newly textured vehicles.

Only visually identical car materials are batched: Tiggo goes from 32 to 25
surfaces and Volvo from 28 to 23. Differing paint, trim, glass and roughness are
kept separate. Rigid node transforms are baked into positions and normals; no
triangles are decimated or removed from the reviewed cars.

There is no per-leaf or per-pebble physics. Vehicle collision uses chassis,
cabin, wheels and mirrors; the original aisle between the cars remains clear.
The garden has simple bed, border, stepping-stone, wall and trunk boxes. Tiny
gravel receives light and shading but does not cast shadows. The stone wall is
separate from the ground, so hiding walls does not also hide the plants or bed.

## Exact replacement accounting

`data/outdoor_assets.json` is the runtime and provenance contract.

The original winter batch has **31,572 triangles**. Exactly **300 triangles**
from `Surface_1` preserve the sliding frame/handle. The other **31,272** belong
to the old landscape and are replaced by the reviewed garden. The generator
rejects any frame selection that crosses a source triangle and checks that all
retained position, normal, UV and color attributes are identical.

`assets/garden/garden-context.glb` has **580 triangles / five surfaces**:
the 300 preserved triangles plus **280 separately counted restored fixture
triangles**. Restoration is explicitly distinguished from exact preservation.
The canonical `light` material has zero authored emission; the existing light
controller owns the independent runtime glow and power state.

The original garage batch consists entirely of **113,212 car triangles**. Its
source bounds and historical authoring code establish that no garage fixture,
roof or floor is removed when the entire batch is suppressed. Two reviewed
car mounts then replace it once.

The reviewed garden source has **377,165 triangles** and is divided into five
GLBs without duplication or subtraction. Separating the stone wall and gravel
changes visibility/shadow control, not the source geometry. The seven reviewed
GLBs total **30,951,568 bytes** before Godot import/compression; the exact context
and import metadata are additional.

## Renderer check and material sampling correction

An actual garage capture in Godot **4.7.2 `ed1daf0bf`**, using Forward+ through
the inspected Linux software Vulkan renderer, exposed black speckles and nearly
black body panels. A controlled A/B changed only the existing car materials'
texture filter from anisotropic mipmapped linear sampling to ordinary mipmapped
linear sampling. The corruption disappeared while the original colors,
roughness, metallic factors, glass, lighting and shadows remained in place
(`artifacts/garage-filter.png`, a generated review artifact).

The source cars have no image maps. Several source surfaces therefore use
constant UV coordinates: the sampled Volvo hood triangle has `(0, 1)` at all
three vertices, while its healthy front panel has varying UVs despite sharing
the same paint material. Engine inspection found finite geometry and normals,
and no second car or unrelated mesh over either hood.

Godot's [material generator at the exact engine commit](https://github.com/godotengine/godot/blob/ed1daf0bf/scene/resources/material.cpp)
samples the albedo sampler even when no image is assigned, then multiplies that
sample by the material color. The fallback texture still uses the chosen
sampling filter. Together with the A/B, this identifies forced anisotropic
sampling of untextured, constant-UV surfaces as the triggering combination in
this inspected renderer. It does not establish an upstream driver defect or
show that the same failure occurs on Apple GPUs.

The shared authored-material policy now keeps anisotropic filtering for an
actual albedo image and uses `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS` otherwise.
This preserves the existing image-map detail on the garden and the scalar PBR
finishes on the cars. No car geometry, UVs, normals, tangents, triangle counts
or authored PBR factors were changed to hide the artifact. Native Metal
rendering and Mac performance remain pending the later device review.

## Reproduction and engineering checks

Authoring inputs:

- `assets/imported/winter-garden/garden.glb`
- `assets/imported/winter-garden/fixed-winter-source.glb` (immutable old static batch)
- `assets/imported/garage/tiggo.glb`
- `assets/imported/garage/volvo.glb`

The original reviewed `.blend` files remain in the project's authoring archive.
All runtime GLBs are ordinary glTF 2.0; meshopt transport is decoded offline.
Python dependencies match the living pipeline: NumPy, Pillow and
`meshoptimizer==0.2.30a0`.

```bash
python3 tools/blender/build_outdoor_rooms.py
godot --headless --path . --editor --quit
godot --headless --path . --script res://tests/test_outdoor_assets.gd
```

Two generations produced byte-identical eight output GLBs and manifest.
The dedicated Godot suite passed **78 checks**, covering real import bounds,
triangle/surface budgets, PBR materials and mipmaps, exact residual accounting,
28 simple colliders, actual physics rays, open garage aisle, room/wall visibility,
gravel shadow policy, fixture ownership, independent on/off and saved overrides.

This establishes resource and behavior correctness in the engine. Native Metal,
Retina and sustained Mac frame rate remain for the later device review requested
by Lucas. Local reflection probes remain disabled by the existing project
policy; this room integration does not re-enable them. Wind/leaf animation is
not introduced by this asset preparation.
