# Home 0.10 — presentation review

These are actual Godot production-scene captures made during the 0.10 integration. They use software rendering on Linux and are appearance checks, not native Mac performance benchmarks. No scene was reconstructed or retouched for these images. The [capture records](capture-record.json) preserve the renderer, active reflection and available counters; draw/primitive counts depend on the reflection pass and selected distance LODs.

## Bedroom vanity

The original oval now reflects the room. Only its optical face is selected, leaving the vase and foliage materials intact. It shares the same buffer as the bathroom mirrors.

![Detailed bedroom and actual oval reflection](bedroom-mirror.png)

## Optional lighter presentation

Quiet retains the lighting, authored textures and object identities. It reduces the 3D render scale to 75%, raises the distance LOD threshold, caps foreground updates at 30 FPS and uses a 320-pixel mirror at up to eight refreshes per second. The image documents the visual tradeoff; it does not establish a native FPS or thermal improvement.

![Quiet bedroom](bedroom-quiet.png)

## Readable compact window

The 1000 × 680 production window now retains 1:1 UI sizing. The optional Graphics & performance panel stays inside the window and above the navigation bar. Its displayed timings belong to this software-rendered session and explicitly identify that limitation; they are not the speed expected on a Mac. Live metrics and completed recording exports are separate.

![Graphics panel at 1000 by 680](graphics-window.png)

## Compatibility fallback

A second renderer check exercises the same oval and Balanced profile with GL Compatibility. This branch uses bilinear 3D scaling instead of Forward+ spatial FSR.

![Compatibility bedroom](bedroom-compatibility.png)
