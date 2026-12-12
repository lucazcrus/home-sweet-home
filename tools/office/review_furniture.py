"""Refine the two workstations and their task chairs in the office review."""

import math
from pathlib import Path
import sys

import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "living-room"))
from collection import Item, pbr, point, signed_power
from model import block


TAU = math.tau
DESK_KEYS = ("office-desk", "office-chair", "office-chair-b")


def linear(hex_color):
    channels = [int(hex_color[n:n + 2], 16) / 255 for n in (0, 2, 4)]
    return tuple(c / 12.92 if c < .04045 else ((c + .055) / 1.055) ** 2.4 for c in channels)


def oak_finish(name, shadows, body, pale, relief=.00028):
    mat = pbr(name, linear(body), .47, coat=.17)
    tree = mat.node_tree
    nodes, links = tree.nodes, tree.links
    bsdf = nodes.get("Principled BSDF")
    uv = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeVectorMath")
    mapping.operation = "MULTIPLY"
    mapping.inputs[1].default_value = (22, .35, 1)
    links.new(uv.outputs["UV"], mapping.inputs[0])
    fibre = nodes.new("ShaderNodeTexNoise")
    fibre.inputs["Scale"].default_value = 5.1
    fibre.inputs["Detail"].default_value = 3.5
    fibre.inputs["Distortion"].default_value = .34
    links.new(mapping.outputs["Vector"], fibre.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    start, end = ramp.color_ramp.elements
    start.position, start.color = .20, (*linear(shadows), 1)
    end.position, end.color = .82, (*linear(pale), 1)
    ramp.color_ramp.elements.new(.53).color = (*linear(body), 1)
    links.new(fibre.outputs["Fac"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = .31
    bump.inputs["Distance"].default_value = relief
    links.new(fibre.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    for node, xy in zip((uv, mapping, fibre, ramp, bump, bsdf),
                        ((-730, 150), (-540, 150), (-320, 150), (-90, 220), (-80, -30), (200, 160))):
        node.location = xy
    return mat


def finishes():
    maps = {}
    shades = {
        "porcelain": ("Carcaça de nylon · marfim fosco", "d6d2c6", .46),
        "graphite": ("Carcaça de nylon · grafite fosco", "363b3b", .49),
        "rubber": ("Borracha dos rodízios e bases", "202423", .88),
        "black": ("Carcaça dos periféricos · antracite", "272b2d", .40),
        "key-light": ("Tecla clara moldada", "eeece4", .63),
        "key-dark": ("Tecla grafite moldada", "434849", .63),
        "legend-light": ("Gravação clara nas teclas", "cacccc", .65),
        "legend-dark": ("Gravação escura nas teclas", "515655", .65),
        "light-fibre": ("Monofilamento técnico · cru", "b3b0a5", .62),
        "light-cross": ("Fio transversal · areia", "a4a197", .67),
        "dark-fibre": ("Monofilamento técnico · carvão", "555c5d", .61),
        "dark-cross": ("Fio transversal · grafite", "3e4344", .66),
        "welting-light": ("Vivo do estofado · palha", "8d8174", .79),
        "welting-dark": ("Vivo do estofado · carvão", "343839", .81),
    }
    result = {key: pbr(name, linear(color), roughness) for key, (name, color, roughness) in shades.items()}
    result.update({
        "oak": oak_finish("Carvalho oleado · tampo e gavetas", "9e7955", "b68962", "ceaa83"),
        "edge": oak_finish("Carvalho · lâmina da borda", "8a6444", "a47953", "c09870", .00018),
        "shell-light": pbr("Alumínio microjateado · claro", linear("cbd0d0"), .33, metal=.79, coat=.16),
        "shell-dark": pbr("Alumínio anodizado · grafite", linear("454c4e"), .36, metal=.77, coat=.14),
        "screen": pbr("Vidro óptico · camada antirreflexo", linear("171d23"), .27, metal=.08, coat=.52),
        "steel": pbr("Cromo acetinado · ferragens", linear("bac0c2"), .31, metal=.89),
        "indicator": pbr("Indicador discreto · verde frio", linear("9cd9bf"), .49, emission=.35),
        "upholstery-light": pbr("Linho técnico · areia", linear("a99480"), .83,
                                family="linen", common=maps, variation=.15, strength=.48, sheen=.26),
        "upholstery-dark": pbr("Linho técnico · grafite quente", linear("505353"), .86,
                               family="linen", common=maps, variation=.16, strength=.47, sheen=.25),
    })
    return result


def tubing(item, name, paths, material, radius, sides=2):
    shape = bpy.data.curves.new(name, "CURVE")
    shape.dimensions = "3D"
    shape.resolution_u = 1
    shape.bevel_depth = radius
    shape.bevel_resolution = sides
    for path, closed in paths:
        spline = shape.splines.new("POLY")
        spline.points.add(len(path) - 1)
        for member, position in zip(spline.points, path):
            member.co = (*point(*position), 1)
        spline.use_cyclic_u = closed
    obj = bpy.data.objects.new(name, shape)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = item.root
    shape.materials.append(item.m[material])
    return obj


def metal_axle(item, name, center, direction, profile, material, segments=30):
    center, direction = Vector(center), Vector(direction).normalized()
    upright = direction.cross(Vector((0, 1, 0))).normalized()
    side = direction.cross(upright).normalized()
    rings = [
        [tuple(center + direction * axis
               + radius * (upright * math.cos(TAU * i / segments) + side * math.sin(TAU * i / segments)))
         for i in range(segments)]
        for axis, radius in profile
    ]
    return item.ring_mesh(name, rings, material)


def engrave(item, caption, x, y, z, material, size):
    text = bpy.data.curves.new("Legenda de tecla", "FONT")
    text.body = caption
    text.align_x, text.align_y = "CENTER", "CENTER"
    text.size, text.resolution_u = size, 3
    text.materials.append(item.m[material])
    obj = bpy.data.objects.new("Legenda · " + caption, text)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = item.root
    obj.location = point(x, y, z)
    obj.rotation_euler.z = -math.pi / 2


def desktop_uv(obj, rail=False):
    mesh = obj.data
    uv = mesh.uv_layers.active
    for face in mesh.polygons:
        normal = face.normal
        up = abs(normal.z) > .75
        longitudinal = abs(normal.x) > .75
        if not rail:
            face.material_index = 0 if up else 1
        for index in face.loop_indices:
            co = mesh.vertices[mesh.loops[index].vertex_index].co
            u, v = (co.x, co.y) if up else (co.z, co.y if longitudinal else co.x)
            if rail and not up:
                u, v = co.z, co.x
            uv.data[index].uv = (u / .625, v / .625)


def monitor(item, z, light):
    height = .76
    aluminum = "shell-light" if light else "shell-dark"
    x = .488
    block(item, "Pé chanfrado de alumínio", .438, height + .011, z, .225, .022, .258, aluminum, .007)
    block(item, "Apoio em borracha sob o monitor", .437, height + .003, z, .205, .006, .237, "rubber", .002)
    item.leg("Haste curva de alumínio", (.450, height + .021, z),
             (x + .029, height + .252, z), .020, .016, aluminum)
    block(item, "Articulação de inclinação", x + .022, height + .30, z, .046, .092, .082, aluminum, .012)
    block(item, "Carcaça traseira usinada do monitor", x + .009, height + .344, z,
          .029, .375, .602, aluminum, .012)
    block(item, "Friso de vedação do vidro", x - .010, height + .344, z,
          .012, .367, .591, "black", .007)
    bezel = aluminum if light else "black"
    block(item, "Moldura frontal do monitor", x - .015, height + .344, z,
          .008, .358, .588, bezel, .005)
    block(item, "Vidro antirreflexo do monitor", x - .021, height + (.353 if light else .348), z,
          .004, .324 if light else .337, .557 if light else .567, "screen", .0018)
    block(item, "LED de repouso", x - .020, height + .176, z + .257,
          .003, .003, .011, "indicator", .001)
    for offset in (-.069, -.046, -.023, 0, .023, .046, .069):
        block(item, "Ranhura de ventilação traseira", x + .024, height + .469, z + offset,
              .0025, .004, .013, "black", .001)
    for offset in (-.033, -.016, .001):
        block(item, "Porta de conexão traseira", x + .025, height + .188, z + offset,
              .003, .006, .013, "black", .001)
    tubing(item, "Cabo de sinal com alívio de tração", [
        ([(x + .025, height + .19, z - .034),
          (x + .055, height + .164, z - .039),
          (x + .056, height + .068, z - .049),
          (x + .029, height + .008, z - .081),
          (x + .078, height + .008, z - .108),
          (x + .115, height + .009, z - .107)], False)], "rubber", .0027)
    item.lathe("Passa-cabo embutido", x + .116, z - .108,
               [(height + .001, .012), (height + .0025, .014), (height + .003, .011),
                (height + .001, .008)], "black", 32)


def keyboard(item, z, light):
    height = .76
    cap = "key-light" if light else "key-dark"
    legend = "legend-dark" if light else "legend-light"
    case = "shell-light" if light else "black"
    block(item, "Chassi baixo do teclado", .183, height + .009, z, .170, .016, .378, case, .006)
    block(item, "Placa escura sob as teclas", .183, height + .017, z, .162, .004, .368, "black", .0015)
    rows = (
        tuple((symbol, 1) for symbol in "1234567890-+") + (("⌫", 1.48),),
        (("Tab", 1.28),) + tuple((symbol, 1) for symbol in "QWERTYUIOP[]"),
        (("Caps", 1.52),) + tuple((symbol, 1) for symbol in "ASDFGHJKLÇ") + (("↵", 1.78),),
        (("⇧", 1.85),) + tuple((symbol, 1) for symbol in "ZXCVBNM,.;") + (("⇧", 1.65),),
        (("Ctrl", 1.25), ("Fn", 1.16), ("Alt", 1.22), ("", 4.70),
         ("Alt", 1.22), ("←", 1.05), ("↓", 1.05), ("→", 1.05)),
    )
    for row, keys in enumerate(rows):
        cursor = z - .180
        pitch = .360 / sum(width for _, width in keys)
        x = .240 - row * .028
        for symbol, width in keys:
            step = width * pitch
            center = cursor + step / 2
            block(item, "Tecla com cantos moldados", x, height + .027, center,
                  .024, .013, step - .004, cap, .003)
            if symbol:
                engrave(item, symbol, x, height + .0337, center, legend, .0065 if len(symbol) == 1 else .0043)
            cursor += step

    mx, mz = .147, z + .259
    mouse = item.cushion("Carcaça superior ergonômica do mouse", (mx, height + .023, mz),
                         (.106, .044, .068), cap, p=.56)
    for vertex in mouse.data.vertices:
        front = max(0, (vertex.co.x - mx) / .053)
        vertex.co.z -= .008 * front * max(0, (vertex.co.z - height) / .047)
    item.cushion("Borda inferior do mouse", (mx, height + .008, mz), (.103, .013, .066), "black", p=.54)
    tubing(item, "Junta dos botões do mouse", [
        ([(mx + .015, height + .038, mz), (mx -.027, height + .035, mz),
          (mx -.044, height + .027, mz)], False)], "rubber", .00065)
    metal_axle(item, "Roda emborrachada do mouse", (mx -.023, height + .034, mz), (0, 0, 1),
               [(-.004, .005), (-.0035, .0065), (.0035, .0065), (.004, .005)], "rubber", 20)


def update_desk(root, materials):
    item = Item(root.name, materials, root=root)
    for obj in list(root.children):
        if obj.name.startswith(("Flat machined monitor", "Display riser", "Thin display", "Anti-glare",
                                "Monitor status", "Low-profile keyboard", "Separate keyboard", "Ergonomic optical")):
            bpy.data.objects.remove(obj, do_unlink=True)
            continue
        if obj.name.startswith("One continuous"):
            obj.name = "Tampo contínuo em L · carvalho e borda boleada"
            obj.data.materials.clear()
            obj.data.materials.append(materials["oak"])
            obj.data.materials.append(materials["edge"])
            desktop_uv(obj)
        elif obj.name.startswith(("Recessed oak drawer", "Separate oak drawer")):
            obj.data.materials[0] = materials["oak"]
            desktop_uv(obj, rail=True)
        elif obj.name.startswith("Satin recessed drawer pull"):
            obj.data.materials[0] = materials["shell-dark"]
        elif obj.name.startswith("Powder-coated steel desk leg"):
            obj.data.materials[0] = materials["graphite"]
    for z, light in ((-.05, True), (.75, False)):
        monitor(item, z, light)
        keyboard(item, z, light)


def chair_base(item, frame):
    item.lathe("Pistão de altura · aço cromado", 0, 0,
               [(.074, .032), (.099, .039), (.210, .036), (.248, .029),
                (.258, .023), (.329, .021), (.385, .020)], "steel", 36)
    item.lathe("Manga do pistão", 0, 0,
               [(.092, .035), (.109, .038), (.162, .034), (.211, .033), (.232, .030)], frame, 40)
    item.lathe("Cubo da base em estrela", 0, 0,
               [(.037, .052), (.048, .070), (.095, .072), (.117, .057)], frame, 38)
    block(item, "Mecanismo basculante sob o assento", 0, .365, -.014, .162, .053, .188, "graphite", .017)
    item.leg("Alavanca da altura", (.061, .365, -.010), (.219, .360, -.038), .008, .007, "steel")
    item.cushion("Pega da alavanca", (.222, .362, -.044), (.045, .019, .030), "black", p=.42)
    for index in range(5):
        angle = TAU * index / 5
        radial = Vector((math.cos(angle), 0, math.sin(angle)))
        tangent = Vector((-radial.z, 0, radial.x))
        rings = []
        for distance, y, width, thickness in [
            (.035, .084, .035, .026), (.082, .087, .033, .024),
            (.154, .069, .028, .016), (.210, .061, .023, .012), (.217, .061, .020, .011),
        ]:
            center = radial * distance + Vector((0, y, 0))
            rings.append([tuple(center + tangent * width * signed_power(math.cos(TAU * j / 12), .64)
                                + Vector((0, thickness * signed_power(math.sin(TAU * j / 12), .59), 0)))
                          for j in range(12)])
        item.ring_mesh("Braço moldado da base estrelada", rings, frame)
        hub = radial * .212
        item.lathe("Eixo giratório do rodízio", hub.x, hub.z,
                   [(.036, .011), (.050, .015), (.056, .015), (.071, .011)], "graphite", 20)
        for sign in (-1, 1):
            wheel = hub + tangent * (.0124 * sign) + Vector((0, .0274, 0))
            metal_axle(item, "Pneu duplo do rodízio", wheel, tangent,
                       [(-.007, .022), (-.0055, .0264), (-.0035, .0274),
                        (.0035, .0274), (.0055, .0264), (.007, .022)], "rubber", 30)
            metal_axle(item, "Calota côncava do rodízio", wheel + tangent * (.0075 * sign), tangent,
                       [(-.0014, .014), (-.001, .019), (.001, .019), (.0015, .015)], frame, 28)


def chair_seat(item, light, frame):
    cover = "upholstery-light" if light else "upholstery-dark"
    binding = "welting-light" if light else "welting-dark"
    item.cushion("Concha moldada do assento", (0, .408, -.026), (.485, .084, .451), frame, p=.45)
    cushion = item.cushion("Assento técnico · espuma com borda em cascata", (0, .466, -.040),
                           (.493, .114, .468), cover, p=.48)
    for vertex in cushion.data.vertices:
        depth = -vertex.co.y
        waterfall = max(0, min(1, (-depth - .145) / .127))
        recess = math.exp(-((vertex.co.x / .139) ** 2 + ((depth + .018) / .124) ** 2))
        vertex.co.z -= .016 * waterfall ** 2
        vertex.co.z -= .008 * recess * max(0, (vertex.co.z - .464) / .06)
    cushion.data.update()
    seam = []
    for index in range(96):
        angle = TAU * index / 96
        depth = -.040 + .2335 * signed_power(math.sin(angle), .48)
        waterfall = max(0, min(1, (-depth - .145) / .127))
        seam.append((.2455 * signed_power(math.cos(angle), .48), .469 - .016 * waterfall ** 2, depth))
    tubing(item, "Vivo costurado no contorno do assento", [(seam, True)], binding, .0018)
    for sign in (-1, 1):
        x = sign * .238
        item.leg("Suporte estrutural do braço", (x * .835, .407, .024), (x, .588, -.033), .019, .015, frame)
        block(item, "Coluna telescópica do apoio de braço", x, .606, -.037,
              .025, .072, .032, "graphite", .008)
        item.cushion("Almofada emborrachada do apoio de braço", (x, .655, -.044),
                     (.051, .035, .222), "rubber", p=.47)
        block(item, "Botão de altura do apoio", x + sign * .013, .606, -.039,
              .005, .021, .018, frame, .002)


def chair_back(item, light, frame):
    cy, half_height, half_width, power = .739, .201, .204, .51

    def width(y):
        oval = max(0, 1 - abs((y - cy) / half_height) ** (2 / power)) ** (power / 2)
        return half_width * oval * (1 - .105 * math.exp(-((y - .63) / .11) ** 2))

    def depth(x, y):
        return .178 + .23 * (y - cy) - .041 * (abs(x) / half_width) ** 1.8 \
            - .024 * math.exp(-((y - .621) / .068) ** 2)

    outline = []
    for index in range(128):
        angle = TAU * index / 128
        y = cy + half_height * signed_power(math.sin(angle), power)
        x = math.copysign(width(y), math.cos(angle))
        outline.append((x, y, depth(x, y)))
    tubing(item, "Moldura lombar contínua em nylon moldado", [(outline, True)], frame, .011, 3)
    liner = [(x * .977, cy + (y - cy) * .977, z - .0045) for x, y, z in outline]
    cross = "light-cross" if light else "dark-cross"
    fibre = "light-fibre" if light else "dark-fibre"
    tubing(item, "Arremate do tecido tensionado", [(liner, True)], cross, .004)

    pitch = .005
    rows, columns = [], []
    for index in range(-39, 40):
        y = cy + index * pitch
        extent = width(y) - .005
        if extent <= 0:
            continue
        path = []
        for step in range(31):
            x = extent * (step / 15 - 1)
            z = depth(x, y) + .001 * math.cos(math.pi * x / pitch + index * math.pi)
            path.append((x, y, z))
        rows.append((path, False))
    for index in range(-39, 40):
        x = index * pitch
        ys = [cy + half_height * step / 66 for step in range(-65, 66)
              if abs(x) < width(cy + half_height * step / 66) - .0045]
        if not ys:
            continue
        path = []
        samples = ys[:-1:4] + [ys[-1]]
        for y in samples:
            z = depth(x, y) - .001 * math.cos(math.pi * (y - cy) / pitch + index * math.pi)
            path.append((x, y, z))
        columns.append((path, False))
    tubing(item, "Trama aberta · fios do urdume", columns, fibre, .0008, 1)
    tubing(item, "Trama aberta · fios transversais", rows, cross, .00086, 1)

    lower_rail_y = .565
    for sign in (-1, 1):
        lower_rail_x = sign * width(lower_rail_y)
        tubing(item, "Braço traseiro do mecanismo de inclinação", [
            ([(sign * .038, .370, .072), (sign * .065, .407, .114),
              (sign * .114, .474, .160), (sign * .144, .530, .134),
              (lower_rail_x, lower_rail_y, depth(lower_rail_x, lower_rail_y) + .007)], False)], frame, .016, 3)
    support_width = width(.615)
    tubing(item, "Apoio lombar flexível com ressalto central", [
        ([(x, .600 + .015 * (abs(x) / support_width), depth(x, .606) + .013)
          for x in (i * support_width / 24 for i in range(-24, 25))], False)], frame, .012, 3)
    item.cushion("Cursor traseiro do apoio lombar", (0, .604, depth(0, .606) + .026),
                 (.113, .043, .023), frame, p=.46)


def refine_office_furniture(collection):
    """Keep the original asset roots, footprint, and transforms in the review scene."""
    roots = {key: bpy.data.objects[key] for key in DESK_KEYS}
    materials = finishes()
    update_desk(roots["office-desk"], materials)
    for key, light in (("office-chair", True), ("office-chair-b", False)):
        root = roots[key]
        for obj in list(root.children):
            bpy.data.objects.remove(obj, do_unlink=True)
        item = Item(key, materials, root=root)
        frame = "porcelain" if light else "graphite"
        chair_base(item, frame)
        chair_seat(item, light, frame)
        chair_back(item, light, frame)
    for root in roots.values():
        for obj in [root, *root.children_recursive]:
            if collection not in obj.users_collection:
                collection.objects.link(obj)
            for source in tuple(obj.users_collection):
                if source != collection:
                    source.objects.unlink(obj)
    return roots
