"""Loft the bodies, build the wheel assemblies and finish the rear lighting in Blender."""
import json
import math
import os
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from export import LAYOUT, collection, material, shell_depth


TAU = math.tau
WHEEL_HEIGHT = .350
ARCH_RADIUS = .389


def clamp(t):
    return max(0, min(1, t))


def smooth(t):
    t = clamp(t)
    return t*t*(3-2*t)


def mix(a, b, t):
    return a + (b-a)*t


def v(x, y, z):
    """Metres in the app coordinate system, converted to Blender Z-up."""
    return (x, -z, y)


def spline(a, b, c, d, t):
    return b + .5*t*(c-a + t*(2*a-5*b+4*c-d + t*(3*(b-c)+d-a)))


def interpolate(stations, s, field):
    for i in range(1, len(stations)):
        if s <= stations[i][0]:
            b, c = stations[i-1], stations[i]
            return spline(stations[max(0, i-2)][field], b[field], c[field],
                          stations[min(len(stations)-1, i+1)][field], clamp((s-b[0])/(c[0]-b[0])))
    return stations[-1][field]


def sampled_path(points, per_segment=6):
    points = [Vector(p) for p in points]
    for i in range(len(points)-1):
        for step in range(per_segment):
            yield spline(points[max(i-1,0)], points[i], points[i+1],
                         points[min(i+2,len(points)-1)], step/per_segment)
    yield points[-1]


class Car:
    def __init__(self, kind, dims):
        self.volvo = kind == "volvo"
        self.half = dims["length"]/2
        self.axle = dims["wheelbase"]/2
        self.track = .795 if self.volvo else .775
        self.group = collection(kind + " · complete vehicle")
        self.rim = .240 if self.volvo else .218
        self.paint = material("Cloud Blue solid" if self.volvo else "Obsidian metallic",
                              "aebfcf" if self.volvo else "10161c",
                              .250 if self.volvo else .226, .16 if self.volvo else .48, .92)
        self.trim = material("Satin black polymer", "171c21", .52, .12, .14)
        self.gloss = material("Piano black", "161f28", .23, .22, .75)
        self.rubber = material("Tyre sidewall", "252729", .87, .02)
        self.tread = material("Tyre grooves", "131617", .95)
        self.rim_face = material("Diamond-cut aluminium", "bfc9ce", .25, .78, .20)
        self.rim_dark = material("Graphite wheel", "353b43", .35, .63, .24)
        self.rotor = material("Brake rotor and caliper", "596068", .48, .7)
        self.tail_lens = material("Smoked garnet lens", "531018", .27, .14, .75)
        self.tail_led = material("Red light guide", "f42d34", .27, .08, .44, .45)
        self.clear_lens = material("Reverse lens", "d3e2e7", .26, .30, .32)
        self.silver_valance = material("Brushed silver bumper insert", "a2a8ad", .38, .62, .22)
        # Longitudinal stations keep the two cars distinct without changing their footprint.
        h = self.half
        width = dims["width"]/2
        self.stations = [
            (-h, .865, 1.078 if self.volvo else 1.077),
            (-h+.29, width-.005, 1.098 if self.volvo else 1.070),
            (-self.axle, width+.003, 1.089 if self.volvo else 1.054),
            (-.70, .899, 1.043),
            (0, .897, 1.045),
            (.69, .902, 1.046),
            (self.axle, width+.005, 1.000 if self.volvo else 1.010),
            (h-.25, width-.009, .952 if self.volvo else .970),
            (h, .870, .967 if self.volvo else .956),
        ]

    def mesh(self, label, vertices, faces, mat, *, closed=False, smooth_faces=True):
        geom = bpy.data.meshes.new(label)
        geom.from_pydata(vertices, [], faces)
        if closed:
            bm = bmesh.new()
            bm.from_mesh(geom)
            bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
            bm.to_mesh(geom)
            bm.free()
        geom.update()
        for poly in geom.polygons:
            poly.use_smooth = smooth_faces
        geom.materials.append(mat)
        obj = bpy.data.objects.new(label, geom)
        self.group.objects.link(obj)
        return obj

    def grid(self, label, coordinates, columns, rows, mat, reverse=False):
        stride = columns+1
        faces = []
        for j in range(rows):
            for i in range(columns):
                a = j*stride+i
                face = (a, a+1, a+stride+1, a+stride)
                faces.append(face[::-1] if reverse else face)
        return self.mesh(label, coordinates, faces, mat)

    def tube(self, label, points, radius, mat, sides=8, per_segment=5, oval=1):
        points = list(sampled_path([v(*p) for p in points], per_segment))
        vertices, faces = [], []
        for index, point in enumerate(points):
            tangent = (points[min(index+1,len(points)-1)]-points[max(index-1,0)]).normalized()
            axis = Vector((0,0,1)) if abs(tangent.z) < .85 else Vector((1,0,0))
            cross = tangent.cross(axis).normalized()
            second = tangent.cross(cross)
            for edge in range(sides):
                a = TAU*edge/sides
                vertices.append(tuple(point + radius*(math.cos(a)*cross + oval*math.sin(a)*second)))
        for j in range(len(points)-1):
            for i in range(sides):
                a, b = j*sides+i, j*sides+(i+1)%sides
                faces.append((a,b,b+sides,a+sides))
        faces.extend((tuple(range(sides-1,-1,-1)), tuple(range(len(vertices)-sides,len(vertices)))))
        return self.mesh(label, vertices, faces, mat, closed=True)

    def rounded_block(self, label, centre, dimensions, radius, mat):
        x,y,z = centre
        a,b,c = [size/2 for size in dimensions]
        points = [v(x+i*a,y+j*b,z+k*c) for i,j,k in
                  [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
        obj = self.mesh(label, points, [(3,2,1,0),(4,5,6,7),(0,1,5,4),
                        (1,2,6,5),(2,3,7,6),(3,0,4,7)], mat, closed=True, smooth_faces=False)
        bevel = obj.modifiers.new("Soft edge", "BEVEL")
        bevel.width, bevel.segments = radius, 3
        bevel.harden_normals = True
        return obj

    def shoulder(self, s):
        return interpolate(self.stations, s, 2)

    def fender_x(self, s, y):
        width = interpolate(self.stations, s, 1)
        door = math.exp(-((s+.17)/.95)**4)
        crease_y = .54 + (.06*smooth((-s-.1)/1.05) if self.volvo else .018*s)
        pinch = (.044 if self.volvo else .035)*door*math.exp(-((y-crease_y)/(.087 if self.volvo else .165))**2)
        belt = (.010 if self.volvo else .015)*math.exp(-((y-.873)/.065)**2)
        flare = sum(math.exp(-((s-a)/.405)**2) for a in (-self.axle,self.axle))
        flare *= .020 * math.exp(-((y-.72)/.21)**2)
        tuck = .083*(1-clamp((y-.225)/.77))**3
        # The last station follows the original Blender front and the new rear skin.
        end = smooth((abs(s)-self.half+.25)/.25)
        waist = mix(width - pinch + belt + flare - tuck,
                    .807+.075*smooth((y-.255)/.52),end)
        crown = self.shoulder(s)
        roll = mix(.039,.098,smooth((abs(s)-1.04)/.94))
        t = clamp((y-crown+roll)/roll)
        # A circular shoulder rolls into the bonnet instead of meeting at a hard line.
        return waist - roll*(1-math.sqrt(max(0,1-t*t)))

    def front_tuck(self, x, y):
        lower = .051*(1-smooth((y-.239)/.40))
        corner = .037*smooth((abs(x)-.53)/.36)*(1-smooth((y-.87)/.18))
        return -lower-corner

    def end_z(self, s, x, y):
        t = clamp((y-.26)/.73)
        end = smooth((abs(s)-self.half+.37)/.37)
        u = min(1.12, abs(x)/(.842+.028*t))
        curve = -.147*u**2.55 + .021*math.sin(math.pi*t)*(1-u*u)
        if s < 0:
            curve += .018*math.exp(-((y-.82)/.17)**2)*(1-u*u)
            curve -= .049*(1-smooth((y-.235)/.31)) + .022*u**3
            curve -= .022*math.exp(-((y-.68)/.108)**4-(abs(x)/.29)**6)
        else:
            curve += self.front_tuck(x,y)
        return s + math.copysign(1, s)*end*curve

    def arch_y(self, s):
        distance = min(abs(s-self.axle),abs(s+self.axle))
        if distance <= ARCH_RADIUS:
            return WHEEL_HEIGHT + math.sqrt(max(0, ARCH_RADIUS**2-distance**2))
        return .245 + (WHEEL_HEIGHT-.245)*(1-smooth((distance-ARCH_RADIUS)/.048))

    def side_point(self, side, s, y, standoff=0):
        x = side*(self.fender_x(s,y)+standoff)
        return (x, y, self.end_z(s,x,y))

    def upper_point(self, s, across):
        end = smooth((abs(s)-self.half+.27)/.27)
        shoulder = self.shoulder(s)
        crown = (.052 if self.volvo else .074)*(1-end*.60)*(1-across*across)**1.55
        swell = .011*math.exp(-((abs(across)-.56)/.122)**2)*smooth((s-.69)/.55)*(1-end)
        x = across*self.fender_x(s,shoulder)
        y = shoulder + crown + swell
        return (x,y,self.end_z(s,x,shoulder))

    def body(self):
        # Smooth longitudinal surfaces with extra samples around the aperture tangent.
        stations = sorted({-self.half + i*2*self.half/160 for i in range(161)} | {
            axle + math.cos(math.pi*i/36)*ARCH_RADIUS
            for axle in (-self.axle,self.axle) for i in range(37)})
        for side in (-1,1):
            rows = 20
            coords = [v(*self.side_point(side,s,mix(self.arch_y(s),self.shoulder(s),j/rows)))
                      for j in range(rows+1) for s in stations]
            self.grid("Sculpted steel side and wheel apertures", coords, len(stations)-1, rows,
                      self.paint, reverse=side>0)
            # A material strip follows the panel with a return into the wheelhouse.
            for axle in (-self.axle,self.axle):
                n = 48
                angles = [math.pi*i/n for i in range(n+1)]
                radii = [ARCH_RADIUS-.016, ARCH_RADIUS-.004, ARCH_RADIUS+.017, ARCH_RADIUS+.031]
                offsets = [-.047,.004,.008,.001]
                coords = [v(*self.side_point(side,axle+math.cos(a)*r,
                           WHEEL_HEIGHT+math.sin(a)*r,offset)) for r,offset in zip(radii,offsets) for a in angles]
                self.grid("Wheel-arch moulding with return", coords, n, len(radii)-1, self.trim,
                          reverse=side<0)
            for z in (-1.10,-.39,.66):
                points = [self.side_point(side,z+.054*(1-t)**2,mix(.305,self.shoulder(z)-.025,t),.002)
                          for t in (i/28 for i in range(29))]
                self.tube("Fine door shut line",points,.0018,self.trim,per_segment=1)
            for s in (-.98,.14):
                y = .989
                handle = [self.side_point(side,s+q,y+.006*math.cos(q/.086*math.pi/2),.005)
                          for q in (-.078,-.039,0,.039,.078)]
                self.tube("Sculpted door handle",handle,.013,self.paint if self.volvo else self.rim_face,
                          sides=10,oval=.51)
            contour = [self.side_point(side,s,.30,.010) for s in (-.90,-.74,0,.74,.90)]
            self.tube("Rounded rocker and lower protection",contour,.039,self.trim,sides=12,oval=.63)
            if not self.volvo:
                accent = [self.side_point(side,s,.355,.012) for s in (-.90,-.65,0,.62,.90)]
                self.tube("Brushed rocker accent",accent,.005,self.rim_face)
            door_z = -1.59 if self.volvo else -1.51
            points = [self.side_point(side,door_z+.10*math.cos(TAU*i/32),
                          .930+.070*math.sin(TAU*i/32),.001) for i in range(33)]
            if side == (-1 if self.volvo else 1):
                self.tube("Charging or fuel flap seam",points,.0017,self.trim,per_segment=1)

        across = 40
        coords = [v(*self.upper_point(s,2*i/across-1)) for s in stations for i in range(across+1)]
        self.grid("Crowned bonnet and rear shoulders", coords, across, len(stations)-1, self.paint,
                  reverse=True)
        for side in (-1,1):
            points = [self.upper_point(s,side*mix(.79,.89,smooth((s-.88)/.98)))
                      for s in (.88,1.13,1.43,1.76,self.half-.07)]
            self.tube("Bonnet perimeter seam",[(x,y+.001,z) for x,y,z in points],.0023,self.trim)
        self.rounded_block("Undertray", (0,.232,0),(1.44,.13,2*self.half-.30),.027,self.trim)

        # The top row matches the curved hood, closing the old frontal gap.
        for sign in (-1,1):
            cols, rows = 44, 22
            coords = []
            for j in range(rows+1):
                t = j/rows
                for i in range(cols+1):
                    a = 2*i/cols-1
                    top_x, top_y, top_z = self.upper_point(sign*self.half,a)
                    base = .252 + .028*abs(a)**2
                    y = mix(base,top_y,t)
                    side_y = mix(base,self.shoulder(sign*self.half),t)
                    x = a*self.fender_x(sign*self.half,side_y)
                    z = self.end_z(sign*self.half,x,side_y)
                    z = mix(z,top_z,smooth((t-.91)/.09))
                    coords.append(v(x,y,z))
            self.grid("Rounded front bumper skin" if sign>0 else "Sculpted tailgate and rear quarters",
                      coords, cols, rows, self.paint, reverse=sign<0)

    def rear_depth(self, x, y):
        return self.end_z(-self.half,x,y)

    def rear(self):
        h = self.half
        for side in (-1,1):
            # Outline follows the curved shoulders before rolling down into the lower fascia.
            seam = [(side*x,y,self.rear_depth(x,y)-.004)
                    for x,y in [(.68,.972),(.72,.88),(.70,.76),(.62,.61),(.53,.578)]]
            self.tube("Tailgate shut line",seam,.0024,self.trim)
            if self.volvo:
                upper = [(side*x,y,z) for x,y,z in [
                    (.695,1.407,-1.665),(.729,1.334,-1.754),(.751,1.260,-1.833),
                    (.772,1.186,-1.897),(.783,1.113,-1.958)]]
                self.tube("Vertical rear glass lamp housing",upper,.026,self.tail_lens,sides=12,oval=.67)
                samples = list(sampled_path(upper,4))
                for i in range(0,len(samples)-1,2):
                    a,b = samples[i:i+2]
                    self.tube("Pixel red light at rear glass",[(a.x,a.y,a.z-.020),(b.x,b.y,b.z-.020)],
                              .009,self.tail_led,sides=8,per_segment=2,oval=.75)
                lower = [(side*x,y,self.rear_depth(x,y)-.020)
                         for x,y in [(.700,1.048),(.774,1.043),(.794,1.005),(.797,.940),
                                     (.788,.892),(.761,.874),(.698,.873)]]
                self.tube("Lower C lamp housing",lower,.025,self.tail_lens,sides=12,oval=.73)
                self.tube("Lower C light guide",[(x,y,z-.014) for x,y,z in lower],
                          .009,self.tail_led,sides=10,oval=.65)
                for index in range(7):
                    x,y = side*(.764+.017*math.sin(math.pi*index/6)),.897+index*.019
                    self.rounded_block("Horizontal pixels in tailgate lamp",(x,y,self.rear_depth(x,y)-.021),
                                       (.039,.009,.012),.0025,self.tail_lens)
            else:
                lens = [(side*x,y,z) for x,y,z in [
                    (.385,1.018,self.rear_depth(.385,1.018)-.036),
                    (.54,1.024,self.rear_depth(.54,1.024)-.035),(.707,1.034,-h+.044),
                    (.819,1.030,-h+.115),(.874,1.017,-h+.184)]]
                self.tube("Wraparound layered tail lens",lens,.048,self.tail_lens,sides=14,oval=.68)
                self.tube("Raised upper red tail light guide",[(x,y+.022,z-.022) for x,y,z in lens],
                          .009,self.tail_led,sides=10,oval=.58)
                self.tube("Raised lower red tail light guide",[(x,y-.026,z-.029) for x,y,z in lens[1:]],
                          .010,self.tail_led,sides=10,oval=.6)
                self.tube("Reverse light in the Tiggo lens",[(x,y-.006,z-.020) for x,y,z in lens[:3]],
                          .008,self.clear_lens,sides=8,oval=.56)
                x,y = side*.636,.350
                z = self.rear_depth(x,y)-.024
                self.rounded_block("Rounded graphite bumper pod",(x,y+.015,z),(.206,.119,.039),.029,self.gloss)
                self.rounded_block("Red reflector above exhaust trim",(x,y+.044,z-.024),
                                   (.147,.036,.015),.013,self.tail_lens)
                points = [(x+.074*math.cos(TAU*i/40),y-.015+.024*math.sin(TAU*i/40),z-.023)
                          for i in range(41)]
                self.tube("Polished oval bumper surround",points,.0055,self.rim_face,per_segment=1)
            x,y = side*.665,.442
            outline = [(x+side*t,y-t*.075,self.rear_depth(x+side*t,y-t*.075)-.011) for t in (-.055,0,.070)]
            self.tube("Low bumper reflector",outline,.009,self.tail_lens,oval=.58)
            for x in (side*.19,side*.50):
                y = .513
                self.rounded_block("Parking sensor flush mount",(x,y,self.rear_depth(x,y)-.004),
                                   (.015,.014,.007),.004,self.gloss)
        # A ruled, rolled lower valance follows the bumper rather than floating as a box.
        c,r = 34,8
        vertices = []
        for j in range(r+1):
            t = j/r
            for i in range(c+1):
                a = 2*i/c-1
                x = a*mix(.746,.803,t)
                y = mix(.251,.555-.090*smooth((abs(a)-.50)/.36) if self.volvo else .393,t)+.021*a*a
                z = self.rear_depth(x,y)-.013-.009*math.sin(math.pi*t)
                vertices.append(v(x,y,z))
        self.grid("Wrapped satin bumper valance",vertices,c,r,self.trim,reverse=True)
        if not self.volvo:
            trim_coords = []
            for j in range(8):
                t = j/7
                for i in range(35):
                    a = 2*i/34-1
                    x = a*mix(.444,.544,t)
                    y = mix(.249,.376,t)+.031*a*a
                    trim_coords.append(v(x,y,self.rear_depth(x,y)-.023))
            self.grid("Wide brushed silver bumper insert",trim_coords,34,7,self.silver_valance,reverse=True)
            chrome_points = [(x,1.015+.013*abs(x)/.565,self.rear_depth(x,1.015)-.044)
                             for x in (-.565,-.41,-.22,0,.22,.41,.565)]
            self.tube("Chrome bridge across rear lamps",chrome_points,.016,self.rim_face,sides=12,oval=.64)
            logo_z = self.rear_depth(0,1.003)-.060
            oval = [(.064*math.cos(TAU*i/40),1.000+.027*math.sin(TAU*i/40),logo_z) for i in range(41)]
            self.tube("Raised oval on tailgate",oval,.004,self.rim_face,per_segment=1)
            self.tube("Raised emblem detail",[(-.039,.996,logo_z-.004),(0,1.019,logo_z-.004),(.039,.996,logo_z-.004)],.0035,self.rim_face)
        if self.volvo:
            for y in (.874,1.052):
                belt=[(x,y+.006*abs(x)/.75,self.rear_depth(x,y)-.016)
                      for x in (-.75,-.61,-.42,-.20,0,.20,.42,.61,.75)]
                self.tube("Black outline connecting the rear lamps",belt,.011,self.gloss,sides=10,oval=.58)
        y = .459 if self.volvo else .700
        z = self.rear_depth(0,y)
        self.rounded_block("Satin rear plate plinth",(0,y,z-.018),(.368,.119,.029),.015,self.gloss)
        self.rounded_block("Rear plate insert",(0,y,z-.036),(.321,.086,.012),.008,self.trim)
        camera_y = .840 if self.volvo else .754
        self.rounded_block("Tailgate reversing camera",(0,camera_y,self.rear_depth(0,camera_y)-.019),
                           (.029,.018,.019),.004,self.gloss)
        self.badge("EX30" if self.volvo else "TIGGO 5X",0,y,z-.044,.040,rear=True)
        if self.volvo:
            self.badge("V O L V O",0,.942,self.rear_depth(0,.942)-.013,.054,rear=True)
        else:
            self.badge("TIGGO 5X",.55,.797,self.rear_depth(.55,.797)-.018,.037,rear=True)
            self.badge("CAOA CHERY",-.53,.792,self.rear_depth(.53,.792)-.018,.026,rear=True)
        plate_y = .44 if self.volvo else .51
        self.badge("EX30" if self.volvo else "TIGGO 5X",0,plate_y,
                   h+.095+self.front_tuck(0,plate_y),.039)
        roof = 1.540 if self.volvo else 1.608
        vertices, faces = [], []
        sections, ring = 30, 14
        for i in range(sections+1):
            x = mix(-.706,.706,i/sections)
            crown = 1-(x/.706)**2
            for j in range(ring):
                theta = TAU*j/ring
                y = roof-.045+.029*crown+math.sin(theta)*(.010+.007*crown)
                z = -1.530-.063*crown+math.cos(theta)*(.057+.064*crown)
                vertices.append(v(x,y,z))
        for i in range(sections):
            for j in range(ring):
                a,b = i*ring+j,i*ring+(j+1)%ring
                faces.append((a,b,b+ring,a+ring))
        faces.extend((tuple(range(ring-1,-1,-1)),tuple(range(len(vertices)-ring,len(vertices)))))
        self.mesh("Sculpted roof spoiler",vertices,faces,self.gloss if self.volvo else self.paint,closed=True)
        self.tube("High brake light",[(-.34,roof-.024,-1.683),(0,roof-.022,-1.713),
                  (.34,roof-.024,-1.683)],.0055,self.tail_led,oval=.65)
        if not self.volvo:
            for side in (-1,1):
                self.tube("Raised aluminium roof rail",
                          [(side*.628,roof-.021,-1.394),(side*.650,roof+.048,-1.16),
                           (side*.651,roof+.054,-.47),(side*.646,roof+.048,.03),
                           (side*.623,roof-.014,.22)],.014,self.rim_face,sides=10)
                for z in (-1.35,.17):
                    self.rounded_block("Roof rail footing",(side*.626,roof-.027,z),
                                       (.046,.036,.101),.010,self.gloss)
        wiper_z = -1.891 if self.volvo else -1.883
        self.tube("Rear window wiper",[(-.18,1.186,wiper_z),(0,1.187,wiper_z-.011),
                  (.23,1.169,wiper_z-.019)],.008,self.trim,oval=.60)

    def ex30_lower_nose(self):
        # The photos show a single charcoal bumper, with the centre rising under the plate.
        cols,rows = 42,12
        points = []
        for j in range(rows+1):
            t = j/rows
            for i in range(cols+1):
                a = 2*i/cols-1
                x = a*mix(.725,.818,t)
                y = mix(.254+.04*abs(a),.595-.12*smooth((abs(a)-.37)/.58),t)
                points.append(v(x,y,self.end_z(self.half,x,y)+.014))
        self.grid("Sculpted charcoal front bumper",points,cols,rows,self.trim)
        for side in (-1,1):
            detail = [(side*x,y,self.end_z(self.half,x,y)+.022) for x,y in [
                (.43,.586),(.625,.579),(.765,.593),(.796,.639),(.795,.735),(.796,.848)]]
            self.tube("Black bracket under the Thor headlamp",detail,.019,self.gloss,sides=10,oval=.58)
        for y in (.352,.390):
            vane = [(x,y,self.end_z(self.half,x,y)+.021) for x in (-.54,-.37,0,.37,.54)]
            self.tube("Lower central air-slot edge",vane,.010,self.gloss,sides=8,oval=.6)

    def badge(self, text, x,y,z,size,rear=False):
        data = bpy.data.curves.new("Raised lettering", "FONT")
        data.body, data.size = text, size
        data.align_x = "CENTER"
        data.align_y = "CENTER"
        data.extrude = .0007
        data.resolution_u = 4
        data.materials.append(self.rim_face)
        obj = bpy.data.objects.new(text, data)
        self.group.objects.link(obj)
        obj.location = v(x,y,z)
        obj.rotation_euler = Euler((math.pi/2,0,math.pi if rear else 0))

    def wheels(self):
        for side in (-1,1):
            for axle in (-self.axle,self.axle):
                wheel = Wheel(self, side, axle)
                wheel.build()


class Wheel:
    def __init__(self, car, side, axle):
        self.car, self.side, self.axle = car, side, axle
        self.rim = car.rim
        self.label = ("Front" if axle>0 else "Rear") + (" right" if side>0 else " left")

    def point(self, radius, angle, depth):
        x = self.side*(self.car.track+depth)
        # Mirror the aero sweep with the wheel so its handedness is consistent.
        y = max(.001,WHEEL_HEIGHT+radius*math.sin(angle))
        z = self.axle + self.side*radius*math.cos(angle)
        return v(x,y,z)

    def ring(self, label, profile, mat, segments=72):
        vertices = [self.point(r,TAU*i/segments,d) for r,d in profile for i in range(segments)]
        faces = []
        for j in range(len(profile)):
            k = (j+1)%len(profile)
            for i in range(segments):
                n = (i+1)%segments
                faces.append((j*segments+i,j*segments+n,k*segments+n,k*segments+i))
        self.car.mesh(self.label+" "+label,vertices,faces,mat,closed=True)

    def tyre(self):
        # Continuous rounded shoulders. Grooves are cut into the tread rings,
        # with a phase shift across width to keep the real chevron geometry light.
        profile = [(self.rim,-.099),(.265,-.115),(.307,-.108),(.331,-.091),(.346,-.070),
                   (.352,-.051),(.349,-.046),(.346,-.042),(.352,-.038),
                   (.354,-.018),(.350,-.015),(.347,-.010),(.354,-.006),
                   (.354,.009),(.347,.013),(.350,.018),(.354,.023),
                   (.352,.039),(.346,.043),(.349,.047),(.351,.051),
                   (.345,.071),(.330,.093),(.306,.107),(.267,.112),(self.rim,.101)]
        seg = 112
        verts, faces = [], []
        for r,d in profile:
            for i in range(seg):
                a = TAU*i/seg
                phase = (a/TAU*28 + d*10*(1 if d<0 else -1)) % 1
                cut = .0025 if .42<phase<.71 and r>.342 else 0
                verts.append(self.point(r-cut,a,d))
        for j in range(len(profile)):
            k = (j+1)%len(profile)
            for i in range(seg):
                n = (i+1)%seg
                faces.append((j*seg+i,j*seg+n,k*seg+n,k*seg+i))
        self.car.mesh(self.label+" radial tyre and sculpted tread",verts,faces,self.car.rubber,closed=True)
        self.ring("moulded sidewall bead",[(self.rim+.014,.104),(self.rim+.018,.107),
                  (self.rim+.022,.105),(self.rim+.019,.102)],self.car.tread,56)

    def spoke(self, angle, offset, aero):
        if aero:
            stations = [(.046,-.060,.020,.110),(.090,-.09,.036,.098),
                        (.146,-.21,.040,.092),(.193,-.21,.031,.101),
                        (self.rim-.003,-.15,.026,.116)]
        else:
            stations = [(.044,.035,.017,.105),(.085,.04,.015,.101),
                        (.137,.071,.011,.096),(.182,.070,.012,.109),
                        (self.rim-.003,.083,.015,.118)]
        points = list(sampled_path(stations,4))
        verts, faces = [], []
        for r,sweep,width,d in points:
            for delta_rad, dz in [(-1.0,-.009),(-1.0,-.002),(-.70,.003),(.70,.003),
                                  (1.0,-.002),(1.0,-.009),(.65,-.014),(-.65,-.014)]:
                verts.append(self.point(r,angle+offset+sweep+delta_rad*width/max(r,.035),d+dz))
        for j in range(len(points)-1):
            for i in range(8):
                a,b=j*8+i,j*8+(i+1)%8
                faces.append((a,b,b+8,a+8))
        faces.extend([tuple(range(7,-1,-1)),tuple(range(len(verts)-8,len(verts)))])
        obj = self.car.mesh(self.label+(" aero turbine" if aero else " tapered twin spoke"),
                            verts,faces,self.car.rim_dark if aero else self.car.rim_face,closed=True)
        if aero:
            obj.data.materials.append(self.car.rim_face)
            # The cut surface is a narrow angular strip on the face of the turbine.
            for face in obj.data.polygons:
                if face.index < (len(points)-1)*8 and face.index % 8 in (1,2):
                    face.material_index = 1

    def build(self):
        c,r = self.car,self.rim
        self.tyre()
        self.ring("barrel with open centre",[(r-.016,-.092),(r-.003,-.093),(r-.004,.104),
                   (r-.012,.112),(r-.021,.100),(r-.023,-.074)],c.rim_dark,64)
        self.ring("machined rim lip",[(r-.011,.102),(r-.004,.104),(r-.002,.111),
                   (r-.009,.118),(r-.018,.116),(r-.019,.108)],c.rim_face,80)
        self.ring("ventilated brake disk",[(.067,.039),(.177,.039),(.182,.045),
                   (.180,.058),(.068,.058)],c.rotor,56)
        self.ring("raised hub",[(.002,.038),(.072,.038),(.071,.072),
                   (.056,.107),(.042,.124),(.002,.124)],c.rim_dark,36)
        self.ring("centre cap",[(.001,.119),(.033,.119),(.037,.124),
                   (.028,.130),(.001,.130)],c.rim_face,36)
        self.ring("centre cap inset",[(.001,.130),(.021,.130),(.022,.132),(.001,.132)],c.gloss,24)
        for i in range(5):
            a=TAU*i/5
            self.spoke(a,0,c.volvo)
            if not c.volvo:
                self.spoke(a,.255,False)
            # Bolts remain separate physical pieces. Hex shape is visible past the hub.
            y=WHEEL_HEIGHT+.043*math.sin(a)
            z=self.axle+self.side*.043*math.cos(a)
            center=self.side*(c.track+.116)
            c.rounded_block(self.label+" lug hardware",(center,y,z),(.013,.011,.011),.002,c.rim_face)
        c.rounded_block(self.label+" shaped caliper",(self.side*(c.track+.067),.43,
                        self.axle-self.side*.142),(.052,.095,.068),.015,c.rim_dark)


def warp_nose(obj, transform, car):
    """Keep the lamp and grille mounting offsets as the bumper rolls under."""
    inverse = transform.inverted()
    for vertex in obj.data.vertices:
        point = transform @ vertex.co
        if -point.y < car.half-.285:
            continue
        point.y -= car.front_tuck(point.x,point.z)
        if car.volvo:
            # The tips of the DRL follow the hood shoulder in the real front view.
            point.z -= .036*smooth((abs(point.x)-.68)/.19)*smooth((point.z-.84)/.13)
        vertex.co = inverse @ point
    obj.data.update()


def import_cabin(path, car):
    prior = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    meshes = [obj for obj in bpy.data.objects if obj not in prior and obj.type == "MESH"]
    for obj in meshes:
        transform = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = transform
        for group in list(obj.users_collection):
            group.objects.unlink(obj)
        car.group.objects.link(obj)
        warp_nose(obj,transform,car)
        for slot in obj.material_slots:
            mat = slot.material
            if not mat:
                continue
            if mat.name.startswith("Body paint reference"):
                slot.material = car.paint
            elif mat.name.startswith("Glazing"):
                shader = mat.node_tree.nodes.get("Principled BSDF")
                is_windshield = obj.name.startswith("Para-brisa")
                shader.inputs["Base Color"].default_value = (.041,.057,.076,1)
                shader.inputs["Roughness"].default_value = .18
                shader.inputs["Metallic"].default_value = .025
                shader.inputs["Coat Weight"].default_value = .28
                shader.inputs["Alpha"].default_value = .49 if is_windshield else .72
    for obj in [obj for obj in bpy.data.objects if obj not in prior and obj.type == "EMPTY"]:
        bpy.data.objects.remove(obj,do_unlink=True)


def import_front(source, car, display_x):
    # Existing .blend pieces remain editable inside the complete model.
    for original in source.objects:
        if car.volvo and original.name.startswith(("Lower intake satin frame","Lower intake recessed core",
                                                    "Sculpted horizontal intake vane")):
            continue
        obj = original.copy()
        obj.data = original.data.copy()
        car.group.objects.link(obj)
        transform = original.matrix_world.copy()
        transform.translation.x -= display_x
        obj.matrix_world = transform
        warp_nose(obj,transform,car)


def export_group(group, path, display_x=0):
    """Bake bevels and pack opaque pieces by material; keep each pane sortable."""
    scene = bpy.context.scene
    staging = bpy.data.collections.new("GLB staging")
    scene.collection.children.link(staging)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    staged = []
    for original in list(group.objects):
        if original.type not in ("MESH","FONT"):
            continue
        evaluated = original.evaluated_get(depsgraph)
        mesh = bpy.data.meshes.new_from_object(evaluated, depsgraph=depsgraph)
        if not mesh or not mesh.polygons:
            if mesh:
                bpy.data.meshes.remove(mesh)
            continue
        obj = bpy.data.objects.new(original.name,mesh)
        staging.objects.link(obj)
        transform = original.matrix_world.copy()
        transform.translation.x -= display_x
        obj.matrix_world = transform
        staged.append(obj)
    if not staged:
        raise ValueError(f"Nothing to export in {group.name}")
    buckets = {}
    for obj in staged:
        mats = tuple(mat for mat in obj.data.materials if mat)
        if not any(mat.name.startswith("Glazing") for mat in mats):
            buckets.setdefault(mats,[]).append(obj)
    for mats,objects in buckets.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects)>1:
            bpy.ops.object.join()
        if mats:
            objects[0].name = "Assembly · "+mats[0].name
    bpy.ops.object.select_all(action="DESELECT")
    for obj in staging.objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path),use_selection=True,export_format="GLB",
                             export_cameras=False,export_lights=False,
                             export_meshopt_compression_enable=True)
    for obj in list(staging.objects):
        mesh=obj.data
        bpy.data.objects.remove(obj,do_unlink=True)
        if not mesh.users:
            bpy.data.meshes.remove(mesh)
    bpy.data.collections.remove(staging)


def add_photo_references():
    folder = Path(os.environ.get("GARAGE_PHOTO_DIR",""))
    if not os.environ.get("GARAGE_PHOTO_DIR") or not folder.is_dir():
        return
    photos = collection("Real photos · enable in Outliner")
    photos.hide_render = True
    def mount(file, label, size, location, rotation):
        path = folder/file
        if not path.exists():
            return
        obj = bpy.data.objects.new(label,None)
        obj.empty_display_type = "IMAGE"
        obj.data = bpy.data.images.load(str(path),check_existing=True)
        obj.empty_display_size = size
        obj.location = location
        obj.rotation_euler = rotation
        obj.show_in_front = False
        obj.color[3] = .62
        obj.use_empty_image_alpha = True
        photos.objects.link(obj)

    # Approximate photo calibration using wheel centre separation (542 px in a 1000 px view)
    # and the official EX30 wheelbase. The mesh stays metric independently of perspective.
    metre_per_px = 2.65/542
    side_rot = Matrix(((0,0,1),(1,0,0),(0,1,0))).to_euler()
    mount("ex30-perfil.jpg","EX30 · lateral na escala do entre-eixos",
          1000*metre_per_px,(1.37-1.03,17*metre_per_px,156*metre_per_px),side_rot)
    gallery = [
        ("tiggo-txs-frente.jpg","Tiggo TXS · frente",(-6.0,2.6,1.45)),
        ("tiggo-txs-traseira.jpg","Tiggo TXS · traseira",(-3.2,2.6,1.45)),
        ("tiggo-txs-traseira-3-4.jpg","Tiggo TXS · traseira em perspectiva",(-.4,2.6,1.45)),
        ("ex30-frente.jpg","EX30 · frente",(2.4,2.6,1.45)),
        ("ex30-traseira.jpg","EX30 · traseira",(5.2,2.6,1.45)),
        ("ex30-traseira-3-4.jpg","EX30 · traseira em perspectiva",(8,2.6,1.45)),
    ]
    for file,label,location in gallery:
        mount(file,label,2.7,location,Euler((math.pi/2,0,math.pi)))
    photos.hide_viewport = True


def build(output):
    dims = json.loads((output/"dimensions.json").read_text())
    originals = list(bpy.context.scene.collection.children)
    scene = bpy.context.scene
    for kind, label, front_name, front_x in LAYOUT:
        car = Car(kind,dims[kind])
        car.body()
        car.wheels()
        car.rear()
        import_cabin(output/(kind+"-retained.glb"),car)
        import_front(bpy.data.collections[front_name],car,front_x)
        if car.volvo:
            car.ex30_lower_nose()
        bpy.context.view_layer.update()
        export_group(car.group,output/(kind+".glb"))
        for obj in car.group.objects:
            obj.location.x += math.copysign(1.37,front_x)
    for group in originals:
        for obj in list(group.objects):
            bpy.data.objects.remove(obj,do_unlink=True)
        bpy.data.collections.remove(group)
    bpy.data.orphans_purge(do_recursive=True)
    add_photo_references()
    scene.unit_settings.system="METRIC"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                viewport=area.spaces.active
                viewport.shading.color_type="MATERIAL"
                viewport.region_3d.view_location=(0,0,.80)
                viewport.region_3d.view_rotation=Euler((math.radians(72),0,math.radians(-24)),"XYZ").to_quaternion()
                viewport.region_3d.view_distance=8.8
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.wm.save_as_mainfile(filepath=str(output/"garage-cars.blend"),compress=True)


if __name__=="__main__":
    destination,*args=sys.argv[sys.argv.index("--")+1:]
    destination=Path(destination)
    if args==["--from-blend"]:
        for kind,_,_,x in LAYOUT:
            export_group(bpy.data.collections[kind+" · complete vehicle"],destination/(kind+".glb"),
                         math.copysign(1.37,x))
    elif not args:
        build(destination)
    else:
        raise ValueError("Unknown complete-car export option")
