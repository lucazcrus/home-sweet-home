# Bathroom window · patio foliage clearance

The bathroom's south wall occupies world Z = 3.47–3.63 m. When the real patio
context became visible through the bathroom window, a few original garden
leaves and one stem also became visible through the solid wall below it.

The source was `assets/legacy/patio-site.glb`, generated from `src/patio.ts` at
commit `7f52da2f8058088a1c78a056a194e92634ce25ea`. The sword plants and heliconias
grow near Z = 3.76/3.78 m; their authored spread put some tips inside the house.
The most intrusive leaf reached Z = 3.40586 m and the stem reached Z = 3.45269 m.
At the wall's inner face, eleven leaf triangles and nineteen stem triangles
crossed into the room. These are patio plants, not new bathroom accessories.

## Bounded geometry correction

`tools/blender/build_bathroom_context.py` reads the immutable source and clips
only `VisualOnly_Foliage_1` and `Surface_2` against Z ≥ 3.49 m. The cut lies
20 mm inside the wall, hiding the cut edge from both the bathroom and the patio.
No garden position, room dimension, opening, light setting or camera changes.

All complete triangles outside the cut plane retain their original positions,
normals, UVs and vertex colors byte for byte. Original corner vertices retained
in partially clipped triangles also keep all their attributes. New edge
vertices interpolate attributes; their normals are normalized. The builder
asserts this preservation before writing the output. The source hash is guarded
so a later source edit requires reviewing the region instead of silently cutting
different geometry.

`Surface_0` is copied completely, including its original vertex attributes and
11,024 triangles of soil and pebble geometry. Materials and node identities are
unchanged. The output uses the `legacy` material profile so the existing runtime
preserves the source vertex colors. Collision remains disabled.

| Mesh | Original triangles | Output triangles | Complete unchanged triangles | Clipped source triangles | Discarded source triangles |
| --- | ---: | ---: | ---: | ---: | ---: |
| Soil and pebbles, `Surface_0` | 11,024 | 11,024 | 11,024 | 0 | 0 |
| Leaves, `VisualOnly_Foliage_1` | 1,104 | 1,114 | 1,092 | 12 | 0 |
| Stems, `Surface_2` | 3,840 | 3,838 | 3,787 | 32 | 21 |
| **Total** | **15,968** | **15,976** | **15,903** | **44** | **21** |

The correction adds eight triangles in total and retains three material
surfaces. The replacement preserves the patio's room/category classification;
the complete outdoor planting remains visible through the window and in the
courtyard view. The original asset remains an authoring source and is not
instantiated together with its replacement.

## Files and verification

- Generated visual: `assets/bathrooms/patio-context.glb` and its import settings.
- Runtime replacement: `data/bathroom_context.json`.
- Geometry and production-context check: `tests/test_bathroom_context.gd`.

```sh
python tools/blender/build_bathroom_context.py
godot --headless --path . --editor --quit
godot --headless --path . --script res://tests/test_bathroom_context.gd -- --no-save --no-restore
```

The generator verifies exact source attributes. The Godot test additionally
checks the actually imported triangles, the absence of foliage on the bathroom
side of the wall, source/replacement uniqueness, disabled landscape collision
and visibility of the outdoor context from both rooms. Native Mac rendering and
frame rate remain part of the overall application review.

### Import precision measured during verification

Godot 4.7.2 imports the stem surface with attribute compression enabled, while
the leaf surface remains uncompressed. Clipping changes the stem's minimum Z
and therefore its position quantization grid. Comparing the effective imported
vertex/index arrays found **exact X/Y preservation** and a maximum Z difference
of **0.000009536743 m** between retained source and replacement vertices. The
source GLB coordinates and attributes remain byte-exact as verified above.

The test reads those effective surface arrays. Uncompressed leaves and the
unchanged soil/pebble surface must match exactly. For compressed stems it still
requires exact X/Y and matches every original exterior triangle, including its
multiplicity, allowing only one Z quantization cell plus a float32 rounding
unit derived from the imported bounds: **0.000010332304 m** for this source.
This is under 0.011 mm. The previous use of `Mesh.get_faces()` additionally
snapped the derived triangle cache, amplifying some differences to 0.1001 mm;
that cache is no longer used to assert vertex preservation.
