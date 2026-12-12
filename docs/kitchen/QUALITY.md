# Kitchen — reviewed assets in Godot

The kitchen now uses the existing reviewed Blender export at
`assets/imported/kitchen/fittings.glb`. Its oak cabinetry, mineral worktops,
pressed sink, graphite faucet, appliance details and three oak-and-linen stools
stay at their authored positions. The island remains **1.40 × 2.50 m**, with the
original shallow cabinet and open space on the stool side.

This is the production Godot integration of the project's reviewed model. The
older `README.md` and reference images in this folder document its original web
and Blender stages; they are not instructions for running the current app.

## Replacement and ownership

`data/kitchen_assets.json` describes one fixed kitchen assembly and three
moving drawers in the island's central stack. The world
suppresses the fifteen exact `Cozinha planejada` box signatures recorded in the
source's `layoutKey`, along with the complete old `fixed-kitchen.glb` detail
batch. That batch consists exclusively of the old kitchen fittings and stools;
the original reference-scene source attaches no unrelated room objects to it.
The old kitchen contains 65,912 triangles, while the fifteen boxes contribute
180 more. The new geometry is loaded once, without either predecessor behind it.

Ceiling fixtures, room walls, glazing, floors and surrounding rooms remain
independent. The three stools retain their five shared meshes, rather than
three copies of those meshes. They remain fixed furniture, as they were before;
no saved furniture identities or layout coordinates change in this stage.

The central drawer fronts, bronze pulls and dark recesses are copied from the
reviewed source without changing their triangles, positions, normals or UVs.
The preparation accounts for **972 moved triangles**. Only the former hidden
**12-triangle solid island block** is retired; separate base, top, back, sides
and bay dividers replace it. The shell keeps the previous outside dimensions.
Each drawer receives a bottom, two sides and back, with rounded edges and
recessed runners, reusing the existing wood and bronze materials.

## Use the three drawers

Click the **upper, middle or lower drawer in the central stack** to open or
close it. Each travels **34 cm toward the working aisle**. The open front
leaves approximately **83 cm to the opposite countertop**. Their boxes remain
below the countertop and clear of the neighbouring drawers. The existing side
stacks and appliances retain their closed state.

The controller moves visual geometry and physical solids together. A standing
person or moved piece of furniture can block or pause the movement. State is
saved with the layout and participates in Undo/Redo; previous layouts default
all three drawers to closed. Room isolation and application focus suspend
hidden motion, and the renderer only receives dynamic bounds while a drawer
is moving. Motion, history and candidate-layout validation are checked in the
shared cabinet and environment suites.

## Materials and resource budget

| Resource | Count |
| --- | ---: |
| Instanced triangles | 116,452 |
| Unique triangles | 91,580 |
| Unique mesh/material batches | 41 |
| Instanced material surfaces | 51 |
| Distinct authored maps | 19 |
| Simple box collision parts | 91: 73 fixed, 18 moving |
| Prepared GLBs, total | 7,204,588 bytes |

The complete kitchen stays below its **117,000-triangle / 51-surface ceiling**
before imported distance LODs. The interactive revision adds **3,336 triangles,
nine surfaces and 784,776 source bytes** over the previous reviewed assembly.
Each drawer uses three surfaces and three required embedded maps, in a file
smaller than 300 KB; unrelated appliance and upholstery textures are omitted
from those files. The original nineteen distinct maps remain in the fixed
assembly. The app does not decode Meshopt, load Blender or
generate textures at runtime. Embedded images get mipmaps during import,
normals and directional UVs are preserved, and Godot generates LODs and shadow
meshes from the prepared ordinary GLB.

All authored PBR color, roughness, metalness and normal maps are retained. The
two diffuser material names are normalized to `light` so the existing power
controller can disable their shared permanent emission. Their original names
remain in the material extras. The other material names stay unchanged.

## Collision and lighting

The manifest's compound boxes preserve the four-sided countertop opening and
the basin below it. Separate solids cover the cabinet, appliance and stool
parts; the space under the island and between stool legs is not filled by a
single large collision box. Detailed hardware, burner grates and upholstery do
not add expensive triangle-mesh collision.

The central island cavity is physically empty. Each drawer has six tight
solids: its original front, shallow pull/recess envelope, bottom, two sides and
back. Opening it does not leave the previous solid cabinet or an invisible
closed front in the opening. The two unopened side bays retain their static
enclosures; the cupboard as a whole remains a fixed piece of joinery.

Four existing fixture IDs bind to measured vertices in the reviewed export:
`kitchen-niche`, `kitchen-return`, `kitchen-hood-1` and `kitchen-hood-2`. Their
positions are updated from the source geometry, including the lower niche
strip and the two narrower hood lenses. The return-strip diffuser is present in
the reviewed model, restoring a real fixture that was absent from the migration
batch. Ceiling fixtures continue using their own existing geometry.

The new manifest entries override each fixture's source asset and measured
bounds while preserving its identity, power-state saving and individual light
controls. Each uses a short-range light with no additional shadow map. The
shared authored diffuser emission is neutralized and the existing independent
lens shows each fixture's own state.

## Reproduce and check

```bash
python3 tools/blender/build_kitchen.py
godot --headless --path . --editor --quit
godot --headless --path . --script res://tests/test_kitchen_assets.gd
```

The preparation script uses the existing Python decoder and import settings.
`tools/blender/kitchen_motion.py` selects complete source triangles, checks
that each central front contains its expected wood/bronze/recess geometry,
copies all vertex attributes exactly, then adds the measured interior panels.
Unused meshes, materials and image buffers are removed from each output.
The manifest records the source partition, final budgets, bounds, file sizes
and SHA-256 of all four production GLBs.

The dedicated engine suite passed **132 checks with zero failures** in Godot
4.7.2. It covers actual imported meshes and maps, single
replacement ownership, physics rays through the sink and island recess,
the open drawer interiors and their vacated fronts, the still-closed side bays,
isolation, real fixture anchors and independent On/Off behavior. Running these
checks establishes resource and interaction correctness; native Mac appearance
and frame rate remain a later device review.
