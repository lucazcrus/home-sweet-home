"""Build the living-room furniture used by Home.

Run: blender --background --factory-startup --python tools/blender/build_living_room.py

The authored dimensions and IDs come from data/home_source.json. Shapes are
authored in Godot coordinates (X across, Y up, -Z forward), converted to Blender
only at mesh creation, and exported back to glTF Y-up. No downloaded models,
textures, add-ons, or .blend file are needed. Material UV coordinates are meters.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT
OUTPUT = PROJECT / "assets/living"
MANIFEST = PROJECT / "data/living_assets.json"
SOURCE = json.loads((PROJECT / "data/home_source.json").read_text())
ENTRIES = {o["id"]: o for o in SOURCE["model"]["objects"] if o.get("id", "").startswith("living-")}
MATERIALS: dict[str, bpy.types.Material] = {}
PARTS: list[dict] = []


def xyz(p):
    """Godot local coordinates to Blender local coordinates."""
    return (p[0], -p[2], p[1])


def srgb(value):
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def material(name, color=None, roughness=0.75, metallic=0.0, emission=0.0):
    if name in MATERIALS:
        return MATERIALS[name]
    color = color or SOURCE["colors"].get(name, "#ded7c6")
    rgb = tuple(srgb(int(color[i:i + 2], 16) / 255.0) for i in (1, 3, 5))
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    result.diffuse_color = (*rgb, 1.0)
    result.use_backface_culling = True
    surface = result.node_tree.nodes.get("Principled BSDF")
    surface.inputs["Base Color"].default_value = (*rgb, 1.0)
    surface.inputs["Roughness"].default_value = roughness
    surface.inputs["Metallic"].default_value = metallic
    if emission:
        surface.inputs["Emission Color"].default_value = (*rgb, 1.0)
        surface.inputs["Emission Strength"].default_value = emission
    MATERIALS[name] = result
    return result


def collision(center, size, rotation=(0, 0, 0, 1)):
    PARTS.append({"center": list(center), "size": list(size), "rotation": list(rotation)})


def use_material(obj, name):
    obj.data.materials.append(MATERIALS.get(name) or material(name))
    return obj


def mesh(name, vertices, faces, mat, smooth=True):
    data = bpy.data.meshes.new(name + "Mesh")
    # The parametric rings advance clockwise when viewed from outside in the
    # chosen Godot X/Z basis. Blender/glTF front faces require the reverse order.
    data.from_pydata([xyz(p) for p in vertices], [], [tuple(reversed(face)) for face in faces])
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    use_material(obj, mat)
    for face in data.polygons:
        face.use_smooth = smooth
    return obj


def apply_modifier(obj, modifier):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    obj.select_set(False)


def box(name, center, size, mat, bevel=0.012, segments=4, physical=False):
    bpy.ops.mesh.primitive_cube_add(size=1, location=xyz(center))
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = (size[0], size[2], size[1])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    use_material(obj, mat)
    if bevel:
        mod = obj.modifiers.new("Soft edges", "BEVEL")
        mod.width = min(bevel, min(size) * 0.49)
        mod.segments = segments
        mod.harden_normals = True
        apply_modifier(obj, mod)
    for face in obj.data.polygons:
        face.use_smooth = True
    mod = obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
    mod.keep_sharp = True
    apply_modifier(obj, mod)
    if physical:
        collision(center, size)
    return obj


def signed_power(value, exponent):
    return math.copysign(abs(value) ** exponent, value)


def cushion(name, center, size, mat, tilt=0.0, fullness=0.3, sides=48, rings=20):
    """Rounded padded volume: a superellipsoid, with no sphere-like hard lump."""
    vertices = []
    faces = []
    for j in range(rings + 1):
        lat = -math.pi / 2 + math.pi * j / rings
        flat = signed_power(math.cos(lat), fullness)
        height = signed_power(math.sin(lat), fullness)
        for i in range(sides):
            lon = math.tau * i / sides
            px = size[0] * 0.5 * flat * signed_power(math.cos(lon), fullness)
            pz = size[2] * 0.5 * flat * signed_power(math.sin(lon), fullness)
            py = size[1] * 0.5 * height
            py, pz = py * math.cos(tilt) - pz * math.sin(tilt), py * math.sin(tilt) + pz * math.cos(tilt)
            vertices.append((center[0] + px, center[1] + py, center[2] + pz))
    for j in range(rings):
        for i in range(sides):
            a = j * sides + i
            b = j * sides + (i + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    obj = mesh(name, vertices, faces, mat)
    return obj


def line(name, points, mat, radius=0.002, cyclic=False, resolution=2):
    data = bpy.data.curves.new(name, "CURVE")
    data.dimensions = "3D"
    data.resolution_u = 1
    data.bevel_depth = radius
    data.bevel_resolution = resolution
    data.resolution_u = 1
    spline = data.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for item, point in zip(spline.points, points):
        item.co = (*xyz(point), 1.0)
    spline.use_cyclic_u = cyclic
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    use_material(obj, mat)
    return obj


def rounded_outline(width, depth, radius, steps=8):
    points = []
    radius = min(radius, width / 2, depth / 2)
    for cx, cz, start in (
        (width / 2 - radius, depth / 2 - radius, 0),
        (-width / 2 + radius, depth / 2 - radius, math.pi / 2),
        (-width / 2 + radius, -depth / 2 + radius, math.pi),
        (width / 2 - radius, -depth / 2 + radius, math.pi * 1.5),
    ):
        for i in range(steps):
            angle = start + math.pi * 0.5 * i / steps
            points.append((cx + radius * math.cos(angle), cz + radius * math.sin(angle)))
    return points


def piping(name, center, width, depth, mat, radius=0.05, tube=0.0022):
    points = [(center[0] + x, center[1], center[2] + z) for x, z in rounded_outline(width, depth, radius)]
    return line(name, points, mat, tube, cyclic=True)


def rounded_top(name, width, depth, bottom, height, radius, mat):
    inset = min(0.008, height / 4)
    levels = [(bottom, inset), (bottom + inset, 0), (bottom + height - inset, 0), (bottom + height, inset)]
    vertices = []
    faces = []
    for y, margin in levels:
        vertices += [(x, y, z) for x, z in rounded_outline(width - margin * 2, depth - margin * 2, radius - margin, 12)]
    count = len(vertices) // len(levels)
    faces.append(tuple(reversed(range(count))))
    for ring in range(len(levels) - 1):
        for i in range(count):
            a = ring * count + i
            b = ring * count + (i + 1) % count
            faces.append((a, b, b + count, a + count))
    faces.append(tuple(range((len(levels) - 1) * count, len(levels) * count)))
    obj = mesh(name, vertices, faces, mat)
    obj.data.polygons[0].use_smooth = False
    obj.data.polygons[-1].use_smooth = False
    return obj


def lathe(name, profile, mat, center=(0, 0, 0), sides=64, flutes=0, amplitude=0):
    vertices = []
    faces = []
    for height, radius in profile:
        for i in range(sides):
            theta = math.tau * i / sides
            r = radius + amplitude * math.cos(theta * flutes) if radius > 0.005 else radius
            vertices.append((center[0] + r * math.cos(theta), center[1] + height, center[2] + r * math.sin(theta)))
    for j in range(len(profile) - 1):
        for i in range(sides):
            a = j * sides + i
            b = j * sides + (i + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    return mesh(name, vertices, faces, mat)


def sofa():
    material("upholstery", roughness=0.88)
    material("wood", roughness=0.48)
    material("sage", roughness=0.9)
    material("fabric", roughness=0.9)
    for x, z in [(-1.10, -0.36), (1.10, -0.36), (-1.10, 0.38), (1.10, 0.38), (-0.72, -0.49)]:
        box("Oak foot", (x, 0.055, z), (0.075, 0.11, 0.075), "wood", 0.008, physical=True)
    box("Oak seat frame", (0, 0.15, 0.08), (2.56, 0.15, 0.90), "wood", 0.035, physical=True)
    box("Chaise frame", (-0.76, 0.15, -0.13), (0.86, 0.15, 0.90), "wood", 0.04, physical=True)
    box("Upholstered deck", (0, 0.265, 0.07), (2.52, 0.16, 0.91), "upholstery", 0.048, 6, True)
    # The console behind the existing sofa begins at world X=9.48. Keep the
    # back inside its original local +Z envelope so the saved layout remains free.
    box("Low back", (0, 0.55, 0.450), (2.48, 0.64, 0.17), "upholstery", 0.055, 6, True)
    for x in (-1.18, 1.18):
        box("Rounded upholstered arm", (x, 0.435, -0.005), (0.24, 0.47, 1.06), "upholstery", 0.085, 8, True)
        piping("Arm seam", (x, 0.64, -0.005), 0.195, 1.00, "upholstery", 0.07, 0.002)
    for i, x in enumerate((-0.765, 0, 0.765)):
        depth = 1.00 if i == 0 else 0.76
        z = -0.07 if i == 0 else 0.05
        cushion("Chaise cushion" if i == 0 else "Seat cushion", (x, 0.405, z), (0.72, 0.205, depth), "upholstery", fullness=0.26)
        collision((x, 0.405, z), (0.72, 0.205, depth))
        piping("Seat piping", (x, 0.442, z), 0.696, depth - 0.025, "upholstery", 0.065)
        cushion("Back cushion", (x, 0.67, 0.345), (0.72, 0.365, 0.175), "upholstery", tilt=-0.09, fullness=0.33, rings=16)
    cushion("Linen scatter cushion", (-0.68, 0.63, 0.17), (0.32, 0.32, 0.14), "fabric", tilt=0.13, fullness=0.45, sides=36, rings=16)
    cushion("Sage scatter cushion", (0.70, 0.63, 0.18), (0.31, 0.31, 0.14), "sage", tilt=-0.12, fullness=0.45, sides=36, rings=16)
    # A shallow drape preserves the existing throw without a costly cloth solver.
    verts, faces = [], []
    nx, nz = 16, 24
    for j in range(nz + 1):
        z = -0.39 + 0.67 * j / nz
        for i in range(nx + 1):
            x = 0.53 + 0.39 * i / nx
            y = 0.518 + 0.007 * math.sin(i * 0.85 + j * 0.15) + 0.005 * math.sin(j * 0.8)
            if z < -0.29:
                y -= 0.07 * ((-0.29 - z) / 0.10) ** 1.2
            verts.append((x, y, z))
    for j in range(nz):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    drape = mesh("Folded textured throw", verts, faces, "fabric")
    modifier = drape.modifiers.new("Woven thickness", "SOLIDIFY")
    modifier.thickness = 0.002
    apply_modifier(drape, modifier)


def chair():
    material("terracotta", roughness=0.9)
    material("wood", roughness=0.47)
    lathe("Recessed oak plinth", [(0, 0), (0, 0.20), (0.015, 0.223), (0.140, 0.223), (0.165, 0.20), (0.165, 0)], "wood", sides=48)
    collision((0, 0.0825, 0), (0.446, 0.165, 0.446))
    box("Upholstered seat deck", (0, 0.225, -0.03), (0.56, 0.15, 0.58), "terracotta", 0.052, 6, True)
    # Continuous padded barrel shell, with an open front and a rounded top edge.
    vertices, faces = [], []
    segments = 64
    profile = [(0.0, 0.018), (0.012, 0.003), (0.075, 0), (0.10, 0.018),
               (0.10, 0.982), (0.08, 1.0), (0.025, 1.0), (0.0, 0.982)]
    for i in range(segments + 1):
        angle = -0.50 + (math.pi + 1.0) * i / segments
        top = 0.62 + 0.16 * max(0, math.sin(angle))
        for inset, t in profile:
            x = (0.36 - inset) * math.cos(angle)
            z = (0.365 - inset) * math.sin(angle)
            y = 0.15 + (top - 0.15) * t
            vertices.append((x, y, z))
    count = len(profile)
    for i in range(segments):
        for j in range(count):
            a = i * count + j
            b = i * count + (j + 1) % count
            faces.append((a, b, b + count, a + count))
    faces += [tuple(reversed(range(count))), tuple(range(segments * count, (segments + 1) * count))]
    mesh("Continuous upholstered barrel", vertices, faces, "terracotta")
    cushion("Plump seat", (0, 0.385, -0.060), (0.525, 0.19, 0.54), "terracotta", fullness=0.30)
    piping("Seat welt", (0, 0.416, -0.060), 0.501, 0.519, "terracotta", 0.11, 0.002)
    cushion("Lumbar cushion", (0, 0.59, 0.185), (0.48, 0.28, 0.15), "terracotta", tilt=-0.10, fullness=0.43, sides=40, rings=16)
    collision((0, 0.385, -0.06), (0.525, 0.19, 0.54))
    # Segment collision follows the barrel's curve instead of filling its opening.
    for i in range(9):
        angle = -0.42 + (math.pi + 0.84) * (i + 0.5) / 9
        top = 0.62 + 0.16 * max(0, math.sin(angle))
        center = (0.31 * math.cos(angle), (0.15 + top) / 2, 0.315 * math.sin(angle))
        theta = math.pi / 2 - angle
        collision(center, (0.15, top - 0.15, 0.09), (0, math.sin(theta / 2), 0, math.cos(theta / 2)))


def coffee():
    material("oak", roughness=0.48)
    material("paper", "#ede5d6", 0.85)
    material("book_cover", "#697263", 0.80)
    material("ceramic", "#d1c4b2", 0.35)
    rounded_top("Solid oak rounded top", 1.10, 0.65, 0.295, 0.065, 0.22, "oak")
    collision((0, 0.3275, 0), (1.10, 0.065, 0.65))
    for x in (-0.365, 0.365):
        for z in (-0.18, 0.18):
            lathe("Turned tapered oak leg", [(0, 0), (0, 0.026), (0.015, 0.028), (0.27, 0.041), (0.305, 0.041), (0.305, 0)], "oak", (x, 0, z), sides=24)
            collision((x, 0.1475, z), (0.075, 0.295, 0.075))
    box("Book pages", (0.17, 0.377, 0.015), (0.255, 0.025, 0.184), "paper", 0.002, 2)
    for y in (0.363, 0.391):
        box("Cloth book cover", (0.17, y, 0.015), (0.262, 0.003, 0.19), "book_cover", 0.001, 2)
    # Individually modeled page edges are visible in a close-up but stay inexpensive.
    for i in range(5):
        line("Page edge", [(0.045, 0.368 + i * 0.004, -0.077), (0.295, 0.368 + i * 0.004, -0.077)], "paper", 0.00045, resolution=0)
    profile = [(0, 0.025), (0.004, 0.037), (0.015, 0.043), (0.080, 0.047), (0.087, 0.046),
               (0.088, 0.041), (0.080, 0.040), (0.018, 0.034), (0.012, 0.024), (0.012, 0)]
    lathe("Stoneware cup", profile, "ceramic", (-0.23, 0.36, 0.015), sides=40)
    handle = [(-0.23 + 0.048 + 0.020 * math.sin(math.pi * i / 16), 0.38 + 0.044 * i / 16, 0.015) for i in range(17)]
    line("Cup handle", handle, "ceramic", 0.006, resolution=3)


def side_table():
    material("oak", roughness=0.48)
    profile = [(0, 0), (0, 0.095), (0.009, 0.110), (0.025, 0.110), (0.038, 0.083),
               (0.070, 0.069), (0.39, 0.064), (0.425, 0.080), (0.43, 0)]
    lathe("Fluted oak pedestal", profile, "oak", sides=96, flutes=24, amplitude=0.0025)
    lathe("Circular oak top", [(0.427, 0), (0.427, 0.165), (0.434, 0.180), (0.470, 0.180), (0.480, 0.170), (0.480, 0)], "oak", sides=80)
    collision((0, 0.216, 0), (0.17, 0.432, 0.17))
    collision((0, 0.455, 0), (0.36, 0.05, 0.36))


def rug():
    material("linen", roughness=0.96)
    material("rug_binding", "#c8bba5", 0.96)
    rounded_top("Woven wool rug", 2.75, 3.67, 0.0, 0.025, 0.065, "linen")
    piping("Bound edge", (0, 0.020, 0), 2.70, 3.62, "rug_binding", 0.06, 0.004)
    piping("Inner border seam", (0, 0.025, 0), 2.61, 3.53, "linen", 0.07, 0.0015)
    for side in (-1, 1):
        for i in range(116):
            x = -1.34 + 2.68 * i / 115
            points = [(x, 0.012, side * 1.817), (x + 0.003, 0.011, side * 1.85),
                      (x - 0.003, 0.008, side * (1.884 + 0.013 * (0.5 + 0.5 * math.sin(i * 2.3))))]
            line("Braided fringe", points, "linen", 0.0014, resolution=0)
    collision((0, 0.0125, 0), (2.75, 0.025, 3.80))


def lamp():
    material("lampshade", roughness=0.38)
    material("lamp_diffuser", "#fff0d0", 0.55, emission=0.08)
    material("brass", roughness=0.32, metallic=0.75)
    lathe("Ceramic lamp foot", [(0, 0), (0, 0.080), (0.008, 0.095), (0.028, 0.095), (0.048, 0.073), (0.055, 0.026)], "lampshade", sides=48)
    lathe("Ceramic stem", [(0.045, 0.026), (0.070, 0.025), (0.20, 0.023), (0.24, 0.030)], "lampshade", sides=40)
    lathe("Brass shade collar", [(0.217, 0.023), (0.217, 0.032), (0.230, 0.032), (0.230, 0.023)], "brass", sides=40)
    profile = [(0.230, 0.131), (0.233, 0.140), (0.245, 0.140), (0.267, 0.132), (0.290, 0.112),
               (0.309, 0.083), (0.322, 0.049), (0.329, 0.020), (0.330, 0),
               (0.321, 0), (0.319, 0.020), (0.312, 0.047), (0.300, 0.076), (0.281, 0.101),
               (0.259, 0.121), (0.239, 0.132), (0.233, 0.131), (0.230, 0.131)]
    lathe("Double-wall mushroom shade", profile, "lampshade", sides=64)
    lathe("Warm diffuser", [(0.231, 0), (0.231, 0.127), (0.235, 0.127), (0.235, 0)], "lamp_diffuser", sides=48)
    collision((0, 0.0275, 0), (0.19, 0.055, 0.19))
    collision((0, 0.135, 0), (0.052, 0.20, 0.052))
    collision((0, 0.28, 0), (0.28, 0.10, 0.28))


def meter_uv(obj):
    data = obj.data
    uv = data.uv_layers.active or data.uv_layers.new(name="Meters")
    uv.name = "Meters"
    for poly in data.polygons:
        normal = poly.normal
        dominant = max(range(3), key=lambda i: abs(normal[i]))
        axes = (1, 2) if dominant == 0 else (0, 2) if dominant == 1 else (0, 1)
        for loop in poly.loop_indices:
            vertex = data.vertices[data.loops[loop].vertex_index].co
            uv.data[loop].uv = (vertex[axes[0]], vertex[axes[1]])


def finish_asset(object_id, build):
    global PARTS
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    PARTS = []
    build()
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = bpy.context.selected_objects[0]
    bpy.ops.object.convert(target="MESH")
    objects = list(bpy.context.selected_objects)
    # Join by material so seams and edge details do not create hundreds of draws.
    grouped = {}
    for obj in objects:
        if obj.type != "MESH":
            continue
        meter_uv(obj)
        grouped.setdefault(obj.data.materials[0].name, []).append(obj)
    for name, group in grouped.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in group:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = group[0]
        bpy.ops.object.join()
        combined = bpy.context.object
        combined.name = "Surface_" + name
        modifier = combined.modifiers.new("Export triangles", "TRIANGULATE")
        apply_modifier(combined, modifier)

    triangles = 0
    vertices = []
    materials = set()
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            triangles += len(obj.data.polygons)
            for v in obj.data.vertices:
                p = obj.matrix_world @ v.co
                vertices.append((float(p.x), float(p.z), float(-p.y)))
            materials.update(m.name for m in obj.data.materials)
    bounds = {"min": [round(min(v[i] for v in vertices), 6) for i in range(3)],
              "max": [round(max(v[i] for v in vertices), 6) for i in range(3)]}
    filename = object_id + ".glb"
    bpy.ops.export_scene.gltf(filepath=str(OUTPUT / filename), export_format="GLB", export_yup=True,
                             export_apply=True, export_extras=True, export_materials="EXPORT",
                             export_cameras=False, export_lights=False, export_animations=False)
    entry = ENTRIES[object_id]
    assert triangles < 60000, (object_id, triangles)
    assert bounds["min"][1] >= -0.001, (object_id, bounds)
    for axis, nominal in ((0, entry["sx"]), (2, entry["sy"])):
        assert bounds["min"][axis] >= -nominal / 2 - 0.002, (object_id, bounds)
        assert bounds["max"][axis] <= nominal / 2 + 0.002, (object_id, bounds)
    # The existing coffee-table book/cup sit above the nominal tabletop height.
    maximum_height = 0.48 if object_id == "living-coffee" else entry["sz"] + 0.003
    assert bounds["max"][1] <= maximum_height, (object_id, bounds)
    return {"asset": "res://assets/living/" + filename,
            "collision_parts": PARTS.copy(), "triangles": triangles,
            "local_bounds": bounds, "materials": sorted(materials),
            "nominal_size": [entry["sx"], entry["sz"], entry["sy"]],
            "bytes": (OUTPUT / filename).stat().st_size}


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.scale_length = 1
    bpy.context.scene.world = None
    objects = {}
    for object_id, build in [("living-sofa", sofa), ("living-chair", chair), ("living-coffee", coffee),
                             ("living-side-table", side_table), ("living-rug", rug), ("living-lamp", lamp)]:
        objects[object_id] = finish_asset(object_id, build)
        print("HOME_LIVING_ASSET", object_id, objects[object_id]["triangles"], objects[object_id]["local_bounds"])
    objects["living-chair-b"] = {**objects["living-chair"], "shared_with": "living-chair"}
    unique_triangles = sum(o["triangles"] for o in objects.values() if "shared_with" not in o)
    manifest = {"format": "home-living-assets", "version": 1, "units": "meters", "uv_units": "meters",
                "generator": "tools/blender/build_living_room.py", "objects": objects,
                "unique_asset_triangles": unique_triangles,
                "instanced_triangles": sum(o["triangles"] for o in objects.values()),
                "notes": ["Source object IDs, nominal dimensions, placement and floor pivots are preserved.",
                          "Visible upholstery seams, rounded cushions, oak profiles and rug fringe are actual geometry.",
                          "Fine fabric and wood detail is supplied by Godot materials, not individual strand geometry.",
                          "The coffee table includes the book and cup already present in its reference design."]}
    assert manifest["instanced_triangles"] < 160000
    MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n")
    print("HOME_LIVING_TOTAL", manifest["instanced_triangles"], "triangles")


if __name__ == "__main__":
    main()
