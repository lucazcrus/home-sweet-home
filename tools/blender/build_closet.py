#!/usr/bin/env python3
"""Author the north closet and exactly reclassify its existing doorway.

The historical source contains a sliding closet door, but no wardrobe. The
3.02 m north run is therefore an explicit new design, not a claimed recovery.
The immutable bedroom batch and the private-room builder's output are read
only. Every retained position, normal, UV and vertex color is copied verbatim.
Run with Python 3 + NumPy + Pillow + meshoptimizer (shared source decoder);
no runtime geometry generator is needed.
"""
from __future__ import annotations

import hashlib
import json
import math
from collections import Counter
from pathlib import Path

import numpy as np

import build_living_room as common
import build_living_fixed as fixed
from bath_geometry import Scene, collision_box, rounded_rect_loop

ROOT = Path(__file__).resolve().parents[2]
SOURCE_COMMIT = '7f52da2f8058088a1c78a056a194e92634ce25ea'
ORIGINAL = ROOT / 'assets/imported/primary-bedroom/fixed-master-source.glb'
CONTEXT = ROOT / 'assets/bedrooms/master-context.glb'
DESTINATION = ROOT / 'assets/bathrooms'
ORIGINAL_SHA = '5a80cc5670f07f47bc55b0760c597c1ac18511fe31f4bcbb65e73c1e623be119'
CONTEXT_SHA = '66e705b68b12bcdb36981f50acb22c728bedd5fe3a9dcfa4a58a6d35e44c50dd'
DOOR_REGION = {'min': [3.5274, .0899, 1.6249], 'max': [3.6226, 2.4226, 3.4751]}
BAY_EDGES = [.30, 1.08, 1.76, 2.48, 3.32]
WARDROBE_ENVELOPE = {'min': [.30, .055, .25], 'max': [3.32, 2.48, .835]}
DRAWERS = [('closet-drawer-lower', 'Lower closet drawer', .285),
           ('closet-drawer-middle', 'Middle closet drawer', .525),
           ('closet-drawer-upper', 'Upper closet drawer', .765)]
DRAWER_TRAVEL = .28
# Measured from the previous authored wardrobe before splitting the fronts.
# The three 300-triangle solid drawer placeholders are the only removals.
RETAINED_JOINERY_SHA = '1e104ce631967cb182ac0337fa6bdfee28750a9e41e0942f06bc125bbd093474'
PREVIOUS_JOINERY_SHA = '717095cba4393fcb19537652c917a19d14b6b3c5a7039c98f7042affcf796a1d'


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load(path):
    document, binary = common.read_glb(path)
    return document, common.decode_views(document, binary)


def srgb(hex_color):
    color = np.array([int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)])
    return common.srgb_to_linear(color).tolist()


def triangle_records(document, views):
    """Attribute-byte multiset: vertex compaction may never change a value."""
    records = []
    for node in document['nodes']:
        if 'mesh' not in node:
            continue
        assert set(node) == {'name', 'mesh'}, 'Partition source must be identity-baked'
        for primitive in document['meshes'][node['mesh']]['primitives']:
            indices = fixed.array(document, views, primitive['indices']).reshape(-1, 3)
            attributes = {key: fixed.array(document, views, index)
                          for key, index in sorted(primitive['attributes'].items())}
            for triangle in indices:
                key = str(primitive['material']).encode() + b'\0'
                for name, values in attributes.items():
                    key += name.encode() + b'\0' + values[triangle].tobytes()
                records.append(hashlib.sha256(key).hexdigest())
    return records


def save_partition(path, document, views):
    common.write_glb(path, document, views)
    fixed.write_import(path)
    bounds, triangles = common.geometry_bounds(document, views)
    return {'asset': 'res://' + str(path.relative_to(ROOT)), 'local_bounds': bounds,
            'triangles': triangles, 'surface_count': len(document['meshes']),
            'texture_count': len(document.get('images', [])), 'bytes': path.stat().st_size,
            'sha256': digest(path), 'materials': [m['name'] for m in document['materials']]}


def partition_context():
    assert digest(ORIGINAL) == ORIGINAL_SHA, 'Immutable bedroom authoring input changed'
    assert digest(CONTEXT) == CONTEXT_SHA, 'Private-room context changed; review the partition'
    document, views = load(CONTEXT)
    original, original_views = load(ORIGINAL)
    retained, doorway, accounting = {}, {}, {}
    for node in document['nodes']:
        if 'mesh' not in node:
            continue
        primitive, = document['meshes'][node['mesh']]['primitives']
        positions = fixed.array(document, views, primitive['attributes']['POSITION'])
        indices = fixed.array(document, views, primitive['indices']).reshape(-1, 3)
        selected = fixed.region_selection(positions[indices], DOOR_REGION, node['name'])
        doorway[node['name']] = selected
        retained[node['name']] = ~selected
        accounting[node['name']] = {'source': len(indices), 'closet': int(selected.sum()),
                                    'retained': int((~selected).sum())}
    assert {name: value['closet'] for name, value in accounting.items()} == {
        'Surface_0': 324, 'Surface_1': 0, 'Surface_2': 0,
        'VisualOnly_Foliage_3': 0, 'Surface_4': 0, 'Surface_5': 0}
    output = []
    for name, masks in [('closet-master-context', retained), ('closet-door-context', doorway)]:
        result, result_views, _ = fixed.static_partition(document, views, masks, name)
        result['asset']['generator'] = 'Home exact closet doorway partition'
        result['asset']['extras'] = {
            'authoring_source': str(CONTEXT.relative_to(ROOT)), 'authoring_sha256': CONTEXT_SHA,
            'immutable_source': str(ORIGINAL.relative_to(ROOT)), 'immutable_sha256': ORIGINAL_SHA,
            'historical_source': 'src/reference-scenes.ts', 'source_commit': SOURCE_COMMIT}
        assert result['materials'] == document['materials']
        output.append(save_partition(DESTINATION / (name + '.glb'), result, result_views))
    bedroom, door = output
    original_records = Counter(triangle_records(original, original_views))
    context_records = Counter(triangle_records(document, views))
    bedroom_records = Counter(triangle_records(*load(DESTINATION / 'closet-master-context.glb')))
    door_records = Counter(triangle_records(*load(DESTINATION / 'closet-door-context.glb')))
    assert bedroom_records + door_records == context_records
    assert not (context_records - original_records)
    assert sum((original_records - context_records).values()) == 312
    assert bedroom['triangles'] == 3296 and door['triangles'] == 324
    # No leaf or rail is resized/repositioned. Existing partially open pose is
    # preserved, including its original 10 cm overlap at the doorway return.
    door.update({'id': 'closet-door-context', 'room': 'bath', 'category': 'wall_detail',
                 'position': [0, 0, 0], 'rotation_degrees': [0, 0, 0],
                 'material_profile': 'legacy', 'collision': True, 'collision_parts': [
                     collision_box([3.55, 1.19, 3.04], [.045, 2.20, .78]),
                     collision_box([3.60, 2.40, 2.55], [.045, .045, 1.85]),
                     collision_box([3.60, 1.15, 2.83], [.045, .45, .025])]})
    proof = {'immutable_source_triangles': 3932, 'previous_headboard_removal': 312,
             'source_triangles': 3620, 'retained_triangles': 3296, 'reclassified_triangles': 324,
             'removed_triangles': 324, 'selection_bounds': DOOR_REGION, 'surfaces': accounting,
             'attribute_verification': ['POSITION', 'NORMAL', 'TEXCOORD_0', 'COLOR_0'],
             'triangle_multiset_sha256': hashlib.sha256(''.join(sorted(context_records.elements())).encode()).hexdigest(),
             'all_source_attributes_retained_exactly': True}
    return bedroom, door, proof


def fabric_loft(scene, name, rings, material, repeat=4.0):
    """Cloth strip with duplicated UV seam and smooth normals at that seam."""
    rings = np.asarray(rings, dtype=float)
    rows, count, _ = rings.shape
    rings = np.concatenate((rings, rings[:, :1]), axis=1)
    columns = count + 1
    positions = rings.reshape(-1, 3)
    triangles = []
    for row in range(rows - 1):
        for col in range(count):
            a = row * columns + col
            triangles += [(a, a + columns, a + 1), (a + 1, a + columns, a + columns + 1)]
    triangles = np.asarray(triangles, dtype=int)
    area = np.cross(positions[triangles[:, 1]] - positions[triangles[:, 0]],
                    positions[triangles[:, 2]] - positions[triangles[:, 0]])
    normals = np.zeros_like(positions)
    for corner in range(3):
        np.add.at(normals, triangles[:, corner], area)
    for row in range(rows):
        a, b = row * columns, row * columns + count
        normals[a] = normals[b] = normals[a] + normals[b]
    perimeter = np.r_[0., np.cumsum(np.linalg.norm(np.diff(rings[0], axis=0), axis=1))]
    distance = np.r_[0., np.cumsum(np.linalg.norm(np.diff(rings, axis=0), axis=2).mean(axis=1))]
    uvs = [(perimeter[col] * repeat, distance[row] * repeat)
           for row in range(rows) for col in range(columns)]
    scene.mesh(name, positions, triangles, material, normals=normals, uvs=uvs)


def hanger(scene, x, z, y, wood, metal, name):
    # Hooks loop around the X-directed rail; the hanger lies in the YZ plane.
    hook = [(x, y + .026 * math.cos(a), z + .026 * math.sin(a))
            for a in np.linspace(-.55, math.pi * 1.52, 15)]
    hook += [(x, y - .055, z - .026)]
    scene.tube(name + ' nickel hook', hook, .0028, metal, sides=8)
    scene.tube(name + ' curved oak shoulders',
               [(x, y - .17, z - .18), (x, y - .10, z - .10),
                (x, y - .065, z), (x, y - .10, z + .10), (x, y - .17, z + .18)],
               .0075, wood, sides=10)
    scene.cylinder(name + ' trouser bar', (x, y - .18, z - .175),
                   (x, y - .18, z + .175), .0055, wood, sides=10)


def shirt(scene, x, z, material, seams, buttons, name, long=False, phase=0):
    bottom, top = (.85 if long else 1.12), 1.848
    rings = []
    for t in np.linspace(0, 1, 12):
        width = (.36 + .018 * (1 - t)) if long else (.338 + .018 * math.sin(t * math.pi))
        thickness = .042 if long else .032
        loop = rounded_rect_loop(thickness, width, .008, 3)
        points = []
        for qx, qz in loop:
            fold = .004 * math.sin(qz * 71 + phase + t * .8) * (1 - .42 * t)
            points.append([x + qx + math.copysign(abs(fold), qx),
                           bottom + (top - bottom) * t + .008 * math.cos(qz * 32 + phase) * (1 - t),
                           z + qz + .005 * math.sin(t * math.pi * 1.3 + phase)])
        rings.append(points)
    fabric_loft(scene, name + ' folded torso', rings, material)
    # The shoulders rise out of the broad torso into a separate open collar.
    collar = []
    for a in np.linspace(0, math.tau, 25):
        collar.append((x + .024 * math.cos(a), top + .015, z + .045 * math.sin(a)))
    scene.tube(name + ' collar roll', collar, .0045, material, sides=8, cap=False)
    for side in (-1, 1):
        sleeve_rings = []
        for t in np.linspace(0, 1, 6):
            center = np.array([x, top - .025 - (.30 if long else .18) * t,
                               z + side * (.125 + .095 * t)])
            # Elliptical cuff: no inflated capped cylinder at the sleeve end.
            sleeve_rings.append([center + [.024 * math.cos(a), .045 * math.sin(a),
                                           side * .035 * math.sin(a)]
                                 for a in np.linspace(0, math.tau, 16, endpoint=False)])
        if side < 0:
            sleeve_rings = [ring[::-1] for ring in sleeve_rings]
        fabric_loft(scene, name + (' left sleeve' if side < 0 else ' right sleeve'), sleeve_rings, material)
        cuff = sleeve_rings[-1]
        scene.tube(name + ' cuff edge', [*cuff, cuff[0]], .0015, seams, sides=6, cap=False)
    # A distinct center placket and four small buttons remain geometry at close range.
    placket = [(x + (.025 if long else .021), y, z) for y in np.linspace(bottom + .035, top - .04, 7)]
    scene.tube(name + ' stitched placket', placket, .0012, seams, sides=6)
    for y in np.linspace(bottom + .15, top - .10, 4):
        scene.cylinder(name + ' button', [x + .023, y, z], [x + .027, y, z], .0025, buttons, sides=8)
    hem = np.asarray(rings[0]).copy()
    hem[:, 1] += .008
    scene.tube(name + ' turned hem', [*hem, hem[0]], .0014, seams, sides=6, cap=False)


def trousers(scene, x, z, material, seams, name):
    for side in (-1, 1):
        rings = []
        for t in np.linspace(0, 1, 11):
            # The continuous tapered legs are separated by a real crotch gap.
            width = .115 + .025 * t
            loop = rounded_rect_loop(.030, width, .009, 3)
            y = .91 + .86 * t
            rings.append([[x + qx + .003 * math.sin(qz * 80 + t * 3), y,
                           z + side * (.075 - .008 * t) + qz] for qx, qz in loop])
        fabric_loft(scene, name + ' tapered leg', rings, material)
        scene.tube(name + ' pressed seam', [(x + .020, .93 + .82 * t, z + side * .075)
                                          for t in np.linspace(0, 1, 8)], .0011, seams, sides=6)
        cuff = rings[0]
        scene.tube(name + ' hem', [*cuff, cuff[0]], .0015, seams, sides=6, cap=False)
    scene.box(name + ' waistband', [x, 1.765, z], [.038, .035, .287], material,
              bevel=.008, segments=2, uv_scale=4)


def folded(scene, name, x, y, z, width, depth, material, seams, phase=0):
    rings = []
    for t in np.linspace(0, 1, 6):
        bulge = math.sin(math.pi * t) * .009
        loop = rounded_rect_loop(width + bulge, depth + bulge, .025, 4)
        rings.append([[x + qx, y + .055 * t + .002 * math.sin(qx * 40 + phase) * math.sin(math.pi * t),
                       z + qz] for qx, qz in loop])
    fabric_loft(scene, name + ' layered fold', rings, material)
    # A low-domed top has a real edge rather than an open loft or flat slab.
    scene.box(name + ' soft top', [x, y + .049, z], [width - .005, .016, depth - .005],
              material, bevel=.0075, segments=2, uv_scale=4)
    scene.tube(name + ' folded front seam',
               [(x - width * .43 + width * .86 * t, y + .022 + .002 * math.sin(t * math.pi), z + depth * .5)
                for t in np.linspace(0, 1, 12)], .0018, seams, sides=6)


def shoe(scene, name, x, y, z, upper, sole):
    scene.box(name + ' outsole', [x, y + .014, z], [.105, .026, .245], sole,
              bevel=.012, segments=3)
    scene.box(name + ' rounded upper', [x, y + .055, z - .012], [.096, .075, .205], upper,
              bevel=.034, segments=3)
    # A modeled dark collar opening and three laces read at normal room scale.
    scene.box(name + ' collar recess', [x, y + .091, z - .068], [.054, .008, .07], sole,
              bevel=.003, segments=2)
    for index in range(3):
        scene.cylinder(name + ' lace', [x - .025, y + .092, z - .014 + index * .020],
                       [x + .025, y + .092, z - .008 + index * .020], .0016, sole, sides=6)


def build_wardrobe():
    scene = Scene('ClosetNorthJoinery')
    maps = ROOT / 'assets/materials'
    # The shared oak image is a near-white tint base, not a baked wood color.
    wood = scene.material('closet_oak', color=(.42, .27, .14), roughness=.72,
                          albedo=maps / 'oak_albedo.png', normal=maps / 'oak_normal.png',
                          roughness_texture=maps / 'oak_roughness.png', normal_scale=.14)
    interior = scene.material('closet_sand_lacquer', color=srgb('d7d0c2'), roughness=.64)
    dark = scene.material('closet_recess', color=srgb('51493e'), roughness=.8)
    metal = scene.material('closet_brushed_nickel', color=srgb('9f9d96'), roughness=.34, metallic=.88)
    pull = scene.material('closet_graphite_hardware', color=srgb('484741'), roughness=.39, metallic=.65)
    buttons = scene.material('closet_mother_of_pearl', color=srgb('dcd8c9'), roughness=.30)
    fabric = []
    for label, color in [('ivory', 'e2ddd0'), ('sage', '819082'), ('blue', '667782'), ('charcoal', '525452')]:
        fabric.append(scene.material('closet_linen_' + label, color=srgb(color), roughness=.95,
                                     albedo=maps / 'linen_albedo.png', normal=maps / 'linen_normal.png',
                                     roughness_texture=maps / 'linen_roughness.png', double_sided=True))
    seams = scene.material('closet_fabric_seams', color=srgb('b4afa1'), roughness=.90)
    leather = scene.material('closet_soft_leather', color=srgb('927a60'), roughness=.62)
    rubber = scene.material('closet_rubber', color=srgb('55544f'), roughness=.86)
    light = scene.material('light', color=srgb('f4efe5'), roughness=.32, emissive=(0, 0, 0))
    drawer_inside = scene.material('closet_drawer_interior', color=srgb('d7d0c2'), roughness=.64)
    parts = []
    def solid(name, center, size, material=wood, bevel=.004):
        scene.box(name, center, size, material, bevel=bevel, segments=2)
        parts.append(collision_box(center, size))
    # The centimeter-scale floor gap and three separate recessed plinths are
    # represented physically; no room-sized box fills the front aisle.
    for x0, x1 in zip(BAY_EDGES[:-1], BAY_EDGES[1:]):
        solid('recessed toe plinth', [(x0 + x1) / 2, .0975, .50], [x1 - x0 - .06, .085, .42], dark)
    solid('continuous bottom', [1.81, .151, .53], [3.02, .026, .56])
    solid('continuous upper crown', [1.81, 2.467, .53], [3.02, .026, .56])
    for index, x in enumerate(BAY_EDGES):
        xx = x + .012 if index == 0 else x - .012 if index == 4 else x
        solid('24 mm upright %d' % index, [xx, 1.308, .53], [.024, 2.292, .56])
    for index, (left, right) in enumerate(zip(BAY_EDGES[:-1], BAY_EDGES[1:])):
        center, width = (left + right) / 2, right - left - .026
        solid('inset back %d' % index, [center, 1.308, .259], [width, 2.292, .018], interior, .002)
        solid('upper luggage shelf %d' % index, [center, 2.15, .537], [width, .024, .545])
        if index in (0, 3):
            scene.cylinder('hanging rail %d' % index, [left + .029, 1.945, .535],
                           [right - .029, 1.945, .535], .0125, metal, sides=20)
            for side in (left + .025, right - .025):
                scene.cylinder('rail rosette', [side - .003, 1.945, .535],
                               [side + .003, 1.945, .535], .021, metal, sides=20)
        else:
            levels = [.91, 1.31, 1.72] if index == 1 else [.44, .77, 1.16, 1.56, 1.94]
            for level in levels:
                solid('adjustable shelf %d %.2f' % (index, level), [center, level, .537],
                      [width, .024, .545])
                # Real end-grain shelf pegs are small visual metal details.
                for x in (left + .023, right - .023):
                    for z in (.34, .72):
                        scene.cylinder('shelf pin', [x - .003, level - .016, z],
                                       [x + .003, level - .016, z], .003, metal, sides=8)
    for level in (.39, .72):
        solid('low shoe shelf', [.69, level, .537], [.752, .022, .545])
    # Keep all original front/pull vertex attributes, but give each drawer its
    # own true open box. The old solid placeholder no longer fills its cavity.
    moving_parts = {}
    for index, (drawer_id, label, level) in enumerate(DRAWERS):
        drawer_parts = []
        def moving_solid(name, center, size, material=drawer_inside, bevel=.002):
            scene.box(drawer_id + ' ' + name, center, size, material, bevel=bevel, segments=2)
            drawer_parts.append(collision_box(center, size))
        moving_solid('oak front', [1.42, level, .794], [.641, .226, .022], wood, .004)
        moving_solid('bottom', [1.42, level - .103, .5295], [.61, .016, .507])
        for x in (1.123, 1.717):
            moving_solid('side', [x, level - .001, .5295], [.016, .188, .507])
        moving_solid('back', [1.42, level - .001, .284], [.578, .188, .016])
        for x in (1.335, 1.505):
            scene.cylinder(drawer_id + ' pull mount', [x, level + .045, .805],
                           [x, level + .045, .829], .0035, pull, sides=10)
        scene.cylinder(drawer_id + ' pull', [1.325, level + .045, .829],
                       [1.515, level + .045, .829], .004, pull, sides=12)
        moving_parts[drawer_id] = drawer_parts
    # Stable deterministic variations; no simulation is spent on clothing.
    for index, x in enumerate((.405, .54, .675, .81, .945)):
        hanger(scene, x, .535, 1.945, wood, metal, 'shirt hanger %d' % index)
        shirt(scene, x, .535, fabric[index % 4], seams, buttons, 'shirt %d' % index,
              phase=index * .9)
    for index, x in enumerate((2.605, 2.79, 2.975, 3.16)):
        hanger(scene, x, .535, 1.945, wood, metal, 'coat hanger %d' % index)
        if index < 2:
            shirt(scene, x, .535, fabric[3 - index], seams, buttons, 'coat %d' % index,
                  long=True, phase=index * 1.1)
        else:
            trousers(scene, x, .535, fabric[index - 2], seams, 'trousers %d' % index)
    for index, shelf in enumerate((.91, 1.31, 1.72)):
        for layer in range(3):
            folded(scene, 'folded knit %d %d' % (index, layer), 1.42, shelf + .013 + layer * .057,
                   .54, .47 - layer * .013, .36, fabric[(index + layer) % 4], seams, layer * .8)
    for level in (.175, .405):
        for index, x in enumerate((.47, .62, .82, .97)):
            shoe(scene, 'left bay shoe %s %d' % (level, index), x, level, .58,
                 leather if index < 2 else fabric[0], rubber)
    for index, level in enumerate((.452, .782)):
        for side in (-1, 1):
            shoe(scene, 'center bay shoe %d %d' % (index, side), 2.12 + side * .085,
                 level, .56, leather, rubber)
    # Woven storage boxes: recessed handle pulls, a separate sewn lid and rim.
    for index, (x, y, width) in enumerate(((2.12, 1.173, .51), (2.12, 1.573, .51),
                                         (.69, 2.163, .51), (2.90, 2.163, .55))):
        scene.box('linen storage box %d' % index, [x, y + .09, .52], [width, .18, .37],
                  fabric[0], bevel=.014, segments=3, uv_scale=4)
        scene.box('storage lid seam %d' % index, [x, y + .185, .52], [width + .009, .018, .379],
                  fabric[1], bevel=.007, segments=2, uv_scale=4)
        scene.box('inset storage pull %d' % index, [x, y + .10, .708], [.085, .021, .007],
                  leather, bevel=.003, segments=2)
    # One recessed continuous profile below the luggage shelf lights the
    # hanging clothes and center shelves. Its separate opal face never bakes
    # permanent emission: the existing fixture system owns power and picking.
    scene.box('recessed continuous light profile', [1.81, 2.128, .806], [2.94, .018, .024],
              pull, bevel=.0025, segments=2)
    scene.box('continuous opal diffuser', [1.81, 2.116, .806], [2.90, .004, .018],
              light, bevel=.001, segments=2)
    # All oak components, including the small hangers, share five repeats/m.
    # This avoids the broad painted-looking veins seen in the initial capture.
    for part in scene.parts[wood]:
        part['uvs'] *= 5.0
    # Validate the union before exporting/rebatching it. Every original front,
    # pull, shirt, peg and fixed board retains its position, normal, UV and
    # semantic material assignment. Only the old filled drawer boxes disappear.
    records = []
    retained_components = 0
    for material, components in scene.parts.items():
        if material == drawer_inside:
            continue
        for component in components:
            retained_components += 1
            for triangle in component['triangles']:
                record = scene.materials[material]['name'].encode() + b'\0'
                for attribute in ('positions', 'normals', 'uvs'):
                    record += attribute.encode() + b'\0' + component[attribute][triangle].tobytes()
                records.append(hashlib.sha256(record).hexdigest())
    retained_hash = hashlib.sha256(''.join(sorted(records)).encode()).hexdigest()
    assert len(records) == 60716 and retained_components == 317
    assert retained_hash == RETAINED_JOINERY_SHA, 'Retained closet geometry or material assignment changed'
    drawers = []
    for drawer_id, label, level in DRAWERS:
        moving = Scene(drawer_id)
        moving.materials, moving.images, moving.image_keys = scene.materials, scene.images, scene.image_keys
        for material, components in list(scene.parts.items()):
            chosen = [part for part in components if part['name'].startswith(drawer_id + ' ')]
            remaining = [part for part in components if not part['name'].startswith(drawer_id + ' ')]
            if chosen:
                moving.parts[material] = chosen
            if remaining:
                scene.parts[material] = remaining
            else:
                del scene.parts[material]
        assert moving.parts
        drawer_path = DESTINATION / (drawer_id + '.glb')
        info = moving.write(drawer_path)
        info.update({'id': drawer_id, 'label': label,
                     'asset': 'res://' + str(drawer_path.relative_to(ROOT)),
                     'room': 'bath', 'category': 'decor', 'position': [0, 0, 0],
                     'rotation_degrees': [0, 0, 0], 'material_profile': 'authored',
                     'collision': True, 'collision_parts': moving_parts[drawer_id],
                     'cast_shadows': True, 'design_addition': True,
                     'interior_bounds': {'min': [1.131, round(level - .095, 6), .292],
                                         'max': [1.709, round(level + .093, 6), .783]}})
        drawers.append(info)
    path = DESTINATION / 'closet-fittings.glb'
    info = scene.write(path)
    low, high = np.asarray(info['local_bounds']['min']), np.asarray(info['local_bounds']['max'])
    assert (low >= np.array(WARDROBE_ENVELOPE['min']) - 1e-6).all(), low
    assert (high <= np.array(WARDROBE_ENVELOPE['max']) + 1e-6).all(), high
    assert info['triangles'] < 80000 and info['surface_count'] < 30, info
    info.update({'id': 'closet-north-joinery', 'asset': 'res://' + str(path.relative_to(ROOT)),
                 'room': 'bath', 'category': 'decor', 'position': [0, 0, 0],
                 'rotation_degrees': [0, 0, 0], 'material_profile': 'authored',
                 'collision': True, 'collision_parts': parts, 'cast_shadows': True,
                 'design_addition': True, 'clothing_is_visual_only': True,
                 'clearance': {'north_aisle_min': .755, 'east_entry_min': 1.09}})
    proof = {'previous_asset_sha256': PREVIOUS_JOINERY_SHA, 'previous_triangles': 61616,
             'removed_solid_triangles': 900, 'retained_triangles': len(records),
             'retained_components': retained_components,
             'retained_triangle_multiset_sha256': retained_hash,
             'added_hollow_panel_triangles': 3600,
             'all_retained_attributes_unchanged': True}
    return info, drawers, proof


def main():
    DESTINATION.mkdir(parents=True, exist_ok=True)
    bedroom, doorway, proof = partition_context()
    wardrobe, drawers, joinery_proof = build_wardrobe()
    assets = [wardrobe, doorway, *drawers]
    total = sum(asset['triangles'] for asset in assets)
    surfaces = sum(asset['surface_count'] for asset in assets)
    assert total < 80000 and surfaces < 30
    manifest = {
        'schema_version': 1, 'generator': 'tools/blender/build_closet.py',
        'sources': [{'asset': str(ORIGINAL.relative_to(ROOT)), 'sha256': ORIGINAL_SHA,
                     'commit': SOURCE_COMMIT},
                    {'asset': str(CONTEXT.relative_to(ROOT)), 'sha256': CONTEXT_SHA}],
        'source_partition': proof, 'joinery_partition': joinery_proof,
        'objects': {}, 'assets': assets,
        'replaced_architecture': [], 'replaced_static': [{
            'source': 'res://assets/bedrooms/master-context.glb',
            'replacement': bedroom['asset'], 'material_profile': 'legacy',
            'category': 'decor', 'collision': True, **proof, 'geometry': bedroom}],
        'light_fixtures': [*({'id': fixture, 'asset': bedroom['asset']} for fixture in (
            'master-vanity-shelf-1', 'master-vanity-shelf-2', 'master-vanity-mirror')),
            {'id': 'closet-north-strip', 'label': 'Closet wardrobe light',
             'room': 'bath', 'asset': wardrobe['asset'],
             'center': [1.81, 2.116, .806], 'size': [2.90, .004, .018],
             'light_position': [1.81, 1.985, .98], 'on_energy': .40,
             'automatic_min_level': .55, 'range': 2.3, 'shadow': False, 'color': 'ffe0b7',
             'emitter_shape': 'box', 'emitter_center': [1.81, 2.113, .806],
             'emitter_size': [2.89, .001, .017]}],
        'retained_mirror': {'id': 'master-vanity-mirror', 'room': 'master',
                            'asset': bedroom['asset'], 'center': [6.685, 1.60, 2.01],
                            'normal': [-1, 0, 0], 'up': [0, 1, 0], 'size': [.54, 1.60],
                            'shape': 'ellipse', 'source_material': 'LegacyPBR',
                            'unchanged_source_geometry': True},
        'mirrors': [{'id': 'master-vanity-mirror', 'room': 'master',
                     'asset': bedroom['asset'], 'mesh_name': 'Surface_5',
                     'material': 'LegacyPBR', 'center': [6.685, 1.60, 2.01],
                     'normal': [-1, 0, 0], 'up': [0, 1, 0], 'size': [.54, 1.60],
                     'shape': 'ellipse', 'unchanged_source_geometry': True}],
        'fixtures': [{'id': drawer_id, 'label': label, 'type': 'slide',
                      'asset_id': drawer_id, 'default_active': False,
                      'offset': [0, 0, DRAWER_TRAVEL], 'duration': .62, 'room': 'bath',
                      'interaction_bounds': {'min': [1.0935, round(level - .119, 6), .777],
                                             'max': [1.7465, round(level + .119, 6), .839]}}
                     for drawer_id, label, level in DRAWERS],
        'design': {'original_wardrobe_exists': False, 'new_joinery_envelope': WARDROBE_ENVELOPE,
                   'bay_edges_x': BAY_EDGES, 'door_pose_preserved': True,
                   'source_reference': '7f52da2:src/reference-scenes.ts:151-153',
                   'reserved_aisle': {'min': [.30, .055, .835], 'max': [3.40, 2.48, 1.59]},
                   'drawer_travel': DRAWER_TRAVEL,
                   'open_drawer_frontmost_z': .833 + DRAWER_TRAVEL,
                   'open_drawer_remaining_aisle': 1.59 - .833 - DRAWER_TRAVEL,
                   'reserved_east_leg': {'min': [2.31, .055, 1.65], 'max': [3.40, 2.48, 3.47]}},
        'budget': {'triangles': total, 'surface_count': surfaces,
                   'max_triangles': 80000, 'max_surfaces': 30,
                   'residual_bedroom_triangles': bedroom['triangles']},
        'notes': [
            'Historical data has a sliding door only; the north wardrobe, clothing and shelves are a new design within the existing closet.',
            'A 324-triangle exact doorway partition is assigned to bath, while 3296 bedroom triangles keep all original attributes and materials.',
            'The immutable 3932-triangle source and existing 3620-triangle private-room context are never rewritten.',
            'The wardrobe remains 3.02 m wide with a 0.56 m carcass; closed pulls stop at z0.833 and preserve at least 0.755 m north aisle.',
            'Three original drawer fronts and pulls retain their closed attributes; only three solid placeholders are removed and replaced by hollow four-panel interiors.',
            'Each drawer travels 0.28 m toward positive Z, leaving 0.477 m to the fixed north partition at full opening; live motion clearance is enforced by HomeFixtures.',
            'The full east circulation leg and original bedroom doorway stay free of new joinery. Bathroom access is managed by the bathroom manifest.',
            'Clothing, hangers, shoe laces and fabric storage are static visual details. Only joinery solids enter compound collision.',
            'Shared oak and linen PBR maps use metric UVs and mipmaps; material batching keeps separate visual details from multiplying draw surfaces.',
            'The near-white oak maps receive an explicit linear natural-oak tint (.42,.27,.14), five UV repeats per meter and subdued .14 normal strength.',
            'A single warm closet-north-strip fixture illuminates the windowless wardrobe at an automatic minimum level of .55; explicit user Off always wins.',
            'The source sliding door keeps its existing partially open pose. Three closet drawers expose authored slide fixtures; clothing remains static.',
            'Triangle and surface budgets are measured resources, not a native Mac frame-rate claim.'
        ]}
    (ROOT / 'data/closet_assets.json').write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + '\n')
    assert digest(ORIGINAL) == ORIGINAL_SHA and digest(CONTEXT) == CONTEXT_SHA
    print('CLOSET', json.dumps(manifest['budget']), flush=True)


if __name__ == '__main__':
    main()
