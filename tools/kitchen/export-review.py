"""Export the approved kitchen fittings from an open review file."""

from pathlib import Path
import sys

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "living-room"))

from review_export_materials import SURFACE_UV, TextureDomain, bake_maps, bake_plane, export_shader


OAK = "Carvalho natural · veio corrido e óleo acetinado"
STONE = "Quartzo marfim · superfície acetinada"
BACKSPLASH = "Revestimento mineral · argila quente"
STEEL = "Inox · escovado transversal"
FRIDGE_STEEL = "Inox · escovado no sentido da porta"
DOMAINS = {
    OAK: TextureDomain(1.0, 1.0),
    STONE: TextureDomain(1.30, 1.30, authored_uv=False),
    BACKSPLASH: TextureDomain(1.15, 1.25, across=1, along=2, authored_uv=False),
    STEEL: TextureDomain(.078, .56, across=2, along=0, authored_uv=False),
    FRIDGE_STEEL: TextureDomain(.078, .56, across=0, along=2, authored_uv=False),
}
LEGACY_MATERIAL_NAMES = {
    OAK: "Quarter-sawn kitchen oak",
    STONE: "Honed warm quartz",
    STEEL: "Directional satin stainless steel",
}
LIGHT_MATERIALS = {"Difusor do perfil · acrílico âmbar", "Difusor da coifa · opalino"}
GLAZING_OPACITY = {
    "Vidro temperado · coifa": .22,
    "Vidro fumê temperado · forno e micro-ondas": .74,
}
STOOL_KEYS = tuple(f"kitchen-stool-{index}" for index in range(1, 4))


def finish_name(material):
    return material.name.removesuffix(" (revisão)")


def tint_brushed_steel(material, shader):
    """Carry a restrained directional color variation through the same brush map."""
    nodes, links = material.node_tree.nodes, material.node_tree.links
    color = shader.inputs["Base Color"]
    height = shader.inputs["Normal"].links[0].from_node.inputs["Height"].links[0].from_socket
    tint = nodes.new("ShaderNodeValToRGB")
    links.new(height, tint.inputs[0])
    for factor, stop in zip((.976, 1.024), tint.color_ramp.elements):
        stop.color = (*[channel * factor for channel in color.default_value[:3]], 1)
    links.new(tint.outputs["Color"], color)


def prepare_materials(sources):
    window = bpy.context.window
    original_scene = window.scene
    bake_scene = bpy.data.scenes.new("Amostras PBR da cozinha")
    bake_scene.render.engine = "CYCLES"
    bake_scene.cycles.samples = 1
    bake_scene.render.bake.margin = 0
    window.scene = bake_scene
    plane = bake_plane(bake_scene)
    converted = {}
    try:
        for source in sorted(sources, key=lambda material: material.name):
            name = source.name
            domain = DOMAINS.get(name)
            if not (domain or name in LIGHT_MATERIALS or name in GLAZING_OPACITY):
                converted[source] = source
                continue
            source.name = name + " (revisão)"
            exported = source.copy()
            exported.name = LEGACY_MATERIAL_NAMES.get(name, name)
            exported["reviewMaterial"] = name
            shader = exported.node_tree.nodes["Principled BSDF"]
            if domain:
                print(f"Preparando os mapas PBR de {name}", flush=True)
                if name in {STEEL, FRIDGE_STEEL}:
                    tint_brushed_steel(exported, shader)
                export_shader(exported, bake_maps(plane, exported, domain), domain)
            elif name in LIGHT_MATERIALS:
                exported["kitchenLight"] = True
            else:
                # Live lights and reflection shading remain in the viewer. Avoid a
                # separate transmission pass over the entire furnished scene.
                shader.inputs["Alpha"].default_value = GLAZING_OPACITY[name]
                shader.inputs["Transmission Weight"].default_value = 0
                exported.surface_render_method = "BLENDED"
            converted[source] = exported
    finally:
        window.scene = original_scene
        mesh = plane.data
        bpy.data.objects.remove(plane, do_unlink=True)
        bpy.data.meshes.remove(mesh)
        bpy.data.scenes.remove(bake_scene)
    return converted


def apply_uv(source, mesh, assembly_inverse):
    existing = mesh.uv_layers.active
    layer = existing or mesh.uv_layers.new(name=SURFACE_UV, do_init=False)
    layer.name = SURFACE_UV
    mesh.uv_layers.active = layer
    layer.active_render = True
    to_assembly = assembly_inverse @ source.matrix_world
    for face in mesh.polygons:
        name = finish_name(mesh.materials[face.material_index])
        domain = DOMAINS.get(name)
        if not domain or domain.authored_uv:
            continue
        # Countertops use continuous coordinates across their top and apron.
        mineral = name in {STONE, BACKSPLASH}
        normal = to_assembly.to_3x3() @ face.normal if mineral else face.normal
        perpendicular = max(range(3), key=lambda axis: abs(normal[axis]))
        axes = [axis for axis in range(3) if axis != perpendicular]
        along = domain.along if domain.along in axes else axes[-1]
        across = next(axis for axis in axes if axis != along)
        for index in face.loop_indices:
            point = mesh.vertices[mesh.loops[index].vertex_index].co
            if mineral:
                point = to_assembly @ point
            layer.data[index].uv = (point[across] / domain.width, point[along] / domain.length)
    for uv in list(mesh.uv_layers):
        if uv != layer:
            mesh.uv_layers.remove(uv)


def exportable(objects):
    return [object for object in objects if object.type in {"MESH", "CURVE"}]


def batch_parts(stage, parent, label, parts, finishes, to_local, assembly_inverse, depsgraph):
    batches = {}
    for source in parts:
        evaluated = source.evaluated_get(depsgraph)
        mesh = bpy.data.meshes.new_from_object(evaluated, preserve_all_data_layers=True, depsgraph=depsgraph)
        apply_uv(source, mesh, assembly_inverse)
        for index, material in enumerate(mesh.materials):
            mesh.materials[index] = finishes[material]
        copy = bpy.data.objects.new(source.name, mesh)
        stage.objects.link(copy)
        copy.parent = parent
        copy.matrix_local = to_local @ source.matrix_world
        batches.setdefault(tuple(mesh.materials), []).append(copy)
    for materials, objects in batches.items():
        bpy.ops.object.select_all(action="DESELECT")
        for object in objects:
            object.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1:
            bpy.ops.object.join()
        objects[0].name = f"{label} · {materials[0].name}"
    return [objects[0] for objects in batches.values()]


def export(destination):
    design = bpy.data.objects["Kitchen fittings"]
    layout_key = design["layoutKey"]
    accessories = bpy.data.collections["04 · Acessórios da bancada"]
    roots = {object["asset_id"]: object for object in bpy.data.collections["03 · Banquetas"].objects
             if "asset_id" in object}
    stools = [roots[key] for key in STOOL_KEYS]
    fittings = exportable([*design.children_recursive, *accessories.all_objects])
    prototype_parts = exportable(stools[0].children_recursive)
    selected = [*fittings, *prototype_parts]
    finishes = prepare_materials({slot.material for object in selected for slot in object.material_slots})
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    inverse = design.matrix_world.inverted()
    stage = bpy.data.collections.new("Exportação da cozinha aprovada")
    bpy.context.scene.collection.children.link(stage)

    assembly = bpy.data.objects.new("Kitchen assembly", None)
    stage.objects.link(assembly)
    assembly.matrix_world = design.matrix_world.copy()
    assembly["layoutKey"] = layout_key
    assembly["includesStools"] = True
    fitting_batches = batch_parts(stage, assembly, "Cozinha", fittings, finishes, inverse, inverse, depsgraph)
    prototype = []
    for index, stool in enumerate(stools):
        node = bpy.data.objects.new(stool.name, None)
        stage.objects.link(node)
        node.parent = assembly
        node.matrix_local = inverse @ stool.matrix_world
        node["assetKey"] = STOOL_KEYS[index]
        if index == 0:
            prototype = batch_parts(stage, node, "Banqueta", prototype_parts, finishes,
                                    stool.matrix_world.inverted(), inverse, depsgraph)
        else:
            # The review uses the same stool at three placements. Share its
            # rendered mesh data instead of encoding it three times.
            for batch in prototype:
                copy = bpy.data.objects.new(batch.name, batch.data)
                stage.objects.link(copy)
                copy.parent = node
                copy.matrix_local = batch.matrix_local.copy()

    count = sum(len(object.data.loop_triangles) for object in fitting_batches + prototype)
    print(f"{len(fitting_batches)} lotes de marcenaria e acessórios; {len(prototype)} lotes por banqueta; "
          f"{count:,} triângulos únicos.", flush=True)
    bpy.ops.object.select_all(action="DESELECT")
    for object in stage.objects:
        object.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(destination), export_format="GLB", use_selection=True, export_extras=True,
        export_lights=False, export_cameras=False, export_meshopt_compression_enable=True,
    )


if __name__ == "__main__":
    target, = sys.argv[sys.argv.index("--") + 1:]
    export(Path(target))
