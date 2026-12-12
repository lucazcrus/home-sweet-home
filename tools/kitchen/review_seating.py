"""Edit-ready kitchen seating and accessories in the existing room coordinates."""

import json
import math
from pathlib import Path
import sys

import bpy

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS / "living-room"))
from collection import Item, pbr, point, signed_power
from review_wood import plank, profile_leg


TAU = math.tau
FLOOR = .055


def seat_materials():
    maps = {}
    return {
        "oak": pbr("Banquetas · carvalho mel de poro aberto", (.48, .30, .159), .46,
                   family="oak-veneer", common=maps, variation=.19, strength=.16, coat=.09),
        "linen": pbr("Banquetas · linho tramado em oliva suave", (.346, .318, .227), .89,
                     family="linen", common=maps, variation=.27, strength=.28, sheen=.33),
        "welt": pbr("Banquetas · vivo de fio cru", (.39, .329, .211), .92, sheen=.16),
        "champagne": pbr("Banquetas · latão fosco escurecido", (.216, .147, .076), .44, metal=.77),
        "glide": pbr("Banquetas · sapata de feltro grafite", (.036, .032, .028), .93),
    }


def in_collection(obj, collection):
    for old_collection in tuple(obj.users_collection):
        old_collection.objects.unlink(obj)
    collection.objects.link(obj)


def laminated_back(item):
    rings = []
    for section in range(33):
        span = section / 16 - 1
        center_z = .205 + .032 * span**2
        center_y = .958 + .012 * span**2
        height = .062 * (1 - .20 * abs(span))
        depth = .016 * (1 - .17 * abs(span))
        taper = 1 - .20 * abs(span)**18
        rings.append([
            (.219 * span,
             center_y + height*taper*signed_power(math.sin(TAU*i/24), .59),
             center_z + depth*taper*signed_power(math.cos(TAU*i/24), .63))
            for i in range(24)
        ])
    back = item.ring_mesh("Encosto laminado curvo de carvalho", rings, "oak")
    # The veneer grain runs with the bent lamination on the front and rear faces.
    uv = back.data.uv_layers.active.data
    for face in back.data.polygons:
        if abs(face.normal.x) < .75 and abs(face.normal.y) > abs(face.normal.z):
            for loop in face.loop_indices:
                u, v = uv[loop].uv
                uv[loop].uv = (v, u)
    item.cushion("Almofada do encosto de linho", (0, .954, .188),
                 (.365, .114, .048), "linen", p=.38, tilt=-.10)
    for side in (-1, 1):
        x = side * .179
        item.leg("Pino aparente de latão no encosto", (x, .962, .226),
                 (x, .962, .239), .0050, .0050, "champagne")


def build_stool(item):
    for side in (-1, 1):
        x = side * .199
        profile_leg(item, "Pé dianteiro afunilado", (x, .006, -.198),
                    (side*.169, .619, -.153), .016, .018, "oak")
        profile_leg(item, "Pé traseiro contínuo até o encosto", (x, .006, .184),
                    (side*.177, .976, .224), .015, .016, "oak")
        for z in (-.198, .184):
            item.lathe("Feltro protetor de piso", x, z,
                       [(0, .014), (.002, .018), (.006, .017), (.008, .015)], "glide", 24)
        item.leg("Travessa lateral embutida", (side*.186, .241, -.180),
                 (side*.193, .241, .196), .014, .013, "oak")
        plank(item, "Longarina sob o assento", (side*.164, .592, .011),
              (.033, .044, .348), "oak")

    item.leg("Apoio dos pés em carvalho", (-.191, .243, -.180),
             (.191, .243, -.180), .019, .019, "oak")
    item.leg("Protetor embutido do apoio dos pés", (-.149, .261, -.180),
             (.149, .261, -.180), .0045, .0045, "champagne")
    item.leg("Travessa traseira de amarração", (-.194, .241, .196),
             (.194, .241, .196), .014, .014, "oak")
    plank(item, "Saia frontal encaixada sob assento", (0, .592, -.153),
          (.34, .042, .028), "oak")
    plank(item, "Saia traseira encaixada sob assento", (0, .592, .207),
          (.34, .042, .028), "oak")
    item.polished_top("Assento moldado em madeira com quina arredondada", .640, .429, .422, .034, "oak")
    item.cushion("Assento macio de linho", (0, .670, -.006), (.424, .079, .404), "linen", p=.44)
    item.welt("Costura rebatida contínua do linho", 0, .670, -.006, .424, .404,
              "welt", radius=.0012, power=.44)
    laminated_back(item)


def add_kitchen_seating(collection):
    anchors = json.loads((TOOLS.parent / "src" / "architecture.json").read_text())["island"]["stools"]
    prototype = Item("Banqueta 01 · carvalho e linho", seat_materials())
    build_stool(prototype)
    templates = tuple(prototype.root.children)
    for obj in (prototype.root, *templates):
        in_collection(obj, collection)

    roots = [prototype.root]
    for index in range(2, len(anchors["z"]) + 1):
        root = bpy.data.objects.new(f"Banqueta {index:02d} · carvalho e linho", None)
        root.empty_display_size = .10
        collection.objects.link(root)
        for template in templates:
            obj = template.copy()
            collection.objects.link(obj)
            obj.parent = root
        roots.append(root)
    for index, (root, depth) in enumerate(zip(roots, anchors["z"]), 1):
        root.location = point(anchors["x"], FLOOR, depth)
        root.rotation_euler.z = math.pi / 2
        root["asset_id"] = f"kitchen-stool-{index}"
    return roots


def chopping_board(item):
    verts, faces = [], []
    n = 48
    height, depth = .302, 11.18
    for side in (-1, 1):
        for bore in (False, True):
            for i in range(n):
                angle = TAU * i / n
                dz = .118 * signed_power(math.cos(angle), .31)
                h = .148 + .148 * signed_power(math.sin(angle), .31)
                if i < n // 2:
                    dz *= 1 - .22 * (h / height)**4
                if bore:
                    ratio = .011 / math.hypot(dz, h - .243)
                    dz, h = dz * ratio, .243 + (h - .243) * ratio
                x = 2.045 + .098 * (height - h) + .009 * side
                verts.append((x, .980 + h, depth + dz))
    for i in range(n):
        j = (i + 1) % n
        faces.extend([(i, j, n+j, n+i), (2*n+i, 3*n+i, 3*n+j, 2*n+j),
                      (i, 2*n+i, 2*n+j, j), (n+i, n+j, 3*n+j, 3*n+i)])
    board = item.mesh("Tábua de carvalho apoiada na bancada, com furo passante", verts, faces, "oak")
    for polygon in board.data.polygons:
        polygon.use_smooth = False
    bevel = board.modifiers.new("Aresta boleada de madeira maciça", "BEVEL")
    bevel.width = .0021
    bevel.segments = 3
    bevel.harden_normals = True


def bowl(item, label, x, y, z, radius, ceramic):
    profile = [(0, .54), (.003, .62), (.017, .78), (.040, .94), (.055, 1),
               (.060, .99), (.061, .94), (.053, .91), (.032, .79),
               (.013, .55), (.009, .12)]
    item.lathe(label, x, z, [(y+h, r*radius) for h,r in profile], ceramic, 48)


def add_kitchen_accessories(collection):
    mats = {
        "oak": pbr("Tábua · carvalho oleado artesanal", (.38, .22, .108), .52,
                   family="oak", common={}, variation=.18, strength=.14, coat=.055),
        "ivory": pbr("Louça torneada · grés marfim", (.73, .649, .527), .37, coat=.23),
        "sand": pbr("Louça torneada · grés tabaco suave", (.387, .238, .141), .48, coat=.14),
    }
    item = Item("Acessórios de cozinha · carvalho e grés", mats)
    chopping_board(item)
    bowl(item, "Tigela baixa de grés", 2.276, .98, 11.51, .080, "sand")
    for index in range(3):
        bowl(item, f"Prato fundo no nicho da bancada {index + 1}", 2.124,
             1.609 + index*.018, 11.27, .069 - index*.001, "ivory")
    item.lathe("Garrafa de cerâmica no nicho", 2.124, 12.995,
               [(1.609, .033), (1.616, .042), (1.684, .047), (1.718, .038),
                (1.729, .020), (1.757, .018), (1.761, .020), (1.762, .014),
                (1.734, .012), (1.720, .017), (1.667, .032), (1.620, .023)],
               "sand", 48)
    # The bowls sit on the existing lower shelf in the return, clear of the mirrored backing.
    for index in range(3):
        bowl(item, f"Tigela empilhada {index + 1}", 5.71 - index*.007,
             1.640 + index*.023, 14.37, .080 - index*.002, "ivory")
    item.lathe("Pote cilíndrico em grés fosco", 5.01, 14.37,
               [(1.640, .051), (1.648, .056), (1.759, .061), (1.777, .060),
                (1.783, .058), (1.781, .052), (1.652, .049)], "sand", 54)
    item.lathe("Tampa de madeira torneada", 5.01, 14.37,
               [(1.778, .051), (1.781, .061), (1.788, .061), (1.794, .057),
                (1.798, .020), (1.808, .017), (1.809, .010)], "oak", 54)
    for obj in (item.root, *item.root.children):
        in_collection(obj, collection)
    return item.root
