"""Assemble an editable kitchen review, keeping the published kitchen intact."""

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
sys.path[:0] = [str(TOOLS / "kitchen"), str(TOOLS / "living-room")]

from review import area_light, box, camera, collection, linear_color, material, move_to, noise_finish, point


CAMERAS = (
    ("01 · Ilha e abertura para o pátio", (6.92, 1.64, 13.78), (3.43, 1.03, 11.62), 24),
    ("02 · Marcenaria e eletrodomésticos", (6.22, 1.70, 10.32), (3.57, 1.27, 13.54), 24),
    ("03 · Cuba e acabamentos", (3.50, 1.67, 13.19), (2.16, 1.10, 12.11), 36),
)


def source_box(source, finish, target):
    return box(source["name"], (source["x"], source["z"], source["y"]),
               (source["sx"], source["sz"], source["sy"]), finish, target, radius=.001)


def floor_tiles(source, target):
    x0, z0 = source["x"] - source["sx"] / 2, source["y"] - source["sy"] / 2
    x1, z1 = x0 + source["sx"], z0 + source["sy"]
    top = source["z"] + source["sz"] / 2
    mortar = material("Junta fina do porcelanato", "aa9b88", .83)
    box("Base e juntas do piso existente", (source["x"], source["z"] - .004, source["y"]),
        (source["sx"], source["sz"] - .008, source["sy"]), mortar, target, radius=0)
    finishes = [
        noise_finish(f"Porcelanato acetinado · tom {i + 1}", dark, light, .56, 7, .003)
        for i, (dark, light) in enumerate([
            ("bcb19f", "e2d6c1"), ("baae9d", "e1d4bf"), ("c4baaa", "e7dcc9"),
        ])
    ]
    rng = random.Random(41)
    for row in range(math.ceil((z1 - z0) / .825)):
        z = z0 + row * .825
        depth = min(.825, z1 - z)
        for column in range(math.ceil((x1 - x0) / .825)):
            x = x0 + column * .825
            width = min(.825, x1 - x)
            box("Placa retificada do piso", (x + width / 2, top - .004, z + depth / 2),
                (width - .0025, .008, depth - .0025), rng.choice(finishes), target, radius=.0012)


def patio_glazing(source, target):
    aluminum = material("Alumínio da esquadria · grafite", "333633", .31, metal=.59)
    glass = material("Vidro claro da esquadria", "dfebe1", .073)
    # Give the review glass real reflections with a clear path for daylight.
    nodes, links = glass.node_tree.nodes, glass.node_tree.links
    clear = nodes.new("ShaderNodeBsdfTransparent")
    reflection = nodes.new("ShaderNodeBsdfGlossy")
    reflection.inputs["Roughness"].default_value = .045
    mix, fresnel = nodes.new("ShaderNodeMixShader"), nodes.new("ShaderNodeFresnel")
    fresnel.inputs["IOR"].default_value = 1.48
    links.new(fresnel.outputs[0], mix.inputs[0])
    links.new(clear.outputs[0], mix.inputs[1])
    links.new(reflection.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], nodes.get("Material Output").inputs["Surface"])
    nodes.remove(nodes.get("Principled BSDF"))

    x, z, width, height = source["x"], source["y"], source["sx"], source["sz"]
    left, base = x - width / 2, source["z"] - height / 2
    for y in (base + .014, base + height - .014):
        box("Trilho de correr em alumínio", (x, y, z), (width, .028, .069), aluminum, target)
    for i in range(5):
        rail_x = left + i * width / 4
        box("Montante da esquadria existente", (rail_x, source["z"], z),
            (.029, height - .02, .054), aluminum, target)
        if i < 4:
            glass_x = rail_x + width / 8
            box("Folha de vidro incolor", (glass_x, source["z"], z),
                (width / 4 - .024, height - .044, .004), glass, target, radius=0)
    for i in (1, 3):
        box("Pega embutida da porta de correr", (left + i * width / 4 - .022, 1.09, z + .038),
            (.026, .15, .018), aluminum, target, radius=.006)
    box("Soleira em pedra natural", (x, .046, z), (width + .04, .021, .13),
        material("Calcário da soleira", "b9aa93", .67), target)


def courtyard(target):
    architecture = json.loads((PROJECT / "src/architecture.json").read_text())
    p, water = architecture["courtyard"], architecture["pool"]
    paver = noise_finish("Paver mineral do pátio", "b1a18a", "d2c4ad", .76, 22, .006)
    plaster = noise_finish("Reboco do pátio", "b2a89c", "dfd5c6", .82, 11, .005)
    pool_finish = material("Cerâmica verde da piscina", "4f8880", .34, coat=.30)
    basin = material("Água em repouso · contexto", "4f8e83", .14, coat=.60)
    basin.node_tree.nodes.get("Principled BSDF").inputs["Transmission Weight"].default_value = .26
    for x0, x1, z0, z1 in [
        (p["x1"], water["x1"], p["z1"], p["z2"]),
        (water["x2"], p["x2"], p["z1"], p["z2"]),
        (water["x1"], water["x2"], p["z1"], water["z1"]),
        (water["x1"], water["x2"], water["z2"], p["z2"]),
    ]:
        box("Pavimento externo", ((x0 + x1) / 2, .014, (z0 + z1) / 2),
            (x1 - x0, .065, z1 - z0), paver, target)
    center = ((water["x1"] + water["x2"]) / 2, (water["z1"] + water["z2"]) / 2)
    size = (water["x2"] - water["x1"], water["z2"] - water["z1"])
    box("Lâmina d’água da piscina existente", (center[0], -.10, center[1]),
        (size[0], .018, size[1]), basin, target, radius=0)
    box("Fundo da piscina existente", (center[0], -.31, center[1]),
        (size[0], .030, size[1]), pool_finish, target, radius=0)
    box("Muro lateral do pátio", (.11, 1.35, 6.41), (.16, 2.70, 5.72), plaster, target)


def kitchen_shell(target, exterior):
    model = json.loads((PROJECT / "public/casa-modelo.json").read_text())
    objects = {obj["name"]: obj for obj in model["objects"]}
    plaster = noise_finish("Cal mineral do fundo e forro", "cac0b0", "eee7d9", .81, 9, .004)
    for name in (
        "Pátio cozinha - montante oeste", "Pátio cozinha - entre porta e vidro",
        "Pátio cozinha - montante leste", "Pátio cozinha - verga contínua",
        "Cozinha - parede da bancada", "Forro de gesso - Cobertura da cozinha",
    ):
        source_box(objects[name], plaster, target)
    source_box(objects["Porta de alumínio preta - serviço do pátio"], material("Porta de serviço", "343934", .53), target)
    box("Fundo neutro atrás da marcenaria · contexto", (4.21, 1.41, 14.93),
        (4.53, 2.82, .13), plaster, target)
    floor_tiles(objects["Piso da cozinha"], target)
    patio_glazing(objects["Esquadria de correr cozinha - pátio"], target)
    courtyard(exterior)


def existing_echo(target):
    with bpy.data.libraries.load(str(PROJECT / "assets/blender/media-devices.blend"), link=False) as (src, dst):
        dst.objects = src.objects
    root = next(obj for obj in dst.objects if obj.name == "echo-show" and obj.type == "EMPTY")
    root.location = point(2.26, .981, 13.39)
    root.rotation_euler.z = math.pi / 2
    for obj in [root, *root.children_recursive]:
        target.objects.link(obj)


def light_scene(target, context):
    scene = bpy.context.scene
    world = bpy.data.worlds.new("Céu difuso do pátio")
    world.use_nodes = True
    background = world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (.76, .83, .94, 1)
    background.inputs["Strength"].default_value = .24
    scene.world = world
    area_light("Janela · céu espalhado", (3.65, 1.64, 8.99), (3.71, .98, 12.25), 245, "fff5e6", 3.48, target, 1.93)
    area_light("Rebatimento do lado aberto", (7.13, 2.30, 12.45), (3.53, 1.08, 12.26), 78, "fffbf3", 4.12, target, 2.02)
    area_light("Faixa de LED · bancada", (2.251, 1.556, 12.42), (2.13, .94, 12.42), 13, "ffca84", .024, target, 4.52)
    area_light("Faixa de LED · nicho do retorno", (5.32, 1.885, 14.25), (5.32, 1.65, 14.39), 6, "ffd495", 1.47, target, .015)
    area_light("Luz suave sob a coifa", (4.45, 2.056, 11.85), (4.45, .99, 11.85), 9, "fff1d5", .32, target, .35)

    sun = bpy.data.lights.new("Sol pelo pátio", "SUN")
    sun.energy, sun.angle, sun.color = 2.65, math.radians(2.1), linear_color("ffe8c9")
    solar = bpy.data.objects.new(sun.name, sun)
    solar.rotation_euler = Vector((-.25, -.91, -.47)).to_track_quat("-Z", "Y").to_euler()
    target.objects.link(solar)

    trim = material("Alumínio fosco dos perfis lineares", "484743", .44, metal=.52)
    diffuser = material("Difusor opalino do forro", "e9ddc3", .39)
    shader = diffuser.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Emission Color"].default_value = (*linear_color("ffe4b9"), 1)
    shader.inputs["Emission Strength"].default_value = .44
    for x, z, width, depth in ((3.15, 12.18, .018, 4.65), (4.10, 14.50, 1.90, .018)):
        box("Perfil linear embutido existente", (x, 2.798, z), (width + .022, .010, depth + .022), trim, context)
        box("Difusor do perfil linear", (x, 2.792, z), (width, .003, depth), diffuser, context)


def configure(scene, review_camera):
    scene.camera = review_camera
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.cycles.adaptive_threshold = .035
    scene.cycles.transparent_max_bounces = 10
    scene.render.resolution_x, scene.render.resolution_y = 1440, 1000
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = .22

    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                space = area.spaces.active
                space.overlay.show_overlays = False
                space.shading.color_type = "MATERIAL"
                space.shading.show_cavity = True
                space.shading.cavity_type = "WORLD"
                space.region_3d.view_location = point(3.8, 1.10, 12.2)
                space.region_3d.view_distance = 6.8
                space.region_3d.view_rotation = review_camera.rotation_euler.to_quaternion()
                space.region_3d.view_perspective = "CAMERA"


def build(output):
    from review_fixtures import refine_fixtures
    from review_joinery import refine_joinery
    from review_seating import add_kitchen_accessories, add_kitchen_seating

    scene = bpy.context.scene
    scene.name = "Cozinha · revisão 01"
    scene.unit_settings.system = "METRIC"
    scene["estado"] = "Revisão 01 aprovada"
    scene["origem"] = "Geometria e implantação derivadas da cozinha do Home Sweet Home."
    root = bpy.data.objects["Kitchen fittings"]
    joinery = collection("01 · Marcenaria e pedra")
    fixtures = collection("02 · Eletrodomésticos e metais")
    for obj in [root, *root.children_recursive]:
        move_to(obj, joinery)
    refine_joinery(root, joinery)
    refine_fixtures(root, fixtures)
    add_kitchen_seating(collection("03 · Banquetas"))
    add_kitchen_accessories(collection("04 · Acessórios da bancada"))
    existing_echo(collection("05 · Echo Show existente"))
    context = collection("06 · Arquitetura e esquadria de contexto")
    exterior = collection("07 · Pátio de contexto")
    studio = collection("08 · Câmeras e iluminação")
    kitchen_shell(context, exterior)
    light_scene(studio, context)
    cameras = [camera(*view, studio) for view in CAMERAS]
    configure(scene, cameras[0])
    notes = bpy.data.texts.new("Sobre a revisão 01")
    notes.write("Cozinha · revisão 01 aprovada\n\n"
                "Carvalho com veios, pedra mineral acetinada, bordas suaves e encaixes detalhados.\n"
                "Bancada, ilha de 1,40 × 2,50 m, três banquetas e posições dos eletrodomésticos seguem a cozinha existente.\n\n"
                "As três câmeras mostram o conjunto, a marcenaria e a cuba. O pátio e as luzes são o contexto da revisão.\n"
                "Os modelos permanecem editáveis. O pátio respeita a área da piscina sem árvores.\n")
    bpy.ops.object.select_all(action="DESELECT")
    bpy.data.orphans_purge(do_recursive=True)
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True)


if __name__ == "__main__":
    path, = sys.argv[sys.argv.index("--") + 1:]
    build(Path(path).resolve())
