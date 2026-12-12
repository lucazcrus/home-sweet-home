"""Bake the reviewed Blender surfaces into packed glTF textures.

The source scene's materials stay untouched. Directional finishes use
metric UVs, and the rug gets its own bounded UVs for the dyed border.
"""

from dataclasses import dataclass

import bpy
import numpy as np


@dataclass(frozen=True)
class TextureDomain:
    width: float
    length: float
    across: int = 0
    along: int = 1
    authored_uv: bool = True
    bounded: bool = False


WOOD = {
    "Carvalho oleado · fibras no sentido do tampo": TextureDomain(.38, .79, 1, 0, False),
    "Carvalho oleado · fibras no sentido do pé": TextureDomain(.34, .63, 0, 2, False),
    "Carvalho oleado · fibras no sentido da travessa": TextureDomain(.34, .73, 0, 1, False),
}
RUG_NAME = "Tapete • lã bouclé mesclada em areia"
DEFAULT_DOMAIN = TextureDomain(.156, .156)
SURFACE_UV = "Surface UV"


def texture_domain(material, mesh=None):
    name = material.name.removesuffix(" (fonte)")
    if name in WOOD:
        return WOOD[name]
    if name.startswith("Marcenaria • carvalho"):
        return TextureDomain(.52, .63)
    if name.startswith("Palhinha"):
        return TextureDomain(.24, .34)
    if name == RUG_NAME:
        coordinates = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
        mesh.vertices.foreach_get("co", coordinates)
        width, length, _ = np.ptp(coordinates.reshape(-1, 3), axis=0)
        return TextureDomain(width, length, authored_uv=False, bounded=True)
    return DEFAULT_DOMAIN


def prepare_uv(source, mesh):
    """Give the evaluated mesh the same UV domain used by its broad finish."""
    existing = mesh.uv_layers.get(SURFACE_UV)
    layer = existing or mesh.uv_layers.new(name=SURFACE_UV, do_init=False)
    mesh.uv_layers.active = layer
    layer.active_render = True
    domains = [texture_domain(material, mesh) if material else DEFAULT_DOMAIN for material in mesh.materials]
    bounded = any(domain.bounded for domain in domains)
    x_min = min(vertex[0] for vertex in source.bound_box) if bounded else 0
    y_min = min(vertex[1] for vertex in source.bound_box) if bounded else 0
    for face in mesh.polygons:
        domain = domains[face.material_index] if face.material_index < len(domains) else DEFAULT_DOMAIN
        # The reviewed rug surface uses a unique mesh for its pile.
        if domain.bounded:
            for index in face.loop_indices:
                point = mesh.vertices[mesh.loops[index].vertex_index].co
                layer.data[index].uv = ((point.x - x_min) / domain.width, (point.y - y_min) / domain.length)
            continue
        if existing and domain.authored_uv:
            continue
        perpendicular = max(range(3), key=lambda axis: abs(face.normal[axis]))
        axes = [axis for axis in range(3) if axis != perpendicular]
        along = domain.along if domain.along in axes else axes[-1]
        across = next(axis for axis in axes if axis != along)
        for index in face.loop_indices:
            point = mesh.vertices[mesh.loops[index].vertex_index].co
            layer.data[index].uv = (point[across] / domain.width, point[along] / domain.length)


def bake_plane(scene):
    mesh = bpy.data.meshes.new("Surface sample")
    mesh.from_pydata([(0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0)], [], [(0, 1, 2, 3)])
    layer = mesh.uv_layers.new(name=SURFACE_UV)
    for loop in mesh.loops:
        layer.data[loop.index].uv = mesh.vertices[loop.vertex_index].co.xy
    plane = bpy.data.objects.new("Surface sample", mesh)
    scene.collection.objects.link(plane)
    plane.select_set(True)
    scene.view_layers[0].objects.active = plane
    return plane


def configure_domain(nodes, links, domain):
    """Evaluate object coordinates along the same axes as the export UVs."""
    for coordinate in [node for node in nodes if node.type == "TEX_COORD"]:
        split = nodes.new("ShaderNodeSeparateXYZ")
        links.new(coordinate.outputs["UV"], split.inputs[0])
        object_output = coordinate.outputs["Object"]
        if object_output.is_linked:
            point = nodes.new("ShaderNodeCombineXYZ")
            for component, axis, length in zip(("X", "Y"), (domain.across, domain.along),
                                               (domain.width, domain.length)):
                meters = nodes.new("ShaderNodeMath")
                meters.operation = "MULTIPLY"
                links.new(split.outputs[component], meters.inputs[0])
                meters.inputs[1].default_value = length
                links.new(meters.outputs[0], point.inputs[axis])
            for link in tuple(object_output.links):
                links.new(point.outputs[0], link.to_socket)
        if domain.bounded:
            # Keep the designed border on normalized coordinates. Fine wool
            # detail is sampled in its original metric coordinates.
            destinations = tuple(link.to_socket for link in coordinate.outputs["UV"].links
                                 if link.to_node != split)
            metric = nodes.new("ShaderNodeVectorMath")
            metric.operation = "MULTIPLY"
            metric.inputs[1].default_value = (domain.width / .156, domain.length / .156, 1)
            links.new(coordinate.outputs["UV"], metric.inputs[0])
            for destination in destinations:
                links.new(metric.outputs[0], destination)
            for link in tuple(coordinate.outputs["Generated"].links):
                links.new(coordinate.outputs["UV"], link.to_socket)


def sample_map(nodes, image_node, name, size, *, data):
    image = bpy.data.images.new(name, size, size, alpha=False, float_buffer=data)
    if data:
        image.colorspace_settings.name = "Non-Color"
    image_node.image = image
    nodes.active = image_node
    bpy.ops.object.bake(type="EMIT")
    return image


def pixels_of(image):
    pixels = np.empty(image.size[0] * image.size[1] * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    return pixels.reshape(image.size[1], image.size[0], 4)


def soften_tile_edges(pixels):
    """Match neighboring tile edges over a narrow, cosine-filtered seam."""
    width = 10
    for image in (pixels, pixels.swapaxes(0, 1)):
        for index in range(width):
            amount = .25 * (1 + np.cos(np.pi * index / width))
            difference = (image[-index - 1] - image[index]) * amount
            image[index] += difference
            image[-index - 1] -= difference


def packed_map(name, rgb, *, data=True):
    image = bpy.data.images.new(name, rgb.shape[1], rgb.shape[0], alpha=False)
    if data:
        image.colorspace_settings.name = "Non-Color"
    rgba = np.ones((*rgb.shape[:2], 4), dtype=np.float32)
    rgba[..., :3] = rgb
    image.pixels.foreach_set(rgba.ravel())
    image.pack()
    return image


def normal_map(name, relief, domain, distance):
    if domain.bounded:
        y, x = np.gradient(relief)
    else:
        x = .5 * (np.roll(relief, -1, axis=1) - np.roll(relief, 1, axis=1))
        y = .5 * (np.roll(relief, -1, axis=0) - np.roll(relief, 1, axis=0))
    x *= distance * relief.shape[1] / domain.width
    y *= distance * relief.shape[0] / domain.length
    magnitude = np.sqrt(1 + x * x + y * y)
    return packed_map(name, .5 + .5 * np.stack((-x, -y, np.ones_like(x)), axis=-1) / magnitude[..., None])


def connect_value(links, source, target):
    if source.is_linked:
        links.new(source.links[0].from_socket, target)
    else:
        target.default_value = source.default_value


def bake_maps(plane, source, domain):
    graph = source.node_tree
    nodes, links = graph.nodes, graph.links
    shader = nodes.get("Principled BSDF")
    base_color, roughness = shader.inputs["Base Color"], shader.inputs["Roughness"]
    bump = shader.inputs["Normal"].links[0].from_node
    height = bump.inputs["Height"]
    distance = bump.inputs["Distance"].default_value * bump.inputs["Strength"].default_value
    size = 1024 if domain.bounded else 512
    color_image = None
    configure_domain(nodes, links, domain)
    output = nodes.get("Material Output")
    emit = nodes.new("ShaderNodeEmission")
    image_node = nodes.new("ShaderNodeTexImage")
    links.new(emit.outputs[0], output.inputs["Surface"])
    if plane.data.materials:
        plane.data.materials[0] = source
    else:
        plane.data.materials.append(source)
    if base_color.is_linked:
        connect_value(links, base_color, emit.inputs["Color"])
        color_image = sample_map(nodes, image_node, source.name + " · cor", size, data=False)
        if not domain.bounded:
            pixels = pixels_of(color_image)
            soften_tile_edges(pixels)
            color_image.pixels.foreach_set(pixels.ravel())
        color_image.pack()

    signals = nodes.new("ShaderNodeCombineColor")
    connect_value(links, roughness, signals.inputs["Green"])
    connect_value(links, height, signals.inputs["Red"])
    links.new(signals.outputs[0], emit.inputs["Color"])
    sampled = sample_map(nodes, image_node, "Roughness and relief sample", size, data=True)
    pixels = pixels_of(sampled)
    bpy.data.images.remove(sampled)
    if not domain.bounded:
        soften_tile_edges(pixels)
    baked_normal = normal_map(source.name + " · normal", pixels[..., 0], domain, distance)
    baked_roughness = (packed_map(source.name + " · rugosidade", np.repeat(pixels[::2, ::2, 1:2], 3, axis=2))
                        if roughness.is_linked else None)
    return color_image, baked_normal, baked_roughness


def export_shader(source, maps, domain):
    graph = source.node_tree
    nodes, links = graph.nodes, graph.links
    shader, output = nodes.get("Principled BSDF"), nodes.get("Material Output")
    for node in list(nodes):
        if node not in (shader, output):
            nodes.remove(node)
    links.new(shader.outputs[0], output.inputs["Surface"])

    def image_node(image):
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        node.extension = "EXTEND" if domain.bounded else "REPEAT"
        return node

    base, normal, roughness = maps
    if base:
        links.new(image_node(base).outputs["Color"], shader.inputs["Base Color"])
    tangent = nodes.new("ShaderNodeNormalMap")
    links.new(image_node(normal).outputs["Color"], tangent.inputs["Color"])
    links.new(tangent.outputs["Normal"], shader.inputs["Normal"])
    if roughness:
        channels = nodes.new("ShaderNodeSeparateColor")
        links.new(image_node(roughness).outputs["Color"], channels.inputs["Color"])
        links.new(channels.outputs["Green"], shader.inputs["Roughness"])


def prepare_materials(sources):
    """Return export materials, preserving authored PBR constants and naming."""
    window = bpy.context.window
    original_scene = window.scene
    bake_scene = bpy.data.scenes.new("Material bake")
    bake_scene.render.engine = "CYCLES"
    bake_scene.cycles.samples = 1
    bake_scene.render.bake.margin = 0
    window.scene = bake_scene
    plane = bake_plane(bake_scene)
    converted = {}
    try:
        for source in sorted(sources, key=lambda material: material.name):
            if not source.use_nodes:
                converted[source] = source
                continue
            shader = source.node_tree.nodes.get("Principled BSDF")
            normal = shader.inputs["Normal"] if shader else None
            if not (normal and normal.is_linked and normal.links[0].from_node.type == "BUMP"):
                converted[source] = source
                continue
            print(f"Baking {source.name}", flush=True)
            # Export uses the descriptive names from the approval file. The
            # background process never saves the renamed source datablocks.
            name = source.name
            rug_mesh = next((obj.data for obj in original_scene.objects if obj.type == "MESH"
                            and source in list(obj.data.materials)), None) if name == RUG_NAME else None
            domain = texture_domain(source, rug_mesh)
            source.name = name + " (fonte)"
            material = source.copy()
            material.name = name
            baked = bake_maps(plane, material, domain)
            export_shader(material, baked, domain)
            if name.startswith(("Estofados", "Manta", "Cadeira · linho")):
                material["physicalSurface"] = "fabric"
            elif domain.bounded:
                material["physicalSurface"] = "rug"
            converted[source] = material
    finally:
        window.scene = original_scene
        mesh = plane.data
        bpy.data.objects.remove(plane, do_unlink=True)
        bpy.data.meshes.remove(mesh)
        bpy.data.scenes.remove(bake_scene)
    return converted
