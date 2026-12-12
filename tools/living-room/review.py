"""Build the editable Blender approval scene without exporting any app assets."""

import math
from pathlib import Path
import random
import sys

import bpy
from mathutils import Euler, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

from collection import Item, materials, point
from review_upholstery import build_armchair, build_sofa
from review_wood import build_coffee_table, build_dining_chair, build_dining_table, build_side_table
from review_woven import build_buffet, build_lamp, build_rug, build_tv_console

PROJECT = Path(__file__).resolve().parents[2]
FLOOR = .057


def linear_color(hex_color):
    channels = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(c / 12.92 if c < .04045 else ((c + .055) / 1.055) ** 2.4 for c in channels)


def material(name, color, roughness, *, metal=0, coat=0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*linear_color(color), 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = mat.diffuse_color
    shader.inputs['Roughness'].default_value = roughness
    shader.inputs['Metallic'].default_value = metal
    shader.inputs['Coat Weight'].default_value = coat
    return mat


def noise_finish(name, dark, light, roughness, texture_scale, relief, *, stretch=(1, 1, 1), coat=0):
    mat = material(name, light, roughness, coat=coat)
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    shader = nodes.get('Principled BSDF')
    coord = nodes.new('ShaderNodeTexCoord')
    scale = nodes.new('ShaderNodeVectorMath')
    scale.operation = 'MULTIPLY'
    scale.inputs[1].default_value = stretch
    noise = nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = texture_scale
    noise.inputs['Detail'].default_value = 3.5
    ramp = nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].position = .18
    ramp.color_ramp.elements[0].color = (*linear_color(dark), 1)
    ramp.color_ramp.elements[1].position = .83
    ramp.color_ramp.elements[1].color = (*linear_color(light), 1)
    bump = nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = .28
    bump.inputs['Distance'].default_value = relief
    links.new(coord.outputs['Object'], scale.inputs[0])
    links.new(scale.outputs['Vector'], noise.inputs['Vector'])
    links.new(noise.outputs['Fac'], ramp.inputs['Fac'])
    links.new(ramp.outputs['Color'], shader.inputs['Base Color'])
    links.new(noise.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], shader.inputs['Normal'])
    return mat


def move_to(obj, collection):
    for source in list(obj.users_collection):
        source.objects.unlink(obj)
    collection.objects.link(obj)


def collection(name):
    result = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(result)
    return result


def place(key, label, builder, size, x, elevation, depth, rotation, finishes, target):
    item = Item(label, finishes)
    builder(item, *size)
    item.root.location = point(x, elevation, depth)
    item.root.rotation_euler.z = math.radians(-rotation)
    item.root['asset_id'] = key
    item.root['envelope_m'] = list(size)
    item.root['estado'] = 'Revisão · aguardando aprovação'
    for part in [item.root, *item.root.children_recursive]:
        move_to(part, target)
    return item.root


def box(name, center, size, mat, target, radius=.002):
    x, z, y = (value / 2 for value in size)
    vertices = [(-x,-y,-z),(x,-y,-z),(x,y,-z),(-x,y,-z),(-x,-y,z),(x,-y,z),(x,y,z),(-x,y,z)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], [(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)])
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    target.objects.link(obj)
    obj.location = point(*center)
    mesh.materials.append(mat)
    if radius:
        bevel = obj.modifiers.new('Arestas suavizadas', 'BEVEL')
        bevel.width, bevel.segments, bevel.harden_normals = radius, 3, True
    return obj


def strands(name, paths, radius, mat, target):
    mesh = bpy.data.curves.new(name, 'CURVE')
    mesh.dimensions = '3D'
    mesh.resolution_u = 1
    mesh.bevel_depth, mesh.bevel_resolution = radius, 2
    for path in paths:
        spline = mesh.splines.new('POLY')
        spline.points.add(len(path) - 1)
        for sample, xyz in zip(spline.points, path):
            sample.co = (*point(*xyz), 1)
    obj = bpy.data.objects.new(name, mesh)
    mesh.materials.append(mat)
    target.objects.link(obj)
    return obj


def curtain(name, left, right, depth, height, waves, open_amount, mat, target):
    columns, rows = 111, 60
    vertices, faces = [], []
    for row in range(rows + 1):
        t = row / rows
        for col in range(columns + 1):
            u = col / columns
            phase = math.tau * (u * waves + .07 * math.sin(math.tau * u * 2.7) + .06 * t)
            amplitude = (.026 + .030 * (1 - t)**2) * (1 + .20 * math.sin(math.tau * u * 1.8))
            x = left + (right - left) * u + open_amount * (u - .5) * math.sin(math.pi * t)
            z = depth + amplitude * math.sin(phase) + .007 * math.sin(2 * phase + t)
            y = FLOOR + .032 + (height - .032) * t + .014 * math.cos(phase + .5) * (1 - t)**7
            vertices.append(point(x, y, z))
    stride = columns + 1
    for row in range(rows):
        for col in range(columns):
            i = row * stride + col
            faces.append((i, i + 1, i + stride + 1, i + stride))
    geom = bpy.data.meshes.new(name)
    geom.from_pydata(vertices, [], faces)
    geom.update()
    for polygon in geom.polygons:
        polygon.use_smooth = True
    obj = bpy.data.objects.new(name, geom)
    geom.materials.append(mat)
    target.objects.link(obj)
    return obj


def room_shell(target, decor):
    plaster = noise_finish('Pintura mineral quente', 'bdb4a4', 'ddd5ca', .86, 86, .004)
    tile = noise_finish('Porcelanato acetinado com nuvens minerais', 'aaa69c', 'd3cfc3', .48, 4.5, .008)
    grout = material('Junta mineral cinza quente', '969188', .84)
    dark = material('Esquadria de alumínio escovado', '272725', .36, metal=.45)
    size = .89
    box('Base do piso da sala', (8.08,.014,16.43), (3.55,.08,7.25), grout, target)
    for i in range(4):
        for j in range(8):
            box('Placa de porcelanato', (6.36+size*(i+.5),.047,12.86+size*(j+.5)),
                (size-.003,.020,size-.003), tile, target, .001)
    box('Parede lateral da sala', (9.81,2.32,16.35), (.14,4.55,7.28), plaster, target, .004)
    box('Parede lateral do painel de TV', (6.39,2.32,17.62), (.14,4.55,4.42), plaster, target, .004)
    box('Parede de fundo do jantar', (8.52,2.32,12.75), (2.64,4.55,.14), plaster, target, .004)
    box('Parede de apoio no fundo da transição', (5.95,2.28,12.08), (2.75,4.48,.14), plaster, target, .004)
    box('Forro de gesso', (8.08,4.58,16.36), (3.56,.08,7.28), plaster, target)
    box('Ombreira esquerda do envidraçado', (6.63,2.32,19.98), (.58,4.55,.18), plaster, target)
    box('Ombreira direita do envidraçado', (9.54,2.32,19.98), (.50,4.55,.18), plaster, target)
    box('Travessa sobre o envidraçado', (8.11,4.37,19.98), (2.95,.45,.18), plaster, target)
    box('Peitoril da fachada', (8.11,.17,19.98), (2.95,.22,.18), plaster, target)
    for x in (6.93,8.12,9.29):
        box('Montante da janela frontal', (x,2.215,19.90), (.032,3.89,.045), dark, target, .0015)
    for y in (.28,2.77,4.15):
        box('Travessa da janela frontal', (8.11,y,19.90), (2.38,.032,.043), dark, target, .0015)
    box('Rodapé lateral', (9.73,.10,16.4), (.026,.085,7.08), plaster, target, .002)
    box('Rodapé do painel', (6.475,.10,17.54), (.022,.085,4.16), plaster, target, .002)

    voile = noise_finish('Voil de linho translúcido', 'd2c9b8', 'efeadc', .80, 280, .003)
    nodes, links = voile.node_tree.nodes, voile.node_tree.links
    principled = nodes.get('Principled BSDF')
    principled.inputs['Sheen Weight'].default_value = .33
    transmitted = nodes.new('ShaderNodeBsdfTranslucent')
    transmitted.inputs['Color'].default_value = (*linear_color('eee4d3'), 1)
    cloth_mix = nodes.new('ShaderNodeMixShader')
    glass_mix = nodes.new('ShaderNodeMixShader')
    cloth_mix.inputs[0].default_value = .52
    glass_mix.inputs[0].default_value = .34
    links.new(principled.outputs[0], cloth_mix.inputs[1])
    links.new(transmitted.outputs[0], cloth_mix.inputs[2])
    links.new(cloth_mix.outputs[0], glass_mix.inputs[1])
    links.new(nodes.new('ShaderNodeBsdfTransparent').outputs[0], glass_mix.inputs[2])
    links.new(glass_mix.outputs[0], nodes.get('Material Output').inputs['Surface'])
    flax = noise_finish('Linho denso cor aveia tostada', '9f896c', 'c2ac8e', .94, 210, .004, stretch=(3,1,1))
    flax.node_tree.nodes.get('Principled BSDF').inputs['Sheen Weight'].default_value = .23
    curtain('Voil frontal esquerdo', 7.01, 8.12, 19.74, 4.27, 8, .055, voile, decor)
    curtain('Voil frontal direito', 8.13, 9.22, 19.74, 4.27, 8, .055, voile, decor)
    curtain('Cortina lateral de linho à esquerda', 6.83, 7.17, 19.56, 4.28, 4, .055, flax, decor)
    curtain('Cortina lateral de linho à direita', 9.13, 9.47, 19.57, 4.28, 4, .055, flax, decor)


def plant(name, x, base, depth, scale, target, seed):
    randomizer = random.Random(seed)
    palm = noise_finish(name+' · folha acetinada','31623b','6b8b46',.41,35,.006,coat=.12)
    blade_dark = material('Caules verde-oliva','526337',.58)
    ceramic = noise_finish(name+' · vaso de cerâmica fosca','a69a83','cdbca1',.58,52,.006)
    item = Item(name, {'leaf':palm,'pot':ceramic})
    item.root.location = point(x, base, depth)
    size = scale
    item.lathe('Vaso torneado de cerâmica',0,0,[(0,.23*size),(.045*size,.29*size),(.36*size,.34*size),(.40*size,.325*size),(.39*size,.29*size),(.08*size,.21*size)],'pot',64)
    paths = []
    for i in range(13):
        direction = 2.40*i
        side = Vector((math.cos(direction),0,math.sin(direction)))
        cross = Vector((-side.z,0,side.x))
        start = Vector((0,.34*size,0))
        extent = size * randomizer.uniform(.33,.77)
        leaf_start = start + Vector((0,size*randomizer.uniform(.30,.86),0)) + side*extent*.53
        paths.append([tuple(start.lerp(leaf_start,t/8)+side*.012*math.sin(math.pi*t/8)+Vector((x,base,depth))) for t in range(9)])
        verts, faces = [], []
        for row in range(17):
            t = row/16
            spine = leaf_start + side*extent*t*.68 + Vector((0,extent*(.16*math.sin(math.pi*t)-.26*t),0))
            for column in range(7):
                s = (column-3)/3
                width = extent*.39 * max(.002,math.sin(math.pi*t))**.85
                rib = (.047 if column==3 else .01)*extent*math.sin(math.pi*t)
                verts.append(tuple(spine+cross*s*width+Vector((0,rib-.10*extent*s*s,0))))
        for row in range(16):
            for col in range(6):
                i0 = row*7+col
                faces.append((i0,i0+1,i0+8,i0+7))
        leaf = item.mesh('Folha com nervura central',verts,faces,'leaf',closed=False)
        leaf.modifiers.new('Espessura da lâmina foliar','SOLIDIFY').thickness = .00065
    for part in [item.root, *item.root.children_recursive]:
        move_to(part, target)
    strands('Pecíolos',paths,.0045*scale,blade_dark,target)


def reed_pendant(target):
    reeds = [material('Fibra natural escura','926238',.66), material('Fibra natural dourada','ba8b50',.59), material('Fibra natural clara','d0a36c',.57)]
    graphite = material('Metal do pendente','322e28',.40,metal=.52)
    x, depth, height = 8.05, 14.60, 2.25
    paths = [[], [], []]
    for orientation in (-1,1):
        for i in range(64):
            phase = math.tau*i/64
            path = []
            for j in range(45):
                t = j/44
                angle = phase+orientation*.71*t
                radius = .090 + .343*math.sin(math.pi*t*.61)**.72
                radius += .0024*math.sin(math.tau*(t*15+i/2)) * math.sin(math.pi*t)
                path.append((x+radius*math.cos(angle), height+.43*(1-t), depth+radius*math.sin(angle)))
            paths[(i+orientation)%3].append(path)
    for i, mat in enumerate(reeds):
        strands('Pendente · fibra cruzada', paths[i], .0030, mat, target)
    for elevation, radius in ((height,.426),(height+.012,.427),(height+.42,.127),(height+.43,.105)):
        ring = [(x+radius*math.cos(math.tau*j/144),elevation,depth+radius*math.sin(math.tau*j/144)) for j in range(145)]
        strands('Pendente · aro de amarração', [ring], .006, reeds[0], target)
    strands('Pendente · cabo elétrico',[[(x,height+.43,depth),(x,4.54,depth)]],.006,graphite,target)
    box('Canopla do pendente',(x,4.535,depth),(.104,.026,.104),graphite,target,.008)


def artwork(target):
    frame = noise_finish('Carvalho fumê das molduras','65482f','977353',.52,22,.005,stretch=(4,4,.24))
    paper = noise_finish('Papel de algodão para gravura','c9bca3','ece4d3',.92,110,.003)
    ink = material('Pigmento verde oliva','586653',.95)
    ochre = material('Pigmento terra de Siena','a2674c',.93)
    for index, depth in enumerate((16.82,18.0)):
        x, height = 9.703, 2.05
        box('Passepartout e papel de algodão',(x,height,depth),(.024,.880,.615),paper,target,.001)
        for direction in (-1,1):
            box('Travessa com meia-esquadria',(x-.011,height+direction*.446,depth),(.043,.031,.65),frame,target,.003)
            box('Montante da moldura',(x-.011,height,depth+direction*.31),(.043,.89,.030),frame,target,.003)
        paths = []
        for row in range(11):
            lines = []
            for j in range(56):
                u = j/55
                d = -.23 + .46*u
                y = -.27+.029*row + .081*math.sin(math.tau*(u*.91+index*.34)+row*.2) + .052*math.cos(3.3*u+row*.17)
                lines.append((x-.014,height+y,depth+d))
            paths.append(lines)
        strands('Gravura · curvas de paisagem',paths,.00115,ink,target)
        orbit = [(x-.014,height+.14+.092*math.sin(math.tau*j/80),depth+.02+.092*math.cos(math.tau*j/80)) for j in range(81)]
        strands('Gravura · sol pálido',[orbit],.0019,ochre,target)


def decorate(joinery, context):
    veneer = noise_finish('Carvalho natural do painel · poro vertical','79502e','bb8853',.47,16,.007,stretch=(8,8,.19),coat=.13)
    shelf = noise_finish('Carvalho do aparador e prateleiras','9e734c','c89d6b',.48,28,.006,stretch=(.42,4,4),coat=.13)
    lacquer = material('Alumínio da TV','201f20',.35,metal=.68)
    screen = material('Vidro de TV desligada','030508',.29,coat=.025)
    screen.node_tree.nodes.get('Principled BSDF').inputs['Specular IOR Level'].default_value = .073
    backing = material('Entrepaineis de carvalho','624429',.77)
    box('Fundo do painel de TV',(6.506,1.93,17.4),(.05,2.70,2.85),backing,joinery)
    for i in range(3):
        box('Folha de carvalho com junta de sombra',(6.529,1.93,16.45+i*.95),(.052,2.70,.946),veneer,joinery,.002)
    box('Carcaça delgada da TV',(6.614,1.55,17.40),(.044,.990,1.650),lacquer,joinery,.009)
    box('Vidro da TV',(6.639,1.55,17.40),(.008,.968,1.628),screen,joinery,.003)
    box('Aparador atrás do sofá',(9.56,.70,17.20),(.16,.10,2.70),veneer,joinery,.007)
    for d in (16.05,18.35):
        box('Pé recuado do aparador',(9.56,.374,d),(.066,.64,.072),veneer,joinery,.005)
    for i,(y,x,length) in enumerate(((1.45,7.68,.96),(1.87,8.48,2.32),(2.29,8.33,2.24),(2.70,8.56,2.15))):
        box('Prateleira do jantar',(x,y,12.98),(length,.044,.27),shelf,joinery,.004)
        if i:
            for j in range(i+2):
                color = ('aba18f','576457','ad7956','d8c6a3','5a524a')[j%5]
                book = material('Capa de livro em tecido',color,.79)
                place_x = x - length*.38 + .044*j
                h = .15 + .046*((j+1)%3)
                box('Livro de capa rígida',(place_x,y+.024+h/2,12.99),(.037,h,.144),book,joinery,.001)
    reed_pendant(joinery)
    artwork(context)
    plant('Planta da sala', 9.40, FLOOR, 19.46, .71, context, 63)
    plant('Planta da estante do jantar', 8.99, 2.724, 12.98, .23, context, 22)


def existing_devices(target):
    placements = {
        'soundbar': (6.82, .551, 17.40, 90), 'subwoofer': (6.85, .086, 18.86, 90),
        'rear-speaker': (9.56, .750, 16.37, -90), 'echo-dot': (6.83, .551, 16.38, 90),
    }
    with bpy.data.libraries.load(str(PROJECT/'assets/blender/media-devices.blend'), link=False) as (src, dst):
        dst.objects = src.objects
    for root in dst.objects:
        if root is None or root.type != 'EMPTY' or root.name not in placements:
            continue
        x, elevation, depth, rotation = placements[root.name]
        root.location, root.rotation_euler.z = point(x,elevation,depth), math.radians(-rotation)
        for part in [root, *root.children_recursive]:
            target.objects.link(part)
        if root.name == 'rear-speaker':
            other = root.copy()
            other.location = point(x,elevation,18.02)
            target.objects.link(other)
            for child in root.children:
                twin = child.copy()
                twin.parent = other
                target.objects.link(twin)


def camera(name, xyz, destination, lens, target):
    data = bpy.data.cameras.new(name)
    data.lens, data.clip_start = lens, .04
    obj = bpy.data.objects.new(name, data)
    obj.location = point(*xyz)
    obj.rotation_euler = (Vector(point(*destination)) - obj.location).to_track_quat('-Z','Y').to_euler()
    target.objects.link(obj)
    return obj


def area_light(name, xyz, destination, power, color, size, target, height=None):
    data = bpy.data.lights.new(name, 'AREA')
    data.energy, data.color = power, linear_color(color)
    data.shape, data.size = ('RECTANGLE' if height else 'DISK'), size
    if height:
        data.size_y = height
    obj = bpy.data.objects.new(name,data)
    obj.location = point(*xyz)
    obj.rotation_euler = (Vector(point(*destination))-obj.location).to_track_quat('-Z','Y').to_euler()
    target.objects.link(obj)


def light_scene(target):
    world = bpy.data.worlds.new('Luz ambiente diurna')
    bpy.context.scene.world = world
    world.use_nodes = True
    background = world.node_tree.nodes.get('Background')
    background.inputs['Color'].default_value = (.75,.82,1,1)
    background.inputs['Strength'].default_value = .28
    area_light('Luz ampla da janela', (8.15,2.65,20.72), (8.15,1,16.72), 480, 'fff0de', 2.55, target, 3.25)
    area_light('Preenchimento suave do interior',(7.93,3.77,14.05),(8.35,1.08,18.4),165,'fff5eb',2.4,target)
    area_light('Luz suave do jantar',(7.50,3.35,16.00),(8.22,1.08,13.5),125,'eaf1ff',2.3,target)
    sun = bpy.data.lights.new('Sol de fim de tarde', 'SUN')
    sun.energy, sun.angle, sun.color = 2.1, math.radians(2.4), linear_color('ffddbb')
    obj = bpy.data.objects.new(sun.name, sun)
    obj.rotation_euler = Vector((-.30, .92, -.56)).to_track_quat('-Z','Y').to_euler()
    target.objects.link(obj)


def build(output):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.name = 'Sala de estar e jantar · revisão 01'
    scene.unit_settings.system = 'METRIC'
    scene['estado'] = 'Arquivo de aprovação. Modelos ainda em revisão.'
    scene['contexto'] = 'Implantação dos móveis baseada no modelo atual. Luz, cortinas e paredes de apoio compõem o estúdio de revisão.'
    context = collection('Ambiente de revisão')
    furniture = collection('Sala de estar')
    dining = collection('Sala de jantar')
    joinery = collection('Marcenaria, TV e luminárias')
    devices = collection('Equipamentos existentes')
    staging = collection('Câmeras e luzes')
    room_shell(context, context)
    decorate(joinery, context)
    existing_devices(devices)

    finishes = materials()
    furniture_models = [
        ('living-sofa','Sofá em L · linho',build_sofa,(2.60,1.18,.88),8.92,FLOOR,17.15,-90),
        ('living-chair','Poltrona esquerda · couro terracota',build_armchair,(.72,.73,.78),7.50,FLOOR,19.14,-20),
        ('living-chair-b','Poltrona direita · couro terracota',build_armchair,(.72,.73,.78),8.55,FLOOR,19.14,15),
        ('living-coffee','Mesa de centro · carvalho',build_coffee_table,(1.10,.65,.36),7.80,FLOOR,17.20,90),
        ('living-side-table','Mesa de apoio · carvalho',build_side_table,(.36,.36,.48),7.83,FLOOR,18.10,0),
        ('living-rug','Tapete · trama e pelo',build_rug,(2.75,3.80,.025),8.05,FLOOR+.002,17.35,0),
    ]
    for model in furniture_models:
        place(*model, finishes, furniture)
    place('living-lamp','Abajur cogumelo',build_lamp,(.28,.28,.33),6.92,.55,18.19,0,finishes,joinery)
    place('tv-rack','Rack de TV suspenso · carvalho e trama',build_tv_console,(2.43,.48,.42),6.75,.13,17.39,90,finishes,joinery)
    place('dining-buffet','Buffet do jantar · portas de trama',build_buffet,(2.36,.40,.82),8.39,.08,13.04,180,finishes,dining)
    place('dining-table','Mesa de jantar · carvalho',build_dining_table,(1.75,.88,.76),8.05,FLOOR,14.60,0,finishes,dining)
    for row,depth,rotation in [('a',14.06,180),('b',15.14,0)]:
        for x in (7.50,8.05,8.60):
            place(f'chair-{row}-{x}','Cadeira de jantar · estrutura em carvalho',build_dining_chair,
                  (.45,.47,.84),x,FLOOR,depth,rotation,finishes,dining)

    main = camera('Sala · vista principal',(7.40,1.72,14.58),(8.14,.88,18.29),24,staging)
    camera('Estofados · costuras e caimento',(6.71,1.44,16.42),(8.45,.64,18.68),30,staging)
    camera('Rack · trama e marcenaria',(9.09,1.18,16.09),(6.76,.74,17.59),43,staging)
    camera('Jantar · mesa e buffet',(7.18,1.64,17.48),(8.43,1.25,13.79),29,staging)
    light_scene(staging)
    scene.camera = main
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.cycles.adaptive_threshold = .033
    scene.cycles.transparent_max_bounces = 10
    scene.render.resolution_x, scene.render.resolution_y = 1440, 1060
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    scene.view_settings.exposure = .12
    notes = bpy.data.texts.new('Sobre a revisão 01')
    notes.write('Revisão dos móveis da sala de estar e jantar\n\n'
                'As coleções separam os móveis de estar, jantar e marcenaria. '
                'O ambiente de revisão fornece piso, luz e cortinas para inspecionar as peças.\n\n'
                'As quatro câmeras mostram o conjunto, os estofados, o rack e o jantar. '
                'A cena permanece editável, com materiais e texturas dentro do arquivo.\n\n'
                'Este arquivo está aguardando aprovação para integração ao Home Sweet Home.\n')

    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != 'VIEW_3D':
                continue
            space = area.spaces.active
            space.overlay.show_overlays = False
            space.shading.color_type = 'MATERIAL'
            space.shading.show_cavity = True
            space.shading.cavity_type = 'WORLD'
            space.region_3d.view_location = point(8.11, .92, 16.93)
            space.region_3d.view_distance = 6.7
            space.region_3d.view_rotation = Euler((1.01,0,.68),'XYZ').to_quaternion()
            space.region_3d.view_perspective = 'CAMERA'

    bpy.ops.object.select_all(action='DESELECT')
    bpy.data.orphans_purge(do_recursive=True)
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True)


if __name__ == '__main__':
    target, = sys.argv[sys.argv.index('--')+1:]
    build(Path(target).resolve())
