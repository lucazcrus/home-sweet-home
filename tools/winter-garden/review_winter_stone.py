"""Model the existing raised bed and stacked stone facing for the Blender review."""

import json
import math
from pathlib import Path
import random

import bmesh
import bpy

from review import box, linear_color, material, noise_finish, point


PROJECT = Path(__file__).resolve().parents[2]
BOUNDS = json.loads((PROJECT / "src/architecture.json").read_text())["lightwell"]
X1, X2, Z1, Z2 = (BOUNDS[k] for k in ("x1", "x2", "z1", "z2"))


def mineral(name, tones, scale, relief, stretch=(1, 1, 1)):
    mat = material(name, tones[1], .79)
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    shader = nodes.get("Principled BSDF")
    coordinates = nodes.new("ShaderNodeTexCoord")
    direction = nodes.new("ShaderNodeVectorMath")
    direction.operation = "MULTIPLY"
    direction.inputs[1].default_value = stretch
    strata = nodes.new("ShaderNodeTexNoise")
    strata.label = "Variação mineral em escala métrica"
    strata.inputs["Scale"].default_value = scale
    strata.inputs["Detail"].default_value = 4.4
    strata.inputs["Roughness"].default_value = .67
    color = nodes.new("ShaderNodeValToRGB")
    ramp = color.color_ramp
    ramp.elements[0].position, ramp.elements[1].position = .23, .78
    mid = ramp.elements.new(.51)
    for element, tone in zip((ramp.elements[0], mid, ramp.elements[-1]), tones):
        element.color = (*linear_color(tone), 1)

    grain = nodes.new("ShaderNodeTexNoise")
    grain.label = "Grãos e poros milimétricos"
    grain.inputs["Scale"].default_value = 660
    grain.inputs["Detail"].default_value = 2.5
    micro = nodes.new("ShaderNodeBump")
    micro.inputs["Strength"].default_value = .26
    micro.inputs["Distance"].default_value = .00065
    relief_bump = nodes.new("ShaderNodeBump")
    relief_bump.inputs["Strength"].default_value = .39
    relief_bump.inputs["Distance"].default_value = relief
    roughness = nodes.new("ShaderNodeMapRange")
    roughness.inputs["To Min"].default_value = .69
    roughness.inputs["To Max"].default_value = .94

    links.new(coordinates.outputs["Object"], direction.inputs[0])
    links.new(direction.outputs["Vector"], strata.inputs["Vector"])
    links.new(coordinates.outputs["Object"], grain.inputs["Vector"])
    links.new(strata.outputs["Fac"], color.inputs["Fac"])
    links.new(color.outputs["Color"], shader.inputs["Base Color"])
    links.new(grain.outputs["Fac"], roughness.inputs["Value"])
    links.new(roughness.outputs["Result"], shader.inputs["Roughness"])
    links.new(grain.outputs["Fac"], micro.inputs["Height"])
    links.new(micro.outputs["Normal"], relief_bump.inputs["Normal"])
    links.new(strata.outputs["Fac"], relief_bump.inputs["Height"])
    links.new(relief_bump.outputs["Normal"], shader.inputs["Normal"])
    return mat


class RockMesh:
    def __init__(self):
        self.vertices = []
        self.faces = []
        self.materials = []

    def append(self, rings, crest, material_index):
        start = len(self.vertices)
        count = len(rings[0])
        for ring in rings:
            self.vertices.extend(point(*position) for position in ring)
        faces = [tuple(range(start, start + count))]
        for row in range(len(rings) - 1):
            row_start = start + row * count
            for index in range(count):
                a, b = row_start + index, row_start + (index + 1) % count
                faces.append((a, b, b + count, a + count))
        tip = len(self.vertices)
        self.vertices.append(point(*crest))
        rim = tip - count
        for index in range(count):
            faces.append((rim + index, rim + (index + 1) % count, tip))
        self.faces.extend(faces)
        self.materials.extend([material_index] * len(faces))

    def finish(self, name, finishes, target, *, smooth=False):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        for finish in finishes:
            mesh.materials.append(finish)
        for polygon, finish in zip(mesh.polygons, self.materials):
            polygon.material_index = finish
            polygon.use_smooth = smooth
        normals = bmesh.new()
        normals.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(normals, faces=list(normals.faces))
        normals.to_mesh(mesh)
        normals.free()
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        target.objects.link(obj)
        return obj


def bed(target):
    cx, cz = (X1 + X2) / 2, (Z1 + Z2) / 2
    width, depth = X2 - X1, Z2 - Z1
    soil = noise_finish("Canteiro · terra compactada", "4B3328", "78513B", .92, 35, .0025)
    gravel = mineral("Canteiro · granilha entre seixos", ("613D30", "8F5F45", "AD7C5E"), 117, .0022)
    box("Base do canteiro elevado", (cx, .13, cz), (width - .20, .18, depth - .20), soil, target)
    box("Granilha de fundo do canteiro", (cx, .23, cz), (width - .24, .025, depth - .24), gravel, target)
    edge_finishes = [
        noise_finish("Borda do canteiro · carvalho no sentido do veio", "78533A", "A8794F",
                     .53, 17, .0014, stretch=stretch, coat=.09)
        for stretch in ((.34, 8, 6), (8, .34, 6))
    ]
    for x in (X1 + .11, X2 - .11):
        box("Borda longitudinal de madeira", (x, .245, cz),
            (.035, .11, depth - .255), edge_finishes[1], target, .0025)
    for z in (Z1 + .11, Z2 - .11):
        box("Borda transversal de madeira", (cx, .245, z),
            (width - .20, .11, .035), edge_finishes[0], target, .0025)


def outline(rng, radius_x, radius_z, count, turn):
    points = []
    for index in range(count):
        angle = turn + math.tau * (index + rng.uniform(-.15, .15)) / count
        shape = rng.uniform(.80, 1.07)
        points.append((radius_x * math.cos(angle) * shape, radius_z * math.sin(angle) * shape))
    return points


def gravel_stones(target, rng):
    finishes = [
        mineral(f"Seixos · {name}", tones, 54, .0015)
        for name, tones in (
            ("terracota gasta", ("764938", "AD7357", "C99B79")),
            ("óxido suave", ("6D3D31", "955A45", "BE8063")),
            ("areia ferruginosa", ("876052", "AC8270", "CDA48C")),
            ("rosado fosco", ("926357", "BC8D7D", "D0A89A")),
            ("argila escura", ("654236", "895E48", "A47A61")),
            ("óxido marrom", ("724D3C", "A16B50", "C18A6E")),
        )
    ]
    mesh = RockMesh()
    step = .042
    rows = math.floor((Z2 - Z1 - .30) / step)
    cols = math.floor((X2 - X1 - .30) / step)
    for row in range(rows):
        for column in range(cols):
            x = X1 + .15 + step * (column + .5 + rng.uniform(-.40, .40))
            z = Z1 + .15 + step * (row + .5 + rng.uniform(-.40, .40))
            radius = rng.uniform(.013, .032)
            shape = outline(rng, radius, radius * rng.uniform(.60, 1.03), rng.randint(6, 8),
                            rng.uniform(0, math.tau))
            h = rng.uniform(.009, .023) * (.74 + 12 * radius)
            base = .237 + rng.uniform(-.003, .007)
            rs = ((.58, 0), (1, h * .43), (rng.uniform(.56, .77), h * .87))
            rings = [
                [(x + px * factor, base + y + rng.uniform(-.0015, .0015), z + pz * factor)
                 for px, pz in shape]
                for factor, y in rs
            ]
            crest = (x + rng.uniform(-.26, .26) * radius, base + h, z + rng.uniform(-.26, .26) * radius)
            mesh.append(rings, crest, rng.choices(range(6), (19, 25, 15, 7, 13, 21))[0])
    pebbles = mesh.finish("Seixos vermelhos · mistura de calibres e formas", finishes, target, smooth=True)
    pebbles["quantidade"] = rows * cols


def stepping_stones(target, rng):
    finishes = [
        mineral(f"Passos · {name}", tones, 14, .0032, stretch=(.75, 1.6, 3.7))
        for name, tones in (
            ("arenito bege", ("8A8270", "B5AC97", "D0C4AE")),
            ("calcário quente", ("8D826B", "B6A990", "D2C5AC")),
            ("arenito claro", ("948B78", "C2B9A5", "D7CEBB")),
        )
    ]
    dimensions = ((.204, .163), (.212, .161), (.205, .168), (.209, .165), (.201, .163))
    for index, (rx, rz) in enumerate(dimensions):
        x, z = X1 + .44, Z1 + .38 + index * .57
        shape = outline(rng, rx, rz, rng.randint(12, 15), rng.uniform(-.12, .12))
        rims = ((.94, .2605), (1, .266), (.993, .285), (.933, .294))
        rings = [
            [(px * shrink, y + rng.uniform(-.0018, .0018), pz * shrink) for px, pz in shape]
            for shrink, y in rims
        ]
        slab = RockMesh()
        slab.append(rings, (rng.uniform(-.034, .034), .2955, rng.uniform(-.028, .028)), index % 3)
        obj = slab.finish(f"Passo original {index + 1:02d} · laje natural", finishes, target)
        obj.location = point(x, 0, z)


def layer_outline(rng, start, length, height):
    x0, x1 = start, start + length
    h0, h1 = height
    left_cut = min(rng.uniform(.007, .021), length * .21)
    right_cut = min(rng.uniform(.005, .018), length * .19)
    return [
        (x0 + left_cut, h0 + .002), (start + length * .38, h0 + rng.uniform(-.002, .004)),
        (x1 - right_cut * .8, h0 + rng.uniform(-.002, .006)), (x1, h0 + rng.uniform(.010, .023)),
        (x1 - .001, h1 - rng.uniform(.012, .019)), (x1 - right_cut, h1 - .002),
        (start + length * .57, h1 + rng.uniform(-.005, .002)),
        (x0 + left_cut * .85, h1 + rng.uniform(-.003, .003)), (x0, h1 - rng.uniform(.011, .024)),
        (x0 + .002, h0 + rng.uniform(.012, .019)),
    ]


def stacked_stone(target, rng):
    finishes = [
        mineral(f"Parede · {name}", tones, 16, .0045, stretch=(1.7, .53, 4.0))
        for name, tones in (
            ("arenito castanho", ("6D5945", "897457", "A39070")),
            ("xisto quente", ("58574C", "767461", "918C74")),
            ("ocre mineral", ("796148", "987C59", "AD936C")),
            ("quartzito escuro", ("4D493E", "686252", "817762")),
            ("pedra mel envelhecida", ("79654F", "937E61", "B39D77")),
            ("marrom ferruginoso", ("68513D", "806954", "9F836C")),
            ("cinza esverdeado", ("595B51", "74756A", "8E8C7E")),
        )
    ]
    mortar = mineral("Parede · junta de assentamento recuada", ("51463B", "6A5D4D", "7B6A55"),
                     71, .0019)
    z_start, z_end = Z1 + .08, Z2 - .08
    back = X2 - .09
    box("Leito recuado das juntas da parede", (back - .011, 1.337, (z_start + z_end) / 2),
        (.025, 2.62, z_end - z_start), mortar, target, 0)
    mesh = RockMesh()
    pieces = 0
    for row in range(28):
        row_center = .07 + row * .094 + rng.uniform(-.0027, .0027)
        start = z_start
        while start < z_end - .040:
            length = min(rng.uniform(.155, .415), z_end - start)
            if z_end - start - length < .09:
                length = z_end - start
            lower = row_center - rng.uniform(.039, .045)
            upper = row_center + rng.uniform(.040, .045)
            silhouette = layer_outline(rng, start + .002, length - .004, (lower, upper))
            width = rng.uniform(.028, .046)
            center_z, center_h = start + length * .5, (lower + upper) / 2
            front = back - width
            slope_z, slope_h = rng.uniform(-.032, .032), rng.uniform(-.16, .16)
            inset_z, inset_h = rng.uniform(.91, .97), rng.uniform(.85, .94)
            crest_z = rng.uniform(-.24, .24) * length
            crest_h = rng.uniform(-.011, .010)
            rings = [
                [(back + .005, h, z) for z, h in silhouette],
                [(front + rng.uniform(.006, .013), h, z) for z, h in silhouette],
                [(front + slope_z * (z-center_z) + slope_h * (h-center_h) + rng.uniform(-.0017, .0017),
                  center_h + (h-center_h) * inset_h, center_z + (z-center_z) * inset_z)
                 for z, h in silhouette],
            ]
            crest = (front + slope_z * crest_z + slope_h * crest_h - rng.uniform(0, .0018),
                     center_h + crest_h, center_z + crest_z)
            mode = rng.choices(range(7), (24, 13, 15, 8, 18, 15, 7))[0]
            mesh.append(rings, crest, mode)
            pieces += 1
            start += length
    wall = mesh.finish("Lâminas pétreas · 28 fiadas com faces lascadas", finishes, target)
    wall["quantidade"] = pieces


def build_stonework(target):
    """Retain the original bed, stepping route and narrow horizontal masonry."""
    bed(target)
    gravel_stones(target, random.Random(896223))
    stepping_stones(target, random.Random(36833))
    stacked_stone(target, random.Random(886743))
