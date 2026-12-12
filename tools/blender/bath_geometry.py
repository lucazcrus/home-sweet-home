#!/usr/bin/env python3
"""Deterministic metric, Y-up authoring helpers for Home's small fixed rooms.

Only NumPy and Pillow are required. Geometry is batched by material, not by
decorative part. Rounded solids have analytic vertex normals; hollow fittings
use real section geometry. glTF embeds the original PNG maps. No scene runtime,
Blender installation, network download or mesh compression is required.
"""
from __future__ import annotations

import hashlib
import copy
import io
import json
import math
from pathlib import Path
import struct

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]


def unit(value):
    a = np.asarray(value, dtype=float)
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)


def collision_box(center, size, rotation=None):
    result = {'center': [round(float(x), 6) for x in center],
              'size': [round(float(x), 6) for x in size]}
    result['rotation'] = [float(x) for x in rotation] if rotation is not None else [0., 0., 0., 1.]
    return result


def rounded_rect_loop(width, depth, radius, segments=6):
    """Counter-clockwise XZ coordinates, viewed from below (glTF Y-up)."""
    radius = min(float(radius), width / 2, depth / 2)
    points = []
    for cx, cz, start in ((width / 2 - radius, depth / 2 - radius, 0),
                          (-width / 2 + radius, depth / 2 - radius, 90),
                          (-width / 2 + radius, -depth / 2 + radius, 180),
                          (width / 2 - radius, -depth / 2 + radius, 270)):
        for theta in np.linspace(math.radians(start), math.radians(start + 90), segments + 1):
            points.append((cx + radius * math.cos(theta), cz + radius * math.sin(theta)))
    return np.asarray(points, dtype=float)


def _rotation(value):
    if value is None:
        return np.eye(3)
    a = np.asarray(value, dtype=float)
    if a.shape == (3, 3):
        return a
    # Three Euler angles in DEGREES, applied X then Y then Z.
    x, y, z = np.radians(a)
    rx = np.array(((1, 0, 0), (0, np.cos(x), -np.sin(x)), (0, np.sin(x), np.cos(x))))
    ry = np.array(((np.cos(y), 0, np.sin(y)), (0, 1, 0), (-np.sin(y), 0, np.cos(y))))
    rz = np.array(((np.cos(z), -np.sin(z), 0), (np.sin(z), np.cos(z), 0), (0, 0, 1)))
    return rz @ ry @ rx


class Scene:
    def __init__(self, name):
        self.name = name
        self.materials = []
        self.images = []
        self.image_keys = {}
        self.parts = {}

    def _texture(self, path, roughness=False):
        path = Path(path)
        key = (str(path.resolve()), roughness)
        if key not in self.image_keys:
            if roughness:
                gray = Image.open(path).convert('L')
                image = Image.merge('RGB', (Image.new('L', gray.size, 255), gray,
                                            Image.new('L', gray.size, 0)))
                buffer = io.BytesIO()
                image.save(buffer, format='PNG', optimize=False)
                data = buffer.getvalue()
            else:
                data = path.read_bytes()
            index = len(self.images)
            self.images.append((path.stem + ('_metallic_roughness' if roughness else ''), data))
            self.image_keys[key] = index
        return {'index': self.image_keys[key]}

    def material(self, name, color=(1, 1, 1), roughness=.5, metallic=0,
                 albedo=None, normal=None, roughness_texture=None,
                 double_sided=False, emissive=None, alpha_mode=None, normal_scale=.35):
        color = list(color)
        if len(color) == 3:
            color.append(1.)
        pbr = {'baseColorFactor': color, 'metallicFactor': metallic, 'roughnessFactor': roughness}
        if albedo:
            pbr['baseColorTexture'] = self._texture(albedo)
        if roughness_texture:
            pbr['metallicRoughnessTexture'] = self._texture(roughness_texture, True)
        material = {'name': name, 'pbrMetallicRoughness': pbr, 'doubleSided': double_sided}
        if normal:
            material['normalTexture'] = {**self._texture(normal), 'scale': normal_scale}
        if emissive is not None:
            material['emissiveFactor'] = list(emissive)
        if color[3] < 1 or alpha_mode:
            material['alphaMode'] = alpha_mode or 'BLEND'
        self.materials.append(material)
        return len(self.materials) - 1

    def mesh(self, name, positions, triangles, material, normals=None, uvs=None):
        positions = np.asarray(positions, dtype=float).reshape(-1, 3)
        triangles = np.asarray(triangles, dtype=np.int64).reshape(-1, 3)
        area = np.cross(positions[triangles[:, 1]] - positions[triangles[:, 0]],
                        positions[triangles[:, 2]] - positions[triangles[:, 0]])
        good = np.linalg.norm(area, axis=1) > 1e-12
        triangles, area = triangles[good], area[good]
        if normals is None:
            normals = np.zeros_like(positions)
            for axis in range(3):
                np.add.at(normals, triangles[:, axis], area)
            normals = unit(normals)
        else:
            normals = unit(normals)
        if uvs is None:
            uvs = positions[:, (0, 2)]
        assert np.isfinite(positions).all() and np.isfinite(normals).all()
        self.parts.setdefault(int(material), []).append({
            'name': name, 'positions': positions.astype('<f4'),
            'normals': np.asarray(normals, dtype='<f4'),
            'uvs': np.asarray(uvs, dtype='<f4'), 'triangles': triangles})

    def box(self, name, center, size, material, bevel=.01, segments=3,
            rotation=None, uv_scale=1):
        half = np.asarray(size, dtype=float) / 2
        radius = max(0, min(float(bevel), float(half.min()) * .98))
        inner = half - radius
        positions, normals, uvs, triangles = [], [], [], []
        for axis in range(3):
            b, c = (axis + 1) % 3, (axis + 2) % 3
            grids = []
            for dim in (b, c):
                if radius <= 1e-8:
                    grids.append(np.asarray((-half[dim], half[dim])))
                else:
                    edge = np.sin(np.linspace(0, math.pi / 2, segments + 1)) * radius
                    grids.append(np.unique(np.r_[-inner[dim] - edge[::-1], inner[dim] + edge]))
            gb, gc = grids
            for sign in (-1, 1):
                offset = len(positions)
                for qb in gb:
                    for qc in gc:
                        p = np.zeros(3)
                        p[axis], p[b], p[c] = sign * half[axis], qb, qc
                        if radius:
                            nearest = np.clip(p, -inner, inner)
                            n = unit(p - nearest)
                            p = nearest + n * radius
                        else:
                            n = np.zeros(3)
                            n[axis] = sign
                        positions.append(p)
                        normals.append(n)
                        uvs.append((qb * uv_scale, qc * uv_scale))
                for ib in range(len(gb) - 1):
                    for ic in range(len(gc) - 1):
                        a = offset + ib * len(gc) + ic
                        q = (a, a + len(gc), a + 1)
                        r = (a + 1, a + len(gc), a + len(gc) + 1)
                        triangles.extend((q, r) if sign == 1 else (q[::-1], r[::-1]))
        matrix = _rotation(rotation)
        self.mesh(name, np.asarray(positions) @ matrix.T + center, triangles, material,
                  np.asarray(normals) @ matrix.T, uvs)

    def loft(self, name, rings, material, cap_start=False, cap_end=False):
        rings = np.asarray(rings, dtype=float)
        count, n, _ = rings.shape
        positions = list(rings.reshape(-1, 3))
        triangles = []
        for row in range(count - 1):
            for i in range(n):
                a, an = row * n + i, row * n + (i + 1) % n
                b, bn = a + n, an + n
                triangles.extend(((a, b, an), (an, b, bn)))
        for enabled, row, reverse in ((cap_start, 0, False), (cap_end, count - 1, True)):
            if enabled:
                center = len(positions)
                positions.append(np.mean(rings[row], axis=0))
                for i in range(n):
                    tri = (center, row * n + i, row * n + (i + 1) % n)
                    triangles.append(tri[::-1] if reverse else tri)
        # Metric strip UVs, one repeat per meter. Separate seam vertices are
        # unnecessary for generated porcelain; mapped joinery uses box UVs.
        perimeter = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rings[0], axis=0), axis=1))]
        distance = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rings, axis=0), axis=2).mean(axis=1))]
        uvs = [(perimeter[i], distance[row]) for row in range(count) for i in range(n)]
        uvs += [(0, 0)] * (len(positions) - len(uvs))
        self.mesh(name, positions, triangles, material, uvs=uvs)

    def lathe(self, name, profile, material, center=(0, 0, 0), scale=(1, 1, 1), sides=64):
        theta = np.arange(sides) * 2 * math.pi / sides
        rings = []
        for radius, height in profile:
            ring = np.column_stack((radius * np.cos(theta), np.full(sides, height), radius * np.sin(theta)))
            rings.append(ring * scale + center)
        self.loft(name, rings, material)

    def cylinder(self, name, start, end, radius, material, sides=24, radius_end=None, cap=True):
        start, end = np.asarray(start, dtype=float), np.asarray(end, dtype=float)
        direction = unit(end - start)
        helper = np.array((1., 0, 0)) if abs(direction[0]) < .85 else np.array((0., 1, 0))
        u, v = unit(np.cross(direction, helper)), None
        v = np.cross(direction, u)
        theta = np.arange(sides) * 2 * math.pi / sides
        circle = np.cos(theta)[:, None] * u + np.sin(theta)[:, None] * v
        ring0 = start + circle * radius
        ring1 = end + circle * (radius if radius_end is None else radius_end)
        # These basis loops are reversed relative to XZ lathe loops.
        self.loft(name, [ring0[::-1], ring1[::-1]], material, cap_start=cap, cap_end=cap)

    def tube(self, name, points, radius, material, sides=12, cap=True):
        points = np.asarray(points, dtype=float)
        tangents = unit(np.gradient(points, axis=0))
        helper = np.array((1., 0, 0)) if abs(tangents[0, 0]) < .85 else np.array((0., 1, 0))
        u = unit(np.cross(tangents[0], helper))
        theta = np.arange(sides) * 2 * math.pi / sides
        rings = []
        for p, tangent in zip(points, tangents):
            u = unit(u - tangent * np.dot(u, tangent))
            v = np.cross(tangent, u)
            circle = np.cos(theta)[:, None] * u + np.sin(theta)[:, None] * v
            rings.append((p + radius * circle)[::-1])
        self.loft(name, rings, material, cap_start=cap, cap_end=cap)

    def write(self, path):
        path = Path(path)
        path.parent.mkdir(parents=True, exist_ok=True)
        used_materials = sorted(self.parts)
        material_remap = {old: new for new, old in enumerate(used_materials)}
        materials = [copy.deepcopy(self.materials[index]) for index in used_materials]
        texture_references = []
        for material in materials:
            pbr = material.get('pbrMetallicRoughness', {})
            for container, key in ((pbr, 'baseColorTexture'), (pbr, 'metallicRoughnessTexture'),
                                   (material, 'normalTexture'), (material, 'emissiveTexture'),
                                   (material, 'occlusionTexture')):
                if key in container:
                    texture_references.append(container[key])
        used_images = sorted({texture['index'] for texture in texture_references})
        image_remap = {old: new for new, old in enumerate(used_images)}
        for texture in texture_references:
            texture['index'] = image_remap[texture['index']]
        images = [self.images[index] for index in used_images]
        doc = {'asset': {'version': '2.0', 'generator': 'Home deterministic metric room authoring'},
               'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': [{'name': self.name, 'children': []}],
               'meshes': [], 'materials': materials, 'accessors': [], 'bufferViews': []}
        payloads = []
        if images:
            doc.update({'images': [], 'textures': [], 'samplers': [{'magFilter': 9729, 'minFilter': 9987, 'wrapS': 10497, 'wrapT': 10497}]})
        def view(data, target=None):
            index = len(payloads)
            payloads.append(data)
            info = {'buffer': 0, 'byteLength': len(data)}
            if target:
                info['target'] = target
            doc['bufferViews'].append(info)
            return index
        def accessor(values, kind, index=False):
            values = np.ascontiguousarray(values, dtype='<u4' if index else '<f4')
            acc = {'bufferView': view(values.tobytes(), 34963 if index else 34962),
                   'componentType': 5125 if index else 5126, 'count': len(values), 'type': kind}
            if kind == 'VEC3':
                acc.update({'min': values.min(axis=0).tolist(), 'max': values.max(axis=0).tolist()})
            result = len(doc['accessors'])
            doc['accessors'].append(acc)
            return result
        for name, data in images:
            index = len(doc['images'])
            doc['images'].append({'name': name, 'mimeType': 'image/png', 'bufferView': view(data)})
            doc['textures'].append({'source': index, 'sampler': 0})
        all_positions, triangle_count, component_count = [], 0, 0
        for mat, parts in sorted(self.parts.items()):
            positions, normals, uvs, indices = [], [], [], []
            offset = 0
            for part in parts:
                positions.append(part['positions']); normals.append(part['normals']); uvs.append(part['uvs'])
                indices.append(part['triangles'] + offset)
                offset += len(part['positions'])
            positions, normals, uvs = np.concatenate(positions), np.concatenate(normals), np.concatenate(uvs)
            indices = np.concatenate(indices).reshape(-1)
            attributes = {'POSITION': accessor(positions, 'VEC3'), 'NORMAL': accessor(normals, 'VEC3'), 'TEXCOORD_0': accessor(uvs, 'VEC2')}
            mesh_index = len(doc['meshes'])
            doc['meshes'].append({'name': self.materials[mat]['name'], 'primitives': [{'attributes': attributes, 'indices': accessor(indices, 'SCALAR', True), 'material': material_remap[mat]}],
                                  'extras': {'components': [part['name'] for part in parts]}})
            node_index = len(doc['nodes'])
            doc['nodes'].append({'name': self.materials[mat]['name'], 'mesh': mesh_index})
            doc['nodes'][0]['children'].append(node_index)
            all_positions.append(positions)
            triangle_count += len(indices) // 3
            component_count += len(parts)
        binary = bytearray()
        for info, payload in zip(doc['bufferViews'], payloads):
            binary.extend(b'\0' * ((-len(binary)) % 4))
            info['byteOffset'] = len(binary)
            binary.extend(payload)
        doc['buffers'] = [{'byteLength': len(binary)}]
        text = json.dumps(doc, ensure_ascii=False, separators=(',', ':')).encode()
        text += b' ' * ((-len(text)) % 4)
        binary.extend(b'\0' * ((-len(binary)) % 4))
        glb = struct.pack('<4sII', b'glTF', 2, 28 + len(text) + len(binary))
        glb += struct.pack('<I4s', len(text), b'JSON') + text + struct.pack('<I4s', len(binary), b'BIN\0') + binary
        path.write_bytes(glb)
        write_import(path)
        positions = np.concatenate(all_positions)
        return {'triangles': triangle_count, 'surface_count': len(doc['meshes']), 'component_count': component_count,
                'texture_count': len(images), 'bytes': len(glb), 'sha256': hashlib.sha256(glb).hexdigest(),
                'materials': [m['name'] for m in materials],
                'local_bounds': {'min': positions.min(axis=0).tolist(), 'max': positions.max(axis=0).tolist()}}


def write_import(path):
    path = Path(path)
    resource = 'res://' + str(path.relative_to(ROOT))
    fingerprint = hashlib.md5(resource.encode()).hexdigest()
    output = f'res://.godot/imported/{path.name}-{fingerprint}.scn'
    destination = path.with_suffix('.glb.import')
    if destination.exists():
        return
    template = (ROOT / 'assets/living/dining-chair.glb.import').read_text()
    text = '\n'.join(line for line in template.splitlines() if not line.startswith('uid=')) + '\n'
    text = text.replace('res://assets/living/dining-chair.glb', resource)
    text = text.replace('res://.godot/imported/dining-chair.glb-f1ed97bbc57b4c6276a36fe0b6bc2bfe.scn', output)
    destination.write_text(text)
