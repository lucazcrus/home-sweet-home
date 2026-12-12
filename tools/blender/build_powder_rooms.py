#!/usr/bin/env python3
"""Build Home's two compact powder rooms at their original metric coordinates.

The original 7f52da2 office-door.ts is the dimensional reference. This builder
refines its fittings without moving them. The guest door/frame is extracted
verbatim from the immutable legacy batch; the office's separate hidden door is
not part of this build. The existing NumPy/Pillow/meshoptimizer authoring tools
are development dependencies, never runtime dependencies.
"""
from __future__ import annotations

import copy
import hashlib
import json
import math
from pathlib import Path

import numpy as np

from bath_geometry import Scene, collision_box, rounded_rect_loop, write_import
import build_living_room as common
import build_living_fixed as fixed


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / 'assets/bathrooms'
MANIFEST = ROOT / 'data/powder_room_assets.json'
MAPS = ROOT / 'assets/materials'
SOURCE_COMMIT = '7f52da2f8058088a1c78a056a194e92634ce25ea'
ROOMS = {
    'officeBath': {'prefix': 'office', 'label': 'Office powder room', 'basin_x': 8.1, 'z': 0.0,
                   'bounds': {'x1': 6.78, 'x2': 9.85, 'z1': .15, 'z2': 1.48}},
    'guestBath': {'prefix': 'guest', 'label': 'Guest powder room', 'basin_x': 8.75, 'z': 10.67,
                  'bounds': {'x1': 7.15, 'x2': 9.85, 'z1': 10.85, 'z2': 12.25}},
}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def materials(scene):
    """Same neutral oak/stone/linen map family as the other reviewed rooms."""
    def mapped(name, prefix, roughness, color=(1, 1, 1), normal_scale=.35):
        return scene.material(name, color=color, roughness=roughness,
                              albedo=MAPS / f'{prefix}_albedo.png',
                              normal=MAPS / f'{prefix}_normal.png',
                              roughness_texture=MAPS / f'{prefix}_roughness.png', normal_scale=normal_scale)
    return {
        'ceramic': scene.material('powder_porcelain_ivory', (.84, .81, .75), roughness=.23),
        # The shared albedo is a neutral, tintable grain map. Give it the
        # house's natural oak color explicitly instead of leaving it white.
        'oak': mapped('powder_oak', 'oak', .72, (.42, .27, .14), normal_scale=.14),
        'stone': mapped('powder_honed_stone', 'stone', .85, (.89, .86, .79)),
        'metal': scene.material('powder_brushed_nickel', (.60, .62, .58), roughness=.28, metallic=.96),
        'dark': scene.material('powder_recess', (.025, .029, .026), roughness=.56),
        'mirror': scene.material('powder_mirror', (.82, .86, .83), roughness=.055, metallic=1),
        'light': scene.material('light', (.91, .85, .73), roughness=.47, emissive=(0, 0, 0)),
        'towel': mapped('powder_linen_towel', 'linen', 1, (.92, .90, .85)),
        'water': scene.material('powder_wc_water', (.31, .38, .35), roughness=.08),
        'soap': scene.material('powder_soap_stoneware', (.27, .32, .25), roughness=.48),
    }


def ellipse(rx, rz, y, x, z, count=80):
    angles = np.arange(count) * 2 * math.pi / count
    return np.column_stack((x + rx * np.cos(angles), np.full(count, y), z + rz * np.sin(angles)))


def rounded_ring(width, depth, radius, y, x, z, count=8):
    loop = rounded_rect_loop(width, depth, radius, count)
    return np.column_stack((loop[:, 0] + x, np.full(len(loop), y), loop[:, 1] + z))


def toilet(scene, mats, offset):
    """Real outer/inner ceramic shell, open seat and recessed water plane.

    All parts fit the historical toilet envelope: X 9.0261..9.735,
    Y .06...919, Z .58..1.02 (+ room offset). The bowl still faces -X.
    """
    ceramic, metal, dark = mats['ceramic'], mats['metal'], mats['dark']
    z = .8 + offset
    # The historical pedestal was a solid box ending at .40 m: leaving that
    # inside a hollow bowl would visibly plug it. Its floor footprint stays
    # fixed while the new support tapers below the actual bowl floor.
    pedestal = [rounded_ring(w, d, r, y, 9.35, z) for w, d, r, y in [
        (.36, .25, .060, .060), (.39, .28, .065, .077),
        (.386, .276, .064, .120), (.336, .240, .058, .185),
        (.267, .190, .048, .244), (.220, .158, .040, .275),
    ]]
    scene.loft('WC tapered pedestal', pedestal, ceramic, cap_start=True, cap_end=True)
    profile = [
        (.105, .078, .18, 9.35), (.118, .086, .205, 9.345),
        (.153, .112, .257, 9.33), (.196, .147, .325, 9.31),
        (.224, .169, .395, 9.295), (.232, .175, .434, 9.29),
        (.230, .174, .450, 9.29), (.222, .164, .458, 9.29),
        (.200, .147, .458, 9.29), (.192, .141, .444, 9.29),
        (.174, .125, .397, 9.297), (.136, .096, .345, 9.312),
        (.082, .056, .301, 9.335), (.042, .032, .284, 9.345),
        (.012, .010, .282, 9.345),
    ]
    scene.loft('WC hollow glazed bowl', [ellipse(rx, rz, y, x, z) for rx, rz, y, x in profile],
               ceramic, cap_start=True, cap_end=True)
    scene.box('WC rear ceramic cistern support', (9.585, .395, z), (.18, .16, .21),
              ceramic, bevel=.035, segments=4)
    seat = [
        (.252, .194, .449), (.260, .200, .454), (.2639, .203, .470),
        (.262, .201, .487), (.254, .194, .498), (.246, .186, .501),
        (.208, .156, .501), (.199, .149, .495), (.1963, .147, .480),
        (.198, .149, .459), (.207, .156, .449), (.252, .194, .449),
    ]
    scene.loft('WC continuous open oval seat', [ellipse(rx, rz, y, 9.29, z) for rx, rz, y in seat], ceramic)
    scene.cylinder('WC recessed water', (9.345, .284, z), (9.345, .286, z), .038,
                   mats['water'], sides=48)
    # The tank, its lid and split button match the original maximum envelope.
    scene.box('WC cistern', (9.65, .67, z), (.15, .43, .41), ceramic, bevel=.035, segments=5)
    scene.box('WC cistern lid seam', (9.65, .8815, z), (.147, .003, .406), dark, bevel=.001, segments=1)
    scene.box('WC cistern lid', (9.65, .895, z), (.17, .027, .44), ceramic, bevel=.012, segments=4)
    for x in (9.630, 9.650):
        scene.cylinder('WC dual flush button', (x, .907, z), (x, .919, z), .0105, metal, sides=32)
    for dz in (-.069, .069):
        scene.cylinder('WC seat hinge', (9.527, .471, z + dz - .015),
                       (9.527, .471, z + dz + .015), .013, metal, sides=20)
        scene.box('WC seat hinge shoe', (9.535, .458, z + dz), (.030, .013, .035),
                  ceramic, bevel=.006, segments=2)
    # A few simple solids preserve the seat opening instead of a whole WC AABB.
    parts = [
        collision_box((9.35, .1675, z), (.35, .215, .25)),
        collision_box((9.585, .395, z), (.15, .16, .19)),
        collision_box((9.65, .67, z), (.15, .43, .41)),
        collision_box((9.65, .895, z), (.17, .027, .44)),
        collision_box((9.335, .277, z), (.13, .018, .08)),
    ]
    for dz in (-.151, .151):
        parts.append(collision_box((9.29, .410, z + dz), (.36, .075, .040)))
        parts.append(collision_box((9.29, .476, z + dz + math.copysign(.026, dz)), (.38, .050, .046)))
    for dx in (-.207, .207):
        parts.append(collision_box((9.29 + dx, .411, z), (.049, .073, .205)))
        parts.append(collision_box((9.29 + dx + math.copysign(.023, dx), .476, z), (.060, .050, .242)))
    return parts


def vanity(scene, mats, x, offset):
    """A 720 x 340 x 90 mm floating piece, with real sink depth above it."""
    oak, stone, dark, ceramic, metal = (mats[k] for k in ('oak', 'stone', 'dark', 'ceramic', 'metal'))
    z = .425 + offset
    # The 90-mm source shelf becomes a shallow drawer. Stone cap, grain-facing
    # edge and 2-mm reveal stay entirely inside its previous box.
    scene.box('Vanity oak carcass', (x, .841, z), (.72, .072, .34), oak, bevel=.004, segments=3, uv_scale=5)
    scene.box('Vanity recessed drawer reveal', (x, .842, z + .163), (.688, .049, .006), dark, bevel=.001, segments=1)
    scene.box('Vanity drawer face left', (x - .171, .843, z + .167), (.337, .043, .006), oak,
              bevel=.002, segments=2, uv_scale=5)
    scene.box('Vanity drawer face right', (x + .171, .843, z + .167), (.337, .043, .006), oak,
              bevel=.002, segments=2, uv_scale=5)
    scene.box('Vanity beveled honed stone cap', (x, .883, z), (.72, .024, .34), stone,
              bevel=.004, segments=3, uv_scale=2)
    # Smooth external radii, an actual 75-mm-deep recess and rounded inner rim.
    # The maximum remains .49 x .27 x .105 m, at the source .45-m Z center.
    bz = .45 + offset
    sections = [
        (.400, .202, .030, .895), (.438, .228, .035, .900),
        (.469, .251, .042, .928), (.486, .266, .047, .970),
        (.490, .270, .048, .991), (.486, .266, .047, 1.000),
        (.464, .244, .039, 1.000), (.456, .236, .038, .991),
        (.451, .232, .038, .971), (.431, .213, .036, .939),
        (.398, .184, .035, .921), (.310, .128, .032, .917),
    ]
    rings = [rounded_ring(w, d, r, y, x, bz) for w, d, r, y in sections]
    scene.loft('Vanity hollow ceramic basin', rings, ceramic, cap_start=True, cap_end=True)
    scene.cylinder('Basin drain recess', (x, .917, bz), (x, .918, bz), .022, dark, sides=32)
    scene.cylinder('Basin push drain', (x, .919, bz), (x, .922, bz), .017, metal, sides=32)
    # Bent round spout, rather than an angular box; all dimensions stay inside
    # the previous source cylinder/spout footprint and 1.156-m height.
    tz = .285 + offset
    scene.cylinder('Tap mounting collar', (x, .895, tz), (x, .902, tz), .013, metal, sides=32)
    scene.cylinder('Tap stem', (x, .900, tz), (x, 1.112, tz), .0105, metal, sides=32)
    points = [(x, 1.087, tz), (x, 1.112, tz), (x, 1.130, tz + .005),
              (x, 1.142, tz + .016), (x, 1.147, tz + .033),
              (x, 1.147, tz + .090), (x, 1.146, tz + .126),
              (x, 1.141, tz + .145), (x, 1.133, tz + .155)]
    scene.tube('Tap curved spout', points, .009, metal, sides=24)
    scene.cylinder('Tap aerator', (x, 1.134, tz + .155), (x, 1.125, tz + .155), .0075, dark, sides=24)
    scene.box('Tap small lever', (x, 1.092, tz + .018), (.025, .012, .040), metal,
              bevel=.005, segments=3)
    # Small countertop objects use the unused side strips; no circulation
    # envelope is expanded and no new measured house fixture is implied.
    for i in range(3):
        scene.box('Folded linen hand towel', (x - .302, .900 + i * .007, .423 + offset),
                  (.096, .007, .186), mats['towel'], bevel=.003, segments=2, uv_scale=5)
    scene.box('Towel stitched hem', (x - .302, .919, .505 + offset), (.092, .002, .009),
              mats['towel'], bevel=.0008, segments=1, uv_scale=5)
    sx, sz = x + .302, .411 + offset
    scene.lathe('Stoneware soap dispenser', [(.022, .895), (.029, .900), (.030, .912),
                 (.030, .987), (.026, .999), (.012, 1.003), (.012, 1.012)],
                mats['soap'], center=(sx, 0, sz), sides=40)
    scene.cylinder('Soap pump collar', (sx, 1.004, sz), (sx, 1.016, sz), .013, metal, sides=24)
    scene.box('Soap pump', (sx, 1.024, sz + .010), (.015, .012, .040), metal, bevel=.004, segments=2)
    # Sink shell is split into walls/floor so a ray really reaches the recess.
    parts = [collision_box((x, .850, z), (.72, .09, .34)),
             collision_box((x, .911, bz), (.398, .022, .184))]
    for dx in (-.232, .232):
        parts.append(collision_box((x + dx, .957, bz), (.026, .086, .230)))
    for dz in (-.123, .123):
        parts.append(collision_box((x, .957, bz + dz), (.456, .086, .024)))
    return parts


def mirror(scene, mats, x, offset):
    """Thin north-wall mirror and independent light lens, both facing +Z."""
    # Visible mirror plane sits clear of its 5-mm metal border. The old full
    # envelope (.65 x .82 x .012, y 1.67) is conserved.
    z = .253 + offset
    scene.box('Mirror backing', (x, 1.67, z - .002), (.65, .82, .008), mats['dark'], bevel=.004, segments=2)
    for dx in (-.3225, .3225):
        scene.box('Mirror vertical metal frame', (x + dx, 1.67, z), (.005, .82, .012),
                  mats['metal'], bevel=.0015, segments=2)
    for y in (1.2625, 2.0775):
        scene.box('Mirror horizontal metal frame', (x, y, z), (.64, .005, .012),
                  mats['metal'], bevel=.0015, segments=2)
    front = z + .0061
    # glTF front-face winding has outward +Z normal; reflection code can use
    # the exact front plane and inner dimensions from mirrors below.
    scene.mesh('Mirror reflective front', [(x - .317, 1.268, front), (x + .317, 1.268, front),
                                         (x + .317, 2.072, front), (x - .317, 2.072, front)],
               [(0, 1, 2), (0, 2, 3)], mats['mirror'], normals=[(0, 0, 1)] * 4,
               uvs=[(0, 1), (1, 1), (1, 0), (0, 0)])
    scene.box('Mirror LED profile', (x, 2.12, .280 + offset), (.65, .018, .018),
              mats['metal'], bevel=.003, segments=2)
    scene.box('Mirror LED opal front lens', (x, 2.12, .2895 + offset), (.632, .012, .0015),
              mats['light'], bevel=.0005, segments=2)
    return [collision_box((x, 1.67, z), (.65, .82, .012))]


def guest_context():
    """Keep exactly sixty source door/frame/handle triangles and all attributes.

    Surface_2 originally mixes a rounded oak vanity (300 triangles) with five
    ordinary box components (60). Its X-separated door group is copied, never
    recreated or reassigned a wood material. No other source geometry survives.
    """
    source_path = ROOT / 'assets/legacy/fixed-guestBath.glb'
    document, binary = common.read_glb(source_path)
    views = common.decode_views(document, binary)
    node = next(n for n in document['nodes'] if n.get('name') == 'Surface_2')
    primitive, = document['meshes'][node['mesh']]['primitives']
    positions = fixed.array(document, views, primitive['attributes']['POSITION'])
    indices = fixed.array(document, views, primitive['indices']).reshape(-1, 3)
    chosen = (positions[indices, 0] < 8.30).all(axis=1)
    assert int(chosen.sum()) == 60 and len(indices) == 360, 'Guest source door geometry changed'
    assert not (((positions[indices, 0] < 8.30).any(axis=1)) & ~chosen).any()
    selected = indices[chosen]
    used = np.unique(selected)
    remap = np.zeros(len(positions), dtype=indices.dtype)
    remap[used] = np.arange(len(used), dtype=indices.dtype)
    output = {'asset': {'version': '2.0', 'generator': 'Home exact guest powder-room door partition',
                        'extras': {'source_asset': str(source_path.relative_to(ROOT)),
                                   'source_sha256': digest(source_path), 'retained_triangles': 60}},
              'scene': 0, 'scenes': [{'nodes': [0]}],
              'nodes': [{'name': 'GuestDoorContext', 'children': [1]},
                        {'name': 'PreservedDoorPaintAndHandle', 'mesh': 0}],
              'meshes': [{'name': 'GuestDoorContext', 'primitives': []}],
              'materials': [copy.deepcopy(document['materials'][primitive['material']])],
              'bufferViews': [], 'accessors': []}
    # The original vertex colors include ivory paint and dark handle. Naming
    # this mixed surface oak would incorrectly invite future wood treatment.
    output['materials'][0]['name'] = 'guest_preserved_door_vertex_colors'
    buffers = []
    new_primitive = {'mode': 4, 'attributes': {}, 'material': 0}
    for key, old_index in [*primitive['attributes'].items(), ('indices', primitive['indices'])]:
        old = fixed.array(document, views, old_index)
        values = remap[selected].reshape(-1, 1) if key == 'indices' else old[used].copy()
        if key != 'indices':
            assert np.array_equal(values[remap[selected]], old[selected]), key
        accessor = copy.deepcopy(document['accessors'][old_index])
        accessor.pop('byteOffset', None)
        accessor.update({'bufferView': len(buffers), 'count': len(values)})
        if 'min' in accessor or 'max' in accessor:
            accessor['min'], accessor['max'] = values.min(axis=0).tolist(), values.max(axis=0).tolist()
        data = np.ascontiguousarray(values).tobytes()
        output['bufferViews'].append({'buffer': 0, 'byteLength': len(data), 'target': 34963 if key == 'indices' else 34962})
        index = len(output['accessors'])
        output['accessors'].append(accessor)
        if key == 'indices':
            new_primitive['indices'] = index
        else:
            new_primitive['attributes'][key] = index
        buffers.append(data)
    output['meshes'][0]['primitives'].append(new_primitive)
    path = OUTPUT / 'guest-door-context.glb'
    common.write_glb(path, output, buffers)
    write_import(path)
    bounds, triangles = common.geometry_bounds(output, buffers)
    assert triangles == 60
    parts = [collision_box((x, 1.145, 10.85), (.035, 2.18, .16)) for x in (7.37, 8.19)]
    parts.extend([collision_box((7.78, 2.24, 10.85), (.86, .06, .16)),
                  collision_box((7.415, 1.115, 11.275), (.045, 2.10, .75))])
    return {'id': 'guest-powder-door-context', 'label': 'Original guest powder-room open door and frame',
            'asset': 'res://assets/bathrooms/guest-door-context.glb', 'room': 'guestBath',
            'category': 'fixed', 'position': [0, 0, 0], 'rotation_degrees': [0, 0, 0],
            'material_profile': 'authored', 'collision': True, 'collision_parts': parts,
            'triangles': triangles, 'surface_count': 1, 'texture_count': 0, 'component_count': 5,
            'local_bounds': bounds, 'bytes': path.stat().st_size, 'sha256': digest(path),
            'source': {'asset': str(source_path.relative_to(ROOT)), 'sha256': digest(source_path),
                       'surface': 'Surface_2', 'triangles_before': 360, 'retained_triangles': 60,
                       'removed_vanity_triangles': 300, 'all_vertex_attributes_preserved': True}}


def build():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    fixtures = json.loads((ROOT / 'data/light_fixtures.json').read_text())
    if isinstance(fixtures, dict):
        fixtures = fixtures.get('fixtures', fixtures.get('lights', []))
    manifest = {'schema_version': 1, 'generator': 'tools/blender/build_powder_rooms.py',
                'source': {'commit': SOURCE_COMMIT, 'geometry': 'src/office-door.ts:addOfficeLavabo/addGuestLavabo',
                           'layout': 'data/home_source.json', 'coordinate_system': 'Godot XYZ, meters, Y up'},
                'objects': {}, 'assets': [], 'replaced_static': [], 'replaced_architecture': [],
                'light_fixtures': [], 'mirrors': [], 'source_accounting': [],
                'budget': {'max_triangles_per_room': 60000, 'max_surfaces_per_room': 25,
                           'physics': 'compound boxes; no per-triangle detail collision'}}
    for room, spec in ROOMS.items():
        scene = Scene(spec['label'] + ' reviewed fittings')
        mats = materials(scene)
        parts = toilet(scene, mats, spec['z'])
        parts += vanity(scene, mats, spec['basin_x'], spec['z'])
        parts += mirror(scene, mats, spec['basin_x'], spec['z'])
        path = OUTPUT / (spec['prefix'] + '-powder-fittings.glb')
        stats = scene.write(path)
        assert stats['triangles'] < 60000 and stats['surface_count'] < 25
        entry = {'id': spec['prefix'] + '-powder-fittings', 'label': spec['label'] + ' reviewed fittings',
                 'asset': 'res://' + str(path.relative_to(ROOT)), 'room': room, 'category': 'fixed',
                 'position': [0, 0, 0], 'rotation_degrees': [0, 0, 0], 'material_profile': 'authored',
                 'collision': True, 'collision_parts': parts, **stats}
        manifest['assets'].append(entry)
        source_path = ROOT / f'assets/legacy/fixed-{room}.glb'
        old_doc, old_bin = common.read_glb(source_path)
        _, old_triangles = common.geometry_bounds(old_doc, common.decode_views(old_doc, old_bin))
        assert old_triangles == (4856 if room == 'guestBath' else 4796)
        manifest['replaced_static'].append({'source': 'res://' + str(source_path.relative_to(ROOT)), 'replacement': ''})
        manifest['source_accounting'].append({
            'room': room, 'asset': str(source_path.relative_to(ROOT)), 'sha256': digest(source_path),
            'source_triangles': old_triangles, 'replaced_fixture_triangles': 4796,
            'preserved_context_triangles': 60 if room == 'guestBath' else 0,
            'room_bounds_unchanged': spec['bounds'],
            'vanity_envelope': {'center': [spec['basin_x'], .85, .425 + spec['z']], 'size': [.72, .09, .34]},
            'wc_envelope': {'min': [9.0261, .06, .58 + spec['z']], 'max': [9.735, .919, 1.02 + spec['z']]},
        })
        light = copy.deepcopy(next(f for f in fixtures if f['id'] == room + '-mirror'))
        light.update({'asset': entry['asset'],
                      'automatic_min_level': .55,
                      'emitter_center': [spec['basin_x'], 2.12, .2905 + spec['z']],
                      'emitter_size': [.632, .012, .0015]})
        manifest['light_fixtures'].append(light)
        manifest['mirrors'].append({
            'id': room + '-mirror', 'room': room, 'asset_id': entry['id'],
            'asset': entry['asset'], 'material': 'powder_mirror',
            'center': [spec['basin_x'], 1.67, .2591 + spec['z']], 'normal': [0, 0, 1],
            'up': [0, 1, 0], 'size': [.634, .804],
            'bounds': {'min': [spec['basin_x'] - .317, 1.268, .2591 + spec['z']],
                       'max': [spec['basin_x'] + .317, 2.072, .2591 + spec['z']]},
        })
        print(room, stats['triangles'], 'triangles', stats['surface_count'], 'surfaces',
              len(parts), 'box colliders', stats['bytes'], 'bytes')
    manifest['assets'].append(guest_context())
    manifest['budget']['actual'] = {
        room: {'triangles': sum(a['triangles'] for a in manifest['assets'] if a['room'] == room),
               'surfaces': sum(a['surface_count'] for a in manifest['assets'] if a['room'] == room),
               'box_colliders': sum(len(a['collision_parts']) for a in manifest['assets'] if a['room'] == room)}
        for room in ROOMS
    }
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')


if __name__ == '__main__':
    build()
