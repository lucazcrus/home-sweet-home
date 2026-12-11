# Home · Godot edition

The native, personal Home app for Lucas and Fernanda. This is the first migration milestone: the existing house, desktop navigation, editable furniture and a repeatable 3D asset pipeline. The living-room redesign is the next milestone.

**Tested engine: Godot 4.7.2 Standard, GDScript.** macOS is the current target. The original React/Three.js application remains at the repository root and still builds independently.

## Open the project

1. Install [Godot 4.7.2 Standard for macOS](https://godotengine.org/download/archive/4.7.2-stable/).
2. Import `godot/project.godot` in the Godot Project Manager. Allow the GLB assets to finish importing.
3. Press **F6** on `scenes/main.tscn`, or **F5** to run the project.

You can also open `tools/run-home-macos.command`. Set `GODOT_BIN` if the editor is installed elsewhere. Node and Blender are only needed when rebuilding source assets; neither is needed to open the committed Godot project or the exported app.

The exported `Home.app` runs on its own. The macOS preset includes both Apple Silicon and Intel architectures. The package declares macOS 13 or newer for Apple Silicon and macOS 11 or newer for Intel. Its built-in ad-hoc signature is for private local distribution; it is not Apple notarized. If macOS blocks the downloaded app, use the system's normal **Privacy & Security → Open Anyway** flow after attempting to open it. No system security settings need to be disabled.

## Controls

| Action | Mouse / keyboard |
| --- | --- |
| Orbit | Drag an empty area with the left mouse button, or right-drag |
| Pan | Hold Space and drag; middle mouse also works |
| Zoom | Mouse wheel or trackpad pinch |
| Trackpad pan | Two-finger pan gesture |
| Select furniture | Click a visible furniture object |
| Move furniture | Drag the selected object; occupied positions are rejected |
| Snap movement | Hold Shift during the drag for 10 cm increments |
| Cancel a move | Escape, before releasing the mouse |
| Rotate | Inspector ±15°, or R; Shift + R turns 90° |
| Focus | F, or Focus object in the inspector |
| Walkthrough | WASD or arrow keys; drag to look; Shift walks faster |
| Undo / redo | Cmd + Z / Cmd + Shift + Z |
| Save | Cmd + S; completed edits also autosave |
| Performance | Stats or F3 |

Room isolation, overview, floor plan, front and pool cameras, roof/wall visibility, Day/Night, and the animated office door are available in the interface. The walkthrough uses a collision capsule; the visible low-wall cut does not remove physical walls.

## Layouts on the two Macs

Each Mac saves independently. Use **Export** on one Mac and **Open layout** on the other to transfer furniture positions, rotations and material colours. Automatic network synchronization is not part of this milestone.

The local save is `user://home-layout.json`, with the previous successfully saved file at `user://home-layout.json.bak`. For this project, macOS resolves `user://` to `~/Library/Application Support/HomeSweetHome/`. Saves use a versioned schema, validate the whole file before applying it, and replace the saved file through a temporary file. Malformed files and unknown furniture identifiers leave the current scene unchanged.

The new layout format is `home-godot-layout` version 1. Browser `localStorage` is not read by the native app, and old web `home-studio.json` files are not silently interpreted as native layouts. The original web app retains those files and data. This milestone starts from the committed reference layout; any private browser edits need a separate explicit import bridge.

## What was migrated

- The original **182 architecture objects**, **27 furniture objects** and **13 rooms**.
- House dimensions, pool and winter-garden voids, room positions and the furniture layout.
- Existing kitchen, cars, façade, vegetation and fixed decoration geometry.
- The office door's real hinge, now exported with an `Open` animation.
- Named material slots on movable furniture, isolated from shared imported assets.
- English interface labels; stable source IDs remain unchanged.

The data bridge lives in `data/home_source.json`. Source units are meters. Architecture converts `(x, y, z)` into Godot `(x, z, y)`. Furniture uses a floor-level pivot and the legacy floor offset of 0.055 m. Source rotation is negated around Godot's Y axis, matching the old viewer.

## What changes visually in this foundation

The new scene preserves the current geometry and baseline PBR colours. Browser-specific canvas texture maps, custom light-volume shaders, water reflections and caustics were not carried into Godot. Lighting is a native foundation setup with a sun, ambient light and five warm night lights. These night lights are a visual approximation and do not model accurate light transport through every wall.

This milestone establishes the app structure and interactions. High quality cloth, close-up fibres, photorealistic materials, dynamic curtains and the redesigned living room belong to the next visual milestone. Structural dimensions inferred from the original photographs remain estimates, as documented in the existing `LEVANTAMENTO.md`.

## Project structure

| Location | Responsibility |
| --- | --- |
| `scenes/main.tscn` | Application entry point |
| `scripts/main.gd` | Scene/UI coordination and edit commands |
| `scripts/world/world_builder.gd` | House data, static geometry, room visibility and office door |
| `scripts/objects/home_object.gd` | Stable object identity, interaction shape and editable material slots |
| `scripts/camera/orbit_camera.gd` | Orbit, pan, zoom and collision-aware walkthrough |
| `scripts/storage/layout_store.gd` | Versioned validation and layout persistence |
| `scripts/ui/home_hud.gd` | Native desktop controls and diagnostics |
| `assets/legacy/` | Migrated GLBs, ready to replace incrementally |
| `assets/pipeline/` | Reproducible Blender import/animation fixture |
| `tests/test_foundation.gd` | Geometry, physics, animation and persistence checks |
| `tests/test_application.gd` | Real application input, history, layout and walking checks |

## Regenerate imported assets

From the repository root:

```bash
npm ci
node tools/migrate-home.mjs
blender --background --python tools/blender/create_pipeline_fixture.py
```

The bridge uses the existing Three.js model functions; it does not download third-party assets. The Blender fixture verifies dimensions, coordinate conversion, named PBR materials and an animated hinge. See [ASSET_PIPELINE.md](docs/ASSET_PIPELINE.md) for the production asset contract.

## Validate and export

```bash
# Set this only if `godot` is not already on PATH.
export GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot
bash tools/validate-godot.sh

# Install matching 4.7.2 export templates through Godot first.
bash tools/export-home-macos.sh
```

The export script creates `builds/Home-macOS.zip`, including Portuguese first-run instructions and engine/third-party notices outside the signed application. It uses the `zip` command available on macOS. The `.godot` cache, export credentials and build products are not committed. Exported games load packaged resources from `res://` and write only user data through `user://`.

Forward+ is the configured desktop renderer, with Metal on compatible Apple Silicon and Godot's supported fallbacks. The performance panel reports the renderer actually in use. Compatibility can be tested explicitly with `--rendering-method gl_compatibility`, with different visual quality.

## Validation boundaries and next step

The migration is checked through the real Godot engine: 64 foundation assertions cover imported geometry, physics, animation and persistence, and 67 application assertions cover actual input, history, layout transfer and walking. The original web app also retains its 27 passing tests. Headless Linux validation does not establish Mac GPU FPS, Metal appearance, temperature, or mouse/trackpad feel. Those require opening the app on each Mac.

The first Mac review should confirm house orientation and rooms, orbit/pan/zoom, a furniture drag and undo, an object colour change, the office door, save/reopen, and a Stats sample in both overview and inside the living room. That establishes a measured baseline before the living-room visual work begins.

iPad, iPhone, automatic synchronization and Home Assistant integration are deferred. No accounts, paid API or external service are required to run this build.
