from pathlib import Path
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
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


def export(name):
    bpy.context.scene.cursor.location = (0,0,0)
    bpy.ops.object.select_all(action="DESELECT")
    for area in bpy.context.screen.areas:
        if area.type=="VIEW_3D":
            space = area.spaces.active
            space.shading.color_type = "VERTEX"
            space.region_3d.view_location = (0,0,2.7)
            space.region_3d.view_distance = 13
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "art" / f"{name}.blend"))
    bpy.ops.export_scene.gltf(filepath=str(ROOT / "game" / f"{name}.glb"),
        export_format="GLB", export_materials="NONE", export_vertex_color="ACTIVE",
        export_all_vertex_colors=True, export_active_vertex_color_when_no_material=True)
