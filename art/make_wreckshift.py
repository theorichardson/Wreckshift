"""Build the editable Wreckshift truck and its game rig. Run with Blender -b -P."""
from math import pi, sin, cos
from pathlib import Path
import bpy
from mathutils import Vector, Matrix

ROOT = Path(__file__).resolve().parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
# Coordinates use +Y up and -Z forward. Each named assembly has its own pivot.
ink, rubber, tread, steel, silver = "181d29", "292630", "40393b", "59616e", "bbc2bd"
paint, accent, glass, white, red = "ec8053", "af503b", "294259", "fff1c7", "c14432"
parts = []


def finish(color, bevel=0):
    ob = bpy.context.object
    if bevel:
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        mod = ob.modifiers.new("Chamfer", "BEVEL")
        mod.width, mod.segments = bevel, 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    layer = ob.data.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
    rgb = [int(color[i:i+2], 16)/255 for i in (0, 2, 4)] + [1]
    for c in layer.data:
        c.color_srgb = rgb
    parts.append(ob)
    return ob


def xyz(p):
    x, y, z = p
    return Vector((x, -z, y))


def box(x, y, z, w, h, d, col, bevel=0, pitch=0, yaw=0, roll=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=xyz((x, y, z)))
    ob = bpy.context.object
    ob.dimensions = w, d, h
    ob.rotation_euler = (pitch, -roll, yaw)
    return finish(col, bevel)


def rod(p, q, r, col, sides=10, bevel=0):
    a, b = xyz(p), xyz(q)
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=r, depth=(b-a).length, location=(a+b)/2)
    bpy.context.object.rotation_euler = (b-a).to_track_quat("Z", "Y").to_euler()
    return finish(col, bevel)


def group(name, pivot=None):
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = ob.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if pivot:
        bpy.context.scene.cursor.location = xyz(pivot)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    else:
        bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")
    parts.clear()
    return ob


# Ladder chassis, exposed V8, rear tank and safety cell under removable skins.
for s in (-1, 1):
    box(.73*s, 1.61, 0, .23, .34, 5.35, ink, .045)
    rod((.78*s, 1.43, -2.42), (.78*s, .95, 0), .094, steel)
    rod((.78*s, 1.43, 2.42), (.78*s, .95, 0), .094, steel)
    rod((.82*s, 1, 0), (1.1*s, 1.94, .64), .082, accent)
    rod((.82*s, 1, 0), (1.1*s, 1.94, -.64), .082, accent)
    for i in range(4):
        rod((s*.38, 2.38, -1.19-i*.28), (s*.76, 1.71, -1.19-i*.28), .098, silver)
    box(s*.36, 2.33, -1.66, .4, .31, 1.21, steel, .05, roll=-s*.38)
    box(s*.6, 2.66, .17, .56, .92, .27, rubber, .08)
    box(s*.6, 2.83, .32, .31, .53, .04, red)
    for z, top in [(-.99, -.57), (.67, .55)]:
        rod((s*1.12, 2.48, z), (s*1, 3.47, top), .085, ink)
    rod((s*1, 3.41, -.55), (s*1, 3.41, .61), .079, ink)
    rod((s*1, 3.41, -.55), (-s*1, 3.41, .61), .058, steel)
box(0, 1.91, 0, 2.28, .29, 5.28, steel, .09)
box(0, 2.19, -.04, 2.25, .51, 1.9, ink, .06)
box(0, 2.15, 1.74, 2.06, .34, 1.58, ink, .06)
# A braced roll bar and exposed strapped fuel cell.
for s in (-1, 1):
    rod((s*.83, 2.25, 1.32), (s*.83, 3.31, .87), .078, ink)
    rod((s*.83, 3.31, .87), (-s*.74, 2.57, 2.38), .064, steel)
    rod((s*.76, 2.51, 2.38), (s*.82, 3.31, .87), .07, ink)
rod((-.86, 3.31, .87), (.86, 3.31, .87), .081, ink)
box(0, 2.39, 1.93, 1.58, .47, .89, "98543a", .064)
rod((.24, 2.594, 2.15), (.24, 2.68, 2.15), .126, silver)

for x in (-.53, .53):
    box(x, 2.415, 1.93, .127, .471, .932, ink, .03)
box(0, 2.23, -1.7, .81, .72, 1.38, ink)
box(0, 2.59, -1.63, .68, .46, .83, silver, .09)
box(0, 2.86, -1.68, .89, .33, .79, ink, .08)
for x in (-.24, 0, .24):
    rod((x, 2.86, -2.11), (x, 2.86, -2.05), .102, red)
group("Frame", (0, 0, 0))

# Windshield and quarter windows with broad cool highlights.
for z, a in [(-.79, -.396), (.63, .125)]:
    box(0, 2.994, z, 2.1, .97, .07, glass, pitch=a)
    box(0, 3.21, z-.22*sin(a)+.046*(-1 if z<0 else 1), 2, .116, .02, "5187a5", pitch=a)
for s in (-1, 1):
    box(1.06*s, 2.976, .015, .046, .86, 1.21, glass, roll=s*.127)
    box(1.07*s, 3.21, .04, .037, .101, 1.13, "5187a5")
group("Windows")

box(0, 3.49, 0, 2.33, .195, 1.55, paint, .08)
# Sun-bleached cream racing panel and four amber driving lamps.
box(0, 3.585, 0, 2.04, .012, 1.366, "f2deb4")
rod((-.971, 3.58, -.657), (.971, 3.58, -.657), .057, ink)
for x in (-.794, -.46, .46, .794):
    rod((x, 3.688, -.777), (x, 3.688, -.561), .148, ink, 10)
    rod((x, 3.688, -.791), (x, 3.688, -.775), .107, white, 10)
# Roof race number 07
for x in (-.794, -.208):
    box(x, 3.593, 0, .192, .014, 1.04, ink)
for z in (-.439, .439):
    box(-.50, 3.594, z, .69, .014, .166, ink)
box(.456, 3.595, -.439, .77, .015, .166, ink)
box(.514, 3.593, .022, .215, .014, 1.05, ink, yaw=-.431)
for s in (-1, 1):
    box(s*1.102, 3.01, .581, .188, .94, .254, paint, .03, pitch=.11)
    rod((s*1.16, 2.53, -1), (s*1.06, 3.49, -.60), .078, paint)
group("Roof")

for s, side in [(-1, "L"), (1, "R")]:
    box(1.166*s, 2.247, -.068, .245, .835, 1.65, paint, .056)
    box(1.31*s, 1.947, -.07, .078, .196, 1.57, ink)
    for i in range(3):
        box(1.307*s, 2.216, -.56+.308*i, .054, .599, .155, ink, pitch=-.485)
    box(1.32*s, 2.472, .48, .075, .078, .282, steel)
    rod((1.4*s, 1.71, -.744), (1.4*s, 1.71, .69), .09, silver)
    box(1.41*s, 2.724, -.716, .32, .218, .142, ink, .042)
    # A pair of flared, braced side guards at bumper height. The central
    # door can take a T-bone while the tread still clears the sill.
    for z in (-.63, .63):
        rod((s*1.14,2.07,z), (s*2.84,2.18,z), .132, steel)
        rod((s*1.13,1.64,z), (s*2.49,2.16,z), .087, ink)
    box(s*2.08,2.16,0,1.33,.14,1.49,ink,.045)
    for z in (-.48,-.16,.16,.48):
        box(s*2.09,2.244,z,1.08,.043,.114,steel,.015)
    box(s*2.79,2.19,0,.286,.356,1.66,paint,.06)
    rod((s*2.95,2.19,-.76),(s*2.95,2.19,.76),.102,silver)
    for end in (-1,1):
        rod((s*2.95,2.19,end*.76),(s*1.32,2.34,end*1.42),.102,ink)
    group("Door"+side)
    for end in (-1, 1):
        box(s*1.22, 2.431, end*1.767, .419, .39, 1.83, paint, .1)
        box(s*1.41, 2.34, end*1.767, .14, .211, 1.72, ink, .043)
        box(s*1.22, 2.19, end*2.535, .33, .64, .341, accent, .056)
        if end>0:
            box(s*1.06, 2.285, 1.66, .214, .626, 1.991, paint, .04)
            box(s*1.067, 2.613, 1.66, .19, .06, 1.994, ink)
    group("Fenders"+side)
    x = s*.908
    rod((x, 2.22, 1.06), (x, 3.47, 1.06), .145, silver, 12)
    rod((x, 2.31, 1.06), (x, 3.07, 1.06), .174, steel)
    rod((x, 3.42, 1.06), (x, 3.59, 1.25), .168, silver, 12)
    rod((x, 3.56, 1.216), (x, 3.61, 1.273), .129, ink, 12)
    rod((x, 3.11, 1.22), (x, 2.604, 2.37), .083, ink)
    group("Pipes"+side)

box(0, 2.565, -1.804, 2.26, .179, 1.707, paint, .053)
for s in (-1, 1):
    box(s*.719, 2.66, -1.804, .302, .02, 1.633, ink)
    box(s*.942, 2.66, -1.804, .074, .02, 1.633, "f2deb4")
group("Hood")
for end in (-1, 1):
    box(0, 2.253, end*2.59, 2.531, .717, .24, paint, .061)
    box(0, 2.276, end*2.717, 2.427, .46, .081, ink, .032)
    for s in (-1, 1):
        for i in range(2):
            box(s*(.919+i*.157), 2.293, end*2.787, .127, .33, .063, white if end<0 else red, .016)
    if end>0:
        box(0, 2.28, 2.769, 1.479, .418, .052, accent, .027)
        for x in (-.62,-.4,-.18,.18,.4,.62):
            box(x, 2.28, 2.803, .075, .263, .033, paint)
        box(0, 2.485, 2.818, .42, .076, .051, ink)
    else:
        for j in range(3):
            box(0, 2.129+j*.144, end*2.767, 1.48, .059, .049, steel)
    box(0, 2.29, end*2.813, .254, .264, .068, accent, .03, roll=.785)
    group("Grille" if end<0 else "Tailgate")
    box(0, 1.73, end*2.737, 2.725, .359, .42, ink, .076)
    box(0, 1.745, end*2.933, 2.43, .185, .06, steel)
    for s in (-1, 1):
        box(s*.81, 1.627, end*2.962, .172, .403, .105, red, .041)
        if end<0:
            rod((s*.73, 1.69, -3), (s*.73, 2.533, -2.96), .091, silver)
    if end<0:
        rod((-.76, 2.533, -2.96), (.76, 2.533, -2.96), .092, silver)
    # Wide steel contact bar aligned with the rivals' side guards.
    for s in (-1, 1):
        rod((s*1.12,1.72,end*2.83),(s*1.48,2.19,end*2.985),.113,ink)
    box(0,2.134,end*2.978,3.28,.273,.183,ink,.055)
    box(0,2.155,end*3.067,2.96,.099,.066,silver,.021)
    for s in (-1,1):
        box(s*1.26,2.15,end*3.01,.179,.357,.163,paint,.024)
    group("Ram" if end<0 else "Bumper")

# Leave the passenger cell compact and extend the hood, bed and frame
# between the cab and lights. Bake real dimensions for detached panels.
def body_point(point):
    x, length, height = point
    stretch = min(1, max(0, (abs(length)-1.)/1.4))
    length = length*1.07 + (.78 if length>0 else -.78)*stretch
    return Vector((x*.895, length, height*.88+2.24))


for ob in bpy.context.scene.objects:
    pivot = Vector() if ob.name == "Frame" else body_point(ob.location)
    for vertex in ob.data.vertices:
        vertex.co = body_point(ob.location+vertex.co)-pivot
    ob.location = pivot
    ob.data.update()

# A single linked mesh for four independently steered tires.
rod((-.504,0,0), (.504,0,0), 1.057, rubber, 24, .124)
for s in (-1, 1):
    def disk(at, width, radius, col):
        rod((s*at,0,0), (s*(at+width),0,0), radius, col, 20)
    disk(.5,.026,.866,ink)
    disk(.525,.023,.693,rubber)
    disk(.548,.033,.61,paint)
    disk(.58,.023,.49,silver)
    disk(.602,.024,.402,ink)
    disk(.624,.08,.247,paint)
    disk(.703,.035,.133,silver)
    for i in range(8):
        a = i*pi/4
        y,z = .343*cos(a), .343*sin(a)
        rod((s*.624,y,z), (s*.658,y,z), .045, silver, 6)
    for i in range(24):
        a = i*pi/12
        y,z = .775*cos(a), .775*sin(a)
        edge = box(s*.524, y, z, .045, .165, .112, rubber if i%12>3 else "f2deb4")
        edge.rotation_euler.x = a
    for i in range(18):
        a = i*pi/9 + s*.026
        lug = box(s*.257, 1.056*cos(a), 1.056*sin(a), .619,.167,.184,tread,.029)
        from mathutils import Euler
        lug.rotation_euler = (Euler((a,0,0)).to_matrix() @ Euler((0,0,s*.44)).to_matrix()).to_euler()
wheel = group("FL", (0,0,0))
wheel.data.transform(Matrix.Diagonal(Vector((1.49, 1.455, 1.455, 1))))
for i,name in enumerate(["FL","FR","RL","RR"]):
    obj = wheel if i==0 else wheel.copy()
    if i:
        bpy.context.collection.objects.link(obj)
    obj.name = name
    obj.location = xyz(((-1 if i%2==0 else 1)*1.90,1.67,(-1 if i<2 else 1)*1.89))

bpy.context.scene.cursor.location = (0,0,0)
bpy.ops.object.select_all(action="DESELECT")
for area in bpy.context.screen.areas:
    if area.type=="VIEW_3D":
        space = area.spaces.active
        space.shading.color_type = "VERTEX"
        space.region_3d.view_location = (0,0,2.7)
        space.region_3d.view_distance = 13
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "art" / "Brawler.blend"))
bpy.ops.export_scene.gltf(filepath=str(ROOT / "game" / "Brawler.glb"),
    export_format="GLB", export_materials="NONE", export_vertex_color="ACTIVE",
    export_all_vertex_colors=True, export_active_vertex_color_when_no_material=True)
