"""Editable local models for the Q990H set, Echo Dot and kitchen display."""
import math
from pathlib import Path
import sys

import bpy
from mathutils import Euler

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "living-room"))
from collection import Item, export_asset_roots, pbr, point

ASSETS = ("soundbar", "subwoofer", "rear-speaker", "echo-dot", "echo-show")


def finishes():
    relief = {}
    return {
        "case": pbr("Graphite satin polymer", (.046, .049, .057), .39, coat=.19),
        "edge": pbr("Dark anodized aluminium", (.072, .078, .092), .38, metal=.68),
        "grill": pbr("Perforated graphite grille", (.096, .100, .112), .60, metal=.46,
                     family="perforated-metal", variation=.46, strength=.12, common=relief),
        "knit": pbr("Graphite speaker knit", (.045, .052, .062), .84, sheen=.31,
                    family="linen", variation=.42, strength=.28, common=relief),
        "rubber": pbr("Soft black rubber", (.019, .020, .024), .84),
        "button": pbr("Control symbols", (.24, .27, .30), .61),
        "lens": pbr("Camera lens", (.039, .081, .10), .14, metal=.26, coat=.69),
        "screen": pbr("Echo Show display", (.025, .19, .23), .21, coat=.34, emission=.24),
        "dot-led": pbr("Echo Dot light ring", (.022, .14, .26), .25, emission=.32),
        "bar-led": pbr("Soundbar status indicator", (.09, .26, .32), .30, emission=.23),
    }


def box(item, label, centre, dimensions, material, radius=.004):
    x, y, z = centre
    dx, dy, dz = (length / 2 for length in dimensions)
    vertices = [(x+i*dx, y+j*dy, z+k*dz) for i, j, k in
                [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
    obj = item.mesh(label, vertices, [(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)], material)
    for face in obj.data.polygons:
        face.use_smooth = False
    bevel = obj.modifiers.new("Rounded manufacturing edge", "BEVEL")
    bevel.width, bevel.segments, bevel.harden_normals = min(radius, dx, dy, dz), 4, True
    return obj


def build_soundbar(item):
    # Eight-sided extrusion with the slanted ends from the front reference.
    corner = .039
    width, depth = 1.232, .138
    outline = [(-width/2+corner,-depth/2),(width/2-corner,-depth/2),(width/2,-depth/2+.031),
               (width/2,depth/2-.031),(width/2-corner,depth/2),(-width/2+corner,depth/2),
               (-width/2,depth/2-.031),(-width/2,-depth/2+.031)]
    obj = item.ring_mesh("Chamfered soundbar enclosure",
                         [[(x*scale, y, z*scale) for x,z in outline]
                          for y,scale in [(.003,.985),(.008,1),(.064,1),(.0708,.988)]], "grill")
    for face in obj.data.polygons:
        face.use_smooth = False
    box(item,"Upper-firing grille",(0,.070,-.003),(1.136,.0016,.093),"grill",.0007)
    for x in [-.42,.42]:
        box(item,"Rubber foot",(x,.0016,-.008),(.11,.0032,.073),"rubber",.0015)
    for x in [-.015,-.005,.005,.015]:
        box(item,"Top control",(x,.071,.051),(.006,.001,.005),"button",.0005)
    for x in [.414,.421,.428]:
        box(item,"Status light through grille",(x,.033,.069),(.0021,.0021,.0018),"bar-led",.0008)


def build_subwoofer(item):
    box(item,"Rounded sealed subwoofer cabinet",(0,.128,0),(.249,.243,.249),"case",.018)
    box(item,"Wrapped front panel",(0,.129,.121),(.220,.217,.010),"knit",.0045)
    for s in [-1,1]:
        box(item,"Side woofer cover",(s*.121,.129,0),(.008,.174,.170),"grill",.004)
    for x in [-.079,.079]:
        box(item,"Isolating foot",(x,.004,0),(.034,.008,.162),"rubber",.003)


def build_rear(item):
    box(item,"Rear channel rounded cabinet",(0,.101,.001),(.1295,.189,.136),"case",.011)
    box(item,"Rear channel front grille",(0,.105,.068),(.113,.171,.0044),"grill",.002)
    box(item,"Rear channel height grille",(0,.198,-.004),(.109,.006,.113),"grill",.0025)
    box(item,"Narrow lower satin trim",(0,.022,.068),(.099,.008,.005),"edge",.002)
    box(item,"Anti-slip foot",(0,.004,.001),(.111,.008,.101),"rubber",.003)


def build_dot(item):
    item.lathe("Rubber foot and lower shell",0,0,[(0,.025),(.002,.033),(.007,.038),
               (.015,.043),(.029,.0466),(.039,.043)],"case",64)
    item.lathe("Light guide at the base",0,0,[(.0048,.0366),(.0056,.0382),
               (.0081,.0404),(.009,.0401)],"dot-led",64)
    rings = []
    for row in range(27):
        t = row / 26
        ring = []
        for i in range(64):
            a = math.tau * i / 64
            bottom = -.58 + .19 * math.sin(a)
            phi = bottom + (math.pi/2 - bottom) * t
            ring.append((.05 * math.cos(phi) * math.cos(a), .047 + .0415 * math.sin(phi),
                         .05 * math.cos(phi) * math.sin(a)))
        rings.append(ring)
    item.ring_mesh("Seamless upholstered speaker dome", rings, "knit")
    for x, z in [(-.010,0),(.010,0),(0,-.010),(0,.010)]:
        item.lathe("Rubber top control",x,z,[(.086,.0027),(.088,.0034),(.089,.0025)],"rubber",18)


def build_show(item):
    item.cushion("Rounded speaker stand in graphite mesh",(0,.035,-.015),(.156,.070,.105),"knit",p=.59)
    box(item,"Base pad",(0,.002,-.017),(.102,.004,.062),"rubber",.002)
    # Screen and camera glazing are aligned to the same slightly tilted surface.
    angle = -.12
    def screen_part(label, x, y, z, dimensions, material, radius):
        surface = box(item,label,(0,0,0),dimensions,material,radius)
        py = .083+y*math.cos(angle)-z*math.sin(angle)
        pz = .035+y*math.sin(angle)+z*math.cos(angle)
        surface.location = point(x,py,pz)
        surface.rotation_euler.x = -angle
        return surface
    screen_part("Rounded graphite frame",0,0,0,(.200,.112,.014),"case",.007)
    screen_part("LCD glass",0,-.002,.008,(.188,.094,.003),"screen",.0014)
    screen_part("Centered camera",0,.050,.0088,(.005,.005,.002),"lens",.001)
    for x in [-.019,.018]:
        screen_part("Microphone port",x,.050,.008,(.002,.002,.0018),"rubber",.0008)


def build(output):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = finishes()
    roots = []
    for key, model in zip(ASSETS,(build_soundbar,build_subwoofer,build_rear,build_dot,build_show)):
        item = Item(key,m)
        model(item)
        roots.append(item.root)
    export_asset_roots(output / "devices.glb", roots)
    for obj, (x, z) in zip(roots,[(0,0),(.89,0),(-.85,0),(.22,.41),(-.22,.41)]):
        obj.location = point(x,0,z)
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.shading.color_type = "MATERIAL"
                view = area.spaces.active.region_3d
                view.view_rotation = Euler((math.radians(65),0,math.radians(-12))).to_quaternion()
                view.view_location = (0,0,.10)
                view.view_distance = 2.6
    bpy.ops.wm.save_as_mainfile(filepath=str(output / "media-devices.blend"), compress=True)


out, *args = sys.argv[sys.argv.index("--") + 1:]
output = Path(out)
if args == ["--from-blend"]:
    export_asset_roots(output / "devices.glb", [bpy.data.objects[key] for key in ASSETS])
elif not args:
    build(output)
else:
    raise ValueError("Unknown media export option")
