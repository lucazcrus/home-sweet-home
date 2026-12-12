# Home

A personal 3D home app for Lucas and Fernanda. **One project, one entry point: `project.godot` at the repository root.** Godot is the active application. The earlier React/Three.js/Swift work is preserved in Git history and its authored assets, not maintained as a second application.

**Current source: 0.12.0 · Engine: Godot 4.7.2 Standard · Language: GDScript.** macOS is the current target; iPad and iPhone are deferred. The reviewed kitchen, office, bedrooms, winter garden, garage, bathrooms and closet are integrated in this same house. Local weather, a subtle outdoor breeze, three primary-bathroom interactions and six independently opening island/closet drawers extend that same project. CI assigns an increasing patch number to each published build. See [STATUS.md](STATUS.md) for completed work, validation limits and remaining tasks.

## Open and update Home

Download the application from the [latest GitHub release](https://github.com/lucazcrus/home-sweet-home/releases/latest). The universal `Home.app` contains Apple Silicon and Intel executables and does not need Godot, Python or Blender installed. Its export declares macOS 13 for Apple Silicon and macOS 11 for Intel. This personal build has an ad-hoc signature and is not Apple notarized; macOS may require its normal Privacy & Security → Open Anyway flow at first launch.

The existing installation remains the application to keep in the Dock. Opening this build from `/Applications/Home.app` or `~/Applications/Home.app` configures a user update agent for that exact path. The optional `Install-Home.command` also preserves an existing installation. Updates check GitHub Releases every six hours, wait while Home is open, verify the downloaded package and replace the app at the same path. They retain bundle ID `work.lucascruz.home`, its icon and personal layouts. See [AUTO_UPDATES.md](docs/AUTO_UPDATES.md).

An older app without an update agent needs to receive and open a build with that agent once. Publishing a release does not prove that any particular Mac has downloaded it. Pushing source alone does not create a binary update: the release workflow must succeed. The latest confirmed remote `main`, `e782c57` (0.10), passed the native Godot gate and code-signature check in [run 48991619894](https://github.com/lucazcrus/home-sweet-home/actions/runs/48991619894), then stopped because the universal-architecture check passed arguments to `lipo` in the wrong order. Local commit `0495937` corrects that command. The connector's actual write attempt still returned HTTP 403, and the browser session is not signed in; neither that correction nor these 0.11–0.12 changes have a confirmed new publication. See [VALIDATION.md](docs/VALIDATION.md) for current packaging evidence.

## Develop in the existing repository

The advanced Mac work was integrated at `f285895`. GitHub `main` was last confirmed at `e782c57`; local source includes the release-check correction and this 0.11–0.12 work. The old one-time Git reconciliation is complete; this repository remains the single editable project. Do not replace the source folder with the application ZIP. App releases contain the executable and installer; this repository contains the editable project.

For development, install [Godot 4.7.2 Standard](https://godotengine.org/download/archive/4.7.2-stable/), import the root `project.godot` and press F5. `tools/run-home-macos.command` also launches it. No npm installation or web server is needed. A remote coding session does not directly update a separate Finder folder on the user's Mac.

## Controls

| Action | Control |
| --- | --- |
| Explore / Edit | Explicit controls at the top; `3` toggles Edit |
| Orbit | Drag the scene with the left button, or right-drag |
| Pan | Space + drag, middle-drag, sideways trackpad scroll, or WASD/arrows in the overview |
| Zoom | Mouse wheel, two-finger scroll, trackpad pinch, +/− keys or visible +/− buttons |
| Use lights | Short-click a lamp or visible light fixture to switch it on/off |
| TV and soundbar | Click either device to switch both together; notes indicate the on-state |
| Open / close curtains | Click the fabric; use Room settings for intermediate positions |
| Choose weather | Room settings → Weather → Clear, Cloudy or Rain; independent of Day/Evening/Night |
| Open cabinetry | Click one of the three central island drawer fronts or one of the three closet drawers |
| Use the primary bathroom | Click the shower door, lower vanity drawer or basin faucet |
| Select and move furniture | Choose Edit, then click and drag the object |
| Snap movement | Hold Shift for 10 cm increments |
| Cancel an unfinished edit | Escape; the next Escape can dismiss its panel |
| Rotate furniture | Inspector ±15°, or R; Shift + R turns 90° |
| Focus | F or the frame control |
| Walk | Walk or `2`, then WASD/arrows; drag to look; Shift walks faster |
| Return to overview | 3D or `1` |
| Undo / redo | Cmd + Z / Cmd + Shift + Z |
| Save / open / export layout | Cmd + S / Cmd + O / Cmd + Shift + S |
| Fullscreen | Presentation control, Ctrl + Cmd + F or F11 |
| Hide / show interface | Tab; a visible button also restores the controls |
| Help / graphics and performance | F1 / F3 |

Home opens in normal fullscreen on a fresh installation and remembers subsequent window/fullscreen preferences. Explore operates the camera without grabbing furniture. Edit reveals a contextual inspector for position, rotation and color. Walk exits furniture editing. Visible UI panels block scene gestures only in their occupied area; dialogs suspend scene input.

A short click operates a visible light, TV/soundbar, curtain or supported bathroom/kitchen/closet fitting in Explore, Edit and Walk. A drag continues to navigate or move furniture; it never switches a device, even if it returns to its starting pixel. A small pointer hint explains the available action. Real visible walls and furniture block actions behind them. Room settings contains curtain opening, weather, walls, roof and the office door. Curtains can stop at intermediate positions and reverse without snapping; one slider gesture creates one undo entry. Day, Evening and Night change time-of-day lighting, while Clear, Cloudy and Rain choose the local weather separately. Diagnostics begin hidden. The interface is built in Godot with system fonts, restrained colors and macOS-style grouping; it is not an AppKit or Liquid Glass implementation. [UX.md](docs/UX.md) documents the design decisions and remaining usability checks.

## Interactive cabinetry

The three central kitchen-island drawers open 34 cm toward the aisle; the three closet drawers open 28 cm. Their original fronts and pulls remain in the same closed poses. The opened parts expose modeled hollow interiors, with physical bottoms, sides and backs, instead of solid placeholder blocks. Each drawer has its own saved boolean state, pointer hint and reversible eased motion. Short clicks work in Explore, Edit and Walk; drags remain navigation/editing. Full path checks protect the person, movable furniture and the other moving fixture parts. Background or hidden-room motion pauses, and settled drawers do not schedule animation callbacks. The other island fronts and appliances remain fixed in this pass. See [cabinetry/README.md](docs/cabinetry/README.md).

## Reviewed rooms

Six further rooms now load the project's reviewed assets. Geometry replacements retain the original house plan, room IDs, movable furniture IDs and saved layouts. Older overlapping batches are removed before the replacements are added.

| Room | Active work |
| --- | --- |
| Kitchen | Oak cabinetry, mineral worktops, detailed appliances, sink and three shared oak-and-linen stools; the real sink opening and island knee recess remain clear |
| Primary bedroom | Upholstered bed, layered bedding, paired nightstands and opal lamps, and the continuous headboard; existing rug, stool and surrounding context are retained |
| Guest bedroom | Reviewed oak bed, bedding and nightstand at the original positions |
| Office | Double desk, two ergonomic chairs, rug, sage cabinet, shelves and decor; the reviewed hidden door keeps its original hinge and animation |
| Winter garden | Detailed planting, tree, stone wall, stepping stones and gravel; original paths and two existing fixture identities remain |
| Garage | Complete Tiggo and Volvo models with original parking positions and a clear central aisle |

The primary bathroom and both powder rooms have authored hollow basins and toilets, rounded cabinetry and stone, taps, framed mirrors and modeled fittings. The primary shower retains its footprint and includes thin glass, hardware, drain and a hinged door that starts in its original open position. The closet has north-wall joinery, modeled clothing/hangers/boxes and a switchable warm strip. The bathroom's formerly sealed east partition now has a 0.78 m passage. These additions and the primary WC are documented design decisions, not newly recovered measurements. The hallway, primary bedroom rug/stool and other retained context remain explicitly distinguished from reviewed models.

Four actual planar mirrors, including the original bedroom vanity oval, share one render target, with a maximum 640-pixel edge and fifteen refreshes per second during motion/transitions in Detailed. Balanced and Quiet use lower explicit budgets. The oval retains its actual 48-triangle silhouette; its vase and foliage keep their original materials. A stationary mirror also refreshes when the bounds of moving rain, vegetation or an interactive fixture intersect its reflected camera view. This conservative frustum check can include motion hidden behind another object; it is not a complete occlusion test. When the view settles and no such motion or transition remains, the image stays cached. Hidden or background mirrors issue no render requests. No recursive mirror render or CPU image readback occurs. The separate whole-room cubemap probe remains disabled. [Bathroom/closet details and captures](docs/bathrooms/README.md) record resource budgets, optical/physical rules and the remaining native review.

The room manifests record measured bounds, provenance, collision and resource budgets. Materials keep authored PBR maps and directional UVs; repeated furniture shares geometry while colors and power states stay independent. Fine gravel and foliage have no per-piece physics. Details are in [kitchen/QUALITY.md](docs/kitchen/QUALITY.md), [private-rooms/QUALITY.md](docs/private-rooms/QUALITY.md) and [outdoors/QUALITY.md](docs/outdoors/QUALITY.md).

Room isolation retains the existing courtyard or garden visible through its windows: kitchen, primary bedroom and bathroom keep courtyard context; office, guest bedroom and hallway keep the winter garden. Six bounded daylight fills at the original openings use no additional shadow maps and remain independent of the living-room curtain. Architectural glazing keeps its physical collider while transmitting direct sun. All thirteen rooms passed supported walking-entry and capsule-clearance checks; this does not establish that every walking route has been exercised.

Integration is complete for these room assets. The black sampling artifacts on kitchen glass, the cooktop and car paint are resolved in the inspected engine captures. The correction keeps anisotropic filtering for actual albedo maps and uses ordinary mipmapped filtering for scalar-only finishes; original colors, opacity, roughness and metal response remain intact. Native Mac appearance and sustained performance remain pending, as requested after this room round.

[Six production room captures](docs/rooms/README.md) show the integrated house using Forward+ with software Vulkan at 1440 × 900. They preserve the production geometry, materials and lighting and are not Mac performance benchmarks.

## Living room and interactions

Fourteen stable furniture IDs use eight GLBs prepared from the original reviewed living-room export: sofa, two leather chairs, coffee and side tables, rug, lamp, dining table and six dining chairs. Repeated chairs share geometry while retaining independent colors. The assets retain modeled seams, upholstery, directional wood grain, leather details, books, pottery and rug edges. Positions, floor pivots and saved layouts remain compatible.

The standing living budget remains **245,840 triangles / 35 surfaces**, below its original 260,000 / 40 limits. Dining has a separate **74,916 triangles / 40 surfaces** budget, below 80,000 triangles. Curtains add **15,972 triangles / 3 surfaces** and architectural finishes **278 triangles / 7 surfaces**. Imported meshes generate distance LODs; embedded material textures receive mipmaps once during import. These are resource counts, not a measured Mac frame rate. Tinting preserves wood, metal and decorative accents where appropriate. Fine fabric detail uses textures and a restrained sheen; individual sofa hairs are not simulated.

The existing room now has porcelain joints at their original 0.90 m spacing, slim skirting, a perimeter window frame and ceiling joints that follow cutaway visibility. The clear pane retains its original physical collider. The room view preserves the real front garden, path and sill; static GLB vertex colors are restored so foliage and wood no longer render white. Curtains fit the existing recess behind the lintel, finish 20 mm above the floor and retain clearance from the original furniture. Their track and carriers share a single instanced mesh.

The lighting controller balances daylight, local window fill and warm interior lights. It connects **62 authored fixtures** to their actual visible geometry, including all three movable lamps; absent source fixtures do not create phantom buttons. Explicit On/Off choices survive Day/Evening/Night changes. The windowless powder rooms and closet retain a gentle automatic light during Day; explicit Off still disables the light and emitter. Only the dining pendant adds a local fixture shadow map; other fixture lights have short ranges and no shadow maps. Hidden cutaway walls/roofs retain their full shadow envelope, and local curtain opening affects only its own window fill. The movable table lamp carries its own light. Sky/environment reflections remain enabled. Local room-probe reflections are temporarily disabled in the production configuration after repeatable Forward+ artifacts; direct lighting, soft shadows and material detail remain active. The prepared probe still supports event-driven caching for later native evaluation, through the development setting `home/rendering/local_reflections`. This is an artistic real-time approximation, not a physical lighting simulation or full global illumination. See [living-room/QUALITY.md](docs/living-room/QUALITY.md) for provenance, budgets and limitations.

The TV console, dining buffet and pendant now use the reviewed source models: **106,972 triangles / 14 surfaces**. Their old geometry is removed precisely, preserving the TV panel and positions. Twenty-two simple cabinet collision shapes preserve the openings. Existing wall frames, shelves, books and plants are separated from the old batch so they follow hidden-wall views; source colors and leaf behavior remain intact.

The original soundbar and a TV with the original dimensions are restored. One power state fades the screen, soundbar indicator and existing TV backlight together. Three small depth-tested music notes animate above the soundbar. The ambient screen is generated locally; this does not play music, video or Spotify. The visual media set uses **3,260 triangles**, up to **9 surfaces**, no additional Light3D and no network access. Its animation stops when switched off, hidden or in the background.

The reviewed room models are active alongside this living-room work. Real media playback and the remaining browser-only integrations are still separate tasks.

## Local weather and outdoor movement

**Room settings → Weather** offers **Clear**, **Cloudy** and **Rain**, independently of Day, Evening and Night. Clear preserves the reviewed lighting baseline. Cloudy and Rain soften direct sun and adjust the sky and window fill without changing the chosen time of day or a lamp's explicit On/Off state. These are local visual choices; Home does not fetch a forecast or use the Mac's location.

Rain stays inside three authored outdoor volumes: courtyard/pool, winter garden and front garden. Their bounds exclude the rooms, roofed garage and covered edges. Hiding walls or roofs does not make rain fall indoors. Room isolation retains the relevant outdoor context through windows. Detailed, Balanced and Quiet show at most 600, 400 and 160 short streaks respectively, in three shared batches with no per-drop physics. The effect stops when inactive, hidden or in the background. Wet surfaces, splashes and rain audio are not implemented. [WEATHER.md](docs/WEATHER.md) records the bounds and budgets.

Selected exterior foliage and the winter-garden tree have a small anchored breeze, preserving authored PBR maps, vertex colors, normal detail and shadows. Only four named outdoor collections participate; indoor pots and unrelated surfaces stay unchanged. Maximum displacement is 18 mm, reduced in Clear and Cloudy, with phase updates capped at 30 per second. **Quiet leaves the vegetation static** while retaining its reduced rain effect. Hidden collections and background operation stop phase work. [VEGETATION.md](docs/VEGETATION.md) documents the exact asset scope and material-preservation checks.

## Primary bathroom interactions

| Object | Short-click action | Default for new and older layouts |
| --- | --- | --- |
| Shower door | Open or close its original hinged glass leaf | Open |
| Lower vanity drawer | Slide out or close | Closed |
| Basin faucet | Start or stop a small visible stream and basin ripples | Off |

Door and drawer motion carries the existing collision shapes with the visible parts and reverses from its current pose. A blocked sweep refuses the request with a status message; a new obstruction during movement pauses it until the path clears. Opening a layout checks its proposed furniture positions before applying any state, so a blocked import leaves the current layout intact. Undo/redo also preserves the current state and history entry if its requested motion is blocked. The three stable states are saved with the layout. The faucet is a bounded visual water effect, without fluid simulation or sound; the upper drawer and other plumbing controls remain static. [Bathroom interactions](docs/bathrooms/INTERACTIONS.md) describe the exact scope and clearance checks.

## Graphics and local performance recording

Open **Home menu → Graphics & performance…**, or press **F3**. Detailed is the default and preserves the reviewed image. Each Mac remembers its own profile in `graphics.cfg`; sharing a layout never replaces the other Mac's graphics preference.

| Profile | 3D render scale | Foreground cap | Shared mirror budget | Shading |
| --- | ---: | ---: | --- | --- |
| Detailed | 100% | 60 FPS | 640 px / 15 refreshes per second | Current soft lighting and SSAO |
| Balanced | 85% | 60 FPS | 480 px / 12 refreshes per second | Same soft lighting and SSAO |
| Quiet | 75% | 30 FPS | 320 px / 8 refreshes per second | Same lighting, without SSAO |

Only the 3D buffer is scaled. UI resolution, textures, object identities, collision and lighting choices are preserved. Forward+ uses spatial FSR when downscaling; Compatibility uses bilinear scaling. Distance LOD thresholds also increase modestly in the lighter profiles. Rain uses the bounded counts above, and Quiet stops vegetation motion. These settings reduce rendering budgets; their caps are not measured frame rates or a promise about heat. Background operation uses a 15 FPS cap and pauses scene effects and mirror updates, restoring the selected profile on return.

**Record 30 seconds** captures actual foreground frame intervals while you explore. The first second and interruptions from background/modal dialogs are excluded; real stalls remain. The panel labels its rolling readings **Live**, while **Copy** and **Export…** share only the completed recording. Reports include average FPS, median/p95/p99/worst intervals, renderer, quality/room context and available engine counters. They stay local until explicitly shared. Missing release-only memory data is marked unavailable; GPU execution time, total RAM, temperature and energy use are not measured. [Recorder semantics](docs/PERFORMANCE-RECORDER.md) explain the boundaries and the fixed 33.33 ms interval count.

## Layouts on two Macs

Each Mac saves independently. **Export layout** and **Open layout** transfer furniture positions, rotations, colors, curtains, lighting preset, weather, individual light choices, TV/soundbar power, office-door state and the three primary-bathroom fixture states. Automatic synchronization between Macs is not implemented.

The active layout is `~/Library/Application Support/HomeSweetHome/home-layout.json`, with the previous successful save in `home-layout.json.bak`. Writes validate the whole layout before replacing the saved file. Window preferences are separate in `window.cfg`; graphics preferences use `graphics.cfg`. Updates leave this directory intact.

The format remains `home-godot-layout` version 1. Old native layouts retain their IDs and positions; a legacy `night` boolean maps to the appropriate lighting preset. Missing environment fields use curtains 72% open, daytime, Clear weather, automatic fixture power (including the three windowless-room task lights), TV/soundbar off, a closed office door, an open shower door, a closed lower vanity drawer, six closed island/closet drawers and the basin faucet off. Optional `weather` and `fixture_states` join `light_overrides` and `media_power` without changing the schema version. Unknown device IDs, invalid values or an obstructed fixture restore reject the whole import before furniture or environment changes. Browser localStorage and the earlier web `home-studio.json` are not automatically imported or deleted.

## Project structure

| Location | Responsibility |
| --- | --- |
| `project.godot`, `scenes/main.tscn` | Single application entry point |
| `scripts/main.gd` | Scene/UI coordination, history and persistence |
| `scripts/world/` | Architecture, visibility, bounded lighting, local weather and outdoor breeze |
| `scripts/camera/`, `scripts/objects/` | Camera, walking, picking, collision and tint |
| `scripts/ui/` | English interface and optional diagnostics |
| `scripts/platform/` | Window preferences and installed-app updater bootstrap |
| `scripts/living/` | Materials, import preparation and animated curtains |
| `scripts/interaction/` | Visible-object actions, bathroom fixtures and synchronized TV/soundbar visuals |
| `scripts/storage/` | Layout validation and atomic saving |
| `data/` | Stable house layout and authored-asset manifest |
| `assets/living/`, `assets/materials/`, `assets/media/` | Active living furniture, material resources and media devices |
| `assets/kitchen/`, `assets/bedrooms/`, `assets/office/` | Active reviewed kitchen and private-room models |
| `assets/garden/`, `assets/garage/` | Active winter garden and complete car models |
| `assets/bathrooms/` | Active bathroom fittings, moving shower/drawer parts and closet joinery |
| `assets/legacy/` | Retained architecture/context and original batches tracked by replacement manifests |
| `assets/blender/`, `assets/imported/` | Preserved authoring sources, excluded from app export |
| `assets/platform/check-updates.sh` | Canonical updater shipped with the app |
| `tests/`, `tools/` | Regression gates, generation, capture and release tooling |

Godot uses meters with Y up. Original coordinates map `(x,y,z)` to `(x,z,y)`, furniture starts at the 0.055 m floor offset and source yaw is negated once. Photographic estimates and historical geometry decisions remain in [MEASUREMENTS.md](docs/MEASUREMENTS.md); they are not construction measurements.

## Rebuild assets

Committed GLBs and textures are ready to use. The preparation tools consume preserved reviewed exports, decode their transport compression offline and regenerate the active assets and exact replacements in place:

```bash
python3 tools/blender/build_living_room.py
python3 tools/blender/build_media_device.py
python3 tools/blender/build_kitchen.py
python3 tools/blender/build_private_rooms.py
python3 tools/blender/build_outdoor_rooms.py
```

Development dependencies are NumPy, Pillow and `meshoptimizer==0.2.30a0`; they are not runtime dependencies. Godot runs the texture post-import step when it imports those GLBs. The original source export is retained unchanged. [ASSET_PIPELINE.md](docs/ASSET_PIPELINE.md) describes scale, materials and animation conventions. Blender/Cycles renders from `tools/blender/render_living_room.py` are asset previews, not screenshots of the application.

## Validate and release

```bash
export GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot
bash tools/validate-godot.sh
# Install matching 4.7.2 export templates through Godot first.
bash tools/export-home-macos.sh
```

The validator imports the project, executes real-engine suites, repeats the curtain suite with one simulated frame per second and checks startup. Dedicated suites cover room geometry/materials, physics, fixture power and movement, walking entry, actual UI input, presentation scale, graphics preferences, weather bounds, vegetation material preservation, reflected-motion scheduling, layout transactions and recorder timing. The release process also includes updater/package failure tests. Current totals and execution evidence belong in [VALIDATION.md](docs/VALIDATION.md). The gate detects logged Godot errors even when the engine exits with status zero. Tests use `--no-save --no-restore` where they open the app and never configure a personal update agent.

The exporter validates by default, creates a temporary package, checks bundle identity/version/icon/universal architecture, and starts the exported PCK from an empty directory to catch missing resources. Only a successful package replaces `builds/Home-macOS.zip` and its sidecar SHA-256. Native CI also verifies its code signature and generated update-agent plist. The release ZIP contains Home.app, the optional installer, its canonical updater and instructions; it does not contain another source repository or Git bundle.

`main` pushes trigger `.github/workflows/release-home.yml`: updater/package failure tests on Linux, then the Godot gate and native export checks on macOS, followed by the GitHub release. Build products and engine caches remain outside Git.

## Validation boundary

Forward+ with Metal is configured for macOS, with fallback drivers. Foreground caps are 60 FPS in Detailed/Balanced and 30 FPS in Quiet; those are limits, not benchmarks. Actual engine captures using software rendering verify scene and UI composition and the observed material correction. Headless tests verify behavior, geometry, imported material resources and saved-layout compatibility. Neither proves performance on Lucas's or Fernanda's Mac.

Native acceptance still includes appearance in Metal, fullscreen Spaces behavior, physical mouse/trackpad feel, frame pacing, memory, heat and the first real automatic update. Lucas deferred personal measurement until after the environment work; the recorder is available when that review resumes. Current source work does not establish a new GitHub release or an updated app on either Mac. Spotify, actual media playback, a live weather connection, full keyboard accessibility and cross-device synchronization remain separate work.
