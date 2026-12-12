# Bathrooms and closet — Home 0.12

One existing Godot house, with the original thirteen room IDs and twenty-seven movable furniture identities. This pass replaces simple sanitary geometry and adds a clearly documented closet design. The source house and earlier authored exports remain preserved in Git and `assets/imported`.

## What changed

| Set | Geometry | Triangles | Material surfaces |
| --- | --- | ---: | ---: |
| Primary bathroom | Recessed basin, interactive lower drawer, faucet and shower door, WC and mirror | 35,532 | 29 |
| Office powder room | Basin, floating vanity, tap, WC, mirror and accessories | 17,666 | 10 |
| Guest powder room | Equivalent fittings and exactly retained original doorway | 17,726 | 11 |
| Closet | North joinery, three hollow interactive drawers, clothing, strip and original doorway | 64,640 | 24 |
| **Total of these authored sets** | Does not double-count the retained bedroom residual | **135,564** | **74** |

These are imported resource counts before distance LOD selection. Actual frame work also includes architecture, surrounding context and shadow/reflection passes; these figures are not an FPS benchmark. Repeated details are batched by material, and moving parts use separate wrappers with authored collision boxes. The room manifests declare metric bounds, component collisions and maximum resource budgets.

Full authoring notes: [primary bathroom](PRIMARY.md), [powder rooms](POWDER_ROOMS.md), [closet](CLOSET.md). Regenerate with `python3 tools/blender/build_home_assets.py`, then run `bash tools/validate-godot.sh`. The same canonical asset paths are overwritten; no second runtime is created.

## Layout and design decisions

- The original primary vanity remains 0.80 × 0.48 m; the shower remains 0.85 × 0.80 m. Both obsolete architecture placeholders are removed before mounting their new geometry.
- The primary source contained no WC. A compact wall-hung WC is a design addition, with approximately 0.61 m between its front and the vanity. This is an interactive-model arrangement, not construction or accessibility approval.
- The north closet had no wardrobe in the source. Its new four-module run fits X 0.30–3.32, Z 0.25–0.833 and reaches 2.48 m, leaving more than 0.755 m of aisle with drawers closed. A fully opened drawer reaches Z 1.113, leaving 0.477 m; motion checks the actual person and furniture before starting.
- The old bathroom/closet partition completely sealed the bathroom. Its outer plane, thickness and total height remain; two jamb sections and a lintel form a 0.78 × 2.20 m opening at plan Z 2.16–2.94. No new door animation is implied.
- A thin 12 mm porcelain finish sits over the retained rear slab in the bathroom; the closet keeps the existing wood floor. Slim metal frames finish the existing bathroom window aperture without relocating it.
- The old bedroom context is partitioned by exact triangles: 3,296 remain with the bedroom, and 324 for the closet doorway move to `bath`. Position, normals, UVs, colors and material assignment are conserved. The original three bedroom-vanity light IDs resolve through this replacement chain.
- The guest doorway is retained with its original sixty triangles and all vertex attributes. A minimal patio-context clipping removes foliage protruding through the bathroom wall while preserving all visible exterior geometry; see [the exact clipping record](CONTEXT.md). The separate hidden office door and its existing animation are unchanged.

## Materials and illumination

Oak uses the existing neutral albedo/normal/roughness maps with a warm authored tint, fine metric repetition and reduced normal strength. Ceramic basins and toilet seats have actual openings rather than painted dark patches. Stone, metal, cloth and glass have separate material roles, while shared textures keep memory bounded.

The app now binds 62 actual household fixtures. The original powder-room mirror light IDs remain, and `primary-bath-mirror` and `closet-north-strip` are added. The two windowless powder rooms and closet use an automatic minimum of 0.55 of their own nominal light energy. Explicit On/Off always takes precedence and is what the existing version-1 layout format saves. New lights add no shadow maps.

The shower's three glass colliders remain solid to walking but are marked optically transparent for picking and reflection visibility. Its tray remains opaque. Cutaway walls keep full physical collision while optical visibility follows the mesh actually displayed.

## Actual mirror reflections and bounded work

Only the most useful visible mirror is active. The three authored bathroom faces reuse one `SubViewport` and one reflected camera. The later global review adds the retained bedroom oval to the same shared system, preserving its 48 original triangles and without adding a second buffer. An explicit mesh selector protects the vase and foliage that share its legacy material name. The optical faces have a dedicated render layer excluded from that camera, preventing recursion and excluding selection outlines. Other mirrors retain their PBR finish while inactive.

The reflected eye is calculated from the real viewer position. An off-axis frustum spans the mirror in meters and clips just in front of its plane, so the wall behind it cannot obscure the reflected room. The planar texture uses world coordinates rather than stretched furniture UVs. The render target has a maximum edge of 640 pixels, 2× MSAA and a slightly coarser LOD threshold; reflections are capped at 15 updates per second. They stop when static, outside the view, occluded, in a different isolated room, or while the app is in the background.

Lighting transitions, edits, undo/redo and cancelled placements invalidate the cached reflection. There is no CPU readback or copied second house. A reflection still requires an extra scene render when refreshed: native Metal frame time must be assessed before claiming a sustained target FPS. The old global/local cubemap probe stays off.

Engine references used for the implementation:

- [Camera3D, Godot 4.7](https://docs.godotengine.org/en/4.7/classes/class_camera3d.html).
- [Projection frustum implementation at the pinned engine revision](https://github.com/godotengine/godot/blob/ed1daf0bf/core/math/projection.cpp).
- [SubViewport update modes](https://docs.godotengine.org/en/4.7/classes/class_subviewport.html).
- [ViewportTexture and linear HDR encoding](https://docs.godotengine.org/en/4.7/classes/class_viewporttexture.html).

## Production captures

The historical 0.9 images below come from the running Godot app, Forward+ with software Vulkan at 1440 × 900. They are not Blender renders, generated illustrations or measurements of Mac GPU performance. The closet overview uses the existing hidden-wall view to show the whole run; the close view retains full walls. The small Show controls button is the actual collapsed app UI. A second primary-bath capture also passed with GL Compatibility; it is a compatibility check, not an assertion that both renderers have identical lighting or performance. [Capture record](capture-record.json).

### Primary bathroom

![Primary bathroom](primary.png)

### Office powder room

![Office powder room](office.png)

### Guest powder room

![Guest powder room](guest.png)

### Closet — cutaway overview

![Closet](closet.png)

### Closet — inside the real aisle

![Closet inside](closet-detail.png)

## Remaining limits

The current app animates the primary shower door, lower vanity drawer and basin flow, plus three closet drawers. The images above precede those interactions; current open states are documented in [cabinetry](../cabinetry/README.md) and [bathroom interactions](INTERACTIONS.md). Toilet flushing, shower water, the upper vanity drawer and the closet sliding door remain static. Layout save compatibility and light toggles are preserved. Individual textile hairs, physically based indirect lighting, native Mac performance, real media playback and automatic cross-Mac layout synchronization remain separate work.
