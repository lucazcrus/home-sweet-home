# Home 0.8 — actual application captures

Captured from the production Godot application in Day lighting, at 1440 × 900. These images use Forward+ with software Vulkan on Linux. They document the integrated models and presentation; they do not establish native Metal quality, Retina appearance or frame rate on a Mac. No geometry, materials or lighting were replaced for these final captures.

| Room | Actual capture | Draw calls | Rendered primitives |
| --- | --- | ---: | ---: |
| Kitchen | [kitchen.png](kitchen.png) | 305 | 314,000 |
| Primary bedroom | [master.png](master.png) | 464 | 893,714 |
| Guest bedroom | [guest.png](guest.png) | 431 | 1,189,145 |
| Office | [office.png](office.png) | 609 | 1,654,294 |
| Winter garden | [winter.png](winter.png) | 366 | 1,181,715 |
| Garage | [garage.png](garage.png) | 480 | 1,028,762 |

Rendered primitives include the camera view and shadow passes. Room isolation keeps the relevant courtyard or winter garden visible through windows, so these figures are not the room asset budget or a GPU benchmark.

The car and kitchen untextured-material corruption was resolved by keeping linear mipmapped filtering when no albedo image exists. Actual image maps retain anisotropic filtering; authored colors, opacity, roughness, metallic values and geometry are preserved. See [validation](../VALIDATION.md) for the engineering evidence and remaining native review.

Reproduce a production view on the prepared Linux toolchain:

```sh
python3 tools/capture-home.py kitchen artifacts/kitchen-final.png --software --clean --frames 8
```

The optional developer-only `--diagnostic untextured-filter` restores the faulty untextured filtering for renderer comparisons. It does not change saved layouts or production settings.
