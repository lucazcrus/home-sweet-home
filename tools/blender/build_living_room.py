#!/usr/bin/env python3
"""Prepare the authored living-room assets for Godot, without remodelling them.

The source export uses EXT_meshopt_compression, which Godot 4.7 cannot import.
Decode that transport format, extract the eight movable and three fixed
furniture templates, and keep their geometry, UVs, normals and baked PBR finishes. Both lounge
chairs share one output, as do the six dining chairs. Nothing is downloaded
by the app or by this script.

Development dependencies: numpy, Pillow, meshoptimizer==0.2.30a0.
Run from the repository root: python3 tools/blender/build_living_room.py
"""

from __future__ import annotations

import copy
import hashlib
import io
import json
import math
from pathlib import Path
import struct

import meshoptimizer
import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/imported/living/furniture.glb"
MANIFEST = ROOT / "data/living_assets.json"
OUTPUT = ROOT / "assets/living"
SOURCE_COMMIT = "7f52da2f8058088a1c78a056a194e92634ce25ea"

ASSETS = {
    "living-sofa": "sofa", "living-chair": "armchair",
    "living-coffee": "coffee-table", "living-side-table": "side-table",
    "living-rug": "rug", "living-lamp": "lamp",
    "dining-table": "dining-table", "dining-chair": "dining-chair",
}

DINING_CHAIR_IDS = [f"chair-{row}-{width}" for width in ("7.5", "8.05", "8.6") for row in ("a", "b")]
DINING_PIVOT_LIFT = 0.001

MATERIAL_NAMES = {
    "Bases · bronze escurecido": "base_metal",
    "Sapatas · borracha grafite": "rubber",
    "Cordão · couro conhaque escuro": "leather_welt",
    "Linha · costura sela": "leather_stitch",
    "Poltronas · couro conhaque": "terracotta",
    "Poltronas · couro conhaque amaciado": "terracotta_soft",
    "Capa do livro · verde musgo": "book_cover",
    "Capa em tecido cru": "book_linen",
    "Carvalho oleado · fibras no sentido do pé": "oak_vertical",
    "Carvalho oleado · fibras no sentido do tampo": "oak",
    "Carvalho oleado · fibras no sentido da travessa": "oak_rail",
    "Cadeira · linho tramado areia": "fabric",
    "Latão escovado dos pinos de montagem": "brass",
    "Vivo da cadeira · linha de linho escura": "upholstery_welt",
    "Grés torneado · cru": "ceramic",
    "Grés vidrado · tabaco": "ceramic_glazed",
    "Papel sem brilho": "paper",
    "Abajur • feltro e borracha grafite": "lamp_felt",
    "Abajur • globo de vidro opalino marfim": "lampshade",
    "Abajur • latão champanhe escovado": "brass",
    "Tapete • debrum de lã e juta": "rug_binding",
    "Tapete • laçadas claras nas bordas": "rug_fiber",
    "Tapete • lã bouclé mesclada em areia": "linen",
    "Cordão · linho cru": "upholstery_welt",
    "Estofados · linho cru de trama irregular": "upholstery",
    "Estofados · linho lavado areia": "fabric",
    "Estofados · trama de lã oliva": "sage",
    "Franjas · fios de lã mesclados": "throw_fringe",
    "Linha · algodão cru": "upholstery_stitch",
    "Manta · lã e linho café com leite": "throw",
    "Marcenaria • carvalho claro acetinado": "cabinet_oak",
    "Marcenaria • ferragem em bronze": "cabinet_fitting",
    "Marcenaria • interior em madeira escurecida": "cabinet_recess",
    "Palhinha • fibra estreita tostada": "cane_dark",
    "Palhinha • fita natural dourada": "cane",
    "Fibra natural clara": "reed_light",
    "Fibra natural dourada": "reed",
    "Fibra natural escura": "reed_dark",
    "Metal do pendente": "pendant_metal",
}

TINT_MATERIALS = {
    "living-sofa": ["upholstery"],
    "living-chair": ["terracotta", "terracotta_soft"],
    "living-coffee": ["oak", "oak_vertical"],
    "living-side-table": ["oak", "oak_vertical"],
    "living-rug": ["linen"],
    "living-lamp": ["lampshade"],
    "dining-table": ["oak", "oak_vertical", "oak_rail"],
    "dining-chair": ["oak", "oak_vertical", "oak_rail"],
}

# The Blender review used a cloudy dye variation that reads as dirty patches
# under a moving real-time light. Retain its fine weave and mean dye color,
# but keep the low-frequency signal subdued. The rug's designed border and
# leather/wood grain are deliberately outside this treatment.
REFINED_FABRICS = {"upholstery", "fabric", "sage", "throw"}


def collision_box(center, size, rotation=(0, 0, 0, 1)):
    return {"center": [round(float(v), 9) for v in center],
            "size": [round(float(v), 9) for v in size],
            "rotation": [round(float(v), 12) for v in rotation]}


def profiled_leg_collisions(start, end, foot, shoulder):
    """Three aligned sections follow the authored tapered, splayed legs.

    Dimensions and section radii are from review_wood.profile_leg. Unlike a
    whole-furniture box, these keep the air below the seat/table traversable.
    """
    start, end = np.array(start, dtype=float), np.array(end, dtype=float)
    length = np.linalg.norm(end - start)
    up = (end - start) / length
    across = np.cross(up, [0, 0, 1])
    across /= np.linalg.norm(across)
    depth = np.cross(across, up)
    basis = np.column_stack((across, up, depth))
    w = math.sqrt(1 + np.trace(basis)) / 2
    rotation = [(basis[2, 1] - basis[1, 2]) / (4 * w),
                (basis[0, 2] - basis[2, 0]) / (4 * w),
                (basis[1, 0] - basis[0, 1]) / (4 * w), w]
    rings = [(0, .82), (.017, .99), (.08, 1), (.57, 1.32), (.88, 1.58), (.97, 1.48), (1, 1.42)]
    result = []
    for lower, upper in ((0, .57), (.57, .88), (.88, 1)):
        radius = max((foot * (1 - t) + shoulder * t) * factor
                     for t, factor in rings if lower <= t <= upper)
        center = start + (end - start) * ((lower + upper) / 2)
        # The source mesh is quantized; half a millimetre avoids tiny gaps
        # between its decoded vertices and the authored physical sections.
        result.append(collision_box(center, [radius * 2 + .001,
                                             length * (upper - lower) + .001,
                                             radius * 1.68 + .001], rotation))
    return result


def dining_collision_parts(template):
    """Authored physical dimensions, copied from the saved Blender review.

    The review's vase and the chair's curved back are separate solid parts;
    the space below them remains empty. No saved object transforms are used
    or changed while generating these local-space shapes.
    """
    parts = []
    if template == "dining-table":
        w, d, h = 1.75, .88, .76
        parts.append(collision_box([0, h - .038 / 2, 0], [w, .038, d]))
        parts.append(collision_box([0, h - .039 - .071 / 2, 0], [w * .914, .071, d * .827]))
        for side in (-1, 1):
            for end in (-1, 1):
                parts.extend(profiled_leg_collisions(
                    [side * w * .400, 0, end * d * .277],
                    [side * w * .383, h - .103, end * d * .252], .021, .027))
        for z in (-d * .285, d * .285):
            parts.append(collision_box([0, h - .091, z], [w * .862, .061, .034]))
        for x in (-w * .386, w * .386):
            parts.append(collision_box([x, h - .091, 0], [.042, .060, d * .554]))
        parts.append(collision_box([0, h + .085, .062], [.190, .170, .190]))
    elif template == "dining-chair":
        w, d, h = .45, .47, .84
        seat = h * .543
        for side in (-1, 1):
            parts.extend(profiled_leg_collisions(
                [side * w * .415, 0, -d * .391],
                [side * w * .362, seat - .046, -d * .321], .012, .015))
            parts.extend(profiled_leg_collisions(
                [side * w * .415, 0, d * .355],
                [side * w * .402, h - .078, d * .334], .012, .015))
            parts.append(collision_box([side * w * .366, seat - .051, 0], [.026, .046, d * .737]))
        for end in (-1, 1):
            parts.append(collision_box([0, seat - .052, d * .335 * end], [w * .772, .040, .026]))
        parts.append(collision_box([0, seat - .193, .010], [w * .720, .023, .032]))
        parts.append(collision_box([0, seat - .040, -d * .012], [w * .913, .037, d * .881]))
        parts.append(collision_box([0, seat - .003, -d * .029], [w * .894, .078, d * .839]))
        # Seven short envelopes follow the curved back without filling the
        # open area below it or making the whole chair a rectangular block.
        for lower, upper in zip(np.linspace(-1, 1, 8)[:-1], np.linspace(-1, 1, 8)[1:]):
            span = np.linspace(lower, upper, 17)
            x = span * w * .466
            z = d * (.433 - .149 * span * span)
            y = h - .102 + .012 * span * span
            thickness = .019 * (1 - .24 * np.abs(span))
            height = .071 * (1 - .23 * np.abs(span))
            minimum = np.array([x.min(), (y - height).min(), (z - thickness).min()]) - .0005
            maximum = np.array([x.max(), (y + height).max(), (z + thickness).max()]) + .0005
            parts.append(collision_box((minimum + maximum) / 2, maximum - minimum))
    else:
        raise ValueError(f"Unknown dining template: {template}")
    for part in parts:
        part["center"][1] = round(part["center"][1] + DINING_PIVOT_LIFT, 9)
    return parts


def dining_entry(template):
    size = [1.75, .76, .88] if template == "dining-table" else [.45, .84, .47]
    return {"asset": f"res://assets/living/{template}.glb",
            "nominal_size": size, "collision_parts": dining_collision_parts(template)}


def read_glb(path: Path):
    payload = path.read_bytes()
    magic, version, declared = struct.unpack_from("<4sII", payload)
    assert magic == b"glTF" and version == 2 and declared == len(payload)
    chunks = {}
    offset = 12
    while offset < len(payload):
        length, kind = struct.unpack_from("<I4s", payload, offset)
        chunks[kind] = payload[offset + 8:offset + 8 + length]
        offset += length + 8
    return json.loads(chunks[b"JSON"]), chunks[b"BIN\0"]


def decode_views(document, binary):
    result = []
    for view in document["bufferViews"]:
        compressed = view.get("extensions", {}).get("EXT_meshopt_compression")
        if compressed is None:
            assert view["buffer"] == 0
            start = view.get("byteOffset", 0)
            result.append(binary[start:start + view["byteLength"]])
            continue
        assert compressed["buffer"] == 0
        start = compressed.get("byteOffset", 0)
        payload = binary[start:start + compressed["byteLength"]]
        count, stride = compressed["count"], compressed["byteStride"]
        mode = compressed["mode"]
        if mode == "ATTRIBUTES":
            decoded = meshoptimizer.decode_vertex_buffer(count, stride, payload)
            filter_name = compressed.get("filter", "NONE")
            filters = {"EXPONENTIAL": meshoptimizer.decode_filter_exp,
                       "OCTAHEDRAL": meshoptimizer.decode_filter_oct,
                       "QUATERNION": meshoptimizer.decode_filter_quat}
            if filter_name != "NONE":
                decoded = filters[filter_name](decoded, count, stride)
        elif mode == "TRIANGLES":
            decoded = meshoptimizer.decode_index_buffer(count, stride, payload)
        elif mode == "INDICES":
            decoded = meshoptimizer.decode_index_sequence(count, stride, payload)
        else:
            raise ValueError(f"Unsupported meshopt buffer mode: {mode}")
        # The Python index wrapper allocates uint32 even for uint16 streams.
        # Decode writes packed bytes; use exactly the advertised byte count.
        raw = decoded.tobytes()[:count * stride]
        assert len(raw) == view["byteLength"]
        result.append(raw)
    return result


def texture_slots(value):
    if isinstance(value, dict):
        for key, child in value.items():
            if key.endswith("Texture") and isinstance(child, dict) and "index" in child:
                yield child
            else:
                yield from texture_slots(child)
    elif isinstance(value, list):
        for child in value:
            yield from texture_slots(child)


def srgb_to_linear(value):
    return np.where(value <= 0.04045, value / 12.92, ((value + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(value):
    return np.where(value <= 0.0031308, value * 12.92, 1.055 * value ** (1.0 / 2.4) - 0.055)


def refine_fabric_albedo(material, document, views, force=False):
    pbr = material.get("pbrMetallicRoughness", {})
    if (not force and material["name"] not in REFINED_FABRICS) or "baseColorTexture" not in pbr:
        return
    image_index = document["textures"][pbr["baseColorTexture"]["index"]]["source"]
    image = document["images"][image_index]
    image_view = image["bufferView"]
    source = Image.open(io.BytesIO(views[image_view])).convert("RGBA")
    pixels = np.asarray(source, dtype=np.float64) / 255.0
    linear = srgb_to_linear(pixels[:, :, :3])
    height, width = linear.shape[:2]
    sigma = min(height, width) * 0.022
    frequency_x = np.fft.fftfreq(width)[None, :]
    frequency_y = np.fft.fftfreq(height)[:, None]
    # Frequency filtering wraps at the existing tile seam, unlike a clamped
    # image blur. No new seam appears when metric UVs repeat the fabric.
    gaussian = np.exp(-2 * np.pi**2 * sigma**2 * (frequency_x**2 + frequency_y**2))
    broad = np.fft.ifft2(np.fft.fft2(linear, axes=(0, 1)) * gaussian[:, :, None], axes=(0, 1)).real
    mean = linear.mean(axis=(0, 1))
    refined = np.clip(mean + (broad - mean) * 0.18 + (linear - broad) * 0.85, 0.0, 1.0)
    pixels[:, :, :3] = linear_to_srgb(refined)
    output = io.BytesIO()
    Image.fromarray(np.rint(pixels * 255.0).astype(np.uint8), "RGBA").save(output, format="PNG", optimize=True)
    views[image_view] = output.getvalue()
    image["mimeType"] = "image/png"
    material.setdefault("extras", {})["home_fabric_finish"] = "subtle-dye-fine-weave"


def neutralize_tint_texture(material, document, views):
    """Move a texture's broad color into its factor, preserving the finish.

    This reconstructs the authored color in linear light (subject only to PNG
    quantization), while a new tint changes the material instead of multiplying
    a saturated orange or brown photograph. Normal/roughness maps stay intact.
    """
    pbr = material.get("pbrMetallicRoughness", {})
    if "baseColorTexture" not in pbr:
        return
    image_index = document["textures"][pbr["baseColorTexture"]["index"]]["source"]
    image = document["images"][image_index]
    image_view = image["bufferView"]
    source = Image.open(io.BytesIO(views[image_view])).convert("RGBA")
    pixels = np.asarray(source, dtype=np.float64) / 255.0
    linear = srgb_to_linear(pixels[:, :, :3])
    broad_color = np.maximum(linear.max(axis=(0, 1)), 0.001)
    normalized = np.clip(linear / broad_color, 0.0, 1.0)
    pixels[:, :, :3] = linear_to_srgb(normalized)
    output = io.BytesIO()
    Image.fromarray(np.rint(pixels * 255.0).astype(np.uint8), "RGBA").save(output, format="PNG", optimize=True)
    views[image_view] = output.getvalue()
    image["mimeType"] = "image/png"
    factor = pbr.get("baseColorFactor", [1.0, 1.0, 1.0, 1.0])
    pbr["baseColorFactor"] = [float(factor[i] * broad_color[i]) for i in range(3)] + [factor[3]]
    material.setdefault("extras", {})["home_tint_normalized"] = True


def node_matrix(node):
    if "matrix" in node:
        return np.array(node["matrix"]).reshape(4, 4).T
    x, y, z, w = node.get("rotation", [0, 0, 0, 1])
    rotation = np.array([
        [1 - 2*y*y - 2*z*z, 2*x*y - 2*z*w, 2*x*z + 2*y*w],
        [2*x*y + 2*z*w, 1 - 2*x*x - 2*z*z, 2*y*z - 2*x*w],
        [2*x*z - 2*y*w, 2*y*z + 2*x*w, 1 - 2*x*x - 2*y*y],
    ])
    result = np.eye(4)
    result[:3, :3] = rotation @ np.diag(node.get("scale", [1, 1, 1]))
    result[:3, 3] = node.get("translation", [0, 0, 0])
    return result


def geometry_bounds(document, views):
    points = []
    triangles = 0
    def visit(index, parent):
        nonlocal triangles
        node = document["nodes"][index]
        transform = parent @ node_matrix(node)
        if "mesh" in node:
            for primitive in document["meshes"][node["mesh"]]["primitives"]:
                accessor = document["accessors"][primitive["attributes"]["POSITION"]]
                assert accessor["componentType"] == 5126
                view = document["bufferViews"][accessor["bufferView"]]
                position = np.ndarray((accessor["count"], 3), dtype="<f4",
                                      buffer=views[accessor["bufferView"]],
                                      offset=accessor.get("byteOffset", 0),
                                      strides=(view.get("byteStride", 12), 4))
                assert np.isfinite(position).all()
                points.append((np.column_stack((position, np.ones(len(position)))) @ transform.T)[:, :3])
                triangles += document["accessors"][primitive["indices"]]["count"] // 3
        for child in node.get("children", []):
            visit(child, transform)
    for node in document["scenes"][0]["nodes"]:
        visit(node, np.eye(4))
    combined = np.concatenate(points)
    return {"min": combined.min(axis=0).round(6).tolist(),
            "max": combined.max(axis=0).round(6).tolist()}, triangles


def extract(source, decoded, object_id, root_name):
    source = copy.deepcopy(source)
    views = list(decoded)
    root_index = next(i for i in source["scenes"][source.get("scene", 0)]["nodes"]
                      if source["nodes"][i].get("name") == root_name)
    nodes = []
    def visit(index):
        nodes.append(index)
        for child in source["nodes"][index].get("children", []):
            visit(child)
    visit(root_index)
    meshes = sorted({source["nodes"][i]["mesh"] for i in nodes if "mesh" in source["nodes"][i]})
    materials = sorted({p["material"] for i in meshes for p in source["meshes"][i]["primitives"]})
    for index in materials:
        material = source["materials"][index]
        original_name = material["name"]
        material["name"] = MATERIAL_NAMES.get(original_name, original_name)
        material.setdefault("extras", {}).update({"home_reviewed": True, "source_material": original_name})
        refine_fabric_albedo(material, source, views)
        if material["name"] in TINT_MATERIALS.get(object_id, []):
            neutralize_tint_texture(material, source, views)
    textures = sorted({slot["index"] for i in materials for slot in texture_slots(source["materials"][i])})
    images = sorted({source["textures"][i]["source"] for i in textures})
    samplers = sorted({source["textures"][i]["sampler"] for i in textures if "sampler" in source["textures"][i]})
    accessors = sorted({index for i in meshes for primitive in source["meshes"][i]["primitives"]
                        for index in [primitive["indices"], *primitive["attributes"].values()]})
    buffers = sorted({source["accessors"][i]["bufferView"] for i in accessors}
                     | {source["images"][i]["bufferView"] for i in images})
    selected = {"nodes": nodes, "meshes": meshes, "materials": materials, "textures": textures,
                "images": images, "samplers": samplers, "accessors": accessors, "bufferViews": buffers}
    remap = {key: {old: new for new, old in enumerate(indices)} for key, indices in selected.items()}
    result = {key: [source[key][i] for i in indices] for key, indices in selected.items()}
    result.update({"asset": {"version": "2.0", "generator": "Home reviewed-asset preparation"},
                   "scene": 0, "scenes": [{"name": object_id, "nodes": [0]}]})
    result["extensionsUsed"] = [e for e in source.get("extensionsUsed", []) if e != "EXT_meshopt_compression"]
    result["extensionsRequired"] = [e for e in source.get("extensionsRequired", []) if e != "EXT_meshopt_compression"]
    for node in result["nodes"]:
        if "mesh" in node:
            node["mesh"] = remap["meshes"][node["mesh"]]
        if "children" in node:
            node["children"] = [remap["nodes"][i] for i in node["children"]]
    root = result["nodes"][0]
    root["name"] = object_id
    root.setdefault("extras", {}).update({"home_source_commit": SOURCE_COMMIT, "home_source_asset": root_name})
    # Keep the authored sofa inside the already-tested back-console clearance.
    # The small depth adjustment is applied once to the template, never to saves.
    if object_id == "living-sofa":
        root["scale"] = [0.998, 1.0, 0.934]
    if object_id == "living-coffee":
        root["translation"] = [0, 0.0031, 0]
    if object_id in ("dining-table", "dining-chair"):
        # Meshopt quantization puts the feet 0.977 mm below the authored
        # floor. Correct the template once; object IDs and saves stay intact.
        root["translation"] = [0, DINING_PIVOT_LIFT, 0]
    for mesh in result["meshes"]:
        for primitive in mesh["primitives"]:
            primitive["material"] = remap["materials"][primitive["material"]]
            primitive["indices"] = remap["accessors"][primitive["indices"]]
            primitive["attributes"] = {name: remap["accessors"][i] for name, i in primitive["attributes"].items()}
    for material in result["materials"]:
        for slot in texture_slots(material):
            slot["index"] = remap["textures"][slot["index"]]
    for texture in result["textures"]:
        texture["source"] = remap["images"][texture["source"]]
        if "sampler" in texture:
            texture["sampler"] = remap["samplers"][texture["sampler"]]
    for image in result["images"]:
        image["bufferView"] = remap["bufferViews"][image["bufferView"]]
    for accessor in result["accessors"]:
        accessor["bufferView"] = remap["bufferViews"][accessor["bufferView"]]
    compact_views = [views[i] for i in buffers]
    for view in result["bufferViews"]:
        view.pop("extensions", None)
        view["buffer"] = 0
    bounds, triangles = geometry_bounds(result, compact_views)
    return result, compact_views, bounds, triangles


def write_glb(path, document, views):
    binary = bytearray()
    for info, payload in zip(document["bufferViews"], views):
        binary.extend(b"\0" * ((-len(binary)) % 4))
        info["byteOffset"] = len(binary)
        info["byteLength"] = len(payload)
        binary.extend(payload)
    document["buffers"] = [{"byteLength": len(binary)}]
    text = json.dumps(document, separators=(",", ":"), ensure_ascii=False).encode()
    text += b" " * ((-len(text)) % 4)
    binary.extend(b"\0" * ((-len(binary)) % 4))
    payload = struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(binary))
    payload += struct.pack("<I4s", len(text), b"JSON") + text
    payload += struct.pack("<I4s", len(binary), b"BIN\0") + binary
    path.write_bytes(payload)


def main():
    source, binary = read_glb(SOURCE)
    decoded = decode_views(source, binary)
    manifest = json.loads(MANIFEST.read_text())
    objects = {}
    for object_id, root_name in ASSETS.items():
        document, views, bounds, triangles = extract(source, decoded, object_id, root_name)
        assert triangles < 120000
        assert bounds["min"][1] >= -0.001
        entry = (dining_entry(object_id) if object_id.startswith("dining-")
                 else copy.deepcopy(manifest["objects"][object_id]))
        for axis, nominal in ((0, entry["nominal_size"][0]), (2, entry["nominal_size"][2])):
            assert bounds["min"][axis] >= -nominal / 2 - 0.002, (object_id, bounds)
            assert bounds["max"][axis] <= nominal / 2 + 0.002, (object_id, bounds)
        destination = OUTPUT / f"{object_id}.glb"
        write_glb(destination, document, views)
        entry.update({"triangles": triangles, "local_bounds": bounds,
                      "bytes": destination.stat().st_size,
                      "materials": [m["name"] for m in document["materials"]],
                      "tint_materials": TINT_MATERIALS[object_id],
                      "material_profile": "living_reviewed", "source_asset": root_name,
                      "texture_count": len(document["images"]),
                      "surface_count": sum(len(m["primitives"]) for m in document["meshes"])})
        objects[object_id] = entry
        print(object_id, triangles, "triangles", entry["surface_count"], "surfaces", entry["bytes"], "bytes", flush=True)
    objects["living-chair-b"] = {**copy.deepcopy(objects["living-chair"]), "shared_with": "living-chair"}
    dining_chair = objects.pop("dining-chair")
    for index, object_id in enumerate(DINING_CHAIR_IDS):
        objects[object_id] = copy.deepcopy(dining_chair)
        if index:
            objects[object_id]["shared_with"] = DINING_CHAIR_IDS[0]
    budgets = {}
    for group, ids, triangle_limit in (
        ("living", [key for key in objects if key.startswith("living-")], 260000),
        ("dining", ["dining-table", *DINING_CHAIR_IDS], 80000),
    ):
        triangles = sum(objects[key]["triangles"] for key in ids)
        surfaces = sum(objects[key]["surface_count"] for key in ids)
        assert triangles < triangle_limit, (group, triangles)
        assert surfaces <= 40, (group, surfaces)
        budgets[group] = {"object_ids": ids, "max_triangles": triangle_limit,
                          "max_surfaces": 40, "instanced_triangles": triangles,
                          "surface_count": surfaces}
    manifest.update({"generator": "tools/blender/build_living_room.py", "objects": objects,
                     "unique_asset_triangles": sum(o["triangles"] for o in objects.values() if "shared_with" not in o),
                     "instanced_triangles": sum(o["triangles"] for o in objects.values()),
                     "budgets": budgets,
                     "source": {"asset": "assets/imported/living/furniture.glb", "commit": SOURCE_COMMIT,
                                "sha256": hashlib.sha256(SOURCE.read_bytes()).hexdigest()},
                     "notes": [
                         "Geometry, UVs, normals and baked PBR finishes come from the user's reviewed Blender living-room export.",
                         "Required meshopt transport compression is decoded offline; runtime assets are ordinary glTF 2.0.",
                         "Eight templates serve fourteen stable furniture IDs; lounge chairs and dining chairs each reuse their own shared asset.",
                         "Stable object IDs, saved layout coordinates, nominal dimensions and floor pivots are preserved.",
                         "The existing living collision parts are preserved; dining compound colliders follow the reviewed splayed legs, seats, curved backs and tabletop.",
                         "The sofa depth is fitted once to the existing console clearance; coffee-table feet receive a 3.1 mm floor correction.",
                         "Dining templates receive a 1 mm floor correction for source quantization, without scaling their geometry or changing saved poses.",
                         "Living retains its original 260,000 triangle/40-surface ceiling; dining has a separate 80,000 triangle/40-surface ceiling before imported LODs.",
                         "Tintable base-color textures retain their variation with broad color moved into the material factor.",
                         "Linen, wool cushions and the throw retain fine weave and average dye color with subdued low-frequency mottling.",
                         "Godot imports generate distance LODs; close-up geometry remains the authored review, with no new hair simulation.",
                     ]})
    MANIFEST.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    print("HOME_REVIEWED_LIVING", budgets["living"]["instanced_triangles"], "instanced triangles")
    print("HOME_REVIEWED_DINING", budgets["dining"]["instanced_triangles"], "instanced triangles")
    # Fixed furniture uses the same reviewed source and must be regenerated
    # with its exact legacy subtraction, never layered over its old meshes.
    from build_living_fixed import build_fixed_assets
    build_fixed_assets(source, decoded)


if __name__ == "__main__":
    main()
