"""Faithfully refine the modeled kitchen and export its canonical layout as one GLB."""
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"living-room"))
from collection import pbr, image_map


TAU = math.tau
ROOT_NAME = "Kitchen fittings"


def minerals(u,v):
    warp = .29*math.sin(TAU*(u+1.9*v))+.11*math.cos(TAU*(3*u-v))
    vein = math.sin(TAU*(2*u+v+warp))
    fine = math.sin(TAU*(23*u-17*v))*math.sin(TAU*(37*u+31*v))
    fog = .36*math.sin(TAU*(4*u+2*v))+.20*math.sin(TAU*(v-3*u))
    return fog,math.exp(-abs(vein)*19),fine


def coated_surface(name,rgb,roughness,metal,kind):
    mat=pbr(name,rgb,roughness,metal=metal,coat=.18 if kind=="stone" else .05)
    size=256
    color,normal=[],[]
    for y in range(size):
        v=y/size
        for x in range(size):
            u=x/size
            if kind=="stone":
                fog,vein,grain=minerals(u,v)
                tone=1+.047*fog-.052*vein+.010*grain
                normal.extend((.5+.007*grain,.5+.008*grain*math.cos(TAU*u),.999,1))
            else:
                brush=(math.sin(73*TAU*u+.15*math.sin(3*TAU*v))+
                       .36*math.sin(98*TAU*u+.4*math.cos(2*TAU*v)))
                tone=1+.045*brush
                normal.extend((.5+.105*brush,.5+.014*math.sin(TAU*v*3),.990,1))
            color.extend([max(0,min(1,c*tone)) for c in rgb]+[1])
    nodes,links=mat.node_tree.nodes,mat.node_tree.links
    bsdf=nodes.get("Principled BSDF")
    base=nodes.new("ShaderNodeTexImage")
    base.image,base.location=image_map(name+" · base color",color,size),(-670,250)
    relief=nodes.new("ShaderNodeTexImage")
    relief.image,relief.location=image_map(name+" · tangent normal",normal,size,normal=True),(-670,-110)
    bump=nodes.new("ShaderNodeNormalMap")
    bump.location=(-340,-70)
    links.new(base.outputs["Color"],bsdf.inputs["Base Color"])
    links.new(relief.outputs["Color"],bump.inputs["Color"])
    links.new(bump.outputs["Normal"],bsdf.inputs["Normal"])
    return mat


def palette():
    shared={}
    glass=pbr("Smoked transparent hood glass",(.34,.47,.46),.17,coat=.57)
    glass_shader=glass.node_tree.nodes.get("Principled BSDF")
    glass_shader.inputs["Alpha"].default_value=.24
    glass.surface_render_method="BLENDED"
    glass.use_backface_culling=False
    return {
        "oak":pbr("Quarter-sawn kitchen oak",(.65,.475,.326),.50,
                  family="oak",common=shared,variation=.115,strength=.12,coat=.10),
        "quartz":coated_surface("Honed warm quartz",(.90,.873,.805),.39,0,"stone"),
        "steel":coated_surface("Directional satin stainless steel",(.72,.76,.75),.31,.88,"steel"),
        "ivory":pbr("Warm ivory lacquer",(.80,.767,.685),.36,coat=.20),
        "tile":pbr("Glazed ceramic",(.865,.828,.741),.28,coat=.32),
        "grout":pbr("Warm gray grout",(.52,.49,.44),.96),
        "black":pbr("Cast iron and charcoal enamel",(.049,.054,.057),.76,metal=.14),
        "smoked":pbr("Smoked appliance glass",(.084,.103,.115),.16,metal=.26,coat=.67),
        "mirror":pbr("Reflective niche backing",(.76,.80,.77),.11,metal=.96),
        "rubber":pbr("Appliance seal and recessed joints",(.039,.046,.042),.84),
        "glass":glass,
        "label":pbr("Etched indicator",(.88,.85,.74),.45,emission=.08),
    }


def bounds(objects):
    points=[o.matrix_world @ Vector(corner) for o in objects for corner in o.bound_box]
    return [tuple(fn(p[i] for p in points) for i in range(3)) for fn in (min,max)]


def projected_uv(obj,finish):
    geom=obj.data
    uv=geom.uv_layers.get("Baked finish") or geom.uv_layers.new(name="Baked finish")
    geom.uv_layers.active=uv
    geom.update()
    matrix=obj.matrix_world
    scale={"oak":.63,"quartz":1.42,"steel":.29}.get(finish,.42)
    vertical_grain=finish=="oak" and obj.name.startswith(("Porta de madeira","Lateral do nicho"))
    for face in geom.polygons:
        normal=matrix.to_3x3() @ face.normal
        axis=max(range(3),key=lambda index:abs(normal[index]))
        for index in face.loop_indices:
            p=matrix @ geom.vertices[geom.loops[index].vertex_index].co
            if axis==2:
                u,v=p.x,p.y
            elif axis==0:
                u,v=p.z,p.y
            else:
                u,v=p.z,p.x
            if vertical_grain and axis!=2:
                u,v=v,u
            uv.data[index].uv=(u/scale,v/scale)
    for layer in list(geom.uv_layers):
        if layer!=uv:
            geom.uv_layers.remove(layer)


def finish_for(obj):
    n=obj.name
    material=obj.data.materials[0].name.split(".")[0]
    if n.startswith(("Vidro curvo da coifa",)):
        return "glass"
    if n.startswith(("Cooktop a gás", "Geladeira - visor")) or "vidro preto" in n:
        return "smoked"
    if n.startswith(("Geladeira - porta","Geladeira - gaveta","Geladeira - gabinete")):
        return "steel"
    if "Espelho do nicho" in n or "Fundo espelhado" in n:
        return "mirror"
    if "Azulejo" in n:
        return "tile"
    if "backsplash" in n:
        return "grout"
    if n.startswith(("Cava", "Encaixe", "Rodapé")):
        return "rubber"
    if n.startswith(("Cuba inox","Aro da cuba","Torneira","Ducha","Alavanca","Base da torneira",
                     "Válvula","Perfil metálico","Geladeira - puxador","Coifa - chaminé",
                     "Coifa - filtro","Filtro perfurado","Churrasqueira a gás","Botão do cooktop")):
        return "steel"
    if "inox" in n or "puxador" in n or "seletor" in n:
        return "steel"
    if n.startswith(("Queimador","Tampa do queimador","Trempe","Apoio transversal","Coifa - grelha")):
        return "black"
    if material in ("cabinet","oak","wood"):
        return "oak"
    if material=="counter":
        return "quartz"
    if material in ("cabinetLight","white"):
        return "ivory"
    return "black"


def bevel(obj,width):
    modifier=obj.modifiers.new("Machined edge radius","BEVEL")
    modifier.width=width
    modifier.segments=3
    modifier.harden_normals=True


def mesh(name,vertices,faces,root,mat):
    geometry=bpy.data.meshes.new(name)
    geometry.from_pydata(vertices,[],faces)
    data=bmesh.new()
    data.from_mesh(geometry)
    bmesh.ops.recalc_face_normals(data,faces=list(data.faces))
    data.to_mesh(geometry)
    data.free()
    geometry.update()
    geometry.materials.append(mat)
    obj=bpy.data.objects.new(name,geometry)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent=root
    return obj


def sink_counter(root,panels,quartz):
    (x0,y0,z0),(x1,y1,z1)=bounds(panels)
    west=next(o for o in panels if "oeste" in o.name)
    east=next(o for o in panels if "leste" in o.name)
    front=next(o for o in panels if "frente" in o.name)
    back=next(o for o in panels if "fundos" in o.name)
    a,b=bounds([west])[1][0],bounds([east])[0][0]
    c,d=bounds([front])[1][1],bounds([back])[0][1]
    outer=[(x0,y0),(x1,y0),(x1,y1),(x0,y1)]
    inner=[(a,c),(b,c),(b,d),(a,d)]
    vertices=[(x,y,z) for z in (z0,z1) for x,y in outer+inner]
    faces=[]
    for i in range(4):
        j=(i+1)%4
        faces.extend([(i,j,j+8,i+8),(i+4,i+12,j+12,j+4),
                      (i,i+4,j+4,j),(i+8,j+8,j+12,i+12)])
    for part in panels:
        bpy.data.objects.remove(part,do_unlink=True)
    worktop=mesh("Continuous quartz countertop with open sink cutout",vertices,faces,root,quartz)
    bevel(worktop,.003)
    return worktop


def add_cylinder(root,name,x,y,z,radius,height,finish,orientation="up",segments=16):
    vertices=[]
    for yy in (-height/2,height/2):
        for i in range(segments):
            a=TAU*i/segments
            u,v=radius*math.cos(a),radius*math.sin(a)
            p=(x+u,-(z+v),y+yy) if orientation=="up" else (x+u,-(z+yy),y+v)
            vertices.append(p)
    faces=[(i,(i+1)%segments,(i+1)%segments+segments,i+segments) for i in range(segments)]
    faces.extend([tuple(reversed(range(segments))),tuple(range(segments,2*segments))])
    obj=mesh(name,vertices,faces,root,finish)
    for face in obj.data.polygons:
        face.use_smooth=len(face.vertices)==4
    return obj


def detail(root,m):
    for dx,dz,r in ((-.18,-.26,.066),(.18,-.26,.066),(-.18,.26,.066),(.18,.26,.066),(0,0,.082)):
        for i in range(16):
            a=i*TAU/16
            add_cylinder(root,"Gas burner micro port",4.45+dx+.87*r*math.cos(a),1.026,
                         11.85+dz+.87*r*math.sin(a),.0031,.002,m["rubber"],segments=7)
    for a in range(8):
        for r in (.011,.024):
            theta=TAU*a/8
            add_cylinder(root,"Drain perforation",2.25+r*math.cos(theta),.810,12.29+r*math.sin(theta),
                         .0032,.001,m["rubber"],segments=8)
    for h in (1.843,1.855,1.867):
        for x in (3.674,3.688,3.703):
            add_cylinder(root,"Fridge display indicator",x,h,14.116,.0024,.001,m["label"],"front",8)


def export(root,path):
    stage=bpy.data.collections.new("Temporary GLB export")
    bpy.context.scene.collection.children.link(stage)
    shell=bpy.data.objects.new("Kitchen assembly",None)
    shell["layoutKey"]=root["layoutKey"]
    stage.objects.link(shell)
    bpy.context.view_layer.update()
    deps=bpy.context.evaluated_depsgraph_get()
    by_material={}
    for child in root.children:
        if child.type!="MESH":
            continue
        data=bpy.data.meshes.new_from_object(child.evaluated_get(deps),depsgraph=deps)
        obj=bpy.data.objects.new(child.name,data)
        stage.objects.link(obj)
        obj.parent=shell
        obj.matrix_local=root.matrix_world.inverted() @ child.matrix_world
        by_material.setdefault(tuple(data.materials),[]).append(obj)
    for mats,objects in by_material.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active=objects[0]
        if len(objects)>1:
            bpy.ops.object.join()
        objects[0].name=mats[0].name
    bpy.ops.object.select_all(action="DESELECT")
    for obj in stage.objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_selection=True,export_extras=True,
                             export_lights=False,export_cameras=False,export_meshopt_compression_enable=True)
    for obj in list(stage.objects):
        bpy.data.objects.remove(obj,do_unlink=True)
    bpy.data.collections.remove(stage)


def build(out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(out/"source.glb"))
    root=bpy.data.objects[ROOT_NAME]
    m=palette()
    bpy.context.view_layer.update()
    panels=[]
    for obj in list(root.children):
        if obj.type!="MESH":
            continue
        if obj.name.startswith("Tampo cozinha com recorte real"):
            panels.append(obj)
            continue
        if "reflexo no vidro" in obj.name:
            bpy.data.objects.remove(obj,do_unlink=True)
            continue
        finish=finish_for(obj)
        obj.data.materials.clear()
        obj.data.materials.append(m[finish])
        if finish in ("oak","quartz","steel"):
            projected_uv(obj,finish)
        if obj.name.startswith(("Tampo da ilha", "Tampo do retorno", "Fechamento lateral")):
            bevel(obj,.005)
    counter=sink_counter(root,panels,m["quartz"])
    bpy.context.view_layer.update()
    projected_uv(counter,"quartz")
    detail(root,m)
    export(root,out/"fittings.glb")
    bpy.data.orphans_purge(do_recursive=True)
    scene=bpy.context.scene
    scene.unit_settings.system="METRIC"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                space=area.spaces.active
                space.shading.color_type="MATERIAL"
                space.region_3d.view_location=(3.9,-12.15,1.0)
                space.region_3d.view_rotation=Euler((math.radians(60),0,math.radians(32)),"XYZ").to_quaternion()
                space.region_3d.view_distance=7.5
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.wm.save_as_mainfile(filepath=str(out/"kitchen-fittings.blend"),compress=True)


if __name__=="__main__":
    folder,*flags=sys.argv[sys.argv.index("--")+1:]
    folder=Path(folder)
    if flags==["--from-blend"]:
        export(bpy.data.objects[ROOT_NAME],folder/"fittings.glb")
    elif not flags:
        build(folder)
    else:
        raise ValueError("Unknown kitchen export option")
