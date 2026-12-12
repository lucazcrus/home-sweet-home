"""Round-trip the existing coffee table and author its oak finish in Blender."""
import math
import sys

import bpy


def oak_finish(material):
    material.name = "Warm satin oak"
    material.use_nodes = True
    nodes = material.node_tree.nodes
    shader = nodes.get("Principled BSDF")
    shader.inputs["Metallic"].default_value = 0
    shader.inputs["Roughness"].default_value = 0.54
    shader.inputs["Coat Weight"].default_value = 0.12
    shader.inputs["Coat Roughness"].default_value = 0.38

    # Bake a periodic grain into a small embedded map. The input UVs use meters.
    size = 256
    image = bpy.data.images.new("Oak grain", size, size, alpha=False)
    pixels = []
    for y in range(size):
        v = math.tau * y / size
        for x in range(size):
            u = math.tau * x / size
            warp = 0.62 * math.sin(v) + 0.33 * math.sin(3 * v + 2 * u)
            grain = math.sin(27 * u + warp) + 0.34 * math.sin(71 * u + 2 * warp)
            variation = 1 + 0.07 * grain + 0.05 * math.sin(7 * u + math.sin(v))
            pixels.extend((0.66 * variation, 0.48 * variation, 0.32 * variation, 1))
    image.pixels.foreach_set(pixels)
    image.pack()

    # The primitive's vertex colors were used for batching the original finish.
    # Remove that tint so the texture defines the wood's base color.
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    material.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])


source, destination = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source)
oak = bpy.data.materials.get("oak")
if oak is None:
    raise RuntimeError("The source asset is missing its oak material")
oak_finish(oak)
for mesh in bpy.data.meshes:
    if list(mesh.materials) == [oak]:
        for color in list(mesh.color_attributes):
            mesh.color_attributes.remove(color)
bpy.ops.export_scene.gltf(
    filepath=destination, export_format="GLB", export_cameras=False,
    export_lights=False, export_normals=True,
)
