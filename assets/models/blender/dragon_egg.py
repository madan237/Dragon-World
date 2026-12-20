"""Original celestial dragon egg, built headlessly in Blender.

Run:
  blender --background --python assets/models/blender/dragon_egg.py

Outputs (assets/models/dragon_egg/):
  dragon_egg.glb        game-ready mesh (front = Blender -Y = Roblox -Z)
  dragon_egg_front.png  render, front view
  dragon_egg_three.png  render, three-quarter view

The egg is one watertight mesh: an egg-profile sphere with raised band ridges,
voxel-remeshed, decimated to a Roblox-friendly budget and Smart-UV'd. Two
materials carry the design: pearly shell and neon-gold trim on the bands.
"""
import math
import os
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "dragon_egg"))
os.makedirs(OUT, exist_ok=True)

TRI_BUDGET = 3000
BANDS = (-0.34, 0.02, 0.38)


def egg_radius(z: float) -> float:
    """Radial scale of the egg profile at height z in [-1, 1]."""
    return 1.0 - 0.34 * z


def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)


def material(name: str, color, metallic=0.0, roughness=0.4, emission=None, strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    return mat


def build():
    bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=64, radius=1.0)
    egg = bpy.context.object
    egg.name = "DragonEgg"
    me = egg.data
    # Egg profile. Bands are carried by material assignment on the smooth
    # shell: a Gaussian ridge this thin turns into a sawtooth after remesh and
    # decimation, so the silhouette stays clean and the trim reads as colour.
    for v in me.vertices:
        z = v.co.z
        r = egg_radius(z)
        v.co.x *= r
        v.co.y *= r
        v.co.z *= 1.32

    mod = egg.modifiers.new("Remesh", "REMESH")
    mod.mode = "VOXEL"
    mod.voxel_size = 0.028
    bpy.ops.object.modifier_apply(modifier=mod.name)

    mod = egg.modifiers.new("Decimate", "DECIMATE")
    mod.ratio = min(1.0, TRI_BUDGET / max(1, len(egg.data.polygons) * 2))
    bpy.ops.object.modifier_apply(modifier=mod.name)

    # Cut the shell along every band boundary so the colour change follows a
    # real edge loop instead of a sawtooth across irregular triangles.
    bm = bmesh.new()
    bm.from_mesh(egg.data)
    for band_z in BANDS:
        for edge_z in (band_z - 0.05, band_z + 0.05):
            geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
            bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0001,
                                  plane_co=(0, 0, edge_z * 1.32), plane_no=(0, 0, 1))
    bm.to_mesh(egg.data)
    bm.free()

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth()

    # Two materials: pearly shell, neon-gold trim on the band faces.
    shell = material("EggShell", (0.93, 0.86, 0.78), metallic=0.1, roughness=0.3)
    trim = material("EggTrim", (1.0, 0.72, 0.22), metallic=0.7, roughness=0.22,
                    emission=(1.0, 0.66, 0.16), strength=4.0)
    egg.data.materials.append(shell)
    egg.data.materials.append(trim)
    for poly in egg.data.polygons:
        z = poly.center.z / 1.32
        for band_z in BANDS:
            if abs(z - band_z) < 0.05:
                poly.material_index = 1
                break

    # Stand it up with its base on the ground.
    bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")
    egg.location = (0, 0, 0)

    tris = sum(len(p.vertices) - 2 for p in egg.data.polygons)
    return egg, tris


def export(egg):
    bpy.ops.object.select_all(action="DESELECT")
    egg.select_set(True)
    bpy.context.view_layer.objects.active = egg
    path = os.path.join(OUT, "dragon_egg.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True)
    return path


def render_views(egg):
    scene = bpy.context.scene
    try:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 512
    scene.render.resolution_y = 512
    scene.render.film_transparent = False

    world = bpy.data.worlds.new("PreviewWorld")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.04, 0.05, 0.09, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scene.world = world

    bpy.ops.object.light_add(type="AREA", location=(2.4, -2.6, 3.2))
    key = bpy.context.object
    key.data.energy = 420
    key.data.size = 3.0
    bpy.ops.object.light_add(type="AREA", location=(-2.8, -1.2, 1.4))
    fill = bpy.context.object
    fill.data.energy = 160
    fill.data.color = (0.6, 0.75, 1.0)
    bpy.ops.object.light_add(type="AREA", location=(0.0, 3.0, 2.2))
    rim = bpy.context.object
    rim.data.energy = 260
    rim.data.color = (1.0, 0.85, 0.55)

    bpy.ops.object.camera_add()
    cam = bpy.context.object
    cam.data.lens = 60
    scene.camera = cam

    def shoot(name, angle_deg):
        a = math.radians(angle_deg)
        dist = 6.2
        cam.location = (math.sin(a) * dist, -math.cos(a) * dist, 1.6)
        direction = Vector((0, 0, 0.05)) - cam.location
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, name)
        bpy.ops.render.render(write_still=True)
        return scene.render.filepath + ".png" if not name.endswith(".png") else scene.render.filepath

    front = shoot("dragon_egg_front.png", 0)
    three = shoot("dragon_egg_three.png", 35)
    return front, three


def main():
    clear()
    egg, tris = build()
    glb = export(egg)
    front, three = render_views(egg)
    print(f"[egg] tris={tris} glb={glb}")
    print(f"[egg] renders: {front} {three}")


main()
