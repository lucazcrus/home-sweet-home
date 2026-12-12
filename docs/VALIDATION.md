# Home 0.12 — validation and release evidence

Date: December 12, 2026. Source **0.12.0**, engine **4.7.2.stable.official.ed1daf0bf**. Current checks use the production house on Linux. Lucas deferred the Mac performance sample; these results do not stand in for a native GPU, trackpad or thermal assessment.

## Complete engine gate

`bash tools/validate-godot.sh` passed **3,334 distinct checks in 33 suites**, plus **70 repeated curtain checks at one simulated frame per second**, for **3,404 executed checks**. Import and startup passed, with no test failure or logged script/engine error.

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
| Home fixtures | 64 | 0 |
| Home cabinet interactions | 112 | 0 |
| Environment integration | 114 | 0 |
| Reviewed living assets | 429 | 0 |
| Reviewed kitchen | 132 | 0 |
| Private room assets | 295 | 0 |
| Reviewed outdoor rooms | 78 | 0 |
| Primary bathroom assets | 92 | 0 |
| Powder rooms | 95 | 0 |
| Closet assets | 109 | 0 |
| Bathroom integration | 185 | 0 |
| Bathroom exterior context | 17 | 0 |
| Vanity mirror | 25 | 0 |
| Room presentation | 196 | 0 |
| Home experience | 36 | 0 |

The expanded suites validate the actual six drawer models and colliders, their exposed cavities, source-geometry preservation, independent clicks/history, current and proposed obstructions, simultaneous opening, interruption/reversal, room/background pauses and idle callbacks. The remaining room, navigation, lighting, weather and layout gates also pass.

## Package and updater gates

- `python3 tests/test_macos_updater.py`: **14 tests passed**.
- `python3 -m unittest discover -s tests -p 'test_release_package.py'`: **7 tests passed**.
- Python compilation of the capture and package-verification tools passed.
- `tools/export-home-macos.sh --validated` exported and verified the current universal ZIP after the completed engine gate.
- The exported PCK was started from an empty directory outside the checkout. It built every room, resolved nine fixture defaults, opened an actual island drawer and closet drawer to their authored poses, and bound the three exterior rain regions.

On Linux, updater and native-command failure-handling tests use process-local test doubles. They do not claim a native signature/architecture tool run for this exact build. The release workflow still requires actual macOS `codesign` and `lipo` checks before publication.

| Export field | Observed value |
| --- | --- |
| App version | `0.12.0` |
| Bundle identity | `work.lucascruz.home` |
| Executable architectures | Apple Silicon `arm64` and Intel `x86_64` |
| ZIP size | 216,496,480 bytes |
| SHA-256 | `bfafe51cbe2432263a80b3087bf90ef7470dd278bf9d7a298cd0ce7bc6559ee9` |
| Exported startup | Passed outside checkout, including authored drawer poses |
| Native signature check for this exact build | Pending macOS workflow |

## Actual captures

[Cabinetry captures and metadata](cabinetry/README.md) record the production kitchen and closet with their drawers open. Forward+ uses software Vulkan; the kitchen was also inspected in OpenGL Compatibility with Quiet and 75% 3D scale. No renderer script/engine errors were logged. The images show the actual scene geometry, materials and UI, with no image generation or retouching.

Rendering counters in those captures include surrounding architecture/context and any active passes; they are not FPS measurements. The resource increase is **6,036 imported triangles and eighteen material surfaces** across the kitchen and closet. No new lights or reflection buffers were added.

## GitHub and Mac delivery boundary

The remote main was reconfirmed at **e782c572206a28252aada313b2140e13e1a5b35f** (source 0.10), and the latest published release at **v0.4.1**. Native [run 48991619894](https://github.com/lucazcrus/home-sweet-home/actions/runs/48991619894) passed the earlier Godot gate, export, packaged startup and signature check, then failed because the executable path was after the `lipo -verify_arch` arguments. Local commit **0495937** fixes that order without removing native verification.

The actual connector write in the preceding delivery returned **HTTP 403 — Resource not accessible by integration**; terminal push also lacked authentication. A new 0.11/0.12 publication is not confirmed. Exporting a ZIP or committing local source does not update the GitHub release, the separate Finder project folder or either installed Mac application.

The cumulative source delivery advances the existing 0.10 checkout to this 0.12 source using a verified Git bundle and the Mac's own configured Git access. It retains one project and does not discard local changes. A successful push can trigger the unchanged release workflow. A completed release is what makes a build available to the app's automatic updater.

The full machine-readable record is [home-012-checks.json](validation/home-012-checks.json). Prior stage evidence remains in Git and the earlier versioned validation records.
