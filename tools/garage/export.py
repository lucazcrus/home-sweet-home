"""Model two front assemblies against the existing, metre-scale car shells."""
import json
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Euler

LAYOUT = (
    ("tiggo", "Tiggo 5x", "Tiggo 5x · new fascia", -1.315),
    ("volvo", "Volvo EX30", "Volvo EX30 · new fascia", 1.315),
)


def linear(value):
    return value / 12.92 if value <= .04045 else ((value + .055) / 1.055) ** 2.4


def material(name, hex_color, roughness, metallic=0, coat=0, emission=0):
    rgb = (*[linear(int(hex_color[i:i + 2], 16) / 255) for i in (0, 2, 4)], 1)
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = rgb
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = rgb
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Coat Weight"].default_value = coat
    shader.inputs["Coat Roughness"].default_value = .19
    shader.inputs["Emission Color"].default_value = rgb
    shader.inputs["Emission Strength"].default_value = emission
    return mat


def collection(name):
    group = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(group)
    return group


def shell_depth(half, x, y):
    t = min(1, max(0, (y - .26) / .73))
    lateral = x / (.87 - .028 * (1 - t))
    return half - .14 * abs(lateral) ** 3 + .025 * math.sin(t * math.pi) * (1 - lateral ** 2)


class Parts:
    def __init__(self, name, half):
        self.group = collection(name)
        self.half = half

    def piece(self, name, contour, offset, thickness, mat, bevel=.002, depth_at=None):
        """Extrude a contour that follows the bumper, then bevel its perimeter."""
        distance = depth_at or (lambda x, y: shell_depth(self.half, x, y))
        # Blender Z is up; Three.js +Z (the nose) maps to Blender -Y.
        vertices = [(x, -(distance(x, y) + offset + dz), y)
                    for dz in (0, thickness) for x, y in contour]
        n = len(contour)
        faces = [tuple(reversed(range(n))), tuple(range(n, n * 2))]
        faces += [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
        return self.mesh(name, vertices, faces, mat, bevel)

    def mesh(self, name, vertices, faces, mat, bevel):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(vertices, [], faces)
        fixer = bmesh.new()
        fixer.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(fixer, faces=list(fixer.faces))
        fixer.to_mesh(mesh)
        fixer.free()
        mesh.materials.append(mat)
        obj = bpy.data.objects.new(name, mesh)
        self.group.objects.link(obj)
        if bevel:
            mod = obj.modifiers.new("Rounded moulded edges", "BEVEL")
            mod.width = bevel
            mod.segments = 2
            mod.affect = "EDGES"
            mod.harden_normals = True
        return obj

    def band(self, name, w0, w1, y0, y1, offset, thickness, mat, bevel=.002, depth_at=None):
        """Subdivide a wide curved strip so it cannot cut through the bumper."""
        depth = depth_at or (lambda x, y: shell_depth(self.half, x, y))
        columns = 20
        rows = max(1, math.ceil((y1 - y0) / .065))
        stride = columns + 1
        layer = stride * (rows + 1)
        vertices, faces = [], []
        for dz in (0, thickness):
            for j in range(rows + 1):
                t = j / rows
                y, width = y0 + (y1-y0) * t, w0 + (w1-w0) * t
                for i in range(stride):
                    x = (2 * i / columns - 1) * width
                    vertices.append((x, -(depth(x, y) + offset + dz), y))
        for j in range(rows):
            for i in range(columns):
                a = j * stride + i
                quad = (a, a+1, a+stride+1, a+stride)
                faces.append(tuple(reversed(quad)))
                faces.append(tuple(index + layer for index in quad))
        border = (list(range(stride)) +
                  [j * stride + columns for j in range(1, rows + 1)] +
                  [rows * stride + i for i in range(columns-1, -1, -1)] +
                  [j * stride for j in range(rows-1, 0, -1)])
        for a, b in zip(border, border[1:] + border[:1]):
            faces.append((a, b, b+layer, a+layer))
        return self.mesh(name, vertices, faces, mat, bevel)

    def tile(self, name, x, y, width, height, offset, thickness, mat, bevel=.002, depth_at=None):
        w, h = width / 2, height / 2
        if x == 0 and width >= .4:
            return self.band(name, w, w, y-h, y+h, offset, thickness, mat, bevel, depth_at)
        contour = [(x-w, y-h), (x, y-h), (x+w, y-h), (x+w, y+h), (x, y+h), (x-w, y+h)]
        return self.piece(name, contour, offset, thickness, mat, bevel, depth_at)


def frame(parts, name, outer, inner, offset, thickness, mat, depth_at=None):
    """A hollow rim formed by two continuous loops and four bevelled strips."""
    outer_bottom, outer_top, base, top = outer
    inner_bottom, inner_top, lo, hi = inner
    parts.band(name + " lower", outer_bottom, inner_bottom, base, lo,
               offset, thickness, mat, .002, depth_at)
    parts.band(name + " upper", inner_top, outer_top, hi, top,
               offset, thickness, mat, .002, depth_at)
    for side in (-1, 1):
        points = [(side * outer_bottom, base), (side * outer_top, top),
                  (side * inner_top, hi), (side * inner_bottom, lo)]
        parts.piece(name + " side", points, offset, thickness, mat, .002, depth_at)


def tiggo(half):
    parts = Parts("Tiggo 5x · new fascia", half)
    # The grille follows the flatter mounting plane used by the original badges and lamps.
    depth = lambda x, y: half - .102 * abs(x / .87) ** 3
    frame(parts, "Satin chrome grille surround", (.563, .628, .584, .920),
          (.537, .602, .608, .896), .031, .016, chrome, depth)
    parts.band("Recessed grille back", .543, .609, .604, .902, .027, .008, rubber, .002, depth)
    for row in range(6):
        y = .635 + row * .043
        for col in range(-7, 8):
            x = col * .071 + (.022 if row % 2 else 0)
            if abs(x) + .023 > .532 + (y - .608) * .18:
                continue
            parts.piece("Grille insert", [(x-.024,y-.005),(x+.011,y-.005),
                         (x+.024,y+.005),(x-.011,y+.005)], .042, .009, graphite, .002, depth)
    for y in (.845, .871):
        parts.tile("Upper grille blade", 0, y, 1.13, .013, .047, .012, chrome, .002, depth)
    parts.band("Lower intake channel", .490, .526, .304, .430, .007, .009, rubber)
    for col in range(-6, 7):
        parts.tile("Lower intake rib", col * .075, .369, .011, .083, .019, .008, graphite)
    parts.tile("Lower intake bridge", 0, .365, 1.009, .011, .017, .012, graphite)
    return parts.group


def volvo(half):
    parts = Parts("Volvo EX30 · new fascia", half)
    lamp_depth = lambda x, y: half + .005 - .099 * abs(x / .87) ** 3
    for side in (-1, 1):
        shape = [(side*x, y) for x, y in [(.408,.957),(.600,.987),(.864,.998),
                (.851,.898),(.813,.783),(.664,.783),(.655,.874),(.414,.882)]]
        parts.piece("Thor headlamp recessed housing", shape, .020, .010, optic, .004, lamp_depth)
        for i in range(6):
            x, y = side * (.445 + i * .069), .932 + i * .005
            parts.tile("Thor upper faceted LED carrier", x, y, .060, .030, .034, .012, glass_trim, .003, lamp_depth)
            parts.tile("Thor upper opal emitter", x, y+.001, .052, .020, .045, .006, led, .002, lamp_depth)
        for i in range(4):
            x, y = side * (.795 - i * .009), .911 - i * .034
            parts.tile("Thor vertical LED carrier", x, y, .042, .031, .034, .012, glass_trim, .003, lamp_depth)
            parts.tile("Thor vertical opal emitter", x, y, .031, .022, .045, .005, led, .002, lamp_depth)
        x = side * .795
        parts.tile("Vertical running-light recess", x, .635, .075, .192, .005, .012, optic, .006)
        for i in range(5):
            parts.tile("Vertical running-light lens", x, .573 + i * .031, .037, .022, .021, .010, led, .003)
    parts.band("Lower intake satin frame", .816, .714, .275, .543, .007, .010, graphite, .004)
    parts.band("Lower intake recessed core", .775, .673, .298, .514, .018, .009, rubber)
    for y, width in ((.318,1.50),(.366,1.47),(.415,1.42),(.465,1.38),(.503,1.34)):
        parts.tile("Sculpted horizontal intake vane", 0, y, width, .016, .028, .009, graphite, .003)
    return parts.group


def export(group, path, display_x=0):
    bpy.ops.object.select_all(action="DESELECT")
    # Join pieces per material only for the GLB. Keep editable parts in the .blend.
    copies = []
    for original in list(group.objects):
        obj = original.copy()
        obj.data = original.data.copy()
        group.objects.link(obj)
        obj.location.x -= display_x
        copies.append(obj)
    for obj in copies:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = copies[0]
    bpy.ops.object.convert(target="MESH")
    for mat in {obj.data.materials[0] for obj in copies}:
        bpy.ops.object.select_all(action="DESELECT")
        matching = [obj for obj in copies if obj.data.materials[0] == mat]
        for obj in matching:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = matching[0]
        copies = [obj for obj in copies if obj not in matching[1:]]
        if len(matching) > 1:
            bpy.ops.object.join()
        matching[0].name = mat.name + " | GLB"
    bpy.ops.object.select_all(action="DESELECT")
    for obj in copies:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path), use_selection=True, export_format="GLB",
                              export_cameras=False, export_lights=False)
    for obj in copies:
        bpy.data.objects.remove(obj, do_unlink=True)


def load_guide(path, label, x):
    existing = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    guide = collection(label + " · existing geometry (reference)")
    for obj in set(bpy.data.objects) - existing:
        for source in list(obj.users_collection):
            source.objects.unlink(obj)
        guide.objects.link(obj)
        if obj.parent is None:
            obj.location.x += x
        obj.hide_select = True


def build(path):
    global chrome, graphite, rubber, optic, glass_trim, led
    dimensions = json.loads((path / "dimensions.json").read_text())
    bpy.ops.wm.read_factory_settings(use_empty=True)
    chrome = material("Satin chrome", "b5bcc3", .26, .79, .16)
    graphite = material("Graphite moulding", "465058", .32, .46, .17)
    rubber = material("Recessed charcoal", "111518", .73)
    optic = material("Smoked lamp housing", "18242b", .29, .18, .20)
    glass_trim = material("Dark glass edge", "778f9f", .22, .30, .28)
    led = material("Cool opal LED", "e6f4ff", .23, .06, .17, .56)

    models = {"tiggo": tiggo, "volvo": volvo}
    for kind, label, _, x in LAYOUT:
        parts = models[kind](dimensions[kind]["length"] / 2)
        export(parts, path / (kind + "-front.glb"))
        for obj in parts.objects:
            obj.location.x += x
        load_guide(path / (kind + "-guide.glb"), label, x)

    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                view = area.spaces.active
                view.shading.color_type = "MATERIAL"
                view.region_3d.view_location = (0, -1.15, .9)
                view.region_3d.view_rotation = Euler((math.radians(82), 0, math.radians(-13)), "XYZ").to_quaternion()
                view.region_3d.view_distance = 7.3
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.wm.save_as_mainfile(filepath=str(path / "garage-fronts.blend"), compress=True)


if __name__ == "__main__":
    path, *options = sys.argv[sys.argv.index("--") + 1:]
    path = Path(path)
    if options == ["--from-blend"]:
        for kind, _, name, offset in LAYOUT:
            export(bpy.data.collections[name], path / (kind + "-front.glb"), offset)
    elif not options:
        build(path)
    else:
        raise ValueError("Unknown garage export option")
