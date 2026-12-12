"""Guest bed with oak joinery and individually modeled bedding."""

import math

from review import Item, linear_color, material, move_to, point
from review_bed import boundary, cloth, outline
from review_upholstery import _skin, _stitches, _tailored, _threads
from review_woven import box, grain_shader


WIDTH, DEPTH, HEIGHT = 1.55, 1.98, .60
FLOOR = .055


def finishes(bed):
    oak = ("795339", "966C49", "B88D65")
    edge = ("735239", "8F694A", "B18A66")
    grain_shader(bed, "oak", "Cama hóspedes · carvalho mel acetinado",
                 [linear_color(value) for value in oak], .46)
    grain_shader(bed, "oak_edge", "Cama hóspedes · carvalho das longarinas",
                 [linear_color(value) for value in edge], .49)
    bed.m.update({
        "oak_shadow": material("Cama hóspedes · madeira recuada", "5D4738", .68),
        "sheet": _skin("Cama hóspedes · lençol de algodão marfim",
                       ("D1C6B6", "E4DDCE", "F2EBDE"), .82),
        "pillow": _skin("Cama hóspedes · sarja de algodão lavado",
                        ("CDC1B0", "E0D5C2", "F0E7D7"), .84),
        "duvet": _skin("Cama hóspedes · linho mesclado cor de pedra",
                       ("928574", "AB9D8E", "C0B3A3"), .88),
        "pillow_seam": material("Fronhas · viés creme", "CFC3AF", .89),
        "sheet_seam": material("Lençol · bainha de algodão", "E0D5C1", .88),
        "duvet_seam": material("Edredom · vivo de linho", "AD9D89", .87),
        "duvet_thread": material("Edredom · pesponto areia", "C5B6A2", .91),
    })


def frame(bed):
    # The oak slats and recessed posts leave a narrow shadow below the perimeter.
    for side in (-1, 1):
        x = side * .653
        box(bed, "Longarina interna em carvalho", (x, .134, 0),
            (.079, .085, 1.82), "oak_shadow", .008, "depth")
        for z in (-.787, .796):
            box(bed, "Pé recuado de carvalho", (x, .089, z), (.068, .178, .068), "oak_edge", .009, "height")

        box(bed, "Longarina aparente com aresta boleada", (side * .745, .236, 0),
            (.060, .226, 1.92), "oak_edge", .014, "depth")
        box(bed, "Fixação oculta da cabeceira", (side * .617, .340, .965),
            (.078, .490, .043), "oak_shadow", .006, "height")

    box(bed, "Travessa dos pés em carvalho", (0, .239, -.952),
        (WIDTH, .226, .076), "oak", .016)
    box(bed, "Travessa junto à cabeceira", (0, .241, .952),
        (WIDTH, .222, .076), "oak_edge", .013)
    box(bed, "Estrado abaixo do colchão", (0, .319, 0),
        (1.45, .055, 1.843), "oak_shadow", .008, "depth")

    # Keep the original headboard silhouette and orient the veneer vertically.
    box(bed, "Cabeceira em carvalho de veio contínuo", (0, .770, .9504),
        (1.674, .930, .0792), "oak", .025, "height")


def fitted_sheet(bed):
    """Round the foam into the mattress top while keeping the fitted sheet taut."""
    width, depth, center = 1.484, 1.884, -.023
    profile = ((.328, .045), (.340, .022), (.368, .008), (.408, .0015), (.467, 0),
               (.510, .012), (.535, .037), (.550, .086), (.553, .143), (.553, .208))
    rings = []
    for height, inset in profile:
        ring = outline(width, depth, .115, height, inset, center)
        hold = math.sin(math.pi * (height - .328) / .225) ** 2
        rings.append([(x * (1 + .0015 * hold * math.sin(z * 27.0)),
                       y + .0030 * hold * math.sin(11 * z + 6 * x), z)
                      for x, y, z in ring])
    mattress = bed.ring_mesh("Colchão com lençol ajustado nos cantos", rings, "sheet")
    for face in mattress.data.polygons:
        if len(face.vertices) > 4:
            face.use_smooth = False
    _threads(bed, "Bainha inferior ajustada do lençol",
             [outline(width, depth, .115, .367, .0075, center)], "sheet_seam", .00145, cyclic=True)


def duvet_surface(u, t):
    # The hand-smoothed top blends into the side and foot drops without a hard crease.
    side = max(0, (abs(u) - .85) / .15)
    foot = max(0, (t - .82) / .18)
    width = .707 * abs(u) / .85 if side == 0 else .707 + .065 * math.sin(side * math.pi / 2)
    depth = .193 - 1.087 * min(1, t / .82) - .093 * math.sin(foot * math.pi / 2)
    depth += .047 * (side * foot) ** 1.7 + .018 * math.sin(3.3 * u - .30) * (1 - t) ** 7
    width -= .030 * (side * foot) ** 2

    waves = (.0132 * math.sin(7.5 * u + 6 * t + .8)
             + .0072 * math.sin(16 * u - 9 * t + .4)
             + .0041 * math.cos(24 * u + 11 * t + .8) * (.25 + .75 * side ** 1.5))
    leading_fold = .014 * math.exp(-((t - .063 - .018 * math.sin(3 * u + .7)) / .031) ** 2)
    corner_fold = .005 * math.sin(41 * t + 8 * u) * (side * (1 - t) ** 2 + foot * .26)
    side_drop = .178 * (1 - math.cos(side * math.pi / 2)) ** 1.14
    foot_drop = .150 * (1 - math.cos(foot * math.pi / 2)) ** 1.11
    drop = math.hypot(side_drop, foot_drop)
    return math.copysign(width, u), .578 + waves + leading_fold + corner_fold - drop, depth


def bedding(bed):
    cloth(bed, "Edredom de linho · caimento nas laterais e nos pés", duvet_surface,
          "duvet", 122, 118, .009)
    _threads(bed, "Vivo contínuo na barra do edredom",
             [boundary(duvet_surface, 112)], "duvet_seam", .0018, cyclic=True)

    def stitch_surface(u, t):
        x, y, z = duvet_surface(.986 * u, .012 + .975 * t)
        return x, y + .00065, z

    _stitches(bed, "Pesponto do linho ao redor da barra", boundary(stitch_surface, 108),
              "duvet_thread", spacing=.007, radius=.00047)
    for index, (x, y, z, roll) in enumerate(((-.355, .610, .590, .032), (.345, .612, .602, -.023)), 1):
        _tailored(bed, f"Travesseiro {index} · algodão com franzidos na costura",
                  (x, y, z), (.653, .151, .445), "pillow", profile=.46,
                  tilt=-.082, roll=roll, sag=.009, wrinkles=.008,
                  phase=2.2 * index, piping="pillow_seam", thread="sheet_seam")


def build_guest_bed(target):
    bed = Item("guest-bed", {})
    bed.root.location = point(8.325, FLOOR, 8.99)
    bed.root.rotation_euler.z = math.pi
    bed.root["asset_id"] = "guest-bed"
    bed.root["envelope_m"] = [WIDTH, DEPTH, HEIGHT]
    finishes(bed)
    frame(bed)
    fitted_sheet(bed)
    bedding(bed)
    for obj in (bed.root, *bed.root.children_recursive):
        move_to(obj, target)
    return bed.root
