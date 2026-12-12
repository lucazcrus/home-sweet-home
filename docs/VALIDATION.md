# Home 0.9 — validation and release evidence

Date: December 12, 2026. Source version **0.9.0**. Engine **Godot 4.7.2.stable.official.ed1daf0bf**. The complete gate ran on Linux against the real production world. Native Metal rendering, Mac frame time and installation/update behavior remain a separate review on Lucas's and Fernanda's computers.

## Completed engine gate

`bash tools/validate-godot.sh` completed with exit zero, **2,404 distinct checks across 23 suites**, plus **70 repeated curtain checks at one simulated frame per second**. No logged engine/script errors or test failures remained. The gate also reimports resources and checks application startup.

| Suite | Checks | Failures |
| --- | ---: | ---: |
| Foundation | 64 | 0 |
| Application integration | 67 | 0 |
| Curtains | 70 | 0 |
| Living room integration | 135 | 0 |
| Living architecture | 183 | 0 |
| Home living context | 33 | 0 |
| Reviewed fixed living | 110 | 0 |
| Home light fixtures | 64 | 0 |
| Media devices | 63 | 0 |
| Home device integration | 56 | 0 |
| Home navigation | 30 | 0 |
| HUD | 35 | 0 |
| Reviewed living assets | 429 | 0 |
| Reviewed kitchen | 87 | 0 |
| Private room assets | 279 | 0 |
| Reviewed outdoor rooms | 78 | 0 |
| Primary bathroom assets | 71 | 0 |
| Powder rooms | 95 | 0 |
| Closet assets | 57 | 0 |
| Bathroom integration | 153 | 0 |
| Bathroom exterior context | 17 | 0 |
| Room presentation | 196 | 0 |
| Home experience | 32 | 0 |
| **Distinct checks** | **2,404** | **0** |
| Slow-frame curtain repeat | 70 | 0 |

The final session log is `/tmp/home-09-gate-final.log`; the retained [machine-readable record](validation/home-09-checks.json) records suite totals. Previous stages remain in Git history rather than being relabeled as this result.

## New geometry, circulation and lighting checks

The primary bathroom suite checks real hollow basin/seat geometry, source footprint replacement, PBR maps and normal data, the shower entry with rays and a 44 cm capsule, glass collision, mirror plane, light power and room visibility. The powder-room suite checks both actual fittings, exact doorway preservation, UVs/mipmaps, holes and component collisions. Closet checks include exact original attributes on the doorway/bedroom partition, bounds and aisle clearance, independent finishes, preserved bedroom lights and a real click on the new strip.

The whole-app bathroom integration checks the actual walking capsule across fifteen points through the new opening and twelve points along the wardrobe aisle. It also checks the retained lintel/jambs, transparent glass versus solid tray, saved light choices and automatic minima respecting explicit Off. The general room suite confirms supported, clear Walk entry in all thirteen destinations; that is not a claim that every path in the house was traversed.

The corrected patio asset preserves the original raw external geometry and attributes while clipping only vegetation inside the bathroom wall. Its test exposed a meaningful import detail: compressed stem vertices use a Z quantization grid dependent on the changed bounds. The measured maximum Z difference is 9.54 micrometers, below the computed single-cell bound of 10.33 micrometers; X/Y are exact. The final test compares the actual vertex/index arrays, preserving triangle multiplicity and permitting only that calculated Z bound. Raw GLBs, foliage and the untouched ground surface keep exact comparisons. See [context evidence](bathrooms/CONTEXT.md).

## Mirrors and visual evidence

Three optical faces bind to real authored meshes. Tests place the viewer at multiple off-axis positions, check the reflected eye, near clipping and corner projection within one pixel, and verify the fixed 640-pixel buffer budget. At continuous 120 Hz camera input, scheduling stays within fifteen reflection updates per second. A settled view stops; returning from the background, lighting changes, undo/redo and cancelled placement refresh it. Cutaway collision does not falsely occlude a visible mirror, and the optical layer is excluded from the reflection camera to prevent recursion.

Five final room views in [the bathroom/closet gallery](bathrooms/README.md) were captured from the production app at 1440 × 900 using Forward+ and software Vulkan. A second primary-bath image also rendered without errors with GL Compatibility, checking the fallback shader and color-encoding branch. The actual [capture records](bathrooms/capture-record.json) include renderer, active mirror and frame counters. These are appearance checks, not GPU performance results; a reflection refresh adds a scene pass and frame counters depend on whether that pass is active.

The old whole-room reflection probe stays disabled. Sky reflections remain, and authored geometry keeps actual maps, mipmaps and distance LODs. The 62 fixture identities include the new primary mirror and closet strip. New lamps add no shadow maps; explicit Off disables both light and emitter.

## Existing behavior retained

The complete gate also covers dispatched pointer gestures, drag thresholds, UI/modal/focus guards, zoom/trackpad routes, movement, fullscreen preferences, independent recoloring and reset, per-light power, reversible curtains, TV/soundbar synchronization, saved layout validation, import/export and undo/redo. Old version-1 layouts retain all twenty-seven movable identities and thirteen room definitions. Real audio/video playback and automatic cross-Mac layout synchronization are not implemented.

## Delivery checks

The updater transaction suite passed **14 tests** (`/tmp/home-09-updater.log`). Package failure/preservation checks passed **6 tests** (`/tmp/home-09-package-tests.log`). The universal export passed verification of the current ZIP, bundle identity/version, arm64 and x86_64 executable, icon and executable permissions. The complete app also built successfully from its actual exported PCK in an empty directory. The source package separately checks its bundle SHA and Git ancestry, requiring a clean existing main and a safe fast-forward; it never resets, stashes, force-pushes or creates a second source tree.

Export evidence is in `/tmp/home-09-export.log`. Native macOS signature verification runs in the release workflow, while Metal/Retina appearance, sustained FPS, heat and the installed app's first automatic update remain pending.


## Universal application artifact

- File: `Home-macOS.zip`
- Version: **0.9.0**
- Bundle ID: `work.lucascruz.home`
- Architectures: **arm64 and x86_64**
- Size: **211,248,765 bytes**
- SHA-256: `3e78dcc11d20a1f67d5e2ff7242ebdd89a6e37fe820a8d1f9ede8b049b2be62f`
- Exported runtime: **verified**, including the new bathroom/closet resources and mirror shader.

The GitHub connection again rejected a real source blob write with **403 Resource not accessible by integration**. The observed remote main remains `742385bf5b2ec81d545099795e9ac049aef2cabb`; current source is delivered in the incremental update package. Publishing a commit or producing this ZIP does not establish that a GitHub release has completed or either installed Mac app has updated.
