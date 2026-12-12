#!/usr/bin/env python3
"""Prepare the reviewed private rooms for the existing, single Home project.

Run with Python 3, NumPy, Pillow and meshoptimizer==0.2.30a0. Decoding is offline;
the app requires none of those tools. Reviewed geometry, directional UVs and PBR
maps stay authored. Existing furniture IDs, nominal sizes and saved poses stay
unchanged. Only the office rug's original -30 mm export offset is corrected.
"""
from __future__ import annotations
import copy
import hashlib
import io
import json
import math
from pathlib import Path
import tempfile
import numpy as np
from PIL import Image
import build_living_room as common
import build_living_fixed as fixed

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = ROOT / 'data/private_room_assets.json'
SOURCES = {
    'master': ROOT / 'assets/imported/primary-bedroom/furnishings.glb',
    'guest': ROOT / 'assets/imported/guest-bedroom/furnishings.glb',
    'office': ROOT / 'assets/imported/office/office.glb',
}
MASTER_SOURCE = ROOT / 'assets/imported/primary-bedroom/fixed-master-source.glb'
SOURCE_IDS = {
    'master': ['suite-bed', 'suite-night-a', 'suite-lamp-a'],
    'guest': ['guest-bed', 'guest-night'],
    'office': ['office-desk', 'office-chair', 'office-chair-b', 'office-rug'],
}
ALIASES = {
    'Cama · linho aveia de trama grossa': 'upholstery',
    'Cabeceira · linho estofado cor de aveia': 'upholstery_headboard',
    'Cabeceira · viés de linho areia': 'upholstery_welt',
    'Edredom · linho lavado marfim': 'linen_duvet',
    'Almofadas · linho verde oliva': 'linen_olive',
    'Almofada lombar · linho cáqui': 'linen_lumbar',
    'Fronhas · algodão areia claro': 'cotton_pillows',
    'Colchão · sarja de algodão': 'cotton_mattress',
    'Manta de pé · lã e linho mesclados': 'linen_throw',
    'Quarto · carvalho natural acetinado': 'oak',
    'Quarto · carvalho com alburno discreto': 'oak_sapwood',
    'Quarto · carvalho nas juntas de sombra': 'oak_recess',
    'Quarto · latão escovado': 'brass',
    'Quarto · palha natural na trama': 'cane',
    'Quarto · palha trançada na urdidura': 'cane_weft',
    'Abajur · base de cerâmica acetinada': 'ceramic',
    'Abajur · cúpula opalina (suite-lamp-a)': 'lampshade',
    'Abajur · cúpula opalina (suite-lamp-b)': 'lampshade',
    'Cabeceira · difusor branco-quente': 'light',
    'Cama hóspedes · carvalho das longarinas': 'oak_rail',
    'Cama hóspedes · carvalho mel acetinado': 'oak',
    'Cama hóspedes · linho mesclado cor de pedra': 'linen',
    'Cama hóspedes · lençol de algodão marfim': 'cotton_sheet',
    'Cama hóspedes · sarja de algodão lavado': 'cotton_mattress',
    'Hóspedes · carvalho acetinado do criado-mudo': 'oak',
    'Criado-mudo · madeira nas juntas recuadas': 'oak_recess',
    'Natural oak veneer': 'oak',
    'Carvalho · lâmina da borda': 'oak_edge',
    'Carvalho natural · veio longitudinal': 'oak',
    'Warm gray technical fabric': 'upholstery',
    'Graphite technical fabric': 'upholstery',
    'Fio transversal · grafite': 'mesh_weft',
    'Fio transversal · areia': 'mesh_weft',
    'Monofilamento técnico · carvão': 'mesh_warp',
    'Monofilamento técnico · cru': 'mesh_warp',
    'Tapete redondo · trama de lã': 'rug_fiber',
    'Difusor opalino · LED 2.700 K': 'light',
    'Laca sálvia acetinada · microtextura': 'sage_lacquer',
}
TINTS = {
    'suite-bed': ['upholstery', 'upholstery_headboard'],
    'suite-night-a': ['oak'], 'suite-lamp-a': ['lampshade'],
    'guest-bed': ['linen'], 'guest-night': ['oak'],
    'office-desk': ['oak', 'oak_edge'],
    'office-chair': ['upholstery', 'mesh_weft', 'mesh_warp'],
    'office-chair-b': ['upholstery', 'mesh_weft', 'mesh_warp'],
    'office-rug': ['rug_fiber'],
}
HEADBOARD_REGION = {'min': [3.54, .074, .25], 'max': [6.70, 1.25, .35]}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def extract(document, views, key, root_key=None):
    root_key = root_key or key
    root_name = next(n['name'] for n in document['nodes']
                     if n.get('extras', {}).get('assetKey') == root_key or n.get('name') == root_key)
    result, result_views, _, _ = common.extract(document, views, key, root_name)
    for material in result['materials']:
        original = material.get('extras', {}).get('source_material', material['name'])
        material['name'] = ALIASES.get(original, material['name'])
        material.setdefault('extras', {})['source_material'] = original
    if key in ['suite-bed', 'guest-bed']:
        refine_bedding(result, result_views)
    for material in result['materials']:
        if material['name'] in TINTS.get(key, []):
            common.neutralize_tint_texture(material, result, result_views)
        if material['name'] in ['light', 'lampshade']:
            # Runtime HomeLighting owns power. A source emission factor must
            # not produce permanent glow when the individual fixture is Off.
            material['emissiveFactor'] = [0, 0, 0]
            material.get('extensions', {}).pop('KHR_materials_emissive_strength', None)
    for node in result['nodes']:
        if 'mesh' in node and ('folha' in node.get('name', '').lower() or 'jiboia' in node.get('name', '').lower()):
            node['name'] = 'VisualOnly_Foliage_' + str(node['mesh'])
    if key == 'office-rug':
        result['nodes'][0]['translation'] = [0, .030, 0]
    return result, result_views


def refine_bedding(document, views):
    """Subdue broad dye patches once per image, before editable tint factoring."""
    refined_views = set()
    max_mean_error = 0.0
    for material in document['materials']:
        name = material['name']
        if not (name == 'linen' or name.startswith(('linen_', 'cotton_', 'upholstery'))):
            continue
        slot = material.get('pbrMetallicRoughness', {}).get('baseColorTexture')
        if slot is None:
            continue
        image = document['images'][document['textures'][slot['index']]['source']]
        index = image['bufferView']
        if index not in refined_views:
            before = np.asarray(Image.open(io.BytesIO(views[index])).convert('RGBA'), dtype=np.float64) / 255.0
            # A future shared alias may already have been treated by extract().
            # Never attenuate the same image a second time through another slot.
            if material.get('extras', {}).get('home_fabric_finish') != 'subtle-dye-fine-weave':
                common.refine_fabric_albedo(material, document, views, force=True)
            after = np.asarray(Image.open(io.BytesIO(views[index])).convert('RGBA'), dtype=np.float64) / 255.0
            assert before.shape == after.shape and np.array_equal(before[:, :, 3], after[:, :, 3])
            source_mean = common.srgb_to_linear(before[:, :, :3]).mean(axis=(0, 1))
            result_mean = common.srgb_to_linear(after[:, :, :3]).mean(axis=(0, 1))
            mean_error = float(np.abs(source_mean - result_mean).max())
            assert mean_error < .001, (name, mean_error)
            max_mean_error = max(max_mean_error, mean_error)
            refined_views.add(index)
        material.setdefault('extras', {})['home_fabric_finish'] = 'subtle-dye-fine-weave'
    document['asset'].setdefault('extras', {})['home_bedding_finish'] = {
        'mode': 'subtle-dye-fine-weave', 'filtered_images': len(refined_views),
        'max_linear_mean_channel_error': round(max_mean_error, 9),
    }


def write_asset(path, document, views):
    path.parent.mkdir(parents=True, exist_ok=True)
    bounds, triangles = common.geometry_bounds(document, views)
    # Stage the complete output and preserve byte-identical files. Editor
    # discovery cannot observe a partly written GLB during regeneration.
    with tempfile.TemporaryDirectory(prefix='home-private-assets-') as directory:
        staged = Path(directory) / path.name
        common.write_glb(staged, document, views)
        payload = staged.read_bytes()
        if not path.exists() or path.read_bytes() != payload:
            pending = path.with_suffix('.glb.prepare')
            pending.write_bytes(payload)
            pending.replace(path)
    fixed.write_import(path)
    return {'asset': 'res://' + str(path.relative_to(ROOT)), 'local_bounds': bounds,
            'triangles': triangles,
            'surface_count': sum(len(m['primitives']) for m in document['meshes']),
            'texture_count': len(document.get('images', [])),
            'materials': [m['name'] for m in document['materials']],
            'bytes': path.stat().st_size, 'sha256': digest(path)}


def private_collision(source, key):
    # Retain the original measured table/chair/shade contract where the review
    # preserves that envelope. Beds/nightstands have separately measured parts.
    parts = copy.deepcopy(source['collision_parts'])
    return [part for part in parts if min(part['size']) >= .003]


def material_components(document, views, names):
    """Bound real connected solids after welding position-identical UV seams."""
    components = []
    def visit(index, parent):
        node = document['nodes'][index]
        transform = parent @ common.node_matrix(node)
        if 'mesh' in node:
            for primitive in document['meshes'][node['mesh']]['primitives']:
                if document['materials'][primitive['material']]['name'] not in names:
                    continue
                points = fixed.array(document, views, primitive['attributes']['POSITION'])
                points = (np.column_stack((points, np.ones(len(points)))) @ transform.T)[:, :3]
                indices = fixed.array(document, views, primitive['indices']).reshape(-1, 3)
                unique, inverse = np.unique(points, axis=0, return_inverse=True)
                parents = np.arange(len(unique))
                def find(item):
                    while parents[item] != item:
                        parents[item] = parents[parents[item]]
                        item = parents[item]
                    return item
                for a, b, c in inverse[indices]:
                    a, b, c = find(a), find(b), find(c)
                    parents[b] = a
                    parents[c] = a
                roots = np.array([find(i) for i in range(len(unique))])
                for root in sorted(set(roots)):
                    component = unique[roots == root]
                    low, high = component.min(axis=0), component.max(axis=0)
                    if len(component) >= 4 and np.min(high - low) >= .003:
                        components.append((low, high))
        for child in node.get('children', []):
            visit(child, transform)
    for root in document['scenes'][document.get('scene', 0)]['nodes']:
        visit(root, np.eye(4))
    return sorted(components, key=lambda item: (*item[0], *item[1]))


def solid_box(bounds):
    low, high = bounds
    return common.collision_box((low + high) * .5, high - low)


def reviewed_collision(document, views, key, source):
    if key == 'suite-bed':
        feet = material_components(document, views, ['Sapatas recuadas · madeira escurecida'])
        assert len(feet) == 4 and all(abs(low[1]) < .001 for low, _ in feet)
        parts = [solid_box(bounds) for bounds in feet]
        for name in ['upholstery', 'cotton_mattress', 'upholstery_headboard', 'linen_duvet',
                     'linen_throw', 'cotton_pillows', 'linen_olive', 'linen_lumbar']:
            bounds = material_components(document, views, [name])
            assert 1 <= len(bounds) <= 2, (key, name, len(bounds))
            parts.extend(solid_box(bound) for bound in bounds)
        assert len(parts) == 14, len(parts)
        return parts
    if key == 'guest-bed':
        wood = material_components(document, views, ['oak', 'oak_rail'])
        assert len(wood) == 9
        parts = [solid_box(bounds) for bounds in wood]
        for name in ['cotton_sheet', 'linen', 'cotton_mattress']:
            bounds = material_components(document, views, [name])
            assert 1 <= len(bounds) <= 2, (key, name, len(bounds))
            parts.extend(solid_box(bound) for bound in bounds)
        assert len(parts) == 13, len(parts)
        return parts
    if key == 'suite-night-a':
        wood = material_components(document, views, ['oak'])
        feet = [bound for bound in wood if abs(bound[0][1]) < .001]
        shell = [bound for bound in wood if abs(bound[0][1]) >= .001]
        assert len(feet) == 4
        # The cabinet door is closed; one body envelope prevents interaction
        # through cane holes while four independent legs preserve the floor gap.
        body = (np.min([bound[0] for bound in shell], axis=0), np.max([bound[1] for bound in shell], axis=0))
        parts = [solid_box(bound) for bound in feet] + [solid_box(body)]
        parts.extend(solid_box(bound) for bound in material_components(document, views, ['brass']))
        assert len(parts) == 6
        return parts
    if key == 'guest-night':
        parts = [solid_box(bound) for bound in material_components(document, views, ['oak', 'oak_recess'])]
        assert len(parts) == 13
        return parts
    return private_collision(source, key)


def make_office_fixed(document, views):
    authored = copy.deepcopy(document)
    roots = {n.get('extras', {}).get('assetKey'): i for i, n in enumerate(authored['nodes'])}
    sage, shelves = roots['office-sage'], roots['office-shelves']
    authored['nodes'][shelves]['translation'] = [0, 0, -.17]
    mount = len(authored['nodes'])
    authored['nodes'].append({'name': 'OfficeOriginalPlacement', 'children': [sage, shelves],
                             'translation': [11.35, 0, -5.45],
                             'rotation': [0, -math.sqrt(.5), 0, math.sqrt(.5)]})
    authored['nodes'].append({'name': 'office-fixed', 'children': [mount]})
    authored['scenes'] = [{'nodes': [mount + 1]}]
    authored['scene'] = 0
    return extract(authored, views, 'office-fixed')


def merge_documents(documents, name):
    """Combine ordinary GLB resources while retaining separate scene roots."""
    groups = ['nodes', 'meshes', 'materials', 'textures', 'images', 'samplers', 'accessors', 'bufferViews']
    output = {key: [] for key in groups}
    output.update({'asset': {'version': '2.0', 'generator': 'Home reviewed private-room preparation'},
                   'scene': 0, 'scenes': [{'name': name, 'nodes': []}],
                   'extensionsUsed': [], 'extensionsRequired': []})
    output_views = []
    roots = []
    for document, views in documents:
        data = copy.deepcopy(document)
        offsets = {key: len(output[key]) for key in groups}
        roots.append([i + offsets['nodes'] for i in data['scenes'][data.get('scene', 0)]['nodes']])
        for node in data.get('nodes', []):
            if 'children' in node: node['children'] = [i + offsets['nodes'] for i in node['children']]
            if 'mesh' in node: node['mesh'] += offsets['meshes']
        for mesh in data.get('meshes', []):
            for primitive in mesh['primitives']:
                primitive['indices'] += offsets['accessors']
                primitive['material'] += offsets['materials']
                primitive['attributes'] = {k: i + offsets['accessors'] for k, i in primitive['attributes'].items()}
        for material in data.get('materials', []):
            for slot in common.texture_slots(material): slot['index'] += offsets['textures']
        for texture in data.get('textures', []):
            texture['source'] += offsets['images']
            if 'sampler' in texture: texture['sampler'] += offsets['samplers']
        for image in data.get('images', []): image['bufferView'] += offsets['bufferViews']
        for accessor in data.get('accessors', []): accessor['bufferView'] += offsets['bufferViews']
        for key in groups: output[key].extend(data.get(key, []))
        for key in ['extensionsUsed', 'extensionsRequired']:
            output[key] = sorted(set(output[key] + data.get(key, [])))
        output_views.extend(views)
    output['scenes'][0]['nodes'] = [i for group in roots for i in group]
    return output, output_views, roots


def make_door(document, views):
    frame = extract(document, views, 'office-door-frame')
    leaf = extract(document, views, 'office-door-leaf')
    output, output_views, roots = merge_documents([frame, leaf], 'OfficeDoor')
    old, old_binary = common.read_glb(ROOT / 'assets/legacy/office-door.glb')
    old_views = common.decode_views(old, old_binary)
    pivot = next(n for n in old['nodes'] if n['name'] == 'OfficeDoorPivot')
    pivot_index = len(output['nodes'])
    output['nodes'].append({'name': 'OfficeDoorPivot', 'translation': pivot['translation'], 'children': roots[1]})
    output['nodes'].append({'name': 'OfficeDoor', 'children': [*roots[0], pivot_index]})
    output['scenes'][0]['nodes'] = [pivot_index + 1]
    animation = copy.deepcopy(old['animations'][0])
    accessor_remap = {}
    for sampler in animation['samplers']:
        for channel in ['input', 'output']:
            old_index = sampler[channel]
            if old_index not in accessor_remap:
                accessor = copy.deepcopy(old['accessors'][old_index])
                old_view = accessor['bufferView']
                accessor['bufferView'] = len(output['bufferViews'])
                output['bufferViews'].append(copy.deepcopy(old['bufferViews'][old_view]))
                output_views.append(old_views[old_view])
                accessor_remap[old_index] = len(output['accessors'])
                output['accessors'].append(accessor)
            sampler[channel] = accessor_remap[old_index]
    for channel in animation['channels']:
        assert old['nodes'][channel['target']['node']]['name'] == 'OfficeDoorPivot'
        channel['target']['node'] = pivot_index
    output['animations'] = [animation]
    return output, output_views


def master_context():
    if not MASTER_SOURCE.exists():
        MASTER_SOURCE.write_bytes((ROOT / 'assets/legacy/fixed-master.glb').read_bytes())
    document, binary = common.read_glb(MASTER_SOURCE)
    views = common.decode_views(document, binary)
    masks, counts = {}, {}
    for node in document['nodes']:
        if 'mesh' not in node: continue
        primitive, = document['meshes'][node['mesh']]['primitives']
        position = fixed.array(document, views, primitive['attributes']['POSITION'])
        indices = fixed.array(document, views, primitive['indices']).reshape(-1, 3)
        removed = fixed.region_selection(position[indices], HEADBOARD_REGION, node['name'])
        counts[node['name']] = int(removed.sum())
        masks[node['name']] = ~removed
    assert counts == {'Surface_0': 300, 'Surface_1': 12, 'Surface_2': 0,
                      'VisualOnly_Foliage_3': 0, 'Surface_4': 0, 'Surface_5': 0}, counts
    result, result_views, info = fixed.static_partition(document, views, masks, 'master-context')
    result['asset']['generator'] = 'Home exact private-room partition'
    result['asset']['extras'] = {'authoring_source': str(MASTER_SOURCE.relative_to(ROOT)),
                               'authoring_sha256': digest(MASTER_SOURCE)}
    assert info['triangles'] == 3620
    return result, result_views, {'source_triangles': 3932, 'retained_triangles': 3620,
                                  'removed_triangles': 312, 'selection_bounds': HEADBOARD_REGION}


def office_collisions():
    # World-space boxes follow the rotated original fittings, without colliding
    # with every book spine or plant leaf. Clear space between shelves remains.
    box = common.collision_box
    parts = []
    def world_box(center, size):
        x, y, z = center
        return box([11.35 - z, y, x - 5.45], [size[2], size[1], size[0]])
    for center, size in [([7.045,1.39,2.59],[.035,2.60,1.90]),
                         ([7.24,.48,2.59],[.42,.80,1.90])]:
        parts.append(world_box(center, size))
    for z in [1.64,3.54]: parts.append(world_box([7.24,1.39,z],[.42,2.60,.035]))
    for y in [.91,1.38,1.85,2.32,2.68]: parts.append(world_box([7.24,y,2.59],[.43,.035,1.93]))
    parts.append(world_box([8.55,1.86,1.78-.17],[2.12,1.47,.035]))
    for y in [1.15,1.62,2.09,2.56]: parts.append(world_box([8.55,y,1.90-.17],[2.18,.045,.25]))
    return parts


def main():
    home = json.loads((ROOT / 'data/home_source.json').read_text())
    originals = {o['id']: o for o in home['model']['objects'] if o.get('id')}
    loaded = {}
    objects = {}
    for room, path in SOURCES.items():
        document, binary = common.read_glb(path)
        views = common.decode_views(document, binary)
        loaded[room] = document, views
        for key in SOURCE_IDS[room]:
            result, result_views = extract(document, views, key)
            folder = 'office' if room == 'office' else 'bedrooms'
            entry = write_asset(ROOT / f'assets/{folder}/{key}.glb', result, result_views)
            source = originals[key]
            entry.update({'room': room, 'material_profile': 'authored', 'source_asset': key,
                          'nominal_size': [source['sx'], source['sz'], source['sy']],
                          'collision_parts': reviewed_collision(result, result_views, key, source),
                          'tint_materials': TINTS[key], 'reviewed': True})
            assert entry['local_bounds']['min'][1] >= -.001, (key, entry['local_bounds'])
            if key == 'office-rug': entry['pivot_correction'] = [0, .030, 0]
            if key in ['suite-bed', 'guest-bed']:
                entry['bedding_finish'] = copy.deepcopy(result['asset']['extras']['home_bedding_finish'])
            objects[key] = entry
            print(key, entry['triangles'], entry['surface_count'], flush=True)
    for key, original in [('suite-night-b', 'suite-night-a'), ('suite-lamp-b', 'suite-lamp-a')]:
        objects[key] = copy.deepcopy(objects[original])
        objects[key]['shared_with'] = original
        objects[key]['source_asset'] = key
        objects[key]['collision_parts'] = copy.deepcopy(objects[original]['collision_parts'])
    for key in ['suite-rug', 'suite-stool']:
        path = home['furniture_assets'][key]
        document, binary = common.read_glb(ROOT / path.removeprefix('res://'))
        views = common.decode_views(document, binary)
        bounds, triangles = common.geometry_bounds(document, views)
        objects[key] = {'asset': path, 'room': 'master', 'material_profile': 'living', 'reviewed': False,
                        'source_asset': key, 'local_bounds': bounds, 'triangles': triangles,
                        'surface_count': sum(len(m['primitives']) for m in document['meshes']),
                        'nominal_size': [originals[key]['sx'], originals[key]['sz'], originals[key]['sy']],
                        'collision_parts': private_collision(originals[key], key),
                        'tint_materials': ['fabric' if key == 'suite-rug' else originals[key]['material']],
                        'notes': 'Original geometry retained; existing shared metric fabric finish is applied.'}
    master, master_views, partition = master_context()
    master_info = write_asset(ROOT / 'assets/bedrooms/master-context.glb', master, master_views)
    headboard, headboard_views = extract(*loaded['master'], 'suite-headboard')
    headboard_info = write_asset(ROOT / 'assets/bedrooms/suite-headboard.glb', headboard, headboard_views)
    headboard_info.update({'id': 'suite-headboard', 'room': 'master', 'category': 'wall_detail',
                          'position': [0,0,0], 'rotation_degrees': [0,0,0],
                          'collision': True, 'collision_parts': [common.collision_box([5.12,.65,.30],[3.14,1.15,.09])],
                          'material_profile': 'authored'})
    office, office_views = make_office_fixed(*loaded['office'])
    office_info = write_asset(ROOT / 'assets/office/office-fixed.glb', office, office_views)
    door, door_views = make_door(*loaded['office'])
    door_info = write_asset(ROOT / 'assets/office/office-door.glb', door, door_views)
    budgets = {}
    for room, limit, surfaces in [('master',250000,50),('guest',65000,14),('office',220000,70)]:
        moving = [o for o in objects.values() if o['room'] == room]
        fixed_entries = [headboard_info,master_info] if room == 'master' else [office_info,door_info] if room == 'office' else []
        triangles = sum(o['triangles'] for o in moving + fixed_entries)
        surface_count = sum(o['surface_count'] for o in moving + fixed_entries)
        assert triangles <= limit and surface_count <= surfaces, (room,triangles,surface_count)
        budgets[room] = {'triangles': triangles, 'surface_count': surface_count,
                         'max_triangles': limit, 'max_surfaces': surfaces}
    manifest = {'schema_version': 1, 'generator': 'tools/blender/build_private_rooms.py',
                'sources': [{'asset': str(p.relative_to(ROOT)), 'sha256': digest(p)} for p in SOURCES.values()],
                'objects': objects, 'assets': [headboard_info], 'replaced_architecture': [],
                'replaced_static': [
                    {'source': 'res://assets/legacy/fixed-master.glb', 'replacement': master_info['asset'],
                     'material_profile': 'legacy', **partition, 'geometry': master_info},
                    {'source': 'res://assets/legacy/fixed-office.glb', 'replacement': office_info['asset'],
                     'material_profile': 'authored', 'category': 'wall_detail', 'collision': True,
                     'collision_parts': office_collisions(), 'source_triangles': 44416,
                     'retained_triangles': 0, 'removed_triangles': 44416, 'geometry': office_info}],
                'office_door_asset': door_info['asset'], 'office_door': door_info,
                'light_fixtures': [{'id': 'master-headboard', 'asset': headboard_info['asset']}],
                'budgets': budgets,
                'notes': [
                    'Eleven stable movable identities use nine reviewed GLB templates; paired nightstands and lamps share immutable geometry only.',
                    'Suite rug and vanity stool retain original geometry with metric fabric detail; they do not have reviewed Blender replacements.',
                    'The office rug is lifted 30 mm inside its template to correct the authoring offset; saved object positions never change.',
                    'Original room rotation/translation and the shelf offset are applied exactly once to fixed office fittings.',
                    'The entire old office fittings batch is replaced once; the master batch subtracts exactly 300 headboard and 12 diffuser triangles.',
                    'The reviewed hidden door uses the exact original hinge translation and Open quaternion/time data, with new frame/leaf geometry.',
                    'Bed and nightstand collision boxes are measured from reviewed connected wood/fabric components; old foot positions are removed while under-furniture gaps stay open.',
                    'Tint normalization preserves fine texture variation, material factor and independent colors without recoloring metal, wood or bedding accents accidentally.',
                    'Bed linen, cotton and upholstery base-color images receive the living fabric finish once per image before tint normalization: mean dye and fine weave remain, broad mottling is subdued; normals, roughness, UVs and source images are unchanged.',
                    'Godot imports generate distance LODs and embedded mipmaps; these resource budgets are not native Mac FPS measurements.'
                ]}
    MANIFEST.write_text(json.dumps(manifest,indent=2,ensure_ascii=False)+'\n')
    print('PRIVATE_ROOMS',json.dumps(budgets),flush=True)


if __name__ == '__main__':
    main()
