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

`data/kitchen_assets.json` describes one fixed kitchen assembly. The world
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

## Materials and resource budget

| Resource | Count |
| --- | ---: |
| Instanced triangles | 113,116 |
| Unique triangles | 88,244 |
| Unique mesh/material batches | 32 |
| Instanced material surfaces | 42 |
| Embedded authored maps | 19 |
| Simple box collision parts | 65 |
| Prepared GLB size | 6,419,812 bytes |

The assembly stays below its separate 115,000-triangle / 42-surface ceiling
before imported distance LODs. Its detail adds 47,024 triangles after replacing
the former fittings and boxes. The app does not decode Meshopt, load Blender or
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
Two consecutive preparations produced the same SHA-256:
`72d40bde6a3f0f4e10e70b66178537ed4f75c2a660ae877a6ae184a5a70fce92`.

The dedicated engine suite passed **87 checks with zero failures** in Godot
4.7.2. It covers actual imported meshes and maps, single
replacement ownership, physics rays through the sink and island recess,
isolation, real fixture anchors and independent On/Off behavior. Running these
checks establishes resource and interaction correctness; native Mac appearance
and frame rate remain a later device review.

Regenerating after Godot's import also preserved the GLB, generated manifest and
the importer-updated `.glb.import` settings byte for byte, including its resource
identity. No editor reimport was needed for that reproducibility check.
