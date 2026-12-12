"""Export the approved living-room furniture from an open review .blend."""

from pathlib import Path
import sys

import bpy
from mathutils import Matrix

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

from review_export_materials import prepare_materials, prepare_uv


REVIEW_IDS = {
    "sofa": "living-sofa",
    "armchair": "living-chair",
    "coffee-table": "living-coffee",
    "side-table": "living-side-table",
    "rug": "living-rug",
    "lamp": "living-lamp",
    "dining-table": "dining-table",
    "dining-chair": "chair-b-8.05",
    "tv-rack": "tv-rack",
    "dining-buffet": "dining-buffet",
}


def export_parts():
    sources = {obj["asset_id"]: obj for obj in bpy.context.scene.objects if "asset_id" in obj}
    for key, review_id in REVIEW_IDS.items():
        root = sources[review_id]
        yield key, root.matrix_world.inverted(), root.children_recursive
    fixtures = bpy.data.collections["Marcenaria, TV e luminárias"]
    pendant = [obj for obj in fixtures.objects if obj.name.startswith(("Pendente · ", "Canopla do pendente"))]
    if not pendant:
        raise ValueError("Pendente da revisão não encontrado")
    yield "dining-pendant", Matrix.Translation((-8.05, 14.60, -2.25)), pendant


def ribbon_mesh(mesh, strips):
    """Keep a modeled path and width with an open, double-sided surface."""
    uv = mesh.uv_layers.active
    vertex_uv = [None] * len(mesh.vertices)
    for loop in mesh.loops:
        vertex_uv[loop.vertex_index] = uv.data[loop.index].uv
    vertices, coords, faces = [], [], []
    for strip, reverse in strips:
        start = len(vertices)
        for index, (left, right) in enumerate(strip):
            for a, b in (left, right):
                vertices.append((mesh.vertices[a].co + mesh.vertices[b].co) / 2)
                coords.append((vertex_uv[a] + vertex_uv[b]) / 2)
            if index:
                n = start + 2 * (index - 1)
                face = (n, n + 1, n + 3, n + 2)
                faces.append(face[::-1] if reverse else face)
    result = bpy.data.meshes.new(mesh.name)
    result.from_pydata(vertices, [], faces)
    result.update()
    for material in mesh.materials:
        result.materials.append(material)
    out_uv = result.uv_layers.new(name=uv.name)
    for face in result.polygons:
        face.use_smooth = True
        for index in face.loop_indices:
            out_uv.data[index].uv = coords[result.loops[index].vertex_index]
    bpy.data.meshes.remove(mesh)
    return result


def cane_strips(source, mesh):
    # Each closed strip of the approved weave is generated with an eight-point cross-section.
    # Keep every over-under crossing and retain the gaps between strips.
    caps = sorted(min(face.vertices) for face in mesh.polygons if len(face.vertices) == 8)
    if not caps or len(caps) % 2 or caps[0] != 0 or caps[-1] != len(mesh.vertices) - 8:
        raise ValueError(f"Geometria inesperada na palhinha: {source.name}")
    vertical = "urdidura" in source.name
    for start, end in zip(caps[::2], caps[1::2]):
        yield [((i, i + 7), (i + 3, i + 4)) for i in range(start, end + 1, 8)], vertical


def rug_loops(mesh):
    # Preserve all wool loops and their arches, reducing only the sub-millimeter cross-section.
    if len(mesh.vertices) % 18:
        raise ValueError("Geometria inesperada nas laçadas do tapete")
    for start in range(0, len(mesh.vertices), 18):
        yield [((i, i), (i + 1, i + 2)) for i in range(start, start + 18, 3)], False


def evaluated_geometry(source, depsgraph):
    evaluated = source.evaluated_get(depsgraph)
    mesh = bpy.data.meshes.new_from_object(evaluated, preserve_all_data_layers=True, depsgraph=depsgraph)
    if source.name.startswith("Palhinha • "):
        mesh = ribbon_mesh(mesh, cane_strips(source, mesh))
    elif source.name.startswith("Laçadas de lã modeladas nas bordas"):
        mesh = ribbon_mesh(mesh, rug_loops(mesh))
    prepare_uv(source, mesh)
    return mesh


def add_asset(stage, key, to_local, parts, materials, depsgraph):
    root = bpy.data.objects.new(key, None)
    stage.objects.link(root)
    root["assetKey"] = key
    batches = {}
    for source in parts:
        if source.type not in {"MESH", "CURVE"}:
            continue
        mesh = evaluated_geometry(source, depsgraph)
        for index, material in enumerate(mesh.materials):
            mesh.materials[index] = materials[material]
        obj = bpy.data.objects.new(source.name, mesh)
        stage.objects.link(obj)
        obj.parent = root
        obj.matrix_local = to_local @ source.matrix_world
        batches.setdefault(tuple(mesh.materials), []).append(obj)

    for finished_materials, objects in batches.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        primary = objects[0]
        bpy.context.view_layer.objects.active = primary
        if len(objects) > 1:
            bpy.ops.object.join()
        primary.name = key + " · " + finished_materials[0].name

    triangles = sum(len(child.data.loop_triangles) for child in root.children)
    print(f"{key}: {triangles:,} triângulos em {len(batches)} lotes", flush=True)


def export(path):
    bpy.context.view_layer.update()
    assets = list(export_parts())
    materials = prepare_materials(
        {slot.material for _, _, parts in assets for obj in parts for slot in obj.material_slots}
    )
    # Keep the full stitch and pendant strand paths. Their bevels are under 6 mm.
    for _, _, parts in assets:
        for obj in parts:
            if obj.type == "CURVE":
                obj.data.bevel_resolution = 0
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    stage = bpy.data.collections.new("Exportação dos móveis aprovados")
    bpy.context.scene.collection.children.link(stage)
    for key, to_local, parts in assets:
        add_asset(stage, key, to_local, parts, materials, depsgraph)

    bpy.ops.object.select_all(action="DESELECT")
    for obj in stage.objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", use_selection=True,
        export_lights=False, export_cameras=False, export_extras=True,
        export_meshopt_compression_enable=True,
    )


if __name__ == "__main__":
    destination, = sys.argv[sys.argv.index("--") + 1:]
    export(Path(destination))
