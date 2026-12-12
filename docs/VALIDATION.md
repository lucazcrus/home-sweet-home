# Home 0.11 — validation and release evidence

Date: December 12, 2026. Source **0.11.0**, engine **Godot 4.7.2.stable.official.ed1daf0bf**. Current validation and captures ran on Linux against the production house. Lucas deferred the personal Mac performance sample until later; no native-device benchmark is inferred here.

## Complete engine gate

`bash tools/validate-godot.sh` passed **3,056 distinct checks in 32 suites**, plus **70 repeated curtain checks at one simulated frame per second**, for **3,126 executed checks**. No test failure or logged script/engine error remained. Import and startup also completed.

| Suite | Checks | Failures |
| --- | ---: | ---: |
| FOUNDATION PASS | 64 | 0 |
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
| Atmosphere | 67 | 0 |
| Home weather | 83 | 0 |
| Vegetation | 113 | 0 |
| Home fixtures | 62 | 0 |
| Environment integration | 59 | 0 |
| Reviewed living assets | 429 | 0 |
| Reviewed kitchen | 87 | 0 |
| Private room assets | 283 | 0 |
| Reviewed outdoor rooms | 78 | 0 |
| Primary bathroom assets | 92 | 0 |
| Powder rooms | 95 | 0 |
| Closet assets | 57 | 0 |
| Bathroom integration | 185 | 0 |
| Bathroom exterior context | 17 | 0 |
| Vanity mirror | 25 | 0 |
| Room presentation | 196 | 0 |
| Home experience | 36 | 0 |
| **Distinct total** | **3056** | **0** |
| Slow-frame curtain repeat | 70 | 0 |

The [machine-readable record](validation/home-011-checks.json) contains these results and the exact exported package identity. Full session log: `/tmp/home-011-gate.log`. Previous validation evidence remains in Git history and earlier records.

## What the new tests establish

**Atmosphere — 67 checks.** All nine time/weather combinations drive real engine lights. Clear retains the prior sun, sky, exposure, ambient and automatic-light values. Cloudy and Rain soften direct lighting without overwriting manual On/Off choices, including a click during a transition, or re-enabling SSAO disabled by Quiet. The weather popup and the production 1000 × 680 UI fit are checked.

**Weather — 83 checks.** Three exterior volumes are tested against the room plan, interior and garage footprints, real architectural roofs and imported roof triangles. Tests cover all thirteen room/window contexts, 600/400/160-drop budgets, shared meshes, initial instance buffers, phase continuity, focus/visibility pauses, invalid input and immediate state changes. Headless Dummy does not read GPU instance buffers; deterministic seed generation is checked directly, and actual rendering is inspected separately.

**Vegetation — 113 checks.** Sixteen actual surfaces across four explicit collections receive bounded wind. Source meshes, independent PBR inputs, maps, linear vertex colors, normal detail, culling, shadows and unrelated surfaces are preserved. Unsupported material features stay on their original material. Cadence remains at most 30 phase updates per second; Quiet is static, hidden collections stop processing and backgrounding freezes phase. The pre-existing living-context assertion was updated to recognize only the real owned HomeVegetation material with its exact shader and linear-color contract; arbitrary ShaderMaterials do not bypass it.

**Physical fittings — 62 checks.** The authored shower leaf and lower drawer move with their component colliders. An actual CharacterBody capsule is blocked by the closed door and clears the reopened entrance. Tests cover smooth reversal, intermediate-path obstructions, large frame steps, a late entering obstacle, safe pause/resume and the real hollow drawer bottom. Faucet geometry remains within its original basin and under its separate 512-triangle/three-surface ceiling. Default/partial states, unknown IDs, focus and room pauses are exercised.

The restore preflight uses the proposed furniture transforms when loading a layout. It tests the whole sweep and target pose, including an unchanged open drawer, while retaining actual walker/blocker checks. Incoming obstructions reject before changing objects; incoming furniture that moves the old obstruction away can succeed. The box overlap calculation is independently compared with real engine shape queries for rotated, overlapping and separate poses.

**Production integration — 59 checks.** Actual dispatched clicks operate the three fitting targets while drags continue navigation. Weather selection, undo/redo, popups, report context, legacy layout defaults, new environment round trips and malformed input are checked through the real main scene. Obstructed imports and history operations preserve all furniture, weather, lighting/media and fixture state. Rejected Undo/Redo commands remain available. Separate import tests confirm the candidate-furniture behavior in main, not only in the controller.

**Reflected motion.** The atmosphere suite uses the real primary mirror's off-axis camera. Bounds inside the reflected frustum trigger refresh; bounds beyond near, far or side planes do not. Detailed/Balanced/Quiet retain the 15/12/8 Hz ceiling and one viewport. Background operation does not query the dynamic-bounds provider. AABB/frustum testing is conservative and may include motion occluded by another object; it is not fine occlusion testing.

Existing tests continue covering navigation, camera gestures, all rooms, material tint independence, fixtures, media, curtains, physics, compact/large UI, graphics preferences, local performance recording and layout storage.

## Actual rendering evidence

[Five retained application captures](environment/README.md) show rain in the winter garden, the weather panel at 1000 × 680, the opened lower drawer/faucet, the closed shower leaf, and the Compatibility/Quiet fallback. They use the actual Godot project with software Vulkan/OpenGL. All captures completed without logged shader/script errors; [metadata](environment/capture-record.json) records quality, state and observed counters.

The captures are not generated reference imagery. They verify the visible states that were inspected, not performance or animation smoothness on a physical Mac. The new animated vegetation retains the authored green colors and leaf detail in the inspected garden. Water is a small translucent effect, without fluid simulation or screen-space refraction. Local weather has no forecast, volumetric cloud, wet-surface or splash simulation.

## Package and updater verification

The updater suite passed **14 tests**, and package/export failure handling passed **7 tests**. The additional package regression exercises the native-command branch with test-process-only stand-ins on Linux, including filename-first `lipo` arguments, signature rejection and architecture rejection. The real Mac branch still calls `/usr/bin/codesign` and `/usr/bin/lipo`; no production gate was disabled.

`tools/export-home-macos.sh --validated` exported the universal app after the complete gate. The verifier checked the ZIP, icon, permissions, bundle identity, version and both Mach-O architectures. Its actual PCK then started from an empty directory, built the production world and bound the weather, vegetation and fitting controllers. It required the new split GLBs/shaders and activated all three exterior rain regions. The package replaced the previous local artifact only after these checks succeeded.

| Artifact property | Verified value |
| --- | --- |
| Application | Home 0.11.0 |
| Bundle ID | work.lucascruz.home |
| Architectures | arm64, x86_64 |
| ZIP bytes | 212,161,993 |
| SHA-256 | `5f2461fa5b5c75bc860441e5947c6b42c953f4211571d819147eb1fe95dd0c34` |
| Packaged startup | Passed outside the source checkout |
| Native checks for this exact new build | Pending the next macOS workflow |
| Mac appearance, sustained performance, Gatekeeper/Dock and first automatic update | Pending local acceptance |

Export log: `/tmp/home-011-export.log`. User layouts, window preferences and per-Mac quality remain outside Home.app. The source-delivery helper updates the existing repository with a safe fast-forward and ordinary Mac Git credentials; it does not create another source project or discard work.

## Publication evidence and remaining blocker

Remote `main` was confirmed at **e782c572206a28252aada313b2140e13e1a5b35f** (0.10). [Run 48991619894](https://github.com/lucazcrus/home-sweet-home/actions/runs/48991619894) passed the full engine gate on **macos-15**, native updater-plist validation, export, packaged startup and the real code-signature check. It then failed because the `lipo` filename appeared after `-verify_arch`, where Apple's tool interprets subsequent arguments as architecture names. Publication was skipped.

Local commit **0495937** corrects that order and adds the regression. The latest release observed remains **v0.4.1**. An actual Contents API write of the corrected existing export script returned **HTTP 403 — Resource not accessible by integration**. The CLI had no authenticated push session, and the available browser showed GitHub signed out. There is no confirmed new CI run or release for this source, and no claim that either installed Mac app or the Finder checkout changed.

The complete source update includes both the release correction and the environment work. A new successful native workflow and the first real same-app update remain the final publication/acceptance steps. The user chose to defer the personal 30-second performance sample; it should be used later to calibrate materials and budgets for each Mac.
