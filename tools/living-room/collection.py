"""Author editable living/dining furniture and bake local glTF PBR materials."""
import json
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

TAU = math.tau
ASSETS = ("sofa", "armchair", "coffee-table", "side-table", "rug", "lamp", "dining-table", "dining-chair")


def point(x, y, z):
    return (x, -z, y)


def signed_power(value, p):
    return math.copysign(abs(value)**p, value)


def image_map(name, pixels, size, normal=False):
    image = bpy.data.images.new(name, size, size, alpha=False)
    if normal:
        image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(pixels)
    image.pack()
    return image


def sample_surface(family, u, v):
    if family == "perforated-metal":
        row = v * 44
        x = (u * 44 + .5 * (int(row) % 2)) % 1 - .5
        y = row % 1 - .5
        return -math.exp(-18 * (x*x + y*y))
    if family == "oak-veneer":
        offset = .008 * math.sin(TAU * (v + 2*u)) + .004 * math.sin(TAU * (2*v - u))
        grain = u + offset + .014 * math.sin(TAU * (5*u + .17))
        growth_rings = math.cos(TAU * 17 * grain)
        latewood = max(0, growth_rings)**5
        growth_variation = .66 + .28 * math.sin(TAU * (7*u + v))
        tone = .21 * math.sin(TAU * (4*u + offset)) + .12 * math.cos(TAU * (9*u + v))
        pore = math.cos(TAU * (71*grain + .16*math.sin(TAU*v)))
        pore_length = max(0, math.sin(TAU * (11*v + 17*u)))
        return tone - .52 * latewood * growth_variation - .24 * max(0, pore)**4 * pore_length
    if family == "oak":
        warp = 1.6*math.sin(TAU*v)+1.2*math.sin(TAU*(2*v+u))+.65*math.sin(TAU*(3*u-2*v))
        latewood = math.sin(13*TAU*u+warp)
        pores = .21*math.sin(TAU*(43*u+2*v)+warp)+.12*math.sin(TAU*(79*u-3*v))
        medullary = .18*math.sin(TAU*(4*u+v))*math.sin(TAU*(6*u+3*v))
        return .43*latewood + pores + medullary
    weave = math.sin(27*TAU*u)*math.cos(25*TAU*v)
    threads = .42*math.sin(54*TAU*u+.30*math.sin(4*TAU*v))
    threads += .36*math.sin(50*TAU*v-.24*math.sin(6*TAU*u))
    return .40*weave+threads+.08*math.sin(TAU*(7*u+8*v))


def surface_maps(family, name, rgb, variation, strength, shared):
    size = 256
    c, n = [], []
    heights = [[sample_surface(family,x/size,y/size) for x in range(size)] for y in range(size)]
    for y in range(size):
        for x in range(size):
            h = heights[y][x]
            c.extend([max(0,min(1,value*(1+variation*h))) for value in rgb]+[1])
            if shared is None:
                dx = (heights[y][(x+1)%size]-heights[y][(x-1)%size])*strength
                dy = (heights[(y+1)%size][x]-heights[(y-1)%size][x])*strength
                inv = 1/math.sqrt(dx*dx+dy*dy+1)
                n.extend((.5-.5*dx*inv,.5-.5*dy*inv,.5+.5*inv,1))
    color = image_map(name+" · base color",c,size)
    normal = shared if shared is not None else image_map(family+" · tangent normal",n,size,normal=True)
    return color,normal


def pbr(name, rgb, roughness, *, family=None, variation=.10, strength=.32, common=None,
        metal=0, coat=0, sheen=0, emission=0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb,1)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    shader = nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*rgb,1)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Coat Weight"].default_value = coat
    shader.inputs["Coat Roughness"].default_value = .34
    shader.inputs["Sheen Weight"].default_value = sheen
    shader.inputs["Sheen Roughness"].default_value = .82
    shader.inputs["Emission Color"].default_value = (*rgb,1)
    shader.inputs["Emission Strength"].default_value = emission
    if family:
        shared = common.get(family)
        color, normal = surface_maps(family,name,rgb,variation,strength,shared)
        common[family] = normal
        base = nodes.new("ShaderNodeTexImage")
        base.image,base.label,base.location = color,"Baked color",(-670,240)
        relief = nodes.new("ShaderNodeTexImage")
        relief.image,relief.label,relief.location = normal,"Baked microgeometry",(-670,-100)
        normal_node = nodes.new("ShaderNodeNormalMap")
        normal_node.location = (-340,-80)
        links.new(base.outputs["Color"],shader.inputs["Base Color"])
        links.new(relief.outputs["Color"],normal_node.inputs["Color"])
        links.new(normal_node.outputs["Normal"],shader.inputs["Normal"])
    return mat


def materials():
    normal = {}
    return {
        "linen": pbr("Flax linen",(.80,.73,.61),.88,family="linen",variation=.15,common=normal,sheen=.25),
        "rust": pbr("Terra-cotta bouclé",(.63,.32,.218),.88,family="linen",variation=.21,common=normal,sheen=.22),
        "oat": pbr("Oat fabric and binding",(.70,.62,.50),.94,family="linen",variation=.18,common=normal,sheen=.12),
        "rug": pbr("Ivory loop-pile rug",(.80,.75,.64),.97,family="linen",variation=.16,common=normal,sheen=.13),
        "oak": pbr("Quarter-sawn white oak",(.68,.49,.32),.49,family="oak",variation=.105,strength=.12,common=normal,coat=.09),
        "dark": pbr("Charcoal powder coat",(.049,.051,.048),.70,metal=.12),
        "brass": pbr("Satin brass stem",(.61,.43,.23),.39,metal=.78),
        "opal": pbr("Warm opal ceramic",(.86,.73,.53),.29,coat=.23,emission=.16),
        "vase": pbr("Stoneware",(.68,.62,.51),.59,coat=.10),
        "paper": pbr("Book cover",(.36,.40,.34),.84),
    }


class Item:
    def __init__(self,key,m,root=None):
        if root is None:
            root = bpy.data.objects.new(key,None)
            root.empty_display_size = .12
            bpy.context.scene.collection.objects.link(root)
        self.root = root
        self.m = m

    def mesh(self,label,positions,faces,mat,closed=True,grain_axis=None):
        geom=bpy.data.meshes.new(label)
        geom.from_pydata([point(*xyz) for xyz in positions],[],faces)
        if closed:
            data=bmesh.new()
            data.from_mesh(geom)
            bmesh.ops.recalc_face_normals(data,faces=list(data.faces))
            data.to_mesh(geom)
            data.free()
        geom.update()
        obj=bpy.data.objects.new(label,geom)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent=self.root
        geom.materials.append(self.m[mat])
        uv=geom.uv_layers.new(name="Surface UV")
        scale=.59 if mat=="oak" else .156 if mat!="rug" else .24
        for face in geom.polygons:
            face.use_smooth=True
            axis=max(range(3),key=lambda i:abs(face.normal[i]))
            for index in face.loop_indices:
                p=geom.vertices[geom.loops[index].vertex_index].co
                if axis==2:
                    u,v=(p.y,p.x) if grain_axis=="x" else (p.x,p.y)
                elif axis==0:
                    u,v=p.y,p.z
                else:
                    u,v=p.x,p.z
                uv.data[index].uv=(u/scale,v/scale)
        return obj

    def ring_mesh(self,label,rings,mat,grain_axis=None):
        seg=len(rings[0])
        points=[point for ring in rings for point in ring]
        faces=[]
        for row in range(len(rings)-1):
            for i in range(seg):
                a=row*seg+i
                b=row*seg+(i+1)%seg
                faces.append((a,b,b+seg,a+seg))
        faces.extend([tuple(reversed(range(seg))),tuple(range(len(points)-seg,len(points)))])
        return self.mesh(label,points,faces,mat,grain_axis=grain_axis)

    def cushion(self,label,centre,dimensions,mat,p=.29,tilt=0):
        x,y,z=centre
        w,h,d=[n/2 for n in dimensions]
        def ring(t):
            size = max(.0002,math.cos(t))**p
            points=[]
            for j in range(44):
                a=TAU*j/44
                dx=w*size*signed_power(math.cos(a),p)
                dz=d*size*signed_power(math.sin(a),p)
                dy=h*signed_power(math.sin(t),p)
                dy += .0035*math.sin(3*a+2*t)*size if mat in ("linen","oat","rust") else 0
                points.append((x+dx,y+dy*math.cos(tilt)-dz*math.sin(tilt),z+dz*math.cos(tilt)+dy*math.sin(tilt)))
            return points
        angles = [-math.pi/2+i*math.pi/26 for i in range(27)]
        return self.ring_mesh(label,[ring(t) for t in angles],mat)

    def lathe(self,label,x,z,profile,mat,segments=48):
        rings=[[(x+r*math.cos(TAU*i/segments),y,z+r*math.sin(TAU*i/segments))
                for i in range(segments)] for y,r in profile]
        return self.ring_mesh(label,rings,mat)

    def leg(self,label,start,end,r1,r2,mat):
        a,b=Vector(start),Vector(end)
        direction=(b-a).normalized()
        reference=Vector((0,0,1)) if abs(direction.x)>.89 else Vector((1,0,0))
        x=direction.cross(reference).normalized()
        y=direction.cross(x)
        rings=[[tuple(center+radius*(x*math.cos(TAU*i/18)+y*math.sin(TAU*i/18))) for i in range(18)]
               for center,radius in ((a,r1),(a.lerp(b,.06),r1*1.13),(a.lerp(b,.94),r2),(b,r2*.85))]
        self.ring_mesh(label,rings,mat)

    def welt(self,label,x,y,z,w,d,mat,radius=.0022,power=.34):
        rings=[]
        for i in range(72):
            a=TAU*i/72
            dx=signed_power(math.cos(a),power)
            dz=signed_power(math.sin(a),power)
            rings.append([(x+dx*(w/2+radius*math.cos(TAU*j/6)),y+radius*math.sin(TAU*j/6),
                           z+dz*(d/2+radius*math.cos(TAU*j/6))) for j in range(6)])
        pts=[p for ring in rings for p in ring]
        faces=[(6*i+j,6*i+(j+1)%6,6*((i+1)%72)+(j+1)%6,6*((i+1)%72)+j)
               for i in range(72) for j in range(6)]
        self.mesh(label,pts,faces,mat)

    def polished_top(self,label,y,w,d,h,mat):
        rings=[]
        for yy,ss in [(y-h,.92),(y-.81*h,.982),(y-.62*h,1),(y-.20*h,1),(y-.05*h,.988),(y,.965)]:
            rings.append([(ss*w/2*signed_power(math.cos(TAU*i/64),.25),yy,
                           ss*d/2*signed_power(math.sin(TAU*i/64),.25)) for i in range(64)])
        obj=self.ring_mesh(label,rings,mat,grain_axis="x")
        for face in obj.data.polygons:
            if len(face.vertices)>8:
                face.use_smooth=False
        return obj


def build_sofa(item,w,d,h):
    item.cushion("Upholstered base", (0,.195,.015),(w,.28,d*.86),"linen",p=.19)
    for x in (-w*.425,w*.425):
        for z in (-d*.33,d*.35):
            item.leg("Inset feet",(x,0,z),(x,.097,z),.030,.032,"dark")
    item.leg("Chaise support",(-w*.31,0,-d*.52),(-w*.31,.15,-d*.49),.027,.030,"dark")
    item.cushion("Lower chaise foundation",(-w*.307,.222,-d*.303),(w*.37,.252,d*.78),"linen",p=.20)
    item.cushion("Back support", (0,.545,d*.348),(w*.978,.61,.238),"linen",p=.29,tilt=-.07)
    for side in (-1,1):
        item.cushion("Soft rolled arm",(side*w*.456,.466,.02),(w*.106,.343,d*.87),"linen",p=.36)
    for i in range(3):
        x=(i-1)*w*.295
        z=-d*.244 if i==0 else -d*.038
        width=w*.280
        depth=d*(.95 if i==0 else .66)
        item.cushion("Rolled cushion top", (x,.391,z),(width,.187,depth),"linen",p=.29)
        item.welt("Seat topstitch",x,.391,z,width*.997,depth*.997,"oat",.0026,power=.29)
        item.cushion("Loose sloped back cushion",(x,.650,d*.242),(w*.284,.378,.225),
                     "linen",p=.31,tilt=-.13)
    for x,z,angle in [(-w*.255,.095,-.19),(w*.275,.085,.20)]:
        item.cushion("Accent flax pillow",(x,.670,z),(.355,.35,.143),"oat",p=.43,tilt=angle)
    # The throw drops over the edge of the chaise, with folds continuing from seat to drop.
    coords=[]
    for row in range(31):
        t=row/30
        for col in range(22):
            u=col/21
            wave=math.sin(TAU*(3.1*u+.42*t))*.009 + .006*math.sin(TAU*(1.3*u-.62*t))
            drop=max(0,(t-.74)/.26)
            y=.515+wave-.245*drop**1.10
            z=-.30-.55*min(1,t/.74)-.015*drop
            coords.append((-w*.303+(u-.5)*.322,y,z+.009*math.sin(u*TAU*2)))
    faces=[(i+22*j,i+1+22*j,i+23+22*j,i+22+22*j) for j in range(30) for i in range(21)]
    blanket=item.mesh("Sculpted woven throw",coords,faces,"oat",closed=False)
    solid=blanket.modifiers.new("Woven edge thickness","SOLIDIFY")
    solid.thickness=.0038


def build_armchair(item,w,d,h):
    item.lathe("Recessed swivel plinth",0,.035,[(0,.20),(.022,.222),(.078,.213),(.12,.182)],"dark")
    item.cushion("Rounded lower upholstery",(0,.231,.058),(w*.87,.292,d*.91),"rust",p=.56)
    # Horseshoe-shaped back and arms are continuous. Their edge drops towards the opening.
    sections = 48
    rings=[]
    for j in range(14):
        b=TAU*j/14
        points=[]
        for i in range(sections+1):
            a=-1.86+3.72*i/sections
            raise_back=(.5+.5*math.cos(a))**1.7
            y=.485+.118*raise_back+(.126+.070*raise_back)*math.sin(b)
            w0=w*.400+.050*math.cos(b)
            d0=d*.350+.052*math.cos(b)
            points.append((w0*math.sin(a),y,.052+d0*math.cos(a)))
        rings.append(points)
    points=[p for ring in rings for p in ring]
    stride=sections+1
    faces=[]
    for j in range(len(rings)):
        k=(j+1)%len(rings)
        faces.extend([(j*stride+i,j*stride+i+1,k*stride+i+1,k*stride+i) for i in range(sections)])
    faces.extend([tuple(j*stride for j in range(len(rings))),tuple(j*stride+sections for j in range(len(rings)))])
    item.mesh("Sculpted continuous arm and back",points,faces,"rust")
    item.cushion("Separate plush seat",(0,.367,-.059),(w*.80,.155,d*.78),"rust",p=.51)
    item.welt("Seat perimeter seam",0,.367,-.059,w*.799,d*.778,"rust",.0022,power=.51)


def build_table(item,w,d,h,dining=False):
    item.polished_top("Rounded solid oak top",h,w,d,.061 if dining else .069,"oak")
    for side in (-1,1):
        for end in (-1,1):
            item.leg("Tapered solid-oak leg",(side*w*.365,0,end*d*.341),
                     (side*w*.323,h-.063,end*d*.276),.020 if dining else .025,.034,"oak")
    if dining:
        item.lathe("Turned stoneware centrepiece",0,0,[(h,.061),(h+.018,.073),(h+.09,.075),
                    (h+.149,.051),(h+.174,.034),(h+.169,.028),(h+.079,.034)],"vase")
    else:
        book=item.cushion("Clothbound art book",(w*.16,h+.021,.03),(.29,.035,.211),"paper",p=.19)
        book.rotation_euler.z=-.08
        item.lathe("Small stoneware candle vessel",-.225,.015,[(h,.041),(h+.006,.048),
                    (h+.085,.049),(h+.090,.045),(h+.082,.04)],"vase")
        item.lathe("Wax insert",-.225,.015,[(h+.081,.038),(h+.083,.039)],"opal")


def build_dining_chair(item,w,d,h):
    for side in (-1,1):
        for end in (-1,1):
            item.leg("Angled oak spindle",(side*w*.41,0,end*d*.385),
                     (side*w*.339,.445,end*d*.307),.012,.022,"oak")
        item.leg("Short back post",(side*w*.362,.403,d*.295),
                 (side*w*.38,.741,d*.412),.021,.018,"oak")
    item.cushion("Oak seat rail",(0,.401,-.004),(w*.918,.067,d*.89),"oak",p=.23)
    item.cushion("Linen upholstered seat",(0,.450,-.018),(w*.884,.071,d*.854),"linen",p=.31)
    item.welt("Upholstery seam",0,.451,-.018,w*.877,d*.849,"oat",.0018)
    obj=item.cushion("Steam-bent oak backrest",(0,.718,d*.353),(w*.968,.211,.054),"oak",p=.29)
    for vertex in obj.data.vertices:
        vertex.co.y += .060*(abs(vertex.co.x)/(w/2))**2
    obj.data.update()


def build_other(item,key,w,d,h):
    if key=="side-table":
        item.lathe("Rounded circular table top",0,0,[(h-.066,w*.458),(h-.052,w*.492),
                    (h-.019,w*.500),(h-.006,w*.483),(h,w*.455)],"oak",64)
        item.lathe("Turned oak pedestal",0,0,[(0,w*.286),(.021,w*.303),(.062,w*.271),
                    (h*.27,w*.177),(h*.65,w*.125),(h-.045,w*.12)],"oak")
    elif key=="rug":
        item.polished_top("Bound loop-pile rug",.013,w,d,.024,"rug")
        item.welt("Woven rug edge",0,.009,0,w*.978,d*.976,"oat",.006,power=.25)
    else:
        item.lathe("Brass foot",0,0,[(0,w*.29),(.008,w*.34),(.032,w*.32),(.045,w*.252)],"brass")
        item.lathe("Turned brass stem",0,0,[(.04,.030),(.075,.024),(.19,.018),(.213,.021)],"brass")
        item.lathe("Glazed mushroom shade",0,0,[(.191,w*.442),(.202,w*.49),(.221,w*.482),
                    (.248,w*.443),(.28,w*.348),(.311,w*.199),(h,w*.018)],"opal",64)
        item.lathe("Porcelain diffuser",0,0,[(.187,w*.439),(.196,w*.450)],"opal")


def export_asset_roots(path, roots):
    """Batch by material for Three.js while keeping the source objects editable."""
    stage=bpy.data.collections.new("Export staging")
    bpy.context.scene.collection.children.link(stage)
    bpy.context.view_layer.update()
    depsgraph=bpy.context.evaluated_depsgraph_get()
    for original in roots:
        root=bpy.data.objects.new(original.name+" · export",None)
        stage.objects.link(root)
        root["assetKey"]=original.name
        buckets = {}
        for child in original.children:
            if child.type!="MESH":
                continue
            evaluated=child.evaluated_get(depsgraph)
            mesh=bpy.data.meshes.new_from_object(evaluated,depsgraph=depsgraph)
            obj=bpy.data.objects.new(child.name,mesh)
            stage.objects.link(obj)
            obj.parent=root
            obj.matrix_local=original.matrix_world.inverted() @ child.matrix_world
            buckets.setdefault(tuple(mesh.materials),[]).append(obj)
        for mat,objects in buckets.items():
            bpy.ops.object.select_all(action="DESELECT")
            for obj in objects:
                obj.select_set(True)
            bpy.context.view_layer.objects.active=objects[0]
            if len(objects)>1:
                bpy.ops.object.join()
            if mat and mat[0]:
                objects[0].name=original.name+" · "+mat[0].name
    bpy.ops.object.select_all(action="DESELECT")
    for obj in stage.objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_selection=True,
                             export_lights=False,export_cameras=False,export_extras=True,export_meshopt_compression_enable=True)
    for obj in list(stage.objects):
        bpy.data.objects.remove(obj,do_unlink=True)
    bpy.data.collections.remove(stage)


def build(output):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    dimensions=json.loads((output/"dimensions.json").read_text())
    m=materials()
    roots=[]
    for key in ASSETS:
        item=Item(key,m)
        w,d,h=dimensions[key]
        if key=="sofa":
            build_sofa(item,w,d,h)
        elif key=="armchair":
            build_armchair(item,w,d,h)
        elif key in ("dining-table","coffee-table"):
            build_table(item,w,d,h,dining=key=="dining-table")
        elif key=="dining-chair":
            build_dining_chair(item,w,d,h)
        else:
            build_other(item,key,w,d,h)
        roots.append(item.root)
    export_asset_roots(output/"furniture.glb",roots)
    for obj,(x,z) in zip(roots,[(0,1.7),(-2.5,1.65),(0,.14),(-2.5,.18),(0,-2.35),
                              (-2.5,-.8),(2.7,.14),(2.7,1.6)]):
        obj.location=point(x,.03 if obj.name=="rug" else 0,z)
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.scene.unit_settings.system="METRIC"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                space=area.spaces.active
                space.shading.color_type="MATERIAL"
                space.region_3d.view_location=(0,0,.20)
                space.region_3d.view_rotation=Euler((math.radians(55),0,math.radians(-23)),"XYZ").to_quaternion()
                space.region_3d.view_distance=7.8
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.wm.save_as_mainfile(filepath=str(output/"living-furniture.blend"),compress=True)


if __name__=="__main__":
    dest,*arguments=sys.argv[sys.argv.index("--")+1:]
    output=Path(dest)
    if arguments==["--from-blend"]:
        export_asset_roots(output/"furniture.glb",[bpy.data.objects[key] for key in ASSETS])
    elif not arguments:
        build(output)
    else:
        raise ValueError("Unknown furniture export option")
