"""Export the approved guest bed and nightstand as local-space glTF assets."""

from hashlib import sha256
from pathlib import Path
import sys

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "living-room"))

from review_export_materials import DEFAULT_DOMAIN, SURFACE_UV, TextureDomain, bake_maps, bake_plane, export_shader


ASSET_KEYS = ("guest-bed", "guest-night")
WOOD_DOMAIN = TextureDomain(.52, .63)


def reviewed_assets():
    for key in ASSET_KEYS:
        matches = [obj for obj in bpy.context.scene.objects if obj.get("asset_id") == key]
        if len(matches) != 1 or matches[0].type != "EMPTY":
            raise ValueError(f"Esperada uma raiz editável para {key}")
        root = matches[0]
        parts = [part for part in root.children_recursive if part.type in {"MESH", "CURVE"}]
        if not parts:
            raise ValueError(f"Geometria vazia para {key}")
        root.name = f"{key} · revisão Blender"
        yield key, root.matrix_world.inverted(), parts


def bake_finishes(sources):
    window = bpy.context.window
    review_scene = window.scene
    bake_scene = bpy.data.scenes.new("Amostras PBR dos hóspedes")
    bake_scene.render.engine = "CYCLES"
    bake_scene.cycles.samples = 1
    bake_scene.render.bake.margin = 0
    window.scene = bake_scene
    plane = bake_plane(bake_scene)
    finishes = {}
    normal_maps = {}
    try:
        for source in sorted(sources, key=lambda material: material.name):
            shader = source.node_tree.nodes.get("Principled BSDF")
            normal = shader.inputs["Normal"]
            if not normal.is_linked or normal.links[0].from_node.type != "BUMP":
                finishes[source] = source
                continue

            name = source.name
            domain = WOOD_DOMAIN if "carvalho" in name else DEFAULT_DOMAIN
            source.name = f"{name} (fonte dos hóspedes)"
            copy = source.copy()
            copy.name = name
            if domain == DEFAULT_DOMAIN:
                copy["physicalSurface"] = "fabric"
            print(f"Preparando os mapas PBR de {name}", flush=True)
            color_map, normal_map, roughness_map = bake_maps(plane, copy, domain)
            # Finishes with the same relief share one normal texture in the app.
            relief = sha256(normal_map.packed_file.data).digest()
            shared_normal = normal_maps.setdefault(relief, normal_map)
            if shared_normal != normal_map:
                bpy.data.images.remove(normal_map)
            export_shader(copy, (color_map, shared_normal, roughness_map), domain)
            finishes[source] = copy
    finally:
        window.scene = review_scene
        mesh = plane.data
        bpy.data.objects.remove(plane, do_unlink=True)
        bpy.data.meshes.remove(mesh)
        bpy.data.scenes.remove(bake_scene)
    return finishes


def optimize(parts):
    for part in parts:
        if part.type == "CURVE":
            # Keep the embroidery and piping paths at their approved radii.
            part.data.bevel_resolution = 0
        elif any(modifier.type == "SOLIDIFY" for modifier in part.modifiers):
            # Simplify the dense duvet grid after its thickness has been applied.
            decimate = part.modifiers.new("Triângulos para o app", "DECIMATE")
            decimate.ratio = .40
            decimate.use_collapse_triangulate = True


def add_asset(stage, key, to_local, parts, finishes, depsgraph):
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
        for index, material in enumerate(mesh.materials):
            mesh.materials[index] = finishes[material]
        mesh.transform(to_local @ part.matrix_world)
        copy = bpy.data.objects.new(part.name, mesh)
        stage.objects.link(copy)
        copy.parent = root
        batches.setdefault(tuple(mesh.materials), []).append(copy)

    for materials, objects in batches.items():
        primary = objects[0]
        if len(objects) > 1:
            bpy.ops.object.select_all(action="DESELECT")
            for obj in objects:
                obj.select_set(True)
            bpy.context.view_layer.objects.active = primary
            bpy.ops.object.join()
        primary.name = f"{key} · {materials[0].name}"

    triangles = sum(len(child.data.loop_triangles) for child in root.children)
    print(f"{key}: {triangles:,} triângulos em {len(batches)} lotes.", flush=True)


def export(destination):
    bpy.context.view_layer.update()
    assets = list(reviewed_assets())
    parts = [part for _, _, batch in assets for part in batch]
    finishes = bake_finishes({slot.material for part in parts for slot in part.material_slots})
    optimize(parts)
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    stage = bpy.data.collections.new("Exportação do quarto de hóspedes aprovado")
    bpy.context.scene.collection.children.link(stage)
    for key, to_local, batch in assets:
        add_asset(stage, key, to_local, batch, finishes, depsgraph)

    bpy.ops.object.select_all(action="DESELECT")
    for obj in stage.objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(destination), export_format="GLB", use_selection=True, export_extras=True,
        export_lights=False, export_cameras=False, export_animations=False, export_meshopt_compression_enable=True,
    )


if __name__ == "__main__":
    target, = sys.argv[sys.argv.index("--") + 1:]
    export(Path(target))
