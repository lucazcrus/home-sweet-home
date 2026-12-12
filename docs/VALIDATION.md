# Home 0.10 — validation and release evidence

Date: December 12, 2026. Source **0.10.0**, engine **Godot 4.7.2.stable.official.ed1daf0bf**. The complete engine gate ran on Linux against the production house. Native Metal appearance, physical trackpad feel, sustained Mac performance and installation/update behavior remain separate acceptance checks.

## Complete engine gate

`bash tools/validate-godot.sh` completed with exit zero, **2,647 distinct checks in 27 suites**, plus **70 repeated curtain checks at one simulated frame per second**. There were no logged script/engine errors or test failures. The gate also imports the production resources and checks startup.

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
| Home device integration | 60 | 0 |
| Home navigation | 44 | 0 |
| HUD | 48 | 0 |
| Window UI scale | 44 | 0 |
| GRAPHICS PREFERENCES | 54 | 0 |
| Home performance recorder | 53 | 0 |
| Reviewed living assets | 429 | 0 |
| Reviewed kitchen | 87 | 0 |
| Private room assets | 279 | 0 |
| Reviewed outdoor rooms | 78 | 0 |
| Primary bathroom assets | 71 | 0 |
| Powder rooms | 95 | 0 |
| Closet assets | 57 | 0 |
| Bathroom integration | 185 | 0 |
| Bathroom exterior context | 17 | 0 |
| Vanity mirror | 25 | 0 |
| Room presentation | 196 | 0 |
| Home experience | 36 | 0 |
| **Distinct checks** | **2647** | **0** |
| Slow-frame curtain repeat | 70 | 0 |

The retained [machine-readable record](validation/home-010-checks.json) includes the exact results and package identity. The session log is `/tmp/home-010-gate.log`. Previous results remain in Git history and their dated records.

## Changes exercised

**Navigation:** actual dispatched pointer/keyboard events verify the six-pixel camera drag threshold, horizontal trackpad movement, Plan orientation, smooth Walk zoom, focus/modal guards and physical walking. New tests reproduced failures before their fixes. Control, Command/Meta and Option/Alt are each tested for plain-shortcut and device-click suppression.

**UI scale:** the new suite uses the production CanvasItems/Expand configuration, rather than disabling stretch in an isolated HUD. It checks the real transforms and physical-coordinate clicks at 1000 × 680, 1440 × 900, 2880 × 1800 and a wide compact window. Compact labels no longer shrink below their authored 13-pixel size; larger windows preserve the previous scaling. The doubled-size test is not native Retina validation.

**Graphics profiles:** real root-viewport scale, antialiasing, LOD and mirror limits change without altering layout state, lighting exposure, UI size or collision geometry. Missing/invalid preferences, atomic writes, write failure and no-save behavior are checked. Background transitions restore Quiet's 30 FPS cap correctly. Four mirror faces still share one render target.

**Recorder:** deterministic statistics and real SceneTree callbacks verify FPS, percentiles, a genuine 85 ms stall despite a supplied 1 ms delta, bounded live history, context segments, warmup, modal/focus pauses, cancellation, absent metrics, JSON and limited metadata. These tests validate measurement behavior; their synthetic intervals are not house performance results. [Recorder semantics](PERFORMANCE-RECORDER.md) explain engine counters, the fixed 33.33 ms threshold and unavailable metrics.

**Vanity mirror:** the original oval retains all 48 triangles and its real silhouette. Exact mesh selection leaves the nearby vase/foliage materials alone. The expanded integration suite checks off-axis projection, clipping, occlusion and cadence for all four faces. The source GLBs remain unchanged in this task.

## Actual rendering evidence

[Presentation captures](experience/README.md) include the bedroom's real oval reflection in Detailed, its Quiet tradeoff, the 1000 × 680 graphics panel in Balanced, and a GL Compatibility fallback. These use actual Godot scenes with software Vulkan/OpenGL on Linux. The UI explicitly labels software-rendered timing as unsuitable for a Mac benchmark. Quality scales and reflection limits are recorded where available in the [capture metadata](experience/capture-record.json).

The reviewed lighting baseline, authored maps, separate object tints and physical geometry were preserved. Quiet deliberately omits screen-space ambient occlusion. Reflection imagery, shader differences and primitive counters vary with renderer, LOD and whether a reflection pass refreshes; no measured native FPS improvement is claimed.

## Delivery verification

The updater transaction suite passed **14 tests**; package failure/preservation tests passed **6 tests**. The universal app was exported, checked for bundle identity/version, Apple Silicon/Intel architecture, icon and executable permissions. Its actual PCK started in an empty directory and built the world, with graphics and recorder services present and default recording disabled. Session logs: `/tmp/home-010-updater.log`, `/tmp/home-010-package-tests.log`, `/tmp/home-010-export.log`.

| Artifact property | Verified value |
| --- | --- |
| Application | Home 0.10.0 |
| Bundle ID | work.lucascruz.home |
| Architectures | arm64, x86_64 |
| ZIP bytes | 211,271,273 |
| SHA-256 | `ab731977bfefdc4b60817235798290c7ee750068766d21d1e3b83a47d82820ec` |
| Packaged startup | Passed outside the source checkout |
| Native Mac signature/Metal/thermal acceptance | Pending a successful native workflow and device review |

The incremental source installer uses the existing repository and normal Git credentials on the Mac, checks bundle integrity/ancestry, and requires a clean safe fast-forward. It does not reset, stash, force-push or create another source tree.

## Publication finding

GitHub main was confirmed at **64fa4596de5caff938ec403be0677353f89d8225**, so the 0.8/0.9 source did reach the remote. However, [run 48988417754](https://github.com/lucazcrus/home-sweet-home/actions/runs/48988417754) failed on macos-15 in the Experience test: Control + 3 activated the unmodified Edit shortcut. Export, signature verification and publication were then skipped. `is_command_or_control_pressed()` means Command on macOS and Control elsewhere; it was incorrectly being used to exclude *both* keys. Version 0.10 fixes the explicit modifier guards and extends the regressions. The gate remains intact.

The latest published release observed in this round was **v0.4.1**. A fresh actual source-blob write through the GitHub connection again returned **403 Resource not accessible by integration**. This session's publication remains pending, with the source update package available for the Mac's existing Git access. Creating this ZIP or correcting the gate does not establish that a new CI run or either installed Mac app has updated.
