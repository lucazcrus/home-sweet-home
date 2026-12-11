#!/usr/bin/env python3
"""Bake Home's deterministic, seamless PBR detail maps with NumPy and Pillow.

Run from the repository root: python3 tools/generate_materials.py

No photographs or third-party textures are used. All color maps are neutral,
near-white grayscale in sRGB so the application can multiply them by a user's
material tint. Normals use the OpenGL tangent convention. Roughness is linear
grayscale; tile sizes are physical meters. Each octave and weave repeats at the
tile boundary, and finite differences wrap around that same boundary.
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT
OUTPUT = PROJECT / "assets/materials"
SEED = 20261211


def periodic_noise(size: int, cutoff: float, seed: int) -> np.ndarray:
    """Band-limited toroidal noise, with deterministic scale and no seam."""
    random = np.random.default_rng(seed).normal(size=(size, size))
    spectrum = np.fft.rfft2(random)
    frequency_y = np.fft.fftfreq(size)[:, None] * size
    frequency_x = np.fft.rfftfreq(size)[None, :] * size
    radius_squared = frequency_x**2 + frequency_y**2
    spectrum *= np.exp(-radius_squared / (2.0 * cutoff**2))
    result = np.fft.irfft2(spectrum, s=(size, size))
    result -= result.mean()
    result /= max(float(result.std()), 1e-8)
    return np.clip(result / 3.0, -1.0, 1.0)


def coordinates(size: int):
    values = (np.arange(size, dtype=np.float64) + 0.5) / size
    return values[None, :], values[:, None]


def normals_from_height(height: np.ndarray, tile_meters: float) -> np.ndarray:
    pixel_size = tile_meters / height.shape[0]
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) / (2.0 * pixel_size)
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) / (2.0 * pixel_size)
    # PNG rows point down; OpenGL tangent +Y follows texture V pointing up.
    vector = np.stack((-dx, dy, np.ones_like(height)), axis=-1)
    vector /= np.linalg.norm(vector, axis=-1, keepdims=True)
    return np.clip(vector * 0.5 + 0.5, 0.0, 1.0)


def linen(size: int):
    x, y = coordinates(size)
    yarn_x = np.exp(-7.0 * np.sin(np.pi * 64.0 * x) ** 2)
    yarn_y = np.exp(-7.0 * np.sin(np.pi * 64.0 * y) ** 2)
    checker = np.cos(np.pi * 64.0 * x) * np.cos(np.pi * 64.0 * y)
    weave = (0.53 + checker * 0.12) * yarn_x + (0.53 - checker * 0.12) * yarn_y
    slub = periodic_noise(size, 12, SEED + 1)
    fiber = periodic_noise(size, 230, SEED + 2)
    height = 0.00018 * weave + 0.000026 * slub + 0.000008 * fiber
    albedo = 0.95 + 0.037 * (weave - weave.mean()) + 0.018 * slub + 0.008 * fiber
    roughness = 0.88 + 0.035 * fiber + 0.035 * (1.0 - weave)
    return height, albedo, roughness


def rug(size: int):
    x, y = coordinates(size)
    # Offset loop rows make soft boucle-like tufts rather than a rigid checker.
    shifted = x + 0.004 * np.sin(np.pi * 56.0 * y)
    loops_x = np.exp(-5.0 * np.sin(np.pi * 56.0 * shifted) ** 2)
    loops_y = np.exp(-4.0 * np.sin(np.pi * 56.0 * y) ** 2)
    loop = loops_x * (0.64 + loops_y * 0.36)
    clustered = periodic_noise(size, 25, SEED + 11)
    fuzz = periodic_noise(size, 260, SEED + 12)
    height = 0.00058 * loop + 0.00010 * clustered + 0.000018 * fuzz
    albedo = 0.94 + 0.04 * (loop - loop.mean()) + 0.025 * clustered + 0.008 * fuzz
    roughness = 0.94 + 0.025 * clustered + 0.025 * fuzz
    return height, albedo, roughness


def oak(size: int):
    x, y = coordinates(size)
    flow = periodic_noise(size, 3.0, SEED + 21)
    pores = periodic_noise(size, 95, SEED + 22)
    phase = 28.0 * x + 0.65 * np.sin(2.0 * np.pi * y) + flow * 0.45
    latewood = np.exp(-20.0 * np.sin(np.pi * phase) ** 2)
    fine_grain = np.sin(2.0 * np.pi * (113.0 * x + 0.25 * np.sin(2.0 * np.pi * y)))
    broad_grain = np.sin(2.0 * np.pi * (7.0 * x + flow * 0.4))
    height = -0.00009 * latewood + 0.000012 * fine_grain + 0.000012 * pores
    albedo = 0.973 - 0.074 * latewood + 0.012 * broad_grain + 0.006 * pores
    roughness = 0.56 + 0.10 * latewood + 0.026 * pores
    return height, albedo, roughness


def plaster(size: int):
    broad = periodic_noise(size, 5, SEED + 31)
    grain = periodic_noise(size, 92, SEED + 32)
    height = 0.00018 * grain + 0.00009 * broad
    albedo = 0.983 + 0.008 * grain + 0.006 * broad
    roughness = 0.87 + 0.04 * grain
    return height, albedo, roughness


def stone(size: int):
    cloud = periodic_noise(size, 3.5, SEED + 41)
    grain = periodic_noise(size, 35, SEED + 42)
    pores = periodic_noise(size, 120, SEED + 43)
    height = 0.00014 * grain + 0.00006 * pores
    albedo = 0.953 + 0.028 * cloud + 0.016 * grain - 0.012 * np.maximum(0, pores)
    roughness = 0.67 + 0.045 * grain + 0.025 * cloud
    return height, albedo, roughness


def write_map(name: str, kind: str, values: np.ndarray):
    assert np.isfinite(values).all(), f"Nonfinite pixels: {name}/{kind}"
    pixels = np.rint(np.clip(values, 0.0, 1.0) * 255.0).astype(np.uint8)
    if kind == "albedo":
        pixels = np.repeat(pixels[:, :, None], 3, axis=2)
    image = Image.fromarray(pixels)
    destination = OUTPUT / f"{name}_{kind}.png"
    image.save(destination, optimize=True)
    print(f"{destination.relative_to(ROOT)}: {image.width} x {image.height}, {destination.stat().st_size} bytes")


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for name, size, tile_meters, generate in (
        ("linen", 1024, 0.12, linen),
        ("oak", 512, 0.8, oak),
        ("rug", 1024, 0.3, rug),
        ("plaster", 512, 1.0, plaster),
        ("stone", 512, 1.0, stone),
    ):
        height, albedo, roughness = generate(size)
        assert height.shape == (size, size)
        write_map(name, "albedo", albedo)
        write_map(name, "normal", normals_from_height(height, tile_meters))
        write_map(name, "roughness", roughness)


if __name__ == "__main__":
    main()
