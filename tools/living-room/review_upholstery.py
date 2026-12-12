"""Detailed upholstery for the editable Blender review, in meters."""

import math

import bpy
from mathutils import Vector

from collection import point, signed_power

TAU = math.tau


def _rgb(value):
    channels = [int(value[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4 for c in channels)


def _plain(name, color, roughness, metallic=0):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*_rgb(color), 1)
    material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = material.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    return material


def _skin(name, colors, roughness, leather=False):
    material = _plain(name, colors[1], roughness)
    tree = material.node_tree
    shader = tree.nodes["Principled BSDF"]
    shader.inputs["Sheen Weight"].default_value = .05 if leather else .26
    shader.inputs["Sheen Roughness"].default_value = .72
    shader.inputs["Coat Weight"].default_value = .20 if leather else .0
    shader.inputs["Coat Roughness"].default_value = .36

    def node(kind, label, x, y):
        result = tree.nodes.new(kind)
        result.label = label
        result.location = (x, y)
        return result

    coord = node("ShaderNodeTexCoord", "Use meters in each upholstered part", -850, 190)
    spread = node("ShaderNodeTexNoise", "Natural shifts in dye", -625, 380)
    spread.inputs["Scale"].default_value = 9 if leather else 28
    spread.inputs["Detail"].default_value = 4
    tree.links.new(coord.outputs["Object"], spread.inputs["Vector"])
    tint = node("ShaderNodeValToRGB", "Palette", -380, 430)
    tint.color_ramp.elements[0].position = .16
    tint.color_ramp.elements[0].color = (*_rgb(colors[0]), 1)
    tint.color_ramp.elements[1].position = .86
    tint.color_ramp.elements[1].color = (*_rgb(colors[2]), 1)
    tint.color_ramp.elements.new(.5).color = (*_rgb(colors[1]), 1)
    tree.links.new(spread.outputs["Fac"], tint.inputs["Fac"])

    grain_coords = node("ShaderNodeVectorMath", "Direction of the yarn", -600, -100)
    grain_coords.operation = "MULTIPLY"
    grain_coords.inputs[1].default_value = (1, 1, 1) if leather else (1.9, .85, 1.15)
    tree.links.new(coord.outputs["Object"], grain_coords.inputs[0])

    grain = node("ShaderNodeTexVoronoi", "Pebbled hide" if leather else "Irregular yarn loops", -380, -130)
    grain.feature = "DISTANCE_TO_EDGE"
    grain.inputs["Scale"].default_value = 510 if leather else 360
    tree.links.new(grain_coords.outputs["Vector"], grain.inputs["Vector"])

    fine = node("ShaderNodeTexNoise", "Fine pores" if leather else "Fine fiber relief", -390, -440)
    fine.inputs["Scale"].default_value = 1320
    fine.inputs["Detail"].default_value = 2
    tree.links.new(coord.outputs["Object"], fine.inputs["Vector"])
    detail = node("ShaderNodeMixRGB", "Blend grain and fine relief", -130, -135)
    detail.blend_type = "MIX"
    detail.inputs[0].default_value = .25 if leather else .44
    tree.links.new(grain.outputs["Distance"], detail.inputs[1])
    tree.links.new(fine.outputs["Fac"], detail.inputs[2])

    micro_tone = node("ShaderNodeMapRange", "Variation between individual fibers", -120, 150)
    micro_tone.inputs["To Min"].default_value = .78 if leather else .71
    micro_tone.inputs["To Max"].default_value = 1.10
    tree.links.new(detail.outputs[0], micro_tone.inputs["Value"])
    fiber_color = node("ShaderNodeMixRGB", "Dye on the fibers", 115, 315)
    fiber_color.blend_type = "MULTIPLY"
    fiber_color.inputs[0].default_value = .45 if leather else .68
    tree.links.new(tint.outputs["Color"], fiber_color.inputs[1])
    tree.links.new(micro_tone.outputs["Result"], fiber_color.inputs[2])
    tree.links.new(fiber_color.outputs[0], shader.inputs["Base Color"])

    bump = node("ShaderNodeBump", "Submillimeter surface relief", 105, -115)
    bump.inputs["Strength"].default_value = .37 if leather else .48
    bump.inputs["Distance"].default_value = .00063 if leather else .00082
    tree.links.new(detail.outputs[0], bump.inputs["Height"])
    tree.links.new(bump.outputs["Normal"], shader.inputs["Normal"])

    rough = node("ShaderNodeMapRange", "Slight roughness variation", -120, -400)
    rough.inputs["To Min"].default_value = roughness - .085
    rough.inputs["To Max"].default_value = roughness + .085
    tree.links.new(spread.outputs["Fac"], rough.inputs["Value"])
    tree.links.new(rough.outputs["Result"], shader.inputs["Roughness"])
    shader.location = (395, 245)
    tree.nodes["Material Output"].location = (730, 245)
    return material


def _materials(item):
    if "review_linen" in item.m:
        return
    item.m.update({
        "review_linen": _skin("Estofados · linho cru de trama irregular", ("BBAF98", "DED1B8", "ECE2CC"), .79),
        "review_flax": _skin("Estofados · linho lavado areia", ("A79276", "C1AF91", "D3C4AB"), .87),
        "review_olive": _skin("Estofados · trama de lã oliva", ("55543D", "737152", "858569"), .86),
        "review_throw": _skin("Manta · lã e linho café com leite", ("92755E", "B29677", "CBAD8B"), .84),
        "review_welt": _plain("Cordão · linho cru", "C8B99D", .84),
        "review_thread": _plain("Linha · algodão cru", "E4D6BA", .81),
        "review_throw_thread": _plain("Franjas · fios de lã mesclados", "CEAE8E", .90),
        "review_leather": _skin("Poltronas · couro conhaque", ("542716", "85482A", "A46641"), .42, leather=True),
        "review_leather_inner": _skin("Poltronas · couro conhaque amaciado", ("6B361E", "985934", "B37951"), .46, leather=True),
        "review_leather_welt": _plain("Cordão · couro conhaque escuro", "613418", .56),
        "review_saddle_thread": _plain("Linha · costura sela", "AC7750", .72),
        "review_base": _plain("Bases · bronze escurecido", "37332D", .40, .63),
        "review_foot": _plain("Sapatas · borracha grafite", "24231F", .87),
    })


class SoftForm:
    """Continuous box cushion with physical wrinkles and a loaded center."""

    def __init__(self, center, dimensions, *, profile=.32, tilt=0, roll=0, sag=0, wrinkles=.004, phase=0):
        self.center = center
        self.width, self.height, self.depth = dimensions
        self.profile, self.tilt, self.roll = profile, tilt, roll
        self.sag, self.wrinkles, self.phase = sag, wrinkles, phase

    def sample(self, angle, elevation, allowance=0):
        q = max(.00003, math.cos(elevation))
        weight = q ** self.profile
        irregularity = .004 * math.sin(3 * angle + self.phase) + .003 * math.cos(7 * angle - self.phase)
        folds = self.wrinkles * (math.sin(14 * angle + 8 * elevation + self.phase)
                                + .38 * math.sin(27 * angle + 14 * elevation))
        folds *= math.exp(-5.5 * elevation * elevation) * (.38 + .62 * math.sin(2 * angle) ** 6)
        width = (self.width / 2 + allowance + folds) * (1 + irregularity)
        depth = (self.depth / 2 + allowance + folds) * (1 - irregularity)
        x = width * weight * signed_power(math.cos(angle), self.profile)
        z = depth * weight * signed_power(math.sin(angle), self.profile)
        sin_el = math.sin(elevation)
        y = (self.height / 2 + allowance) * signed_power(sin_el, .61)
        y -= self.sag * max(0, sin_el) ** 2.4
        y += self.wrinkles * .61 * q * math.sin(3 * angle + 1.5 * elevation + self.phase)
        sin_r, cos_r = math.sin(self.roll), math.cos(self.roll)
        x, y = x * cos_r - y * sin_r, x * sin_r + y * cos_r
        sin_t, cos_t = math.sin(self.tilt), math.cos(self.tilt)
        cx, cy, cz = self.center
        return cx + x, cy + y * cos_t - z * sin_t, cz + z * cos_t + y * sin_t

    def mesh(self, item, name, surface, steps=72, rows=35):
        rings = [[self.sample(TAU * column / steps, -1.567 + 3.134 * row / (rows - 1))
                  for column in range(steps)] for row in range(rows)]
        return item.ring_mesh(name, rings, surface)

    def path(self, elevation, allowance=0, steps=132):
        return [self.sample(TAU * i / steps, elevation, allowance) for i in range(steps)]


def _threads(item, name, paths, material, radius, cyclic=False):
    """Build many small thread segments in a single independently editable object."""
    data = bpy.data.curves.new(name, "CURVE")
    data.dimensions = "3D"
    data.bevel_depth = radius
    data.bevel_resolution = 2
    data.use_fill_caps = True
    data.materials.append(item.m[material])
    for path in paths:
        spline = data.splines.new("POLY")
        spline.points.add(len(path) - 1)
        spline.use_cyclic_u = cyclic
        for control, p in zip(spline.points, path):
            control.co = (*point(*p), 1)
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = item.root
    return obj


def _stitches(item, name, path, material, *, spacing=.008, radius=.00065, cyclic=True):
    points = [Vector(p) for p in path]
    if cyclic:
        points.append(points[0])
    parts = [(a, b, (b - a).length) for a, b in zip(points, points[1:])]
    length = sum(p[2] for p in parts)
    count = max(1, math.floor(length / spacing))
    step = length / count
    index = 0
    passed = 0
    segments = []
    for i in range(count):
        at = (i + .25) * step
        while index < len(parts) - 1 and passed + parts[index][2] < at:
            passed += parts[index][2]
            index += 1
        a, b, extent = parts[index]
        if extent > .0005:
            start = a.lerp(b, (at - passed) / extent)
            finish = a.lerp(b, min(1, (at - passed + step * .46) / extent))
            if (finish - start).length > radius:
                segments.append([start, finish])
    if segments:
        _threads(item, name, segments, material, radius)


def _tailored(item, name, center, dims, material, *, profile=.32, tilt=0, roll=0, sag=0, wrinkles=.004,
              phase=0, piping=None, thread=None):
    form = SoftForm(center, dims, profile=profile, tilt=tilt, roll=roll, sag=sag, wrinkles=wrinkles, phase=phase)
    form.mesh(item, name, material)
    if piping:
        _threads(item, name + " · cordão embutido", [form.path(0, .0006)], piping, .0024, cyclic=True)
    if thread:
        _stitches(item, name + " · pesponto", form.path(.18, .00095), thread)
    return form


def _throw(item, w, d):
    rows, cols = 55, 43
    start_z, end_z = -.065 * d, -.491 * d

    def drape(u, t):
        edge = .73
        shape = math.sin(math.pi * u)
        wave = math.sin(TAU * (3.7 * u + .55 * t)) * .009 + math.sin(TAU * (1.8 * u - .28 * t)) * .010
        ease = max(0, (t - edge) / (1 - edge))
        x = -w * .284 + (u - .5) * (.334 + .024 * t) - .028 * t + .012 * math.sin(t * TAU + u * 1.8)
        y = .480 + wave + .016 * shape - .205 * ease ** 1.37
        z = start_z + (end_z - start_z) * min(t / edge, 1) - .008 * ease
        z += (.0014 + .0055 * max(0, 1 - t / edge)) * math.sin(u * 2 * TAU)
        return x, y, z

    coords = [drape(u / (cols - 1), t / (rows - 1)) for t in range(rows) for u in range(cols)]
    faces = [(i, i + 1, i + 1 + cols, i + cols)
             for row in range(rows - 1) for column in range(cols - 1)
             for i in [row * cols + column]]
    cloth = item.mesh("Manta · dobras sobre a chaise", coords, faces, "review_throw", closed=False)
    thickness = cloth.modifiers.new("Espessura da trama", "SOLIDIFY")
    thickness.thickness = .0023
    hems = [[drape(u / 80, t) for u in range(81)] for t in (.017, .979)]
    hems += [[drape(u, t / 80) for t in range(81)] for u in (.014, .986)]
    _threads(item, "Manta · barras e bainhas", hems, "review_throw_thread", .00115)

    fringe = []
    for i in range(57):
        u = (i + .5) / 57
        x, y, z = drape(u, 1)
        length = .015 + .009 * (.5 + .5 * math.sin(2.67 * i))
        twist = .0032 * math.sin(i * 3.4)
        fringe.append([(x, y, z), (x + twist * .55, y - length * .43, z - .0018),
                       (x + twist, y - length, z + .0011)])
    _threads(item, "Manta · franjas soltas", fringe, "review_throw_thread", .0009)


def build_sofa(item, w, d, h):
    _materials(item)
    linen, welt, thread = "review_linen", "review_welt", "review_thread"
    _tailored(item, "Sofá · base estofada", (0, .216, .052), (w * .986, .230, d * .719), linen,
              profile=.20, wrinkles=.0015, piping=welt)
    _tailored(item, "Chaise · módulo estofado", (-w * .297, .212, -.313 * d),
              (w * .351, .226, d * .334), linen, profile=.24, wrinkles=.0017, piping=welt)
    for x in (-w * .411, w * .411):
        for z in (-d * .204, d * .352):
            item.leg("Sofá · pé recuado", (x, .005, z), (x, .126, z), .023, .029, "review_base")
    item.leg("Chaise · apoio frontal", (-w * .336, .005, -.432 * d),
             (-w * .336, .130, -.421 * d), .022, .028, "review_base")

    _tailored(item, "Sofá · encosto estrutural", (0, h * .586, d * .365),
              (w * .963, h * .705, d * .204), linen, profile=.25, tilt=.12, wrinkles=.0024)
    for side in (-1, 1):
        depth = d * (.704 if side == -1 else .676)
        _tailored(item, "Braço esquerdo" if side == -1 else "Braço direito",
                  (side * w * .456, .419, d * .021), (w * .085, .361, depth), linen,
                  profile=.32, wrinkles=.0045, phase=side * .47, piping=welt)

    for i in range(3):
        x = (i - 1) * w * .286
        seat_name = ("Chaise · almofada", "Assento central", "Assento direito")[i]
        dep = d * (.786 if i == 0 else .554)
        seat_z = -d * (.087 if i == 0 else -.026)
        _tailored(item, seat_name, (x, .390, seat_z), (w * .276, .183, dep), linen,
                  profile=.30, sag=.013 + .002 * i, wrinkles=.0036, phase=i * 1.28,
                  piping=welt, thread=thread)
        _tailored(item, "Encosto solto " + str(i + 1), (x, h * .764, d * .299),
                  (w * .280, h * .408, d * .159), linen, profile=.39, tilt=.17 + .019 * i,
                  wrinkles=.0051, phase=2.4 * i, piping=welt, thread=thread)

    _tailored(item, "Almofada decorativa · areia", (-w * .237, .621, .095), (.359, .326, .163),
              "review_flax", profile=.55, tilt=.34, roll=.19, wrinkles=.0052, phase=1.25,
              piping=welt, thread=thread)
    _tailored(item, "Almofada lombar · oliva", (w * .291, .584, .051), (.425, .241, .156),
              "review_olive", profile=.43, tilt=.27, roll=-.11, wrinkles=.0045, phase=2.54)
    _throw(item, w, d)


def build_armchair(item, w, d, h):
    _materials(item)
    leather = "review_leather"
    soft_leather, welt, thread = "review_leather_inner", "review_leather_welt", "review_saddle_thread"

    for axis in range(4):
        a = TAU * axis / 4 + TAU / 8
        x, z = math.cos(a), math.sin(a)
        item.leg("Poltrona · raio da base", (w * .326 * x, .028, d * .326 * z),
                 (w * .097 * x, .096, d * .097 * z), .015, .023, "review_base")
        item.lathe("Poltrona · sapata", w * .326 * x, d * .326 * z,
                   [(0, .018), (.004, .020), (.012, .017)], "review_foot", segments=24)
    item.lathe("Poltrona · cubo de giro e colar", 0, 0,
               [(.051, .056), (.064, .064), (.099, .064), (.118, .052), (.166, .061)], "review_base")

    _tailored(item, "Poltrona · concha inferior", (0, .250, .021), (w * .867, .236, d * .892),
              leather, profile=.56, wrinkles=.0035, phase=1.0, piping=welt)

    cols, rows = 92, 40

    def shell(angle, b, allowance=0):
        back = max(0, (math.cos(angle) + .36) / 1.36) ** 2.1
        arm = .5 + .5 * math.cos(2.2 * angle)
        r = .042 + .010 * (1 - back) + allowance
        rib = .0025 * math.sin(13 * angle + 3.5 * b) * (.35 + .65 * math.sin(b) ** 2)
        height = h * (.568 + .165 * back)
        height += (h * (.116 + .112 * back + .019 * arm) + allowance) * math.sin(b)
        scale = (r + rib) * math.cos(b)
        x = (w * .409 + scale) * math.sin(angle)
        z = -.006 + (d * .406 + scale) * math.cos(angle)
        return x, height + rib, z

    angles = [-2.23 + 4.46 * col / (cols - 1) for col in range(cols)]
    coords = [shell(a, TAU * row / rows) for row in range(rows) for a in angles]
    faces = []
    for row in range(rows):
        next_row = (row + 1) % rows
        for col in range(cols - 1):
            i = row * cols + col
            j = next_row * cols + col
            faces.append((i, i + 1, j + 1, j))
    faces.extend([tuple(row * cols for row in range(rows)),
                  tuple((row + 1) * cols - 1 for row in range(rows))])
    item.mesh("Poltrona · braços e encosto orgânicos", coords, faces, leather)

    outline_angles = [-2.23 + 4.46 * i / 220 for i in range(221)]
    contour = [shell(a, .78, .0011) for a in outline_angles]
    _threads(item, "Poltrona · debrum de couro", [contour], welt, .0026)
    _stitches(item, "Poltrona · linha dupla no encosto",
              [shell(a, .91, .0014) for a in outline_angles], thread, spacing=.006, cyclic=False)
    _stitches(item, "Poltrona · costura nos braços",
              [shell(a, .63, .0014) for a in outline_angles], thread, spacing=.006, cyclic=False)
    for i, side in enumerate((-1, 1)):
        path = [shell(side * 2.22, TAU * k / 100, .00075) for k in range(100)]
        _threads(item, "Poltrona · costura de ponta " + str(i + 1), [path], welt, .0018, cyclic=True)

    _tailored(item, "Poltrona · almofada lombar solta", (0, .574, .175), (w * .733, .256, .145),
              soft_leather, profile=.48, tilt=.28, sag=.007, wrinkles=.0042, phase=1.38,
              piping=welt, thread=thread)
    _tailored(item, "Poltrona · assento com concavidade", (0, .370, -.051), (w * .752, .142, d * .761),
              soft_leather, profile=.43, sag=.013, wrinkles=.0041, phase=2.8,
              piping=welt, thread=thread)
