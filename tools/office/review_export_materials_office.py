"""Baked PBR finishes for the approved office assembly."""

import bpy

from review_export_materials import SURFACE_UV, TextureDomain, bake_maps, bake_plane, export_shader


DESK = "Carvalho oleado · tampo e gavetas"
EDGE = "Carvalho · lâmina da borda"
SHELVES = "Carvalho natural · veio longitudinal"
SAGE = "Laca sálvia acetinada · microtextura"
BRASS = "Latão escovado · poros finos"
RUG = "Tapete redondo · trama de lã"
DIFFUSER = "Difusor opalino · LED 2.700 K"
SOURCE_SUFFIX = " (fonte do escritório)"

LEGACY_NAMES = {
    DESK: "Natural oak veneer",
    "Linho técnico · areia": "Warm gray technical fabric",
    "Linho técnico · grafite quente": "Graphite technical fabric",
}
DOMAINS = {
    DESK: TextureDomain(.625, .625),
    EDGE: TextureDomain(.625, .625),
    SHELVES: TextureDomain(1, 1),
    SAGE: TextureDomain(.20, .20, authored_uv=False),
    BRASS: TextureDomain(.056, .13, across=1, along=0, authored_uv=False),
    RUG: TextureDomain(1.70, 1.70, authored_uv=False, bounded=True),
}
DEFAULT_DOMAIN = TextureDomain(.29, .29, authored_uv=False)


def material_name(material):
    return material.name.removesuffix(SOURCE_SUFFIX) if material else ""


def prepare_uv(source, mesh):
    """Keep the approved grain orientation and tile finishes in metric UVs."""
    existing = mesh.uv_layers.active
    layer = existing or mesh.uv_layers.new(name=SURFACE_UV, do_init=False)
    for unused in list(mesh.uv_layers):
        if unused != layer:
            mesh.uv_layers.remove(unused)
    layer.name = SURFACE_UV
    mesh.uv_layers.active = layer
    layer.active_render = True
    domains = [DOMAINS.get(material_name(material), DEFAULT_DOMAIN) for material in mesh.materials]
    for face in mesh.polygons:
        material = mesh.materials[face.material_index]
        domain = domains[face.material_index]
        name = material_name(material)
        # Packed linen already uses the approved textile UVs.
        if existing and (domain.authored_uv or name.startswith("Linho técnico ·")):
            continue
        if domain.bounded:
            for index in face.loop_indices:
                co = mesh.vertices[mesh.loops[index].vertex_index].co
                layer.data[index].uv = (co.x / domain.width + .5, co.y / domain.length + .5)
            continue
        perpendicular = max(range(3), key=lambda axis: abs(face.normal[axis]))
        axes = [axis for axis in range(3) if axis != perpendicular]
        along = domain.along if domain.along in axes else axes[-1]
        across = next(axis for axis in axes if axis != along)
        for index in face.loop_indices:
            co = mesh.vertices[mesh.loops[index].vertex_index].co
            layer.data[index].uv = (co[across] / domain.width, co[along] / domain.length)


def center_rug_sample(material, domain):
    # The Wave Texture forms rings about the object's origin. Evaluate the
    # sampled square about that same origin, so the rings remain centered.
    tree = material.node_tree
    coordinates = tree.nodes.get("Texture Coordinate").outputs["Object"]
    destinations = [link.to_socket for link in coordinates.links]
    shift = tree.nodes.new("ShaderNodeVectorMath")
    shift.operation = "SUBTRACT"
    shift.inputs[1].default_value = (domain.width / 2, domain.length / 2, 0)
    tree.links.new(coordinates, shift.inputs[0])
    for destination in destinations:
        tree.links.new(shift.outputs["Vector"], destination)


def prepare_materials(sources):
    """Convert only procedural finish graphs, reusing approved packed maps."""
    window = bpy.context.window
    original_scene = window.scene
    bake_scene = bpy.data.scenes.new("Amostras PBR do escritório")
    bake_scene.render.engine = "CYCLES"
    bake_scene.cycles.samples = 1
    bake_scene.render.bake.margin = 0
    window.scene = bake_scene
    plane = bake_plane(bake_scene)
    converted = {}
    try:
        for source in sorted(filter(None, sources), key=lambda material: material.name):
            name = source.name
            shader = source.node_tree.nodes.get("Principled BSDF") if source.use_nodes else None
            normal = shader.inputs["Normal"] if shader else None
            bake = normal and normal.is_linked and normal.links[0].from_node.type == "BUMP"
            if not (bake or name in LEGACY_NAMES or name == DIFFUSER):
                converted[source] = source
                continue
            source.name = name + SOURCE_SUFFIX
            material = source.copy()
            material.name = LEGACY_NAMES.get(name, name)
            material["reviewMaterial"] = name
            if name.startswith("Linho técnico ·"):
                material["physicalSurface"] = "fabric"
            if name == RUG:
                material["physicalSurface"] = "rug"
            if name == DIFFUSER:
                material["officeLight"] = True
            if bake:
                print(f"Preparando os mapas PBR de {name}", flush=True)
                domain = DOMAINS.get(name, DEFAULT_DOMAIN)
                if name == RUG:
                    center_rug_sample(material, domain)
                export_shader(material, bake_maps(plane, material, domain), domain)
            converted[source] = material
    finally:
        window.scene = original_scene
        mesh = plane.data
        bpy.data.objects.remove(plane, do_unlink=True)
        bpy.data.meshes.remove(mesh)
        bpy.data.scenes.remove(bake_scene)
    return converted
