"""Editable timber furniture for the living room Blender review.

Dimensions and geometry are defined in metres, with the seat front along the
negative local plan depth. Materials use the mesh's local coordinates in metres.
"""
import math

import bpy
from mathutils import Vector

from collection import signed_power

TAU = math.tau


def review_materials(item):
    mats = item.m
    if "review_oak_top" in mats:
        return

    def surface(key, name, color, roughness):
        material = bpy.data.materials.new(name)
        material.use_nodes = True
        material.diffuse_color = (*color, 1)
        shader = material.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = (*color, 1)
        shader.inputs["Roughness"].default_value = roughness
        mats[key] = material
        return material, shader

    def oak(key, name, grain, pores):
        material, shader = surface(key, name, (.42, .249, .126), .49)
        tree = material.node_tree
        nodes = tree.nodes
        links = tree.links
        coords = nodes.new("ShaderNodeTexCoord")
        coords.location = (-920, 120)

        def elongated(scale, label, y):
            vector = nodes.new("ShaderNodeVectorMath")
            vector.operation = "MULTIPLY"
            vector.inputs[1].default_value = scale
            vector.label = label
            vector.location = (-700, y)
            links.new(coords.outputs["Object"], vector.inputs[0])
            noise = nodes.new("ShaderNodeTexNoise")
            noise.label = label
            noise.location = (-480, y)
            noise.inputs["Scale"].default_value = 1.0
            noise.inputs["Detail"].default_value = 2.8
            noise.inputs["Roughness"].default_value = .64
            links.new(vector.outputs["Vector"], noise.inputs["Vector"])
            return noise.outputs["Fac"]

        rings = elongated(grain, "Figura alongada do carvalho", 220)
        fine = elongated(pores, "Poros alinhados às fibras", -260)
        color = nodes.new("ShaderNodeValToRGB")
        color.location = (-225, 330)
        ramp = color.color_ramp
        ramp.elements[0].position, ramp.elements[0].color = .20, (.225, .104, .041, 1)
        ramp.elements[1].position, ramp.elements[1].color = .79, (.545, .326, .170, 1)
        ramp.elements.new(.55).color = (.402, .219, .098, 1)
        links.new(rings, color.inputs["Fac"])
        links.new(color.outputs["Color"], shader.inputs["Base Color"])
        finish = nodes.new("ShaderNodeMapRange")
        finish.location = (-225, 40)
        finish.inputs["To Min"].default_value = .37
        finish.inputs["To Max"].default_value = .57
        links.new(rings, finish.inputs["Value"])
        links.new(finish.outputs["Result"], shader.inputs["Roughness"])
        bump = nodes.new("ShaderNodeBump")
        bump.location = (-225, -260)
        bump.inputs["Distance"].default_value = .00036
        bump.inputs["Strength"].default_value = .32
        links.new(fine, bump.inputs["Height"])
        links.new(bump.outputs["Normal"], shader.inputs["Normal"])
        shader.inputs["Coat Weight"].default_value = .12
        shader.inputs["Coat Roughness"].default_value = .35

    oak("review_oak_top", "Carvalho oleado · fibras no sentido do tampo", (5, 97, 64), (65, 983, 640))
    oak("review_oak_leg", "Carvalho oleado · fibras no sentido do pé", (116, 93, 5), (1050, 890, 65))
    oak("review_oak_rail", "Carvalho oleado · fibras no sentido da travessa", (112, 4.5, 76), (1060, 60, 890))

    linen, cloth = surface("review_chair_linen", "Cadeira · linho tramado areia", (.54, .415, .286), .86)
    cloth.inputs["Sheen Weight"].default_value = .35
    cloth.inputs["Sheen Roughness"].default_value = .70
    tree = linen.node_tree
    nodes = tree.nodes
    links = tree.links
    coords = nodes.new("ShaderNodeTexCoord")
    waves = []
    for i, axis in enumerate(("X", "Y")):
        weave = nodes.new("ShaderNodeTexWave")
        weave.bands_direction = axis
        weave.inputs["Scale"].default_value = 278 + i * 19
        weave.inputs["Distortion"].default_value = .45
        weave.location = (-570, 170-i*240)
        links.new(coords.outputs["Object"], weave.inputs["Vector"])
        waves.append(weave.outputs["Color"])
    strands = nodes.new("ShaderNodeMath")
    strands.operation = "MULTIPLY"
    for socket, wave in zip(strands.inputs, waves):
        links.new(wave, socket)
    relief = nodes.new("ShaderNodeBump")
    relief.inputs["Strength"].default_value = .38
    relief.inputs["Distance"].default_value = .00018
    links.new(strands.outputs[0], relief.inputs["Height"])
    links.new(relief.outputs["Normal"], cloth.inputs["Normal"])

    surface("review_chair_welt", "Vivo da cadeira · linha de linho escura", (.36, .248, .143), .90)
    _, brass = surface("review_brass_pin", "Latão escovado dos pinos de montagem", (.44, .246, .105), .32)
    brass.inputs["Metallic"].default_value = .82
    _, glazed = surface("review_ceramic_ochre", "Grés vidrado · tabaco", (.34, .127, .048), .34)
    glazed.inputs["Coat Weight"].default_value = .21
    _, chalk = surface("review_ceramic_shell", "Grés torneado · cru", (.73, .626, .492), .50)
    chalk.inputs["Coat Weight"].default_value = .09
    surface("review_book_oat", "Capa em tecido cru", (.43, .361, .262), .85)
    surface("review_book_ink", "Capa do livro · verde musgo", (.075, .130, .081), .69)
    surface("review_pages", "Papel sem brilho", (.77, .704, .566), .93)


def shaped_top(item, label, width, depth, height, thickness, shape):
    """Make separate underside, shoulder and rolled rim rounds."""
    outline = [shape(TAU*i/112) for i in range(112)]
    x_values, z_values = zip(*outline)
    min_x, max_x = min(x_values), max(x_values)
    min_z, max_z = min(z_values), max(z_values)
    coords = [((x-min_x)/(max_x-min_x)-.5, (z-min_z)/(max_z-min_z)-.5) for x,z in outline]
    rings = []
    for lift, inset in [
        (-1, .935), (-.93, .973), (-.75, .992), (-.45, 1), (-.18, 1), (-.065, .994), (0, .978)
    ]:
        rings.append([(x*width*inset, height+lift*thickness, z*depth*inset) for x,z in coords])
    top = item.ring_mesh(label, rings, "review_oak_top")
    for face in top.data.polygons:
        if len(face.vertices) > 8:
            face.use_smooth = False
    return top


def rectangular_outline(angle):
    return signed_power(math.cos(angle), .33), signed_power(math.sin(angle), .31)


def organic_outline(angle):
    x = signed_power(math.cos(angle), .76)
    z = math.sin(angle) * (.91 + .087 * math.cos(angle - .3))
    return x * (.955 + .033 * math.sin(angle + .42)), z


def plank(item, label, center, dimensions, wood, bevel=.004):
    """Gently beveled milled plank or a hardcover book leaf."""
    x, height, z = center
    w, h, d = (value / 2 for value in dimensions)
    bevel = min(bevel, w * .4, h * .6, d * .4)
    ring = [(x+(w if index in (1, 2) else -w), z+(d if index in (2, 3) else -d)) for index in range(4)]
    verts = [(px, height+side*h, pz) for side in (-1, 1) for (px,pz) in ring]
    faces = [(3,2,1,0), (4,5,6,7), (0,1,5,4), (1,2,6,5), (2,3,7,6), (3,0,4,7)]
    obj = item.mesh(label, verts, faces, wood)
    for polygon in obj.data.polygons:
        polygon.use_smooth = False
    edge = obj.modifiers.new("Cantos arredondados", "BEVEL")
    edge.width = bevel
    edge.segments = 4
    return obj


def profile_leg(item, label, start, end, foot, shoulder, material):
    a, b = Vector(start), Vector(end)
    up = (b-a).normalized()
    x_axis = up.cross(Vector((0,0,1))).normalized()
    z_axis = up.cross(x_axis).normalized()
    rings = []
    for t, factor in [(0, .82), (.017,.99), (.08, 1), (.57, 1.32), (.88, 1.58), (.97, 1.48), (1, 1.42)]:
        center = a.lerp(b, t)
        radius = foot * max(0, 1-t) + shoulder * t
        rings.append([
            tuple(center + radius * factor * (
                x_axis * signed_power(math.cos(TAU*i/28), .67) +
                z_axis * .84 * signed_power(math.sin(TAU*i/28), .66)
            )) for i in range(28)
        ])
    return item.ring_mesh(label, rings, material)


def build_coffee_table(item, w, d, h):
    review_materials(item)
    shaped_top(item,"Tampo escultural de carvalho",w,d,h,.044,organic_outline)
    # Three splayed legs with exposed collars leave the corners airy.
    for index,(x,z) in enumerate([(-.32,.10),(.31,.13),(.08,-.209)],1):
        foot = (x*w/1.10,0,z*d/.65)
        shoulder = (foot[0]*.83,h-.042,foot[2]*.80)
        profile_leg(item,f"Pé torneado com cava {index}",foot,shoulder,.019,.025,"review_oak_leg")
        item.lathe(f"Encaixe do pé {index}",shoulder[0],shoulder[2],
                   [(h-.061,.038),(h-.054,.043),(h-.042,.043)],"review_oak_leg",40)

    # Decorative elements sit within the existing top and remain separate objects.
    tray_x, tray_z = -.20, .03
    item.lathe("Prato de grés · aba baixa",tray_x,tray_z,[(h,.080),(h+.005,.086),
               (h+.013,.131),(h+.033,.149),(h+.037,.147),(h+.033,.137),
               (h+.019,.111),(h+.016,.077),(h+.016,.001)],"review_ceramic_ochre",72)
    item.lathe("Peça torneada sobre o prato",tray_x-.032,tray_z,[(h+.016,.027),
               (h+.024,.039),(h+.043,.044),(h+.059,.039),(h+.075,.022),
               (h+.084,.013),(h+.082,.009),(h+.062,.010)],"review_ceramic_shell",48)
    item.lathe("Conta de cerâmica sobre o prato",tray_x+.056,tray_z+.021,[(h+.017,.018),
               (h+.022,.026),(h+.041,.029),(h+.057,.016),(h+.059,.001)],"review_ceramic_shell",40)
    book_x, book_z = .22, .014
    for label, top, thickness, cover in [
        ("Livro grande",h+.029,.027,"review_book_oat"),
        ("Livro pequeno",h+.047,.019,"review_book_ink"),
    ]:
        width = .268 if cover=="review_book_oat" else .194
        depth = .156 if cover=="review_book_oat" else .126
        z = book_z if cover=="review_book_oat" else book_z-.012
        plank(item,f"{label} · capa de baixo",(book_x,top-thickness+.0015,z),(width,.003,depth),cover,.001)
        plank(item,f"{label} · papel aparado",(book_x+.002,top-thickness/2,z),(width-.009,thickness-.006,depth-.006),"review_pages",.001)
        plank(item,f"{label} · capa de cima",(book_x,top-.0015,z),(width,.003,depth),cover,.001)
        plank(item,f"{label} · lombada",(book_x-width/2+.002,top-thickness/2,z),(.006,thickness,depth),cover,.002)
        for row in (0.29,.46,.63,.76):
            plank(item,f"{label} · lâmina de página",(book_x+width/2-.0028,top-row*thickness,z),
                  (.0007,.00045,depth-.010),"review_book_oat",.00014)


def build_side_table(item, w, d, h):
    review_materials(item)
    shaped_top(item,"Tampo circular de borda polida",w,d,h,.032,lambda a:(math.cos(a),math.sin(a)))
    item.lathe("Coluna torneada com garganta",0,0,[(0,w*.173),(.006,w*.208),(.026,w*.239),(.045,w*.22),
               (.074,w*.182),(.166,w*.124),(.264,w*.12),(.338,w*.145),
               (.394,w*.181),(h-.065,w*.208),(h-.039,w*.206),(h-.030,w*.174)],"review_oak_leg",72)
    for y,radius in [(h-.070,w*.210),(.038,w*.232)]:
        item.lathe("Anel na curva do torneado",0,0,[(y-.002,radius-.003),(y,radius),
                   (y+.002,radius-.001)],"review_oak_leg",64)


def build_dining_table(item, w, d, h):
    review_materials(item)
    shaped_top(item,"Tampo do jantar em carvalho maciço",w,d,h,.038,rectangular_outline)
    shaped_top(item,"Saia chanfrada sob tampo",w*.914,d*.827,h-.039,.071,rectangular_outline)
    for side in (-1,1):
        for end in (-1,1):
            foot=(side*w*.400,0,end*d*.277)
            shoulder=(side*w*.383,h-.103,end*d*.252)
            profile_leg(item,"Pé laminado levemente inclinado",foot,shoulder,.021,.027,"review_oak_leg")
    for z in (-d*.285,d*.285):
        plank(item,"Travessa longitudinal com encaixe",(0,h-.091,z),(w*.862,.061,.034),"review_oak_top")
    for x in (-w*.386,w*.386):
        plank(item,"Travessa de topo com encaixe",(x,h-.091,0),(.042,.060,d*.554),"review_oak_rail")
        for z in (-d*.284,d*.284):
            item.lathe("Cavilha de união",x,z,[(h-.123,.008),(h-.117,.008),(h-.115,.006)],"review_oak_leg",24)

    item.lathe("Vaso baixo de grés torneado",0,.062,[(h,.063),(h+.008,.085),(h+.032,.094),
               (h+.090,.080),(h+.134,.056),(h+.158,.044),(h+.166,.045),(h+.170,.039),
               (h+.165,.033),(h+.134,.043),(h+.087,.065),(h+.022,.060)],"review_ceramic_shell",72)
    # Fine throwing ridges catch grazing light around the lower half of the body.
    for y,r in [(.040,.092),(.049,.090),(.058,.088),(.068,.085)]:
        item.lathe("Marca de torno do grés",0,.062,[(h+y-.001,r-.002),(h+y,r+.0007),
                   (h+y+.0009,r-.001)],"review_ceramic_shell",56)


def curved_back(item,w,d,h):
    rings=[]
    for index in range(41):
        u=index/40
        span=(2*u-1)
        x=span*w*.466
        z=d*(.433-.149*span*span)
        cy=h-.102+.012*span*span
        thickness=.019*(1-.24*abs(span))
        height=.071*(1-.23*abs(span))
        bevel=1-.18*abs(span)**38
        rings.append([
            (x,cy+bevel*height*signed_power(math.sin(TAU*j/24),.66),
             z+thickness*signed_power(math.cos(TAU*j/24),.67))
            for j in range(24)
        ])
    return item.ring_mesh("Encosto curvado de lâminas de carvalho",rings,"review_oak_top")


def build_dining_chair(item, w, d, h):
    review_materials(item)
    seat_height = h*.543
    for side in (-1,1):
        profile_leg(item,"Pé dianteiro de carvalho",
                    (side*w*.415,0,-d*.391),(side*w*.362,seat_height-.046,-d*.321),.012,.015,"review_oak_leg")
        profile_leg(item,"Pé traseiro contínuo até o encosto",
                    (side*w*.415,0,d*.355),(side*w*.402,h-.078,d*.334),.012,.015,"review_oak_leg")
    for side in (-1,1):
        plank(item,"Longarina de madeira sob assento",(side*w*.366,seat_height-.051,0),
              (.026,.046,d*.737),"review_oak_rail")
    for end in (-1,1):
        plank(item,"Travessa frontal ou traseira almofadada",(0,seat_height-.052,d*.335*end),
              (w*.772,.040,.026),"review_oak_top")
    plank(item,"Travessa fina que liga os pés",(0,seat_height-.193,.010),
          (w*.720,.023,.032),"review_oak_top")

    item.cushion("Base moldada de carvalho", (0,seat_height-.040,-d*.012),
                 (w*.913,.037,d*.881),"review_oak_top",p=.24)
    item.cushion("Assento acolchoado sob medida", (0,seat_height-.003,-d*.029),
                 (w*.894,.078,d*.839),"review_chair_linen",p=.28)
    item.welt("Vivo contínuo na borda do assento",0,seat_height-.009,-d*.029,
              w*.896,d*.839,"review_chair_welt",radius=.00152,power=.281)
    curved_back(item,w,d,h)
    for side in (-1,1):
        item.leg("Pino embutido do encosto",(side*w*.402,h-.103,d*.354),
                 (side*w*.402,h-.103,d*.364),.006,.005,"review_brass_pin")
