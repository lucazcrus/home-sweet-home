#!/usr/bin/env python3
"""Prepare reviewed fixed furniture and subtract exactly its legacy geometry.

Normally called by build_living_room.py. The archived static source is an
immutable authoring input; regeneration never reads a previously filtered GLB.
No historical Git checkout, Blender, runtime decoder or network is required.
"""
from __future__ import annotations

import copy
import hashlib
import json
from pathlib import Path

import numpy as np
import build_living_room as common

ROOT = Path(__file__).resolve().parents[2]
STATIC_SOURCE = ROOT / 'assets/imported/living/fixed-living-source.glb'
STATIC_OUTPUT = ROOT / 'assets/legacy/fixed-living.glb'
WALL_OUTPUT = ROOT / 'assets/living/living-wall-details.glb'
MANIFEST = ROOT / 'data/living_fixed_assets.json'

FIXTURES = {
    'tv-rack': {'label': 'TV console', 'position': [6.75, .13, 17.39],
                'rotation_degrees': [0, -90, 0], 'nominal_size': [2.43, .42, .48]},
    'dining-buffet': {'label': 'Dining buffet', 'position': [8.39, .08, 13.04],
                      'rotation_degrees': [0, -180, 0], 'nominal_size': [2.36, .82, .40]},
    'dining-pendant': {'label': 'Dining pendant', 'position': [8.05, 2.25, 14.60],
                       'rotation_degrees': [0, 0, 0], 'nominal_size': [.89, 2.30, .89]},
}

# These are bounded, disjoint source regions. Only Surface_0 (fixed batch)
# is filtered; e.g. the ceramic vase on the buffet remains untouched.
REMOVED_REGIONS = {
    'dining-buffet': {'min': [7.208, .078, 12.838], 'max': [9.572, .902, 13.244], 'triangles': 300},
    'dining-pendant': {'min': [7.605, 2.244, 14.155], 'max': [8.495, 4.53, 15.045], 'triangles': 12544},
}
# The migration also baked these two dark device components into Surface_0.
# Their interactive actors replace them; retain the separate Surface_5 backlight.
MEDIA_REGIONS = {
    'living-tv': {'min': [6.6124, 1.0549, 16.5749], 'max': [6.6476, 2.0451, 18.2251], 'triangles': 300},
    'soundbar': {'min': [6.8399, .5544, 16.9499], 'max': [6.9801, .6296, 17.8501], 'triangles': 300},
}
# The source batch combines shelving and artwork with freestanding decor.
# Move only complete triangles; no crop or geometry replacement is performed.
WALL_REGIONS = {
    'artwork-frames': {'min': [9.62, 1.58, 16.49], 'max': [9.66, 2.52, 18.33],
                       'surfaces': {'Surface_0': 600, 'Surface_1': 4}},
    'dining-shelves': {'min': [7.19, 1.42, 12.70], 'max': [9.65, 3.01, 13.21],
                       'surfaces': {'Surface_0': 1632, 'Surface_2': 13280,
                                    'VisualOnly_Foliage_3': 480}},
}
RACK_NAMES = {'Rack suspenso - módulo fechado', 'Nicho do rack - fundo',
              'Nicho do rack - prateleira', 'Nicho do rack - lateral'}
DTYPES = {5121: 'u1', 5123: '<u2', 5125: '<u4', 5126: '<f4', 5120: 'i1', 5122: '<i2'}
COMPONENTS = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}


def array(document, views, accessor_index):
    accessor = document['accessors'][accessor_index]
    view = document['bufferViews'][accessor['bufferView']]
    dtype = np.dtype(DTYPES[accessor['componentType']])
    count = COMPONENTS[accessor['type']]
    return np.ndarray((accessor['count'], count), dtype=dtype,
                      buffer=views[accessor['bufferView']], offset=accessor.get('byteOffset', 0),
                      strides=(view.get('byteStride', count * dtype.itemsize), dtype.itemsize))


def cabinet_collisions(width, height, depth, buffet):
    """Closed cabinet envelope in eleven simple solids, preserving floor gaps.

    Exact dimensions follow review_woven.cabinet. Weave holes do not become
    tens of thousands of collision triangles; cabinets do not open in Home.
    Top, bottom, back, sides, front, plinth and feet remain separate solids.
    """
    foot = height * (.14 if buffet else .10)
    shell = min(.025, height * .072)
    rise = height - foot
    middle = (foot + height) / 2
    box = common.collision_box
    parts = [
        box([0, height - shell / 2, 0], [width, shell, depth]),
        box([0, foot + shell / 2, .001], [width, shell, depth - .006]),
        box([0, middle, depth * .444], [width - 2 * shell, rise - 2 * shell, .024]),
        box([0, middle, -depth / 2 + .019], [width - 2 * shell, rise - 2 * shell, .043]),
        box([0, foot * .47, .014], [width * .79, foot * .88, depth * .68]),
    ]
    for side in (-1, 1):
        parts.append(box([side * (width - shell) / 2, middle, .001],
                         [shell, rise - 2 * shell, depth - .006]))
        for end in (-1, 1):
            parts.append(box([side * width * .30, .009, end * depth * .237], [.068, .018, .060]))
    return parts


def replace_accessor(document, views, index, values):
    accessor = document['accessors'][index]
    view_index = accessor['bufferView']
    view = document['bufferViews'][view_index]
    assert accessor.get('byteOffset', 0) == 0
    assert values.dtype == np.dtype(DTYPES[accessor['componentType']])
    views[view_index] = np.ascontiguousarray(values).tobytes()
    accessor['count'] = len(values)
    if 'min' in accessor or 'max' in accessor:
        accessor['min'] = values.min(axis=0).tolist()
        accessor['max'] = values.max(axis=0).tolist()
    view['byteLength'] = len(views[view_index])
    if 'byteStride' in view:
        view['byteStride'] = values.shape[1] * values.dtype.itemsize


def region_selection(triangles, region, key):
    inside = ((triangles >= region['min']) & (triangles <= region['max'])).all(axis=2)
    selected = inside.all(axis=1)
    # Another object crossing a selection boundary is an authoring mismatch.
    # Fail rather than amputating it, creating new geometry or changing poses.
    assert not (inside.any(axis=1) & ~selected).any(), key
    return selected


def static_partition(source, source_views, selections, name):
    """Copy selected triangles and every attribute verbatim into a compact GLB."""
    result, views = copy.deepcopy(source), list(source_views)
    kept_nodes = []
    for node_index, node in enumerate(result['nodes']):
        if 'mesh' not in node:
            continue
        primitive, = result['meshes'][node['mesh']]['primitives']
        indices = array(source, source_views, primitive['indices']).reshape(-1, 3)
        selected = selections[node['name']]
        if not selected.any():
            continue
        kept_nodes.append(node_index)
        kept = indices[selected]
        positions = array(source, source_views, primitive['attributes']['POSITION'])
        retained_vertices = np.unique(kept)
        remap = np.zeros(len(positions), dtype=indices.dtype)
        remap[retained_vertices] = np.arange(len(retained_vertices), dtype=indices.dtype)
        for accessor_index in primitive['attributes'].values():
            original = array(source, source_views, accessor_index)
            retained = original[retained_vertices].copy()
            replace_accessor(result, views, accessor_index, retained)
            assert np.array_equal(retained[remap[kept]], original[kept])
        replace_accessor(result, views, primitive['indices'], remap[kept].reshape(-1, 1))
    # This original migration GLB is a single identity root with one mesh per
    # child, without animation or textures. Refuse unexpected source changes.
    roots = source['scenes'][source.get('scene', 0)]['nodes']
    assert len(roots) == 1 and source['nodes'][roots[0]]['name'] == 'Visual'
    assert source['nodes'][roots[0]]['children'] == list(range(6))
    assert all(set(node) == {'name', 'mesh'} for node in source['nodes'][:6])
    assert not source.get('animations') and not source.get('images')
    meshes = sorted({result['nodes'][i]['mesh'] for i in kept_nodes})
    accessors = sorted({index for i in meshes for primitive in result['meshes'][i]['primitives']
                        for index in [primitive['indices'], *primitive['attributes'].values()]})
    buffers = sorted({result['accessors'][i]['bufferView'] for i in accessors})
    selected = {'nodes': kept_nodes, 'meshes': meshes, 'accessors': accessors, 'bufferViews': buffers}
    remaps = {key: {old: new for new, old in enumerate(indices)} for key, indices in selected.items()}
    for key, indices in selected.items():
        result[key] = [result[key][i] for i in indices]
    for node in result['nodes']:
        node['mesh'] = remaps['meshes'][node['mesh']]
    for mesh in result['meshes']:
        for primitive in mesh['primitives']:
            primitive['indices'] = remaps['accessors'][primitive['indices']]
            primitive['attributes'] = {key: remaps['accessors'][i] for key, i in primitive['attributes'].items()}
    for accessor in result['accessors']:
        accessor['bufferView'] = remaps['bufferViews'][accessor['bufferView']]
    root_index = len(result['nodes'])
    result['nodes'].append({'name': 'Visual', 'children': list(range(root_index))})
    result['scene'] = 0
    result['scenes'] = [{'name': name, 'nodes': [root_index]}]
    result['asset']['generator'] = 'Home exact living fixed-asset partition'
    result['asset'].setdefault('extras', {}).update({
        'authoring_source': str(STATIC_SOURCE.relative_to(ROOT)),
        'authoring_sha256': hashlib.sha256(STATIC_SOURCE.read_bytes()).hexdigest(),
    })
    compact_views = [views[i] for i in buffers]
    assert result['materials'] == source['materials']
    bounds, triangles = common.geometry_bounds(result, compact_views)
    return result, compact_views, {'local_bounds': bounds, 'triangles': triangles,
                                  'surface_count': len(meshes)}


def filter_static_source():
    source, binary = common.read_glb(STATIC_SOURCE)
    views = common.decode_views(source, binary)
    retained_masks, wall_masks = {}, {}
    removed_counts, wall_counts = {}, {}
    media_components = {}
    art_faces = 0
    for node in source['nodes']:
        if 'mesh' not in node:
            continue
        name = node['name']
        primitive, = source['meshes'][node['mesh']]['primitives']
        positions = array(source, views, primitive['attributes']['POSITION'])
        indices = array(source, views, primitive['indices']).reshape(-1, 3)
        triangles = positions[indices]
        removed = np.zeros(len(indices), dtype=bool)
        walls = np.zeros(len(indices), dtype=bool)
        if name == 'Surface_0':
            for key, region in REMOVED_REGIONS.items():
                selected = region_selection(triangles, region, key)
                removed_counts[key] = int(selected.sum())
                assert removed_counts[key] == region['triangles'], (key, removed_counts[key])
                assert not (removed & selected).any()
                removed |= selected
            for key, region in MEDIA_REGIONS.items():
                selected = region_selection(triangles, region, key)
                count = int(selected.sum())
                assert count == region['triangles'], (key, count)
                assert not (removed & selected).any()
                colors = array(source, views, primitive['attributes']['COLOR_0'])[np.unique(indices[selected])]
                assert np.allclose(colors, [.01850022003054619, .024157632142305374, .024157632142305374], atol=1e-8)
                removed |= selected
                media_components[key] = {'triangles': count, 'source_surface': name,
                                         'selection_bounds': {'min': region['min'], 'max': region['max']}}
            removed_counts['media'] = sum(item['triangles'] for item in media_components.values())
            assert removed_counts['media'] == 600
        for key, region in WALL_REGIONS.items():
            selected = region_selection(triangles, region, key + '/' + name)
            expected = region['surfaces'].get(name, 0)
            assert int(selected.sum()) == expected, (key, name, int(selected.sum()))
            assert not (removed & selected).any() and not (walls & selected).any()
            if name == 'Surface_1':
                # The app restores the exact original SVG in these two frames.
                # These four untextured faces would otherwise duplicate it.
                removed |= selected
                art_faces += int(selected.sum())
            else:
                walls |= selected
                if expected:
                    wall_counts[name] = wall_counts.get(name, 0) + expected
        retained_masks[name] = ~(removed | walls)
        wall_masks[name] = walls
        assert np.all(removed.astype(int) + walls.astype(int) + retained_masks[name].astype(int) == 1)
    assert art_faces == 4
    residual, residual_views, residual_info = static_partition(source, views, retained_masks, 'fixed-living')
    wall, wall_views, wall_info = static_partition(source, views, wall_masks, 'living-wall-details')
    assert residual_info['triangles'] == 2460 and residual_info['surface_count'] == 5
    assert wall_info['triangles'] == 15992 and wall_info['surface_count'] == 3
    assert residual_info['triangles'] + wall_info['triangles'] + sum(removed_counts.values()) + art_faces == 31900
    retained = {'source_triangles': 31900, 'retained_triangles': residual_info['triangles'],
                'removed_triangles': removed_counts, 'removed_media_components': media_components,
                'replaced_artwork_triangles': art_faces,
                'separated_wall_triangles': wall_info['triangles'], 'bounds': residual_info['local_bounds']}
    wall_info['source_surface_triangles'] = wall_counts
    return residual, residual_views, retained, wall, wall_views, wall_info


def write_import(path):
    resource = 'res://' + str(path.relative_to(ROOT))
    fingerprint = hashlib.md5(resource.encode()).hexdigest()
    output = f'res://.godot/imported/{path.name}-{fingerprint}.scn'
    import_path = path.with_suffix('.glb.import')
    if import_path.exists():
        return
    template = (ROOT / 'assets/living/dining-chair.glb.import').read_text()
    lines = [line for line in template.splitlines() if not line.startswith('uid=')]
    text = '\n'.join(lines) + '\n'
    text = text.replace('res://assets/living/dining-chair.glb', resource)
    text = text.replace('res://.godot/imported/dining-chair.glb-f1ed97bbc57b4c6276a36fe0b6bc2bfe.scn', output)
    import_path.write_text(text)


def build_fixed_assets(source=None, decoded=None):
    if source is None:
        source, binary = common.read_glb(common.SOURCE)
        decoded = common.decode_views(source, binary)
    objects = []
    for key, placement in FIXTURES.items():
        document, views, bounds, triangles = common.extract(source, decoded, key, key)
        destination = common.OUTPUT / (key + '.glb')
        common.write_glb(destination, document, views)
        write_import(destination)
        is_pendant = key == 'dining-pendant'
        entry = {
            'id': key, 'asset': 'res://' + str(destination.relative_to(ROOT)),
            **placement, 'room': 'living', 'category': 'pendant' if is_pendant else 'fixed',
            'collision': not is_pendant,
            'collision_parts': [] if is_pendant else cabinet_collisions(
                placement['nominal_size'][0], placement['nominal_size'][1], placement['nominal_size'][2], key == 'dining-buffet'),
            'material_profile': 'living_reviewed', 'local_bounds': bounds,
            'triangles': triangles, 'surface_count': sum(len(mesh['primitives']) for mesh in document['meshes']),
            'bytes': destination.stat().st_size, 'sha256': hashlib.sha256(destination.read_bytes()).hexdigest(),
            'materials': [material['name'] for material in document['materials']],
            'texture_count': len(document['images']),
        }
        if is_pendant:
            entry.update({'interaction_id': 'living-pendant',
                          'interaction_anchor': [8.05, 2.47, 14.60],
                          'interaction_local_bounds': {'min': [-.445, -.01, -.445], 'max': [.445, .46, .445]}})
        objects.append(entry)
    document, views, retained, wall, wall_views, wall_info = filter_static_source()
    common.write_glb(STATIC_OUTPUT, document, views)
    common.write_glb(WALL_OUTPUT, wall, wall_views)
    write_import(WALL_OUTPUT)
    home = json.loads((ROOT / 'data/home_source.json').read_text())
    rack = [copy.deepcopy(item) for item in home['model']['objects']
            if item.get('group') == 'Marcenaria fixa' and item['name'] in RACK_NAMES]
    assert len(rack) == 6
    count = sum(item['triangles'] for item in objects)
    surfaces = sum(item['surface_count'] for item in objects)
    assert count == 106972 and surfaces == 14
    manifest = {
        'schema_version': 1, 'generator': 'tools/blender/build_living_fixed.py',
        'source': {'asset': str(common.SOURCE.relative_to(ROOT)),
                   'sha256': hashlib.sha256(common.SOURCE.read_bytes()).hexdigest(),
                   'original_static_asset': str(STATIC_SOURCE.relative_to(ROOT)),
                   'original_static_sha256': hashlib.sha256(STATIC_SOURCE.read_bytes()).hexdigest()},
        'assets': objects, 'replaced_architecture': rack,
        'wall_details': {'id': 'living-wall-details', 'label': 'Original living frames and dining shelves',
                         'asset': 'res://' + str(WALL_OUTPUT.relative_to(ROOT)),
                         'position': [0, 0, 0], 'rotation_degrees': [0, 0, 0],
                         'room': 'living', 'category': 'wall_detail', 'collision': True,
                         'collision_parts': [], 'material_profile': 'legacy',
                         'bytes': WALL_OUTPUT.stat().st_size,
                         'sha256': hashlib.sha256(WALL_OUTPUT.read_bytes()).hexdigest(),
                         **wall_info},
        'filtered_legacy': {'asset': 'res://' + str(STATIC_OUTPUT.relative_to(ROOT)),
                            'bytes': STATIC_OUTPUT.stat().st_size,
                            'sha256': hashlib.sha256(STATIC_OUTPUT.read_bytes()).hexdigest(),
                            **retained},
        'budget': {'max_triangles': 110000, 'max_surfaces': 14,
                   'triangles': count, 'surfaces': surfaces,
                   'box_colliders': sum(len(item['collision_parts']) for item in objects),
                   'replaced_architecture_triangles': 72,
                   'redistributed_wall_triangles': wall_info['triangles'],
                   'redistributed_wall_surfaces': wall_info['surface_count'],
                   'replaced_artwork_triangles': 4,
                   'removed_media_triangles': 600,
                   'net_added_triangles': count - 12844 - 72 - 4 - 600},
        'notes': [
            'Three fixed reviewed templates; original IDs, room layout and saved furniture poses remain unchanged.',
            'Suppress only the six exact original architecture signatures in replaced_architecture; preserve the TV panel and light strip.',
            'The original buffet, pendant, old TV, placeholder soundbar and four untextured artwork faces are removed from the immutable archived static input; all retained triangle attributes are copied exactly.',
            'The 600 removed media triangles are replaced by interactive actors; their separate runtime geometry is outside this fixed-asset budget.',
            'Original frames and dining shelves with books and plants move intact into a separate wall_detail asset; they follow hidden-wall cutaways without affecting freestanding decor.',
            'Original TV backlight, console accessories, buffet vase and unrelated foliage remain in the filtered static asset.',
            'Cabinets use eleven compound boxes each instead of collision triangles for their detailed cane weave; pendant interaction is nonblocking.',
            'Regeneration is deterministic and never filters an already-filtered runtime file.',
        ],
    }
    MANIFEST.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + '\n')
    print('HOME_REVIEWED_FIXED', count, 'triangles', surfaces, 'surfaces; removed',
          retained['removed_triangles'], 'from original static geometry', flush=True)
    return manifest


if __name__ == '__main__':
    build_fixed_assets()
