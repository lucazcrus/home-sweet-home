# Home 0.11 — atmosphere and fixture inspection

These are captures of the actual application, produced with `tools/capture-home.py` and `tools/capture-home.gd`. They use the production scene, models, materials and controllers, with no personal saved layout. No image generation, retouching or reconstructed scene is involved.

The renderer is **software Vulkan/OpenGL on Linux**. These images verify the inspected composition and shader output; they do not measure Metal appearance, motion feel, FPS, heat or energy on a Mac. Static images do not by themselves prove animation. Motion/state/collision tests are recorded separately in [VALIDATION.md](../VALIDATION.md).

| Capture | State | Review |
| --- | --- | --- |
| [Winter garden](winter-rain.png) | Forward+, Detailed, Day + Rain, 1440 × 900 | 100 visible winter-garden droplets; original plant colors/maps and subtle wind; rain stays in the open garden |
| [Room controls](weather-controls.png) | Forward+, Balanced, Rain, 1000 × 680 | Weather selector, readable panel, 80 garden droplets, bottom navigation unobstructed |
| [Vanity](vanity-open.png) | Forward+, Detailed, Day + Clear | Lower drawer open 30 cm, modeled interior, faucet stream inside the existing basin, actual mirror |
| [Shower](shower-closed.png) | Forward+, Detailed, Day + Clear | Authored glass leaf in its closed position, hardware and fixed panels retained |
| [Compatibility](compatibility.png) | OpenGL Compatibility, Quiet, Day + Rain | Same drawer/water states, 75% 3D scale, 320-pixel mirror limit, vegetation phase stopped |

## Winter garden with rain

![Actual Godot winter garden with bounded rainfall](winter-rain.png)

## Room settings in the smallest supported window

![Weather selector within the existing Home interface at 1000 by 680](weather-controls.png)

## Drawer and faucet

![Primary vanity with its lower drawer open and faucet running](vanity-open.png)

## Closed shower leaf

![Primary shower with its glass leaf closed](shower-closed.png)

## Interpretation

Clear preserves the earlier lighting values. Cloudy and Rain reduce direct sun and adjust the sky/window fill; neither changes exposure or the saved time of day. These are local artistic presets. There are no volumetric clouds, wet-surface simulation, drops colliding with individual leaves, fluid simulation or automatic weather/location service.

Wind changes selected existing surfaces through a material that retains their relevant PBR inputs and vertex-color interpretation. The winter-garden capture confirms that foliage remains green and its authored leaf detail remains visible. The maximum displacement is 18 mm, and Quiet keeps the foliage static. The movement is deliberately small.

The faucet stream is a bounded translucent visual effect, without screen-space refraction or fluid physics. The vanity and shower retain all pre-existing component positions, normals and UVs in their default poses; the lower drawer adds a real four-panel interior. Their physical behavior and import safety are exercised by real-engine tests.

[Capture metadata](capture-record.json) records renderer, quality, weather, active collections, fixture states and observed rendering counters. Primitive/draw counts include the house context and, when active, the shared mirror pass; they are not FPS measurements or fixed scene budgets.

Implementation details: [weather](../WEATHER.md), [vegetation](../VEGETATION.md), [bathroom interactions](../bathrooms/INTERACTIONS.md).
