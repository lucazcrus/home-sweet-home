"""Detailed editable office joinery, fitted to the existing Blender assembly."""
import math
from pathlib import Path
import random
import sys

import bmesh
import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "living-room"))
from collection import Item, point
from review import material, noise_finish

KEYS = ("office-sage", "office-shelves", "office-door-frame", "office-door-leaf")


def finish_palette():
    sage = noise_finish("Laca sálvia acetinada · microtextura", "687463", "7C8874", .40, 330, .00017, coat=.13)
    oak = material("Carvalho natural · veio longitudinal", "BA895E", .47, coat=.14)
    nodes, links = oak.node_tree.nodes, oak.node_tree.links
    shader = nodes.get("Principled BSDF")
    uvs = nodes.new("ShaderNodeTexCoord")
    stretch = nodes.new("ShaderNodeVectorMath")
    stretch.operation = "MULTIPLY"
    stretch.inputs[1].default_value = (48, 1.8, 1)
    grain = nodes.new("ShaderNodeTexNoise")
    grain.inputs["Scale"].default_value = 4.0
    grain.inputs["Detail"].default_value = 3.2
    grain.inputs["Roughness"].default_value = .65
    grain.inputs["Distortion"].default_value = .22
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = .15, .85
    ramp.color_ramp.elements[0].color = (.25, .135, .068, 1)
    ramp.color_ramp.elements.new(.49).color = (.40, .255, .144, 1)
    ramp.color_ramp.elements[2].color = (.56, .393, .234, 1)
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = .24
    bump.inputs["Distance"].default_value = .00048
    links.new(uvs.outputs["UV"], stretch.inputs[0])
    links.new(stretch.outputs["Vector"], grain.inputs["Vector"])
    links.new(grain.outputs["Fac"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], shader.inputs["Base Color"])
    links.new(grain.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])

    glow = material("Difusor opalino · LED 2.700 K", "FFE5BC", .45)
    shader = glow.node_tree.nodes["Principled BSDF"]
    shader.inputs["Emission Color"].default_value = glow.diffuse_color
    shader.inputs["Emission Strength"].default_value = 2.6
    return {
        "sage": sage,
        "oak": oak,
        "cavity": material("Sombra entre frisos e fundo das cavas", "3E493C", .58),
        "brass": noise_finish("Latão escovado · poros finos", "806546", "B89865", .34, 260, .00024, stretch=(.1, 11, .4)),
        "steel": material("Aço das dobradiças ocultas", "737B76", .29, metal=.86),
        "dark": material("Perfil de alumínio escuro", "31312B", .37, metal=.65),
        "gasket": material("Vedação de borracha da porta", "434A41", .89),
        "paper": noise_finish("Papel off-white · fibras finas", "B3A588", "E1D4BB", .79, 280, .00012),
        "foil": material("Gravação dos livros · dourado envelhecido", "B9A477", .51, metal=.44),
        "led": glow,
        "stoneware": noise_finish("Cerâmica de grés · esmalte de cinzas", "B6AA94", "E2D4B9", .38, 32, .0005, coat=.22),
        "pottery": noise_finish("Cerâmica cinza-oliva", "5C6353", "95937C", .49, 31, .0006, coat=.13),
        "branch": material("Jiboia · caules", "5C6338", .65),
        "leaf": noise_finish("Jiboia · folha verde acetinada", "39552F", "718A4E", .47, 25, .0006, coat=.17),
        "book": [material("Capa em tecido · " + shade, hex_color, .84)
                 for shade, hex_color in (("areia", "C5B693"), ("musgo", "77816D"), ("tabaco", "88644D"),
                                          ("petróleo", "485B59"), ("carvão", "4E4D45"), ("barro", "A5694E"))],
    }


def move_to(obj, collection):
    if collection not in obj.users_collection:
        collection.objects.link(obj)
    for source in tuple(obj.users_collection):
        if source != collection:
            source.objects.unlink(obj)


def mesh(name, vertices, faces, scene_collection, root, finish):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    edit = bmesh.new()
    edit.from_mesh(data)
    bmesh.ops.recalc_face_normals(edit, faces=edit.faces[:])
    edit.to_mesh(data)
    edit.free()
    data.update()
    obj = bpy.data.objects.new(name, data)
    scene_collection.objects.link(obj)
    obj.parent = root
    data.materials.append(finish)
    return obj


def box(name, center, size, collection, root, finish, edge=.0012):
    cx, cy, cz = center
    a, b, c = (value / 2 for value in size)
    offsets = ((-a, -b, -c), (a, -b, -c), (a, b, -c), (-a, b, -c),
               (-a, -b, c), (a, -b, c), (a, b, c), (-a, b, c))
    faces = ((3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7))
    obj = mesh(name, offsets, faces, collection, root, finish)
    obj.location = (cx, cy, cz)
    if edge:
        bevel = obj.modifiers.new("Raio usinado", "BEVEL")
        bevel.width = min(edge, min(size) * .40)
        bevel.segments = 3
        bevel.harden_normals = True
    return obj


def set_finish(obj, finish):
    obj.data.materials.clear()
    obj.data.materials.append(finish)


def orient_oak(obj, back=False):
    geometry = obj.data
    uv = geometry.uv_layers.active or geometry.uv_layers.new(name="Veios na escala da chapa")
    matrix = obj.matrix_local
    for polygon in geometry.polygons:
        normal = matrix.to_3x3() @ polygon.normal
        axis = max(range(3), key=lambda coord: abs(normal[coord]))
        for index in polygon.loop_indices:
            p = matrix @ geometry.vertices[geometry.loops[index].vertex_index].co
            if back:
                u, v = (p.x, p.z) if axis == 1 else (p[1-axis] if axis < 2 else p.y, p.z)
            elif axis == 2:
                u, v = p.y, p.x
            elif axis == 1:
                u, v = p.z, p.x
            else:
                u, v = p.z, p.y
            uv.data[index].uv = (u, v)


def refine_cabinet_doors(root, collection, finishes):
    for obj in tuple(root.children):
        if obj.name.startswith("Puxador dourado"):
            set_finish(obj, finishes["brass"])
            continue
        set_finish(obj, finishes["sage"])
        if not obj.name.startswith("Sage recessed door panel"):
            continue
        corners = [obj.matrix_local @ Vector(corner) for corner in obj.bound_box]
        x0, y0, z0 = (min(p[i] for p in corners) for i in range(3))
        x1, y1, z1 = (max(p[i] for p in corners) for i in range(3))
        # A crisp shadow line rests inside the existing raised frame.
        for y in (y0 + .003, y1 - .003):
            box("Junta vertical do painel encaixado", (x1 + .0002, y, (z0+z1)/2),
                (.0008, .0013, z1-z0-.005), collection, root, finishes["cavity"], edge=0)
        for z in (z0 + .003, z1 - .003):
            box("Junta horizontal do painel encaixado", (x1 + .0002, (y0+y1)/2, z),
                (.0008, y1-y0-.005, .0013), collection, root, finishes["cavity"], edge=0)


def refine_hidden_door(leaf, frame, collection, finishes):
    for obj in tuple(leaf.children):
        if obj.name.startswith(("Friso vertical", "Cava discreta")):
            bpy.data.objects.remove(obj, do_unlink=True)
        else:
            set_finish(obj, finishes["sage"])
    for obj in frame.children:
        if obj.name.startswith(("Batente", "Verga")):
            set_finish(obj, finishes["sage"])

    # Cross-section of the routed, round-edged slat, with its roots inside the door skin.
    profile = ((-.006, -.027), (-.006, -.034), (-.004, -.0378), (-.002, -.039),
               (.002, -.039), (.004, -.0378), (.006, -.034), (.006, -.027))
    vertices, faces = [], []
    ring = len(profile)
    for index in range(31):
        x = .014 + index*.024
        spans = ((.01, 1.061), (1.259, 2.54)) if index == 29 else ((.01, 2.54),)
        for z0, z1 in spans:
            first = len(vertices)
            vertices.extend((x+dx, y, z) for z in (z0, z1) for dx,y in profile)
            faces.append(tuple(first+j for j in reversed(range(ring))))
            faces.append(tuple(first+ring+j for j in range(ring)))
            for j in range(ring):
                following = (j+1) % ring
                faces.append((first+j, first+following, first+ring+following, first+ring+j))
    routed = mesh("Frisos da porta · 31 canais usinados", vertices, faces, collection, leaf, finishes["sage"])
    for face in routed.data.polygons:
        face.use_smooth = len(face.vertices) == 4
    box("Interior grafite do puxador embutido", (.710, -.029, 1.16), (.011, .003, .181),
        collection, leaf, finishes["cavity"], edge=.001)
    for z in (1.069, 1.251):
        box("Remate de latão da cava", (.710, -.033, z), (.010, .008, .009),
            collection, leaf, finishes["brass"], edge=.001)
    for z in (.30, 1.25, 2.23):
        box("Placa chata da dobradiça oculta", (.003, .017, z), (.006, .020, .066),
            collection, leaf, finishes["steel"])
        box("Articulação rebaixada no batente", (6.960, -1.977, z + .065), (.006, .025, .079),
            collection, frame, finishes["dark"])
    box("Vedação rebaixada na lateral do batente", (7.741, -1.970, 1.34), (.002, .010, 2.49),
        collection, frame, finishes["gasket"], edge=0)


def add_books(root, collection, finishes, groups, sage=False):
    rng = random.Random(245 if sage else 601)
    def layout(u, v, z):
        return (v, -u, z) if sage else (u, -v, z)
    def scale(u, v, z):
        return (v, u, z) if sage else (u, v, z)

    for start, depth, base, count in groups:
        cursor = start
        for _ in range(count):
            width = rng.uniform(.028, .057)
            height = rng.uniform(.127, min(.275, 2.777-base))
            u = cursor + width/2
            spine_z = depth + rng.uniform(-.009, .012)
            inside = rng.uniform(.119, .166)
            color = rng.choice(finishes["book"])
            cover_height = base + height/2
            for side in (-1,1):
                box("Capa rígida em tecido", layout(u + side*(width/2-.0018), spine_z-inside/2, cover_height),
                    scale(.0036, inside, height), collection, root, color, edge=.001)
            box("Miolo com recuo dos cortes de papel", layout(u, spine_z-inside*.515-.002, cover_height),
                scale(width-.0080, inside-.011, height-.008), collection, root, finishes["paper"], edge=.0012)
            box("Lombada arredondada em tecido", layout(u, spine_z-.001, cover_height),
                scale(width+.0004, .008, height), collection, root, color, edge=.003)
            if rng.random() > .22:
                for stripe in (.13, .17, .72, .75):
                    box("Relevo tipográfico discreto da lombada", layout(u, spine_z+.0032, base+stripe*height),
                        scale(width*.65, .0009, .0018), collection, root, finishes["foil"], edge=0)
            cursor += width + rng.uniform(.003, .007)


def ceramic(root, collection, finishes, x, depth, base, scale, finish):
    item = Item("Cerâmica no escritório", finishes, root=root)
    profile = ((0,.001), (0,.041), (.009,.048), (.039,.066), (.091,.061), (.128,.036),
               (.143,.028), (.155,.028), (.159,.028), (.160,.023), (.156,.021), (.137,.019),
               (.117,.025), (.088,.045), (.040,.050), (.013,.033), (.012,.001))
    vase = item.lathe("Vaso de grés torneado", x, depth,
                     [(base+y*scale, radius*scale) for y,radius in profile], finish, segments=48)
    move_to(vase, collection)


def trailing_leaves(root, collection, finishes):
    item = Item("Jiboia no escritório", finishes, root=root)
    center_x, depth, base = 9.18, 1.90, 2.5825
    ceramic(root, collection, finishes, center_x, depth, base, 1.03, "pottery")
    rng = random.Random(76)
    for idx in range(6):
        shift = (idx-2.5)*.025
        points = [(center_x+shift*.28, base+.145, depth-.015),
                  (center_x+shift*.75, base+.174, depth+.065),
                  (center_x+shift*1.1, base+.07, depth+.125),
                  (center_x+shift*1.6, base-.12-rng.uniform(0,.15), depth+.17)]
        curve = bpy.data.curves.new("Ramo pendente", "CURVE")
        curve.dimensions, curve.bevel_depth, curve.resolution_u = "3D", .0016, 12
        curve.materials.append(finishes["branch"])
        spline = curve.splines.new("BEZIER")
        spline.bezier_points.add(3)
        for i, bez in enumerate(spline.bezier_points):
            bez.co = point(*points[i])
            bez.handle_left_type = bez.handle_right_type = "AUTO"
        stem = bpy.data.objects.new("Ramo pendente", curve)
        collection.objects.link(stem)
        stem.parent = root
        for sample in range(7):
            t = sample/6
            bend = min(2, int(t*3))
            local = t*3-bend
            origin = Vector(points[bend]).lerp(Vector(points[bend+1]), local)
            angle = sample*2.4 + idx*1.3
            d = Vector((math.cos(angle), -.30-.12*sample, math.sin(angle))).normalized()
            v = Vector((-math.sin(angle), .02, math.cos(angle)))
            length, width = rng.uniform(.043,.082), rng.uniform(.016,.029)
            left, edge, right = origin+d*length*.47+v*width, origin+d*length, origin+d*length*.47-v*width
            vein = origin+d*length*.53+Vector((0,.006,0))
            blade = item.mesh("Lâmina foliar curva", (origin, left, edge, right, vein),
                              [(0,1,4),(1,2,4),(2,3,4),(3,0,4)], "leaf", closed=False)
            move_to(blade, collection)


def refine_office_cabinetry(collection=None):
    """Apply fixed fit-out improvements in the authored local frames."""
    current = bpy.context.scene.collection
    collection = collection or current
    sage, shelves, frame, leaf = (bpy.data.objects[key] for key in KEYS)
    # The original Blender source stores these eulers on quaternion-mode glTF empties.
    # Apply the actual app orientation before evaluating the assembly in world space.
    for root in (sage, shelves, leaf):
        root.rotation_mode = "XYZ"
        root.rotation_euler = (0, 0, -math.pi/2 if root != leaf else 0)
    bpy.context.view_layer.update()
    finishes = finish_palette()
    finishes["brass"].node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = .80
    for root in (sage, shelves, frame, leaf):
        for obj in [root, *root.children]:
            move_to(obj, collection)
    refine_cabinet_doors(sage, collection, finishes)
    refine_hidden_door(leaf, frame, collection, finishes)
    for obj in tuple(shelves.children):
        set_finish(obj, finishes["oak"])
        orient_oak(obj, back=obj.name.startswith("Fundo"))
        if obj.name.startswith("Prateleira flutuante"):
            z = obj.location.z - .024
            box("Perfil da fita LED no rebaixo da madeira", (8.55,-1.982,z), (2.052,.017,.008),
                collection, shelves, finishes["dark"], edge=.001)
            box("Difusor embutido na face inferior", (8.55,-1.982,z-.004), (2.041,.011,.002),
                collection, shelves, finishes["led"], edge=.0006)
    add_books(sage, collection, finishes, [(1.75,7.41,.9275,7),(2.73,7.42,.9275,6),
              (1.78,7.41,1.3975,5),(2.74,7.42,1.3975,8),(1.80,7.40,1.8675,8),
              (2.84,7.41,1.8675,6),(1.83,7.41,2.3375,5),(2.65,7.40,2.3375,9)], sage=True)
    add_books(shelves, collection, finishes, [(7.53,1.99,1.1725,8),(8.75,2.0,1.1725,5),
              (7.57,2.0,1.6425,4),(8.57,2.0,1.6425,6),(7.61,2.0,2.1125,8),
              (8.82,1.99,2.1125,6),(7.75,2.0,2.5825,9)], sage=False)
    ceramic(sage, collection, finishes, 7.22, 2.36, 1.3975, .92, "stoneware")
    ceramic(sage, collection, finishes, 7.21, 2.53, 1.3975, .66, "pottery")
    ceramic(shelves, collection, finishes, 8.16, 1.91, 1.6425, .93, "stoneware")
    ceramic(shelves, collection, finishes, 8.34, 1.92, 1.6425, .65, "stoneware")
    trailing_leaves(shelves, collection, finishes)
    bpy.context.view_layer.update()
    return sage, shelves, frame, leaf
