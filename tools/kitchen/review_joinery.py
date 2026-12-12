"""Refine the fitted joinery in the kitchen review, in the existing room coordinates."""

import bmesh
import bpy
from mathutils import Vector


DOORS = (
    "Porta clara do armário superior",
    "Porta superior da torre",
    "Porta de madeira",
    "Gaveta de madeira",
    "Gaveta da ilha",
    "Fundo recuado do vão das banquetas",
)


def rgba(hex_color):
    values = [int(hex_color[index:index + 2], 16) / 255 for index in (0, 2, 4)]
    return (*[v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in values], 1)


def finish(name, color, roughness, metallic=0, coat=0):
    material = bpy.data.materials.new(name)
    material.diffuse_color = rgba(color)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.location = (550, 180)
    material.node_tree.nodes.get("Material Output").location = (840, 180)
    shader.inputs["Base Color"].default_value = material.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Coat Weight"].default_value = coat
    shader.inputs["Coat Roughness"].default_value = .34
    return material, shader


def texture(tree, coordinate, stretch, scale, detail, label, row):
    mapping = tree.nodes.new("ShaderNodeVectorMath")
    mapping.operation = "MULTIPLY"
    mapping.inputs[1].default_value = stretch
    mapping.location = (-760, row)
    tree.links.new(coordinate, mapping.inputs[0])
    noise = tree.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = detail
    noise.label = label
    noise.location = (-520, row)
    tree.links.new(mapping.outputs["Vector"], noise.inputs["Vector"])
    return noise.outputs["Fac"]


def ramp(tree, value, stops):
    shader = tree.nodes.new("ShaderNodeValToRGB")
    shader.location = (-280, 350)
    for index, (position, color) in enumerate(stops):
        element = shader.color_ramp.elements[index] if index < 2 else shader.color_ramp.elements.new(position)
        element.position, element.color = position, rgba(color)
    tree.links.new(value, shader.inputs["Fac"])
    return shader.outputs["Color"]


def relief(tree, surface, shader, amount, strength):
    bump = tree.nodes.new("ShaderNodeBump")
    bump.location = (230, -140)
    bump.inputs["Distance"].default_value = amount
    bump.inputs["Strength"].default_value = strength
    tree.links.new(surface, bump.inputs["Height"])
    tree.links.new(bump.outputs["Normal"], shader.inputs["Normal"])


def oak_finish():
    material, shader = finish("Carvalho natural · veio corrido e óleo acetinado", "C59867", .45, coat=.14)
    tree = material.node_tree
    coordinate = tree.nodes.new("ShaderNodeTexCoord")
    coordinate.location = (-1010, 100)
    uv = coordinate.outputs["UV"]
    grain = texture(tree, uv, (17, .48, 1), 5, 3, "Veios longitudinais", 350)
    pores = texture(tree, uv, (220, 2.2, 1), 2, 2.5, "Poros e fibras finas", -115)
    grain.node.inputs["Distortion"].default_value = .16
    tree.links.new(ramp(tree, grain, ((.16, "9F805E"), (.84, "D4B78F"), (.51, "BD966C"))), shader.inputs["Base Color"])
    roughness = tree.nodes.new("ShaderNodeMapRange")
    roughness.location = (-100, 5)
    roughness.inputs["To Min"].default_value = .38
    roughness.inputs["To Max"].default_value = .56
    tree.links.new(pores, roughness.inputs["Value"])
    tree.links.new(roughness.outputs["Result"], shader.inputs["Roughness"])
    relief(tree, pores, shader, .00075, .28)
    return material


def mineral_finish(root, backsplash=False):
    name = "Revestimento mineral · argila quente" if backsplash else "Quartzo marfim · superfície acetinada"
    dark, middle, light = ("A39380", "BAAB98", "D1C3AE") if backsplash else ("B8A78E", "D7C8AF", "E7DBC9")
    material, shader = finish(name, middle, .64 if backsplash else .42, coat=.04 if backsplash else .13)
    tree = material.node_tree
    coord = tree.nodes.new("ShaderNodeTexCoord")
    coord.object = root
    coord.location = (-1010, 100)
    point = coord.outputs["Object"]
    cloud = texture(tree, point, (.74, 1.0, .91), 3.3, 4.2, "Nuvens minerais", 350)
    flecks = texture(tree, point, (1, 1, 1), 240, 2.5, "Granulação", -115)
    color = ramp(tree, cloud, ((.18, dark), (.84, light), (.52, middle)))
    speck = tree.nodes.new("ShaderNodeMapRange")
    speck.location = (-250, 40)
    speck.inputs["From Min"].default_value = .54
    speck.inputs["From Max"].default_value = .78
    speck.inputs["To Max"].default_value = .32 if backsplash else .44
    tree.links.new(flecks, speck.inputs["Value"])
    tint = tree.nodes.new("ShaderNodeMixRGB")
    tint.location = (220, 345)
    tint.inputs[2].default_value = rgba(dark)
    tree.links.new(speck.outputs["Result"], tint.inputs[0])
    tree.links.new(color, tint.inputs[1])
    tree.links.new(tint.outputs["Color"], shader.inputs["Base Color"])
    relief(tree, flecks, shader, .00105 if backsplash else .00062, .30)
    return material


def assign(obj, material):
    obj.data.materials.clear()
    obj.data.materials.append(material)


def bounds(objects):
    points = [obj.matrix_world @ Vector(corner) for obj in objects for corner in obj.bound_box]
    return tuple(tuple(limit(point[axis] for point in points) for axis in range(3)) for limit in (min, max))


def wood_uv(obj, horizontal=False):
    geometry = obj.data
    uv = geometry.uv_layers.active or geometry.uv_layers.new(name="Veio em metros")
    matrix = obj.matrix_world
    length = 0 if obj.dimensions.x >= obj.dimensions.y else 1
    normal_matrix = matrix.to_3x3().inverted_safe().transposed()
    for face in geometry.polygons:
        normal = normal_matrix @ face.normal
        axis = max(range(3), key=lambda dim: abs(normal[dim]))
        for index in face.loop_indices:
            p = matrix @ geometry.vertices[geometry.loops[index].vertex_index].co
            if axis == 2:
                u, v = p[1 - length], p[length]
            elif horizontal:
                u, v = p.z, p[1 - axis]
            else:
                u, v = p[1 - axis], p.z
            uv.data[index].uv = (u, v)


def part(name, vertices, faces, material, root, collection, edge=0):
    geometry = bpy.data.meshes.new(name)
    geometry.from_pydata(vertices, [], faces)
    data = bmesh.new()
    data.from_mesh(geometry)
    bmesh.ops.recalc_face_normals(data, faces=list(data.faces))
    data.to_mesh(geometry)
    data.free()
    geometry.update()
    obj = bpy.data.objects.new(name, geometry)
    collection.objects.link(obj)
    obj.parent = root
    assign(obj, material)
    if edge:
        modifier = obj.modifiers.new("Raio do acabamento", "BEVEL")
        modifier.width = edge
        modifier.segments = 3
        modifier.harden_normals = True
    return obj


def box(name, lower, upper, material, root, collection, edge=0):
    x0, y0, z0 = lower
    x1, y1, z1 = upper
    vertices = [(x, y, z) for z in (z0, z1) for x, y in ((x0,y0), (x1,y0), (x1,y1), (x0,y1))]
    faces = [(0,3,2,1), (4,5,6,7), (0,1,5,4), (1,2,6,5), (2,3,7,6), (3,0,4,7)]
    return part(name, vertices, faces, material, root, collection, edge)


def waterfall(top, ends, material, root, collection):
    (x0, y0, top_bottom), (x1, y1, upper) = bounds([top])
    near, far = sorted(ends, key=lambda obj: obj.matrix_world.translation.y)
    near_lower, near_upper = bounds([near])
    far_lower, _ = bounds([far])
    z0 = min(near_lower[2], far_lower[2])
    near_inner, far_inner = near_upper[1], far_lower[1]
    profile = [(y0, z0), (near_inner, z0), (near_inner, top_bottom), (far_inner, top_bottom),
               (far_inner, z0), (y1, z0), (y1, upper), (y0, upper)]
    vertices = [(x, y, z) for x in (x0, x1) for y, z in profile]
    count = len(profile)
    faces = [tuple(range(count)), tuple(range(count, 2 * count))]
    for index in range(count):
        after = (index + 1) % count
        faces.append((index, after, after + count, index + count))
    part("Ilha · placa de quartzo com laterais em cascata", vertices, faces, material, root, collection, .003)
    for original in [top, *ends]:
        bpy.data.objects.remove(original, do_unlink=True)


def refine_joinery(root, collection):
    oak = oak_finish()
    quart = mineral_finish(root)
    mineral = mineral_finish(root, backsplash=True)
    gap, _ = finish("Cavas · sombra marrom profunda", "3E3228", .75)
    bronze, _ = finish("Cavas · perfil em bronze acetinado", "897054", .36, metallic=.67)
    satin, _ = finish("Espelhos dos nichos · bronze suave", "C7B5A1", .20, metallic=.89, coat=.18)
    diffuser, shader = finish("Difusor do perfil · acrílico âmbar", "FFF2DD", .48)
    shader.inputs["Emission Color"].default_value = rgba("FFD5A0")
    shader.inputs["Emission Strength"].default_value = 2.1
    originals = [obj for obj in root.children if obj.type == "MESH"]
    top = next(obj for obj in originals if obj.name.startswith("Tampo da ilha"))
    ends = [obj for obj in originals if obj.name.startswith("Fechamento lateral da ilha")]
    wall = next(obj for obj in originals if obj.name.startswith("Faixa de backsplash"))
    tiles = [obj for obj in originals if obj.name.startswith("Azulejo creme do backsplash")]
    (x0, _, z0), (_, _, z1) = bounds([wall])
    (_, y0, _), (x1, y1, _) = bounds(tiles)
    box("Backsplash · placa mineral contínua", (x0, y0, z0), (x1, y1, z1), mineral, root, collection, .0012)

    for obj in originals:
        name = obj.name
        if name.startswith(("Espelho do nicho superior", "Fundo espelhado do retorno")):
            assign(obj, satin)
        elif name.startswith(("Tampo do retorno", "Continuous quartz countertop")):
            assign(obj, quart)
        elif name.startswith(("Cava horizontal", "Rodapé recuado bancada")):
            assign(obj, gap)
        elif name.startswith("Perfil metálico do puxador"):
            assign(obj, bronze)
        elif name.startswith("Armário aéreo do retorno"):
            (a, b, c), (d, e, f) = bounds([obj])
            box("Marcenaria do retorno · corpo do armário", (a, b, c), (d, e - .019, f), gap, root, collection, .0015)
            door = box("Marcenaria do retorno · porta em carvalho com folga",
                       (a + .002, e - .020, c + .003), (d - .002, e, f - .003), oak, root, collection, .002)
            bpy.context.view_layer.update()
            wood_uv(door)
            bpy.data.objects.remove(obj, do_unlink=True)
        elif name.startswith(DOORS) or obj.data.materials[0].name == "Quarter-sawn kitchen oak" or name.startswith(("Armários superiores claros", "Torre de fornos")):
            assign(obj, oak)
            wood_uv(obj, horizontal=name.startswith(("Prateleira", "Moldura de madeira")))

    for obj in [wall, *tiles]:
        bpy.data.objects.remove(obj, do_unlink=True)
    waterfall(top, ends, quart, root, collection)
    for center, size in (((2.245, -12.42, 1.566), (.013, 4.58, .008)),
                         ((5.32, -14.25, 1.897), (1.54, .013, .008))):
        extents = [tuple(value + sign * width / 2 for value, width in zip(center, size)) for sign in (-1, 1)]
        box("Perfil embutido de luz quente · difusor", *extents, diffuser, root, collection, .0012)
