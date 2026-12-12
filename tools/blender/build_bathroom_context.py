#!/usr/bin/env python3
"""Trim only patio foliage that penetrated the primary bathroom wall.

The legacy patio-site GLB remains immutable. Positions, normals, UVs and vertex
colors of every wholly retained triangle stay byte-exact. Newly intersected
edge vertices interpolate attributes; new normals are normalized. The cut
plane is 20 mm inside the original wall, so no outdoor-facing cut is exposed.
"""
from __future__ import annotations

import copy
import hashlib
import json
from pathlib import Path

import numpy as np

from bath_geometry import write_import
import build_living_room as common
import build_living_fixed as fixed


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'assets/legacy/patio-site.glb'
OUTPUT = ROOT / 'assets/bathrooms/patio-context.glb'
MANIFEST = ROOT / 'data/bathroom_context.json'
SOURCE_SHA = '377296393d85d9ffcc1eb0ddffe81f13fc60ebdff86b01f554b617e984be45ba'
CLIP_Z = 3.49
TARGETS = {'VisualOnly_Foliage_1': (1104, 1114), 'Surface_2': (3840, 3838)}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def clip_primitive(document, views, primitive):
    original = {key: fixed.array(document, views, index).copy()
                for key, index in primitive['attributes'].items()}
    indices = fixed.array(document, views, primitive['indices']).reshape(-1, 3).copy()
    vertices = {key: list(values) for key, values in original.items()}
    inside = original['POSITION'][:, 2] >= CLIP_Z
    edge_cache = {}
    kept, unchanged = [], []
    dropped = crossed = 0

    def intersection(a, b):
        edge = tuple(sorted((int(a), int(b))))
        if edge in edge_cache:
            return edge_cache[edge]
        p, q = original['POSITION'][a].astype(float), original['POSITION'][b].astype(float)
        t = float((CLIP_Z - p[2]) / (q[2] - p[2]))
        assert 0 <= t <= 1
        new_index = len(vertices['POSITION'])
        for key, values in original.items():
            value = values[a].astype(float) * (1 - t) + values[b].astype(float) * t
            if key == 'POSITION':
                value[2] = CLIP_Z
            elif key == 'NORMAL':
                value /= max(float(np.linalg.norm(value)), 1e-12)
            vertices[key].append(value.astype(values.dtype))
        edge_cache[edge] = new_index
        return new_index

    for row, triangle in enumerate(indices):
        count = int(inside[triangle].sum())
        if count == 3:
            unchanged.append((row, len(kept)))
            kept.append(tuple(triangle))
            continue
        if count == 0:
            dropped += 1
            continue
        crossed += 1
        polygon = []
        previous = int(triangle[-1])
        for current in map(int, triangle):
            if inside[current] != inside[previous]:
                polygon.append(intersection(previous, current))
            if inside[current]:
                polygon.append(current)
            previous = current
        assert len(polygon) in (3, 4)
        for j in range(1, len(polygon) - 1):
            kept.append((polygon[0], polygon[j], polygon[j + 1]))

    expanded = {key: np.asarray(values, dtype=original[key].dtype) for key, values in vertices.items()}
    kept = np.asarray(kept, dtype=indices.dtype)
    # Remove now-unused interior vertices so import-time AABBs cannot continue
    # to include invisible tips. Vertex values themselves remain untouched.
    used = np.unique(kept)
    assert len(used) <= np.iinfo(indices.dtype).max
    remap = np.zeros(len(expanded['POSITION']), dtype=indices.dtype)
    remap[used] = np.arange(len(used), dtype=indices.dtype)
    mapped = remap[kept]
    result = {key: values[used] for key, values in expanded.items()}
    assert float(result['POSITION'][:, 2].min()) >= CLIP_Z - 1e-6
    before, after = np.asarray(unchanged, dtype=int).T
    for key, values in result.items():
        assert np.array_equal(values[mapped[after]], original[key][indices[before]]), key
    original_kept = used[used < len(original['POSITION'])]
    for key in result:
        assert np.array_equal(result[key][remap[original_kept]], original[key][original_kept]), key
    positions = result['POSITION'][mapped]
    areas = np.linalg.norm(np.cross(positions[:, 1] - positions[:, 0], positions[:, 2] - positions[:, 0]), axis=1)
    assert np.all(areas > 1e-12)
    for key, accessor in primitive['attributes'].items():
        fixed.replace_accessor(document, views, accessor, result[key])
    fixed.replace_accessor(document, views, primitive['indices'], mapped.reshape(-1, 1))
    return {'source_triangles': len(indices), 'output_triangles': len(kept),
            'unchanged_triangles': len(unchanged), 'clipped_source_triangles': crossed,
            'discarded_source_triangles': dropped, 'intersection_vertices': len(edge_cache),
            'retained_original_vertex_count': len(original_kept),
            'all_unchanged_triangle_attributes_byte_exact': True,
            'all_retained_original_vertex_attributes_byte_exact': True,
            'bounds': {'min': result['POSITION'].min(axis=0).tolist(),
                       'max': result['POSITION'].max(axis=0).tolist()}}


def build():
    assert digest(SOURCE) == SOURCE_SHA, 'Original patio-site source changed; review the clipping region first'
    original, binary = common.read_glb(SOURCE)
    source_views = common.decode_views(original, binary)
    document, views = copy.deepcopy(original), list(source_views)
    assert not document.get('images') and not document.get('animations')
    account = {}
    for node in document['nodes']:
        if 'mesh' not in node:
            continue
        assert set(node) == {'name', 'mesh'}, 'Clipping expects source world coordinates and identity nodes'
        primitive, = document['meshes'][node['mesh']]['primitives']
        if node['name'] in TARGETS:
            info = clip_primitive(document, views, primitive)
            assert (info['source_triangles'], info['output_triangles']) == TARGETS[node['name']]
            account[node['name']] = info
        else:
            assert node['name'] == 'Surface_0'
            for index in [primitive['indices'], *primitive['attributes'].values()]:
                view = document['accessors'][index]['bufferView']
                assert views[view] == source_views[view]
            assert len(fixed.array(document, views, primitive['indices'])) // 3 == 11024
    assert document['materials'] == original['materials'] and document['nodes'] == original['nodes']
    document['asset']['generator'] = 'Home bounded patio foliage clearance'
    document['asset']['extras'] = {'source': str(SOURCE.relative_to(ROOT)), 'source_sha256': SOURCE_SHA,
                                   'clip_min_z': CLIP_Z, 'wall_min_z': 3.47, 'wall_max_z': 3.63}
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    common.write_glb(OUTPUT, document, views)
    write_import(OUTPUT)
    bounds, triangles = common.geometry_bounds(document, views)
    assert triangles == 15976
    manifest = {
        'schema_version': 1, 'generator': 'tools/blender/build_bathroom_context.py',
        'objects': {}, 'assets': [], 'replaced_architecture': [], 'light_fixtures': [],
        'source': {'asset': str(SOURCE.relative_to(ROOT)), 'sha256': SOURCE_SHA,
                   'geometry': 'src/patio.ts at 7f52da2f8058088a1c78a056a194e92634ce25ea',
                   'triangles': 15968, 'surface_count': 3, 'original_asset_unchanged': True},
        'replaced_static': [{'source': 'res://' + str(SOURCE.relative_to(ROOT)),
                             'replacement': 'res://' + str(OUTPUT.relative_to(ROOT)),
                             'material_profile': 'legacy', 'category': 'site', 'collision': False}],
        'clip': {'axis': 'z', 'minimum': CLIP_Z, 'wall_inside': 3.47, 'wall_outside': 3.63,
                 'scope': ['VisualOnly_Foliage_1', 'Surface_2'],
                 'unchanged_surface': 'Surface_0', 'unchanged_surface_triangles': 11024,
                 'reason': 'Original garden leaves and stems crossed the bathroom south wall'},
        'geometry': {'asset': 'res://' + str(OUTPUT.relative_to(ROOT)),
                     'triangles': triangles, 'surface_count': 3, 'texture_count': 0,
                     'local_bounds': bounds, 'bytes': OUTPUT.stat().st_size, 'sha256': digest(OUTPUT)},
        'source_accounting': account,
    }
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
    assert digest(SOURCE) == SOURCE_SHA
    print('Patio bathroom context:', triangles, 'triangles, 3 surfaces, no collision;',
          'all untouched triangle attributes verified byte-exact')


if __name__ == '__main__':
    build()
