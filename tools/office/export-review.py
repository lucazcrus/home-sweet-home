"""Export the approved office furniture and fixed fittings from the review file."""

from pathlib import Path
import sys

import bpy
from mathutils import Matrix

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(TOOLS / "office"), str(TOOLS / "living-room")]


ROOTS = (
    "office-desk",
    "office-chair",
    "office-chair-b",
    "office-sage",
    "office-shelves",
    "office-door-frame",
    "office-door-leaf",
)
SMALL_BEVELS = ("Tecla com cantos moldados", "Capa rígida em tecido",
                "Lombada arredondada em tecido", "Miolo com recuo dos cortes de papel")


def office_assets():
    for key in ROOTS:
        source = bpy.data.objects[key]
        parts = [part for part in source.children_recursive if part.type in {"MESH", "CURVE"}]
        yield key, source.matrix_world.inverted(), parts
    rug = bpy.data.objects["Tapete circular com arremate elevado"]
    # The room's loose furniture rests on the editor's .085 m anchor. The
    # review rug was authored directly on the .055 m finish floor.
    floor_offset = Matrix.Translation((0, 0, -.03))
    yield "office-rug", floor_offset @ rug.matrix_world.inverted(), [rug]


def add_asset(stage, key, to_local, parts, finishes, prepare_uv, depsgraph):
    root = bpy.data.objects.new(key, None)
    root["assetKey"] = key
    stage.objects.link(root)
    batches = {}
    for part in parts:
        mesh = bpy.data.meshes.new_from_object(part.evaluated_get(depsgraph),
                                               preserve_all_data_layers=True, depsgraph=depsgraph)
        prepare_uv(part, mesh)
        for index, material in enumerate(mesh.materials):
            mesh.materials[index] = finishes[material]
        copy = bpy.data.objects.new(part.name, mesh)
        stage.objects.link(copy)
        copy.parent = root
        copy.matrix_local = to_local @ part.matrix_world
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

    triangles = sum(len(child.data.loop_triangles) for child in root.children)
    print(f"{key}: {triangles:,} triângulos em {len(batches)} lotes.", flush=True)


def export(destination, prepare_materials, prepare_uv):
    bpy.context.view_layer.update()
    assets = list(office_assets())
    parts = [part for _, _, batch in assets for part in batch]
    finishes = prepare_materials({slot.material for part in parts for slot in part.material_slots})
    for part in parts:
        if part.type == "CURVE" and part.name.startswith("Trama aberta ·"):
            # Keep every strand and gap. A four-sided cross-section is sufficient
            # at this diameter for an interactive view.
            part.data.bevel_resolution = 0
        if part.name.startswith(SMALL_BEVELS):
            for modifier in part.modifiers:
                if modifier.type == "BEVEL":
                    modifier.segments = 1
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    stage = bpy.data.collections.new("Exportação do escritório aprovado")
    bpy.context.scene.collection.children.link(stage)
    for key, to_local, batch in assets:
        add_asset(stage, key, to_local, batch, finishes, prepare_uv, depsgraph)

    bpy.ops.object.select_all(action="DESELECT")
    for obj in stage.objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(destination), export_format="GLB", use_selection=True, export_extras=True,
        export_lights=False, export_cameras=False, export_meshopt_compression_enable=True,
    )


if __name__ == "__main__":
    from review_export_materials_office import prepare_materials, prepare_uv

    target, = sys.argv[sys.argv.index("--") + 1:]
    export(Path(target), prepare_materials, prepare_uv)
