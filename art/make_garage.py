"""Build the Striker and Bastion rigs with Blender --background -P art/make_garage.py."""
from pathlib import Path
import sys
import bpy

sys.path.insert(0, str(Path(__file__).parent))
from rig import (ROOT, box, rod, group, export, finish, ink, steel, silver,
                 paint, accent, glass, white, red)

SIDES = [(-1, "L"), (1, "R")]
cream = "f2deb4"


def chassis():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Use the same axles, contact patches and mass distribution on all rigs.
    with bpy.data.libraries.load(str(ROOT / "art/Brawler.blend")) as (_, assets):
        assets.objects = ["FL", "FR", "RL", "RR"]
    for wheel in assets.objects:
        bpy.context.collection.objects.link(wheel)
    box(0, 3.68, 0, 2.2, .38, 6.7, steel, .09)
    for s, _ in SIDES:
        box(s*.68, 3.38, 0, .31, .36, 6.85, ink, .04)
        for z in (-2.8, 2.8):
            rod((s*.68, 3.3, z), (s*.68, 2.92, 0), .1, silver)
            rod((s*.74, 3.58, z), (-s*.74, 4.05, 0), .1, ink)
        box(s*.48, 4.04, .32, .62, .77, .44, ink, .1)
        for z in (-1.8, 1.8):
            box(s*.5, 3.94, z, .87, .55, 1.8, ink, .11)
            for j in range(4):
                rod((s*.52, 4.16, z-.6+j*.4), (s*.96, 3.74, z-.6+j*.4), .12, silver)
    group("Frame", (0, 0, 0))


def taper(bottom, top, col, bevel=.05):
    # Each horizontal section specifies height, half-width, nose and tail.
    bpy.ops.mesh.primitive_cube_add(size=1)
    for vertex in bpy.context.object.data.vertices:
        x, y, z = vertex.co
        h, w, front, back = top if z > 0 else bottom
        vertex.co = (w if x > 0 else -w, -front if y > 0 else -back, h)
    finish(col, bevel)


def striker():
    chassis()
    # A pointed splitter, single-seat canopy and swept side pods.
    taper((3.61, 1.02, -3.95, -1.65), (4.38, .91, -2.44, -1.51), paint)
    for s, _ in SIDES:
        box(s*.36, 4.02, -3.2, .22, .04, 1.67, cream, pitch=-.47)
        box(s*.48, 4.4, -2.02, .6, .09, .69, ink, .04)
        for i in range(3):
            box(s*.48, 4.46, -2.24+i*.2, .5, .05, .08, steel, pitch=-.3)
    group("Hood")
    taper((4.12, .97, -2.15, 2.06), (5.04, .71, -.28, .84), glass)
    group("Windows")
    box(0, 5.02, .27, 1.51, .12, 1.28, paint, .05)
    box(0, 5.09, .27, .58, .025, 1.21, ink)
    for s, _ in SIDES:
        rod((s*.93, 4.22, -1.98), (s*.7, 5.02, -.32), .064, paint)
        rod((s*.7, 5.02, .82), (s*.96, 4.18, 2.03), .105, paint)
        box(s*.26, 5.112, .21, .11, .02, .89, white, yaw=s*.38)
    group("Roof")
    for s, side in SIDES:
        box(s*1.08, 4.04, 0, .45, .58, 3.8, accent, .12)
        box(s*1.86, 3.96, 0, 1.44, .38, 1.52, ink, .1)
        box(s*2.28, 4.17, 0, .65, .25, 1.79, paint, .08, yaw=s*.18)
        for i in range(3):
            box(s*1.74, 4.17, -.48+i*.43, .55, .085, .2, silver, pitch=.25)
        group("Door"+side)
        box(s*1.21, 4.03, -2.61, .71, .46, 2.24, paint, .14, pitch=-.21)
        box(s*1.25, 3.89, -3.56, .55, .11, .18, white, .035)
        box(s*1.32, 4.15, 2.34, .77, .55, 2.4, paint, .13, pitch=.12)
        group("Fenders"+side)
        rod((s*.95, 4.02, 2.3), (s*.95, 4.02, 3.8), .34, steel, 12)
        rod((s*.95, 4.02, 3.8), (s*.95, 4.02, 3.86), .27, ink, 12)
        rod((s*.95, 4.02, 3.86), (s*.95, 4.02, 3.88), .17, red, 12)
        group("Pipes"+side)
    box(0, 4.12, 2.47, 2.16, .45, 2.21, ink, .09)
    for i in range(6):
        box(0, 4.43-i*.014, 1.85+i*.28, 1.66, .09, .16, steel, pitch=.3)
    group("Deck")
    for s, _ in SIDES:
        rod((s*.89, 4.18, 2.19), (s*1.1, 5.02, 3.13), .095, ink)
        box(s*2.13, 5, 3.07, .13, .54, 1.18, paint, .06, pitch=.18)
        box(s*1.45, 5.16, 3.07, .32, .04, .93, cream, pitch=.18)
    box(0, 5.03, 3.07, 4.24, .22, .97, paint, .06, pitch=.18)
    box(0, 5.17, 3.53, 4.18, .1, .12, ink)
    group("Wing")
    box(0, 3.65, -3.99, 2.42, .31, .49, ink, .07)
    box(0, 3.79, -4.13, 2.26, .15, .28, paint, .04)
    group("Ram")
    box(0, 3.69, 3.65, 2.99, .36, .45, ink, .05)
    box(0, 3.93, 3.85, 1.23, .11, .1, red)
    for i in range(-3, 4):
        box(i*.39, 3.59, 3.84, .09, .29, .33, steel, pitch=-.35)
    group("Bumper")
    export("Striker")


def bastion():
    chassis()
    # Cab-forward armored recovery van with a reinforced snowplow and roof hatch.
    taper((3.62, 1.59, -3.54, -.59), (4.94, 1.59, -3.54, -.59), paint, .13)
    box(0, 4.61, -3.54, 2.87, .54, .11, ink, .05)
    for i in range(7):
        box((i-3)*.23, 4.6, -3.62, .11, .4, .08, silver)
    for s, _ in SIDES:
        box(s*1.11, 4.6, -3.61, .47, .26, .15, white, .04)
    group("Grille")
    taper((4.83, 1.53, -3.45, -.22), (5.93, 1.41, -2.94, -.22), glass)
    group("Windows")
    for x in (-1.46, 0, 1.46):
        rod((x, 4.87, -3.46), (x*.94, 5.91, -2.98), .09, ink)
    box(0, 5.93, -1.67, 3.22, .27, 2.88, paint, .12)
    for x in range(-2, 3):
        box(x*.55, 5.96, -3.11, .26, .1, .08, white)
    rod((0, 6.04, -1.5), (0, 6.21, -1.5), .91, ink, 12)
    rod((0, 6.21, -1.5), (0, 6.27, -1.5), .77, steel, 12)
    for a in (0, 1.571):
        box(0, 6.31, -1.5, 1.13, .07, .26, cream, yaw=a)
    group("Roof")
    box(0, 4.52, 1.45, 3.33, 1.61, 3.98, accent, .14)
    for i in range(6):
        box(0, 5.37, .21+i*.51, 3.42, .17, .42, paint, .055)
    group("Cargo")
    for s, side in SIDES:
        box(s*1.52, 5.18, -.39, .34, 1.65, .42, paint, .05)
        box(s*2.21, 4.04, 0, 1.63, .51, 1.78, ink, .09)
        box(s*2.87, 4.34, 0, .4, .84, 1.96, paint, .08)
        for z in (-.61, 0, .61):
            box(s*3.07, 4.32, z, .07, .67, .26, ink, pitch=.34)
        group("Door"+side)
        for z in (-2.17, 2.17):
            box(s*1.98, 3.97, z, 1.62, .34, 2.82, ink, .1)
            box(s*2.17, 4.16, z, 1.22, .25, 2.66, paint, .09)
            for i in (-1, 1):
                box(s*2.16, 4.31, z+i*.81, 1.17, .09, .21, steel)
        group("Fenders"+side)
        for z in (.52, 2.62):
            box(s*1.7, 4.93, z, .23, 1.37, .24, ink, .05)
        rod((s*1.99, 4.19, -.63), (s*1.99, 5.94, -.63), .21, steel)
        rod((s*1.99, 5.94, -.63), (s*1.99, 6.03, -.63), .15, ink)
        group("Pipes"+side)
        box(s*.8, 4.65, 3.46, 1.49, 1.53, .17, paint, .05)
        box(s*.26, 4.65, 3.58, .13, 1.37, .13, silver, .03)
        for i in range(3):
            box(s*.91, 4.83+i*.15, 3.57, .87, .09, .11, ink)
        box(s*1.33, 4.27, 3.57, .29, .41, .1, red, .03)
        group("Tailgate"+side)
    box(0, 3.96, -3.76, 4.11, .99, .42, steel, .09, pitch=-.21)
    box(0, 4.28, -3.94, 4.18, .19, .18, ink, .03)
    for i in range(-4, 5):
        box(i*.43, 3.91, -4.01, .22, .65, .09, cream if i%2 else paint, roll=-.39)
    group("Ram")
    box(0, 3.78, 3.6, 3.81, .51, .42, ink, .08)
    for x in range(-3, 4):
        box(x*.46, 3.8, 3.83, .27, .32, .13, silver, .03, roll=-.38)
    group("Bumper")
    export("Bastion")


striker()
bastion()
