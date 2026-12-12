"""Build the editable primary bedroom scene for review in Blender."""

import math
from pathlib import Path
import sys

import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(TOOLS / "primary-bedroom"), str(TOOLS / "living-room")]

from review import area_light, camera, collection, linear_color, point
from review_bed import build_bed
from review_bedroom_context import build_context
from review_bedroom_joinery import build_joinery


VIEWS = (
    ("01 · Quarto a partir da porta do pátio", (4.17, 1.36, 3.42), (5.15, .91, 1.19), 19, "01-quarto.png"),
    ("02 · Cama e caimento da roupa de cama", (5.15, 2.50, 3.42), (5.15, .68, 1.77), 24, "02-cama.png"),
    ("03 · Palhinha, carvalho e cabeceira", (4.06, 1.29, 2.29), (4.34, .69, .71), 35, "03-acabamentos.png"),
)


def light_scene(target, scene):
    world = bpy.data.worlds.new("Céu difuso sobre o pátio")
    world.use_nodes = True
    background = world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (.67, .77, 1, 1)
    background.inputs["Strength"].default_value = .23
    scene.world = world

    area_light("Porta do pátio · luz ampla", (4.35, 1.62, 3.79), (5.12, .79, 1.22),
               96, "fff3e4", 1.35, target, 1.77)
    area_light("Rebatimento do forro", (5.32, 2.60, 2.43), (5.14, .56, 1.25),
               35, "fff7ed", 1.5, target, 1.32)
    area_light("Rebatimento da passagem do closet", (3.58, 1.86, 2.43), (4.93, .71, 1.93),
               16, "f0f3ff", .78, target, 1.37)

    sun = bpy.data.lights.new("Sol suave vindo do pátio", "SUN")
    sun.energy, sun.angle, sun.color = 1.55, math.radians(8), linear_color("ffead3")
    sunlight = bpy.data.objects.new(sun.name, sun)
    sunlight.rotation_euler = Vector(point(.38, -.54, -1)).to_track_quat("-Z", "Y").to_euler()
    target.objects.link(sunlight)

    area_light("Cabeceira · luz rasante ascendente", (5.12, 1.248, .324), (5.12, 1.77, .22),
               10, "ffcd94", 3.05, target, .023)
    for x, side in ((3.95, "esquerda"), (6.24, "direita")):
        area_light(f"Abajur da {side} · luz na marcenaria", (x, .716, .65), (x, .535, .65),
                   4, "ffdbab", .15, target)
    for height in (1.65, 2.12):
        area_light("Prateleira existente da penteadeira", (6.43, height - .029, 2.98),
                   (6.66, height - .32, 2.98), 4, "ffdaaa", .021, target, .54)


def configure(scene, main_camera):
    scene.camera = main_camera
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.cycles.adaptive_threshold = .022
    scene.cycles.transparent_max_bounces = 8
    scene.render.resolution_x = 1500
    scene.render.resolution_y = 1100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = -.12

    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != "VIEW_3D":
                continue
            space = area.spaces.active
            space.overlay.show_overlays = False
            space.shading.color_type = "MATERIAL"
            space.shading.show_cavity = True
            space.shading.cavity_type = "WORLD"
            space.region_3d.view_location = point(5.12, .86, 1.43)
            space.region_3d.view_distance = 4.2
            space.region_3d.view_rotation = main_camera.rotation_euler.to_quaternion()
            space.region_3d.view_perspective = "CAMERA"


def build(output):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.name = "Quarto principal · revisão 01"
    scene.unit_settings.system = "METRIC"
    scene["estado"] = "Revisão editável para aprovação"
    build_bed(collection("01 · Cama e roupa de cama"))
    build_joinery(collection("02 · Cabeceira e criados-mudos"))
    build_context(collection("03 · Arquitetura e móveis existentes"))
    studio = collection("04 · Câmeras e iluminação de revisão")
    light_scene(studio, scene)
    cameras = []
    for title, position, destination, lens, filename in VIEWS:
        view = camera(title, position, destination, lens, studio)
        view["preview"] = filename
        cameras.append(view)
    configure(scene, cameras[0])

    notes = bpy.data.texts.new("Sobre a revisão 01 · quarto principal")
    notes.write(
        "Cama, cabeceira e criados-mudos refinados na implantação atual do Home Sweet Home.\n"
        "A roupa de cama tem caimento esculpido, costuras e trama procedural em escala física.\n"
        "A cena inclui três câmeras e luzes de estúdio para avaliar os materiais.\n"
        "Revisão local para aprovação no Blender.\n"
    )
    bpy.ops.object.select_all(action="DESELECT")
    bpy.data.orphans_purge(do_recursive=True)
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True)


if __name__ == "__main__":
    output, = sys.argv[sys.argv.index("--") + 1:]
    build(Path(output).resolve())
