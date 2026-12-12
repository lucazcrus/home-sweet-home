"""Editable oak panel, upholstered bed back and cane nightstands for the review."""

import math

from review import Item, linear_color, material, move_to, noise_finish, point
from review_woven import box, framed_door, grain_shader


FLOOR = .055


def joinery_materials(item):
    grain_shader(item, "review_cabinet_oak", "Quarto · carvalho natural acetinado",
                 [linear_color(tone) for tone in ("A4764B", "BE9768", "CFAD81")], .45)
    grain_shader(item, "oak_variation", "Quarto · carvalho com alburno discreto",
                 [linear_color(tone) for tone in ("A27750", "C09A70", "D3B68B")], .46)
    grain_shader(item, "review_cane_warp", "Quarto · palha natural na trama",
                 [linear_color(tone) for tone in ("9C754B", "C6A16C", "D9B982")], .68, fiber=True)
    grain_shader(item, "review_cane_weft", "Quarto · palha trançada na urdidura",
                 [linear_color(tone) for tone in ("98724F", "B99464", "D3AE79")], .72, fiber=True)
    finishes = item.m
    finishes.update({
        "recess": material("Quarto · carvalho nas juntas de sombra", "5B422C", .76),
        "metal": material("Quarto · latão escovado", "AD8956", .32, metal=.73),
        "led_channel": material("Cabeceira · perfil de alumínio", "827667", .46, metal=.65),
        "opal_strip": glowing_material("Cabeceira · difusor branco-quente", "FFE0B6", .31, 2.2),
        "ceramic": noise_finish("Abajur · base de cerâmica acetinada", "D7C8AA", "F0E9DC", .31,
                                51, .00075, coat=.15),
        "shade": glowing_material("Abajur · cúpula opalina", "FFE5BF", .34, .38),
        "linen": noise_finish("Cabeceira · linho estofado cor de aveia", "AE987F", "D5C5AB", .81, 185,
                              .00115, stretch=(1.2, .71, 1.57)),
        "welt": noise_finish("Cabeceira · viés de linho areia", "9F896D", "C8B69A", .82, 260, .00085),
    })
    linen = finishes["linen"].node_tree.nodes["Principled BSDF"]
    linen.inputs["Sheen Weight"].default_value = .28
    linen.inputs["Sheen Roughness"].default_value = .72
    shade = finishes["shade"].node_tree.nodes["Principled BSDF"]
    shade.inputs["Subsurface Weight"].default_value = .07
    shade.inputs["Subsurface Radius"].default_value = (1, .72, .42)
    shade.inputs["Subsurface Scale"].default_value = .011
    return finishes


def glowing_material(name, color, roughness, strength):
    finish = material(name, color, roughness)
    shader = finish.node_tree.nodes["Principled BSDF"]
    shader.inputs["Emission Color"].default_value = finish.diffuse_color
    shader.inputs["Emission Strength"].default_value = strength
    return finish


def place(item, position, target, rotation=0):
    item.root.location = point(*position)
    item.root.rotation_euler.z = math.radians(rotation)
    item.root["asset_id"] = item.root.name
    for obj in (item.root, *item.root.children_recursive):
        move_to(obj, target)


def oak_headboard(item):
    oak = "review_cabinet_oak"
    box(item, "Estrutura de fixação da cabeceira", (0, 0, -.022), (3.140, 1.150, .044), "recess", .002)
    panels = (-1.570, -1.004, -.020, .966, 1.570)
    for index, (left, right) in enumerate(zip(panels, panels[1:])):
        finish = oak if index in (0, 2) else "oak_variation"
        box(item, f"Folha {index + 1} de carvalho com veio vertical", ((left + right) / 2, -.006, .022),
            (right - left - .0017, 1.136, .045), finish, .0016, "height")
    box(item, "Friso superior chanfrado", (0, .573, .038), (3.14, .014, .014), oak, .0026)
    box(item, "Perfil recuado da luz indireta", (0, .576, .025), (3.10, .014, .021), "led_channel", .002)
    box(item, "Difusor voltado para a parede", (0, .5845, .024), (3.095, .004, .013), "opal_strip", .0015)


def rounded_outline(width, height, radius, inset=0):
    half_width, half_height = width / 2 - inset, height / 2 - inset
    corners = ((1, 1), (-1, 1), (-1, -1), (1, -1))
    points = []
    for index, (side, level) in enumerate(corners):
        corner_radius = max(.008, (radius if level > 0 else radius * .76) - inset)
        center_x = side * (half_width - corner_radius)
        center_y = level * (half_height - corner_radius)
        for step in range(14):
            theta = (index + step / 13) * math.pi / 2
            points.append((center_x + corner_radius * math.cos(theta),
                           center_y + corner_radius * math.sin(theta)))
    return points


def upholstered_headboard(item):
    width, height = 1.73, 1.062
    radius = .125
    # Nested outlines roll the edge into the padded front and keep the centre slightly sprung.
    profile = ((-.066, .015), (-.053, .005), (-.033, .000), (.012, .000), (.038, .005),
               (.057, .020), (.066, .047), (.074, .117), (.076, .235), (.076, .380))
    rings = []
    for depth, inset in profile:
        rings.append([(x, height_y, depth - .003 * (x / (width / 2)) ** 2 if depth > 0 else depth)
                      for x, height_y in rounded_outline(width, height, radius, inset)])
    item.ring_mesh("Painel estofado arredondado · espuma revestida de linho", rings, "linen")

    outline = rounded_outline(width, height, radius, .014)
    cross_section = 8
    points, faces = [], []
    for index, (x, y) in enumerate(outline):
        before, after = outline[index - 1], outline[(index + 1) % len(outline)]
        dx, dy = after[0] - before[0], after[1] - before[1]
        length = math.hypot(dx, dy)
        for step in range(cross_section):
            angle = math.tau * step / cross_section
            edge, depth = .00155 * math.cos(angle), .00155 * math.sin(angle)
            points.append((x + edge * dy / length, y - edge * dx / length,
                           .051 - .003 * (x / (width / 2)) ** 2 + depth))
    for index in range(len(outline)):
        for step in range(cross_section):
            row, next_row = index * cross_section, ((index + 1) % len(outline)) * cross_section
            next_step = (step + 1) % cross_section
            faces.append((row + step, row + next_step, next_row + next_step, next_row + step))
    item.mesh("Viés costurado que acompanha o contorno estofado", points, faces, "welt")


def pull_knob(item, y, z):
    profile = ((0, .013), (.002, .014), (.004, .013), (.005, .007),
               (.010, .007), (.011, .013), (.014, .016), (.018, .0155), (.020, .012))
    rings = [[(radius * math.cos(math.tau * step / 40), y + radius * math.sin(math.tau * step / 40),
               z - setback) for step in range(40)] for setback, radius in profile]
    item.ring_mesh("Puxador torneado de latão", rings, "metal")


def tapered_foot(item, side, end, oak):
    profile = ((0, .015), (.004, .0165), (.157, .022), (.168, .021))
    rings = []
    for y, radius in profile:
        position = y / .168
        x = side * (.201 - .027 * position)
        z = end * (.155 - .014 * position) + .005
        rings.append([(x + radius * math.cos(math.tau * step / 24), y,
                       z + radius * math.sin(math.tau * step / 24)) for step in range(24)])
    item.ring_mesh("Pé de carvalho levemente cônico", rings, oak)


def nightstand(item):
    oak = "review_cabinet_oak"
    box(item, "Tampo de carvalho com aresta suavizada", (0, .467, 0), (.46, .026, .43), oak, .0042)
    box(item, "Travessa sob a gaveta", (0, .159, .003), (.439, .022, .391), oak, .0032)
    for side in (-1, 1):
        box(item, "Lateral encaixada da caixa", (side * .211, .3135, .003), (.019, .287, .400),
            oak, .0035, "height")
        for end in (-1, 1):
            tapered_foot(item, side, end, oak)
    box(item, "Fundo do criado em carvalho", (0, .310, .189), (.409, .285, .018), oak, .0025, "height")
    box(item, "Interior atrás da trama aberta", (0, .312, -.144), (.420, .269, .013), "recess", .002)
    framed_door(item, 0, .312, .421, .268, -.201)
    pull_knob(item, .336, -.214)


def mushroom_lamp(item):
    item.lathe("Abajur cogumelo · corpo cerâmico", 0, 0,
               ((0, .066), (.003, .079), (.010, .083), (.017, .081), (.025, .077), (.037, .058),
                (.050, .041), (.069, .033), (.101, .028), (.145, .027), (.177, .033), (.192, .045)),
               "ceramic", 64)
    item.lathe("Colar estreito em latão", 0, 0,
               ((.171, .030), (.174, .035), (.185, .036), (.188, .031)), "metal", 64)
    item.lathe("Difusor sob a cúpula", 0, 0,
               ((.192, .033), (.185, .103), (.185, .125), (.189, .131), (.194, .128), (.195, .060)),
               "shade", 64)
    profile = ((.191, .126), (.194, .132), (.203, .135), (.214, .133), (.229, .128),
               (.247, .117), (.264, .100), (.278, .078), (.287, .056), (.292, .032), (.294, .007))
    item.lathe("Cúpula cogumelo em opalina", 0, 0, profile, "shade", 88)


def build_joinery(target):
    panel = Item("suite-headboard", {})
    finishes = joinery_materials(panel)
    oak_headboard(panel)
    place(panel, (5.12, .65, .30), target)

    bed_back = Item("suite-bed-headboard", finishes)
    upholstered_headboard(bed_back)
    place(bed_back, (5.10, .835, .7456), target)

    for suffix, x in (("a", 3.95), ("b", 6.24)):
        cabinet = Item(f"suite-night-{suffix}", finishes)
        nightstand(cabinet)
        place(cabinet, (x, FLOOR, .65), target, 180)

        lamp = Item(f"suite-lamp-{suffix}", finishes)
        mushroom_lamp(lamp)
        place(lamp, (x, FLOOR + .48, .65), target)
