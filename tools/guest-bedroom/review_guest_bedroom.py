"""Build the guest bedroom as an editable local Blender review."""

import argparse
import math
from pathlib import Path
import sys

import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(TOOLS / room) for room in ("guest-bedroom", "primary-bedroom", "living-room")]

from review import area_light, camera, collection, linear_color, point
from review_guest_bed import build_guest_bed
from review_guest_context import build_guest_context
from review_guest_nightstand import build_guest_nightstand


REVIEWS = TOOLS.parent / "assets/blender/reviews"
GARDEN = REVIEWS / "jardim-de-inverno/Jardim de inverno - revisao 01.blend"
GARDEN_COLLECTIONS = (
    "01 · Árvore existente",
    "02 · Bordadura e folhagens tropicais existentes",
    "03 · Seixos, passos e revestimento de pedra",
)
GARDEN_EXTERIOR = (
    "Jardim de inverno - peitoril norte",
    "Jardim de inverno - verga norte",
    "Jardim de inverno - canto norte esquerdo",
    "Jardim de inverno - canto norte direito",
    "Jardim de inverno - parede de pedra",
    "Platibanda lateral da ala principal",
    "Forro de gesso - Cobertura ala leste - fundos",
    "Piso da ala íntima junto ao fundo",
    "Lavabo escritório - verga da porta oculta",
)
VIEWS = (
    ("01 · Vista do quarto", (7.09, 1.66, 10.55), (8.35, 1.13, 8.41), 22, "01-quarto.png"),
    ("02 · Cama e janela para o jardim", (8.62, 1.71, 10.67), (8.49, 1.19, 8.45), 25, "02-cama.png"),
    ("03 · Roupa de cama e criado-mudo", (9.38, 1.28, 9.55), (9.01, .62, 8.24), 30, "03-acabamentos.png"),
)


def approved_garden(target):
    with bpy.data.libraries.load(str(GARDEN)) as (source, destination):
        destination.collections = list(GARDEN_COLLECTIONS)
        destination.objects = [name for name in source.objects
                               if name in GARDEN_EXTERIOR or name.startswith("Janela existente do escritório")]
    for group in destination.collections:
        target.children.link(group)
    for obj in destination.objects:
        target.objects.link(obj)


def light_scene(scene, studio):
    world = bpy.data.worlds.new("Céu aberto sobre o jardim de inverno")
    world.use_nodes = True
    background = world.node_tree.nodes["Background"]
    background.inputs["Color"].default_value = (.75, .82, 1.0, 1.0)
    background.inputs["Strength"].default_value = .32
    scene.world = world

    sun_data = bpy.data.lights.new("Sol suave no jardim", "SUN")
    sun_data.energy = 1.65
    sun_data.angle = math.radians(8)
    sun_data.color = linear_color("fff0dd")
    sun = bpy.data.objects.new(sun_data.name, sun_data)
    sun.rotation_euler = Vector(point(.20, -.78, .63)).to_track_quat("-Z", "Y").to_euler()
    studio.objects.link(sun)

    area_light("Janela do jardim · luz difusa", (8.26, 1.82, 7.57), (8.61, .94, 9.32),
               88, "fffbf4", 1.59, studio, .72)
    area_light("Rebatimento pelas paredes claras", (7.48, 2.53, 9.94), (8.63, .68, 8.55),
               22, "fff8ee", 1.14, studio, .92)


def configure(scene, main_view):
    scene.camera = main_view
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 52
    scene.cycles.use_denoising = True
    scene.cycles.adaptive_threshold = .017
    scene.cycles.transparent_max_bounces = 8
    scene.render.resolution_x = 1500
    scene.render.resolution_y = 1100
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = .1

    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                space = area.spaces.active
                space.overlay.show_overlays = False
                space.shading.color_type = "MATERIAL"
                space.shading.show_cavity = True
                space.shading.cavity_type = "WORLD"
                space.region_3d.view_location = point(8.40, .84, 8.67)
                space.region_3d.view_distance = 3.50
                space.region_3d.view_rotation = main_view.rotation_euler.to_quaternion()
                space.region_3d.view_perspective = "CAMERA"


def build(output):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.name = "Quarto de hóspedes · revisão 01"
    scene.unit_settings.system = "METRIC"
    scene["estado"] = "Revisão de mobiliário para aprovação"

    build_guest_bed(collection("01 · Cama, cabeceira e roupa de cama"))
    build_guest_nightstand(collection("02 · Criado-mudo original"))
    build_guest_context(collection("03 · Arquitetura existente"))
    approved_garden(collection("04 · Jardim de inverno aprovado, visto pela janela"))
    studio = collection("05 · Câmeras e iluminação de revisão")
    light_scene(scene, studio)

    views = []
    for label, position, destination, lens, filename in VIEWS:
        view = camera(label, position, destination, lens, studio)
        view["preview"] = filename
        views.append(view)
    configure(scene, views[0])

    notes = bpy.data.texts.new("Sobre a revisão 01 · quarto de hóspedes")
    notes.write(
        "Revisão da cama queen, cabeceira, roupa de cama e criado-mudo do quarto de hóspedes.\n"
        "Implantação, vãos e ponto de luz de teto mantidos conforme o modelo do Home Sweet Home.\n"
        "Os acabamentos seguem as referências locais do quarto. O jardim aprovado aparece pela janela.\n"
        "As três câmeras e as luzes da coleção de revisão servem para avaliar os materiais e a forma.\n"
    )
    bpy.ops.object.select_all(action="DESELECT")
    bpy.data.orphans_purge(do_recursive=True)
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True)
    return scene, views


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--render-to", type=Path)
    parser.add_argument("--draft", action="store_true")
    options = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    scene, views = build(options.output.resolve())
    if options.render_to:
        if options.draft:
            scene.cycles.samples = 16
            scene.render.resolution_percentage = 52
        options.render_to.mkdir(parents=True, exist_ok=True)
        for view in views:
            scene.camera = view
            scene.render.filepath = str((options.render_to / view["preview"]).resolve())
            bpy.ops.render.render(write_still=True)
