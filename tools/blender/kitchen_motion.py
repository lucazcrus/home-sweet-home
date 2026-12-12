"""Partition existing island fronts and author their bounded, hollow interiors.

Input is the decoded, reviewed kitchen. The three central drawer fronts keep
every source triangle and vertex attribute. Only the old twelve-triangle solid
island block is retired; a panel carcass replaces it at the same outer bounds.
"""
from __future__ import annotations

import copy
import hashlib
from pathlib import Path

import numpy as np

import build_living_room as common
from build_living_fixed import array, replace_accessor, write_import
from bath_geometry import Scene, collision_box


ROOT = Path(__file__).resolve().parents[2]
DESTINATION = ROOT / "assets/kitchen"
OAK = "Quarter-sawn kitchen oak"
BRONZE = "Cavas · perfil em bronze acetinado"
SHADOW = "Cavas · sombra marrom profunda"
DRAWERS = (
    ("lower", .2154, .4238),
    ("middle", .4458, .6542),
    ("upper", .6763, .8837),
)
BODY = {"min": [3.8090, .0396, 10.6698], "max": [4.5907, .9208, 13.0306]}


def _select(document, views):
    selections = {"fixed": {}, "retired": {}, **{name: {} for name, _, _ in DRAWERS}}
    counts = {name: 0 for name in selections}
    for node in document["nodes"]:
        if "mesh" not in node:
            continue
        index = node["mesh"]
        if index in selections["fixed"]:  # Stools deliberately share meshes.
            continue
        primitive, = document["meshes"][index]["primitives"]
        vertices = array(document, views, primitive["attributes"]["POSITION"])
        vertices = (np.column_stack((vertices, np.ones(len(vertices)))) @ common.node_matrix(node).T)[:, :3]
        indices = array(document, views, primitive["indices"]).reshape(-1, 3)
        triangles = vertices[indices]
        unused = np.ones(len(indices), dtype=bool)
        material = document["materials"][primitive["material"]]["name"]
        for name, low, high in DRAWERS:
            selection = np.zeros(len(indices), dtype=bool)
            if node["name"].startswith("Cozinha") and material in (OAK, BRONZE, SHADOW):
                minimum, maximum = [3.765, low, 11.370], [3.809, high, 12.150]
                inside = ((triangles >= minimum) & (triangles <= maximum)).all(axis=2)
                selection = inside.all(axis=1)
                assert not (inside.any(axis=1) & ~selection).any(), (name, material, "cut triangle")
                assert int(selection.sum()) == (300 if material == OAK else 12), (name, material, selection.sum())
            selections[name][index] = selection
            unused &= ~selection
            counts[name] += int(selection.sum())
        retired = np.zeros(len(indices), dtype=bool)
        if node["name"].startswith("Cozinha") and material == OAK:
            inside = ((triangles >= BODY["min"]) & (triangles <= BODY["max"])).all(axis=2)
            # Other source island panels are beyond this very tight box. The
            # retired solid consists of its twelve complete outward triangles.
            # The separate existing rear finish touches the same X plane,
            # but does not reach either Y edge of the original solid block.
            touches_y_edge = ((np.abs(triangles[:, :, 1] - .0398) < .0002)
                              | (np.abs(triangles[:, :, 1] - .9206) < .0002)).any(axis=1)
            retired = inside.all(axis=1) & touches_y_edge
            assert int(retired.sum()) == 12, int(retired.sum())
        selections["retired"][index] = retired
        unused &= ~retired
        selections["fixed"][index] = unused
        counts["retired"] += int(retired.sum())
    assert counts == {"fixed": 0, "retired": 12, "lower": 324, "middle": 324, "upper": 324}
    return selections


def _partition(source, source_views, selections):
    document, views = copy.deepcopy(source), list(source_views)
    attributes_checked = set()
    for index, selection in selections.items():
        primitive, = document["meshes"][index]["primitives"]
        if not selection.any():
            for node in document["nodes"]:
                if node.get("mesh") == index:
                    del node["mesh"]
            continue
        if selection.all():
            continue
        original_primitive = source["meshes"][index]["primitives"][0]
        indices = array(source, source_views, original_primitive["indices"]).reshape(-1, 3)
        selected_indices = indices[selection]
        kept_vertices = np.unique(selected_indices)
        mapping = np.zeros(int(indices.max()) + 1, dtype=indices.dtype)
        mapping[kept_vertices] = np.arange(len(kept_vertices), dtype=indices.dtype)
        for name, accessor in primitive["attributes"].items():
            original = array(source, source_views, accessor)
            retained = original[kept_vertices].copy()
            replace_accessor(document, views, accessor, retained)
            assert np.array_equal(retained[mapping[selected_indices]], original[selected_indices]), name
            attributes_checked.add(name)
        replace_accessor(document, views, primitive["indices"], mapping[selected_indices].reshape(-1, 1))

    def keep(index):
        node = document["nodes"][index]
        if "children" in node:
            node["children"] = [i for i in node["children"] if keep(i)]
        return "mesh" in node or bool(node.get("children"))

    assert keep(0)
    assert {"POSITION", "NORMAL", "TEXCOORD_0"} <= attributes_checked
    return document, views


def _scene(name):
    scene = Scene(name)
    # Reuse the kitchen's original PBR material slots and embedded maps when
    # appending geometry. No additional material/texture copies are introduced.
    for name in (OAK, BRONZE, SHADOW):
        scene.material(name)
    return scene


def _append_scene(document, views, scene):
    for material, parts in scene.parts.items():
        material_name = scene.materials[material]["name"]
        node, = [n for n in document["nodes"] if "mesh" in n and n["name"].startswith("Cozinha")
                  and document["materials"][document["meshes"][n["mesh"]]["primitives"][0]["material"]]["name"] == material_name]
        transform = common.node_matrix(node)
        assert np.array_equal(transform[:3, :3], np.eye(3)), "Source cabinetry transforms changed"
        primitive, = document["meshes"][node["mesh"]]["primitives"]
        assert set(primitive["attributes"]) == {"POSITION", "NORMAL", "TEXCOORD_0"}
        original = {name: array(document, views, accessor).copy() for name, accessor in primitive["attributes"].items()}
        source_indices = array(document, views, primitive["indices"]).copy()
        indices = [source_indices]
        offset = len(original["POSITION"])
        additions = {name: [values] for name, values in original.items()}
        for part in parts:
            additions["POSITION"].append((part["positions"] - transform[:3, 3]).astype("<f4"))
            additions["NORMAL"].append(part["normals"])
            additions["TEXCOORD_0"].append(part["uvs"])
            indices.append((part["triangles"] + offset).astype(source_indices.dtype).reshape(-1, 1))
            offset += len(part["positions"])
        assert offset < np.iinfo(source_indices.dtype).max
        for name, values in additions.items():
            replace_accessor(document, views, primitive["attributes"][name], np.concatenate(values))
        replace_accessor(document, views, primitive["indices"], np.concatenate(indices))
        document["meshes"][node["mesh"]].setdefault("extras", {})["added_interior_components"] = [p["name"] for p in parts]


def _solid(scene, parts, name, center, size, material=0, bevel=.001):
    scene.box(name, center, size, material, bevel, segments=1, uv_scale=1.0)
    parts.append(collision_box(center, size))


def _carcass():
    scene, parts = _scene("Hollow island carcass"), []
    x0, x1, z0, z1 = 3.8092, 4.5905, 10.6700, 13.0304
    _solid(scene, parts, "Retained island footprint, solid recessed plinth", [(x0+x1)/2, .1154, (z0+z1)/2], [x1-x0, .1512, z1-z0])
    _solid(scene, parts, "Island top panel below stone", [(x0+x1)/2, .9096, (z0+z1)/2], [x1-x0, .022, z1-z0])
    _solid(scene, parts, "Island inner back", [x1-.011, .545, (z0+z1)/2], [.022, .708, z1-z0])
    for name, z in (("near side", z0+.011), ("far side", z1-.011), ("central bay left", 11.360), ("central bay right", 12.160)):
        _solid(scene, parts, "Island " + name, [(x0+x1-.022)/2, .545, z], [x1-x0-.022, .708, .022])
    for _, low, _ in DRAWERS:
        for side, z in (("left", 11.390), ("right", 12.130)):
            scene.box("Fixed recessed drawer runner " + side, [4.115, low+.075, z], [.590, .022, .010], 1, .001, 1)
    # The unopened side bays retain simple solid physics. Only the new middle
    # bay is a real empty cavity, bounded by its panel carcass and drawers.
    parts.extend([collision_box([4.2, .545, (z0+11.349)/2], [.78, .708, 11.349-z0]),
                  collision_box([4.2, .545, (12.171+z1)/2], [.78, .708, z1-12.171])])
    return scene, parts


def _drawer(name, low, high):
    scene, parts = _scene("Hollow island drawer " + name), []
    floor = low + .030
    top = high - .028
    # Bottom, two side walls and back form an open box; the original wooden
    # front supplies the fifth side. The interior is not a solid dark block.
    _solid(scene, parts, name + " drawer bottom", [4.115, floor, 11.760], [.620, .012, .714])
    for side, z in (("left", 11.410), ("right", 12.110)):
        _solid(scene, parts, name + " drawer " + side, [4.115, (floor+.006+top)/2, z], [.620, top-floor-.006, .014])
        scene.box(name + " sliding runner " + side, [4.095, floor+.044, z + (-.010 if side == "left" else .010)], [.560, .019, .006], 1, .001, 1)
    _solid(scene, parts, name + " drawer back", [4.432, (floor+.006+top)/2, 11.760], [.014, top-floor-.006, .714])
    # The meshopt-quantized front and its shallow metal pull are represented by
    # separate tight solids; they travel with the hollow drawer in physics.
    parts.insert(0, collision_box([3.7945, (low+high)/2, 11.760], [.0257, high-low, .776]))
    parts.insert(1, collision_box([3.779, high-.018, 11.760], [.020, .032, .624]))
    return scene, parts


def _save(document, views, identifier, parts):
    _append_root = document["nodes"][0]["name"]
    document, views, bounds, triangles = common.extract(document, views, identifier, _append_root)
    path = DESTINATION / (identifier + ".glb")
    common.write_glb(path, document, views)
    write_import(path)
    surfaces = sum(len(document["meshes"][node["mesh"]]["primitives"])
                   for node in document["nodes"] if "mesh" in node)
    unique_triangles = sum(document["accessors"][primitive["indices"]]["count"] // 3
                           for mesh in document["meshes"] for primitive in mesh["primitives"])
    return {"id": identifier, "label": "Reviewed kitchen" if identifier == "kitchen-fittings" else identifier.replace("-", " ").capitalize(),
            "asset": "res://" + str(path.relative_to(ROOT)), "room": "kitchen", "category": "fixed",
            "position": [0, 0, 0], "rotation_degrees": [0, 0, 0], "material_profile": "authored",
            "collision": True, "collision_parts": parts, "local_bounds": bounds,
            "triangles": triangles, "unique_triangles": unique_triangles, "surface_count": surfaces,
            "unique_surfaces": len(document["meshes"]), "texture_count": len(document["images"]),
            "bytes": path.stat().st_size, "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
            "materials": [m["name"] for m in document["materials"]]}


def build_island_motion(document, views, collision):
    selections = _select(document, views)
    fixed, fixed_views = _partition(document, views, selections["fixed"])
    interior, shell_parts = _carcass()
    _append_scene(fixed, fixed_views, interior)
    previous = [part for part in collision if np.allclose(part["center"], [4.2, .48, 11.85])
                and np.allclose(part["size"], [.78, .88, 2.36])]
    assert len(previous) == 1, "The former solid island collision is no longer identifiable"
    collision = [part for part in collision if part is not previous[0]] + shell_parts
    entries = [_save(fixed, fixed_views, "kitchen-fittings", collision)]
    fixtures = []
    for name, low, high in DRAWERS:
        identifier = "kitchen-island-drawer-" + name
        moving, moving_views = _partition(document, views, selections[name])
        interior, drawer_parts = _drawer(name, low, high)
        _append_scene(moving, moving_views, interior)
        entries.append(_save(moving, moving_views, identifier, drawer_parts))
        fixtures.append({"id": identifier, "asset_id": identifier, "label": "Island " + name + " drawer",
                         "type": "slide", "default_active": False, "offset": [-.34, 0, 0],
                         "duration": .62, "room": "kitchen",
                         "interaction_bounds": {"min": [3.760, low-.003, 11.369], "max": [3.815, high+.003, 12.151]}})
    triangles = sum(e["triangles"] for e in entries)
    surfaces = sum(e["surface_count"] for e in entries)
    assert triangles < 117000 and surfaces == 51
    proof = {"source_triangles": 113116, "retired_solid_triangles": 12, "moved_front_triangles": 972,
             "retained_source_triangles": 112132, "added_interior_triangles": triangles - 113104,
             "source_attributes_retained_exactly": True, "attribute_verification": ["POSITION", "NORMAL", "TEXCOORD_0"],
             "retired_solid_bounds": BODY,
             "reason": "Only the hidden solid island carcass is replaced by panel construction; three central fronts, pulls and recesses are partitioned verbatim."}
    return entries, fixtures, proof
