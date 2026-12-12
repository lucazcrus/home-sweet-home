"""Rebuild the existing bedroom context around the furniture under review."""

import json
import math
from pathlib import Path
import random

import bpy

from review import box, linear_color, material, noise_finish, point, strands


PROJECT = Path(__file__).resolve().parents[2]
ROOM_BOUNDS = (3.46, 6.78, .15, 3.55)
FLOOR_TOP = .055
CEILING_UNDERSIDE = 2.80
PATIO_GLAZING = "Porta de correr da suíte para o pátio"


def section(parent, name):
    result = bpy.data.collections.new(name)
    parent.children.link(result)
    return result


def from_plan(source, finish, target, crop_x=None):
    x, width = source["x"], source["sx"]
    if crop_x is not None:
        start = max(crop_x[0], x - width / 2)
        end = min(crop_x[1], x + width / 2)
        x, width = (start + end) / 2, end - start
    return box(source["name"], (x, source["z"], source["y"]),
               (width, source["sz"], source["sy"]), finish, target, .0008)


def wood_floor(target, plan):
    floor = plan["Piso da ala posterior"]
    tones = (
        ("805b3d", "bc9164"), ("896349", "c89c6e"),
        ("90664a", "ba966d"), ("8b6547", "c2986f"),
    )
    timber = [noise_finish(f"Assoalho · régua {index + 1}", dark, light, .46, 13, .0012,
                           stretch=(.32, 14, 3), coat=.10)
              for index, (dark, light) in enumerate(tones)]
    bedrock = material("Assoalho · fundo das juntas", "715841", .86)
    x0, x1 = 2.19, ROOM_BOUNDS[1]
    z0, z1 = floor["y"] - floor["sy"] / 2, floor["y"] + floor["sy"] / 2
    box("Piso da ala posterior · base sob o assoalho", ((x0+x1)/2, .010, (z0+z1)/2),
        (x1-x0, .070, z1-z0), bedrock, target, radius=0)
    across = .148
    count = math.ceil((z1-z0) / across)
    rng = random.Random(4791)
    for row in range(count):
        z = z0 + across * row
        row_depth = min(across, z1 - z)
        x = x0
        length = .57 + (row % 4) * .187
        while x1 - x > .0018:
            length = min(length, x1 - x)
            box("Régua de assoalho com microbisel",
                (x + length / 2, FLOOR_TOP - .0055, z + row_depth / 2),
                (length - .0012, .011, row_depth - .0014), rng.choice(timber), target, .00055)
            x += length
            length = rng.uniform(.99, 1.67)

    for name, center, size in (
        ("Rodapé junto à cabeceira", (5.12, .0925, .248), (3.20, .075, .016)),
        ("Rodapé da penteadeira", (6.712, .0925, 1.94), (.016, .075, 3.08)),
        ("Rodapé antes da porta do closet", (3.528, .0925, 1.148), (.016, .075, 1.80)),
        ("Rodapé depois da porta do closet", (3.528, .0925, 3.11), (.016, .075, .72)),
        ("Rodapé junto ao acesso", (5.33, .0925, 3.462), (.50, .075, .016)),
    ):
        box(name, center, size, timber[0], target, .002)

    corridor = plan["Piso da circulação"]
    extension = dict(corridor, y=4.54, sy=1.98)
    from_plan(extension, timber[1], target)


def patio_glass(source, target):
    frame = noise_finish("Esquadria · alumínio anodizado grafite", "282927", "3b3c37",
                         .34, 180, .00017, stretch=(2, 1, 5))
    shader = frame.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Metallic"].default_value = .58
    glass = material("Esquadria · vidro de transmissão neutra", "c8dddc", .07)
    nodes, links = glass.node_tree.nodes, glass.node_tree.links
    clear = nodes.new("ShaderNodeBsdfTransparent")
    clear.inputs["Color"].default_value = (.98, .99, .98, 1)
    reflection = nodes.new("ShaderNodeBsdfGlossy")
    reflection.inputs["Roughness"].default_value = .045
    mix = nodes.new("ShaderNodeMixShader")
    fresnel = nodes.new("ShaderNodeFresnel")
    fresnel.inputs["IOR"].default_value = 1.47
    links.new(fresnel.outputs[0], mix.inputs[0])
    links.new(clear.outputs[0], mix.inputs[1])
    links.new(reflection.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], nodes.get("Material Output").inputs["Surface"])
    nodes.remove(nodes.get("Principled BSDF"))

    x, height, z = source["x"], source["z"], source["y"]
    width, length = source["sx"], source["sz"]
    for side in (-1, 1):
        box("Esquadria do pátio · batente lateral", (x+side*(width/2-.017), height, z),
            (.034, length, .083), frame, target)
        box("Esquadria do pátio · trilho", (x, height+side*(length/2-.017), z),
            (width, .034, .084), frame, target)
    for side in (-1, 1):
        track = z + side * .015
        box("Esquadria do pátio · montante móvel", (x+side*.014, height, track),
            (.032, length-.036, .027), frame, target)
        box("Esquadria do pátio · folha de vidro", (x+side*(width/4+.006), height, track),
            (width*.5-.046, length-.062, .003), glass, target, 0)
    box("Esquadria do pátio · puxador da folha móvel", (x+.046, 1.10, z-.044),
        (.021, .143, .031), frame, target, .004)


def glaze_light(name, tint, strength):
    finish = material(name, tint, .37)
    shader = finish.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Emission Color"].default_value = (*linear_color(tint), 1)
    shader.inputs["Emission Strength"].default_value = strength
    return finish


def lathe(name, x, depth, profile, finish, target):
    segments = 72
    vertices = [point(x+radius*math.cos(math.tau*i/segments), y,
                      depth-radius*math.sin(math.tau*i/segments))
                for radius, y in profile for i in range(segments)]
    faces = [
        (j*segments+i, j*segments+(i+1)%segments,
         (j+1)*segments+(i+1)%segments, (j+1)*segments+i)
        for j in range(len(profile)-1) for i in range(segments)
    ]
    faces.append(tuple(reversed(range(segments))))
    faces.append(tuple(range(len(vertices)-segments, len(vertices))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    mesh.materials.append(finish)
    for face in mesh.polygons:
        face.use_smooth = len(face.vertices) == 4
    obj = bpy.data.objects.new(name, mesh)
    target.objects.link(obj)
    return obj


def mirror(target, light):
    trim = material("Espelho · perfil de latão escovado", "b5a184", .37, metal=.61)
    silver = material("Espelho · prata de baixa rugosidade", "d9d7cf", .045, metal=1)
    center, half_height, half_width = (6.674, 1.60, 2.01), .80, .27
    steps = 128
    rim = [(center[0], center[1]+half_height*math.cos(i*math.tau/steps),
            center[2]+half_width*math.sin(i*math.tau/steps)) for i in range(steps+1)]
    strands("Perfil do espelho oval existente", [rim], .012, trim, target)
    diffuser = [(x-.010, y, z) for x, y, z in rim]
    strands("Difusor do contorno do espelho", [diffuser], .0045, light, target)
    panel = bpy.data.meshes.new("Vidro espelhado oval")
    vertices = [point(x-.001, y, z) for x, y, z in rim[:-1]]
    panel.from_pydata(vertices, [], [tuple(reversed(range(len(vertices))))])
    panel.update()
    panel.materials.append(silver)
    obj = bpy.data.objects.new(panel.name, panel)
    target.objects.link(obj)


def vase_and_plant(target, ceramic):
    cx, y, cz = 6.49, .842, 2.48
    lathe("Vaso cerâmico existente", cx, cz,
          ((.028, y), (.042, y+.004), (.048, y+.030), (.049, y+.052),
           (.039, y+.090), (.023, y+.116), (.021, y+.142), (.025, y+.149),
           (.020, y+.151), (.017, y+.142), (.018, y+.118), (.025, y+.095)),
          ceramic, target)

    x, top, z = 6.53, 2.14, 2.95
    lathe("Cachepô da prateleira existente", x, z,
          ((.055, top), (.064, top+.004), (.076, top+.097),
           (.074, top+.111), (.068, top+.109), (.061, top+.098)), ceramic, target)
    soil = material("Terra escura no cachepô", "474133", .88)
    lathe("Terra no cachepô", x, z, ((.059, top+.094), (.065, top+.097)), soil, target)
    leaves = [noise_finish(f"Jiboia · folha {i}", dark, light, .45, 36, .0009, coat=.16)
              for i, (dark, light) in enumerate((("3a4f31","6e8046"), ("405431","809050")))]
    branch = material("Jiboia · pecíolos", "657946", .68)
    paths = []
    rng = random.Random(2138)
    for stem in range(5):
        path = []
        for idx in range(10):
            t = idx / 9
            px = x - .12*t + .017*math.sin(6*t+stem)
            py = top + .11 + .095*math.sin(math.pi*t) - (.24+.016*stem)*t*t
            pz = z + .036*(stem-2) + t*(stem-2)*.021
            path.append((px, py, pz))
            if idx < 3:
                continue
            radius = rng.uniform(.028, .043)
            side = -1 if (idx+stem)%2 else 1
            tips = [
                (px, py, pz),
                (px-.52*radius, py+.29*radius, pz+side*.59*radius),
                (px-1.40*radius, py-.90*radius, pz+side*radius),
                (px-2.03*radius, py-1.67*radius, pz+side*.36*radius),
                (px-1.00*radius, py-.81*radius, pz-side*.34*radius),
                (px-.36*radius, py-.15*radius, pz-side*.47*radius),
                (px-.88*radius, py-.19*radius, pz+side*.29*radius),
            ]
            mesh = bpy.data.meshes.new("Jiboia · folha com nervura")
            mesh.from_pydata([point(*p) for p in tips], [], [(6,i,(i+1)%6) for i in range(6)])
            mesh.update()
            mesh.materials.append(leaves[(stem+idx)%2])
            obj = bpy.data.objects.new(mesh.name, mesh)
            target.objects.link(obj)
            for face in mesh.polygons:
                face.use_smooth = True
        paths.append(path)
    strands("Jiboia · ramos pendentes", paths, .0012, branch, target)


def vanity(target):
    oak = noise_finish("Penteadeira existente · carvalho natural", "a87850", "d0ac7e",
                       .41, 15, .0012, stretch=(12, .32, 6), coat=.13)
    slats = noise_finish("Penteadeira existente · ripas claras", "c6bbab", "e1d9ca",
                         .62, 17, .0012, stretch=(11, 12, .42))
    led = glaze_light("Luz quente da penteadeira existente", "ffdda6", 1.45)
    ceramic = noise_finish("Penteadeira existente · cerâmica fosca", "b9ac98", "e0d4bc",
                           .63, 56, .0013)
    box("Penteadeira flutuante", (6.49, .79, 2.15), (.40, .10, 1.75), oak, target, .014)
    for index in range(39):
        box("Ripa clara atrás da penteadeira", (6.70, 1.45, .52+index*.073),
            (.025, 2.70, .028), slats, target, .002)
    for height in (1.65, 2.12):
        box("Prateleira da penteadeira", (6.54, height, 2.98),
            (.32, .035, .62), slats, target, .005)
        box("Difusor sob a prateleira da penteadeira", (6.43, height-.022, 2.98),
            (.015, .007, .55), led, target, .001)
    mirror(target, led)
    vase_and_plant(target, ceramic)


def closet_door(target):
    panel = material("Porta do closet · pintura acetinada", "eae7df", .46)
    rail = material("Porta do closet · ferragem grafite", "353432", .33, metal=.65)
    box("Porta de correr branca do closet", (3.55, 1.19, 3.04),
        (.045, 2.20, .78), panel, target, .008)
    box("Trilho preto da porta do closet", (3.60, 2.40, 2.55),
        (.045, .045, 1.85), rail, target, .003)
    box("Puxador preto do closet", (3.60, 1.15, 2.83), (.045, .45, .025), rail, target, .004)
    for z in (2.76, 3.34):
        box("Carrinho aparente da porta de correr", (3.582, 2.30, z),
            (.018, .22, .028), rail, target, .003)
    for z in (1.68, 3.42):
        box("Limitador do trilho da porta de correr", (3.618, 2.40, z),
            (.021, .034, .018), rail, target, .003)


def existing_textiles(target):
    rug = noise_finish("Tapete existente · linho mesclado", "a79b83", "d6cab3",
                       .89, 180, .0027, stretch=(1.1, 2.7, 1))
    shader = rug.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Sheen Weight"].default_value = .24
    rug_edge = material("Tapete · arremate de linho", "b7a891", .90)
    x, z, width, depth = 5.10, 1.87, 2.85, 2.95
    top = FLOOR_TOP + .013
    box("Tapete de linho existente (2,85 × 2,95 m)", (x, top-.008, z),
        (width, .016, depth), rug, target, .007)
    seam = [[], [], [], []]
    border = .019
    for i in range(13):
        for corner, path in enumerate(seam):
            phase = (corner+i/12)*math.pi*.5
            px = x + math.copysign(width/2-border-.010, math.cos((corner+.5)*math.pi*.5))
            pz = z + math.copysign(depth/2-border-.010, math.sin((corner+.5)*math.pi*.5))
            path.append((px+math.cos(phase)*.010, top-.0003, pz+math.sin(phase)*.010))
    path = [sample for corner in seam for sample in corner]
    strands("Costura discreta perimetral do tapete", [path+[path[0]]], .0014, rug_edge, target)

    stool = noise_finish("Pufe existente · linho de aveia", "b9a78e", "d7c7ac",
                         .79, 195, .0026, stretch=(1, 1, 1.9))
    stool.node_tree.nodes.get("Principled BSDF").inputs["Sheen Weight"].default_value = .25
    x, z = 6.20, 2.18
    h = top - .001
    lathe("Pufe estofado da penteadeira", x, z,
          ((.202,h), (.228,h+.009), (.235,h+.031), (.241,h+.342),
           (.243,h+.379), (.239,h+.405), (.226,h+.423),
           (.200,h+.429), (.08,h+.433), (.005,h+.433)), stool, target)
    path = [(x+math.cos(math.tau*i/72)*.241, h+.376, z+math.sin(math.tau*i/72)*.241)
            for i in range(73)]
    strands("Costura do assento do pufe existente", [path], .0010, rug_edge, target)


def patio_context(target, plan, plaster):
    paver = noise_finish("Pátio existente · pavimento mineral", "b0aaa0", "d2ccbf", .75, 23, .004)
    pool = noise_finish("Piscina existente · cerâmica verde", "547572", "83a49c", .37, 58, .002)
    deck = noise_finish("Pátio existente · madeira", "87634b", "b48662",
                        .60, 13, .002, stretch=(.27, 12, 2))
    for key, obj in plan.items():
        if key.startswith("Pátio aberto - piso com recorte"):
            from_plan(obj, paver, target)
        elif key.startswith("Piscina - "):
            from_plan(obj, pool, target)
        elif key.startswith("Deck madeira - régua"):
            from_plan(obj, deck, target)
    for key in ("Muro do pátio a céu aberto", "Circulação - parede branca para o pátio"):
        from_plan(plan[key], plaster, target)
    water = noise_finish("Piscina · superfície de água para contexto", "638e89", "89aca8",
                         .16, 29, .008, stretch=(.8, 1.8, 1), coat=.37)
    bsdf = water.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["IOR"].default_value = 1.333
    bsdf.inputs["Transmission Weight"].default_value = .38
    box("Lâmina da piscina existente", (1.95, -.103, 5.45), (2.80, .006, 3.00), water, target, 0)


def build_context(target):
    model = json.loads((PROJECT / "public/casa-modelo.json").read_text())
    plan = {obj["name"]: obj for obj in model["objects"]}
    plaster = noise_finish("Quarto existente · pintura mineral quente", "c8c0b4", "e8e0d5",
                           .87, 47, .0012)
    ceiling_finish = material("Forro existente · branco fosco", "e8e4db", .89)

    frame = section(target, "Arquitetura · paredes de fundo e laterais")
    front = section(target, "Arquitetura · fechamentos do pátio e passagem")
    floor = section(target, "Arquitetura · piso, assoalho e rodapés")
    ceiling = section(target, "Arquitetura · forro existente")
    furniture = section(target, "Contexto · penteadeira, espelho e pufe existentes")
    west = section(target, "Contexto · porta de correr do closet")
    patio = section(target, "Contexto · deck e piscina vistos do quarto")

    for key in ("Suíte - divisória closet", "Suíte - divisória closet retorno",
                "Suíte - parede da circulação", "Escritório - parede de acesso"):
        from_plan(plan[key], plaster, frame)
    from_plan(plan["Fundo da casa"], plaster, frame, (2.19, ROOM_BOUNDS[1]))
    from_plan(plan["Banho suíte - separação closet"], plaster, frame)
    from_plan(plan["Pátio - parede banho e suíte"], plaster, front, (2.19, 3.65))
    for key in ("Pátio - parede suíte direita", "Pátio - verga da suíte", "Suíte - acesso à circulação"):
        from_plan(plan[key], plaster, front)
    patio_glass(plan[PATIO_GLAZING], front)

    wood_floor(floor, plan)
    from_plan(plan["Forro de gesso - Cobertura da ala posterior"], ceiling_finish, ceiling,
              (2.19, ROOM_BOUNDS[1]))
    led = glaze_light("Plafon existente · difusor fosco", "fff1d9", 1.5)
    box("Plafon existente do quarto", (5.10, CEILING_UNDERSIDE-.025, 1.60),
        (.158, .034, .158), ceiling_finish, ceiling, .006)
    box("Difusor do plafon", (5.10, CEILING_UNDERSIDE-.045, 1.60),
        (.142, .009, .142), led, ceiling, .005)

    closet_door(west)
    vanity(furniture)
    existing_textiles(furniture)
    patio_context(patio, plan, plaster)
    return {"walls": frame, "front": front, "floor": floor, "ceiling": ceiling,
            "vanity": furniture, "closet": west, "patio": patio}
