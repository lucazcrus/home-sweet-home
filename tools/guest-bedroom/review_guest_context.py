"""Rebuild the guest bedroom's existing architecture around the review furniture."""

import json
import math
from pathlib import Path
import random

from review import Item, box, linear_color, material, move_to, noise_finish, point


PROJECT = Path(__file__).resolve().parents[2]
ROOM_WALLS = (
    "Quarto hóspedes - acesso norte",
    "Quarto hóspedes - acesso sul",
    "Lavabo hóspedes - ombreira esquerda",
    "Lavabo hóspedes - parede junto à porta",
    "Lavabo hóspedes - verga da porta",
    "Jardim de inverno - peitoril hóspedes",
    "Jardim de inverno - verga hóspedes",
    "Jardim de inverno - canto hóspedes esquerdo",
    "Jardim de inverno - canto hóspedes direito",
)


def plan_box(source, finish, target, *, depth_bounds=None, radius=.00065):
    depth = source["y"]
    half = source["sy"] / 2
    start, end = depth - half, depth + half
    if depth_bounds is not None:
        start = max(start, depth_bounds[0])
        end = min(end, depth_bounds[1])
    return box(source["name"], (source["x"], source["z"], (start + end) / 2),
               (source["sx"], source["sz"], end - start), finish, target, radius)


def floor_finish(index, tone):
    dark, pale = tone
    mat = noise_finish(f"Assoalho dos hóspedes · carvalho {index}", dark, pale, .48,
                       11, .0012, stretch=(5.8, .20, 4.8), coat=.09)
    shader = mat.node_tree.nodes.get('Principled BSDF')
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    vector = next(node for node in nodes if node.bl_idname == 'ShaderNodeVectorMath')
    source = nodes.new('ShaderNodeTexNoise')
    source.inputs['Scale'].default_value = 68
    source.inputs['Detail'].default_value = 2
    source.inputs['Roughness'].default_value = .58
    micro = nodes.new('ShaderNodeBump')
    micro.inputs['Distance'].default_value = .00035
    micro.inputs['Strength'].default_value = .31
    links.new(vector.outputs[0], source.inputs['Vector'])
    links.new(source.outputs['Fac'], micro.inputs['Height'])
    links.new(shader.inputs['Normal'].links[0].from_socket, micro.inputs['Normal'])
    links.new(micro.outputs['Normal'], shader.inputs['Normal'])
    return mat


def timber_floor(source, target, tones, seam, depth_bounds=None, end_x=None):
    x0, x1 = (source['x'] + sign * source['sx'] / 2 for sign in (-1, 1))
    d0, d1 = (source['y'] + sign * source['sy'] / 2 for sign in (-1, 1))
    if end_x is not None:
        x1 = min(x1, end_x)
    if depth_bounds is not None:
        d0, d1 = max(d0, depth_bounds[0]), min(d1, depth_bounds[1])
    top = source['z'] + source['sz'] / 2
    plank_height = .012
    box(source['name'] + ' · base', ((x0 + x1) / 2, source['z'] - plank_height / 2, (d0 + d1) / 2),
        (x1 - x0, source['sz'] - plank_height, d1 - d0), seam, target, 0)

    rng = random.Random(8227 + round(x0 * 100))
    count = math.ceil((x1 - x0) / .161)
    pitch = (x1 - x0) / count
    for row in range(count):
        x = x0 + row * pitch + pitch / 2
        z = d0
        length = .51 + (row % 5) * .193
        while d1 - z > .002:
            length = min(length, d1 - z)
            if d1 - z - length < .18:
                length = d1 - z
            board = box('Régua de carvalho · junta desencontrada',
                        (x, top - plank_height / 2, z + length / 2),
                        (pitch - .0010, plank_height, length - .0010),
                        rng.choice(tones), target, .0004)
            # Alternate the cut faces so the grain does not repeat along the aisle.
            if rng.random() > .5:
                board.rotation_euler.z = math.pi
            z += length
            length = rng.uniform(.87, 1.55)


def window(source, center_post, target):
    anodized = noise_finish('Janela do jardim · alumínio preto acetinado', '252829', '3a3c3b',
                            .35, 172, .00017, stretch=(1.3, .68, 2.2))
    anodized.node_tree.nodes.get('Principled BSDF').inputs['Metallic'].default_value = .53
    rubber = material('Janela do jardim · gaxeta de borracha', '212221', .86)
    glass = material('Janela do jardim · vidro incolor', 'd9e7e3', .065)
    nodes, links = glass.node_tree.nodes, glass.node_tree.links
    clear = nodes.new('ShaderNodeBsdfTransparent')
    clear.inputs['Color'].default_value = (.985, .992, .99, 1)
    reflection = nodes.new('ShaderNodeBsdfGlossy')
    reflection.inputs['Roughness'].default_value = .055
    fresnel = nodes.new('ShaderNodeFresnel')
    fresnel.inputs['IOR'].default_value = 1.18
    mix = nodes.new('ShaderNodeMixShader')
    links.new(fresnel.outputs[0], mix.inputs[0])
    links.new(clear.outputs[0], mix.inputs[1])
    links.new(reflection.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], nodes.get('Material Output').inputs['Surface'])
    nodes.remove(nodes.get('Principled BSDF'))

    x, y, z = (source[axis] for axis in ('x', 'z', 'y'))
    width, height = source['sx'], source['sz']
    border, track = .034, .058
    for sign in (-1, 1):
        box('Esquadria · batente lateral', (x + sign * (width - border) / 2, y, z),
            (border, height, track), anodized, target, .0011)
        box('Esquadria · trilho longitudinal', (x, y + sign * (height - border) / 2, z),
            (width - 2 * border, border, track), anodized, target, .0011)
    plan_box(center_post, anodized, target, radius=.0012)
    interior_width = width / 2 - border - center_post['sx'] / 2
    interior_height = height - 2 * border
    for sign in (-1, 1):
        glass_x = x + sign * (interior_width + center_post['sx']) / 2
        track_z = z + sign * .011
        for end in (-1, 1):
            box('Esquadria · baguete lateral', (glass_x + end * (interior_width - .008) / 2, y, track_z),
                (.008, interior_height, .018), anodized, target, .0007)
            box('Esquadria · gaxeta horizontal', (glass_x, y + end * (interior_height - .006) / 2, track_z),
                (interior_width - .016, .006, .012), rubber, target, .0005)
        box('Esquadria · vidro da folha', (glass_x, y, track_z),
            (interior_width - .014, interior_height - .011, .004), glass, target, 0)
    box('Esquadria · fecho da janela de correr', (x + .020, y - .005, z + .031),
        (.018, .058, .013), anodized, target, .002)


def powder_room(plan, bath, plaster, white, target):
    for name in ('Lavabo hóspedes - parede sul', 'Lavabo hóspedes - fechamento para circulação'):
        plan_box(plan[name], plaster, target)
    tile = noise_finish('Lavabo · porcelanato acetinado existente', 'd0c9bb', 'e6e2d8', .58, 14, .001)
    floor = plan['Piso do lavabo e transição social']
    box('Piso cerâmico do lavabo, além da porta',
        ((bath['x1'] + bath['x2']) / 2, floor['z'], (bath['z1'] + bath['z2']) / 2),
        (bath['x2'] - bath['x1'], floor['sz'], bath['z2'] - bath['z1']), tile, target, 0)
    door = bath['door']
    depth = bath['z1']
    for x in (door['x1'], door['x2']):
        box('Batente do acesso exclusivo ao lavabo', (x, 1.145, depth),
            (.035, 2.18, .16), white, target, .002)
    box('Verga do batente do lavabo', ((door['x1'] + door['x2']) / 2, 2.24, depth),
        (.86, .06, .16), white, target, .002)
    box('Folha branca aberta para dentro do lavabo', (7.415, 1.115, 11.275),
        (.045, 2.10, .75), white, target, .0028)
    handle = material('Puxador do lavabo · metal grafite', '303436', .37, metal=.65)
    box('Puxador da porta dos hóspedes', (7.455, 1.05, 11.56),
        (.035, .025, .13), handle, target, .004)


def wall_trim(plan, guest, door, target):
    edge = noise_finish('Rodapé existente · amadeirado acetinado', '876142', 'ad825a', .49,
                        16, .00085, stretch=(.26, .28, 9), coat=.07)
    floor = plan['Piso dos quartos laterais']
    height = .075
    center_y = floor['z'] + (floor['sz'] + height) / 2
    thickness = .012
    trim_x0, trim_x1 = guest['x1'] + .061, guest['x2'] - .091
    trim_z0, trim_z1 = guest['z1'] + .071, guest['z2'] - .061
    for z, x0, x1 in ((trim_z0, trim_x0, trim_x1), (trim_z1, trim_x0, door['x1'] - .025),
                      (trim_z1, door['x2'] + .025, trim_x1)):
        inset = thickness / 2 if z == trim_z0 else -thickness / 2
        box('Rodapé amadeirado · parede transversal', ((x0 + x1) / 2, center_y, z + inset),
            (x1 - x0, height, thickness), edge, target, .00085)
    for x, z0, z1 in ((trim_x0, trim_z0, 8.30), (trim_x0, 9.12, trim_z1), (trim_x1, trim_z0, trim_z1)):
        inset = thickness / 2 if x == trim_x0 else -thickness / 2
        box('Rodapé amadeirado · parede lateral', (x + inset, center_y, (z0 + z1) / 2),
            (thickness, height, z1 - z0), edge, target, .00085)

    nylon = material('Placas elétricas · nylon branco acetinado', 'efece3', .39)
    cavity = material('Tomada · fundo dos alvéolos', '777268', .85)
    box('Placa branca alta · parede lateral', (trim_x1 - .004, 2.41, 9.27),
        (.009, .072, .212), nylon, target, .0026)
    box('Placa branca ao lado da janela', (9.29, 1.99, trim_z0 + .004),
        (.038, .072, .009), nylon, target, .0025)
    box('Interruptor lateral · espelho', (trim_x1 - .004, 1.10, 8.34),
        (.009, .112, .066), nylon, target, .0026)
    box('Interruptor lateral · tecla', (trim_x1 - .010, 1.10, 8.34),
        (.006, .056, .035), nylon, target, .0014)
    box('Tomada baixa · espelho', (trim_x1 - .004, .29, 8.34),
        (.009, .112, .066), nylon, target, .0026)
    for z, y in ((8.330, .293), (8.350, .293), (8.340, .300)):
        box('Tomada baixa · alvéolo', (trim_x1 - .009, y, z),
            (.001, .0033, .0033), cavity, target, .0008)


def ceiling_fixture(target):
    trim = material('Spot embutido · aro branco de alumínio', 'f2eee6', .36, metal=.28)
    inner = material('Spot embutido · refletor escovado', 'bcb5aa', .31, metal=.66)
    glass = material('Spot embutido · difusor opalino', 'f8e6c7', .30)
    shader = glass.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Emission Color'].default_value = (*linear_color('fff0d6'), 1)
    shader.inputs['Emission Strength'].default_value = .24
    fixture = Item('Spot do forro existente', {'trim': trim, 'inner': inner, 'glass': glass})
    fixture.root.location = point(8.3, 2.76, 9.3)
    fixture.root['fixture_id'] = 'ceiling-8.3-9.3'
    # Ring rolls inward to a shallow reflector around the recessed diffuser.
    def ring(label, profile, finish):
        segments = 64
        angles = [math.tau * step / segments for step in range(segments)]
        vertices = [(r * math.cos(a), y, r * math.sin(a)) for y, r in profile for a in angles]
        faces = [(row * segments + i, row * segments + (i + 1) % segments,
                  ((row + 1) % len(profile)) * segments + (i + 1) % segments,
                  ((row + 1) % len(profile)) * segments + i)
                 for row in range(len(profile)) for i in range(segments)]
        fixture.mesh(label, vertices, faces, finish)

    ring('Spot · aro chanfrado e anel de encosto',
         ((.035, .070), (.011, .075), (.004, .075), (-.008, .072),
          (-.011, .064), (-.011, .056), (-.004, .053), (.009, .058)), 'trim')
    ring('Spot · refletor interno',
         ((-.003, .053), (.005, .050), (.017, .043), (.022, .036), (.026, .038), (.011, .052)), 'inner')
    fixture.lathe('Spot · lente fosca protegida pelo aro', 0, 0,
                  ((.019, .001), (.019, .036), (.023, .037), (.024, .001)), 'glass', 64)
    for obj in (fixture.root, *fixture.root.children_recursive):
        move_to(obj, target)


def build_guest_context(target):
    project = json.loads((PROJECT / 'casa-modelo.json').read_text())
    dimensions = project['layout']
    guest = dimensions['guest']
    plan = {source['name']: source for source in project['objects']}

    plaster = noise_finish('Paredes existentes · reboco mineral marfim', 'd9d2c5', 'eee9df',
                           .89, 146, .00075)
    ceiling = noise_finish('Forro existente · gesso branco fosco', 'eae6db', 'f4f1e8',
                           .91, 120, .00054)
    enamel = material('Acesso do lavabo · esmalte acetinado branco', 'f4f0e6', .40, coat=.08)
    seam = material('Assoalho · fundo das juntas', '72563d', .84)
    tones = [floor_finish(i, pair) for i, pair in enumerate((('8b694c', 'ad8660'), ('936e4f', 'b68f68'),
                                                             ('876648', 'ae8c67'), ('8e694a', 'b89064')), 1)]
    guest_floor = plan['Piso dos quartos laterais']
    timber_floor(guest_floor, target, tones, seam)
    timber_floor(plan['Piso da circulação'], target, tones, seam,
                 depth_bounds=(guest['z1'], guest['z2']), end_x=guest_floor['x'] - guest_floor['sx'] / 2)

    for name in ROOM_WALLS:
        plan_box(plan[name], plaster, target)
    plan_box(plan['Lateral leste - hóspedes e lavabo'], plaster, target)
    plan_box(plan['Hóspedes - parede contínua junto à circulação'], plaster, target)
    plan_box(plan['Circulação - parede branca para o pátio'], plaster, target,
             depth_bounds=(guest['z1'], guest['z2']))
    plan_box(plan['Forro de gesso - Cobertura ala leste - quartos'], ceiling, target)
    powder_room(plan, dimensions['guestBath'], plaster, enamel, target)
    wall_trim(plan, guest, dimensions['guestBath']['door'], target)

    opening = plan['Janela dos hóspedes para jardim de inverno']
    post = next(obj for obj in project['objects'] if obj['name'] == 'Montante central - janela do jardim'
                and math.isclose(obj['y'], opening['y']))
    window(opening, post, target)
    ceiling_fixture(target)
