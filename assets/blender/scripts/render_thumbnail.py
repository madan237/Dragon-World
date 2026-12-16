"""Render an original Dragon Kingdom thumbnail hero shot.

Usage: blender -b assets/blender/source/Aetherion.blend --python assets/blender/scripts/render_thumbnail.py
Writes assets/thumbnails/DragonKingdom_Thumbnail.png (1280x720).
"""
import bpy
import math
import mathutils
import os

PROJECT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
OUT = os.path.join(PROJECT, "assets", "thumbnails", "DragonKingdom_Thumbnail.png")

scene = bpy.context.scene

# Bounding box of the dragon.
mn = mathutils.Vector((1e9,) * 3)
mx = mathutils.Vector((-1e9,) * 3)
for o in bpy.data.objects:
    if o.type == "MESH":
        for c in o.bound_box:
            w = o.matrix_world @ mathutils.Vector(c)
            mn = mathutils.Vector(map(min, mn, w))
            mx = mathutils.Vector(map(max, mx, w))
center = (mn + mx) / 2
size = max((mx - mn).x, (mx - mn).y, (mx - mn).z)

# Ground.
bpy.ops.mesh.primitive_plane_add(size=size * 40, location=(center.x, center.y, mn.z - 0.002))
ground = bpy.context.object
gmat = bpy.data.materials.new("ThumbGround")
gmat.use_nodes = True
gb = gmat.node_tree.nodes["Principled BSDF"]
gb.inputs["Base Color"].default_value = (0.045, 0.05, 0.09, 1)
gb.inputs["Roughness"].default_value = 0.4
ground.data.materials.append(gmat)

# Glowing egg beside the dragon.
bpy.ops.mesh.primitive_uv_sphere_add(radius=size * 0.14, location=(center.x + size * 0.5, center.y - size * 0.4, mn.z + size * 0.16))
egg = bpy.context.object
egg.scale = (1, 1, 1.4)
emat = bpy.data.materials.new("ThumbEgg")
emat.use_nodes = True
eb = emat.node_tree.nodes["Principled BSDF"]
eb.inputs["Base Color"].default_value = (0.1, 0.65, 0.75, 1)
eb.inputs["Emission Color"].default_value = (0.25, 0.9, 1.0, 1)
eb.inputs["Emission Strength"].default_value = 4.0
egg.data.materials.append(emat)

# Camera: low three-quarter hero angle.
cam_data = bpy.data.cameras.new("ThumbCam")
cam = bpy.data.objects.new("ThumbCam", cam_data)
scene.collection.objects.link(cam)
dist = size * 2.0
cam.location = center + mathutils.Vector((dist * 0.7, -dist * 0.95, size * 0.45))
cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
cam_data.lens = 50
scene.camera = cam


def add_light(name, loc, energy, color, size_m):
    ld = bpy.data.lights.new(name, "AREA")
    ld.energy = energy
    ld.color = color
    ld.size = size_m
    lo = bpy.data.objects.new(name, ld)
    lo.location = loc
    scene.collection.objects.link(lo)
    lo.rotation_euler = (center - mathutils.Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    return lo


add_light("Key", center + mathutils.Vector((size * 1.6, -size * 1.4, size * 1.8)), 1200 * size, (1.0, 0.86, 0.68), size * 1.4)
add_light("Fill", center + mathutils.Vector((-size * 1.8, -size * 1.2, size * 1.0)), 420 * size, (0.55, 0.68, 1.0), size * 1.8)
add_light("Rim", center + mathutils.Vector((-size * 0.4, size * 1.9, size * 1.5)), 900 * size, (1.0, 0.72, 0.38), size * 1.1)

# Dark fantasy backdrop.
world = bpy.data.worlds.get("World") or bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
if bg:
    bg.inputs[0].default_value = (0.02, 0.028, 0.06, 1)
    bg.inputs[1].default_value = 1.0

# Render settings (EEVEE for speed; fall back to Cycles if unavailable).
try:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.render.resolution_percentage = 100
scene.render.filepath = OUT
scene.render.image_settings.file_format = "PNG"
scene.render.film_transparent = False
scene.view_settings.look = "AgX - Medium High Contrast"

os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.render.render(write_still=True)
print("THUMBNAIL WRITTEN:", OUT)
