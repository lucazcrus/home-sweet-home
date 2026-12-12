# Bounded outdoor breeze

`HomeVegetation` adds a small GPU vertex bend to four existing outdoor collections. It does not generate plants, change the source meshes, add leaf nodes, animate indoor pots, or modify furniture/layout identities. The existing garden geometry, material colours, image maps, collision and shadow settings remain the source of truth.

## Explicit scope

| Collection | Selected geometry | Surfaces | Root treatment |
| --- | --- | ---: | --- |
| Winter garden planting | All eleven vegetation-only meshes in `assets/garden/winter-planting.glb` | 11 | The bottom remains fixed at the existing soil level; leaves, veins and petioles use one coherent bend |
| Winter garden tree | Crown and branched trunk in `assets/garden/winter-tree.glb` | 2 | The trunk is fixed at its base and the displacement gradually increases towards the crown |
| Pool patio | `VisualOnly_Foliage_1` and `Surface_2` in the reviewed `assets/bathrooms/patio-context.glb` | 2 | Motion is along X only, retaining the exact Z clearance from the bathroom wall |
| Front garden | `Surface_4` in `assets/legacy/facade-site.glb` | 1 | Palm fronds/rachises are pinned around the two original crown positions; grasses and shrubs remain fixed at ground level |

The front palms' crown positions come from the original `src/facade.ts` at `7f52da2f8058088a1c78a056a194e92634ce25ea`: `(7.9516, 2.12, 22.5)` and `(8.9496, 1.72, 22.18)`. Their rigid trunks, soil, pavement and path lights are not included in the animated batch. The patio's clipping correction from the bathroom review is preserved: no wind displacement changes a patio vertex's Z coordinate.

World visibility remains authoritative. The living-room view keeps the front planting; the office, guest room and corridor can retain the winter garden through their windows; the existing courtyard context remains available from its adjacent rooms. No separate copy of that room-visibility map is maintained by the breeze controller.

## Appearance and preservation

Each of the sixteen selected surfaces receives its own `ShaderMaterial`. It copies the actual runtime albedo colour, albedo and normal image references, normal strength, scalar roughness, metallic/specular levels, UV transformation, texture wrapping/filtering and the imported interpretation of vertex colours. Texture resources remain shared; changing one material does not alter another surface or its imported material resource.

All inspected source materials are opaque and double-sided. Mapped surfaces keep their mipmaps and anisotropic sampling. Scalar legacy foliage never samples an anisotropic fallback white image, preserving the correction from the earlier room review. The shader retains ordinary lighting and shadow rendering; it does not make foliage emissive or unshaded.

The material contract is deliberately narrow. A material with an additional feature—such as transparency, emission, clearcoat, a roughness map or a nonstandard rendering mode—keeps its original material and remains static instead of silently losing that feature. The reviewed glTF files contain some extension declarations that the current importer does not activate; this pass preserves the actual imported finish rather than claiming to restore every glTF extension.

The displacement field uses a smooth root weight. Its analytic gradient transforms normals, tangents and binormals with the bent surface. No normals, tangents, UVs, colours or positions are rewritten in the source mesh. Only rigid imported mesh transforms bind; an unexpected scaled mesh remains intact. A 22 mm culling margin encloses the maximum deformation without altering physical collision or render layers.

## Weather and resource budget

Clear weather uses 45% strength, overcast 70%, and rain 100%, with a gradual transition. The largest possible displacement is 18 mm; clear weather is bounded by 8.1 mm. The winter border and patio have lower individual limits. This is a gentle art-directed breeze, not a physical wind, cloth or weather simulation.

Detailed and Balanced submit phase updates at no more than 30 Hz. Quiet restores the static authored pose and stops phase updates. Four `VisibleOnScreenNotifier3D` nodes cover the four collections; no notifier is added per leaf, stem or plant. Only collections visible in a camera and in the current room context receive uniform updates. When none is visible, or when the app is in the background, the controller stops processing. Returning from the background continues from the frozen phase rather than accumulating hidden elapsed time.

The shader does not use the engine's global `TIME` or new shader globals. Phase, strength and material parameters belong to the controller's surface instances. A normal visible update changes two uniforms per active surface, with at most sixteen surfaces in scope. There are no per-frame mesh rebuilds, CPU vertex loops, collision updates, new draw surfaces or additional shadow lights.

`get_dynamic_bounds()` returns the global bounds of visible moving collections, or an empty array in Quiet/background/hidden states. The reflection controller can use these bounds to refresh an active mirror only when moving vegetation intersects its reflected view. The breeze controller itself never requests a reflection render.

## Integration API

- `configure(world: HomeWorld)` binds the explicit collections once.
- `set_weather(mode)` accepts `clear`, `overcast` or `rain`.
- `set_quality(profile)` accepts `detailed`, `balanced` or `quiet`.
- `set_app_active(active)` freezes/resumes the current phase.
- `set_room(id)` re-evaluates the world's actual visibility, including window context.
- `get_state()` exposes the small resource/update counters for verification.
- `get_dynamic_bounds()` exposes only moving visible collections for mirror invalidation.

Removing the controller restores the previous material overrides and culling margins, and removes its four notifier nodes.

## Verification and limits

`tests/test_vegetation.gd` uses the real imported Godot world to check exact scope, material/image sharing, vertex-colour interpretation, filtering, unchanged source meshes/physics/render layers, independent instances, unsupported-feature preservation, room/window visibility, update ceilings, Quiet, background pause and cleanup. Headless tests call the notifier signal endpoints explicitly because a headless renderer cannot establish camera visibility. Graphical captures are required to review actual deformation and shader appearance; none of these resource counts establishes a native Mac frame rate.

Engine references: [spatial shader vertex/fragment built-ins](https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/spatial_shader.html), [VisibleOnScreenNotifier3D](https://docs.godotengine.org/en/4.7/classes/class_visibleonscreennotifier3d.html), and the pinned [BaseMaterial3D implementation](https://github.com/godotengine/godot/blob/ed1daf0bf/scene/resources/material.cpp).
