# Home · office and guest powder rooms

The two compact powder rooms use authored metric GLBs in the existing Godot
project. Their positions come from `src/office-door.ts` at commit
`7f52da2f8058088a1c78a056a194e92634ce25ea` and `data/home_source.json`. The
refinement adds construction detail inside those established fixture footprints;
it does not represent a new survey of the house.

## What was refined

Both rooms contain a rounded, hollow ceramic WC with an open oval seat, a
recessed inner bowl and water surface, separate cistern lid, split flush buttons,
seat hinges and a rounded ceramic support below the cistern. The pedestal tapers
below the bowl interior. A solid pedestal
extending into the bowl would have filled the new opening, so the lower support
was remodelled within the same overall footprint.

The original 720 × 340 × 90 mm floating vanity retains its full outer dimensions
and height. It now has oak faces, narrow drawer reveals and a beveled stone cap.
The ceramic basin has a rounded shell and an actual interior approximately
75 mm below the rim. A circular curved faucet replaces the angular spout. The
unused side strips hold a small folded linen hand towel and soap dispenser.
Those accessories are design detail, not claims about measured household items.

Each mirror has a thin metal frame and a dedicated front face. An opal lens sits
in its original light profile. The existing oak, stone and linen map family is
embedded in the GLBs, retaining directional UVs, roughness and normal detail.
Ceramic and brushed metal use scalar PBR finishes. There are no new texture
downloads or runtime authoring dependencies.

## Layout and source accounting

Coordinates below are Godot X/Y/Z in meters, with Y up. The old TypeScript
fixture coordinates were already in this convention; architecture JSON converts
its source vertical Z to Godot Y in the existing world builder.

| Item | Office powder room | Guest powder room |
| --- | --- | --- |
| Room ID | `officeBath` | `guestBath` |
| Room X bounds | 6.78–9.85 | 7.15–9.85 |
| Room Z bounds | 0.15–1.48 | 10.85–12.25 |
| Vanity center | 8.10, 0.85, 0.425 | 8.75, 0.85, 11.095 |
| Basin rim height | 1.000 | 1.000 |
| WC bowl/seat center X/Z | 9.29, 0.80 | 9.29, 11.47 |
| WC direction | Across the room toward −X | Across the room toward −X |
| Mirror center | 8.10, 1.67, 0.253 | 8.75, 1.67, 10.923 |
| Light profile center | 8.10, 2.12, 0.280 | 8.75, 2.12, 10.950 |

The cabinet, basin, WC, tank and tap retain the source maximum envelopes. The
mirror face is 0.1 mm forward of its former box front and the new light lens
projects approximately 1.25 mm from the original profile. Those small offsets
separate the surfaces without changing circulation.

The manifest suppresses both complete legacy batches. Nothing is layered over
the old fixtures, and no architecture entries are suppressed or moved.

| Legacy source | Source triangles | Replaced fitting triangles | Retained context triangles |
| --- | ---: | ---: | ---: |
| `assets/legacy/fixed-officeBath.glb` | 4,796 | 4,796 | 0 |
| `assets/legacy/fixed-guestBath.glb` | 4,856 | 4,796 | 60 |

The office hidden door, frame, threshold and animation belong to the separate
existing `assets/office/office-door.glb`. This builder never touches them.

The guest batch's `Surface_2` combines 300 vanity triangles and 60 triangles for
two door jambs, the header, the open leaf and its handle. The builder selects
the complete X-separated door triangles and copies every original position,
normal, UV and vertex color into `guest-door-context.glb`. The original ivory
paint and dark handle colors remain intact; the mixed surface is no longer
named “oak.” The visible handle is retained without a tiny separate physics box.

Guest door and frame placements remain:

- Jambs: centers `(7.37, 1.145, 10.85)` and `(8.19, 1.145, 10.85)`,
  size `(0.035, 2.18, 0.16)`.
- Header: center `(7.78, 2.24, 10.85)`, size `(0.86, 0.06, 0.16)`.
- Open leaf: center `(7.415, 1.115, 11.275)`, size `(0.045, 2.10, 0.75)`.
- Handle: center `(7.455, 1.05, 11.56)`, size `(0.035, 0.025, 0.13)`.

## Light and mirror contracts

The stable light IDs remain `officeBath-mirror` and `guestBath-mirror`. Their
original interaction anchors, light positions, energies and ranges remain.
The manifest changes their asset paths and emitter bounds to the corresponding
new physical lenses. The GLB material named `light` has zero authored emission;
the existing lighting controller owns its On/Off state.

Because these two rooms have no windows, their definitions also request an
`automatic_min_level` of 0.55 for automatic preset lighting. This leaves the
original `on_energy` of 0.32 unchanged. An explicit user Off state still takes
precedence and reaches zero; automatic lighting does not write a saved override.

The top-level `mirrors` array supplies two dedicated planes for the reflection
controller. Only the front face uses `powder_mirror`; backing and frame use
different materials.

| Plane | Front center | Outward normal | Width × height |
| --- | --- | --- | --- |
| Office | `(8.10, 1.67, 0.2591)` | `(0, 0, 1)` | 0.634 × 0.804 m |
| Guest | `(8.75, 1.67, 10.9291)` | `(0, 0, 1)` | 0.634 × 0.804 m |

The renderer is responsible for reflected imagery. This asset work provides
the exact plane geometry and does not claim that a metallic material alone
produces a real mirror.

## Geometry and collision budget

| Room / assembly | Triangles | Material surfaces | Simple collision boxes |
| --- | ---: | ---: | ---: |
| Office fittings | 17,666 | 10 | 20 |
| Guest fittings | 17,666 | 10 | 20 |
| Preserved guest door context | 60 | 1 | 4 |
| **Guest total** | **17,726** | **11** | **24** |

Each fitting GLB embeds nine 2D PBR maps and is approximately 3.38 MB. Geometry
is batched by material; the many small modeled parts do not each add a surface.
Both rooms stay below the planned 60,000 triangles and 25 surfaces per room.

Physics uses compound boxes, preserving the open floor under the floating
vanity, the basin recess, the WC seat opening and the guest doorway. There is
no triangle collision on ceramic detail, taps, towels or hinges. Curved physical
shells are approximated by simple solids; visual geometry carries the curvature.
These geometry and draw budgets are measurable, but are not an FPS claim for
either Mac.

## Rebuild and verification

Run with the same Python authoring dependencies as the reviewed living assets:

```sh
python tools/blender/build_powder_rooms.py
godot --headless --path . --editor --quit
godot --headless --path . --script res://tests/test_powder_room_assets.gd -- --no-save --no-restore
```

The generator writes the three GLBs, their import settings and the manifest
deterministically. It reads the immutable legacy source GLBs to verify triangle
accounting and partition the guest door. It does not require a historical Git
checkout or modify a legacy source.

The Godot test measures imported geometry and bounds, checks texture UVs and
mipmaps, casts rays against actual rendered triangles to confirm the recessed
basins and open WC seats, and verifies production-world physics, isolation,
single asset instances, all thirteen navigation destinations and independent
light binding. The parent task records executed test results and native Mac
verification status in the project status document.

Useful review cameras keep the original circulation-facing compositions:

- Office: camera `(7.02, 1.66, 1.26)`, target `(8.65, 1.13, 0.60)`, FOV 73°.
- Guest: camera `(7.43, 1.64, 11.03)`, target `(9.05, 1.15, 11.65)`, FOV 73°.
- Basin close-up: camera `(basin_x − 0.30, 1.42, 0.94 + offset_z)`,
  target `(basin_x, 0.98, 0.43 + offset_z)`, FOV 48°.

The guest WC still faces the same direction as the office WC even though the
guest entry camera sees it from a different side. Camera adjustments must not
be used to move the underlying fixtures.
