# Home — validation of the fullscreen and living-room pass

Date: December 11, 2026. Source series: 0.5. Godot: **4.7.2.stable.official.ed1daf0bf**. The development checks below ran on Linux; macOS-specific checks run in the release workflow.

## Real-engine gate

`bash tools/validate-godot.sh` completed with exit 0. Import and startup completed without logged script/runtime errors.

| Suite | Checks | Failures |
| --- | ---: | ---: |
| Foundation: world, physics and persistence | 64 | 0 |
| Main application integration | 67 | 0 |
| Animated curtain | 36 | 0 |
| Living-room integration | 112 | 0 |
| Navigation and window preferences | 30 | 0 |
| HUD and pointer behavior | 35 | 0 |
| Reviewed materials, geometry and mipmaps | 178 | 0 |
| Complete-app input, lighting and editing | 32 | 0 |
| **Total** | **554** | **0** |

Actual `Input.parse_input_event` dispatch and physics steps verify Explore versus furniture dragging, walking with the full HUD, zoom/pan paths, focus/modal guards and Escape cancellation. Layout tests preserve version 1, independent tint, lighting presets, undo/redo and rejection of invalid input. The updater bootstrap is disabled during validation.

## Updater and package tests

`python3 tests/test_macos_updater.py`: **14 tests passed**. Native macOS commands are doubled only on Linux; real shell flow and file transactions exercise existing-path updates, preserved layouts, process guards, invalid packages, decimal versions, rollback, interrupted replacement, locks, plist escaping, one agent and downgrade prevention.

`python3 -m unittest discover -s tests -p 'test_release_package.py'`: **6 tests passed**. Failure cases include a Godot zero exit with a logged error, incomplete packed startup and preservation of the previous output. Canonical scripts are checked and Git bundles are excluded from the binary package.

The release workflow separately runs the real macOS plist generator, code-signature verification and universal-architecture verification. Linux doubles do not establish launchd scheduling, Gatekeeper behavior or Dock persistence on either user's Mac.

## Exported application

`bash tools/export-home-macos.sh builds/Home-macOS.zip --validated` completed with exit 0 after the full gate. The output is a universal arm64/x86_64 bundle with ID `work.lucascruz.home`, version 0.5.0 in this source export, and the embedded Mac icon.

The package verifier checked ZIP integrity, metadata, executable permissions, architectures and canonical installer/updater bytes. It then opened the exported PCK from an empty directory, verified the embedded updater's SHA-256 and required resources, and started the application successfully. This catches resources accidentally available only in the source checkout. CI replaces the patch version with the workflow run number before the same checks.

## Visual review

These are actual application captures, not Blender reconstructions:

- [Day, Explore](living-room/review-day.png) — 1440 × 900, Godot Compatibility / OpenGL software rendering.
- [Evening, contextual Edit inspector](living-room/review-edit-evening.png) — 1440 × 900, same renderer.
- [Day, contextual Edit inspector in Forward+](living-room/review-forward-edit.png) — 1440 × 900, Vulkan/llvmpipe software rendering, eight frames after the probe refresh.

The review led to reduced broad fabric mottling, mipmapped embedded textures, restrained normal-map strength, reduced direct-light energy, a narrower status message and an explicit custom-color action. It does not imply that every room reaches the reference clip's finish.

For this fixed Compatibility camera, Day recorded 334 draw calls and 402,892 primitives; Edit/Evening recorded 368 and 406,486. These counters include visible geometry and renderer passes, depend on the backend/camera, and are not the authored asset triangle budget or a Mac FPS measurement.

The final Forward+ Edit capture recorded 246 draw calls and 406,562 primitives. Its opening toward the exterior remains plain and bright; more detailed surroundings and remaining material refinement belong to the next visual pass. The software Vulkan process reported seven texture RIDs at shutdown, after successfully saving the image. This is recorded for follow-up during native profiling; the capture does not establish ongoing GPU memory behavior.

## Acceptance still requiring the Macs

Metal appearance, retina/fullscreen performance, frame pacing, physical input, window Spaces, heat/memory and a real automatic update still require observation on Lucas's and Fernanda's devices. The app targets 60 FPS in the foreground; this document does not claim that target has been measured on them. Cross-Mac layout synchronization, individual textile hairs, full global illumination and the full migration of other rooms/media/weather are not part of this completed pass.
