"""Editable fixture meshes for the kitchen approval scene, in Blender meters."""

import math

import bpy
from mathutils import Vector


def finish(name, color, roughness, *, metal=0, coat=0, transmission=0, emission=0, brush=None):
    values = (int(color[index:index + 2], 16) / 255 for index in (0, 2, 4))
    rgb = tuple(value / 12.92 if value < .04045 else ((value + .055) / 1.055) ** 2.4
                for value in values)
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*rgb, 1)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = material.diffuse_color
    shader.inputs['Roughness'].default_value = roughness
    shader.inputs['Metallic'].default_value = metal
    shader.inputs['Coat Weight'].default_value = coat
    shader.inputs['Transmission Weight'].default_value = transmission
    shader.inputs['Emission Color'].default_value = material.diffuse_color
    shader.inputs['Emission Strength'].default_value = emission
    if brush is not None:
        shader.inputs['Anisotropic'].default_value = .48
        coordinate = nodes.new('ShaderNodeTexCoord')
        axis = nodes.new('ShaderNodeVectorMath')
        axis.operation = 'MULTIPLY'
        axis.inputs[1].default_value = brush
        noise = nodes.new('ShaderNodeTexNoise')
        noise.inputs['Scale'].default_value = 150
        noise.inputs['Detail'].default_value = 2
        spread = nodes.new('ShaderNodeMapRange')
        spread.inputs['To Min'].default_value = roughness - .055
        spread.inputs['To Max'].default_value = roughness + .07
        grain = nodes.new('ShaderNodeBump')
        grain.inputs['Strength'].default_value = .22
        grain.inputs['Distance'].default_value = .00024
        links.new(coordinate.outputs['Object'], axis.inputs[0])
        links.new(axis.outputs['Vector'], noise.inputs['Vector'])
        links.new(noise.outputs['Fac'], spread.inputs['Value'])
        links.new(spread.outputs['Result'], shader.inputs['Roughness'])
        links.new(noise.outputs['Fac'], grain.inputs['Height'])
        links.new(grain.outputs['Normal'], shader.inputs['Normal'])
    return material


def finishes():
    return {
        'steel': finish('Inox · escovado transversal', 'c4c3bf', .29, metal=.93, brush=(.22, 1, 18)),
        'steel-vertical': finish('Inox · escovado no sentido da porta', 'c7c5c2', .31, metal=.91, brush=(16, 16, .22)),
        'edge': finish('Inox · usinado e acetinado', 'c0c2bd', .22, metal=.92),
        'graphite': finish('Grafite · metal acetinado da torneira', '353534', .31, metal=.74, coat=.13),
        'iron': finish('Ferro fundido · preto microtexturizado', '242522', .67, metal=.16),
        'enamel': finish('Esmalte preto · tampas e perfil', '222624', .34, metal=.16, coat=.2),
        'gasket': finish('Borracha · vedações, cavas e encaixes', '242424', .87),
        'black-glass': finish('Vitrocerâmica preta · superfície do cooktop', '212427', .19, coat=.45),
        'oven-glass': finish('Vidro fumê temperado · forno e micro-ondas', '878c8b', .16, coat=.22, transmission=.59),
        'shade': finish('Vidro temperado · coifa', 'dbebe7', .075, transmission=1),
        'indicator': finish('Serigrafia · marcações claras', 'd9dbcf', .58),
        'display': finish('Visor pontual · branco esverdeado', 'badad0', .40, emission=.42),
        'lamp': finish('Difusor da coifa · opalino', 'fff0d3', .40, emission=1.8),
        'brass': finish('Latão queimado · coroas e ignitores', '987d54', .47, metal=.76),
    }


def rounded_outline(width, depth, radius, segments=8):
    """A counterclockwise rounded rectangle in its own plane."""
    halfx, halfy = width / 2, depth / 2
    points = []
    for corner, (x, y) in enumerate(((halfx-radius, halfy-radius), (-halfx+radius, halfy-radius),
                                     (-halfx+radius, -halfy+radius), (halfx-radius, -halfy+radius))):
        for index in range(segments + 1):
            angle = (corner + index / segments) * math.pi / 2
            points.append((x + radius * math.cos(angle), y + radius * math.sin(angle)))
    return points


def faces_between_layers(count, layers):
    faces = []
    for layer in range(layers - 1):
        for index in range(count):
            low = layer * count
            neighbor = (index + 1) % count
            faces.append((low+index, low+neighbor, low+count+neighbor, low+count+index))
    return faces


class FixtureBuilder:
    def __init__(self, root, collection):
        self.root = root
        self.collection = collection
        self.parts = collection
        self.materials = finishes()

    def section(self, name):
        self.parts = bpy.data.collections.new(name)
        self.collection.children.link(self.parts)

    def object(self, name, data, material):
        obj = bpy.data.objects.new(name, data)
        data.materials.append(self.materials[material])
        self.parts.objects.link(obj)
        obj.parent = self.root
        obj['revisão'] = 'Eletrodomésticos e metais'
        return obj

    def mesh(self, name, center, vertices, faces, material, *, smooth=False):
        data = bpy.data.meshes.new(name)
        data.from_pydata(vertices, [], faces)
        data.update()
        if smooth:
            for polygon in data.polygons:
                polygon.use_smooth = len(polygon.vertices) == 4
        obj = self.object(name, data, material)
        obj.location = center
        return obj

    def box(self, name, center, size, material, radius=0):
        x, y, z = (edge / 2 for edge in size)
        vertices = [(-x,-y,-z), (x,-y,-z), (x,y,-z), (-x,y,-z),
                    (-x,-y,z), (x,-y,z), (x,y,z), (-x,y,z)]
        faces = [(3,2,1,0), (4,5,6,7), (0,1,5,4), (1,2,6,5), (2,3,7,6), (3,0,4,7)]
        obj = self.mesh(name, center, vertices, faces, material)
        if radius:
            edge = obj.modifiers.new('Raio usinado', 'BEVEL')
            edge.width = radius
            edge.segments = 3
            edge.harden_normals = True
        return obj

    def revolved(self, name, center, profile, material, *, axis=(0, 0, 1), steps=48):
        """A closed radial section in (radius, height) order, including internal edges."""
        vertices = []
        for radius, height in profile:
            for index in range(steps):
                angle = math.tau * index / steps
                vertices.append((radius*math.cos(angle), radius*math.sin(angle), height))
        faces = faces_between_layers(steps, len(profile))
        start = (len(profile) - 1) * steps
        faces.extend((start+index, start+(index+1)%steps, (index+1)%steps, index)
                     for index in range(steps))
        obj = self.mesh(name, center, vertices, faces, material)
        for polygon in obj.data.polygons:
            layer = polygon.index // steps
            polygon.use_smooth = abs(profile[layer][1] - profile[(layer+1)%len(profile)][1]) > 1e-5
        obj.rotation_euler = Vector((0, 0, 1)).rotation_difference(Vector(axis)).to_euler()
        return obj

    def disk(self, name, center, radius, height, material, *, axis=(0, 0, 1), steps=40):
        z = height / 2
        vertices = [(radius*math.cos(math.tau*i/steps), radius*math.sin(math.tau*i/steps), h)
                    for h in (-z, z) for i in range(steps)]
        faces = faces_between_layers(steps, 2)
        faces.extend((tuple(reversed(range(steps))), tuple(range(steps, 2*steps))))
        obj = self.mesh(name, center, vertices, faces, material, smooth=True)
        obj.rotation_euler = Vector((0, 0, 1)).rotation_difference(Vector(axis)).to_euler()
        return obj

    def paths(self, name, paths, radius, material, *, soft=False, resolution=1):
        data = bpy.data.curves.new(name, 'CURVE')
        data.dimensions = '3D'
        data.bevel_depth, data.bevel_resolution = radius, resolution
        data.use_fill_caps = True
        for path in paths:
            spline = data.splines.new('BEZIER' if soft else 'POLY')
            if soft:
                spline.bezier_points.add(len(path) - 1)
                for point, position in zip(spline.bezier_points, path):
                    point.co = position
                    point.handle_left_type = point.handle_right_type = 'AUTO'
                spline.resolution_u = 10
            else:
                spline.points.add(len(path) - 1)
                for point, position in zip(spline.points, path):
                    point.co = (*position, 1)
        return self.object(name, data, material)


def basin(builder):
    builder.section('Cuba moldada e misturador em grafite')
    x, y = 2.25, -12.29
    # One pressed surface connects the flat drainage area to the rolled lip.
    rings = (
        (.364, .690, .040, .794), (.386, .716, .042, .796), (.402, .736, .038, .808),
        (.405, .744, .035, .825), (.408, .750, .034, .912), (.414, .764, .035, .973),
        (.420, .772, .040, .983), (.437, .788, .047, .988), (.455, .802, .052, .986),
        (.455, .802, .052, .982), (.446, .793, .048, .980),
    )
    vertices = [(dx, dy, height - .79) for w, d, radius, height in rings
                for dx, dy in rounded_outline(w, d, radius)]
    count = len(vertices) // len(rings)
    walls = [tuple(reversed(face)) for face in faces_between_layers(count, len(rings))]
    walls.append(tuple(range(count)))
    builder.mesh('Cuba moldada · cantos curvos e aba contínua', (x, y, .79), vertices, walls,
                 'steel', smooth=True).modifiers.new('Chapa prensada', 'SOLIDIFY').thickness = .001
    builder.revolved('Ralo · anel de inox usinado', (x, y, .795),
                     [(.027, 0), (.037, 0), (.037, .005), (.034, .008), (.027, .008)], 'edge')
    builder.disk('Ralo · fundo escuro', (x, y, .796), .032, .002, 'gasket')
    builder.disk('Ralo · tampão central', (x, y, .800), .011, .004, 'steel')
    builder.revolved('Ralo · coroa de drenagem', (x, y, .80),
                     [(.020, 0), (.026, 0), (.026, .002), (.020, .002)], 'steel')
    slots = []
    for step in range(10):
        angle = step * math.tau / 10
        slots.append([(x + math.cos(angle)*radius, y + math.sin(angle)*radius, .801)
                      for radius in (.009, .021)])
    builder.paths('Ralo · apoios radiais separados', slots, .0019, 'steel')
    wall_x = 2.005
    builder.revolved('Misturador · canopla torneada', (wall_x, y+.01, .98),
                     [(.013, 0), (.031, 0), (.031, .010), (.028, .015), (.013, .015)], 'graphite')
    builder.disk('Misturador · corpo inferior', (wall_x, y+.01, 1.065), .022, .145, 'graphite')
    path = [(wall_x, y+.01, 1.105), (wall_x, y+.01, 1.383), (2.026, y+.01, 1.475),
            (2.097, y+.01, 1.520), (2.186, y+.01, 1.502), (2.236, y+.01, 1.429),
            (2.247, y+.01, 1.349)]
    builder.paths('Misturador · bica curva contínua', [path], .0135, 'graphite', soft=True, resolution=4)
    builder.revolved('Misturador · arejador com junta', (2.247, y+.01, 1.313),
                     [(.011, 0), (.016, 0), (.017, .007), (.016, .042), (.012, .048)], 'graphite')
    builder.disk('Misturador · tela do arejador', (2.247, y+.01, 1.314), .0115, .002, 'edge')
    builder.disk('Misturador · eixo do comando', (2.024, y-.033, 1.066), .016, .026, 'graphite',
                 axis=(0, 1, 0))
    builder.paths('Misturador · manete', [[(2.024, y-.047, 1.066), (2.042, y-.047, 1.115)]],
                  .0055, 'graphite', resolution=3)


def controls(builder, name, center, radius, axis=(0, 0, 1)):
    builder.revolved(name + ' · aro', center,
                     [(radius*.74, 0), (radius*1.12, 0), (radius*1.11, .004), (radius*.74, .004)],
                     'edge', axis=axis, steps=28)
    normal = Vector(axis)
    top = Vector(center) + normal*.012
    builder.disk(name + ' · seletor', top, radius, .019, 'graphite', axis=axis, steps=36)
    mark_start = Vector(center) + normal*.022
    mark_end = mark_start + (Vector((0, 0, radius*.72)) if axis[2] == 0 else Vector((0, radius*.72, 0)))
    builder.paths(name + ' · índice de posição', [[mark_start, mark_end]], .0009, 'indicator')


def cooktop(builder):
    builder.section('Cooktop a gás · vidro, ferro e coroas')
    x, y = 4.45, -11.85
    builder.box('Cooktop · junta sob a mesa', (x, y, .998), (.658, .858, .010), 'gasket', .003)
    builder.box('Cooktop · placa vitrocerâmica biselada', (x, y, 1.004), (.66, .86, .009), 'black-glass', .004)
    layout = [(-.18, -.26, .066), (.18, -.26, .066), (-.18, .26, .066),
              (.18, .26, .066), (0, 0, .082)]
    for index, (dx, dy, r) in enumerate(layout, 1):
        label = f'Queimador {index}'
        bx, by = x+dx, y+dy
        builder.revolved(label + ' · união no vidro', (bx, by, 1.008),
                         [(r*.73, 0), (r*1.02, 0), (r*.99, .004), (r*.73, .005)], 'edge')
        radius = r*.91
        # Alternating recesses leave the gas outlet crown visibly machined below its cap.
        steps = 96
        rings = [(radius*.80, 0), (radius, 0), (radius, .010), (radius*.82, .013), (radius*.80, .010)]
        vertices = []
        for ring, (width, height) in enumerate(rings):
            for step in range(steps):
                angle = step * math.tau / steps
                width_at_slot = width * (.92 if ring in (1, 2) and step % 4 in (1, 2) else 1)
                vertices.append((width_at_slot*math.cos(angle), width_at_slot*math.sin(angle), height))
        faces = faces_between_layers(steps, len(rings))
        last = (len(rings) - 1) * steps
        faces.extend((last+i, last+(i+1)%steps, (i+1)%steps, i) for i in range(steps))
        builder.mesh(label + ' · coroa com canais', (bx, by, 1.013), vertices, faces, 'brass')
        builder.disk(label + ' · tampa esmaltada', (bx, by, 1.031), radius*.89, .011, 'enamel')
        builder.disk(label + ' · eletrodo cerâmico', (bx+r*.92, by, 1.020), .0045, .014, 'indicator', steps=16)
        outer = r * 1.23
        builder.revolved(label + ' · aro de ferro da trempe', (bx, by, 1.016),
                         [(outer-.006, 0), (outer+.005, 0), (outer+.005, .010), (outer-.006, .010)], 'iron')
        prongs = []
        for step in range(4):
            angle = (step + .5) * math.pi / 2
            prongs.append([(bx+radial*math.cos(angle), by+radial*math.sin(angle), height)
                           for radial, height in ((outer,1.024), (outer,1.034), (outer-.010,1.046), (r*.60,1.046))])
        builder.paths(label + ' · braços elevados em ferro', prongs, .006, 'iron',
                      resolution=3)
    for index in range(5):
        knob_y = -11.54 - index*.14
        controls(builder, f'Cooktop · comando {index+1}', (4.735, knob_y, 1.0088), .016)
        arc = []
        for step in range(20):
            angle = math.pi*(.51+1.1*step/19)
            arc.append((4.735 + .023*math.cos(angle), knob_y + .023*math.sin(angle), 1.009))
        builder.paths(f'Cooktop · escala {index+1}', [arc], .00053, 'indicator')


def hood(builder):
    builder.section('Coifa · vidro curvo e dupla tela metálica')
    x, y = 4.45, -11.85
    # The finite-thickness edge catches a highlight. Interior strips follow the shallow bend.
    coords, faces = [], []
    steps, rows = 40, 12
    for side in (-1, 1):
        for i in range(steps + 1):
            dx = -.49 + .98 * i / steps
            corner = max(0, abs(dx) - .413)
            extent = .283 + math.sqrt(max(0, .077**2 - corner**2))
            bow = .045 * (1 - (dx/.49)**2)
            for j in range(rows + 1):
                coords.append((dx, extent*(2*j/rows-1), bow + side*.0031))
    stride = rows + 1
    layer = (steps + 1) * stride
    for i in range(steps):
        for j in range(rows):
            a = i*stride+j
            faces.append((a, a+1, a+stride+1, a+stride))
            faces.append((layer+a, layer+a+stride, layer+a+stride+1, layer+a+1))
    perimeter = [j for j in range(rows)]
    perimeter += [i*stride+rows for i in range(steps)]
    perimeter += [steps*stride+j for j in range(rows, 0, -1)]
    perimeter += [i*stride for i in range(steps, 0, -1)]
    for i, first in enumerate(perimeter):
        second = perimeter[(i + 1) % len(perimeter)]
        faces.append((second, first, layer+first, layer+second))
    builder.mesh('Coifa · lâmina curva com espessura e cantos polidos', (x, y, 2.123),
                 coords, faces, 'shade', smooth=True)
    builder.box('Coifa · corpo do filtro', (x, y, 2.1345), (.528, .54, .061), 'steel', .014)
    builder.box('Coifa · duto inox superior', (x, y, 2.57), (.254, .260, .49), 'steel-vertical', .009)
    builder.box('Coifa · manga telescópica inferior', (x, y, 2.352), (.280, .29, .375), 'steel-vertical', .010)
    builder.box('Coifa · faixa inferior do painel', (x, y, 2.100), (.496, .478, .008), 'gasket', .005)
    for index, center in enumerate((x-.124, x+.124), 1):
        w, d = .222, .419
        border = [(center+dx, y+dy, 2.092) for dx, dy in rounded_outline(w, d, .008, 5)]
        builder.paths(f'Coifa · moldura da tela {index}', [border+[border[0]]], .0033, 'edge')
        weave = [[(center-w/2 + i*w/31, y-d/2, 2.091), (center-w/2 + i*w/31, y+d/2, 2.091)]
                 for i in range(1, 31)]
        weave += [[(center-w/2, y-d/2 + i*d/41, 2.0903), (center+w/2, y-d/2 + i*d/41, 2.0903)]
                  for i in range(1, 41)]
        builder.paths(f'Coifa · grade de fios {index}', weave, .00077, 'steel')
    for sign in (-1, 1):
        lamp_y = y + sign*.226
        builder.revolved('Coifa · aro do spot embutido', (x, lamp_y, 2.086),
                         [(.019, 0), (.025, 0), (.025, .008), (.019, .008)], 'edge')
        builder.disk('Coifa · difusor de iluminação', (x, lamp_y, 2.088), .019, .004, 'lamp')
    for row in range(8):
        for sign in (-1, 1):
            builder.box('Coifa · fenda de ventilação', (x+sign*.065, y+.1308, 2.66+row*.011),
                        (.091, .002, .0035), 'gasket', .001)
    for step in range(4):
        builder.disk('Coifa · tecla inferior', (x+.237, y-.05+step*.034, 2.092), .005, .004, 'edge', steps=20)


def digital_display(builder, position, value, screen_width, *, numeral=.012):
    x, y, z = position
    builder.box('Janela de comando fumê', position, (screen_width, .003, .027), 'black-glass', .0012)
    step = numeral*.76
    left = x-(len(value)-1)*step/2
    horizontal = ((-.26, .48), (.26, .48)), ((-.26, 0), (.26, 0)), ((-.26, -.48), (.26, -.48))
    vertical = (((-.31, .42), (-.31, .06)), ((.31, .42), (.31, .06)),
                ((-.31, -.06), (-.31, -.42)), ((.31, -.06), (.31, -.42)))
    segments = horizontal + vertical
    numerals = {'0': (0, 2, 3, 4, 5, 6), '1': (4, 6), '2': (0, 1, 2, 4, 5),
                '3': (0, 1, 2, 4, 6), '4': (1, 3, 4, 6), '8': tuple(range(7))}
    paths = []
    for index, digit in enumerate(value):
        cx = left + step*index
        if digit == ':':
            for height in (-.20, .20):
                builder.disk('Separador do visor', (cx, y+.002, z+height*numeral),
                             .00075, .001, 'display', axis=(0, 1, 0), steps=12)
        elif digit == '-':
            paths.append([(cx+offset*numeral,y+.002,z) for offset in (-.24,.24)])
        else:
            paths.extend([(cx+dx*numeral, y+.002, z+dz*numeral) for dx,dz in segments[i]]
                         for i in numerals[digit])
    builder.paths('Segmentos do visor', paths, .00074, 'display')


def refrigerator(builder):
    builder.section('Geladeira French door · inox e vedação')
    x, y = 3.9, -14.49
    builder.box('Geladeira · gabinete de inox', (x,y,1.30), (1.10,.64,2.46), 'steel-vertical', .021)
    builder.box('Geladeira · caixilho escuro e condensador', (x,-14.165,1.29),
                (1.086,.018,2.416), 'gasket', .006)
    for center in (3.625, 4.175):
        name = 'esquerda' if center < x else 'direita'
        builder.box(f'Geladeira · porta {name}', (center,-14.150,1.67), (.534,.033,1.65), 'steel-vertical', .011)
        hx = center + (.20 if center<x else -.20)
        builder.paths(f'Geladeira · puxador {name} com retornos',
                      [[(hx,-14.132,1.374),(hx,-14.119,1.384),(hx,-14.109,1.413),
                        (hx,-14.109,1.967),(hx,-14.119,1.996),(hx,-14.132,2.006)]],
                      .009,'edge',soft=True,resolution=3)
        builder.box(f'Geladeira · faixa de topo {name}', (center,-14.150,2.493), (.501,.024,.004), 'edge', .001)
    builder.box('Geladeira · travessa intermediária', (x,-14.139,.808), (1.064,.013,.073), 'gasket', .004)
    builder.box('Geladeira · frente da gaveta do freezer', (x,-14.150,.42), (1.08,.032,.69), 'steel-vertical', .010)
    builder.paths('Geladeira · puxador curvo do freezer',
                  [[(3.556,-14.132,.66),(3.588,-14.109,.66),(4.212,-14.109,.66),(4.244,-14.132,.66)]],
                  .010,'edge',soft=True,resolution=3)
    builder.box('Geladeira · mostrador rebaixado', (3.68,-14.130,1.85), (.103,.006,.101), 'black-glass', .0027)
    digital_display(builder,(3.68,-14.125,1.869),'03',.074,numeral=.013)
    digital_display(builder,(3.68,-14.125,1.834),'-18',.074,numeral=.012)


def built_in(builder, name, center_height, height):
    x, y = 2.96, -14.214
    width = .568
    frame = height*.085
    control = height*.223
    opening = height-frame-control
    middle = center_height - (control-frame)/2
    builder.box(name+' · fundo esmaltado do nicho', (x,y-.004,middle), (.482,.008,opening), 'enamel', .003)
    for sign in (-1, 1):
        builder.box(name+' · lateral de inox', (x+sign*.267,y+.017,center_height),
                    (.034,.032,height), 'steel', .004)
    builder.box(name+' · faixa sob a porta', (x,y+.017,center_height-height/2+frame/2),
                (width,.032,frame), 'steel', .004)
    header = center_height+height/2-control/2
    builder.box(name+' · painel de comando', (x,y+.017,header), (width,.032,control), 'steel', .004)
    for sx in (-.185, .185):
        controls(builder, name, (x+sx,y+.032,header), .021, (0,1,0))
    digital_display(builder,(x,y+.0335,header),'12:00',.106)
    # The glazing sits in front of modeled racks and a matte cavity, under the machined rails.
    # A ring preserves the sightline through the thick tinted pane.
    for side in (-1, 1):
        builder.box(name+' · batente vertical', (x+side*.233,y+.043,middle), (.028,.012,opening-.012), 'gasket', .004)
        builder.box(name+' · batente horizontal', (x,y+.043,middle+side*(opening/2-.019)),
                    (.490,.012,.026), 'gasket', .004)
    glazew, glazeh = .439, opening-.050
    builder.box(name+' · vidro temperado duplo', (x,y+.048,middle), (glazew,.004,glazeh), 'oven-glass', .0018)
    if name.startswith('Forno'):
        for row in (middle-.13, middle-.051):
            rails = [[(x+i*.022,y-.001,row),(x+i*.022,y+.032,row)] for i in range(-9,10)]
            rails += [[(x-.211,y+.032,row),(x+.211,y+.032,row)]]
            builder.paths(name+' · grade interna modelada', rails, .0016, 'edge')
    else:
        plate = builder.disk(name+' · prato giratório', (x,y+.012,middle-.076), .025, .004, 'steel', steps=30)
        plate.scale.x = 3
    handle_z = center_height+height/2-control-.018
    builder.paths(name+' · puxador contínuo em inox',
                  [[(x-.214,y+.045,handle_z),(x-.194,y+.072,handle_z),
                    (x+.194,y+.072,handle_z),(x+.214,y+.045,handle_z)]],
                  .009, 'edge', soft=True, resolution=3)


def grill(builder):
    builder.section('Churrasqueira existente · tampa estampada e instrumentos')
    x, y = 2.26, -10.49
    builder.box('Churrasqueira · cassete inox', (x,y,1.075), (.56,.66,.18), 'steel', .016)
    builder.box('Churrasqueira · junta da tampa', (2.23,y,1.149), (.530,.650,.018), 'gasket', .008)
    domes = [
        (.528,.648,.035,1.152), (.528,.648,.038,1.181), (.509,.647,.050,1.231),
        (.469,.644,.070,1.290), (.392,.639,.085,1.337), (.277,.631,.093,1.369),
        (.183,.606,.077,1.379), (.120,.595,.053,1.380),
    ]
    vertices = [(dx,dy,height-1.15) for w,d,radius,height in domes for dx,dy in rounded_outline(w,d,radius)]
    n = len(vertices) // len(domes)
    faces = faces_between_layers(n, len(domes))
    start = (len(domes)-1)*n
    faces.extend((tuple(reversed(range(n))), tuple(range(start,start+n))))
    builder.mesh('Churrasqueira · tampa repuxada de inox', (2.23,y,1.15),
                 vertices, faces, 'steel', smooth=True)
    builder.paths('Churrasqueira · alça inox ventilada',
                  [[(2.466,y-.201,1.273),(2.527,y-.205,1.278),(2.535,y-.169,1.278),
                    (2.535,y+.169,1.278),(2.527,y+.205,1.278),(2.466,y+.201,1.273)]],
                  .012,'edge',soft=True,resolution=3)
    for offset in (-.22,-.07,.08,.23):
        controls(builder,'Churrasqueira · comando',(2.539,y-offset,1.06),.021,(1,0,0))
    cx, cz = 2.484, 1.315
    builder.disk('Churrasqueira · caixa do termômetro', (cx,y,cz), .027,.031,'edge',axis=(1,0,0))
    builder.disk('Churrasqueira · fundo esmaltado do mostrador', (cx+.016,y,cz),.021,.002,'enamel',axis=(1,0,0))
    ticks = []
    for i in range(9):
        angle = math.pi*(.14+.72*i/8)
        ticks.append([(cx+.0175,y+radius*math.cos(angle),cz+radius*math.sin(angle))
                      for radius in (.016,.019)])
    builder.paths('Churrasqueira · graduação do termômetro',ticks,.00060,'indicator')
    builder.paths('Churrasqueira · agulha do termômetro',
                  [[(cx+.018,y,cz),(cx+.018,y-.012,cz+.008)]],.0009,'brass')


def refine_fixtures(root, collection):
    """Replace the simplified fixtures while retaining their installed positions."""
    obsolete = (
        'Cuba inox -', 'Aro da cuba inox', 'Válvula da cuba', 'Drain perforation',
        'Torneira gourmet', 'Base da torneira', 'Ducha da torneira', 'Alavanca do misturador',
        'Cooktop a gás', 'Queimador do cooktop', 'Tampa do queimador', 'Trempe do cooktop',
        'Apoio transversal da trempe', 'Botão do cooktop', 'Gas burner micro port',
        'Vidro curvo da coifa', 'Coifa -', 'Filtro perfurado da coifa',
        'Geladeira -', 'Fridge display indicator', 'Forno elétrico -', 'Micro-ondas -', 'Grade interna do forno',
        'Churrasqueira a gás -', 'Controle da churrasqueira', 'Churrasqueira - termômetro',
    )
    original = [obj for obj in root.children if obj.name.startswith(obsolete)]
    if not original:
        raise ValueError('As peças originais da cozinha não foram encontradas.')
    for obj in original:
        bpy.data.objects.remove(obj, do_unlink=True)
    builder = FixtureBuilder(root, collection)
    basin(builder)
    cooktop(builder)
    hood(builder)
    refrigerator(builder)
    builder.section('Torre · forno e micro-ondas com vidros e controles')
    built_in(builder, 'Forno elétrico', .95, .61)
    built_in(builder, 'Micro-ondas', 1.63, .43)
    grill(builder)
