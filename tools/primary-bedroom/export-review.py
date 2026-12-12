"""Export the approved bedroom furniture and fixed headboard as a local GLB."""

from pathlib import Path
import sys

import bpy
from mathutils import Matrix

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "living-room"))

from review_export_materials import SURFACE_UV, TextureDomain, bake_maps, bake_plane, export_shader


FURNITURE = ("suite-bed", "suite-night-a", "suite-night-b", "suite-lamp-a", "suite-lamp-b")
FIXED = "suite-headboard"
LAMP_SHADE = "Abajur · cúpula opalina"
HEADBOARD_DIFFUSER = "Cabeceira · difusor branco-quente"


def bedroom_assets():
    for key in (*FURNITURE, FIXED):
        source = bpy.data.objects[key]
        parts = list(source.children_recursive)
        if key == "suite-bed":
            parts.extend(bpy.data.objects["suite-bed-headboard"].children_recursive)
        transform = Matrix.Identity(4) if key == FIXED else source.matrix_world.inverted()
        yield key, transform, [part for part in parts if part.type in {"MESH", "CURVE"}]


def texture_domain(name):
    if name.startswith("Quarto · carvalho"):
        return TextureDomain(.52, .63)
    if name.startswith("Quarto · palha"):
        return TextureDomain(.24, .34)
    return TextureDomain(.156, .156)


def convert_finishes(sources):
    window = bpy.context.window
    review_scene = window.scene
    bake_scene = bpy.data.scenes.new("Amostras PBR do quarto")
    bake_scene.render.engine = "CYCLES"
    bake_scene.cycles.samples = 1
    bake_scene.render.bake.margin = 0
    window.scene = bake_scene
    plane = bake_plane(bake_scene)
    finishes = {}
    try:
        for source in sorted(sources, key=lambda material: material.name):
            name = source.name
            shader = source.node_tree.nodes.get("Principled BSDF")
            normal = shader.inputs["Normal"]
            if not (normal.is_linked and normal.links[0].from_node.type == "BUMP"):
                finishes[source] = source
                continue
            source.name = f"{name} (fonte do quarto)"
            material = source.copy()
            material.name = name
            if name.startswith(("Cama ·", "Edredom ·", "Colchão ·", "Fronhas ·",
                                "Almofada", "Manta de pé ·", "Cabeceira · linho")):
                material["physicalSurface"] = "fabric"
            domain = texture_domain(name)
            print(f"Preparando os mapas PBR de {name}", flush=True)
            export_shader(material, bake_maps(plane, material, domain), domain)
            finishes[source] = material
    finally:
        window.scene = review_scene
        sample = plane.data
        bpy.data.objects.remove(plane, do_unlink=True)
        bpy.data.meshes.remove(sample)
        bpy.data.scenes.remove(bake_scene)
    return finishes


def simplify(parts):
    for part in parts:
        if part.type == "CURVE":
            # Keep the paths, bevel width and stitches of the approved sewing.
            part.data.bevel_resolution = 0
        elif any(modifier.type == "SOLIDIFY" for modifier in part.modifiers):
            # Reduce only the dense cloth grids, retaining the rolled edges and
            # the separately modelled quilting, trim and fringe.
            reduce_faces = part.modifiers.new("Triângulos para o app", "DECIMATE")
            reduce_faces.ratio = .40
            reduce_faces.use_collapse_triangulate = True


def add_asset(stage, key, transform, parts, finishes, fixture_materials, depsgraph):
    root = bpy.data.objects.new(key, None)
    root["assetKey"] = key
    stage.objects.link(root)
    batches = {}
    for part in parts:
        mesh = bpy.data.meshes.new_from_object(part.evaluated_get(depsgraph),
                                               preserve_all_data_layers=True, depsgraph=depsgraph)
        uv = mesh.uv_layers.active
        if uv:
            uv.name = SURFACE_UV
            uv.active_render = True
        for index, source in enumerate(mesh.materials):
            mesh.materials[index] = fixture_materials.get((key, source), finishes[source])
        mesh.transform(transform @ part.matrix_world)
        copy = bpy.data.objects.new(part.name, mesh)
        stage.objects.link(copy)
        copy.parent = root
        batches.setdefault(tuple(mesh.materials), []).append(copy)

    for materials, objects in batches.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        primary = objects[0]
        bpy.context.view_layer.objects.active = primary
        if len(objects) > 1:
            bpy.ops.object.join()
        primary.name = f"{key} · {materials[0].name}"
        if fixture := materials[0].get("fixtureId"):
            primary["fixtureId"] = fixture

    triangles = sum(len(child.data.loop_triangles) for child in root.children)
    print(f"{key}: {triangles:,} triângulos em {len(batches)} lotes.", flush=True)


def export(destination):
    bpy.context.view_layer.update()
    assets = list(bedroom_assets())
    parts = [part for _, _, batch in assets for part in batch]
    finishes = convert_finishes({slot.material for part in parts for slot in part.material_slots})
    fixture_materials = {}
    shade = bpy.data.materials[LAMP_SHADE]
    for key in ("suite-lamp-a", "suite-lamp-b"):
        material = shade.copy()
        material.name = f"{LAMP_SHADE} ({key})"
        material["fixtureId"] = key
        fixture_materials[key, shade] = material
    bpy.data.materials[HEADBOARD_DIFFUSER]["fixtureId"] = "master-headboard"

    simplify(parts)
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    stage = bpy.data.collections.new("Exportação do quarto aprovado")
    bpy.context.scene.collection.children.link(stage)
    for key, transform, batch in assets:
        add_asset(stage, key, transform, batch, finishes, fixture_materials, depsgraph)

    bpy.ops.object.select_all(action="DESELECT")
    for obj in stage.objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(destination), export_format="GLB", use_selection=True, export_extras=True,
        export_lights=False, export_cameras=False, export_meshopt_compression_enable=True,
    )


if __name__ == "__main__":
    target, = sys.argv[sys.argv.index("--") + 1:]
    export(Path(target))
