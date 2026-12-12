#!/usr/bin/env python3
"""Prepare the reviewed garden and complete cars in the single Home project.

The existing Blender exports are immutable authoring inputs. Meshopt transport
compression is decoded offline; only identical car materials are batched. The
original garden frame is copied exactly and the two original garden fixtures
are restored from their documented dimensions (they were absent from the old
static export). No Blender, downloads or runtime mesh processing is needed.
"""
from __future__ import annotations

import copy
import hashlib
import json
import math
from pathlib import Path

import numpy as np

import build_living_room as common
from build_living_fixed import array, write_import

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = ROOT / "data/outdoor_assets.json"
SOURCE_COMMIT = "7f52da2f8058088a1c78a056a194e92634ce25ea"
GARDEN_SOURCE = ROOT / "assets/imported/winter-garden/garden.glb"
GARDEN_STATIC_SOURCE = ROOT / "assets/imported/winter-garden/fixed-winter-source.glb"


def box(center, size):
    return {"center": list(center), "size": list(size), "rotation": [0, 0, 0, 1]}


def provenance(path):
    return {"asset": str(path.relative_to(ROOT)), "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
            "commit": SOURCE_COMMIT}


def write_asset(path, document, views):
    path.parent.mkdir(parents=True, exist_ok=True)
    common.write_glb(path, document, views)
    write_import(path)
    bounds, triangles = common.geometry_bounds(document, views)
    return {"asset": "res://" + str(path.relative_to(ROOT)), "local_bounds": bounds,
            "triangles": triangles,
            "surface_count": sum(len(m["primitives"]) for m in document["meshes"]),
            "texture_count": len(document.get("images", [])), "bytes": path.stat().st_size,
            "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
            "materials": [m["name"] for m in document["materials"]]}


def append_accessor(document, views, values, kind, target=34962):
    values = np.ascontiguousarray(values)
    component = {"float32": 5126, "uint32": 5125, "uint16": 5123, "uint8": 5121}[str(values.dtype)]
    view_index = len(views)
    views.append(values.tobytes())
    document["bufferViews"].append({"buffer": 0, "byteLength": values.nbytes, "target": target})
    accessor = {"bufferView": view_index, "componentType": component, "count": len(values), "type": kind}
    if kind == "VEC3":
        accessor.update({"min": values.min(axis=0).astype(float).tolist(),
                         "max": values.max(axis=0).astype(float).tolist()})
    document["accessors"].append(accessor)
    return len(document["accessors"]) - 1


def empty_document(name):
    return {"asset": {"version": "2.0", "generator": "Home reviewed outdoor preparation"},
            "scene": 0, "scenes": [{"name": name, "nodes": [0]}],
            "nodes": [{"name": name, "children": []}], "meshes": [], "materials": [],
            "accessors": [], "bufferViews": [], "buffers": []}


def add_mesh(document, views, name, attributes, indices, material):
    primitive = {"material": material, "attributes": {}}
    for key, values in attributes.items():
        kind = "VEC%d" % values.shape[1]
        primitive["attributes"][key] = append_accessor(document, views, values, kind)
    primitive["indices"] = append_accessor(document, views, np.asarray(indices, dtype=np.uint32).reshape(-1), "SCALAR", 34963)
    document["meshes"].append({"name": name, "primitives": [primitive]})
    document["nodes"].append({"name": name, "mesh": len(document["meshes"]) - 1})
    document["nodes"][0]["children"].append(len(document["nodes"]) - 1)


def batch_car(source, views, name):
    """Bake rigid node transforms and batch only visually identical materials.

    No triangle decimation or reassignment of differing roughness/clearcoat is
    performed. Glass, paint, tyres, trim and lights retain their own finishes.
    """
    assert not source.get("images") and not source.get("animations")
    document = empty_document(name)
    for key in ("extensionsUsed", "extensionsRequired"):
        document[key] = [item for item in source.get(key, []) if item != "EXT_meshopt_compression"]
    material_ids = {}
    old_to_new = {}
    for index, material in enumerate(source["materials"]):
        signature = json.dumps({k: v for k, v in material.items() if k not in ("name", "extras")}, sort_keys=True)
        if signature not in material_ids:
            material_ids[signature] = len(document["materials"])
            document["materials"].append(copy.deepcopy(material))
        old_to_new[index] = material_ids[signature]
    groups = {}

    def visit(index, parent):
        node = source["nodes"][index]
        transform = parent @ common.node_matrix(node)
        normal_transform = np.linalg.inv(transform[:3, :3]).T
        assert np.linalg.det(transform[:3, :3]) > 0, "Review car requires positive rigid transforms"
        if "mesh" in node:
            for primitive in source["meshes"][node["mesh"]]["primitives"]:
                assert primitive.get("mode", 4) == 4
                assert {"POSITION", "NORMAL"}.issubset(primitive["attributes"])
                assert set(primitive["attributes"]).issubset({"POSITION", "NORMAL", "TEXCOORD_0"})
                attributes = {key: array(source, views, value).copy() for key, value in primitive["attributes"].items()}
                points = attributes["POSITION"]
                # These car exports have no image textures. A zero UV stream on
                # their untextured parts permits exact material batching only.
                attributes.setdefault("TEXCOORD_0", np.zeros((len(points), 2), dtype=np.float32))
                attributes["POSITION"] = ((np.column_stack((points, np.ones(len(points)))) @ transform.T)[:, :3]).astype(np.float32)
                normals = attributes["NORMAL"] @ normal_transform.T
                normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-12)
                attributes["NORMAL"] = normals.astype(np.float32)
                material = old_to_new[primitive["material"]]
                group = groups.setdefault(material, {"parts": [], "indices": [], "vertices": 0})
                indices = array(source, views, primitive["indices"]).astype(np.uint32).reshape(-1)
                group["parts"].append(attributes)
                group["indices"].append(indices + group["vertices"])
                group["vertices"] += len(points)
        for child in node.get("children", []):
            visit(child, transform)

    for root in source["scenes"][source.get("scene", 0)]["nodes"]:
        visit(root, np.eye(4))
    output_views = []
    for material, group in sorted(groups.items()):
        attributes = {key: np.concatenate([part[key] for part in group["parts"]]) for key in group["parts"][0]}
        add_mesh(document, output_views, name + " · " + document["materials"][material]["name"],
                 attributes, np.concatenate(group["indices"]), material)
    original_bounds, original_triangles = common.geometry_bounds(source, views)
    bounds, triangles = common.geometry_bounds(document, output_views)
    assert triangles == original_triangles
    assert all(np.allclose(bounds[key], original_bounds[key], atol=0.000002) for key in ("min", "max"))
    return document, output_views


def build_cars():
    entries = []
    for kind, x, expected, surface_limit in (("tiggo", 1.75, 193428, 25), ("volvo", 4.38, 173562, 23)):
        path = ROOT / f"assets/imported/garage/{kind}.glb"
        source, binary = common.read_glb(path)
        views = common.decode_views(source, binary)
        document, output_views = batch_car(source, views, kind)
        info = write_asset(ROOT / f"assets/garage/{kind}.glb", document, output_views)
        assert info["triangles"] == expected and info["surface_count"] == surface_limit
        height = 1.60 if kind == "tiggo" else 1.53
        length = 4.44 if kind == "tiggo" else 4.31
        # The chassis, narrower cabin, wheels and mirrors provide walk collision
        # without sending every tread, grille vane or transparent pane to physics.
        parts = [box([0, .645, 0], [1.80, .79, length]),
                 box([0, (height + 1.04) / 2, -.49], [1.53, height - 1.04, 2.65])]
        wheelbase = 2.63 if kind == "tiggo" else 2.65
        for side in (-1, 1):
            for axle in (-wheelbase / 2, wheelbase / 2):
                parts.append(box([side * .81, .352, axle], [.22, .70, .70]))
            parts.append(box([side * .96, 1.17, .63], [.12, .105, .235]))
        entries.append({"id": "garage-" + kind, "label": "Tiggo 5x" if kind == "tiggo" else "Volvo EX30",
                        "room": "garage", "category": "decor", "position": [x, .055, 17.58],
                        "rotation_degrees": [0, 0, 0], "material_profile": "authored",
                        "collision": True, "collision_parts": parts, "source": provenance(path), **info})
    return entries


def build_garden():
    source, binary = common.read_glb(GARDEN_SOURCE)
    views = common.decode_views(source, binary)
    # Separate wall cladding and tiny gravel so presentation and shadow cost
    # follow their meaning, while every source triangle is retained once.
    roots = source["scenes"][source.get("scene", 0)]["nodes"]
    stone_index = next(i for i in roots if source["nodes"][i].get("name") == "winter-stonework")
    stone = source["nodes"][stone_index]
    wall_nodes = [i for i in stone["children"] if source["nodes"][i]["name"].startswith(("Leito recuado", "Lâminas pétreas"))]
    gravel_nodes = [i for i in stone["children"] if source["nodes"][i].get("extras", {}).get("smallGravel")]
    assert len(wall_nodes) == 2 and len(gravel_nodes) == 1
    stone["children"] = [i for i in stone["children"] if i not in wall_nodes + gravel_nodes]
    for name, children in (("winter-wall", wall_nodes), ("winter-gravel", gravel_nodes)):
        roots.append(len(source["nodes"]))
        source["nodes"].append({"name": name, "children": children, "extras": {"assetKey": name}})
    entries = []
    for name in ("winter-planting", "winter-stonework", "winter-tree", "winter-wall", "winter-gravel"):
        document, output_views, _, _ = common.extract(source, views, name, name)
        info = write_asset(ROOT / f"assets/garden/{name}.glb", document, output_views)
        parts = []
        if name == "winter-stonework":
            parts = [box([8.325, .13, 6.165], [2.85, .18, 3.03])]
            parts += [box([x, .245, 6.165], [.035, .11, 2.975]) for x in (6.91, 9.74)]
            parts += [box([8.325, .245, z], [2.85, .11, .035]) for z in (4.66, 7.67)]
            parts += [box([7.24, .277, z], [.34, .036, .27]) for z in (4.93, 5.50, 6.07, 6.64, 7.21)]
        elif name == "winter-tree":
            parts = [box([8.365, .78, 6.165], [.10, 1.05, .10])]
        elif name == "winter-wall":
            parts = [box([9.735, 1.34, 6.165], [.061, 2.64, 3.08])]
        entries.append({"id": name, "room": "winter", "category": "wall_detail" if name == "winter-wall" else "decor",
                        "position": [0, 0, 0], "rotation_degrees": [0, 0, 0], "material_profile": "authored",
                        "collision": bool(parts), "collision_parts": parts,
                        "cast_shadows": name != "winter-gravel", "source": provenance(GARDEN_SOURCE), **info})
    assert sum(entry["triangles"] for entry in entries) == 377165
    assert sum(entry["surface_count"] for entry in entries) == 38
    return entries


def cube_geometry(center, size):
    points, normals, indices = [], [], []
    for axis in range(3):
        a, b = (axis + 1) % 3, (axis + 2) % 3
        for sign in (-1, 1):
            start = len(points)
            for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                point = list(center)
                point[axis] += sign * size[axis] / 2
                point[a] += u * size[a] / 2
                point[b] += v * size[b] / 2
                normal = [0., 0., 0.]
                normal[axis] = float(sign)
                points.append(point)
                normals.append(normal)
            face = [0, 1, 2, 0, 2, 3] if sign > 0 else [0, 2, 1, 0, 3, 2]
            indices.extend(start + index for index in face)
    return {"POSITION": np.asarray(points, dtype=np.float32), "NORMAL": np.asarray(normals, dtype=np.float32)}, indices


def cylinder_geometry(center, radius, height, segments=32):
    points, normals, indices = [], [], []
    for side in (-1, 1):
        for i in range(segments):
            angle = 2 * math.pi * i / segments
            direction = [math.cos(angle), 0, math.sin(angle)]
            points.append([center[0] + radius * direction[0], center[1] + side * height / 2, center[2] + radius * direction[2]])
            normals.append(direction)
    for i in range(segments):
        n = (i + 1) % segments
        indices.extend([i, i + segments, n, n, i + segments, n + segments])
    for sign in (-1, 1):
        start = len(points)
        points.append([center[0], center[1] + sign * height / 2, center[2]])
        normals.append([0, sign, 0])
        for i in range(segments):
            angle = 2 * math.pi * i / segments
            points.append([center[0] + radius * math.cos(angle), center[1] + sign * height / 2, center[2] + radius * math.sin(angle)])
            normals.append([0, sign, 0])
        for i in range(segments):
            a, b = start + 1 + i, start + 1 + (i + 1) % segments
            indices.extend([start, b, a] if sign > 0 else [start, a, b])
    return {"POSITION": np.asarray(points, dtype=np.float32), "NORMAL": np.asarray(normals, dtype=np.float32)}, indices


def build_garden_context():
    source, binary = common.read_glb(GARDEN_STATIC_SOURCE)
    source_views = common.decode_views(source, binary)
    assert common.geometry_bounds(source, source_views)[1] == 31572
    document, views = empty_document("garden-context"), []
    document["materials"] = copy.deepcopy(source["materials"])
    preserved = 0
    for node in source["nodes"]:
        if "mesh" not in node:
            continue
        primitive, = source["meshes"][node["mesh"]]["primitives"]
        points = array(source, source_views, primitive["attributes"]["POSITION"])
        indices = array(source, source_views, primitive["indices"]).reshape(-1, 3)
        inside = ((points[indices] >= [6.71, .04, 4.54]) & (points[indices] <= [6.87, 2.43, 7.79])).all(axis=2)
        assert not (inside.any(axis=1) & ~inside.all(axis=1)).any(), "The frame selection cannot cut source triangles"
        selected = indices[inside.all(axis=1)]
        if not len(selected):
            continue
        assert node["name"] == "Surface_1" and len(selected) == 300
        used = np.unique(selected)
        remap = np.zeros(len(points), dtype=np.uint32)
        remap[used] = np.arange(len(used), dtype=np.uint32)
        attributes = {key: array(source, source_views, accessor)[used].copy()
                      for key, accessor in primitive["attributes"].items()}
        # Copy every retained position, normal, UV and linear color exactly.
        for key, values in attributes.items():
            assert np.array_equal(values[remap[selected]], array(source, source_views, primitive["attributes"][key])[selected])
        add_mesh(document, views, node["name"], attributes, remap[selected].reshape(-1), primitive["material"])
        preserved += len(selected)
    assert preserved == 300
    black = len(document["materials"])
    document["materials"].append({"name": "garden_fixture_body", "pbrMetallicRoughness": {
        "baseColorFactor": [.01850022, .02415763, .02415763, 1], "metallicFactor": .35, "roughnessFactor": .43}})
    light = len(document["materials"])
    document["materials"].append({"name": "light", "pbrMetallicRoughness": {
        "baseColorFactor": [.78, .74, .65, 1], "metallicFactor": 0, "roughnessFactor": .38},
        "emissiveFactor": [0, 0, 0]})
    # Original source: reference-scenes.ts, winter-floor-spot / winter-wall-spot.
    fixture_geometries = [
        ("winter-floor-spot-body", cylinder_geometry([7.05, .285, 4.75], .053, .045), black),
        ("winter-floor-spot-lens", cylinder_geometry([7.05, .312, 4.75], .038, .015), light),
        ("winter-wall-spot-body", cube_geometry([9.67, 1.8, 6.165], [.065, .10, .115]), black),
        ("winter-wall-spot-lens", cube_geometry([9.634, 1.8, 6.165], [.012, .045, .085]), light),
    ]
    restored = 0
    for name, (attributes, indices), material in fixture_geometries:
        add_mesh(document, views, name, attributes, indices, material)
        restored += len(indices) // 3
    info = write_asset(ROOT / "assets/garden/garden-context.glb", document, views)
    assert info["triangles"] == preserved + restored
    return {"source": "res://assets/legacy/fixed-winter.glb", "replacement": info["asset"],
            "material_profile": "legacy", "collision": False,
            "source_provenance": provenance(GARDEN_STATIC_SOURCE),
            "source_triangles": 31572, "preserved_triangles": preserved,
            "replaced_landscape_triangles": 31272, "restored_fixture_triangles": restored,
            "restored_fixture_ids": ["winter-floor-spot", "winter-wall-spot"], **info}


def main():
    if not GARDEN_STATIC_SOURCE.exists():
        # The first migration retains the untouched original as an authoring
        # input; subsequent generations never read a filtered runtime asset.
        GARDEN_STATIC_SOURCE.write_bytes((ROOT / "assets/legacy/fixed-winter.glb").read_bytes())
    cars = build_cars()
    garden = build_garden()
    context = build_garden_context()
    legacy_garage = ROOT / "assets/legacy/fixed-garage.glb"
    car_source, car_binary = common.read_glb(legacy_garage)
    old_bounds, old_triangles = common.geometry_bounds(car_source, common.decode_views(car_source, car_binary))
    assert old_triangles == 113212
    # All old garage vertices are in the two existing car envelopes. There are
    # no light fixtures, garage floor or roof pieces in this batch to discard.
    assert 0.72 < old_bounds["min"][0] and old_bounds["max"][0] < 5.41
    assert 15.36 < old_bounds["min"][2] and old_bounds["max"][2] < 19.86
    manifest = {"schema_version": 1, "objects": {}, "assets": garden + cars,
                "replaced_architecture": [], "replaced_static": [context, {
                    "source": "res://assets/legacy/fixed-garage.glb", "replacement": "",
                    "source_provenance": provenance(legacy_garage), "source_triangles": old_triangles,
                    "replacement_ids": [entry["id"] for entry in cars]}],
                "budgets": {
                    "winter": {"triangles": sum(e["triangles"] for e in garden), "max_triangles": 380000,
                               "surfaces": sum(e["surface_count"] for e in garden), "max_surfaces": 38,
                               "box_colliders": sum(len(e["collision_parts"]) for e in garden)},
                    "garage": {"triangles": sum(e["triangles"] for e in cars), "max_triangles": 370000,
                               "surfaces": sum(e["surface_count"] for e in cars), "max_surfaces": 48,
                               "box_colliders": sum(len(e["collision_parts"]) for e in cars)}},
                "notes": [
                    "Original garden layout, all reviewed source triangles and two car poses are preserved.",
                    "Old winter landscaping and both old cars are fully replaced, not overlaid.",
                    "The 300 original sliding-frame/handle triangles retain exact position, normal, UV and color attributes.",
                    "Two original garden fixtures absent from the migration batch are restored from source dimensions; canonical light material starts off.",
                    "Five garden assets separate stone wall visibility and tiny-gravel shadows without duplicating geometry.",
                    "No leaf or pebble colliders; rigid bases, trunk and cars use authored box collision.",
                    "Identical rigid car materials are batched: 32 to 25 Tiggo surfaces, 28 to 23 Volvo surfaces. No geometry decimation.",
                    "Godot generates distance LODs and embedded texture mipmaps during import. Native Mac performance remains unmeasured."]}
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps({"assets": len(manifest["assets"]), "budgets": manifest["budgets"],
                      "garden_context": {k: context[k] for k in ("preserved_triangles", "restored_fixture_triangles", "triangles")}}, indent=2))


if __name__ == "__main__":
    main()
