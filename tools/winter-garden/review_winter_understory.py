"""Refine the garden's existing border tufts and three tropical clumps."""

import json
import math
from pathlib import Path
import random

import bpy
from mathutils import Quaternion, Vector

from review import linear_color, material, point


PROJECT = Path(__file__).resolve().parents[2]
UP = Vector((0, 0, 1))


def foliar_finish(name, colors, roughness, relief, transmission, coat):
    finish = material(name, colors[1], roughness, coat=coat)
    nodes, links = finish.node_tree.nodes, finish.node_tree.links
    upper = nodes.get("Principled BSDF")
    upper.inputs["Specular IOR Level"].default_value = .32
    upper.inputs["Coat Roughness"].default_value = .34

    coords = nodes.new("ShaderNodeTexCoord")
    scale = nodes.new("ShaderNodeVectorMath")
    scale.operation = "MULTIPLY"
    scale.inputs[1].default_value = (3.2, .82, 1)
    links.new(coords.outputs["UV"], scale.inputs[0])
    tissue = nodes.new("ShaderNodeTexNoise")
    tissue.inputs["Scale"].default_value = 5.9
    tissue.inputs["Detail"].default_value = 3.0
    links.new(scale.outputs["Vector"], tissue.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    for element, (value, color) in zip(ramp.color_ramp.elements, zip((.20, .80), colors)):
        element.position = value
        element.color = (*linear_color(color), 1)
    links.new(tissue.outputs["Fac"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], upper.inputs["Base Color"])

    cuticle = nodes.new("ShaderNodeTexNoise")
    cuticle.inputs["Scale"].default_value = 49
    cuticle.inputs["Detail"].default_value = 2.2
    links.new(scale.outputs["Vector"], cuticle.inputs["Vector"])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = .20
    bump.inputs["Distance"].default_value = relief
    links.new(cuticle.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], upper.inputs["Normal"])

    transmitted = nodes.new("ShaderNodeBsdfTranslucent")
    links.new(ramp.outputs["Color"], transmitted.inputs["Color"])
    blend = nodes.new("ShaderNodeMixShader")
    blend.inputs[0].default_value = transmission
    links.new(upper.outputs["BSDF"], blend.inputs[1])
    links.new(transmitted.outputs[0], blend.inputs[2])
    links.new(blend.outputs[0], nodes.get("Material Output").inputs["Surface"])
    return finish


class PlantMesh:
    def __init__(self):
        self.vertices = []
        self.faces = []
        self.face_finishes = []
        self.uvs = []

    def strip(self, rows, finish, closed=False):
        start = len(self.vertices)
        columns = len(rows[0])
        for index, row in enumerate(rows):
            self.vertices.extend(row)
            self.uvs.extend((j / (columns - 1), index / (len(rows) - 1)) for j in range(columns))
        for i in range(len(rows) - 1):
            a = start + i * columns
            for j in range(columns if closed else columns - 1):
                k = (j + 1) % columns
                face = (a + j, a + k, a + k + columns, a + j + columns)
                self.faces.append(face if closed else face[::-1])
                self.face_finishes.append(finish)

    def make_object(self, name, finishes, parent, target):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        for finish in finishes:
            mesh.materials.append(finish)
        uv_layer = mesh.uv_layers.new(name="Superfície foliar")
        for polygon, finish in zip(mesh.polygons, self.face_finishes):
            polygon.use_smooth = True
            polygon.material_index = finish
            for loop in polygon.loop_indices:
                uv_layer.data[loop].uv = self.uvs[mesh.loops[loop].vertex_index]
        obj = bpy.data.objects.new(name, mesh)
        obj.parent = parent
        target.objects.link(obj)


def bezier(control, t):
    a, b, c, d = control
    u = 1 - t
    return u**3 * a + 3 * u*u*t * b + 3 * u*t*t * c + t**3 * d


def tube(mesh, path, radius, tip_ratio, finish, sides=5):
    rows = []
    for i, center in enumerate(path):
        t = i / (len(path) - 1)
        axis = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        basis = axis.cross(UP)
        if basis.length < .1:
            basis = axis.cross(Vector((1, 0, 0)))
        side = basis.normalized()
        top = axis.cross(side)
        size = radius * (1 - (1 - tip_ratio) * t)
        rows.append([center + (math.cos(angle) * side + math.sin(angle) * top) * size
                     for angle in (math.tau * j / sides for j in range(sides))])
    mesh.strip(rows, finish, closed=True)


def leaf_surface(control, direction, width, twist, wiggle, broad, t, across):
    center = bezier(control, t)
    tangent = (bezier(control, min(1, t + .003)) - bezier(control, max(0, t - .003))).normalized()
    side = Quaternion(tangent, twist * (t - .13)) @ Vector((-direction.y, direction.x, 0))
    side = (side - side.dot(tangent) * tangent).normalized()
    normal = tangent.cross(side)
    silhouette = math.sin(math.pi * t)**(.91 if broad else .62)
    silhouette *= 1.18 - .36 * t
    # Keep the insertion and pointed tip narrow while varying the two blade edges.
    asymmetry = 1 + across * .15 * math.sin(math.tau * t + wiggle)
    breadth = max(.0018 if broad else .0006, width * silhouette * asymmetry)
    curl = -.26 * width * across**2 * silhouette
    ruffle = math.sin(t * math.tau * (3.7 if broad else 2.4) + wiggle + across) * .10
    bend = curl + width * ruffle * abs(across)**1.7 * silhouette
    return center + side * breadth * across + normal * bend, normal


def blade(lamina, vessels, control, direction, width, twist, wiggle, finish, broad):
    rows, columns = (18, 7) if broad else (14, 5)

    def surface(t, across, offset=0):
        p, n = leaf_surface(control, direction, width, twist, wiggle, broad, t, across)
        return p + n * offset

    lamina.strip([[surface(i / rows, 2 * j / (columns - 1) - 1)
                   for j in range(columns)] for i in range(rows + 1)], finish)
    main_vein = [surface(.02 + .95 * i / 18, 0, .00035) for i in range(19)]
    tube(vessels, main_vein, .0014 if broad else .00056, .16, 1 if broad else 0)
    if broad:
        for index in range(9):
            t = .13 + .073 * index
            for side in (-1, 1):
                path = [surface(t + .13 * u, side * .88 * u, .00024)
                        for u in (0, .24, .50, .74, 1)]
                tube(vessels, path, .00049, .25, 2, sides=4)


def empty_at(name, asset_key, x, z, h, target):
    root = bpy.data.objects.new(name, None)
    root.empty_display_size = .08
    root.location = point(x, h, z)
    root["asset_id"] = asset_key
    target.objects.link(root)
    return root


def direction_at(angle, bias=0, side_scale=1):
    return Vector((math.cos(angle) + bias, math.sin(angle) * side_scale, 0)).normalized()


def border_tuft(root, index, finish_pool, vessel_finishes, target, rng):
    leaves, vessels = PlantMesh(), PlantMesh()
    # The two original anchors sit over stepping stones. The crown inclines
    # into the immediately adjacent soil while the editable pivot stays put.
    tuck = {
        6: Vector((.131, -.061, 0)),
        7: Vector((.056, -.132, 0)),
        8: Vector((.105, -.015, 0)),
    }
    crown = tuck.get(index, Vector())
    phase = rng.uniform(0, math.tau)
    for i in range(rng.randrange(18, 23)):
        outer = i % 5 != 0
        angle = phase + i * 2.399 + rng.uniform(-.20, .20)
        direction = direction_at(angle, 1.25, .52) if index in tuck else direction_at(angle)
        root_point = crown + direction * rng.uniform(.002, .024)
        length = rng.uniform(.17, .29) if outer else rng.uniform(.075, .16)
        height = rng.uniform(.20, .33) if outer else rng.uniform(.27, .38)
        if index in tuck:
            length *= .76
            height *= .88
        control = (
            root_point,
            root_point + .12 * length * direction + height * .52 * UP,
            root_point + .60 * length * direction + height * (1.22 if outer else 1) * UP,
            root_point + length * direction + height * (.74 if outer else 1) * UP,
        )
        blade(leaves, vessels, control, direction, rng.uniform(.007, .016),
              rng.uniform(-.62, .62), rng.uniform(0, math.tau),
              rng.choices(range(len(finish_pool)), weights=(5, 4, 2, 1))[0], False)
    leaves.make_object("Lâminas arqueadas da bordadura", finish_pool, root, target)
    vessels.make_object("Nervuras da bordadura", vessel_finishes, root, target)


def tropical_clump(root, index, finish_pool, vessel_finishes, target, rng):
    leaves, vessels = PlantMesh(), PlantMesh()
    phase = rng.uniform(0, math.tau)
    for i in range(19):
        emerging = i % 6 == 0
        direction = direction_at(phase + i * 2.399 + rng.uniform(-.28, .28), .65 if index == 2 else 0)
        foot = direction * rng.uniform(.005, .042)
        stem_height = rng.uniform(.26, .54) if not emerging else rng.uniform(.33, .57)
        reach = rng.uniform(.12, .24) * (.55 if emerging else 1)
        insertion = foot + reach * direction + stem_height * UP
        petiole = (foot, foot + .54 * stem_height * UP,
                   insertion - direction * reach * .31 - stem_height * .19 * UP, insertion)
        tube(vessels, [bezier(petiole, j / 9) for j in range(10)],
             rng.uniform(.0026, .0042), .42, 0, sides=6)

        blade_reach = rng.uniform(.14, .28) * (.51 if emerging else 1)
        rise = rng.uniform(.10, .25) * (1.18 if emerging else 1)
        control = (
            insertion,
            insertion + blade_reach * .25 * direction + rise * .70 * UP,
            insertion + blade_reach * .73 * direction + rise * 1.19 * UP,
            insertion + blade_reach * direction + rise * (.64 if emerging else .34) * UP,
        )
        width = rng.uniform(.046, .086) * (.60 if emerging else 1)
        finish = rng.choice((2, 3)) if emerging else rng.choice((0, 0, 1, 1, 2))
        blade(leaves, vessels, control, direction, width, rng.uniform(-.62, .70),
              rng.uniform(0, math.tau), finish, True)
    leaves.make_object("Folhas tropicais de limbo ondulado", finish_pool, root, target)
    vessels.make_object("Pecíolos e nervuras curvas", vessel_finishes, root, target)


def build_understory(target):
    bounds = json.loads((PROJECT / "src/architecture.json").read_text())["lightwell"]
    x1, x2, z1, z2 = (bounds[key] for key in ("x1", "x2", "z1", "z2"))
    cx, cz = (x1 + x2) / 2, (z1 + z2) / 2
    rng = random.Random(18451)

    border = [foliar_finish(f"Bordadura · {label}", tones, .53, .00048, .28, .05)
              for label, tones in (
                  ("verde profundo", ("304323", "566A38")),
                  ("verde natural", ("3C502C", "71834D")),
                  ("rebrota", ("516439", "879755")),
                  ("oliva nas pontas", ("525633", "838950")),
              )]
    broad = [foliar_finish(f"Folhagem tropical · {label}", tones, .44, .00042, .22, .10)
             for label, tones in (
                 ("folha madura", ("263D21", "4F6939")),
                 ("verde natural", ("344D2C", "657C43")),
                 ("folha jovem", ("475A30", "809449")),
                 ("rebrota translúcida", ("5A6C38", "94A65C")),
             )]
    vessels = [material(label, color, .58) for label, color in (
        ("Pecíolo verde e nervura da bordadura", "627646"),
        ("Costela de folha tropical", "87975A"),
        ("Nervuras laterais em oliva", "687E4A"),
    )]
    for index in range(14):
        angle = math.tau * index / 14
        x = cx + math.cos(angle) * (x2 - x1) * .35
        z = cz + math.sin(angle) * (z2 - z1) * .35
        root = empty_at(f"Bordadura {index + 1:02d}", f"winter-border-{index + 1:02d}", x, z, .25, target)
        border_tuft(root, index, border, vessels, target, rng)
    for index, (x, z) in enumerate(((x2 - .70, z1 + .70), (x2 - .70, z2 - .70), (x1 + .70, z2 - .70))):
        root = empty_at(f"Folhagem tropical {index + 1:02d}", f"winter-tropical-{index + 1:02d}", x, z, .26, target)
        tropical_clump(root, index, broad, vessels, target, rng)
