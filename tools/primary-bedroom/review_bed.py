"""Editable queen bed for the primary-bedroom review, with measured cloth layers."""

import math

import bpy

from review import Item, material, move_to, noise_finish, point
from review_upholstery import _stitches, _tailored, _threads


BED_WIDTH, BED_DEPTH = 1.62, 2.03


def fabric(name, dark, light, roughness, scale, depth, stretch=(1, 1, 1)):
    finish = noise_finish(name, dark, light, roughness, scale, depth, stretch=stretch)
    shader = finish.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Sheen Weight"].default_value = .30
    shader.inputs["Sheen Roughness"].default_value = .77
    shader.inputs["Specular IOR Level"].default_value = .32
    return finish


def bed_finishes():
    return {
        "frame": fabric("Cama · linho aveia de trama grossa", "AE987F", "D5C5AB", .88, 445, .0011, (1.6, .92, .9)),
        "mattress": fabric("Colchão · sarja de algodão", "C7B8A4", "E8DECD", .89, 570, .0007),
        "duvet": fabric("Edredom · linho lavado marfim", "D4C6AC", "F1E9D9", .86, 510, .0009, (1.7, .85, 1)),
        "pillow": fabric("Fronhas · algodão areia claro", "C8BAA1", "F1E8D8", .83, 600, .0007),
        "olive": fabric("Almofadas · linho verde oliva", "50533B", "757951", .87, 450, .0009, (1.4, 1, .8)),
        "lumbar": fabric("Almofada lombar · linho cáqui", "82745A", "AB997C", .87, 410, .0010),
        "throw": fabric("Manta de pé · lã e linho mesclados", "93714F", "B79972", .91, 330, .0015, (.68, 1.8, .9)),
        "frame_welt": material("Debrum do estrado · aveia escura", "A99177", .90),
        "duvet_welt": material("Vivo do edredom · marfim natural", "D4C5AC", .87),
        "quilt_thread": material("Linha de matelassê · algodão creme", "C9B99C", .87),
        "pillow_welt": material("Debrum das fronhas · areia", "CABBA0", .84),
        "olive_welt": material("Debrum das almofadas · sálvia escura", "68654C", .86),
        "throw_welt": material("Arremate da manta · linho mel", "AC906F", .90),
        "throw_fringe": material("Fios da franja · linho trigo", "BAA07D", .92),
        "foot": material("Sapatas recuadas · madeira escurecida", "47392E", .58),
    }


def outline(w, d, r, height, inset=0, center_z=0):
    """Keep the sides straight while easing the corners and each sewn edge."""
    x, z, r = w / 2 - inset, d / 2 - inset, max(.015, r - inset)
    points = []
    for index, (cx, cz) in enumerate(((x-r, z-r), (-x+r, z-r), (-x+r, -z+r), (x-r, -z+r))):
        for division in range(17):
            angle = math.pi / 2 * (index + division / 16)
            points.append((cx + math.cos(angle) * r, height, center_z + cz + math.sin(angle) * r))
    return points


def build_frame(bed):
    for x in (-.63, .63):
        for z in (-.79, .79):
            bed.lathe("Pé cônico recuado", x, z, [(0, .024), (.004, .028), (.105, .034), (.12, .030)], "foot", 24)

    frame = bed.ring_mesh("Estrado estofado com quinas arredondadas", [
        outline(BED_WIDTH, BED_DEPTH, .115, h, inset)
        for h, inset in ((.080, .053), (.091, .026), (.113, .009), (.151, 0), (.239, 0),
                         (.280, .006), (.305, .023), (.321, .050))
    ], "frame")
    for face in frame.data.polygons:
        if len(face.vertices) > 4:
            face.use_smooth = False
    _threads(bed, "Debrum de linho do estrado", [outline(BED_WIDTH, BED_DEPTH, .115, .282, .006)],
             "frame_welt", .0027, cyclic=True)
    _stitches(bed, "Pesponto fino do estrado", outline(BED_WIDTH, BED_DEPTH, .115, .269, .0028),
              "quilt_thread", spacing=.008, radius=.00043)

    mattress = bed.ring_mesh("Colchão com laterais revestidas e cantos comprimidos", [
        outline(1.536, 1.940, .107, h, inset, .01)
        for h, inset in ((.310, .055), (.322, .026), (.347, .008), (.386, .001), (.467, 0),
                         (.511, .009), (.535, .039), (.543, .083), (.544, .115))
    ], "mattress")
    for face in mattress.data.polygons:
        if len(face.vertices) > 4:
            face.use_smooth = False
    _threads(bed, "Cordões superior e inferior do colchão", [outline(1.536, 1.940, .107, h, inset, .01)
             for h, inset in ((.343, .007), (.508, .008))], "duvet_welt", .0025, cyclic=True)


def quilt_surface(u, t):
    side = max(0, (abs(u) - .82) / .18)
    foot = max(0, (t - .85) / .15)
    width = .742 * abs(u) / .82 if side == 0 else .742 + .054 * math.sin(side * math.pi / 2)
    depth = .495 - 1.396 * min(1, t / .85) - .099 * math.sin(foot**.84 * math.pi / 2)
    depth += side**2 * (.014 + .055 * foot)
    depth += .010 * math.sin(u * 6.6 + .85) * (1-t)**5
    fold = .014 * math.sin(8 * u + 5 * t + .35) + .007 * math.cos(17 * u - 9 * t)
    fold *= .4 + .60 * (0.5 + 0.5 * math.sin(math.tau * t - .64))
    gathers = (.0036 * math.sin(31*u + 8*t) * foot**1.5
               + .0020 * math.sin(33*t + 4*u + .45) * side**1.7)
    channel_phase = math.tau * (7.4 * u + .024 * math.sin(15*t + u) + .018 * math.sin(4*t - u))
    loft = .009 * (1 - max(0, math.cos(channel_phase))**9)
    drape = max(.235 * (1 - math.cos(side * math.pi / 2))**1.42,
                .249 * (1 - math.cos(foot * math.pi / 2))**1.31)
    leading_edge = .015 * math.exp(-((t - .028) / .027)**2) - .012 * math.exp(-(t / .013)**2)
    x = math.copysign(width + gathers, u)
    return x, .570 + loft + fold + leading_edge - drape, depth


def cloth(bed, name, sample, finish, n_u, n_t, thickness):
    points = [sample(2 * i / n_u - 1, j / n_t) for j in range(n_t+1) for i in range(n_u+1)]
    stride = n_u + 1
    faces = [(j*stride+i, j*stride+i+1, (j+1)*stride+i+1, (j+1)*stride+i)
             for j in range(n_t) for i in range(n_u)]
    obj = bed.mesh(name, points, faces, finish, closed=False)
    solidify = obj.modifiers.new("Espessura costurada do tecido", "SOLIDIFY")
    solidify.thickness, solidify.offset = thickness, -1
    return obj


def boundary(sample, steps=100):
    return ([sample(-1 + 2*i/steps, 0) for i in range(steps)]
            + [sample(1, i/steps) for i in range(steps)]
            + [sample(1 - 2*i/steps, 1) for i in range(steps)]
            + [sample(-1, 1 - i/steps) for i in range(steps)])


def bedding(bed):
    cloth(bed, "Edredom de linho · caimento contínuo nas laterais e nos pés", quilt_surface, "duvet", 144, 145, .012)
    _threads(bed, "Vivo contínuo do edredom", [boundary(quilt_surface)], "duvet_welt", .0023, cyclic=True)
    for index in range(-6, 7):
        path = []
        for step in range(123):
            t = .022 + .973 * step / 122
            u = (index - .024 * math.sin(15*t + index / 7.4) - .018 * math.sin(4*t - index / 7.4)) / 7.4
            x, y, z = quilt_surface(u, t)
            path.append((x, y + .00045, z - .0003))
        _stitches(bed, f"Canal de matelassê {index + 7:02}", path,
                  "quilt_thread", spacing=.008, radius=.00039, cyclic=False)


def throw_surface(u, t):
    # Follow the folds of the quilt and drift softly as the throw settles.
    sway = math.sin(4.8*u + t + .35)
    offset = .474 + .320 * t + .017 * sway + .009 * u
    x, y, z = quilt_surface(u, offset)
    rib = (.5 + .5 * math.cos(math.tau * (24*t + .13*sway + .15*u)))**3
    side = max(0, (abs(u) - .87) / .13)
    extra_drop = .016 * side**1.6 * (.5 + .5*math.sin(t * 7.5 + 1.1))
    x += math.copysign(.004 * side, u)
    return x, y + .013 + rib*.0033 - extra_drop, z


def throw_and_fringe(bed):
    cloth(bed, "Manta canelada · tricot com caimento próprio", throw_surface, "throw", 142, 164, .008)
    _threads(bed, "Bainha fechada da manta", [boundary(throw_surface, 160)], "throw_welt", .0027, cyclic=True)
    for t in (.025, .975):
        line = [throw_surface(-.997 + 1.994*step/132, t) for step in range(133)]
        _threads(bed, "Linha reforçada da borda da manta", [line], "throw_fringe", .00115)

    fringe = []
    for side in (-1, 1):
        for index in range(41):
            t = (index + .5) / 41
            x, y, z = throw_surface(side, t)
            for offset in (-.0014, .0014):
                length = .022 + .006 * math.sin(7.3 * index + 1.3 * side)
                fringe.append([(x, y, z), (x + side*.001, y - length*.42, z + offset),
                               (x - side*.003, y - length*.77, z + offset * 2),
                               (x - side*.005, y - length, z + offset*3 + .003*math.sin(index))])
    _threads(bed, "Franjas da manta · fios torcidos individuais", fringe, "throw_fringe", .00099)


def pillows(bed):
    for side in (-1, 1):
        phase = .9 + side * 1.5
        _tailored(bed, "Travesseiro de algodão com debrum", (side*.353, .687, .730), (.677, .151, .450), "pillow",
                  profile=.36, tilt=-.78, roll=.025*side, wrinkles=.0068, phase=phase,
                  piping="pillow_welt", thread="quilt_thread")
        _tailored(bed, "Almofada de linho oliva", (side*.235, .646, .530 + .014*side), (.442, .127, .365), "olive",
                  profile=.38, tilt=-.76, roll=-.055*side, wrinkles=.0058, phase=-phase, piping="olive_welt")

    _tailored(bed, "Almofada lombar em linho cáqui", (-.042, .630, .375), (.350, .096, .239), "lumbar",
              profile=.40, tilt=-.77, roll=.031, wrinkles=.0053, phase=3.5, piping="frame_welt")


def build_bed(target):
    bed = Item("suite-bed", bed_finishes())
    bed.root.location = point(5.10, .055, 1.72)
    bed.root.rotation_euler.z = math.pi
    bed.root["asset_id"] = "suite-bed"
    bed.root["envelope_m"] = [BED_WIDTH, BED_DEPTH, .64]
    build_frame(bed)
    bedding(bed)
    throw_and_fringe(bed)
    pillows(bed)
    for part in [bed.root, *bed.root.children_recursive]:
        move_to(part, target)
    return bed.root
