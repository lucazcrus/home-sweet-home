# Primary bathroom interactions

The primary bathroom has three local fixture controls. The same controller also serves six kitchen/closet drawers in 0.12; see [cabinetry](../cabinetry/README.md). They use the existing world coordinates and the same project assets; there is no duplicate room scene.

| Persistent ID | Click behavior | Initial state |
| --- | --- | --- |
| `primary-shower-door` | Rotate the glass leaf around its original hinge | Open |
| `primary-vanity-drawer` | Slide the lower vanity drawer 0.30 m toward the room | Closed |
| `primary-basin-faucet` | Fade a short animated water stream on or off | Off |

## Authored geometry

The original shower leaf, lower seal and handle components are separated from the fixed shower batch into `primary-shower-door.glb`. The open rest pose is unchanged. Closing rotates the leaf by −90° around `(0.539, 0, 2.535)`; its glass collider follows the same transform. The fixed glass, shower tray, riser, controls and hose retain their prior geometry.

The original lower drawer front, lip and pulls are separated into `primary-vanity-drawer.glb`. Four oak panels form its visible interior box. The upper drawer remains fixed. The vanity's old full-height front collider is replaced by the upper-front collider plus the actual moving lower drawer parts, preserving the basin cavity.

An authoring comparison against the previous committed generator confirmed that **every pre-existing component retains the same positions, normals, UVs and triangle indices** across these two splits. The only new imported geometry is the drawer box: 2,352 triangles. The imported primary-bath set is now **35,532 triangles / 29 surfaces**. Original IDs for the vanity, shower, toilet and mirror remain unchanged; the two moving assets add distinct fixed-asset IDs rather than movable-furniture identities.

## Motion and physical clearance

`HomeFixtures` animates the actual asset wrappers, so their visuals and component colliders move together. Requests start from the current pose and can be reversed. A new request checks the complete swept path against movable furniture, the walking capsule and other moving fixture solids before changing its state. Each animation step checks the interval again, including large frame steps. A late obstruction pauses motion at the last safe pose and emits an explanation; the motion continues when the obstruction leaves.

A conservative motion envelope first rejects unrelated objects. Where a detailed sweep is needed, the farthest solid point moves by at most 12 mm per sample for furniture and the walker, with 12 mm expansion around component boxes. Nearby moving fixture panels use at most 4 mm steps with their exact boxes, preserving narrow cabinetry seams. Hinge envelopes cover the full circle rather than just their endpoints. This is conservative clearance checking against the interactive actor/furniture layers. It is not a general architectural physics solver or a claim that every possible imported furniture arrangement is valid. The fixed bathroom geometry is unchanged and the two authored motion envelopes remain inside it.

Backgrounding the app or hiding the bathroom pauses its animation. The remembered target state is retained. Idle fixtures do not keep a physics callback running. Dynamic reflection bounds cover the full moving asset, including the drawer's interior rather than only its click region.

## Faucet effect

The stream stays between the existing mixer nozzle at `(1.7, 1.083, 3.17)` and the basin at `(1.7, 0.802, 3.17)`. A narrow cylinder and two small ring meshes provide a bounded visual flow, within a 512-triangle / three-surface ceiling. It adds no lights, particles, fluid solver, network request or sound playback. The mixer itself remains the existing authored geometry; the upper drawer, WC and shower controls gain no extra behavior in this pass.

The shader receives an explicitly advanced phase instead of using the engine's continuously advancing `TIME`. Water stops animating when off, outside the selected room or in the background. The off transition removes the stream and stops callbacks. Mirror refreshes can use the small water AABB while it is visible. The faucet's interaction anchor covers the mixer, so clicking the cabinet does not also switch on the water.

## State and verification

`DEFAULT_STATES` preserves the three legacy bathroom defaults. The complete current whitelist and defaults are resolved from the primary bathroom, kitchen and closet manifests before any runtime targets are bound; `get_default_states()` returns the full nine-boolean set. `apply_states()` rejects unknown IDs or non-boolean values before applying anything; missing IDs resolve to the defaults. Immediate restore still checks the entire rigid motion path and can return `false` if a person or furniture obstructs it. It does not silently teleport a closed door through the walking capsule. The application handles layout history and persistence around that result.

Layout imports pass their proposed furniture states as the optional third argument to `apply_states(states, immediate, candidate_objects)`. The preflight excludes the old `HomeObject` physics bodies and evaluates the candidate component boxes without moving any scene node. Objects omitted from the proposal retain their current poses. An AABB broad phase and a separating-axis test use every transformed box component, including its authored rotation. Actual walker and other blocker bodies stay in the physics query. This permits an import that moves an existing obstruction away, while rejecting furniture newly placed in a fixture's swept path or its unchanged target pose. Invalid, duplicate or unknown candidate IDs also reject the operation. The same check is available without applying fixture state through `can_apply_layout_states()`.

Fixture state is applied only after the entire candidate request passes; furniture remains owned by the calling layout transaction. There is no collision-check bypass or temporary move-and-rollback hidden inside the fixture controller. Ordinary toggles and undo/redo retain their current-world checks.

`tests/test_fixtures.gd` checks real imported assets, full-path and late-obstruction handling, state atomicity, reversal, background/room pausing, basin bounds and idle work. Candidate-import checks cover an incoming obstruction, removal of a current obstruction, unchanged-pose collisions, and preservation of the entire current state after rejection. The oriented-box calculation is independently compared with real Godot shape queries for rotated, intersecting and separated poses. An actual `CharacterBody3D` capsule is blocked by the closed door and passes through the reopened entrance. The existing primary asset suite also passes with the new manifest entries and maintains the original basin/WC aperture and glass-boundary checks. These are engine behavior checks; native Mac appearance and input feel remain separate validation.
