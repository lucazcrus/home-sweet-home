#!/usr/bin/env python3
"""Prepare the authored living-room assets for Godot, without remodelling them.

The source export uses EXT_meshopt_compression, which Godot 4.7 cannot import.
Decode that transport format, extract only the six used furniture templates,
and keep their geometry, UVs, normals and baked PBR finishes. Two chairs share
one output. Nothing is downloaded by the app or by this script.

Development dependencies: numpy, Pillow, meshoptimizer==0.2.30a0.
Run from the repository root: python3 tools/blender/build_living_room.py
"""

from __future__ import annotations

import copy
import hashlib
import io
import json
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
}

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
}

TINT_MATERIALS = {
    "living-sofa": ["upholstery"],
    "living-chair": ["terracotta", "terracotta_soft"],
    "living-coffee": ["oak", "oak_vertical"],
    "living-side-table": ["oak", "oak_vertical"],
    "living-rug": ["linen"],
    "living-lamp": ["lampshade"],
}

# The Blender review used a cloudy dye variation that reads as dirty patches
# under a moving real-time light. Retain its fine weave and mean dye color,
# but keep the low-frequency signal subdued. The rug's designed border and
# leather/wood grain are deliberately outside this treatment.
REFINED_FABRICS = {"upholstery", "fabric", "sage", "throw"}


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


def refine_fabric_albedo(material, document, views):
    pbr = material.get("pbrMetallicRoughness", {})
    if material["name"] not in REFINED_FABRICS or "baseColorTexture" not in pbr:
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
        if material["name"] in TINT_MATERIALS[object_id]:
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
        entry = copy.deepcopy(manifest["objects"][object_id])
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
    manifest.update({"generator": "tools/blender/build_living_room.py", "objects": objects,
                     "unique_asset_triangles": sum(o["triangles"] for o in objects.values() if "shared_with" not in o),
                     "instanced_triangles": sum(o["triangles"] for o in objects.values()),
                     "source": {"asset": "assets/imported/living/furniture.glb", "commit": SOURCE_COMMIT,
                                "sha256": hashlib.sha256(SOURCE.read_bytes()).hexdigest()},
                     "notes": [
                         "Geometry, UVs, normals and baked PBR finishes come from the user's reviewed Blender living-room export.",
                         "Required meshopt transport compression is decoded offline; runtime assets are ordinary glTF 2.0.",
                         "The six templates replace the previous six files in place; both chairs reuse one asset.",
                         "Stable object IDs, saved layout coordinates, floor pivots and existing compound collision parts are preserved.",
                         "The sofa depth is fitted once to the existing console clearance; coffee-table feet receive a 3.1 mm floor correction.",
                         "Tintable base-color textures retain their variation with broad color moved into the material factor.",
                         "Linen, wool cushions and the throw retain fine weave and average dye color with subdued low-frequency mottling.",
                         "Godot imports generate distance LODs; close-up geometry remains the authored review, with no new hair simulation.",
                     ]})
    assert manifest["instanced_triangles"] < 260000
    MANIFEST.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    print("HOME_REVIEWED_LIVING", manifest["instanced_triangles"], "instanced triangles")


if __name__ == "__main__":
    main()
