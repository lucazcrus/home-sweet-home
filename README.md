# Home

A personal, native 3D home app for Lucas and Fernanda. **One project, one entry point: `project.godot` at the repository root.** The active application is Godot; the previous React/Three.js app is retained in Git history rather than maintained as another application.

**Current app: 0.3.0 · Tested engine: Godot 4.7.2 Standard · Language: GDScript.** macOS is the target. iPad and iPhone are deferred. See [STATUS.md](STATUS.md) for the current work and remaining tasks.

## Run

The exported `Home.app` runs without installing development tools. The universal package contains Apple Silicon and Intel executables. Its declared minimum versions are macOS 13 for Apple Silicon and macOS 11 for Intel. This personal build uses an ad-hoc signature and is not Apple notarized. If macOS blocks the first launch, use its normal Privacy & Security → Open Anyway flow after attempting to open it.

For development, install [Godot 4.7.2 Standard](https://godotengine.org/download/archive/4.7.2-stable/), import the root `project.godot`, and press F5. `tools/run-home-macos.command` also launches it. No npm installation or web server is needed.

## Update the existing project on a Mac

The delivery ZIP includes `Atualizar-projeto-no-Mac.command`, `Home-source.bundle` and its checksum. Open the command and choose the **existing** `home-sweet-home` repository folder. It verifies the repository identity, bundle integrity, clean working tree and compatible history before applying a fast-forward update to `main`; it then uses the Mac's existing Git authentication to push `main` to GitHub. It never forces a push or overwrites divergent local work.

If changes or divergent commits are detected, the updater stops with an explanation. Save/reconcile those changes before retrying. The exported app can be used independently of the source update. This session cannot directly write to the Mac's Finder folders.

## Controls

| Action | Mouse / keyboard |
| --- | --- |
| Orbit | Drag an empty area with the left button, or right-drag |
| Pan | Hold Space and drag; middle mouse also works |
| Zoom | Wheel, trackpad pinch, +/- keys or the visible +/- controls |
| Trackpad pan | Two-finger pan gesture |
| Select and move | Click a visible furniture object and drag |
| Snap movement | Hold Shift for 10 cm increments |
| Cancel an unfinished edit | Escape |
| Rotate | Inspector ±15°, or R; Shift + R turns 90° |
| Focus | F, or Focus object |
| Walkthrough | Click Walk or press 2, then WASD/arrows; drag to look; Shift walks faster. Press 1 to return to overview |
| Undo / redo | Cmd + Z / Cmd + Shift + Z |
| Save | Cmd + S; completed edits also autosave |
| Performance | Stats or F3 |

The interface also provides room isolation, overview/floor-plan/front/pool cameras, roof and wall controls, day/night, the office door and a living-room curtain slider. Curtains can stop at any opening and reverse without snapping. One slider gesture creates one undo command.

## Current living room

Seven stable furniture IDs now use six authored GLBs: a cushioned L sofa, two barrel armchairs, oak coffee and side tables, a woven rug and a mushroom lamp. The sofa includes piping, accent cushions and a shaped throw; the rug includes bound edges and fringe. Existing object positions and floor pivots remain compatible with saved layouts.

The seven instances use **47,400 triangles** and 18 material surfaces. The curtains add **7,692 triangles** across three meshes. These are asset counts, not measured renderer draw-call or FPS results. Curtain motion changes a shader parameter; no cloth simulation runs continuously.

Mipmapped albedo, normal and roughness maps provide meter-scale linen, wood, rug, plaster and stone detail. Materials remain independently tintable. Textile rim response approximates soft fibre highlights; individual sofa hairs are not modeled. Two existing abstract prints have been restored from their original vector construction. Native lighting uses a sun, ambient sky, a shadowed living-room pendant and a warm bulb that follows the movable lamp.

## Layouts on two Macs

Each Mac saves independently. Use **Export** and **Open layout** to transfer furniture positions, rotations, colors, curtain opening, day/night and office-door state. Automatic synchronization is not implemented.

The current file is `user://home-layout.json`; the previous successful save is `home-layout.json.bak`. On macOS the directory is `~/Library/Application Support/HomeSweetHome/`. Saving validates the complete layout, writes a temporary file, preserves the prior file and replaces the destination. Invalid inputs leave the current scene and saved file unchanged.

The format remains `home-godot-layout` version 1. Earlier native layouts without `environment` still load with defaults: curtains 72% open, daytime and closed office door. Private browser `localStorage` and old web `home-studio.json` layouts are not automatically imported; their data is not deleted by this app.

## Project structure

| Location | Responsibility |
| --- | --- |
| `project.godot`, `scenes/main.tscn` | Single application entry point |
| `scripts/main.gd` | Scene/UI coordination, edit history and persistence |
| `scripts/world/` | Architecture, room visibility and scene assembly |
| `scripts/objects/` | Stable object identity, picking, collision and tint |
| `scripts/camera/` | Desktop camera and collision-aware walking |
| `scripts/living/` | Material detail and animated curtains |
| `scripts/storage/` | Versioned layout validation and atomic save |
| `scripts/ui/` | English desktop controls and diagnostics |
| `data/home_source.json` | House dimensions and stable source layout |
| `data/living_assets.json` | Authored living assets, collision parts and budgets |
| `assets/living/`, `assets/materials/` | Current room assets and PBR maps |
| `assets/legacy/` | Still-used geometry for the rest of the same home |
| `tests/` | Real-engine regression suites |
| `tools/` | Build, validation, regeneration and safe Mac updating |

The initial dimensions derive from commit `d37203e6bf5e8b4295339b522619437f94d8b86a`; their photographic estimates are documented in [MEASUREMENTS.md](docs/MEASUREMENTS.md). Godot uses meters with Y up. Original coordinates map `(x,y,z)` to `(x,z,y)`, furniture starts at the 0.055 m floor offset, and source yaw is negated once.

## Rebuild artwork

Committed GLBs and PNGs are ready to use. To regenerate them:

```bash
blender --background --factory-startup --python tools/blender/build_living_room.py
blender --background --factory-startup --python tools/blender/create_pipeline_fixture.py
python3 tools/generate_materials.py
```

The texture generator needs NumPy and Pillow. Neither Python nor Blender is required to run or export the committed project. [ASSET_PIPELINE.md](docs/ASSET_PIPELINE.md) describes scale, material and animation conventions. A Blender/Cycles reference render can be made with `tools/blender/render_living_room.py`; it is not a screenshot of the Godot renderer.

## Validate and export

```bash
export GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot
bash tools/validate-godot.sh
# Install matching 4.7.2 export templates through Godot first.
bash tools/export-home-macos.sh
```

The validator checks import errors, 64 foundation assertions, 67 main-app assertions, 36 curtain assertions, 112 living-room assertions and app startup: **279 assertions total**. Tests never overwrite a personal layout. The export script creates `builds/Home-macOS.zip`, includes Portuguese instructions and engine notices, and adds the optional verified source-update bundle when prepared. Build products and Godot's import cache are ignored by Git.

Forward+ with Metal is configured for macOS with supported fallback drivers. Stats reports the renderer actually in use. The game is capped at 60 FPS in the foreground and 15 FPS when unfocused; a cap is not a performance measurement.

## Validation boundary

Automated checks ran through Godot on Linux. Blender previews verify actual asset geometry, framing and materials using a different renderer. Native launch, Metal appearance, frame rate, frame pacing, heat and mouse/trackpad feel still need verification on both Macs. The next task is that hardware review, followed by targeted visual and performance adjustments using the observed results.

## macOS Dock icon and updates

The definitive icon is in `assets/branding/home-icon.icns` and is configured in both Godot and the macOS export preset. Use the bundled `Install-Home.command` once to install the same `~/Applications/Home.app`, retain a stable Dock identity, and enable periodic update checks. See [docs/AUTO_UPDATES.md](docs/AUTO_UPDATES.md) for release instructions and limitations. Updates require GitHub Releases; pushing commits alone does **not** publish an installable update.

## Unifying an advanced local branch with this Godot project

If your local `dev/living-room-blender` branch contains commit `7f52da2`,
**do not use the older fast-forward updater**: it targets a different history.
The one-time integration tool in `tools/migration/integrate_local_project.py`
merges the local branch and the current Godot history without throwing away
any commits. It preserves authored Blender assets, review screenshots, tooling
and exported GLB/audio resources in the **same** Godot project. The original
React/Swift code remains available at the preserved commit in Git; it is not
considered ported until its functionality is rebuilt. See
`docs/MIGRATION_AUDIT.md` after running the one-time integration.

The migration verifies a clean working tree, the existing repository origin,
the local backup commit, and the SHA-256 of the provided Git bundle. It uses
a temporary worktree and no force push/reset. Existing user layout data is not
touched. The optional push only succeeds if origin/main is a fast-forward.
