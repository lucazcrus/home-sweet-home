"""Build the small, reproducible Blender -> Godot animation fixture.

Run from the repository root:
    blender --background --factory-startup --python tools/blender/create_pipeline_fixture.py

Only the GLB is written. No .blend dependency is required to run the application.
Validated with Blender 4.3.2. One Blender unit equals one meter.
"""

from __future__ import annotations

import math
from pathlib import Path

import bpy


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "godot/assets/pipeline/hinged_panel.glb"


def material(name: str, color: tuple[float, float, float, float], roughness: float,
             metallic: float = 0.0) -> bpy.types.Material:
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    result.diffuse_color = color
    result.use_backface_culling = True
    surface = result.node_tree.nodes.get("Principled BSDF")
    surface.inputs["Base Color"].default_value = color
    surface.inputs["Roughness"].default_value = roughness
    surface.inputs["Metallic"].default_value = metallic
    return result


def box(name: str, location: tuple[float, float, float],
        dimensions: tuple[float, float, float], surface: bpy.types.Material,
        parent: bpy.types.Object, bevel: float) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.data.name = name + "Mesh"
    obj.dimensions = dimensions
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(surface)
    obj.parent = parent
    bevel_modifier = obj.modifiers.new("EdgeBevel", "BEVEL")
    bevel_modifier.width = bevel
    bevel_modifier.segments = 3
    bpy.ops.object.modifier_apply(modifier=bevel_modifier.name)
    triangulate = obj.modifiers.new("ExportTriangles", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier=triangulate.name)
    return obj


def main() -> None:
    # Factory startup plus removal of unused data makes repeated exports stable.
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for collection in (bpy.data.meshes, bpy.data.materials, bpy.data.actions):
        for item in list(collection):
            collection.remove(item)

    scene = bpy.context.scene
    scene.name = "HomePipelineFixture"
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = 30
    scene.frame_start = 1
    scene.frame_end = 31

    root = bpy.data.objects.new("PipelineFixture", None)
    scene.collection.objects.link(root)
    root["fixture_version"] = 1
    root["units"] = "meters"
    root["purpose"] = "Blender import validation, not final living-room artwork"

    hinge = bpy.data.objects.new("Hinge", None)
    scene.collection.objects.link(hinge)
    hinge.parent = root
    hinge.rotation_mode = "XYZ"

    clay = material("Panel_Clay", (0.45, 0.23, 0.14, 1.0), 0.76)
    metal = material("Handle_Metal", (0.13, 0.15, 0.14, 1.0), 0.28, 0.8)
    panel = box("Panel_1m", (0.5, 0.0, 0.5), (1.0, 0.04, 1.0), clay, hinge, 0.008)
    panel["nominal_width_m"] = 1.0
    panel["nominal_height_m"] = 1.0
    box("Handle", (0.9, -0.0475, 0.5), (0.12, 0.055, 0.03), metal, hinge, 0.006)

    for frame, angle in ((1, 0.0), (31, -math.pi / 2.0)):
        hinge.rotation_euler.z = angle
        hinge.keyframe_insert(data_path="rotation_euler", frame=frame)
    hinge.animation_data.action.name = "Open"
    for curve in hinge.animation_data.action.fcurves:
        for point in curve.keyframe_points:
            # A linear clip makes reverse scrubbing and interruption predictable;
            # the Godot wrapper controls the easing of the open amount.
            point.interpolation = "LINEAR"
    scene.frame_set(1)

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(OUTPUT),
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_extras=True,
        export_materials="EXPORT",
        export_cameras=False,
        export_lights=False,
        export_animations=True,
        export_frame_range=True,
        export_force_sampling=True,
        export_animation_mode="ACTIONS",
        export_nla_strips=False,
        export_anim_single_armature=False,
    )
    print(f"Home pipeline fixture: {OUTPUT}")


if __name__ == "__main__":
    main()
