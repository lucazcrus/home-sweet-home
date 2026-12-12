"""Prepare the existing winter garden for an editable Blender review."""

import json
import math
from pathlib import Path
import random
import sys

import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parents[1]
PROJECT = TOOLS.parent
sys.path[:0] = [str(TOOLS / "winter-garden"), str(TOOLS / "living-room")]

from review import area_light, box, camera, collection, linear_color, material, noise_finish, point, strands
from review_winter_stone import build_stonework
from review_winter_tree import build_tree
from review_winter_understory import build_understory


VIEWS = (
    ("01 · Jardim entre escritório e hóspedes", (6.94, 1.59, 5.26), (9.05, .95, 6.53), 20, "01-jardim.png"),
    ("02 · Vista pela circulação", (5.86, 1.60, 7.20), (8.92, 1.09, 5.99), 23, "02-circulacao.png"),
    ("03 · Folhas, lâminas e seixos", (8.31, 1.09, 7.19), (9.50, .67, 6.29), 31, "03-folhas-e-pedras.png"),
    ("04 · Canteiro elevado e cinco passos", (7.11, 2.63, 7.60), (8.08, .37, 6.15), 19, "04-canteiro.png"),
)


def plan_box(source, mat, target, crop_z=None):
    depth, span = source["y"], source["sy"]
    if crop_z:
        left = max(depth - span / 2, crop_z[0])
        right = min(depth + span / 2, crop_z[1])
        depth, span = (left + right) / 2, right - left
    return box(source["name"], (source["x"], source["z"], depth),
               (source["sx"], source["sz"], span), mat, target, .001)


def clear_glass():
    glass = material("Esquadrias existentes · vidro claro", "dce8e3", .07)
    nodes, links = glass.node_tree.nodes, glass.node_tree.links
    clear = nodes.new("ShaderNodeBsdfTransparent")
    clear.inputs["Color"].default_value = (.992, .997, .993, 1)
    reflection = nodes.new("ShaderNodeBsdfGlossy")
    reflection.inputs["Roughness"].default_value = .065
    geometry = nodes.new("ShaderNodeNewGeometry")
    incidence = nodes.new("ShaderNodeVectorMath")
    incidence.operation = "DOT_PRODUCT"
    links.new(geometry.outputs["Normal"], incidence.inputs[0])
    links.new(geometry.outputs["Incoming"], incidence.inputs[1])
    facing = nodes.new("ShaderNodeMath")
    facing.operation = "ABSOLUTE"
    links.new(incidence.outputs["Value"], facing.inputs[0])
    reflectance = nodes.new("ShaderNodeMapRange")
    reflectance.interpolation_type = "SMOOTHERSTEP"
    reflectance.inputs["From Min"].default_value = .14
    reflectance.inputs["To Min"].default_value = .29
    reflectance.inputs["To Max"].default_value = .025
    links.new(facing.outputs[0], reflectance.inputs["Value"])
    mix = nodes.new("ShaderNodeMixShader")
    links.new(reflectance.outputs["Result"], mix.inputs[0])
    links.new(clear.outputs[0], mix.inputs[1])
    links.new(reflection.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], nodes.get("Material Output").inputs["Surface"])
    nodes.remove(nodes.get("Principled BSDF"))
    return glass


def window(source, label, aluminum, glass, target):
    x, y, z = source["x"], source["z"], source["y"]
    width, height = source["sx"], source["sz"]
    for i in (-1, 0, 1):
        box(f"{label} · montante", (x + i * (width / 2 - .014), y, z),
            (.027 if i else .025, height, .061), aluminum, target, .0015)
    for side in (-1, 1):
        box(f"{label} · trilho", (x, y + side * (height / 2 - .014), z),
            (width, .028, .061), aluminum, target, .0015)
        box(f"{label} · vidro", (x + side * width / 4, y, z + side * .006),
            (width / 2 - .039, height - .053, .003), glass, target, 0)


def sliding_door(source, aluminum, glass, target):
    x, y, z = source["x"], source["z"], source["y"]
    width, height = source["sy"], source["sz"]
    for level in (.07, 2.40):
        box("Porta do jardim · trilho duplo", (x, level, z), (.10, .035, 3.23), aluminum, target, .002)
    for side in (-1, 1):
        box("Porta do jardim · batente lateral", (x, 1.23, z + side * (3.23 / 2 - .07)),
            (.080, 2.35, .035), aluminum, target, .002)
        box("Porta do jardim · folha de vidro", (x + side * .012, y, z + side * width / 4),
            (.003, height - .055, width / 2 - .035), glass, target, 0)
    box("Porta do jardim · montante central", (x - .025, 1.23, z), (.045, 2.33, .025),
        aluminum, target, .002)
    arc = [math.pi * 1.6 * step / 32 for step in range(33)]
    handle = [(x - .072, 1.10 + .045 * math.sin(angle), z + .16 - .045 * math.cos(angle))
              for angle in arc]
    strands("Porta do jardim · pega de alumínio", [handle], .007, aluminum, target)


def corridor_floor(target):
    oak = [
        noise_finish(f"Assoalho da circulação · régua {i}", dark, light, .58, 13, .0012,
                     stretch=(14, .35, 2), coat=.1)
        for i, (dark, light) in enumerate(
            (("8d694c", "b99876"), ("896449", "be9876"), ("8d6a51", "bc9472")), 1
        )
    ]
    rng = random.Random(711)
    for row in range(8):
        x = 5.70 + row * .1375
        z = 3.55
        while 9.27 - z > .002:
            length = min(rng.uniform(.77, 1.48), 9.27 - z)
            box("Régua do assoalho existente", (x + .06875, .051, z + length / 2),
                (.1364, .008, length - .0012), rng.choice(oak), target, .0006)
            z += length


def architecture(target):
    model = json.loads((PROJECT / "public/casa-modelo.json").read_text())
    source = {obj["name"]: obj for obj in model["objects"]}
    plaster = noise_finish("Paredes existentes · pintura mineral", "cec9be", "e3dfd3", .86,
                           81, .0014)
    ceiling = material("Forro e platibanda existentes", "dbd8cc", .84)
    mortar = noise_finish("Base escura entre as lâminas de pedra", "635851", "867869", .89, 48, .003)
    aluminum = noise_finish("Esquadrias existentes · alumínio grafite", "202421", "393d38", .38,
                            140, .00010, stretch=(2, 1, 4))
    shader = aluminum.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Metallic"].default_value = .66
    glass = clear_glass()

    for name in (
        "Jardim de inverno - peitoril norte", "Jardim de inverno - verga norte",
        "Jardim de inverno - canto norte esquerdo", "Jardim de inverno - canto norte direito",
        "Jardim de inverno - peitoril hóspedes", "Jardim de inverno - verga hóspedes",
        "Jardim de inverno - canto hóspedes esquerdo", "Jardim de inverno - canto hóspedes direito",
        "Jardim de inverno - verga da porta", "Circulação - parede branca para o pátio",
        "Escritório - continuação junto ao jardim", "Quarto hóspedes - acesso norte",
        "Lateral leste - escritório", "Lateral leste - hóspedes e lavabo",
    ):
        plan_box(source[name], plaster, target)
    plan_box(source["Jardim de inverno - parede de pedra"], mortar, target)
    plan_box(source["Platibanda lateral da ala principal"], ceiling, target, (4.55, 7.78))

    for name in (
        "Forro de gesso - Cobertura da circulação", "Forro de gesso - Cobertura ala leste - fundos",
        "Forro de gesso - Cobertura ala leste - quartos", "Cobertura da circulação",
        "Cobertura ala leste - fundos", "Cobertura ala leste - quartos",
    ):
        plan_box(source[name], ceiling, target)
    for name, label in (
        ("Janela do escritório para jardim de inverno", "Janela existente do escritório"),
        ("Janela dos hóspedes para jardim de inverno", "Janela existente dos hóspedes"),
    ):
        window(source[name], label, aluminum, glass, target)
    sliding_door(source["Porta de vidro de correr - jardim de inverno"], aluminum, glass, target)

    wood = noise_finish("Assoalho visível pelas janelas", "87674d", "ba9672", .58, 14, .001,
                        stretch=(.35, 14, 1))
    plan_box(source["Piso da ala íntima junto ao fundo"], wood, target)
    plan_box(source["Piso dos quartos laterais"], wood, target)
    corridor = source["Piso da circulação"]
    plan_box(dict(corridor, z=corridor["z"] - .008), wood, target)
    corridor_floor(target)
    # Behind the openings, retain a shaded interior instead of an unframed sky.
    for name in (
        "Escritório - parede de acesso", "Lavabo escritório - canto esquerdo da porta",
        "Lavabo escritório - parede junto à estante", "Lavabo escritório - verga da porta oculta",
        "Quarto hóspedes - acesso sul", "Lavabo hóspedes - ombreira esquerda",
        "Lavabo hóspedes - parede junto à porta", "Lavabo hóspedes - verga da porta",
        "Lavabo hóspedes - fechamento para circulação", "Lavabo hóspedes - parede sul",
    ):
        plan_box(source[name], plaster, target)


def lighting(studio, scene):
    world = bpy.data.worlds.new("Céu aberto · luz difusa do jardim")
    world.use_nodes = True
    background = world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (.65, .78, 1, 1)
    background.inputs["Strength"].default_value = .29
    scene.world = world

    sun = bpy.data.lights.new("Sol filtrado pelas folhas", "SUN")
    sun.energy, sun.angle, sun.color = 2.7, math.radians(6), linear_color("fff0d9")
    sunlight = bpy.data.objects.new(sun.name, sun)
    sunlight.rotation_euler = Vector(point(.68, -.93, -.31)).to_track_quat("-Z", "Y").to_euler()
    studio.objects.link(sunlight)
    area_light("Preenchimento difuso do céu", (7.89, 4.37, 6.43), (8.47, .28, 6.10),
               165, "eaf1ff", 2.8, studio, 2.5)
    area_light("Rebatimento suave da circulação", (6.13, 2.70, 7.02), (7.95, .75, 5.90),
               17, "fff3e5", .93, studio, 2.0)


def configure(scene, main_view):
    scene.camera = main_view
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 40
    scene.cycles.use_denoising = True
    scene.cycles.adaptive_threshold = .026
    scene.cycles.transparent_max_bounces = 10
    scene.render.resolution_x, scene.render.resolution_y = 1500, 1120
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = .22
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != "VIEW_3D":
                continue
            space = area.spaces.active
            space.overlay.show_overlays = False
            space.shading.color_type = "MATERIAL"
            space.shading.show_cavity = True
            space.shading.cavity_type = "WORLD"
            space.region_3d.view_location = point(8.33, .96, 6.16)
            space.region_3d.view_distance = 4.4
            space.region_3d.view_rotation = main_view.rotation_euler.to_quaternion()
            space.region_3d.view_perspective = "CAMERA"


def build(output):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.name = "Jardim de inverno · revisão 01"
    scene.unit_settings.system = "METRIC"
    scene["estado"] = "Revisão editável para aprovação"
    build_tree(collection("01 · Árvore existente"))
    build_understory(collection("02 · Bordadura e folhagens tropicais existentes"))
    build_stonework(collection("03 · Seixos, passos e revestimento de pedra"))
    architecture(collection("04 · Paredes, esquadrias e circulação"))
    studio = collection("05 · Câmeras e iluminação para revisão")
    lighting(studio, scene)
    views = []
    for label, xyz, destination, lens, preview in VIEWS:
        view = camera(label, xyz, destination, lens, studio)
        view["preview"] = preview
        views.append(view)
    configure(scene, views[0])

    notes = bpy.data.texts.new("Sobre a revisão 01 · jardim de inverno")
    notes.write(
        "A árvore, a bordadura, as três touceiras tropicais, o canteiro e os cinco passos seguem "
        "a implantação do Home Sweet Home.\n"
        "As câmeras registram a folhagem, as lâminas de pedra e a relação com a circulação.\n"
        "A planta e o céu aberto seguem a revisão atual do projeto.\n"
    )
    bpy.ops.object.select_all(action="DESELECT")
    bpy.data.orphans_purge(do_recursive=True)
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True)


if __name__ == "__main__":
    output, = sys.argv[sys.argv.index("--") + 1:]
    build(Path(output).resolve())
