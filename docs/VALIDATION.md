# Home 0.8 — engineering validation and release evidence

Date: December 12, 2026. Configured source version: **0.8.0**. Engine:
**Godot 4.7.2.stable.official.ed1daf0bf**. The checks below ran on Linux; native
macOS rendering and performance remain a separate review on Lucas's and
Fernanda's Macs.

## Current evidence and remaining release checks

The complete other-room integration passed the final real-engine gate: **1,991 distinct
checks across eighteen suites**, plus **70 repeated curtain checks at one
simulated frame per second**, with zero failures. This run includes the final
single-pane glazing, daylight-fill specular, bed-albedo and untextured-material
filtering corrections. Universal export and native Mac review are tracked
separately below.

| Check | Recorded result | Evidence |
| --- | --- | --- |
| Whole-project engine gate | Passed, 1,991 distinct checks, plus 70 slow-frame repeats | `/tmp/home-08-gate-final.log` |
| Revised bedding imports | Editor import completed without logged errors | `/tmp/home-08-bedding-import.log` |
| Same-path Mac updater transactions | 14 tests passed | `/tmp/home-08-updater.log` |
| Release packaging failure/preservation tests | 6 tests passed | `/tmp/home-08-package-tests.log` |
| Final 0.8 graphical record | Six production room views captured after the material corrections | [Room gallery and renderer counts](rooms/README.md) |
| Universal 0.8 app export and isolated PCK startup | Passed: 0.8.0, arm64/x86_64; complete app loaded from its PCK | `/tmp/home-08-export.log` |
| Native Metal, FPS and installed-app update | Not measured in this session | Deferred Mac review |

The `/tmp` logs and working captures are session evidence. The six final room
images are retained in `docs/rooms/`; documentation and capture files are not
shipped app resources. This document does not reuse the 0.7 package checksum or
label an earlier graphical capture as the final 0.8 result.

## Real-engine gate

`bash tools/validate-godot.sh` imports the production project, runs the following
suites, repeats curtain behavior with slow frames and checks application startup.
Logged script/runtime errors fail the gate even if Godot exits with status zero.
The counts below describe the completed final source gate.

| Suite | Checks | Failures |
| --- | ---: | ---: |
| Foundation: world, physics and persistence | 64 | 0 |
| Main application integration | 67 | 0 |
| Animated curtain | 70 | 0 |
| Living and dining integration | 135 | 0 |
| Living architectural finishes and visibility | 183 | 0 |
| Window, exterior context and source colors | 33 | 0 |
| Fixed living assets, partitions and compound collision | 110 | 0 |
| Individual light power, visibility and reflection policy | 64 | 0 |
| TV, soundbar, notes and existing backlight | 63 | 0 |
| Dispatched device gestures, occlusion, saving and history | 56 | 0 |
| Navigation and window preferences | 30 | 0 |
| HUD and pointer behavior | 35 | 0 |
| Reviewed living materials, geometry and mipmaps | 429 | 0 |
| Reviewed kitchen geometry, collision and fixtures | 87 | 0 |
| Reviewed bedrooms, office, tint and animated door | 264 | 0 |
| Reviewed garden, cars and retained context | 78 | 0 |
| Whole-house room presentation and Walk entry | 191 | 0 |
| Complete-app input, lighting and editing | 32 | 0 |
| **Distinct suite checks** | **1,991** | **0** |
| Slow-frame curtain repeat | 70 | 0 |

The room presentation suite checks actual Walk entry against the real room
geometry in all thirteen destinations: living/dining, kitchen, primary bedroom,
office, office powder room, guest bedroom, guest powder room, winter garden,
courtyard/pool, garage, facade, hallway and primary closet/bathroom. It checks
presentation behavior separately from whether a room has a newly reviewed model.
The bathrooms, hallway and courtyard retain their existing fittings, with shared
architectural finish improvements; they are not represented as newly authored
Blender furniture collections.

Private-room checks compare real imported bounds, materials, map filtering and
resource counts. They exercise independent tint and exact reset, shared immutable
nightstand geometry, the L-shaped desk opening, under-table clearance, measured
bed/nightstand feet, removed old-foot obstacles, pillow height and the corrected
thin office rug. The reviewed hidden door preserves its original hinge and
84.6-degree endpoint; real physics rays verify that opening clears its former
closed position and collision follows the rotated leaf.

The kitchen suite checks real mesh/map imports, single replacement ownership,
physics through the countertop's sink opening, island knee space and stool-leg
gaps, room visibility, measured fixture anchors and independent power. The
outdoor suite checks original car poses, a clear garage aisle, the retained
sliding frame, garden visibility, gravel shadow policy, bounded rigid collision,
restored light bodies and saved overrides.

## Interaction and saved-state coverage

The running application receives actual pointer events for device tests. They
cover release activation, drag thresholds, a drag returning to its starting
pixel, modal/focus cancellation, visible occluders, hidden geometry, Edit
selection, fixed fixtures, moving curtain targets, synchronized TV/soundbar power
and undo/redo. Existing version-1 layouts retain furniture identities and
positions. Invalid booleans and unknown light IDs reject an import before any
furniture moves.

The integrated world currently binds **60 fixtures with actual geometry**,
including the kitchen return strip and both winter-garden fixture identities.
The lighting suite checks per-fixture ownership, independent shades/lenses,
manual choices across mood transitions, a bulb following its dragged lamp,
rapid fade reversal, stopped processing after fades and release of temporary
source-geometry arrays. Only the dining pendant adds an individual shadow map.

Media tests cover actual TV/soundbar dimensions, physical ray hits, synchronized
fades, quick reversal, the original backlight's independent material, depth-tested
notes and stopped processing when off, hidden or in the background. The TV still
shows a local visual animation. **Actual audio, video or Spotify playback is not
claimed.**

## Room resource budgets

The counts are full-detail asset geometry before imported distance LODs. Material
surfaces are source/renderable mesh surfaces, not the total draw calls after
lighting and shadow passes. The three room manifests and their QUALITY documents
are the asset accounting contracts.

| Runtime set | Triangles | Material surfaces | Declared ceiling |
| --- | ---: | ---: | --- |
| Reviewed kitchen assembly, including three stool instances | 113,116 | 42 | 115,000 / 42 |
| Primary bedroom, including retained context and fixed headboard | 235,528 | 47 | 250,000 / 50 |
| Guest bedroom furniture | 61,472 | 12 | 65,000 / 14 |
| Office furniture, fixed fittings and reviewed hidden door | 207,720 | 68 | 220,000 / 70 |
| Reviewed winter-garden geometry | 377,165 | 38 | 380,000 / 38 |
| Two complete reviewed cars | 366,990 | 48 | 370,000 / 48 |

These six scopes total **1,361,991 triangles**. Shared house architecture,
ceilings, existing living/dining geometry, devices and the separately accounted
garden context are outside that sum. Kitchen unique geometry is 88,244 triangles;
the three stools reuse their immutable meshes. Garden planting, masonry, tree,
bed and gravel are divided into five assets without geometry duplication. Cars
retain every reviewed triangle; batching only reduces identical material
surfaces from 32 to 25 for the Tiggo and from 28 to 23 for the Volvo.

There are 65 simple kitchen collision boxes, fourteen for the reviewed office
fittings, twelve for reviewed rigid garden elements and sixteen for the cars.
Leaves, gravel and woven detail do not each receive physics bodies. Tiny gravel
receives lighting but does not cast shadows. All these prepared GLBs use the
existing import pipeline for tangents, distance LODs, shadow meshes and embedded
texture mipmaps. Runtime use needs no Blender, Python, Meshopt decoder or asset
network fetch.

Resource ceilings establish bounded authored inputs. Home still constructs the
whole house at startup and hides inactive rooms; visibility is not unloading.
Consequently, neither these triangle counts nor ZIP/GLB file sizes establish
Mac GPU memory use, launch time or sustained frame rate.

Details: [kitchen](kitchen/QUALITY.md), [private rooms](private-rooms/QUALITY.md),
[winter garden and garage](outdoors/QUALITY.md),
[living and dining](living-room/QUALITY.md).

## Exact replacement and visual preservation

- **Kitchen:** the old 65,912-triangle detail batch and fifteen exact architecture
  boxes, totaling 180 triangles, are suppressed. The reviewed assembly appears
  once. The island remains 1.40 × 2.50 m, including its open stool-side recess.
- **Office:** the entire old 44,416-triangle fittings batch is replaced by the
  reviewed 40,212-triangle sage/oak fittings. Original room rotation/translation
  and the shelf offset are applied once. The door uses its reviewed frame/leaf
  with the original hinge and animation samples.
- **Primary bedroom:** exactly 300 old headboard triangles and twelve diffuser
  triangles are removed from the 3,932-triangle source. The 3,620-triangle residual
  retains the vanity, mirror, closet and plants. A 1,504-triangle reviewed
  headboard replaces the removed part.
- **Winter garden:** exactly 300 sliding-frame/handle triangles are retained from
  the 31,572-triangle migration batch; 31,272 old landscape triangles are replaced.
  The context contains 580 triangles: those 300 preserved triangles plus 280
  separately counted restored fixture triangles.
- **Garage:** the old 113,212-triangle batch contains the two old cars only. It is
  suppressed before the two reviewed car mounts are added. Existing garage
  architecture and lights remain independent.

Selections reject crossing triangles and retain source position, normal, UV and
color attributes exactly where geometry is preserved. Room generators have been
run repeatedly with byte-identical outputs. Paired private furniture shares
geometry while retaining independent materials and stable saved IDs.

The final bedding pass treats three guest-bed and nine primary-bed albedo images
once each, before tint normalization. It reduces broad dye mottling in linear
light while preserving mean dye, fine weave and alpha. The filter's maximum
linear mean-channel errors, measured before tint factoring, are 0.000007057 and
0.000017005, respectively. All 81
mesh attribute arrays, indices and seventeen used normal/roughness texture slots
match the decoded authoring source exactly. Only the two bed runtime GLBs change;
source images remain immutable. The full private output reproduces byte for byte.

The earlier living replacement remains covered: three fixed reviewed GLBs total
106,972 triangles / fourteen surfaces, with 22 cabinet boxes. The original
31,900-triangle batch is accounted for as 2,460 residual triangles, 15,992
wall-detail triangles, 12,844 replaced buffet/pendant triangles, 600 replaced
TV/soundbar triangles and four replaced print faces. The six obsolete rack boxes
are suppressed by exact signatures; the original TV panel/backlight and SVG
prints remain in their established positions.

## Graphical corrections and reflection policy

The final 0.8 captures are actual production Godot Forward+/Vulkan renders on
Linux's llvmpipe software device, at 1440 × 900 in Day lighting. No substitute
geometry, materials or lighting were used for these final views. They document
placement, materials and visibility; they do not measure native Metal appearance,
Retina behavior or Mac performance.

| Final production view | Draw calls | Rendered primitives |
| --- | ---: | ---: |
| [Kitchen](rooms/kitchen.png) | 305 | 314,000 |
| [Primary bedroom](rooms/master.png) | 464 | 893,714 |
| [Guest bedroom](rooms/guest.png) | 431 | 1,189,145 |
| [Office](rooms/office.png) | 609 | 1,654,294 |
| [Winter garden](rooms/winter.png) | 366 | 1,181,715 |
| [Garage](rooms/garage.png) | 480 | 1,028,762 |

These renderer counts include view-dependent and shadow passes. Neighboring
garden/courtyard geometry can remain visible through a room's windows, so they
are neither the authored room budgets nor FPS benchmarks. Capture provenance and
the reproduction command are recorded in the [room gallery](rooms/README.md).

Initial room views exposed excessive broad bedding mottling, a bright specular
shape across glazing and black corruption on shiny car and kitchen surfaces.
The settled corrections address those observed problems separately:

- The final bedding views retain quilting, seams, throw ribs and the authored
  dye while reducing the broad cloudy patches on the guest duvet and pillows.
  The primary view is also clear of the earlier foreground camera obstruction.
- Architectural glazing uses one optical pane while retaining its full physical
  collision. Daylight-fill specular is zero; the guest's final window view no
  longer contains the opaque white oval seen during the initial pass.
- A controlled garage comparison changed only the untextured material filter
  from anisotropic mipmaps (enum 5) to linear mipmaps (enum 3). The black surface
  corruption disappeared without changes to shadows, geometry, source colors,
  roughness or metallic values. Production `HomeRoomMaterials.apply_authored`
  and the reviewed living finish now retain anisotropy only when an albedo image
  exists. Materials without an albedo image use linear mipmaps. Actual texture
  maps and all scalar PBR factors remain intact. The final kitchen view also
  shows the hood and cooktop without the earlier corruption.
- The two uniformly translucent authored kitchen pane materials use alpha
  blending consistent with their source `BLEND` contract, rather than an opaque
  depth prepass.

The filter comparison establishes a reproducible application-level correction in
this renderer. It does not prove an upstream engine or driver defect, or establish
how another GPU samples an untextured fallback. The diagnostic mode in the capture
tool can restore the prior filter for comparison without changing production
defaults or saved layouts. Native Mac review remains separate.

The previous living-room probe workaround remains enabled:
`home/rendering/local_reflections=false`. In 0.7, changing light radii, shadows,
probe parallax, probe shadows, glass roughness and settle time did not remove the
observed black artifacts; hiding that local probe did. The probe remains hidden
and schedules no refresh in production. Sky/environment reflections, direct
lighting, shadows, SSAO and authored source materials remain available.

That earlier probe result is distinct from the confirmed 0.8 filter comparison.
Related upstream reports informed the earlier hypotheses, not a confirmed engine
root cause: [light-size artifacts](https://github.com/godotengine/godot/issues/120952),
[probe specular artifacts](https://github.com/godotengine/godot/issues/116336), and
[GGX roughness clamping](https://github.com/godotengine/godot/pull/125826).

The committed [0.7 media view](living-room/review-media-on.png) and
[0.7 dining view](living-room/review-dining.png) remain historical evidence for
that earlier pass. Their draw-call/primitive counts must not be described as
final 0.8 performance measurements.

## Updater, package and publication

The current recorded shell tests passed: **14 updater tests** and **six release
package tests**. They cover same-path replacement, preserved layouts, process
and lock guards, corrupt downloads, version checks, rollback, interrupted swaps,
idempotent agent registration, zero-exit Godot errors, incomplete packed startup,
canonical scripts and preservation of the previous verified package on failure.
Native system commands are doubled where Linux cannot execute them.

The final exported package is **Home 0.8.0**, Universal 2 with **arm64 and
x86_64**, bundle identity `work.lucascruz.home`, and the existing icon and
user-data directory. Its package verifier passed; the extracted real PCK then
started from an empty directory and reached the complete application's
`_world_ready` state. The export log records `Home exported runtime verified.`

`builds/Home-macOS.zip`: **183,836,919 bytes**. SHA-256:
`1698d6747c3011f8c92c81467156d44535b9b7185b0aa8ed0b191ce09c4235d5`.
These values were read and hashed from the final 0.8 artifact.

The existing preset uses built-in ad-hoc signing and has notarization disabled.
Native macOS code-signature verification did not run on Linux; it remains a gate
in the macOS release workflow. Neither Apple notarization nor a completed native
signature verification is claimed for this local export.

The release exporter stages the ZIP, checks metadata/architectures/permissions,
verifies canonical installer/updater bytes, extracts the PCK and starts it from
an empty directory. The runtime verifier checks representative new kitchen,
private-room, garden and car resources, then requires the main application's
`_world_ready` state. This exercises dynamically resolved room manifests without
relying on source-checkout files. On macOS, the same workflow additionally runs
native code-signature and architecture checks. Publication follows only a
successful complete workflow.

`all_resources` export plus explicit JSON/shell inclusion covers the runtime
manifests. Authoring `.blend`/compressed-source folders and obsolete replaced
legacy assets are excluded. The retained suite rug/stool, residual context and
new prepared room assets remain runtime resources. The completed isolated PCK
run verifies that the changed exclusions and dynamic replacements load without
depending on files from the source checkout.

The last confirmed remote source baseline is **`742385b`**. This record makes no
claim that the locally committed 0.8 work has already been pushed or released. The
connector rejected a real write with HTTP 403, and the CLI push stopped because
this terminal has no GitHub login. The incremental source bundle uses the
existing Mac checkout and its own authenticated Git transport. A
source commit alone does not deliver an automatic app update: the GitHub release
must also finish publishing. The user's Finder project and installed app are
not directly verified from this session.

## Later native review

Lucas requested completing the other rooms before hands-on Mac review. That
review remains deferred; it is not a prerequisite imposed on him for continuing
this implementation. It will cover native Metal appearance, fullscreen Spaces,
physical mouse/trackpad feel, Retina resolution, frame pacing, heat/memory and a
real update of the installed app. The foreground target remains 60 FPS and has
not been measured on either Mac here.

Re-enabling local probes, actual media playback/Spotify, weather, individual
textile hairs, full global illumination, complete keyboard/assistive access and
automatic cross-Mac synchronization remain separate work. iPad/iPhone work stays
deferred while the Mac experience is consolidated.
