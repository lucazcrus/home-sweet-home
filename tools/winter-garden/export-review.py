"""Export approved winter garden geometry and baked materials without saving the review."""

from pathlib import Path
import sys

import bmesh
import bpy
import numpy as np

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS / "living-room"))

from review_export_materials import (
    SURFACE_UV, TextureDomain, bake_plane, configure_domain, connect_value, export_shader,
    normal_map, packed_map, pixels_of, sample_map, soften_tile_edges,
)


TREE_COLOR = "Tons das folhas"
CROWN_NAME = "Copa da árvore do jardim de inverno"
TRUNK_NAME = "Tronco ramificado do jardim"


def texture_domain(material):
    name = material.name
    if name.startswith("Árvore · folha"):
        return TextureDomain(.030, .075, bounded=True)
    if name.startswith("Bordadura ·"):
        return TextureDomain(.030, .32, bounded=True)
    if name.startswith("Folhagem tropical ·"):
        return TextureDomain(.12, .31, bounded=True)
    if name.startswith("Parede ·"):
        return TextureDomain(.60, .46, 1, 2, authored_uv=False)
    if name.startswith("Árvore · casca"):
        return TextureDomain(.13, .40, 0, 2, authored_uv=False)
    if "carvalho" in name:
        return TextureDomain(.55, .55, authored_uv=False)
    return TextureDomain(.22, .22, authored_uv=False)


def tree_tint(source):
    colors = source.data.color_attributes[TREE_COLOR]
    tints = np.empty(len(colors.data) * 4, dtype=np.float32)
    colors.data.foreach_get("color", tints)
    return np.max(tints.reshape(-1, 4), axis=0)


def bake_signals(plane, finish, domain):
    graph = finish.node_tree
    nodes, links = graph.nodes, graph.links
    shader = nodes["Principled BSDF"]
    bump = shader.inputs["Normal"].links[0].from_node
    if not domain.authored_uv:
        configure_domain(nodes, links, domain)
    emit = nodes.new("ShaderNodeEmission")
    image_node = nodes.new("ShaderNodeTexImage")
    links.new(emit.outputs[0], nodes["Material Output"].inputs["Surface"])
    plane.data.materials.clear()
    plane.data.materials.append(finish)
    size = 384 if finish.name.startswith("Parede") else 256

    connect_value(links, shader.inputs["Base Color"], emit.inputs["Color"])
    color = sample_map(nodes, image_node, finish.name + " · cor", size, data=False)
    if not domain.bounded:
        pixels = pixels_of(color)
        soften_tile_edges(pixels)
        color.pixels.foreach_set(pixels.ravel())
    color.pack()

    signals = nodes.new("ShaderNodeCombineColor")
    connect_value(links, bump.inputs["Height"], signals.inputs["Red"])
    connect_value(links, shader.inputs["Roughness"], signals.inputs["Green"])
    detail = bump.inputs["Normal"].links[0].from_node if bump.inputs["Normal"].is_linked else None
    if detail and detail.type == "BUMP":
        connect_value(links, detail.inputs["Height"], signals.inputs["Blue"])
    links.new(signals.outputs[0], emit.inputs["Color"])
    sample = sample_map(nodes, image_node, "Relevo e rugosidade", size, data=True)
    pixels = pixels_of(sample)
    bpy.data.images.remove(sample)
    if not domain.bounded:
        soften_tile_edges(pixels)
    relief = pixels[..., 0] * bump.inputs["Distance"].default_value * bump.inputs["Strength"].default_value
    if detail and detail.type == "BUMP":
        relief += pixels[..., 2] * detail.inputs["Distance"].default_value * detail.inputs["Strength"].default_value
    normal = normal_map(finish.name + " · normal", relief, domain, 1)
    roughness = None
    if shader.inputs["Roughness"].is_linked:
        roughness = packed_map(finish.name + " · rugosidade", np.repeat(pixels[::2, ::2, 1:2], 3, axis=2))
    return color, normal, roughness


def bake_materials(sources, tint):
    window = bpy.context.window
    original_scene = window.scene
    scene = bpy.data.scenes.new("Amostras PBR do jardim")
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    scene.render.bake.margin = 0
    window.scene = scene
    plane = bake_plane(scene)
    converted = {}
    try:
        for material in sorted(sources, key=lambda item: item.name):
            shader = material.node_tree.nodes.get("Principled BSDF")
            if not shader or not shader.inputs["Normal"].is_linked:
                converted[material] = material
                continue
            finish = material.copy()
            domain = texture_domain(material)
            tree = material.name.startswith("Árvore · folha")
            if tree:
                links = finish.node_tree.links
                color_node = next(node for node in finish.node_tree.nodes if node.type == "VERTEX_COLOR")
                for link in tuple(color_node.outputs["Color"].links):
                    socket = link.to_socket
                    links.remove(link)
                    socket.default_value = tint
            print(f"PBR · {material.name}", flush=True)
            export_shader(finish, bake_signals(plane, finish, domain), domain)
            if tree:
                # Keep the original colour per leaf through glTF COLOR_0.
                shader = finish.node_tree.nodes["Principled BSDF"]
                graph = finish.node_tree
                base = shader.inputs["Base Color"]
                baked_map = base.links[0].from_socket
                vertex = graph.nodes.new("ShaderNodeVertexColor")
                vertex.layer_name = TREE_COLOR
                multiply = graph.nodes.new("ShaderNodeMixRGB")
                multiply.blend_type = "MULTIPLY"
                multiply.inputs[0].default_value = 1
                graph.links.new(baked_map, multiply.inputs[1])
                graph.links.new(vertex.outputs["Color"], multiply.inputs[2])
                graph.links.new(multiply.outputs[0], base)
            converted[material] = finish
    finally:
        window.scene = original_scene
        mesh = plane.data
        bpy.data.objects.remove(plane, do_unlink=True)
        bpy.data.meshes.remove(mesh)
        bpy.data.scenes.remove(scene)
    return converted


def map_uv(mesh):
    layer = mesh.uv_layers.active or mesh.uv_layers.new(name=SURFACE_UV, do_init=False)
    layer.name = SURFACE_UV
    layer.active_render = True
    domains = [texture_domain(material) for material in mesh.materials]
    for face in mesh.polygons:
        domain = domains[face.material_index]
        if domain.authored_uv:
            continue
        # Mineral faces and the bark use a consistent metric projection.
        for index in face.loop_indices:
            co = mesh.vertices[mesh.loops[index].vertex_index].co
            layer.data[index].uv = (co[domain.across] / domain.width, co[domain.along] / domain.length)


def prune_faces(mesh, discard):
    source = bmesh.new()
    try:
        source.from_mesh(mesh)
        removed = [face for face in source.faces if discard(face)]
        bmesh.ops.delete(source, geom=removed, context="FACES")
        source.to_mesh(mesh)
    finally:
        source.free()


def copy_part(part, root, stage, depsgraph):
    mesh = bpy.data.meshes.new_from_object(part.evaluated_get(depsgraph),
                                          preserve_all_data_layers=True, depsgraph=depsgraph)
    copy = bpy.data.objects.new(part.name + " · glTF", mesh)
    stage.objects.link(copy)
    copy.parent = root
    copy.matrix_local = part.matrix_world
    return copy


def set_materials(mesh, finishes):
    for index, source in enumerate(mesh.materials):
        mesh.materials[index] = finishes[source]


def join_parts(parts, name):
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    mesh = parts[0]
    if len(parts) > 1:
        bpy.context.view_layer.objects.active = mesh
        bpy.ops.object.join()
    mesh.name = name


def add_planting(parts, root, stage, finishes, depsgraph):
    # glTF loaders wrap multishader meshes, so use one directly wind-bent mesh
    # per material and consolidate the 17 plantings without changing placement.
    batches = {}
    for original in parts:
        indices = sorted({face.material_index for face in original.data.polygons})
        for index in indices:
            copy = copy_part(original, root, stage, depsgraph)
            material = copy.data.materials[index]
            prune_faces(copy.data, lambda face: face.material_index != index)
            copy.data.materials.clear()
            copy.data.materials.append(finishes[material])
            for polygon in copy.data.polygons:
                polygon.material_index = 0
            batches.setdefault(material, []).append(copy)
    for material, group in batches.items():
        join_parts(group, material.name)


def export(destination):
    bpy.context.view_layer.update()
    scene = bpy.context.scene
    groups = (
        ("winter-tree", "01 · Árvore existente", "garden"),
        ("winter-planting", "02 · Bordadura e folhagens tropicais existentes", "low"),
        ("winter-stonework", "03 · Seixos, passos e revestimento de pedra", None),
    )
    parts_by_group = {
        key: [part for part in scene.collection.children[name].all_objects if part.type == "MESH"]
        for key, name, _ in groups
    }
    source_colors = next(part for part in parts_by_group["winter-tree"] if TREE_COLOR in part.data.color_attributes)
    tint = tree_tint(source_colors)
    materials = {mat for parts in parts_by_group.values() for part in parts for mat in part.data.materials}
    finishes = bake_materials(materials, tint)
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    stage = bpy.data.collections.new("Exportação do jardim aprovado")
    scene.collection.children.link(stage)
    for key, _, wind in groups:
        root = bpy.data.objects.new(key, None)
        root["assetKey"] = key
        if wind:
            root["windProfile"] = wind
        stage.objects.link(root)
        if key == "winter-planting":
            add_planting(parts_by_group[key], root, stage, finishes, depsgraph)
        else:
            for part in parts_by_group[key]:
                copy = copy_part(part, root, stage, depsgraph)
                map_uv(copy.data)
                if part == source_colors:
                    copy.name = CROWN_NAME
                    attr = copy.data.color_attributes[TREE_COLOR]
                    tints = np.empty(len(attr.data) * 4, dtype=np.float32)
                    attr.data.foreach_get("color", tints)
                    tints.reshape(-1, 4)[:] /= tint
                    attr.data.foreach_set("color", tints)
                    copy.data.color_attributes.active_color = attr
                elif key == "winter-tree":
                    copy.name = TRUNK_NAME
                elif part.name.startswith("Seixos vermelhos"):
                    # The base covers each pebble's bottom cap.
                    prune_faces(copy.data, lambda face: len(face.verts) > 4)
                    copy["smallGravel"] = True
                if "quantidade" in part:
                    copy["quantidade"] = part["quantidade"]
                set_materials(copy.data, finishes)
        count = sum(len(part.data.loop_triangles) for part in root.children)
        print(f"{key}: {count:,} triângulos, {len(root.children)} malhas.", flush=True)

    bpy.ops.object.select_all(action="DESELECT")
    for obj in stage.objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(destination), export_format="GLB", use_selection=True, export_extras=True,
        export_lights=False, export_cameras=False, export_meshopt_compression_enable=True,
        export_vertex_color="ACTIVE",
    )


if __name__ == "__main__":
    output, = sys.argv[sys.argv.index("--") + 1:]
    export(Path(output))
