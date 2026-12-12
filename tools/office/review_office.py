"""Build the office approval scene from the existing fitted geometry."""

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
sys.path[:0] = [str(TOOLS / "office"), str(TOOLS / "living-room")]

from review import area_light, box, camera, collection, linear_color, material, noise_finish, plant, point


CAMERAS = (
    ("01 · Escritório a partir da entrada", (6.54, 1.62, 3.93), (8.51, 1.17, 2.98), 21),
    ("02 · Bancada dupla e cadeiras", (7.20, 1.68, 2.40), (8.57, .96, 3.78), 25),
    ("03 · Estante e porta oculta", (8.62, 1.53, 3.89), (7.94, 1.25, 1.83), 26),
)


def timber_floor(target):
    shades = [noise_finish(f"Assoalho · lâmina {i + 1}", dark, light, .51, 13, .0018,
              stretch=(.28, 12, 1), coat=.11)
              for i, (dark, light) in enumerate((
                  ("94704e", "c39a70"), ("8d6949", "bc946a"),
                  ("987650", "c9a27b"), ("8a6848", "c7a17a"),
              ))]
    rng = random.Random(751)
    box("Contrapiso sob as juntas", (8.315, .012, 3.015), (3.07, .072, 3.07),
        material("Fundo entre as réguas", "6e513a", .91), target, radius=0)
    for row in range(22):
        depth = 1.48 + row * .14
        width = min(.14, 4.55 - depth)
        x, offset = 6.78, .43 + (row % 4) * .22
        while x < 9.85 - .002:
            length = min(offset if x == 6.78 else rng.uniform(.84, 1.36), 9.85 - x)
            box("Régua de madeira com microbisel", (x + length / 2, .051, depth + width / 2),
                (length - .0018, .008, width - .0015), rng.choice(shades), target, radius=.0008)
            x += length


def glaze(target):
    aluminum = material("Janela · alumínio grafite acetinado", "363936", .36, metal=.65)
    glass = material("Janela · vidro incolor", "ebeee9", .08)
    nodes, links = glass.node_tree.nodes, glass.node_tree.links
    clear = nodes.new("ShaderNodeBsdfTransparent")
    reflection = nodes.new("ShaderNodeBsdfGlossy")
    reflection.inputs["Roughness"].default_value = .06
    mix, fresnel = nodes.new("ShaderNodeMixShader"), nodes.new("ShaderNodeFresnel")
    fresnel.inputs["IOR"].default_value = 1.45
    links.new(fresnel.outputs[0], mix.inputs[0])
    links.new(clear.outputs[0], mix.inputs[1])
    links.new(reflection.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], nodes.get("Material Output").inputs["Surface"])
    nodes.remove(nodes.get("Principled BSDF"))
    for x in (7.475, 8.325, 9.175):
        box("Montante da janela existente", (x, 1.65, 4.55), (.036, 1.10, .072), aluminum, target)
    for height in (1.115, 2.185):
        box("Trilho da janela existente", (8.325, height, 4.55), (1.70, .030, .075), aluminum, target)
    for x in (7.90, 8.75):
        box("Vidro da janela existente", (x, 1.65, 4.55), (.83, 1.06, .003), glass, target, radius=0)
    box("Pega do caixilho", (8.298, 1.55, 4.505), (.021, .128, .023), aluminum, target, radius=.007)


def shell(target):
    model = json.loads((PROJECT / "public/casa-modelo.json").read_text())
    objects = {obj["name"]: obj for obj in model["objects"]}
    plaster = noise_finish("Parede · cal fina em tom pedra", "c4baac", "e2dacf", .84, 12, .0025)
    ceiling = material("Forro existente · pintura fosca", "e4e1d7", .86)
    skirt = material("Rodapé de madeira", "8e6b4c", .62)
    for name in (
        "Lateral leste - escritório", "Escritório - parede de acesso",
        "Lavabo escritório - canto esquerdo da porta", "Lavabo escritório - parede junto à estante",
        "Lavabo escritório - verga da porta oculta", "Escritório - continuação junto ao jardim",
        "Jardim de inverno - peitoril norte", "Jardim de inverno - verga norte",
        "Jardim de inverno - canto norte esquerdo", "Jardim de inverno - canto norte direito",
    ):
        source = objects[name]
        box(name, (source["x"], source["z"], source["y"]),
            (source["sx"], source["sz"], source["sy"]), plaster, target)
    box("Parede junto à circulação", (6.78, 1.375, 2.058), (.12, 2.75, 1.156), plaster, target)
    box("Forro do escritório", (8.315, 2.83, 3.015), (3.07, .06, 3.07), ceiling, target)
    box("Rodapé sob o peitoril", (8.325, .093, 4.473), (3.05, .076, .022), skirt, target)
    box("Rodapé lateral", (9.745, .093, 3.015), (.022, .076, 3.07), skirt, target)
    box("Piso visível pela porta do lavabo", (8.315, .029, .815), (3.07, .05, 1.33), skirt, target)
    box("Fundo do lavabo · contexto da porta", (8.315, 1.37, .15), (3.07, 2.74, .09), plaster, target)
    box("Lateral do lavabo · contexto da porta", (6.78, 1.375, .815), (.12, 2.75, 1.33), plaster, target)
    box("Forro do lavabo · contexto da porta", (8.315, 2.83, .815), (3.07, .06, 1.33), ceiling, target)
    timber_floor(target)
    glaze(target)


def garden(target):
    stone = [noise_finish(f"Jardim de inverno · pedra {i + 1}", dark, light, .81, 18, .006)
             for i, (dark, light) in enumerate((("675d4b","a59071"), ("857156","b29c80"),
                                             ("847261","ad9783"), ("6f6961","a7a092")))]
    box("Muro do jardim de inverno", (9.86, 1.42, 6.165), (.18, 2.84, 3.23), stone[0], target)
    box("Fundo visível através da janela", (8.33, 1.13, 7.78), (3.04, 2.26, .12), stone[1], target)
    box("Terra do jardim de inverno", (8.33, .13, 6.165), (3.02, .23, 3.20),
        material("Terra avermelhada do jardim", "88694f", .91), target)
    rng = random.Random(808)
    for row in range(28):
        z = 4.60
        while z < 7.73:
            length = min(rng.uniform(.16, .38), 7.73 - z)
            if length > .018:
                box("Lâmina de pedra do jardim de inverno", (9.748, .08 + row * .092, z + length / 2),
                    (.043, .087, length - .005), rng.choice(stone), target, radius=.006)
            z += length
    plant("Folhagem junto ao muro do jardim", 9.48, .245, 5.42, .80, target, 17)
    plant("Folhagem ao fundo", 7.68, .245, 6.45, .67, target, 23)


def rug(target):
    wool = noise_finish("Tapete redondo · trama de lã", "afa291", "e0d4bd", .79, 215, .002)
    tree = wool.node_tree
    shader = tree.nodes.get("Principled BSDF")
    shader.inputs["Sheen Weight"].default_value = .23
    wave = tree.nodes.new("ShaderNodeTexWave")
    wave.wave_type, wave.rings_direction = "RINGS", "Z"
    wave.inputs["Scale"].default_value = 6.4
    grain = tree.nodes.get("Color Ramp")
    rings = tree.nodes.new("ShaderNodeMapRange")
    rings.inputs["To Min"].default_value, rings.inputs["To Max"].default_value = .65, 1.0
    tint = tree.nodes.new("ShaderNodeMixRGB")
    tint.blend_type = "MULTIPLY"
    tint.inputs[0].default_value = 1
    tree.links.new(tree.nodes.get("Texture Coordinate").outputs["Object"], wave.inputs["Vector"])
    tree.links.new(wave.outputs["Fac"], rings.inputs["Value"])
    tree.links.new(grain.outputs["Color"], tint.inputs[1])
    tree.links.new(rings.outputs["Result"], tint.inputs[2])
    tree.links.new(tint.outputs["Color"], shader.inputs["Base Color"])
    segments = 128
    profile = ((.84, 0), (.85, .003), (.848, .009), (.838, .013), (.826, .014))
    vertices = [(radius * math.cos(math.tau*i/segments), radius * math.sin(math.tau*i/segments), y)
                for radius, y in profile for i in range(segments)]
    faces = [(row*segments+i, row*segments+(i+1)%segments,
              (row+1)*segments+(i+1)%segments, (row+1)*segments+i)
             for row in range(len(profile)-1) for i in range(segments)]
    faces.extend([tuple(reversed(range(segments))), tuple(range(len(vertices)-segments, len(vertices)))])
    mesh = bpy.data.meshes.new("Tapete circular com arremate elevado")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    mesh.materials.append(wool)
    obj = bpy.data.objects.new(mesh.name, mesh)
    obj.location = point(8.05, .055, 3.10)
    target.objects.link(obj)


def existing_echo(target):
    with bpy.data.libraries.load(str(PROJECT / "assets/blender/media-devices.blend"), link=False) as (src, dst):
        dst.objects = src.objects
    root = next(obj for obj in dst.objects if obj.name == "echo-dot" and obj.type == "EMPTY")
    root.location = point(9.28, .846, 3.23)
    root.rotation_euler.z = -.60
    for obj in [root, *root.children_recursive]:
        target.objects.link(obj)


def studio_light(target, scene):
    world = bpy.data.worlds.new("Céu neutro do jardim de inverno")
    world.use_nodes = True
    background = world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (.72, .81, .95, 1)
    background.inputs["Strength"].default_value = .22
    scene.world = world
    area_light("Janela · luz natural difusa", (8.32, 1.69, 4.79), (8.12, .86, 2.95), 128, "e9f1ff", 1.59, target, .94)
    area_light("Rebatimento suave na entrada", (6.33, 2.04, 3.62), (8.46, 1.15, 2.77), 60, "fff0de", 1.47, target, 1.77)
    area_light("Luz difusa do forro", (8.47, 2.76, 2.80), (8.35, .83, 3.07), 63, "ffe8d1", .72, target)
    for height in (1.15, 1.62, 2.09, 2.56):
        area_light("Luz quente sob a prateleira", (9.516, height-.037, 3.10),
                   (9.68, height-.37, 3.10), 5.5, "ffcf96", .019, target, 1.98)
    sun = bpy.data.lights.new("Claridade sobre o jardim de inverno", "SUN")
    sun.energy, sun.angle, sun.color = 1.15, math.radians(5), linear_color("fff0da")
    obj = bpy.data.objects.new(sun.name, sun)
    obj.rotation_euler = Vector((.13, .74, -.58)).to_track_quat("-Z", "Y").to_euler()
    target.objects.link(obj)


def configure(scene, first):
    scene.camera = first
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 36
    scene.cycles.use_denoising = True
    scene.cycles.adaptive_threshold = .036
    scene.cycles.transparent_max_bounces = 8
    scene.render.resolution_x, scene.render.resolution_y = 1440, 1040
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = .18
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != "VIEW_3D":
                continue
            space = area.spaces.active
            space.overlay.show_overlays = False
            space.shading.color_type = "MATERIAL"
            space.shading.show_cavity = True
            space.shading.cavity_type = "WORLD"
            space.region_3d.view_location = point(8.30, 1.10, 3.00)
            space.region_3d.view_distance = 4.4
            space.region_3d.view_rotation = first.rotation_euler.to_quaternion()
            space.region_3d.view_perspective = "CAMERA"


def build(output):
    from review_cabinetry import refine_office_cabinetry
    from review_furniture import refine_office_furniture

    scene = bpy.context.scene
    scene.name = "Escritório · revisão 01"
    scene.unit_settings.system = "METRIC"
    scene["estado"] = "Revisão editável para aprovação"
    refine_office_furniture(collection("01 · Duas estações e cadeiras"))
    refine_office_cabinetry(collection("02 · Estantes, ferragens e porta oculta"))
    rug(collection("03 · Tapete existente"))
    existing_echo(collection("04 · Echo Dot existente"))
    shell(collection("05 · Arquitetura existente e entorno de revisão"))
    garden(collection("06 · Jardim de inverno de contexto"))
    lights = collection("07 · Câmeras e iluminação para revisão")
    studio_light(lights, scene)
    views = [camera(*view, lights) for view in CAMERAS]
    configure(scene, views[0])
    notes = bpy.data.texts.new("Sobre a revisão 01 · escritório")
    notes.write("As duas estações, as cadeiras e a marcenaria seguem a implantação do Home Sweet Home.\n"
                "O escritório tem três câmeras e materiais editáveis. A folha da porta oculta gira em Z no próprio pivô.\n"
                "Jardim e luzes ilustram os acabamentos na cena de revisão. Os modelos aguardam aprovação.\n")
    bpy.ops.object.select_all(action="DESELECT")
    bpy.data.orphans_purge(do_recursive=True)
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True)


if __name__ == "__main__":
    output, = sys.argv[sys.argv.index("--") + 1:]
    build(Path(output).resolve())
