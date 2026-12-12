# Home — validation of fixed assets and object interactions

Date: December 12, 2026. Source series: **0.7**. Godot: **4.7.2.stable.official.ed1daf0bf**. These checks ran on Linux. Native macOS checks remain separate.

## Real-engine gate

`bash tools/validate-godot.sh` imports the actual project, runs fourteen suites, repeats curtain behavior at one simulated frame per second and checks application startup. Logged script/runtime errors fail the gate even if Godot returns zero.

| Suite | Checks | Failures |
| --- | ---: | ---: |
| Foundation: world, physics and persistence | 64 | 0 |
| Main application integration | 67 | 0 |
| Animated curtain | 70 | 0 |
| Living and dining integration | 135 | 0 |
| Architectural finishes and visibility | 183 | 0 |
| Window, exterior context and source colors | 33 | 0 |
| Fixed living assets, partitions and compound collision | 110 | 0 |
| Individual light power, visibility and reflection fallback | 63 | 0 |
| TV, soundbar, notes and existing backlight | 63 | 0 |
| Dispatched device gestures, occlusion, saving and history | 56 | 0 |
| Navigation and window preferences | 30 | 0 |
| HUD and pointer behavior | 35 | 0 |
| Reviewed materials, geometry and mipmaps | 429 | 0 |
| Complete-app input, lighting and editing | 32 | 0 |
| **Distinct suite checks** | **1,370** | **0** |
| Slow-frame curtain repeat | 70 | 0 |

Device tests dispatch actual pointer events through the running app, rather than calling only toggle functions. They verify release activation, drag thresholds, a drag returning to its starting pixel, modal/focus cancellation, visible occluders, hidden geometry, Edit selection, four fixed fixtures, moving curtain targets, TV power and undo/redo. Saved layouts preserve explicit light choices and media power. Invalid booleans and unknown light IDs reject an import before furniture moves.

Light tests register 58 real fixtures, verify geometric ownership and independence, ensure a dragged lamp carries its source, preserve manual intent during mood transitions, terminate repeated fades, release temporary geometry caches, and constrain fixture shadow maps to one. Media tests verify actual mesh dimensions, physical ray hits, synchronized fades, quick reversal, backlight material independence, notes with depth testing and stopped processing off/hidden/background. No audio, video or network playback is claimed.

## Fixed geometry and duplicate removal

Three reviewed fixed GLBs contain 106,972 triangles and 14 surfaces, with 22 simple cabinet collision shapes. The six original rack architecture entries are suppressed only by exact signatures. The TV panel remains intact.

The preserved static source has 31,900 triangles. Exact partitioning yields 2,460 residual triangles, 15,992 wall-detail triangles, 12,844 removed buffet/pendant triangles, 600 removed TV/soundbar triangles and four replaced print faces. Copied attributes are equal to the source, selections do not cross triangle boundaries, and regeneration was compared byte for byte. Wall frames and shelving follow hidden-wall views, while leaves retain color and have no blocking collider.

The visual review detected that the original TV and simplified 90 cm soundbar were still embedded in the static batch under a material named `oak`, with black vertex colors. They have been removed exactly, leaving the interactive TV and the 1.232 m detailed source soundbar. The existing backlight stays at its original pose with a dark passive material and restrained, synchronized emission.

## Forward+ reflection artifact and bounded fallback

Actual Forward+/Vulkan screenshots initially showed large black polygons and speckled regions across the TV, wall, lamp and floor. Compatibility rendered the same view without those artifacts. Physics rays confirmed there was no intervening media geometry at the affected pixels.

Controlled comparisons retained the same view and atmosphere. Disabling pendant shadows, zeroing new fixture radii, zeroing all light radii, disabling probe parallax or probe shadows, changing the low glass roughness to 0.10, and waiting 24 frames did not eliminate the problem. **Hiding only the local ReflectionProbe did.** CPU inspection found no non-finite values in the light parameters or 495 inspected materials.

Production therefore uses `home/rendering/local_reflections=false`. The local probe remains hidden, cannot be reactivated by room/preset changes and schedules no refreshes. Sky/environment reflections, direct lighting, soft shadows, SSAO, source geometry and authored materials remain enabled. The optional probe retains event-driven `UPDATE_ONCE` behavior for a future native investigation. A developer can reproduce it through `tools/capture-home.gd` with `--preview-local-reflections` without changing the saved project setting.

Related upstream investigations were consulted: [light-size artifacts](https://github.com/godotengine/godot/issues/120952), [reflection-probe specular artifacts](https://github.com/godotengine/godot/issues/116336), and [GGX roughness clamping](https://github.com/godotengine/godot/pull/125826). They informed the comparisons, but the results do **not** establish that any specific upstream defect is the internal cause here. The workaround is based on the observed application A/B, pending native verification.

## Current graphical review

| Capture | Scene | Draw calls | Primitives |
| --- | --- | ---: | ---: |
| [TV and soundbar on](living-room/review-media-on.png) | Isolated living; reviewed console, one soundbar, active notes | 157 | 604,164 |
| [Dining fixtures](living-room/review-dining.png) | Reviewed pendant/buffet with the adjacent house retained | 1,616 | 2,530,988 |

Both are actual 1440 × 900 Forward+/Vulkan software renders with the production fallback, captured eight frames after setup. Neither final log contains a script/shader error or the seven-texture shutdown warning seen in the probe-enabled diagnostic captures. This observation does not prove native GPU memory behavior.

Counts include renderer passes and depend on camera, backend, visible rooms and shadows. They are not authored asset counts or a Mac FPS benchmark. The whole-house dining view remains a concrete profiling target. Earlier day/edit captures belong to the preceding finishing pass and are retained as historical visual context.

## Updater and package

`python3 tests/test_macos_updater.py`: **14 tests passed**. Real shell/file transactions cover same-path replacement, preserved layouts, process guards, corrupt downloads, versions, rollback, interrupted swaps, locks and idempotent agent registration; native system commands are doubled only on Linux.

`python3 -m unittest discover -s tests -p 'test_release_package.py'`: **6 tests passed**. They include zero-exit Godot errors, incomplete packed startup, preservation of a previous package, canonical scripts and exclusion of source bundles from the app.

The exported package is **0.7.0**, bundle ID `work.lucascruz.home`, with the existing icon and universal arm64/x86_64 executable. The packaged PCK started and completed verification from an empty directory, without relying on checkout files. The exporter checks metadata, permissions, required resources, architectures and updater bytes before replacing the existing ZIP. Native signature/plist validation belongs to the macOS release workflow.

`Home-macOS.zip`: **118,051,644 bytes**. SHA-256: `2b59c084fdb678b201473f88c6aae7343cde18eb956e253680cde53f5e0c382d`.

The earlier slow-runner curtain failure remains repaired: deterministic stepping retains intermediate pose/reversal assertions, and the slow-frame suite passes. A source push produces an app update only after the entire workflow successfully publishes a new release.

## Acceptance requiring the Macs

Metal appearance, fullscreen Spaces, physical mouse/trackpad feel, Retina resolution, frame pacing, heat/memory and a real automatic update still require observation on Lucas's and Fernanda's Macs. The foreground target is 60 FPS and has not been measured on their devices here. Re-enabling local room reflections requires a verified fix and native review.

Actual media playback, Spotify, weather, other rooms' reviewed visual assets, full global illumination, individual textile hairs, complete keyboard/assistive access and automatic cross-Mac synchronization remain separate work.
