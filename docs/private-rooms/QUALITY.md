# Private rooms — reviewed Godot assets

This pass brings the authored primary bedroom, guest bedroom and office into the
same Home project. It replaces the earlier migration geometry without changing
furniture identities, room coordinates or saved layouts. The app still targets
personal Macs; native Metal appearance and performance review is deferred until
the other-room round is complete.

## What is active

| Room | Reviewed furniture and fittings | Preserved context |
| --- | --- | --- |
| Primary bedroom | Upholstered bed with layered linen, pillows, stitching and throw; two oak/cane nightstands; two opal bedside lamps; continuous oak headboard and its individual light | Existing vanity, closet door, mirror, shelving, plants, rug and stool |
| Guest bedroom | Oak bed, cotton bedding and linen duvet; oak nightstand | Existing room layout, architectural openings and ceiling lighting |
| Office | Double L-shaped desk and equipment; two distinct ergonomic chairs; woven round rug; sage cabinet and decor; oak shelves, books, plants and four LED strips; reviewed hidden-door frame and leaf | Existing door hinge and animation, room openings and floor plan |

Eleven movable identities use **nine immutable GLB templates**. The two
nightstands share one template, as do the two bedside lamps. Their materials,
colors, power states, positions and undo/save identities remain independent.

The suite rug and vanity stool do not have corresponding reviewed Blender
exports. They retain their original geometry and receive the existing metric
fabric detail treatment. They are explicitly marked `reviewed: false`; this pass
does not describe them as newly authored models.

## Source and preparation

Authoring inputs already supplied with the project:

- `assets/imported/primary-bedroom/furnishings.glb`
- `assets/imported/guest-bedroom/furnishings.glb`
- `assets/imported/office/office.glb`
- `assets/imported/primary-bedroom/fixed-master-source.glb`: immutable copy of the
  original migration batch used for exact subtraction.

Run from the repository root with Python 3, NumPy, Pillow and
`meshoptimizer==0.2.30a0` installed:

```bash
python3 tools/blender/build_private_rooms.py
godot --headless --path . --editor --quit
godot --headless --path . --script res://tests/test_private_room_assets.gd -- --no-save --no-restore
```

The generator decodes required meshopt transport compression offline and writes
ordinary glTF 2.0 GLBs. The app requires no Python, Blender, decoder or network
fetch. Authored geometry, normals, directional UVs, metallic/roughness channels
and normal/roughness image maps are preserved. Tint-bearing color textures move their broad color
into the material factor in linear light; their variation remains in the map.
Changing a finish therefore does not recolor metal, cane, bedding or electronics
accidentally.

The bed linen, cotton and upholstery base-color maps receive the same restrained
fabric treatment already used in the living room. Broad dye mottling is reduced
in linear light, while the source mean dye and fine weave remain. It runs once
per shared image, before tint normalization, and leaves the original source
images untouched. Three guest-bed and nine primary-bed images are treated. The
largest measured linear mean-channel errors are 0.000007057 and 0.000017005,
respectively, including PNG quantization. All mesh attributes and indices still
match the decoded authoring source exactly; all 17 used normal/roughness slots
retain their original image bytes.

Material aliases identify textiles and controllable light surfaces. Fixed
emitters use `light`; movable opal shades use `lampshade`. Emission is zero in the
imported source and is controlled independently by HomeLighting after binding.

Imports generate distance LODs, tangents, shadow meshes and embedded texture
mipmaps. Runtime material setup uses the shared authored-material profile and
keeps the imported UV/PBR maps. Fine cloth receives a restrained light-dependent
rim response rather than new hair geometry.

## Placement and replacements

The office's fixed fittings were authored before the existing room placement:
**−90° around Y and translation `(11.35, 0, −5.45)`**. Oak shelves also carry their
original local Z offset of **−0.17 m**. The generator applies those transforms
exactly once, inside an identity scene root. The measured shelf diffuser geometry
therefore still meets the four existing `office-shelf-*` fixture envelopes.

The entire old `fixed-office.glb` batch, **44,416 triangles**, is replaced by the
reviewed sage and oak fittings, **40,212 triangles**. It is not loaded underneath
the new furniture. Fourteen compound box colliders describe the cabinet, backing
and shelves without triangle collision on every book, handle or leaf. Upper wall
fittings follow the hidden-wall presentation.

The old primary bedroom batch contains **3,932 triangles**. Exactly **300 wood
headboard triangles and 12 diffuser triangles** are removed. Complete triangle
selection rejects boundary crossings, and retained positions, normals, UVs and
vertex colors are copied exactly. The **3,620-triangle** residual retains the
vanity, mirror, closet and plants. A separate **1,504-triangle** reviewed headboard
occupies the original location; only that fixture's asset path changes. Existing
light IDs and manual overrides remain valid.

The reviewed office door contains **2,660 triangles**. It replaces both the frame
and leaf while preserving the original hinge at `(6.975, 0.065, 1.99)` and the
exact `Open` clip quaternion/time data. Its endpoint remains **84.6°**; physics
follows the animated leaf instead of leaving the old closed geometry behind.

The authored office rug originally has a **−30 mm** local vertical offset. This
is corrected once inside the template. The rug's stable saved position remains
unchanged, its top stays less than 20 mm above its floor pivot, and it remains
pickable without blocking walking.

Bed and nightstand collision is measured from the reviewed connected solids,
after welding duplicate positions along UV seams. This matters because the new
feet moved by several centimeters relative to the migration models. The primary
bed uses fourteen simple boxes, the guest bed thirteen, each primary nightstand
six, and the guest nightstand thirteen. Old foot positions and the earlier wider
primary headboard do not leave invisible obstacles. Pillows receive their actual
reviewed height; gaps below furniture remain open. The desk and chair envelopes
retain their compatible original compound contract.

## Resource accounting

These totals count the actual prepared meshes before distance LOD selection.
They include private-room movable furniture, the reviewed fixed fittings,
retained primary context and reviewed office door. Shared house architecture and
ceiling batches are outside these room-specific totals.

| Room | Triangles | Material surfaces | Ceiling |
| --- | ---: | ---: | --- |
| Primary bedroom | 235,528 | 47 | 250,000 triangles / 50 surfaces |
| Guest bedroom | 61,472 | 12 | 65,000 triangles / 14 surfaces |
| Office | 207,720 | 68 | 220,000 triangles / 70 surfaces |

The largest close-up template is the **171,416-triangle primary bed**. The new
private-room runtime GLBs total **33,009,192 bytes**. Paired furniture shares
immutable geometry; original compressed authoring inputs stay outside the
application import tree.

These are resource budgets, not FPS or GPU-memory measurements. Native macOS
Metal, Retina, thermals and input feel remain for the later Mac review requested
by Lucas.

## Engineering checks

`tests/test_private_room_assets.gd` passed **264 checks in Godot 4.7.2** with no
failures. It exercises the production world and imported resources, including:

- All thirteen stable identities, original poses and nominal dimensions.
- Real imported geometry bounds, triangle/surface accounting and mipmaps.
- Independent material instances, selective color editing and exact color reset.
- Shared nightstand mesh resources without shared editable state.
- Real physics queries for the desk's L-shaped opening, under-return space,
  cabinet, tabletop, measured bed/nightstand feet, old-foot ghost removal,
  raised pillows and nightstand foot gaps.
- Exact single replacement of the office and primary static batches.
- Compound office collision and room/wall visibility.
- Original hidden-door hinge, animation endpoint, physical passage when open,
  collision following the rotated leaf and return to the closed pose.
- Both bedside lamps, the headboard light and all four office shelf lights,
  including independent light and emission On/Off behavior.

The normal shared Home validation gate covers application input, persistence,
undo/redo and interactions. Engineering checks do not substitute for the later
visual and performance review on the two Macs.

Two full preparation runs reproduced all thirteen private-room runtime GLBs and
the complete manifest byte for byte. Regeneration stages complete files and
preserves byte-identical outputs, avoiding partial GLBs during editor discovery.
