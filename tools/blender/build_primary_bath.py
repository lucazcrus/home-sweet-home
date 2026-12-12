#!/usr/bin/env python3
"""Author the primary bathroom in its original Home envelope, in metres.

The vanity and shower footprints are measured source boxes. Their construction
details, mirror and compact wall-hung toilet are explicitly modeled proposals.
There is no floor/wall duplication and no dependency on a historical checkout.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np

from bath_geometry import Scene, collision_box, rounded_rect_loop

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / 'assets/bathrooms'
MAPS = ROOT / 'assets/materials'
MANIFEST = ROOT / 'data/primary_bath_assets.json'


def palette(scene):
    return {
        'oak': scene.material('primary_oiled_oak', (.42, .27, .14), .72,
                              albedo=MAPS / 'oak_albedo.png', normal=MAPS / 'oak_normal.png',
                              roughness_texture=MAPS / 'oak_roughness.png', normal_scale=.14),
        'stone': scene.material('primary_honed_limestone', (.93, .92, .88), .7,
                                albedo=MAPS / 'stone_albedo.png', normal=MAPS / 'stone_normal.png',
                                roughness_texture=MAPS / 'stone_roughness.png'),
        'porcelain': scene.material('primary_warm_porcelain', (.88, .87, .83), .2),
        'enamel': scene.material('primary_satin_enamel', (.79, .78, .73), .32),
        'bronze': scene.material('primary_brushed_champagne', (.47, .37, .22), .29, .87),
        'chrome': scene.material('primary_polished_fittings', (.65, .67, .64), .19, .96),
        'shadow': scene.material('primary_recess_and_drain', (.075, .065, .052), .75),
        'linen': scene.material('primary_cream_linen_towel', (.85, .84, .76), .9,
                                albedo=MAPS / 'linen_albedo.png', normal=MAPS / 'linen_normal.png',
                                roughness_texture=MAPS / 'linen_roughness.png'),
    }


def ring(width, depth, radius, height, center=(1.7, 3.125), segments=8):
    loop = rounded_rect_loop(width, depth, radius, segments)
    return np.column_stack((loop[:, 0] + center[0], np.full(len(loop), height), loop[:, 1] + center[1]))


def oval(width, depth, height, center, sides=64):
    theta = np.arange(sides) * 2 * math.pi / sides
    return np.column_stack((center[0] + width / 2 * np.cos(theta),
                            np.full(sides, height), center[1] + depth / 2 * np.sin(theta)))


def rounded_vertical_panel(scene, name, center, width, height, thickness, radius, material):
    """A rounded XY slab. Its exposed face points toward negative Z."""
    loop = rounded_rect_loop(width, height, radius, 10)
    rear = np.column_stack((loop[:, 0] + center[0], loop[:, 1] + center[1],
                            np.full(len(loop), center[2] + thickness / 2)))
    front = rear.copy(); front[:, 2] -= thickness
    # XY loops are counter-clockwise toward +Z. A negative-Z extrusion gives
    # exterior side normals and opposite outward normals on its two caps.
    scene.loft(name, [rear, front], material, cap_start=True, cap_end=True)


def add_face(scene, name, center, width, height, radius, material, front=-1):
    loop = rounded_rect_loop(width, height, radius, 12)
    positions = [[center[0], center[1], center[2]]]
    positions += [[center[0] + p[0], center[1] + p[1], center[2]] for p in loop]
    triangles = [(0, i + 1, (i + 1) % len(loop) + 1) for i in range(len(loop))]
    if front < 0:
        triangles = [t[::-1] for t in triangles]
    uvs = [[(p[0] - center[0]) / width + .5, (p[1] - center[1]) / height + .5] for p in positions]
    scene.mesh(name, positions, triangles, material, normals=[[0, 0, front]] * len(positions), uvs=uvs)


def entry(scene, name, collision_parts, category='decor', **extra):
    path = OUTPUT / f'{name}.glb'
    stats = scene.write(path)
    return {'id': name, 'asset': 'res://' + str(path.relative_to(ROOT)), 'room': 'bath',
            'category': category, 'position': [0, 0, 0], 'rotation_degrees': [0, 0, 0],
            'material_profile': 'authored', 'collision': bool(collision_parts),
            'collision_parts': collision_parts, 'cast_shadows': True, **stats, **extra}


def separate_motion_parts(scene, name, predicate):
    """Partition source component arrays before material batching, without a
    geometric round trip. Positions, UVs and normals of retained parts stay exact.
    """
    moving = Scene(name)
    moving.materials = scene.materials
    moving.images = scene.images
    moving.image_keys = scene.image_keys
    for material, parts in list(scene.parts.items()):
        selected = [part for part in parts if predicate(part)]
        retained = [part for part in parts if not predicate(part)]
        if selected:
            moving.parts[material] = selected
        if retained:
            scene.parts[material] = retained
        else:
            del scene.parts[material]
    assert moving.parts, name
    return moving


def build_vanity():
    scene = Scene('Primary vanity — measured .80 × .48 footprint')
    m = palette(scene)
    # Real cabinet panels: the basin occupies a cavity above the upper drawer.
    scene.box('Recessed toe plinth', (1.7, .115, 3.18), (.66, .12, .34), m['shadow'], .012)
    scene.box('Oak base panel', (1.7, .19, 3.155), (.78, .028, .45), m['oak'], .007, uv_scale=5.)
    scene.box('Cabinet rear panel', (1.7, .537, 3.375), (.76, .67, .022), m['oak'], .004, uv_scale=5.)
    for x in (1.317, 2.083):
        scene.box('Oak end panel', (x, .54, 3.15), (.034, .72, .47), m['oak'], .008, uv_scale=5.)
    for y, h in ((.366, .30), (.704, .32)):
        scene.box('Rounded oak drawer front', (1.7, y, 2.932), (.75, h, .032), m['oak'], .009, uv_scale=5.)
        scene.box('Drawer interior lip', (1.7, y + h / 2 - .012, 2.959), (.70, .018, .018), m['shadow'], .003)
        scene.cylinder('Brushed pull rail', (1.49, y + h / 2 - .046, 2.914),
                       (1.91, y + h / 2 - .046, 2.914), .005, m['bronze'], 16)
        for x in (1.50, 1.90):
            scene.cylinder('Pull stand-off', (x, y + h / 2 - .046, 2.916),
                           (x, y + h / 2 - .046, 2.932), .004, m['bronze'], 12)

    # Countertop annulus, not a solid box hiding the washbasin.
    outer0 = ring(.8, .48, .026, .9, (1.7, 3.15))
    outer1 = ring(.8, .48, .026, .93, (1.7, 3.15))
    hole1 = ring(.510, .304, .065, .93)
    hole0 = ring(.510, .304, .065, .9)
    scene.loft('Countertop outside edge', [outer0, outer1], m['stone'])
    scene.loft('Stone top with actual basin opening', [outer1, hole1], m['stone'])
    scene.loft('Cut edge around basin', [hole1, hole0], m['stone'])

    sections = [(.515, .308, .068, .925), (.501, .294, .064, .931),
                (.479, .272, .058, .926), (.467, .257, .056, .912),
                (.426, .216, .053, .851), (.344, .157, .048, .805),
                (.218, .102, .041, .786), (.044, .044, .022, .780)]
    scene.loft('Continuous recessed porcelain bowl', [ring(w, d, r, y) for w, d, r, y in sections], m['porcelain'])
    scene.cylinder('Dark waste opening', (1.7, .776, 3.125), (1.7, .779, 3.125), .02, m['shadow'], 36)
    scene.lathe('Pop-up waste metal rim', [(.020, .779), (.022, .782), (.019, .785), (.014, .785), (.014, .782)],
                m['chrome'], center=(1.7, 0, 3.125), sides=40)
    scene.cylinder('Waste cap', (1.7, .782, 3.125), (1.7, .784, 3.125), .014, m['chrome'], 36)
    # Curved mixer with actual cylindrical metal section and nozzle.
    path = [(1.7, .938, 3.32), (1.7, 1.02, 3.32), (1.7, 1.105, 3.32)]
    path += [(1.7, 1.105 + .075 * math.sin(t), 3.245 + .075 * math.cos(t))
             for t in np.linspace(.01, math.pi, 22)]
    path.append((1.7, 1.086, 3.17))
    scene.tube('Bent monobloc mixer spout', path, .012, m['bronze'], 20)
    scene.cylinder('Mixer deck escutcheon', (1.7, .932, 3.32), (1.7, .941, 3.32), .024, m['bronze'], 40)
    scene.cylinder('Aerator sleeve', (1.7, 1.085, 3.17), (1.7, 1.099, 3.17), .014, m['chrome'], 28)
    scene.cylinder('Aerator dark face', (1.7, 1.083, 3.17), (1.7, 1.085, 3.17), .010, m['shadow'], 24)
    scene.cylinder('Mixer side cartridge', (1.705, .985, 3.32), (1.75, .985, 3.32), .015, m['bronze'], 24)
    scene.cylinder('Mixer small control lever', (1.747, .985, 3.32), (1.747, 1.043, 3.32), .004, m['bronze'], 16)

    # Quiet daily-use objects, all inside the measured countertop footprint.
    scene.box('Soap tray', (1.405, .935, 3.27), (.145, .01, .15), m['stone'], .004)
    scene.lathe('Ceramic soap dispenser', [(0, .94), (.029, .94), (.034, .95), (.034, 1.03),
                                         (.027, 1.05), (.019, 1.057), (.019, 1.066)],
                m['enamel'], center=(1.408, 0, 3.28), sides=40)
    scene.cylinder('Soap pump neck', (1.408, 1.06, 3.28), (1.408, 1.085, 3.28), .009, m['bronze'], 20)
    scene.box('Soap pump head', (1.408, 1.088, 3.264), (.018, .008, .051), m['bronze'], .003)
    for n in range(3):
        scene.box('Folded cotton face cloth', (1.998, .939 + .012 * n, 3.132), (.145, .014, .19),
                  m['linen'], .006, segments=4, uv_scale=3.0)
    for shift in (0, .012):
        scene.tube('Towel stitched hem', [(1.939 + .12 * i / 16, .974, 3.047 + shift + .002 * math.sin(i / 3))
                                         for i in range(17)], .0008, m['linen'], 6)

    drawer_components = {'Rounded oak drawer front', 'Drawer interior lip',
                         'Brushed pull rail', 'Pull stand-off'}
    drawer = separate_motion_parts(scene, 'Primary vanity lower drawer',
                                   lambda part: part['name'] in drawer_components
                                   and part['positions'][:, 1].max() < .60)
    # The formerly sealed drawer now has a shallow box, so opening it reveals
    # actual sides and a base rather than a floating front or a solid block.
    drawer.box('Lower drawer oak base', (1.7, .243, 3.136), (.69, .018, .352),
               m['oak'], .004, uv_scale=5.)
    for x in (1.363, 2.037):
        drawer.box('Lower drawer oak side', (x, .354, 3.136), (.016, .204, .352),
                   m['oak'], .004, uv_scale=5.)
    drawer.box('Lower drawer oak back', (1.7, .354, 3.304), (.66, .204, .016),
               m['oak'], .004, uv_scale=5.)
    parts = [collision_box((1.7, .115, 3.18), (.66, .12, .34)),
             collision_box((1.7, .19, 3.155), (.78, .028, .45)),
             collision_box((1.7, .537, 3.375), (.76, .67, .022)),
             collision_box((1.7, .704, 2.932), (.75, .32, .032))]
    parts += [collision_box((x, .54, 3.15), (.034, .72, .47)) for x in (1.317, 2.083)]
    # Four narrow top strips leave the .510 × .304 opening genuinely empty.
    parts += [collision_box((1.3725, .915, 3.15), (.145, .03, .48)),
              collision_box((2.0275, .915, 3.15), (.145, .03, .48)),
              collision_box((1.7, .915, 2.9415), (.51, .03, .063)),
              collision_box((1.7, .915, 3.3335), (.51, .03, .113)),
              collision_box((1.7, .779, 3.125), (.22, .014, .104)),
              collision_box((1.476, .85, 3.125), (.028, .13, .21)),
              collision_box((1.924, .85, 3.125), (.028, .13, .21)),
              collision_box((1.7, .85, 3.004), (.41, .13, .028)),
              collision_box((1.7, .85, 3.246), (.41, .13, .028))]
    fixed = entry(scene, 'primary-vanity', parts,
                 measured_footprint={'center': [1.7, .48, 3.15], 'size': [.8, .9, .48]},
                 design_notes='Source footprint preserved; recessed basin, joinery, faucet and accessories are authored details.',
                 apertures=[{'name': 'washbasin', 'ray_from': [1.7, 1.3, 3.125],
                             'ray_to': [1.7, .70, 3.125], 'first_hit_y_range': [.77, .80]}])
    moving = entry(drawer, 'primary-vanity-drawer', [
        collision_box((1.7, .366, 2.932), (.75, .30, .032)),
        collision_box((1.7, .243, 3.136), (.69, .018, .352)),
        *[collision_box((x, .354, 3.136), (.016, .204, .352)) for x in (1.363, 2.037)],
        collision_box((1.7, .354, 3.304), (.66, .204, .016))],
        design_notes='Original lower front, pulls and lip partitioned without changing attributes; four oak box panels added. Moves 0.30m toward the room.')
    return [fixed, moving]


def build_shower():
    scene = Scene('Primary shower — measured .85 × .80 footprint')
    m = palette(scene)
    glass = scene.material('primary_shower_glass', (.76, .89, .87, .075), .065, double_sided=True)
    silicone = scene.material('primary_shower_clear_edge', (.48, .61, .57, .22), .28, double_sided=True)
    # A shallow fixture tray sits on the existing y=.055 floor; no new room floor.
    scene.box('Honed low threshold tray', (.7, .070, 2.15), (.85, .030, .80), m['stone'], .009)
    scene.box('Inset shower pan', (.7, .083, 2.15), (.81, .008, .76), m['porcelain'], .003)
    scene.box('Linear drain recess', (.70, .088, 1.805), (.44, .003, .035), m['shadow'], .001)
    for n in range(18):
        scene.box('Drain brushed bridge', (.496 + n * .024, .090, 1.805), (.016, .002, .028), m['chrome'], .0008, 1)

    scene.box('Fixed east glass, 6 mm', (1.119, .995, 2.15), (.006, 1.79, .79), glass, .001, 1)
    scene.box('Front fixed glass, 6 mm', (.405, .995, 2.547), (.25, 1.79, .006), glass, .001, 1)
    # The authored rest pose is open at 90°. The runtime rotates this separate
    # leaf and its collider about the original glass-to-glass hinge.
    scene.box('Open hinged glass leaf, 6 mm', (.539, .995, 2.245), (.006, 1.77, .57), glass, .001, 1)
    for x, z, h in ((1.119, 1.755, 1.79), (.284, 2.547, 1.79)):
        scene.box('Slim vertical bronze glazing channel', (x, .995, z), (.014, h, .014), m['bronze'], .003)
    scene.box('East glass bottom channel', (1.119, .098, 2.15), (.014, .016, .79), m['bronze'], .003)
    scene.box('Fixed front glass bottom channel', (.405, .098, 2.547), (.25, .016, .014), m['bronze'], .003)
    scene.box('Door transparent lower seal', (.539, .109, 2.245), (.009, .016, .56), silicone, .002, 1)
    for y in (.41, 1.56):
        scene.box('Glass-to-glass hinge', (.536, y, 2.535), (.032, .056, .024), m['bronze'], .004)
    scene.cylinder('Upper glass stabilizer', (1.117, 1.845, 1.76), (1.117, 1.845, 2.22), .006, m['bronze'], 16)
    for y in (1.01, 1.20):
        scene.cylinder('Door handle stand-off', (.537, y, 2.006), (.566, y, 2.006), .006, m['bronze'], 16)
    scene.cylinder('Door handle vertical bar', (.566, 1.01, 2.006), (.566, 1.20, 2.006), .008, m['bronze'], 20)

    # Full-height working hardware is a modeled detail above the 1.90m glass.
    scene.cylinder('Exposed shower riser', (.70, .94, 1.778), (.70, 2.125, 1.778), .011, m['bronze'], 24)
    bend = [(.70, 2.125 + .07 * math.sin(t), 1.848 - .07 * math.cos(t))
            for t in np.linspace(0, math.pi / 2, 14)]
    bend += [(.70, 2.195, 1.97), (.70, 2.195, 2.045), (.70, 2.168, 2.045)]
    scene.tube('Bent rain-head arm', bend, .011, m['bronze'], 20)
    for y in (1.02, 1.96):
        scene.cylinder('Riser wall collar', (.70, y, 1.718), (.70, y, 1.777), .028, m['bronze'], 28)
    scene.cylinder('Rain shower thin body', (.70, 2.137, 2.045), (.70, 2.165, 2.045), .115, m['bronze'], 64)
    scene.cylinder('Rain shower recessed face', (.70, 2.133, 2.045), (.70, 2.137, 2.045), .106, m['chrome'], 56)
    for ring_radius, count in ((.035, 10), (.070, 18), (.095, 24)):
        for n in range(count):
            angle = n * 2 * math.pi / count
            x, z = .70 + ring_radius * math.cos(angle), 2.045 + ring_radius * math.sin(angle)
            scene.cylinder('Rain nozzle', (x, 2.130, z), (x, 2.134, z), .0022, m['shadow'], 8)
    scene.cylinder('Thermostatic mixer body', (.575, 1.075, 1.802), (.825, 1.075, 1.802), .021, m['bronze'], 28)
    for x in (.584, .816):
        scene.cylinder('Temperature and volume control', (x - .013, 1.075, 1.802),
                       (x + .013, 1.075, 1.802), .026, m['chrome'], 28)
    for x in (.60, .80):
        scene.cylinder('Mixer wall connection', (x, 1.075, 1.718), (x, 1.075, 1.80), .019, m['bronze'], 20)
    hose = [(.61, 1.06, 1.83), (.57, .83, 1.84), (.48, .67, 1.85),
            (.39, .69, 1.85), (.36, .85, 1.84), (.40, 1.13, 1.82), (.43, 1.39, 1.81)]
    # Catmull-Rom avoids visible polyline corners in the hanging hose.
    smooth = []
    controls = [hose[0], *hose, hose[-1]]
    for i in range(1, len(controls) - 2):
        a, b, c, d = [np.asarray(x) for x in controls[i - 1:i + 3]]
        for t in np.linspace(0, 1, 7, endpoint=False):
            smooth.append(.5 * (2*b + (-a+c)*t + (2*a-5*b+4*c-d)*t*t + (-a+3*b-3*c+d)*t*t*t))
    smooth.append(np.asarray(hose[-1]))
    scene.tube('Softly hanging hand-shower hose', smooth, .006, m['chrome'], 12)
    scene.cylinder('Hand-shower grip', (.43, 1.36, 1.81), (.43, 1.51, 1.80), .014, m['bronze'], 24)
    scene.cylinder('Hand-shower oval head', (.43, 1.51, 1.78), (.43, 1.51, 1.80), .035, m['bronze'], 32)
    scene.cylinder('Hand-shower perforated face', (.43, 1.51, 1.800), (.43, 1.51, 1.803), .030, m['shadow'], 28)

    door_components = {'Open hinged glass leaf, 6 mm', 'Door transparent lower seal',
                       'Door handle stand-off', 'Door handle vertical bar'}
    door = separate_motion_parts(scene, 'Primary shower hinged leaf',
                                 lambda part: part['name'] in door_components)
    parts = [{**collision_box((.7, .071, 2.15), (.85, .032, .80)), 'optical_transparent': False},
             {**collision_box((1.119, .995, 2.15), (.014, 1.79, .79)), 'optical_transparent': True},
             {**collision_box((.405, .995, 2.547), (.25, 1.79, .014)), 'optical_transparent': True}]
    fixed = entry(scene, 'primary-shower', parts,
                 measured_footprint={'center': [.7, .95, 2.15], 'size': [.85, 1.9, .8]},
                 design_notes='Six-millimetre fixed glass, shallow fixture tray and hardware retain original attributes. Hinged leaf is a separate animated asset, open by default.',
                 apertures=[{'name': 'open shower entrance', 'x_min': .546, 'x_max': 1.112,
                             'z': 2.55, 'clear_width': .566, 'height': 1.79,
                             'ray_from': [.83, 1.0, 2.75], 'ray_to': [.83, 1.0, 1.95],
                             'expected_collision': False}])
    moving = entry(door, 'primary-shower-door', [
        {**collision_box((.539, .995, 2.245), (.014, 1.77, .57)), 'optical_transparent': True}],
        design_notes='Exact original leaf, lower seal and handles. Open rest pose; closed pose rotates -90 degrees around (0.539, 0, 2.535).')
    return [fixed, moving]


def build_toilet():
    scene = Scene('Primary compact wall-hung WC — modeled proposal')
    m = palette(scene)
    cx = 1.73
    sections = [(.16, .25, .205, 1.96), (.20, .32, .225, 1.98),
                (.29, .44, .295, 2.0), (.35, .535, .39, 2.02),
                (.365, .56, .435, 2.02), (.359, .553, .45, 2.02),
                (.283, .430, .452, 2.02), (.265, .403, .427, 2.02),
                (.217, .315, .365, 2.01), (.125, .185, .296, 1.99),
                (.055, .070, .287, 1.965), (.002, .002, .287, 1.965)]
    scene.loft('Hollow vitreous china WC bowl', [oval(w, d, y, (cx, z)) for w, d, y, z in sections], m['porcelain'])
    scene.loft('WC underside closure', [oval(.002, .002, .205, (cx, 1.96)),
                                      oval(.16, .25, .205, (cx, 1.96))], m['porcelain'])
    seat = [(.367, .557, .459), (.375, .562, .471), (.367, .556, .488),
            (.278, .417, .49), (.268, .407, .478), (.270, .410, .461), (.367, .557, .459)]
    scene.loft('Open ergonomic oval seat', [oval(w, d, y, (cx, 2.02)) for w, d, y in seat], m['enamel'])
    # Raised lid exposes the real bowl opening, rather than concealing a plug.
    rounded_vertical_panel(scene, 'Raised softly rounded WC lid', (cx, .719, 1.76), .35, .445, .025, .145, m['enamel'])
    for x in (cx - .10, cx + .10):
        scene.cylinder('Seat hinge cartridge', (x - .018, .487, 1.78), (x + .018, .487, 1.78), .014, m['chrome'], 24)
    scene.box('Hidden wall mounting back', (cx, .338, 1.754), (.255, .24, .065), m['porcelain'], .025)
    scene.box('Dual flush wall plate', (cx, 1.06, 1.722), (.18, .125, .012), m['bronze'], .005)
    for x, radius in ((cx - .040, .026), (cx + .034, .019)):
        scene.cylinder('Flush push button', (x, 1.06, 1.729), (x, 1.06, 1.733), radius, m['chrome'], 32)
    # Discreet paper holder on east wall, clear of the proposed east entry.
    scene.cylinder('Paper holder wall rose', (2.178, .70, 1.92), (2.19, .70, 1.92), .025, m['bronze'], 24)
    scene.tube('Paper holder bent arm', [(2.177, .70, 1.92), (2.11, .70, 1.92), (2.095, .70, 1.94),
                                       (2.095, .70, 2.06)], .006, m['bronze'], 16)
    scene.cylinder('Paper roll', (2.095, .70, 1.945), (2.095, .70, 2.045), .047, m['enamel'], 40)
    scene.cylinder('Paper cardboard core', (2.095, .70, 2.045), (2.095, .70, 2.047), .018, m['shadow'], 24)

    parts = [collision_box((cx, .255, 1.99), (.21, .13, .33)),
             collision_box((cx - .151, .397, 2.02), (.065, .18, .43)),
             collision_box((cx + .151, .397, 2.02), (.065, .18, .43)),
             collision_box((cx, .405, 1.779), (.25, .17, .078)),
             collision_box((cx, .405, 2.263), (.25, .17, .074)),
             collision_box((cx, .719, 1.76), (.35, .445, .025)),
             collision_box((cx, .338, 1.754), (.255, .24, .065))]
    return entry(scene, 'primary-toilet', parts,
                 design_notes='New compact wall-hung WC is a design assumption: original source contains no primary WC. Projection .56m, front clearance .61m to original vanity, unchanged walls.',
                 proposed_footprint={'x_min': 1.5425, 'x_max': 1.9175, 'z_min': 1.74, 'z_max': 2.301},
                 apertures=[{'name': 'WC bowl and seat opening', 'ray_from': [cx, .8, 2.03],
                             'ray_to': [cx, .20, 2.03], 'first_hit_y_range': [.30, .325]}])


def build_mirror():
    scene = Scene('Primary illuminated mirror')
    dark = scene.material('primary_mirror_rear', (.10, .09, .075), .6)
    frame = scene.material('primary_mirror_frame', (.42, .33, .20), .28, .85)
    face = scene.material('primary_mirror_face', (.76, .79, .76), .055, .96)
    diffuser = scene.material('primary_mirror_opal_bar', (.95, .89, .74), .34, emissive=(.7, .56, .34))
    rounded_vertical_panel(scene, 'Mirror discreet shadow mount', (1.7, 1.63, 3.46), .705, .985, .014, .085, dark)
    rounded_vertical_panel(scene, 'Rounded champagne mirror frame', (1.7, 1.63, 3.45), .724, 1.004, .014, .095, frame)
    add_face(scene, 'Dedicated reflective plane', (1.7, 1.63, 3.442), .70, .98, .083, face)
    scene.box('Mirror light housing', (1.7, 2.175, 3.425), (.55, .027, .055), frame, .01, 4)
    scene.box('Warm continuous opal strip', (1.7, 2.162, 3.411), (.525, .009, .024), diffuser, .003, 3)
    for x in (1.50, 1.90):
        scene.cylinder('Mirror light wall stand-off', (x, 2.175, 3.45), (x, 2.175, 3.473), .009, frame, 20)
    return entry(scene, 'primary-mirror', [collision_box((1.7, 1.63, 3.451), (.724, 1.004, .024))],
                 category='wall_detail', interaction_id='primary-bath-mirror',
                 interaction_anchor=[1.7, 2.17, 3.41],
                 interaction_local_bounds={'min': [1.42, 2.14, 3.39], 'max': [1.98, 2.20, 3.47]})


def validate(entries):
    assert sum(e['triangles'] for e in entries) < 80000
    assert sum(e['surface_count'] for e in entries) < 30
    for item in entries:
        bounds = item['local_bounds']
        assert bounds['min'][0] >= .24 - .005 and bounds['max'][0] <= 2.19 + .001
        assert bounds['min'][2] >= 1.71 and bounds['max'][2] <= 3.474
        assert bounds['min'][1] >= .054, (item['id'], bounds)
    # No collider spans the washbasin or WC opening at rim height; the shower
    # entrance stays open across the whole intended straight access corridor.
    def contains(part, point):
        return all(abs(point[i] - part['center'][i]) <= part['size'][i] / 2 for i in range(3))
    by_id = {x['id']: x for x in entries}
    for point, name in (((1.7, .92, 3.125), 'primary-vanity'), ((1.73, .478, 2.03), 'primary-toilet')):
        assert not any(contains(p, point) for p in by_id[name]['collision_parts']), (name, point)
    for x in (.57, .83, 1.08):
        for z in np.linspace(2.58, 1.95, 12):
            assert not any(contains(p, (x, 1., z)) for p in by_id['primary-shower']['collision_parts'])


def main():
    entries = [*build_vanity(), *build_shower(), build_toilet(), build_mirror()]
    validate(entries)
    source = json.loads((ROOT / 'data/home_source.json').read_text())
    names = {'Bancada banho suíte', 'Box banho suíte'}
    replaced = [item for item in source['model']['objects'] if item['name'] in names]
    assert len(replaced) == 2
    manifest = {
        'schema_version': 1, 'generator': 'tools/blender/build_primary_bath.py',
        'source_commit': source['source_commit'], 'objects': {}, 'assets': entries,
        'replaced_architecture': replaced,
        'light_fixtures': [{'id': 'primary-bath-mirror', 'label': 'Primary bathroom mirror light',
                            'room': 'bath', 'asset': 'res://assets/bathrooms/primary-mirror.glb',
                            'center': [1.7, 2.17, 3.42], 'size': [.56, .06, .08],
                            'light_position': [1.7, 2.13, 3.34], 'on_energy': .25,
                            'range': 2.0, 'shadow': False,
                            'emitter_shape': 'box', 'emitter_center': [1.7, 2.161, 3.410],
                            'emitter_size': [.525, .009, .024]}],
        'mirrors': [{'id': 'primary-bath-mirror', 'room': 'bath',
                     'asset': 'res://assets/bathrooms/primary-mirror.glb',
                     'material': 'primary_mirror_face', 'center': [1.7, 1.63, 3.442],
                     'normal': [0, 0, -1], 'size': [.70, .98], 'up': [0, 1, 0]}],
        'fixtures': [
            {'id': 'primary-shower-door', 'label': 'Shower door', 'type': 'hinge',
             'asset_id': 'primary-shower-door', 'default_active': True,
             'pivot': [.539, 0, 2.535], 'closed_yaw_degrees': -90,
             'duration': .8, 'room': 'bath',
             'interaction_bounds': {'min': [.516, .10, 1.952], 'max': [.582, 1.89, 2.538]}},
            {'id': 'primary-vanity-drawer', 'label': 'Vanity drawer', 'type': 'slide',
             'asset_id': 'primary-vanity-drawer', 'default_active': False,
             'offset': [0, 0, -.30], 'duration': .62, 'room': 'bath',
             'interaction_bounds': {'min': [1.316, .208, 2.899], 'max': [2.084, .528, 2.954]}},
            {'id': 'primary-basin-faucet', 'label': 'Basin faucet', 'type': 'water',
             'asset_id': 'primary-vanity', 'default_active': False, 'room': 'bath',
             'stream_top': [1.7, 1.083, 3.17], 'stream_bottom': [1.7, .802, 3.17],
             'interaction_bounds': {'min': [1.673, .934, 3.151], 'max': [1.772, 1.193, 3.349]}}
        ],
        'review_cameras': [{'name': 'primary-bath-overview', 'position': [2.03, 1.77, 2.10],
                            'target': [1.13, 1.04, 3.12], 'fov': 76},
                           {'name': 'primary-basin-detail', 'position': [1.47, 1.45, 2.65],
                            'target': [1.7, .91, 3.14], 'fov': 51},
                           {'name': 'primary-shower-detail', 'position': [1.75, 1.72, 2.98],
                            'target': [.68, 1.22, 2.05], 'fov': 65}],
        'modeled_assumptions': [
            'The original source defines only a vanity .80×.48×.90m and shower .85×.80×1.90m; construction details are authored.',
            'The compact north-wall WC, raised lid, mirror and warm light are design proposals, not source measurements.',
            'Shower leaf keeps the original open rest pose and .566m access; the runtime animates the leaf and its physical collider around the original hinge.',
            'The lower drawer preserves its original front and adds a shallow box. Faucet water is a bounded visual stream, not fluid simulation.',
            'Source walls and original .055m floor are unchanged by this authoring script. Bathroom access is resolved separately by the world integration.',
            'The shower head is at 2.13m and riser arm reaches2.21m, above the measured1.90m enclosure; this is a modeled ergonomic detail.'
        ]}
    MANIFEST.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + '\n')
    for item in entries:
        print(item['id'], item['triangles'], 'triangles', item['surface_count'], 'surfaces', item['bytes'], 'bytes')
    print('TOTAL', sum(x['triangles'] for x in entries), 'triangles', sum(x['surface_count'] for x in entries), 'surfaces')


if __name__ == '__main__':
    main()
