"""Model the existing ornamental tree for the winter garden review."""

import math
import random

import bpy
from mathutils import Quaternion, Vector

from review import linear_color, material, noise_finish, point


ORIGIN = (8.365, .26, 6.165)
UP = Vector((0, 0, 1))
LEAF_TONES = (
    "4c612e", "536c31", "3e552b", "5d7438", "496632", "46582c", "687d3a",
)
YOUNG_LEAF_TONES = ("778944", "8d9c50", "67843c")


class TreeMesh:
    def __init__(self):
        self.vertices = []
        self.faces = []
        self.uv = []
        self.colors = []

    def link(self, title, finish, root, target):
        mesh = bpy.data.meshes.new(title)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        mesh.materials.append(finish)
        for polygon in mesh.polygons:
            polygon.use_smooth = True
        if self.uv:
            uv = mesh.uv_layers.new(name="Folha")
            for loop in mesh.loops:
                uv.uv[loop.index].vector = self.uv[loop.vertex_index]
        if self.colors:
            colors = mesh.color_attributes.new(name="Tons das folhas", type="FLOAT_COLOR", domain="POINT")
            for color, tint in zip(colors.data, self.colors):
                color.color = tint
        obj = bpy.data.objects.new(title, mesh)
        target.objects.link(obj)
        obj.parent = root
        return obj


def leaf_finish():
    mat = material("Árvore · folha viva com nervuras e transmissão", "5a7137", .48, coat=.075)
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    shader = nodes.get("Principled BSDF")
    shader.inputs["Coat Roughness"].default_value = .32
    shader.inputs["Specular IOR Level"].default_value = .35

    coords = nodes.new("ShaderNodeTexCoord")
    colors = nodes.new("ShaderNodeVertexColor")
    colors.layer_name = "Tons das folhas"
    detail = nodes.new("ShaderNodeTexNoise")
    detail.inputs["Scale"].default_value = 68
    detail.inputs["Detail"].default_value = 2
    links.new(coords.outputs["UV"], detail.inputs["Vector"])

    variation = nodes.new("ShaderNodeMixRGB")
    variation.blend_type = "MULTIPLY"
    variation.inputs[0].default_value = .26
    links.new(colors.outputs["Color"], variation.inputs[1])
    links.new(detail.outputs["Fac"], variation.inputs[2])

    uv = nodes.new("ShaderNodeSeparateXYZ")
    links.new(coords.outputs["UV"], uv.inputs[0])
    center = nodes.new("ShaderNodeMath")
    center.operation = "PINGPONG"
    center.inputs[1].default_value = .5
    links.new(uv.outputs["X"], center.inputs[0])
    midrib = nodes.new("ShaderNodeMapRange")
    midrib.interpolation_type = "SMOOTHERSTEP"
    midrib.inputs["From Min"].default_value = .469
    midrib.inputs["From Max"].default_value = .498
    midrib.inputs["To Max"].default_value = .66
    links.new(center.outputs[0], midrib.inputs["Value"])

    phase = nodes.new("ShaderNodeMath")
    phase.operation = "MULTIPLY_ADD"
    phase.inputs[1].default_value = -3.6
    phase.inputs[2].default_value = 2.2
    links.new(center.outputs[0], phase.inputs[0])
    diagonal = nodes.new("ShaderNodeMath")
    diagonal.operation = "MULTIPLY_ADD"
    diagonal.inputs[1].default_value = 8.5
    links.new(uv.outputs["Y"], diagonal.inputs[0])
    links.new(phase.outputs[0], diagonal.inputs[2])
    ribs = nodes.new("ShaderNodeMath")
    ribs.operation = "PINGPONG"
    ribs.inputs[1].default_value = .5
    links.new(diagonal.outputs[0], ribs.inputs[0])
    fine = nodes.new("ShaderNodeMapRange")
    fine.interpolation_type = "SMOOTHERSTEP"
    fine.inputs["From Min"].default_value = .435
    fine.inputs["From Max"].default_value = .499
    fine.inputs["To Max"].default_value = .27
    links.new(ribs.outputs[0], fine.inputs["Value"])
    veins = nodes.new("ShaderNodeMath")
    veins.operation = "MAXIMUM"
    links.new(midrib.outputs["Result"], veins.inputs[0])
    links.new(fine.outputs["Result"], veins.inputs[1])

    lamina = nodes.new("ShaderNodeMixRGB")
    lamina.blend_type = "SCREEN"
    lamina.inputs[2].default_value = (*linear_color("748b49"), 1)
    links.new(veins.outputs[0], lamina.inputs[0])
    links.new(variation.outputs[0], lamina.inputs[1])
    links.new(lamina.outputs[0], shader.inputs["Base Color"])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = .18
    bump.inputs["Distance"].default_value = .0003
    links.new(detail.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])

    backlight = nodes.new("ShaderNodeBsdfTranslucent")
    links.new(lamina.outputs[0], backlight.inputs["Color"])
    mix = nodes.new("ShaderNodeMixShader")
    mix.inputs[0].default_value = .2
    links.new(shader.outputs[0], mix.inputs[1])
    links.new(backlight.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], nodes.get("Material Output").inputs["Surface"])
    return mat


def bezier(points, t):
    a, b, c, d = points
    u = 1 - t
    return a * u**3 + b * (3 * u*u*t) + c * (3 * u*t*t) + d * t**3


def stem(mesh, path, base, tip, edges, bark=False):
    start = len(mesh.vertices)
    previous_side = None
    for i, position in enumerate(path):
        tangent = (path[min(i + 1, len(path) - 1)] - path[max(0, i - 1)]).normalized()
        if previous_side is None:
            guide = UP if abs(tangent.z) < .9 else Vector((1, 0, 0))
            side = tangent.cross(guide).normalized()
        else:
            side = (previous_side - tangent * previous_side.dot(tangent)).normalized()
        normal = tangent.cross(side)
        previous_side = side
        t = i / (len(path) - 1)
        radius = base * (1 - t)**1.18 + tip * t
        if bark:
            radius *= 1 + .20 * math.exp(-t * 45)
        for edge in range(edges):
            angle = math.tau * edge / edges
            groove = (1 + .1*math.sin(3*angle+t*4) + .06*math.cos(7*angle-t*5)) if bark else 1
            offset = side * math.cos(angle) + normal * math.sin(angle)
            mesh.vertices.append(position + offset * (radius * groove))
    for i in range(len(path) - 1):
        a = start + i * edges
        b = a + edges
        for j in range(edges):
            k = (j + 1) % edges
            mesh.faces.append((a+j, a+k, b+k, b+j))
    mesh.faces.append(tuple(start+j for j in reversed(range(edges))))
    mesh.faces.append(tuple(start+(len(path)-1)*edges+j for j in range(edges)))


def leaf(mesh, base, direction, length, half_width, roll, phase, tint):
    start = len(mesh.vertices)
    lateral = UP.cross(direction).normalized()
    lateral.rotate(Quaternion(direction, roll))
    up = direction.cross(lateral)
    grid = (-1, -.45, 0, .45, 1)
    mesh.vertices.append(base)
    mesh.uv.append((.5, 0))
    for i in range(1, 8):
        t = i / 8
        profile = math.sin(math.pi * t)**.87 * (1.12 - .25*t)
        spine = base + direction * (length * t) + up * (length * (.078 * profile - .11*t*t))
        for u in grid:
            margin = 1 + .10*math.sin(15*t + phase + 2*u)
            fold = up * (half_width * profile * (.265*(1-abs(u)) + .15*t*u) +
                         half_width * .095 * u*u * math.sin(10*t + phase))
            mesh.vertices.append(spine + lateral * (u * half_width * profile * margin) + fold)
            mesh.uv.append(((u + 1) / 2, t))
    end = len(mesh.vertices)
    mesh.vertices.append(base + direction * length - up * (length * .11))
    mesh.uv.append((.5, 1))
    mesh.colors.extend([tint] * (end - start + 1))
    for j in range(4):
        mesh.faces.append((start, start+1+j, start+2+j))
        for i in range(6):
            a = start + 1 + 5*i + j
            mesh.faces.append((a, a+5, a+6, a+1))
        a = start + 31 + j
        mesh.faces.append((a, end, a+1))


def curved_axis(base, direction, extent, rise, side, drift):
    return (base, base + direction * (.28*extent) + UP * (.42*rise),
            base + direction * (.67*extent) + UP * (.88*rise) + side * (.5*drift),
            base + direction * extent + UP * rise + side * drift)


def foliage_shoot(woody, leaves, controls, rng, count, length_scale):
    stem(woody, [bezier(controls, i/7) for i in range(8)], .00195, .00043, 5)
    axis = controls[-1] - controls[0]
    axis.z = 0
    axis.normalize()
    side = UP.cross(axis)
    for i in range(count):
        t = .17 + .81*(i+rng.uniform(.13, .87))/count
        node = bezier(controls, t)
        outward = side * (-1 if i % 2 else 1)
        direction = (axis*rng.uniform(.26, .90) + outward*rng.uniform(.58, 1.0)
                     + UP*rng.uniform(-.78, .53)).normalized()
        petiole_end = node + direction * rng.uniform(.005, .011)
        stem(woody, (node, petiole_end), .00065, .00034, 4)
        emerging = t > .79 and rng.random() < .53
        shade = rng.choice(YOUNG_LEAF_TONES if emerging else LEAF_TONES)
        tint = (*linear_color(shade), 1)
        length = rng.uniform(.043, .088) * length_scale * (.76 if emerging else 1)
        leaf(leaves, petiole_end, direction, length, length*rng.uniform(.16, .235),
             rng.uniform(-1.08, 1.08), rng.uniform(0, math.tau), tint)


def build_tree(target):
    root = bpy.data.objects.new("Árvore central do jardim de inverno", None)
    root.location = point(*ORIGIN)
    root.empty_display_size = .09
    root["asset_id"] = "winter-garden-tree"
    target.objects.link(root)
    woody, leaves = TreeMesh(), TreeMesh()
    rng = random.Random(8821)
    trunk = tuple(Vector(xyz) for xyz in ((0, 0, 0), (-.096, .018, .40),
                                          (.078, -.038, 1.09), (.019, .042, 1.50)))
    stem(woody, [bezier(trunk, i/31) for i in range(32)], .025, .002, 14, bark=True)
    for i in range(5):
        angle = i * 2.399
        outward = Vector((math.cos(angle), math.sin(angle), 0))
        stem(woody, [UP*.038 + outward*.011, UP*.013 + outward*.030, outward*.066],
             .010, .0017, 7)

    branches = ((.40, .33, .62), (.455, .31, .64), (.51, .38, .62),
                (.563, .37, .58), (.618, .36, .59), (.683, .31, .49),
                (.743, .275, .36), (.815, .23, .25), (.875, .17, .20))
    for index, (height, extent, rise) in enumerate(branches):
        a = .56 + index*2.399 + rng.uniform(-.23, .22)
        axis = Vector((math.cos(a), math.sin(a), 0))
        side = UP.cross(axis)
        branch = curved_axis(bezier(trunk, height), axis, extent, rise, side, rng.uniform(-.07, .07))
        stem(woody, [bezier(branch, i/14) for i in range(15)], .011 - .00077*index, .0009, 8)
        for stagger in range(6):
            t = .37 + .59 * (stagger + rng.uniform(.1, .9))/6
            base = bezier(branch, t)
            left = -1 if stagger % 2 else 1
            twig_axis = (axis*rng.uniform(.25, .65) + side*left*rng.uniform(.66, 1.1)).normalized()
            twig = curved_axis(base, twig_axis, rng.uniform(.094, .152), rng.uniform(.056, .144),
                               UP.cross(twig_axis), rng.uniform(-.034, .031))
            foliage_shoot(woody, leaves, twig, rng, rng.randrange(6, 10), 1)
            split_spot = bezier(twig, rng.uniform(.38, .53))
            split_axis = (twig_axis + axis*.9 - side*left*.34).normalized()
            extension = curved_axis(split_spot, split_axis, rng.uniform(.061, .116), rng.uniform(.034, .09),
                                    UP.cross(split_axis), rng.uniform(-.020, .020))
            foliage_shoot(woody, leaves, extension, rng, rng.randrange(4, 7), .93)

    for index in range(5):
        a = .91 + index*2.399
        axis = Vector((math.cos(a), math.sin(a), 0))
        twig = curved_axis(bezier(trunk, .865 + .028*index), axis, rng.uniform(.078, .15),
                           rng.uniform(.068, .136), UP.cross(axis), rng.uniform(-.026, .028))
        foliage_shoot(woody, leaves, twig, rng, rng.randrange(5, 8), .94)

    bark = noise_finish("Árvore · casca estriada e ramos lignificados", "3b3125", "7a6550", .81,
                        45, .00155, stretch=(3.0, 3.0, .30))
    woody.link("Tronco, ramagem e pecíolos", bark, root, target)
    leaves.link("Copa · folhas lanceoladas", leaf_finish(), root, target)
    return root
