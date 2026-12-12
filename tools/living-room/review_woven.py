"""Blender review models for hand-woven details and the living-room casework."""

import math
import random

import bpy


def material(item, key, name, color, roughness):
    if key in item.m:
        return item.m[key]
    result = bpy.data.materials.new(name)
    result.diffuse_color = (*color, 1)
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = roughness
    item.m[key] = result
    return result


def grain_shader(item, key, name, tones, roughness, fiber=False):
    if key in item.m:
        return
    result = material(item, key, name, tones[1], roughness)
    graph = result.node_tree
    nodes, links = graph.nodes, graph.links
    shader = nodes.get("Principled BSDF")
    uv = nodes.new("ShaderNodeTexCoord")
    uv.location = (-850, 170)
    stretch = nodes.new("ShaderNodeVectorMath")
    stretch.operation = "MULTIPLY"
    stretch.inputs[1].default_value = (52, 2.4, 2) if not fiber else (115, 18, 2)
    stretch.location = (-665, 170)
    grain = nodes.new("ShaderNodeTexNoise")
    grain.inputs["Scale"].default_value = 4.0
    grain.inputs["Detail"].default_value = 2.3
    grain.inputs["Roughness"].default_value = .64
    grain.location = (-450, 170)
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = .16
    ramp.color_ramp.elements[0].color = (*tones[0], 1)
    ramp.color_ramp.elements[1].position = .84
    ramp.color_ramp.elements[1].color = (*tones[2], 1)
    ramp.color_ramp.elements.new(.53).color = (*tones[1], 1)
    ramp.location = (-210, 220)
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = .24 if fiber else .22
    bump.inputs["Distance"].default_value = .0011 if fiber else .0015
    bump.location = (-190, -40)
    links.new(uv.outputs["UV"], stretch.inputs[0])
    links.new(stretch.outputs["Vector"], grain.inputs["Vector"])
    color_signal = grain.outputs["Fac"]
    if not fiber:
        broad_stretch = nodes.new("ShaderNodeVectorMath")
        broad_stretch.operation = "MULTIPLY"
        broad_stretch.inputs[1].default_value = (11, .85, 2)
        broad_stretch.location = (-670, 425)
        rings = nodes.new("ShaderNodeTexNoise")
        rings.inputs["Scale"].default_value = 3.1
        rings.inputs["Detail"].default_value = 1.35
        rings.inputs["Roughness"].default_value = .58
        rings.location = (-480, 465)
        layered = nodes.new("ShaderNodeMixRGB")
        layered.blend_type = "MIX"
        layered.inputs[0].default_value = .46
        layered.location = (-275, 440)
        links.new(uv.outputs["UV"], broad_stretch.inputs[0])
        links.new(broad_stretch.outputs["Vector"], rings.inputs["Vector"])
        links.new(rings.outputs["Fac"], layered.inputs[1])
        links.new(color_signal, layered.inputs[2])
        color_signal = layered.outputs["Color"]
    links.new(color_signal, ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], shader.inputs["Base Color"])
    links.new(grain.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    if fiber:
        shader.inputs["Sheen Weight"].default_value = .14
    else:
        shader.inputs["Coat Weight"].default_value = .19
        shader.inputs["Coat Roughness"].default_value = .35


def cabinet_materials(item):
    grain_shader(item, "review_cabinet_oak", "Marcenaria • carvalho claro acetinado",
                 ((.21, .101, .038), (.43, .263, .133), (.60, .421, .222)), .46)
    grain_shader(item, "review_cane_warp", "Palhinha • fita natural dourada",
                 ((.258, .149, .071), (.52, .342, .173), (.69, .494, .278)), .69, fiber=True)
    grain_shader(item, "review_cane_weft", "Palhinha • fibra estreita tostada",
                 ((.183, .099, .043), (.42, .252, .115), (.61, .418, .210)), .74, fiber=True)
    material(item, "review_recess", "Marcenaria • interior em madeira escurecida", (.091, .060, .038), .86)
    material(item, "review_fitting", "Marcenaria • ferragem em bronze", (.28, .166, .084), .34).node_tree.nodes.get(
        "Principled BSDF").inputs["Metallic"].default_value = .78


def box(item, label, center, size, finish, radius=.003, grain="x"):
    x, y, z = center
    w, h, d = (value / 2 for value in size)
    points = [(x + u * w, y + v * h, z + t * d)
              for u, v, t in [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),
                              (-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
    obj = item.mesh(label, points, [(0,3,2,1),(4,5,6,7),(0,1,5,4),(2,3,7,6),(0,4,7,3),(1,2,6,5)], finish)
    uv = obj.data.uv_layers.active.data
    long_axis = {"x": 0, "depth": 1, "height": 2}[grain]
    for face in obj.data.polygons:
        face.use_smooth = False
        normal_axis = max(range(3), key=lambda i: abs(face.normal[i]))
        axes = [i for i in range(3) if i != normal_axis]
        along = long_axis if long_axis in axes else axes[-1]
        cross = next(i for i in axes if i != along)
        for index in face.loop_indices:
            p = obj.data.vertices[obj.data.loops[index].vertex_index].co
            uv[index].uv = p[cross] / .52, p[along] / .63
    if radius:
        edge = obj.modifiers.new("Arestas arredondadas", "BEVEL")
        edge.width = radius
        edge.segments = 3
        edge.harden_normals = True
    return obj


def ribbon(points, faces, centerline, width, horizontal):
    """One rectangular strip with rounded arrises, bent in and out of the panel."""
    begin = len(points)
    thickness = .00105
    section = [(-.5,-.31),(-.39,-.5),(.39,-.5),(.5,-.31),
               (.5,.31),(.39,.5),(-.39,.5),(-.5,.31)]
    sides = len(section)
    for position, (a, b, z) in enumerate(centerline):
        for across, depth in section:
            points.append((a if horizontal else a + across * width,
                           b + across * width if horizontal else b,
                           z + depth * thickness))
        if position:
            prev = begin + (position - 1) * sides
            faces.extend((prev+j, prev+(j+1)%sides, prev+sides+(j+1)%sides, prev+sides+j)
                         for j in range(sides))
    end = begin + (len(centerline) - 1) * sides
    faces.extend([tuple(reversed(range(begin, begin+sides))), tuple(range(end, end+sides))])


def cane_panel(item, x, y, w, h, z):
    cols = max(5, round(w / .014))
    rows = max(4, round(h / .014))
    dx, dy = w / cols, h / rows
    left, low = x - w / 2, y - h / 2
    for horizontal in (True, False):
        points, faces = [], []
        count = rows if horizontal else cols
        span = cols if horizontal else rows
        for line in range(count):
            cross = (line + .5) * (dy if horizontal else dx)
            samples = []
            for step in range(2*span+1):
                along = step * (dx if horizontal else dy) / 2
                ax = left + (along if horizontal else cross)
                ay = low + (cross if horizontal else along)
                shift = .00148 * math.sin(math.pi * .5 * step + math.pi * line)
                samples.append((ax, ay, z + shift * (1 if horizontal else -1)))
            ribbon(points, faces, samples, .0060 if horizontal else .0040, horizontal)
        finish = "review_cane_warp" if horizontal else "review_cane_weft"
        obj = item.mesh("Palhinha • trama horizontal" if horizontal else "Palhinha • urdidura vertical",
                        points, faces, finish)
        uvs = obj.data.uv_layers.active.data
        for loop, data in zip(obj.data.loops, uvs):
            local = obj.data.vertices[loop.vertex_index].co
            data.uv = ((local.z if horizontal else local.x) / .24,
                       (local.x if horizontal else local.z) / .34)


def framed_door(item, x, y, w, h, z):
    border = min(.041, h * .13)
    oak = "review_cabinet_oak"
    verticals = (x - (w-border) / 2, x + (w-border) / 2)
    for position in verticals:
        box(item, "Montante da porta em carvalho", (position,y,z), (border,h,.024),
            oak,.0028,"height")
    for height in (y - (h-border) / 2, y + (h-border) / 2):
        box(item, "Travessa da porta com encaixe", (x,height,z), (w-2*border,border,.024), oak,.0028)
    opening = w - 2*border
    aperture_h = h - 2*border
    bead = .006
    for position in (x-opening/2+bead/2,x+opening/2-bead/2):
        box(item, "Filete de arremate", (position,y,z-.002), (bead,aperture_h,.010), oak,.001,"height")
    for height in (y-aperture_h/2+bead/2,y+aperture_h/2-bead/2):
        box(item, "Filete de arremate", (x,height,z-.002), (opening-2*bead,bead,.010), oak,.001)
    cane_panel(item, x, y, opening-2*bead+.002, aperture_h-2*bead+.002, z+.002)


def cabinet(item, w, d, h, buffet):
    cabinet_materials(item)
    oak = "review_cabinet_oak"
    recess = "review_recess"
    fitting = "review_fitting"
    foot = h * (.14 if buffet else .10)
    shell = min(.025,h*.072)
    rise = h - foot
    y_mid = (foot+h)/2
    box(item, "Tampo maciço com borda acetinada", (0,h-shell/2,0), (w,shell,d), oak,.0045)
    box(item, "Base em carvalho", (0,foot+shell/2,.001), (w,shell,d-.006), oak,.002)
    for side in (-1,1):
        box(item, "Lateral com veio vertical", (side*(w-shell)/2,y_mid,.001), (shell,rise-2*shell,d-.006),
            oak,.0025,"height")
    box(item, "Fundo encaixado na caixa", (0,y_mid,d*.444), (w-2*shell,rise-2*shell,.024), recess,.001)
    box(item, "Rodapé recuado", (0,foot*.47,.014), (w*.79,foot*.88,d*.68), recess,.006)
    for side in (-1,1):
        for end in (-1,1):
            box(item, "Sapata de nivelamento", (side*w*.30,.009,end*d*.237),
                (.068,.018,.060), fitting,.005)
    front = -d/2+.019
    gap = .006
    inner_w = w-2*shell
    door_w = (inner_w-gap*3)/4
    door_h = rise-2*shell-.009
    for i in range(4):
        x = (i-1.5)*(door_w+gap)
        if buffet and i in (1,2):
            for height in (y_mid-door_h*.25,y_mid+door_h*.25):
                box(item,"Frente de gaveta com veio contínuo",(x,height,front),(door_w,door_h*.5-gap,.023),oak,.003)
                box(item,"Puxador em bronze",(x,height+.055,front-.012),(.122,.013,.014),fitting,.002)
        else:
            framed_door(item, x, y_mid, door_w, door_h, front)
            handle_offset = (-1 if i%2 else 1)*door_w*.34
            box(item,"Puxador pequeno escovado",(x+handle_offset,y_mid+door_h*.35,front-.012),
                (.037,.011,.013),fitting,.0022)
        if i:
            box(item,"Partição interna",(x-(door_w+gap)/2,y_mid,.034),(.013,door_h,d*.80),recess,.0015,"height")
    box(item,"Prateleira visível pela palhinha",(0,y_mid,.032),(w-2*shell,.016,d*.80),recess,.002)


def build_tv_console(item, w, d, h):
    cabinet(item, w, d, h, False)


def build_buffet(item, w, d, h):
    cabinet(item, w, d, h, True)


def rug_materials(item):
    if "review_rug_field" in item.m:
        return
    result = material(item, "review_rug_field", "Tapete • lã bouclé mesclada em areia", (.55,.46,.35), .88)
    material(item, "review_rug_binding", "Tapete • debrum de lã e juta", (.43,.345,.231), .91).node_tree.nodes.get(
        "Principled BSDF").inputs["Sheen Weight"].default_value = .29
    material(item, "review_rug_loop", "Tapete • laçadas claras nas bordas", (.595,.496,.368), .92).node_tree.nodes.get(
        "Principled BSDF").inputs["Sheen Weight"].default_value = .31
    graph=result.node_tree
    n,l=graph.nodes,graph.links
    shader=n.get("Principled BSDF")
    shader.inputs["Sheen Weight"].default_value=.34
    shader.inputs["Sheen Roughness"].default_value=.75
    coords=n.new("ShaderNodeTexCoord")
    coords.location=(-850,100)
    tone=n.new("ShaderNodeTexNoise")
    tone.inputs["Scale"].default_value=2.8
    tone.inputs["Detail"].default_value=2.0
    tone.inputs["Roughness"].default_value=.49
    tone.location=(-645,310)
    l.new(coords.outputs["Generated"],tone.inputs["Vector"])
    fibers=n.new("ShaderNodeTexNoise")
    fibers.inputs["Scale"].default_value=77
    fibers.inputs["Detail"].default_value=3.3
    fibers.inputs["Roughness"].default_value=.73
    fibers.location=(-635,-120)
    l.new(coords.outputs["UV"],fibers.inputs["Vector"])
    pile=n.new("ShaderNodeValToRGB")
    pile.color_ramp.elements[0].position=.17
    pile.color_ramp.elements[0].color=(.333,.248,.166,1)
    pile.color_ramp.elements[1].position=.81
    pile.color_ramp.elements[1].color=(.671,.569,.426,1)
    pile.color_ramp.elements.new(.50).color=(.525,.425,.306,1)
    pile.location=(-275,280)
    mix=n.new("ShaderNodeMath")
    mix.operation="MULTIPLY_ADD"
    mix.inputs[1].default_value=.49
    attenuate=n.new("ShaderNodeMath")
    attenuate.operation="MULTIPLY"
    attenuate.inputs[1].default_value=.51
    mix.location=(-415,245)
    attenuate.location=(-460,420)
    l.new(tone.outputs["Fac"],attenuate.inputs[0])
    l.new(fibers.outputs["Fac"],mix.inputs[0])
    l.new(attenuate.outputs[0],mix.inputs[2])
    l.new(mix.outputs[0],pile.inputs["Fac"])
    # A dyed border follows the shape of the rug and leaves the wool variation visible.
    position=n.new("ShaderNodeSeparateXYZ")
    l.new(coords.outputs["Generated"],position.inputs[0])
    def distance_to_edge(axis):
        flip=n.new("ShaderNodeMath")
        flip.operation="SUBTRACT"
        flip.inputs[0].default_value=1
        l.new(position.outputs[axis],flip.inputs[1])
        distance=n.new("ShaderNodeMath")
        distance.operation="MINIMUM"
        l.new(position.outputs[axis],distance.inputs[0])
        l.new(flip.outputs[0],distance.inputs[1])
        return distance.outputs[0]

    edge=n.new("ShaderNodeMath")
    edge.operation="MINIMUM"
    l.new(distance_to_edge("X"),edge.inputs[0])
    l.new(distance_to_edge("Y"),edge.inputs[1])
    dye=n.new("ShaderNodeValToRGB")
    bands=dye.color_ramp.elements
    bands[0].position,bands[0].color=.025,(.66,.62,.57,1)
    bands[1].position,bands[1].color=.157,(1,.97,.91,1)
    bands.new(.076).color=(.66,.62,.57,1)
    bands.new(.083).color=(.91,.80,.60,1)
    bands.new(.090).color=(.91,.80,.60,1)
    bands.new(.097).color=(.68,.63,.57,1)
    bands.new(.125).color=(.68,.63,.57,1)
    color=n.new("ShaderNodeMixRGB")
    color.blend_type="MULTIPLY"
    color.inputs[0].default_value=.90
    l.new(edge.outputs[0],dye.inputs["Fac"])
    l.new(dye.outputs["Color"],color.inputs[2])
    l.new(pile.outputs["Color"],color.inputs[1])
    l.new(color.outputs[0],shader.inputs["Base Color"])
    bump=n.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value=.59
    bump.inputs["Distance"].default_value=.0031
    bump.location=(-135,-180)
    texels=n.new("ShaderNodeSeparateXYZ")
    l.new(coords.outputs["UV"],texels.inputs[0])
    directions=[]
    for axis,frequency in (("X",146),("Y",153)):
        repeats=n.new("ShaderNodeMath")
        repeats.operation="MULTIPLY"
        repeats.inputs[1].default_value=frequency
        l.new(texels.outputs[axis],repeats.inputs[0])
        ridges=n.new("ShaderNodeMath")
        ridges.operation="SINE"
        l.new(repeats.outputs[0],ridges.inputs[0])
        directions.append(ridges.outputs[0])
    interlace=n.new("ShaderNodeMath")
    interlace.operation="MULTIPLY"
    l.new(directions[0],interlace.inputs[0])
    l.new(directions[1],interlace.inputs[1])
    relief=n.new("ShaderNodeMath")
    relief.operation="MULTIPLY_ADD"
    relief.inputs[1].default_value=.31
    l.new(interlace.outputs[0],relief.inputs[0])
    l.new(fibers.outputs["Fac"],relief.inputs[2])
    l.new(relief.outputs[0],bump.inputs["Height"])
    l.new(bump.outputs["Normal"],shader.inputs["Normal"])


def rug_loop(points, faces, x, z, height, lean, radius, width, longitudinal):
    base=len(points)
    for step in range(6):
        t=math.pi*step/5
        across=width*math.cos(t)
        y=height+radius*math.sin(t)
        for a in (0,math.tau/3,2*math.tau/3):
            tx=across if longitudinal else math.cos(a)*.00056+lean*math.sin(t)
            tz=math.cos(a)*.00056+lean*math.sin(t) if longitudinal else across
            points.append((x+tx,y+math.sin(a)*.00056,z+tz))
        if step:
            off=base+(step-1)*3
            faces.extend((off+i,off+(i+1)%3,off+3+(i+1)%3,off+3+i) for i in range(3))


def build_rug(item,w,d,h):
    rug_materials(item)
    underside=max(.004,h*.26)
    item.polished_top("Base do tapete • trama de juta", underside, w, d, underside, "review_rug_binding")
    surface=item.polished_top("Tapete de lã • superfície mesclada", h*.77, w*.990, d*.990,
                              h*.65, "review_rug_field")
    surface["Acabamento"]="Lã de trama mesclada, com cor, relevo e brilho variáveis"
    item.welt("Corda contínua costurada no contorno", 0,h*.42,0,w*.976,d*.976,
              "review_rug_binding",.0036,power=.13)
    rng=random.Random(94726)
    points,faces=[],[]
    for lateral in (False,True):
        length=w if lateral else d
        across=d if lateral else w
        count=round(length/.014)
        for sign in (-1,1):
            for row in range(3):
                for k in range(count):
                    along=(k+.5)/count*length-length/2+rng.uniform(-.004,.004)
                    if abs(along)>length/2-.044:
                        continue
                    across_offset=sign*(across*.464 + .012*row+rng.uniform(-.004,.004))
                    x,z=(along,across_offset) if lateral else (across_offset,along)
                    rug_loop(points,faces,x,z,h*.73,rng.uniform(-.0018,.0018),
                             rng.uniform(.0021,.0043),rng.uniform(.0013,.0034),lateral)
    item.mesh("Laçadas de lã modeladas nas bordas",points,faces,"review_rug_loop",closed=False)


def build_lamp(item,w,d,h):
    brass=material(item,"review_lamp_brass","Abajur • latão champanhe escovado",(.53,.318,.129),.29)
    p=brass.node_tree.nodes.get("Principled BSDF")
    p.inputs["Metallic"].default_value=.84
    p.inputs["Anisotropic"].default_value=.46
    p.inputs["Coat Weight"].default_value=.23
    opal=material(item,"review_lamp_glaze","Abajur • globo de vidro opalino marfim",(.86,.74,.515),.245)
    p=opal.node_tree.nodes.get("Principled BSDF")
    p.inputs["Subsurface Weight"].default_value=.09
    p.inputs["Subsurface Radius"].default_value=(.13,.075,.035)
    p.inputs["Subsurface Scale"].default_value=.019
    p.inputs["Coat Weight"].default_value=.33
    p.inputs["Coat Roughness"].default_value=.24
    p.inputs["Emission Color"].default_value=(.94,.65,.33,1)
    p.inputs["Emission Strength"].default_value=.20
    material(item,"review_lamp_gasket","Abajur • feltro e borracha grafite",(.071,.061,.045),.87)
    brass_key="review_lamp_brass"
    radius=min(w,d)/2
    item.lathe("Feltro sob a base",0,0,[(0,radius*.46),(.005,radius*.52),(.009,radius*.50)],"review_lamp_gasket",64)
    item.lathe("Base torneada com detalhe no bordo",0,0,
               [(.007,radius*.50),(.012,radius*.57),(.017,radius*.60),(.026,radius*.59),
                (.039,radius*.46),(.050,radius*.29),(.056,radius*.22),(.055,.006)],brass_key,72)
    item.lathe("Coluna de latão com dois casquilhos",0,0,
               [(.040,.020),(.048,.024),(.057,.024),(.062,.016),(.069,.012),(.155,.012),
                (.161,.016),(.167,.023),(.178,.023),(h*.583,.016)],brass_key,48)
    lip=h*.605
    item.lathe("Aro fino na junção do difusor",0,0,[(lip-.006,radius*.88),
                 (lip-.002,radius*.925),(lip+.003,radius*.922),(lip+.006,radius*.88)],brass_key,80)
    item.lathe("Difusor de vidro opalino",0,0,[(lip-.007,.014),(lip-.009,radius*.56),
                 (lip-.006,radius*.82),(lip,radius*.893),(lip+.008,radius*.871),
                 (lip+.011,.014)],"review_lamp_glaze",80)
    dome=[(lip,radius*.86),(lip+.004,radius*.94),(lip+.014,radius*.98)]
    for i in range(20):
        angle=math.pi/2*i/19
        dome.append((lip+.018+(h-lip-.018)*math.sin(angle),radius*(.992*math.cos(angle)+.004)))
    item.lathe("Cúpula cogumelo com borda contínua",0,0,dome,"review_lamp_glaze",96)
    box(item,"Interruptor tátil baixo",(.032,.050,-.047),(.020,.008,.012),brass_key,.003)
