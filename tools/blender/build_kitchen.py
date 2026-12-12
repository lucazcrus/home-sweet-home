#!/usr/bin/env python3
"""Prepare the existing reviewed kitchen as one Godot assembly.

The kitchen review includes its cabinetry, appliances, sink and three shared
stools. It replaces the complete legacy kitchen detail batch and the fifteen
exact built-in boxes recorded in its authoring layout key. Nothing is overlaid
on old fittings; architecture, ceilings and room coordinates remain unchanged.

Development dependencies: numpy, Pillow, meshoptimizer==0.2.30a0.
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
SOURCE = ROOT / "assets/imported/kitchen/fittings.glb"
DESTINATION = ROOT / "assets/kitchen/kitchen-fittings.glb"
MANIFEST = ROOT / "data/kitchen_assets.json"
OLD_STATIC = ROOT / "assets/legacy/fixed-kitchen.glb"
DIFFUSERS = {"Difusor da coifa · opalino", "Difusor do perfil · acrílico âmbar"}


def box(center, size, rotation=(0, 0, 0, 1)):
    return common.collision_box(center, size, rotation)


def architecture_key(item):
    return [item["name"], item["x"], item["y"], item["z"],
            item["sx"], item["sy"], item["sz"], item.get("rotation", 0), item["material"]]


def collision_parts(builtins):
    # Retain the real sink cutout: its countertop was authored as four strips.
    # The shallow island body stops at x=4.59, leaving the seated knee recess.
    parts = [box([entry["x"], entry["z"], entry["y"]],
                 [entry["sx"], entry["sz"], entry["sy"]]) for entry in builtins]
    for depth in [10.63, 13.07]:
        parts.append(box([4.45, .50, depth], [1.40, .88, .06]))
    parts.append(box([4.602, .49, 11.85], [.022, .78, 2.30]))
    for depth, width in [(10.49, .79), (11.28, .76), (11.99, .64),
                         (12.65, .64), (13.32, .66)]:
        parts.append(box([2.555, .54, depth], [.026, .70, width - .018]))
    # Closed appliances and upper return storage remain solid; their handles
    # need no expensive triangle soup or invisible room-sized collision box.
    parts += [box([3.90, 1.30, 14.46], [1.10, 2.46, .70]),
              box([5.32, 2.34, 14.43], [1.62, .72, .30]),
              box([5.32, 1.625, 14.37], [1.62, .03, .36]),
              box([5.32, 1.915, 14.37], [1.62, .03, .36]),
              box([4.45, 2.13, 11.85], [.98, .065, .72]),
              box([4.45, 2.49, 11.85], [.28, .65, .29]),
              box([2.26, 1.16, 10.49], [.56, .40, .66])]
    # Basin floor and four thin sides leave the opening empty above the bowl.
    parts.append(box([2.25, .792, 12.29], [.365, .006, .69]))
    for side in (-1, 1):
        parts.append(box([2.25 + side * .206, .888, 12.29], [.012, .184, .764]))
        parts.append(box([2.25, .888, 12.29 + side * .378], [.414, .184, .012]))

    # Each reviewed stool uses a few solid parts. Gaps between its splayed
    # legs and between the three stools remain traversable by physics rays.
    stool = [box([0, .655, -.006], [.424, .110, .422]),
             box([0, .963, .208], [.438, .124, .080]),
             box([0, .244, -.180], [.382, .038, .038]),
             box([0, .241, .196], [.388, .028, .028])]
    for side in (-1, 1):
        for start, end, width in [
            ([side * .199, .006, -.198], [side * .169, .619, -.153], .036),
            ([side * .199, .006, .184], [side * .177, .976, .224], .032),
        ]:
            lower, upper = np.array(start), np.array(end)
            direction = upper - lower
            length = float(np.linalg.norm(direction))
            axis = np.cross([0, 1, 0], direction / length)
            angle = math.acos(float(direction[1] / length))
            axis /= np.linalg.norm(axis)
            q = [*(axis * math.sin(angle / 2)), math.cos(angle / 2)]
            stool.append(box(((lower + upper) / 2).tolist(), [width, length, width], q))
        stool.append(box([side * .19, .241, .008], [.028, .028, .40]))
    rotation = np.array([[0, 0, 1], [0, 1, 0], [-1, 0, 0]])
    half = math.sqrt(.5)
    for depth in [11.04, 11.85, 12.66]:
        for part in stool:
            center = rotation @ np.array(part["center"]) + [5.19, .055, depth]
            x, y, z, w = part["rotation"]
            # Quaternion product: the authored +90-degree Y placement then leg.
            q = [half * (x + z), half * (y + w), half * (z - x), half * (w - y)]
            parts.append(box(center.round(9).tolist(), part["size"], q))
    return parts


def light_fixtures(source, views):
    fixtures = {entry["id"]: copy.deepcopy(entry) for entry in
                json.loads((ROOT / "data/light_fixtures.json").read_text())["fixtures"]}
    patches = []
    for node in source["nodes"]:
        if "mesh" not in node:
            continue
        primitive, = source["meshes"][node["mesh"]]["primitives"]
        material = source["materials"][primitive["material"]]
        if material["name"] not in DIFFUSERS:
            continue
        vertices = array(source, views, primitive["attributes"]["POSITION"])
        vertices = (np.column_stack((vertices, np.ones(len(vertices)))) @ common.node_matrix(node).T)[:, :3]
        if "coifa" in material["name"]:
            groups = [("kitchen-hood-1", vertices[:, 2] < 11.85),
                      ("kitchen-hood-2", vertices[:, 2] > 11.85)]
        else:
            groups = [("kitchen-niche", vertices[:, 0] < 3.5),
                      ("kitchen-return", vertices[:, 0] > 3.5)]
        for identifier, mask in groups:
            points = vertices[mask]
            assert len(points) >= 3
            minimum, maximum = points.min(axis=0), points.max(axis=0)
            size, center = maximum - minimum, (minimum + maximum) / 2
            patch = fixtures[identifier]
            patch.update({"asset": "res://assets/kitchen/kitchen-fittings.glb",
                          "center": center.round(8).tolist(), "size": size.round(8).tolist()})
            emitter = center.copy()
            if identifier == "kitchen-niche":
                emitter[0] = maximum[0] + .0015
                emitter_size = [.002, .007, float(size[2])]
                patch["light_position"] = [2.32, 1.59, 12.42]
            elif identifier == "kitchen-return":
                emitter[1] = minimum[1] - .0015
                emitter_size = [float(size[0]), .002, .012]
            else:
                emitter[1] = minimum[1] - .0015
                emitter_size = [.034, .002, .034]
                patch["light_position"] = [float(center[0]), 2.03, float(center[2])]
            patch["emitter_center"] = emitter.round(8).tolist()
            patch["emitter_size"] = emitter_size
            patches.append(patch)
    assert len(patches) == 4
    return sorted(patches, key=lambda entry: entry["id"])


def main():
    source, binary = common.read_glb(SOURCE)
    decoded = common.decode_views(source, binary)
    assembly, = [node for node in source["nodes"] if node.get("name") == "Kitchen assembly"]
    assert assembly["extras"]["includesStools"] is True
    recorded_layout = json.loads(assembly["extras"]["layoutKey"])
    home = json.loads((ROOT / "data/home_source.json").read_text())
    builtins = [copy.deepcopy(entry) for entry in home["model"]["objects"]
                if entry.get("group") == "Cozinha planejada"]
    assert len(recorded_layout) == len(builtins) == 15
    for item in builtins:
        assert architecture_key(item) in recorded_layout, item["name"]
    patches = light_fixtures(source, decoded)
    document, views, bounds, triangles = common.extract(source, decoded, "kitchen-fittings", "Kitchen assembly")
    for material in document["materials"]:
        if material["name"] in DIFFUSERS:
            # Match the existing independent-lens controller, preserving the
            # original material name in extras and all its color/PBR fields.
            material["name"] = "light"
    DESTINATION.parent.mkdir(parents=True, exist_ok=True)
    common.write_glb(DESTINATION, document, views)
    write_import(DESTINATION)
    surfaces = sum(len(document["meshes"][node["mesh"]]["primitives"])
                   for node in document["nodes"] if "mesh" in node)
    unique_triangles = sum(document["accessors"][part["indices"]]["count"] // 3
                           for mesh in document["meshes"] for part in mesh["primitives"])
    assert triangles == 113116 and unique_triangles == 88244 and surfaces == 42
    assert len(document["images"]) == 19
    collision = collision_parts(builtins)
    old, old_binary = common.read_glb(OLD_STATIC)
    _, old_triangles = common.geometry_bounds(old, common.decode_views(old, old_binary))
    assert old_triangles == 65912
    manifest = {
        "schema_version": 1,
        "generator": "tools/blender/build_kitchen.py",
        "source": {"asset": str(SOURCE.relative_to(ROOT)), "sha256": hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
                   "original_static_asset": str(OLD_STATIC.relative_to(ROOT)),
                   "original_static_sha256": hashlib.sha256(OLD_STATIC.read_bytes()).hexdigest()},
        "objects": {},
        "assets": [{"id": "kitchen-fittings", "label": "Reviewed kitchen cabinetry, appliances and stools",
                    "asset": "res://assets/kitchen/kitchen-fittings.glb", "room": "kitchen", "category": "fixed",
                    "position": [0, 0, 0], "rotation_degrees": [0, 0, 0],
                    "material_profile": "authored", "collision": True, "collision_parts": collision,
                    "local_bounds": bounds, "triangles": triangles, "unique_triangles": unique_triangles,
                    "surface_count": surfaces, "unique_surfaces": len(document["meshes"]),
                    "texture_count": len(document["images"]), "bytes": DESTINATION.stat().st_size,
                    "sha256": hashlib.sha256(DESTINATION.read_bytes()).hexdigest(),
                    "materials": [material["name"] for material in document["materials"]]}],
        "replaced_architecture": builtins,
        "replaced_static": [{"source": "res://assets/legacy/fixed-kitchen.glb", "replacement": "",
                             "triangles": old_triangles, "reason": "The reviewed assembly replaces all old kitchen fittings and stools."}],
        "light_fixtures": patches,
        "budget": {"max_triangles": 115000, "max_surfaces": 42, "triangles": triangles,
                   "unique_triangles": unique_triangles, "surfaces": surfaces, "box_colliders": len(collision),
                   "removed_static_triangles": old_triangles, "removed_architecture_triangles": len(builtins) * 12},
        "notes": [
            "One reviewed kitchen assembly replaces the complete old fitting batch and fifteen exact architecture boxes.",
            "Three stools retain their shared meshes and authored placements; no new editable furniture IDs are introduced.",
            "Source geometry, UVs, normals, nineteen embedded texture maps and material colors are preserved.",
            "Required meshopt transport compression is decoded offline; the app loads ordinary glTF 2.0.",
            "Compound collision preserves the real sink opening, island knee recess and gaps between stool legs.",
            "Four existing light identities bind to their reviewed diffuser locations; the return-strip source is now present.",
        ],
    }
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps({"asset": str(DESTINATION.relative_to(ROOT)), "triangles": triangles,
                      "surfaces": surfaces, "box_colliders": len(collision), "bytes": DESTINATION.stat().st_size}))


if __name__ == "__main__":
    main()
