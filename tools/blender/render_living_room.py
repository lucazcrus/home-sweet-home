"""Reference render of Home's actual living-room geometry, not a Godot screenshot.

Run: blender --background --factory-startup --python tools/blender/render_living_room.py -- \
  --output artifacts/living-room.png [--samples 48] [--camera room|sofa]

The source manifest is authoritative for furniture IDs, positions and rotations.
Cycles lighting approximates a daylight interior so asset details can be reviewed;
this render must never be described as proof of native app appearance or FPS.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT


def parse_args():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", default="artifacts/living-room.png")
    # Kept as a compatible invocation flag; the consolidated project always
    # renders its current authored assets, with no alternate app/version.
    parser.add_argument("--upgraded", action="store_true", default=True, help=argparse.SUPPRESS)
    parser.add_argument("--samples", type=int, default=48)
    parser.add_argument("--width", type=int, default=1280)
    parser.add_argument("--height", type=int, default=960)
    parser.add_argument("--camera", choices=("room", "sofa"), default="room")
    return parser.parse_args(sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else [])


def linear(value):
    return value / 12.92 if value < 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def color(hex_value):
    text = hex_value.lstrip("#")
    return tuple(linear(int(text[i : i + 2], 16) / 255.0) for i in (0, 2, 4)) + (1.0,)


def base_material(name, hex_value):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    surface = material.node_tree.nodes.get("Principled BSDF")
    surface.inputs["Base Color"].default_value = color(hex_value)
    surface.inputs["Roughness"].default_value = 0.78
    if name in ("metal", "brass"):
        surface.inputs["Metallic"].default_value = 0.75
        surface.inputs["Roughness"].default_value = 0.28
    if name == "glass":
        # Let the room's actual glass opening carry daylight without expensive
        # refractive caustics in this engineering reference render.
        nodes = material.node_tree.nodes
        links = material.node_tree.links
        output = nodes.get("Material Output")
        transparent = nodes.new("ShaderNodeBsdfTransparent")
        mix = nodes.new("ShaderNodeMixShader")
        mix.inputs[0].default_value = 0.12
        links.new(transparent.outputs[0], mix.inputs[1])
        links.new(surface.outputs[0], mix.inputs[2])
        links.new(mix.outputs[0], output.inputs["Surface"])
        surface.inputs["Roughness"].default_value = 0.08
    return material


def imported_asset(path, name, position=(0, 0, 0), rotation=0, detailed=False, preserve_authored=False):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(PROJECT / path.removeprefix("res://")))
    created = set(bpy.data.objects) - before
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    for obj in created:
        if obj.parent not in created:
            obj.parent = root
        if detailed and not preserve_authored and obj.type == "MESH":
            for material in obj.data.materials:
                key = material.name.lower().split(".")[0]
                family = "rug" if name == "living-rug" else (
                    "linen" if key in ("upholstery", "terracotta", "linen", "fabric", "sage") else
                    "oak" if key in ("oak", "wood") else "")
                if family:
                    material["home_detail_family"] = family
    root.location = position
    root.rotation_euler.z = rotation
    return root


def add_box(entry, materials, detailed=False):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(entry["x"], -entry["y"], entry["z"]))
    obj = bpy.context.object
    obj.name = entry["name"]
    obj.dimensions = (entry["sx"], entry["sy"], entry["sz"])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.rotation_euler.z = -math.radians(entry.get("rotation", 0))
    material = materials.get(entry["material"], materials["warmWhite"])
    if detailed and entry["x"] >= 6.2 and 12.5 <= entry["y"] <= 20.3:
        family = "plaster" if entry["material"] in ("warmWhite", "ceilingPlaster", "plaster", "white") else (
            "stone" if entry["material"] in ("floor", "stone", "porcelain", "concrete", "tile") else "")
        if family:
            material = material.copy()
            material["home_detail_family"] = family
            material["home_world_space"] = True
    obj.data.materials.append(material)
    return obj


def look_at(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def add_area(name, location, target, energy, size, tint):
    light = bpy.data.lights.new(name, "AREA")
    light.energy = energy
    light.shape = "DISK"
    light.size = size
    light.color = tint
    obj = bpy.data.objects.new(name, light)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = location
    look_at(obj, target)
    return obj


def add_detail_materials():
    """Preview counterparts of native material maps, when generated by Home."""
    directory = PROJECT / "assets/materials"
    if not directory.exists():
        return
    specifications = {"linen": (0.12, 0.45), "rug": (0.3, 0.65),
                      "oak": (0.8, 0.25), "plaster": (1.0, 0.25), "stone": (1.0, 0.25)}
    for material in bpy.data.materials:
        family = material.get("home_detail_family", "")
        if family not in specifications or not material.use_nodes:
            continue
        tile_size, normal_strength = specifications[family]
        world_space = bool(material.get("home_world_space", False))
        if not all((directory / f"{family}_{kind}.png").exists() for kind in ("albedo", "normal", "roughness")):
            continue
        nodes, links = material.node_tree.nodes, material.node_tree.links
        surface = nodes.get("Principled BSDF")
        if surface is None:
            continue
        coordinates = nodes.new("ShaderNodeTexCoord")
        scale = nodes.new("ShaderNodeVectorMath")
        scale.operation = "SCALE"
        scale.inputs[3].default_value = 1.0 / tile_size
        source = nodes.new("ShaderNodeNewGeometry").outputs["Position"] if world_space else coordinates.outputs["UV"]
        links.new(source, scale.inputs[0])
        textures = {}
        for kind in ("albedo", "normal", "roughness"):
            texture = nodes.new("ShaderNodeTexImage")
            texture.image = bpy.data.images.load(str(directory / f"{family}_{kind}.png"), check_existing=True)
            texture.image.colorspace_settings.name = "sRGB" if kind == "albedo" else "Non-Color"
            texture.extension = "REPEAT"
            if world_space:
                texture.projection = "BOX"
                texture.projection_blend = 0.15
            links.new(scale.outputs[0], texture.inputs["Vector"])
            textures[kind] = texture
        tint = tuple(surface.inputs["Base Color"].default_value)
        multiply = nodes.new("ShaderNodeMixRGB")
        multiply.blend_type = "MULTIPLY"
        multiply.inputs[0].default_value = 1.0
        multiply.inputs[2].default_value = tint
        links.new(textures["albedo"].outputs["Color"], multiply.inputs[1])
        links.new(multiply.outputs[0], surface.inputs["Base Color"])
        links.new(textures["roughness"].outputs["Color"], surface.inputs["Roughness"])
        normal = nodes.new("ShaderNodeNormalMap")
        normal.inputs["Strength"].default_value = normal_strength
        links.new(textures["normal"].outputs["Color"], normal.inputs["Color"])
        links.new(normal.outputs["Normal"], surface.inputs["Normal"])
        if family in ("linen", "rug"):
            surface.inputs["Sheen Weight"].default_value = 0.22


def add_curtains(opening=0.72):
    """Same control points and fold formula as HomeLivingCurtains (Y-up -> Z-up)."""
    surface = base_material("CurtainLinen", "#e5ddcd")
    surface["home_detail_family"] = "linen"
    shader = surface.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = 0.91
    shader.inputs["Sheen Weight"].default_value = 0.24
    width = 1.55 + (0.28 - 1.55) * opening
    amplitude = 0.038 + (0.088 - 0.038) * opening
    horizontal, vertical = 96, 20
    for side in (-1, 1):
        vertices, faces = [], []
        for j in range(vertical + 1):
            v = j / vertical
            for i in range(horizontal + 1):
                u = i / horizontal
                x = side * (1.55 - u * width)
                y = -v * 4.29
                z = math.sin(u * math.tau * 12) * amplitude * (0.8 + 0.2 * v)
                z += 0.009 * math.sin(u * math.pi) * math.sin(v * math.pi)
                vertices.append((8.145 + x, -19.58 - z, 4.40 + y))
        for j in range(vertical):
            for i in range(horizontal):
                a = j * (horizontal + 1) + i
                faces.append((a, a + 1, a + horizontal + 2, a + horizontal + 1))
        mesh = bpy.data.meshes.new("CurtainPanelMesh")
        mesh.from_pydata(vertices, [], faces)
        mesh.update()
        mesh.materials.append(surface)
        uv_layer = mesh.uv_layers.new(name="CurtainUV")
        for poly in mesh.polygons:
            poly.use_smooth = True
            for loop_index in poly.loop_indices:
                index = mesh.loops[loop_index].vertex_index
                uv_layer.data[loop_index].uv = (1.55 * (index % (horizontal + 1)) / horizontal,
                                               4.29 * (index // (horizontal + 1)) / vertical)
        obj = bpy.data.objects.new("CurtainLeft" if side == -1 else "CurtainRight", mesh)
        bpy.context.scene.collection.objects.link(obj)
    rail = {"name": "CurtainRail", "x": 8.145, "y": 19.58, "z": 4.435,
            "sx": 3.16, "sy": 0.065, "sz": 0.035, "material": "brass"}
    bronze = base_material("CurtainRailBrass", "#514c40")
    bronze.node_tree.nodes.get("Principled BSDF").inputs["Metallic"].default_value = 0.65
    bronze.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = 0.42
    add_box(rail, {"brass": bronze,
                   "warmWhite": surface})


def add_existing_artwork():
    """Rasterize the same project SVG with Godot; place the actual native quads."""
    source = PROJECT / "assets/living/abstract_print.svg"
    if not source.exists():
        return
    executable = os.environ.get("GODOT_BIN") or shutil.which("godot")
    if not executable:
        mac_editor = Path("/Applications/Godot.app/Contents/MacOS/Godot")
        if mac_editor.exists():
            executable = str(mac_editor)
    if not executable:
        raise RuntimeError("Set GODOT_BIN to rasterize the project's exact SVG artwork.")
    with tempfile.TemporaryDirectory(prefix="home-preview-art-") as temporary:
        raster = Path(temporary) / "abstract-print.png"
        helper = Path(temporary) / "render_svg.gd"
        helper.write_text('''extends SceneTree
func _initialize() -> void:
\tvar paths := OS.get_cmdline_user_args()
\tvar image := Image.new()
\tif image.load_svg_from_string(FileAccess.get_file_as_string(paths[0])) != OK:
\t\tquit(1)
\t\treturn
\tquit(0 if image.save_png(paths[1]) == OK else 1)
''')
        subprocess.run([executable, "--headless", "--path", str(PROJECT), "--script", str(helper),
                        "--", str(source), str(raster)], check=True, capture_output=True, text=True)
        artwork_image = bpy.data.images.load(str(raster), check_existing=True)
        artwork_image.pack()
    material = base_material("ExistingAbstractPrint", "#ffffff")
    nodes, links = material.node_tree.nodes, material.node_tree.links
    surface = nodes.get("Principled BSDF")
    surface.inputs["Roughness"].default_value = 0.88
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = artwork_image
    links.new(texture.outputs["Color"], surface.inputs["Base Color"])
    for index, depth in enumerate((16.82, 18.0)):
        x, y, z = 9.620, -depth, 2.05
        half_width, half_height = 0.615 / 2, 0.885 / 2
        mesh = bpy.data.meshes.new(f"AbstractPrintMesh{index}")
        mesh.from_pydata([(x, y + half_width, z - half_height), (x, y - half_width, z - half_height),
                          (x, y - half_width, z + half_height), (x, y + half_width, z + half_height)],
                         [], [(0, 1, 2, 3)])
        mesh.materials.append(material)
        uv = mesh.uv_layers.new(name="ArtworkUV")
        for loop_index, value in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
            uv.data[loop_index].uv = value
        obj = bpy.data.objects.new(f"ExistingAbstractPrint{index}", mesh)
        bpy.context.scene.collection.objects.link(obj)


def main():
    arguments = parse_args()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    data = json.loads((PROJECT / "data/home_source.json").read_text())
    materials = {name: base_material(name, value) for name, value in data["colors"].items()}
    for entry in data["model"]["objects"]:
        if entry.get("furniture"):
            continue
        if entry["x"] + entry["sx"] / 2 < 6.25 or entry["x"] - entry["sx"] / 2 > 9.9:
            continue
        if entry["y"] + entry["sy"] / 2 < 12.6 or entry["y"] - entry["sy"] / 2 > 20.2:
            continue
        add_box(entry, materials, arguments.upgraded)
    for entry in data["static_assets"]:
        if entry.get("room") == "living":
            imported_asset(entry["path"], "LivingFixedDecor")

    upgraded_assets = {}
    manifest = PROJECT / "data/living_assets.json"
    if arguments.upgraded and manifest.exists():
        upgraded_assets = json.loads(manifest.read_text()).get("objects", {})
    for entry in data["model"]["objects"]:
        if not entry.get("furniture"):
            continue
        # Include the dining set because it shares the actual living-room volume.
        if not (6.35 <= entry["x"] <= 9.85 and 12.75 <= entry["y"] <= 20.10):
            continue
        asset = upgraded_assets.get(entry["id"], {})
        path = asset.get("asset", data["furniture_assets"][entry["id"]])
        imported_asset(path, entry["id"],
                       (entry["x"], -entry["y"], entry["z"] - entry["sz"] / 2 + 0.055),
                       -math.radians(entry.get("rotation", 0)), bool(asset),
                       asset.get("material_profile") == "living_reviewed")

    if arguments.upgraded:
        add_curtains()
        add_existing_artwork()
        add_detail_materials()

    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = arguments.samples
    # This tool also works with distribution builds lacking OpenImageDenoise.
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 8
    scene.cycles.diffuse_bounces = 4
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 8
    scene.render.resolution_x = arguments.width
    scene.render.resolution_y = arguments.height
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.world.use_nodes = True
    background = scene.world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (0.64, 0.74, 0.85, 1)
    background.inputs["Strength"].default_value = 0.2

    add_area("DaylightThroughFrontGlazing", (8.1, -20.4, 3.5), (8.2, -16.3, 1.0),
             700, 3.0, (1.0, 0.89, 0.73))
    add_area("DiningAmbientFill", (7.8, -14.2, 3.8), (8.3, -17.4, 1.0),
             80, 2.6, (0.78, 0.87, 1.0))
    camera_data = bpy.data.cameras.new("LivingRoomReferenceCamera")
    camera = bpy.data.objects.new("LivingRoomReferenceCamera", camera_data)
    scene.collection.objects.link(camera)
    if arguments.camera == "sofa":
        camera.location = (8.04, -16.70, 0.96)
        look_at(camera, (8.64, -17.0, 0.47))
        camera_data.lens = 85.0
    else:
        camera.location = (6.98, -15.13, 1.75)
        look_at(camera, (8.25, -18.05, 0.95))
        camera_data.lens = 23.0
    camera_data.clip_start = 0.04
    camera_data.clip_end = 100
    scene.camera = camera

    destination = Path(arguments.output)
    if not destination.is_absolute():
        destination = ROOT / destination
    destination.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(destination)
    bpy.ops.render.render(write_still=True)
    print("Reference geometry render:", destination)


if __name__ == "__main__":
    main()
