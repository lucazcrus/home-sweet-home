"""Build the L desk, task chairs and the existing office joinery in Blender."""
import json
import math
from pathlib import Path
import sys

import bpy
from mathutils import Euler, Vector

sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"living-room"))
from collection import Item, export_asset_roots, pbr, point

TAU=math.tau
FIXED=("office-sage","office-shelves","office-door-frame","office-door-leaf")
FURNITURE=("office-desk","office-chair","office-chair-b")


def finishes():
    normals={}
    return {
        "oak":pbr("Natural oak veneer",(.655,.491,.339),.49,family="oak-veneer",
                  common=normals,variation=.11,strength=.026,coat=.11),
        "sage":pbr("Sage satin lacquer",(.466,.522,.437),.41,coat=.21),
        "brass":pbr("Satin brass knobs",(.66,.50,.28),.36,metal=.83),
        "dark":pbr("Dark graphite frame",(.076,.091,.094),.56,metal=.20),
        "rubber":pbr("Soft castor tyre",(.045,.049,.050),.88),
        "silver":pbr("Satin aluminium hardware",(.55,.60,.61),.34,metal=.79),
        "shell":pbr("Warm white chair shell",(.82,.815,.764),.44,coat=.16),
        "weave-white":pbr("Warm gray technical fabric",(.708,.710,.669),.88,
                          family="linen",common=normals,variation=.18,strength=.36,sheen=.22),
        "weave-dark":pbr("Graphite technical fabric",(.184,.203,.209),.91,
                         family="linen",common=normals,variation=.20,strength=.36,sheen=.20),
        "screen":pbr("Display glass",(.081,.139,.163),.25,metal=.14,coat=.56,emission=.045),
        "key":pbr("Matte keyboard caps",(.112,.124,.132),.69),
        "indicator":pbr("Small monitor status mark",(.57,.69,.60),.51,emission=.10),
        "stone":pbr("Pale threshold stone",(.82,.788,.71),.51,coat=.10),
    }


def radius(obj,size,segments=3):
    mod=obj.modifiers.new("Machined edge","BEVEL")
    mod.width,mod.segments=size,segments
    mod.harden_normals=True
    return obj


def block(item,name,x,y,z,w,h,d,finish,r=.004):
    a,b,c=w/2,h/2,d/2
    corners=[(x+i*a,y+j*b,z+k*c) for i,j,k in
             [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
    obj=item.mesh(name,corners,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),
                                (2,3,7,6),(3,0,4,7)],finish)
    for face in obj.data.polygons:
        face.use_smooth=False
    if r:
        radius(obj,min(r,w*.45,h*.45,d*.45))
    return obj


def build_desk(item,w,d,h):
    side=.70
    outline=[(-w/2,-d/2),(w/2,-d/2),(w/2,d/2),(w/2-side,d/2),
             (w/2-side,-d/2+side),(-w/2,-d/2+side)]
    count=len(outline)
    points=[(x,y,z) for y in (h-.069,h) for x,z in outline]
    faces=[tuple(reversed(range(count))),tuple(range(count,count*2))]
    faces.extend((i,(i+1)%count,(i+1)%count+count,i+count) for i in range(count))
    top=item.mesh("One continuous L-shaped desk top",points,faces,"oak",grain_axis="x")
    for face in top.data.polygons:
        face.use_smooth=False
    radius(top,.008,4)
    drawer_x=-w*.30
    drawer_z=-d/2+side/2
    block(item,"Recessed oak drawer carcass",drawer_x,.377,drawer_z,w*.344,.609,side*.926,"oak",.009)
    block(item,"Recessed drawer toe kick",drawer_x,.055,drawer_z,w*.314,.098,side*.844,"dark",.005)
    for i in range(3):
        y=.199+i*.179
        block(item,"Separate oak drawer front",drawer_x,y,-d/2+.022,w*.354,.168,.029,"oak",.005)
        block(item,"Satin recessed drawer pull",drawer_x,y+.048,-d/2+.006,w*.209,.012,.005,"dark",.004)
    for z in (-d*.35,d*.39):
        block(item,"Powder-coated steel desk leg",w*.34,(h-.069)/2,z,.041,h-.069,.042,"dark",.005)
        block(item,"Adjustable foot",w*.34,.013,z,.044,.023,.045,"rubber")
    for z in (-.05,.75):
        block(item,"Flat machined monitor foot",w*.28,h+.012,z,.205,.022,.233,"silver",.006)
        item.leg("Display riser",(w*.29,h+.018,z),(w*.307,h+.226,z),.015,.012,"dark")
        block(item,"Thin display housing",w*.31,h+.340,z,.039,.370,.600,"dark",.013)
        block(item,"Anti-glare display glass",w*.31-.0215,h+.347,z,.004,.323,.556,"screen",.002)
        block(item,"Monitor status light",w*.31-.0215,h+.174,z+.231,.004,.006,.019,"indicator",.0015)
        block(item,"Low-profile keyboard base",w*.115,h+.010,z,.181,.016,.378,"dark",.008)
        for row in range(5):
            for col in range(14):
                block(item,"Separate keyboard key",w*.115+(row-2)*.028,h+.023,
                      z+(col-6.5)*.024,.023,.009,.020,"key",.002)
        item.cushion("Ergonomic optical mouse",(w*.083,h+.022,z+.269),(.081,.041,.114),"dark",p=.48)


def build_chair(item,w,d,h,white):
    frame="shell" if white else "dark"
    textile="weave-white" if white else "weave-dark"
    item.lathe("Height-adjustment column",0,0,[(.078,.032),(.108,.041),(.215,.036),
               (.264,.027),(.360,.023),(.405,.021)],"silver")
    item.lathe("Lower tilt mechanism",0,.02,[(.348,.092),(.379,.078),(.411,.064)],"dark")
    for i in range(5):
        angle=TAU*i/5
        x,z=math.cos(angle)*w*.409,math.sin(angle)*d*.397
        item.leg("Tapered five-star arm",(x*.10,.096,z*.10),(x,.066,z),.025,.013,frame)
        item.leg("Castor fork",(x,.026,z),(x,.071,z),.012,.013,"dark")
        for s in (-1,1):
            start=(x+s*.010,.030,z)
            end=(x+s*.025,.030,z)
            item.leg("Twin castor wheel",start,end,.027,.027,"rubber")
    item.cushion("Contoured seat shell",(0,.417,-.027),(w*.91,.112,d*.84),frame,p=.47)
    item.cushion("Waterfall-edge fabric cushion",(0,.463,-.043),(w*.938,.107,d*.844),textile,p=.40)
    item.welt("Seat perimeter seam",0,.465,-.043,w*.935,d*.841,textile,.002,power=.40)
    for side in (-1,1):
        x=side*w*.454
        item.leg("Adjustable arm rest post",(x,.432,.036),(x,.638,-.014),.015,.013,frame)
        item.cushion("Arm rest pad",(x,.641,-.026),(.047,.037,.223),"dark",p=.44)
    item.leg("Tilt-back spine",(0,.367,.086),(0,.68,.221),.029,.025,frame)
    # A shaped shell and a separate padded front have different reflections.
    shell=item.cushion("Sculpted lumbar back shell",(0,.713,d*.306),(w*.852,.451,.076),frame,p=.37,tilt=-.18)
    pad=item.cushion("Shaped fabric back pad",(0,.720,d*.261),(w*.757,.399,.069),textile,p=.39,tilt=-.18)
    for obj in (shell,pad):
        for vertex in obj.data.vertices:
            x=vertex.co.x
            y=vertex.co.z
            vertex.co.y += .045*(abs(x)/(w/2))**1.7 + .023*math.exp(-((y-.63)/.09)**2)
        obj.data.update()


def timber_uv(obj):
    m=obj.matrix_world
    geom=obj.data
    uv=geom.uv_layers.new(name="Oak by metre")
    geom.uv_layers.active=uv
    geom.update()
    for polygon in geom.polygons:
        n=m.to_3x3() @ polygon.normal
        axis=max(range(3),key=lambda i:abs(n[i]))
        for loop in polygon.loop_indices:
            p=m @ geom.vertices[geom.loops[loop].vertex_index].co
            u,v=(p.y,p.x) if axis==2 else (p.z,p.y) if axis==0 else (p.z,p.x)
            if obj.name.startswith("Fundo em carvalho") and axis!=2:
                u,v=v,u
            uv.data[loop].uv=(u/.61,v/.61)
    for layer in list(geom.uv_layers):
        if layer!=uv:
            geom.uv_layers.remove(layer)


def refine_joinery(roots,m):
    bpy.context.view_layer.update()
    for root in roots:
        for obj in list(root.children):
            if obj.type!="MESH":
                continue
            original=obj.data.materials[0].name.split(".")[0]
            finish={"sage":"sage","oak":"oak","brass":"brass","black":"dark","counter":"stone"}[original]
            if obj.name.startswith("Porta verde emoldurada"):
                points=[obj.matrix_world @ Vector(corner) for corner in obj.bound_box]
                x0,x1=min(p.x for p in points),max(p.x for p in points)
                y0,y1=min(p.z for p in points),max(p.z for p in points)
                z0,z1=min(-p.y for p in points),max(-p.y for p in points)
                proxy=Item(root.name,m,root=root)
                width,height,depth=x1-x0,y1-y0,z1-z0
                cx,cy,cz=(x0+x1)/2,(y0+y1)/2,(z0+z1)/2
                rail=.039
                for sign in (-1,1):
                    block(proxy,"Sage door stile",cx,cy,cz+sign*(depth-rail)/2,width,height,rail,finish,.003)
                    block(proxy,"Sage door rail",cx,cy+sign*(height-rail)/2,cz,width,rail,depth-2*rail,finish,.003)
                block(proxy,"Sage recessed door panel",cx-.0045,cy,cz,width-.009,height-2*rail,depth-2*rail,finish,.0025)
                bpy.data.objects.remove(obj,do_unlink=True)
                continue
            obj.data.materials.clear()
            obj.data.materials.append(m[finish])
            if finish=="oak":
                timber_uv(obj)
            if obj.name.startswith(("Folha verde","Friso vertical","Prateleira verde","Estante verde","Batente","Verga")):
                radius(obj,.0022,2)


def arrange(roots):
    for key in ("office-sage","office-shelves"):
        obj=roots[key]
        obj.location=point(11.35+(.17 if key=="office-shelves" else 0),0,-5.45)
        obj.rotation_euler.z=-math.pi/2
    roots["office-door-leaf"].location=point(6.975,.065,1.99)
    roots["office-desk"].location=point(8.50,.085,3.69)
    roots["office-desk"].rotation_euler.z=-math.pi/2
    for key,x in (("office-chair",8.55),("office-chair-b",7.75)):
        roots[key].location=point(x,.085,3.52)
        roots[key].rotation_euler.z=-math.pi


def build(out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(out/"joinery.glb"))
    roots={key:bpy.data.objects[key] for key in FIXED}
    for item in roots.values():
        item.parent=None
    m=finishes()
    refine_joinery(roots.values(),m)
    dims=json.loads((out/"dimensions.json").read_text())
    for key in FURNITURE:
        item=Item(key,m)
        if key=="office-desk":
            build_desk(item,*dims[key])
        else:
            build_chair(item,*dims[key],key=="office-chair")
        roots[key]=item.root
    export_asset_roots(out/"office.glb",list(roots.values()))
    arrange(roots)
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.scene.unit_settings.system="METRIC"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                space=area.spaces.active
                space.shading.color_type="MATERIAL"
                space.region_3d.view_location=(8.32,-2.9,1.15)
                space.region_3d.view_rotation=Euler((math.radians(65),0,math.radians(25)),"XYZ").to_quaternion()
                space.region_3d.view_distance=5.2
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.wm.save_as_mainfile(filepath=str(out/"office.blend"),compress=True)


if __name__=="__main__":
    path,*flags=sys.argv[sys.argv.index("--")+1:]
    path=Path(path)
    if flags==["--from-blend"]:
        export_asset_roots(path/"office.glb",[bpy.data.objects[key] for key in FIXED+FURNITURE])
    elif not flags:
        build(path)
    else:
        raise ValueError("Unknown office export option")
