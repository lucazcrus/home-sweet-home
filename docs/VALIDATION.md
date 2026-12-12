# Home — validation of the living-room finishing pass

Date: December 12, 2026. Source series: 0.6. Godot: **4.7.2.stable.official.ed1daf0bf**. Development checks ran on Linux; the release workflow performs the separate native macOS checks.

## Real-engine gate

`bash tools/validate-godot.sh` imports the project, runs the suites below, repeats the curtain regression at one simulated frame per second and checks startup. Logged script/runtime errors fail the gate even when Godot returns zero.

| Suite | Checks | Failures |
| --- | ---: | ---: |
| Foundation: world, physics and persistence | 64 | 0 |
| Main application integration | 67 | 0 |
| Animated curtain | 70 | 0 |
| Living and dining integration | 135 | 0 |
| Architectural finishes and visibility | 183 | 0 |
| Window, exterior context and source colors | 32 | 0 |
| Navigation and window preferences | 30 | 0 |
| HUD and pointer behavior | 35 | 0 |
| Reviewed materials, geometry, dining physics and mipmaps | 429 | 0 |
| Complete-app input, lighting and editing | 32 | 0 |
| **Distinct suite checks** | **1,077** | **0** |
| Slow-frame curtain repeat | 70 | 0 |

The real app dispatches input and steps physics to verify Explore versus furniture dragging, walking, zoom/pan, modal guards and Escape cancellation. Layouts retain their existing schema, IDs, poses, lighting presets, undo/redo and independent tint. Test sessions never configure a personal update agent or replace saves.

New checks cover the original glazing collider after visual changes, room/exterior switching, unchanged garden bounds, roof-dependent trim, source color restoration, feet/back/seat/table physical surfaces and their actual empty spaces. The standing living budget remains separate from dining. Inspection confirmed the eight reviewed GLBs use 320,756 instanced triangles and 75 surfaces, the curtain 15,972 / 3, and new architectural finishes 278 / 7.

## Release failure repaired

GitHub run [48925106056](https://github.com/lucazcrus/home-sweet-home/actions/runs/48925106056) passed Foundation and Application but failed the assertion that a moving curtain passes through an intermediate pose. A wall-clock timer could resume after the animation had finished on a slow runner. The workflow never reached export, signing or publication.

The test now pauses the real created Tween and advances it with `custom_step`, retaining midpoint, reversal, completion and signal assertions. The original failure was reproduced with `--fixed-fps 1`; the repaired suite passes at normal and slow timing. This is a deterministic test correction, not removal of a release gate.

## Graphical curtain check

`tests/test_curtains.gd` also ran through Xvfb with Godot Compatibility/OpenGL and llvmpipe: **73 checks, zero failures**. It compared all 51 real MultiMesh transforms at closed, half-open and open poses. No script or shader errors were logged. The virtual driver reports that it cannot change V-Sync.

## Updater and package tests

`python3 tests/test_macos_updater.py`: **14 tests passed**. Native macOS commands are doubled only on Linux; the real shell/file transactions test existing-path updates, preserved layouts, process guards, corrupt downloads, versions, rollback, interrupted swaps, locks and idempotent agent registration.

`python3 -m unittest discover -s tests -p 'test_release_package.py'`: **6 tests passed**. Cases include Godot logging an error while returning zero, incomplete packed startup, preservation of a prior package, canonical scripts and exclusion of Git bundles from the app package.

The release workflow separately runs the actual macOS plist generator, code-signature verification and universal-architecture verification. These Linux tests do not establish launchd scheduling, Gatekeeper or Dock behavior on the user's devices.

## Exported application

The completed, verified source export is **0.6.0**, with the existing bundle ID `work.lucascruz.home`, embedded icon and universal arm64/x86_64 executable. The packed application started successfully from an empty directory. CI assigns its increasing run number to the patch version before publication.

`Home-macOS.zip`: 110,372,178 bytes. SHA-256: `04bb7a0c57689b82ece45d2c312141a16bb4813dc051c64d6d6baae34faef89b`.

The exporter runs validation by default. Its `--validated` shortcut is used only after the complete gate succeeds in this checkout. Package validation checks ZIP structure, metadata, permissions, architectures and installer/updater bytes, then loads the exported PCK from an empty directory. It verifies the embedded updater SHA-256 and required resources and starts the application without relying on source-checkout files. Only a successful export replaces the existing output.

## Visual review

The review uses actual application screenshots. The first new window capture exposed white palms and joinery: source `COLOR_0` values were present, but the imported static material ignored them. Instance-owned material overrides now use those original linear colors; no vegetation or palettes were invented for the correction.

| Current capture | View | Draw calls | Primitives |
| --- | --- | ---: | ---: |
| [Living by day](living-room/review-day.png) | Isolated living, clean UI | 212 | 634,406 |
| [Dining in the evening](living-room/review-dining.png) | Whole-house context through the open kitchen/hall passage | 1,508 | 2,279,920 |
| [Night editing](living-room/review-forward-edit.png) | Inspector open, curtain at 45% | 296 | 641,398 |

All three are 1440 × 900 Forward+/Vulkan software renders, captured eight frames after probe refresh. The whole-house view makes substantially more geometry and shadow work visible than the isolated room. It identifies a concrete case for native profiling; it does not establish an acceptable whole-house frame rate.

The day view in Forward+ at 1440 × 900 recorded 212 draw calls and 634,406 primitives. These include visible geometry and renderer passes, depend on camera/backend/UI, and are not the authored asset budget or a Mac FPS measurement. The first software Vulkan capture exceeded its time limit; subsequent captures completed. No native speed conclusion is drawn from software rendering.

The Vulkan process reports seven texture RIDs at shutdown after saving its image, as in the preceding pass. This is retained as a native-profiling follow-up; a successful screenshot does not establish ongoing GPU memory behavior.

## Acceptance requiring the Macs

Metal appearance, fullscreen Spaces, physical mouse/trackpad feel, Retina resolution, frame pacing, heat/memory and a real automatic update still require observation on Lucas's and Fernanda's Macs. The foreground target remains 60 FPS and has not been measured on their devices here.

Reviewed rack, buffet and pendant replacements still require precise extraction of their old fixed geometry. Some legacy wall-mounted details remain visible with hidden walls until that separation. The other rooms' reviewed models, full global illumination, individual textile hairs, media/weather, complete accessibility and cross-Mac synchronization are not claimed as completed by this pass.
