# Kitchen and closet drawers — Home 0.12

Six existing drawer fronts now operate independently inside the same production house. Click a front or its pull in Explore, Edit or Walk. The pointer describes the available action; a short click toggles, while dragging continues to navigate or edit furniture. No extra permanent UI panel is needed.

| Persistent IDs | Room | Open travel | Default |
| --- | --- | --- | --- |
| `kitchen-island-drawer-upper`, `kitchen-island-drawer-middle`, `kitchen-island-drawer-lower` | Kitchen | 0.34 m toward −X | Closed |
| `closet-drawer-upper`, `closet-drawer-middle`, `closet-drawer-lower` | Primary bath / closet | 0.28 m toward +Z | Closed |

Each motion takes 0.62 seconds for a full stroke and eases from its current pose. A second click reverses it without returning to the starting point first. The central island stack is the interactive kitchen set; neighboring fronts and appliances retain their existing fixed behavior.

## Visible construction

The original fronts, pulls, coordinates, material roles, normals and UVs are preserved. Their parent wrappers move the render geometry, click volumes and physical colliders together. The closed state preserves the established room arrangement.

The kitchen's hidden solid island block is replaced by a carcass with a bottom, top, back, sides and bay dividers. Each of the three moving drawers has a hollow box, soft edges and restrained rails. The central cavity is physically empty when opened; the other two bays retain their fixed solid fronts. The counter, cooktop, sink, appliances, shared stools and lighting remain in their authored positions.

The closet's three filled placeholder boxes are replaced by separate bottom, side and back panels. The original fronts and pulls complete each drawer. The wardrobe shell, clothes, folded fabrics, shoes, mirror context, warm strip and original doorway remain unchanged.

The authoring pipeline verifies retained triangles against the original source. Kitchen processing separates 972 original front/pull/recess triangles exactly and removes only the twelve hidden body triangles. Closet processing preserves 60,716 retained triangles and removes 900 filled-placeholder triangles. Geometry verification also reads the exported GLBs, rather than trusting only their manifest statistics.

## Motion, collision and saved state

`HomeFixtures` resolves the bathroom, kitchen and closet definitions as one validated set before exposing any controls. All nine fixture IDs share the same history and layout path. Each drawer has its own boolean in `environment.fixture_states`; files from 0.11 and earlier receive missing drawer states as closed while retaining existing bathroom, lighting and weather choices.

A request checks the whole motion against movable furniture, the walking capsule and the solid panels of other moving fixtures. Current neighboring poses and their queued/requested destinations participate in the check. A late obstacle pauses the animation at its last safe pose; removing it resumes motion. Room isolation and losing app focus pause progress without forgetting the target. Settled drawers do not schedule a physics callback or continuous mirror refreshes.

A conservative motion envelope rejects unrelated objects before detailed checks. Empty aisles need only a coarse physics query. Nearby furniture and walkers are checked in steps of at most 12 mm with the existing 12 mm clearance. Nearby moving panels use their exact shapes and steps of at most 4 mm, so the narrow gaps between stacked drawers are not treated as overlaps. Fixed carcass geometry is checked by the authoring/asset tests and remains part of walking and furniture-placement collision; it is intentionally excluded from the dynamic obstacle sweep.

Import preflights all requested fixture states against the proposed furniture positions before changing the home. Invalid IDs, malformed states or an obstructed request leave the current layout and history intact. Undo/Redo keep a blocked command available for retry. These are the same transaction rules as the primary bathroom controls.

The open kitchen drawer leaves approximately 0.83 m to the opposite cabinetry. The open closet pull reaches Z 1.113 m, leaving 0.477 m to its partition; a person occupying the path can block the opening. This is a constrained physical opening, not an invitation to pass through the drawer.

## Resource changes

| Room set | Previous triangles / surfaces | Current triangles / surfaces | Change |
| --- | ---: | ---: | ---: |
| Kitchen | 113,116 / 42 | 116,452 / 51 | +3,336 / +9 |
| Closet, including retained doorway | 61,940 / 15 | 64,640 / 24 | +2,700 / +9 |
| **Combined** | **175,056 / 57** | **181,092 / 75** | **+6,036 / +18** |

No new lights, reflection buffers, per-vertex physics or always-running animation systems are added. The existing Detailed/Balanced/Quiet profiles and mirror budgets still apply. These are resource counts; they do not measure frame rate, temperature or power consumption on either Mac.

## Captures of the actual application

All images below were captured from the production Godot scene, using its normal assets, materials and lighting. Forward+ uses software Vulkan on Linux; the compatibility image uses software OpenGL with Quiet. These images inspect rendering and composition, not native Metal performance. [Capture metadata](capture-record.json) records the actual fixture states and rendering counters.

### Kitchen, three drawers open

![Actual kitchen with the three central island drawers open](kitchen-open.png)

### Closet, three drawers open

![Actual closet with three hollow drawers open](closet-open.png)

### Compatibility renderer / Quiet

![Actual kitchen in Compatibility and Quiet](kitchen-compatibility.png)

## Verification

The complete validation gate includes `test_cabinet_interactions.gd`, the expanded kitchen/closet asset suites and the production environment integration suite. They exercise actual ray picking and dispatched clicks, independent history/state, moving front and bottom colliders, empty interiors, interruption/reversal, simultaneous opening, physical obstacles, candidate layout imports, hidden-room/background pauses and idle processing. The exported pack is also opened outside the checkout and required to reach both an island and a closet drawer's authored open pose.

Current totals and publication status are recorded in [VALIDATION.md](../VALIDATION.md). This round does not add appliance doors, the closet sliding door, audio playback or a new lighting calibration. The personal Mac sample remains deferred at Lucas's request.
