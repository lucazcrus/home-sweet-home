#!/usr/bin/env python3
"""Restore the original soundbar as a small ordinary GLB for the native app.

The source and placement are the existing Home media assets, not a new model.
Only transport Meshopt compression is decoded; source geometry/maps are kept.
"""
from pathlib import Path
import hashlib
import json
import build_living_room as pipeline

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'assets/imported/media/devices.glb'
DESTINATION = ROOT / 'assets/media/soundbar.glb'


def main():
    document, binary = pipeline.read_glb(SOURCE)
    decoded = pipeline.decode_views(document, binary)
    pipeline.TINT_MATERIALS['living-soundbar'] = []
    asset, views, bounds, triangles = pipeline.extract(document, decoded, 'living-soundbar', 'soundbar · export')
    assert triangles < 12000, triangles
    assert bounds['min'][1] > -0.002 and bounds['max'][1] < 0.074, bounds
    assert bounds['max'][0] - bounds['min'][0] < 1.24, bounds
    # The imported mesh is fixed on the console, so no broad tint normalization
    # or upholstery refinishing is applied to this source's materials.
    DESTINATION.parent.mkdir(parents=True, exist_ok=True)
    pipeline.write_glb(DESTINATION, asset, views)
    info = {
        'schema_version': 1,
        'generator': 'tools/blender/build_media_device.py',
        'source': {'asset': str(SOURCE.relative_to(ROOT)), 'sha256': hashlib.sha256(SOURCE.read_bytes()).hexdigest()},
        'source_placement': 'src/media-devices.ts at 7f52da2f8058088a1c78a056a194e92634ce25ea',
        'soundbar': {'asset': 'res://assets/media/soundbar.glb', 'position': [6.82, 0.551, 17.40], 'yaw_degrees': 90,
                     'local_bounds': bounds, 'triangles': triangles,
                     'surface_count': sum(len(m['primitives']) for m in asset['meshes']), 'bytes': DESTINATION.stat().st_size},
        'tv': {'position': [6.63, 1.55, 17.40], 'case_size': [0.035, 0.99, 1.65], 'screen_size': [1.618, 0.958],
               'note': 'Native TV geometry preserves the original envelope; the fixed-asset partition removes the 300-triangle static TV and 300-triangle soundbar placeholder to prevent duplication.'},
    }
    (ROOT/'data/media_devices.json').write_text(json.dumps(info, indent=2, ensure_ascii=False)+'\n')
    print(json.dumps(info['soundbar']))


if __name__ == '__main__':
    main()
