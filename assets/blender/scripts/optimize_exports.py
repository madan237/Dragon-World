"""Normalize Nyxara.glb scale and build <10k-tri optimized Roblox GLBs.

1. Normalizes assets/blender/exports/Nyxara.glb by baking all object scales and
   modifiers directly into mesh vertices (eliminating the 10x+ unapplied scale
   outlier on Nyx_Motes) and grounding min.z at 0.
2. Creates decimated <10,000-tri Roblox-ready copies for the 8 flagged files:
   Aetherion, Astraea, Castle_Tier2, Castle_Tier3, Cinderpeak, Nyxara,
   Pyraxis, Verdanthea -> assets/blender/exports/optimized/<Name>.glb.

Usage:
  /opt/homebrew/bin/blender --background --factory-startup --python assets/blender/scripts/optimize_exports.py
"""
import os
import sys

import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)
import dk_lib as L  # noqa: E402

OPT_DIR = os.path.join(L.EXP, "optimized")
os.makedirs(OPT_DIR, exist_ok=True)

FLAGGED_FILES = (
    "Aetherion",
    "Astraea",
    "Castle_Tier2",
    "Castle_Tier3",
    "Cinderpeak",
    "Nyxara",
    "Pyraxis",
    "Verdanthea",
)
TARGET_TRIS = 8800
HARD_MAX_TRIS = 9800


def _import_clean_glb(path):
    L.reset()
    bpy.ops.import_scene.gltf(filepath=path)
    mesh_objs = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.context.view_layer.update()

    # Unparent while preserving world transform, then bake scale/rot into meshes.
    for o in mesh_objs:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
        if o.data and o.data.users > 1:
            o.data = o.data.copy()

    for o in list(bpy.data.objects):
        if o.type == "EMPTY":
            bpy.data.objects.remove(o, do_unlink=True)

    bpy.ops.object.select_all(action="DESELECT")
    for o in mesh_objs:
        o.select_set(True)
    if mesh_objs:
        bpy.context.view_layer.objects.active = mesh_objs[0]
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    bpy.context.view_layer.update()
    return mesh_objs


def _ground_and_center(mesh_objs):
    mn, mx = L.scene_bounds(mesh_objs)
    cx = (mn.x + mx.x) * 0.5
    cy = (mn.y + mx.y) * 0.5
    shift = Vector((-cx, -cy, -mn.z))
    for o in mesh_objs:
        o.location += shift
    bpy.ops.object.select_all(action="DESELECT")
    for o in mesh_objs:
        o.select_set(True)
    if mesh_objs:
        bpy.context.view_layer.objects.active = mesh_objs[0]
        bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    bpy.context.view_layer.update()


def normalize_nyxara():
    """Normalize Nyxara.glb transforms and scale so raw & world bounds match."""
    nyx_glb = os.path.join(L.EXP, "Nyxara.glb")
    nyx_blend = os.path.join(L.SRC, "Nyxara.blend")
    if os.path.isfile(nyx_blend):
        bpy.ops.wm.open_mainfile(filepath=nyx_blend)
        mesh_objs = [o for o in bpy.data.objects if o.type == "MESH"]
        bpy.context.view_layer.update()
        for o in mesh_objs:
            mw = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = mw
            if o.data and o.data.users > 1:
                o.data = o.data.copy()
        for o in list(bpy.data.objects):
            if o.type == "EMPTY":
                bpy.data.objects.remove(o, do_unlink=True)
        bpy.ops.object.select_all(action="DESELECT")
        for o in mesh_objs:
            o.select_set(True)
        if mesh_objs:
            bpy.context.view_layer.objects.active = mesh_objs[0]
            bpy.ops.object.convert(target="MESH")
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    else:
        mesh_objs = _import_clean_glb(nyx_glb)

    # Check overall span; ensure Nyxara sits in normal dragon scale (~8.5m max span).
    mn, mx = L.scene_bounds(mesh_objs)
    span = mx - mn
    max_dim = max(span.x, span.y, span.z)
    if max_dim > 15.0 or max_dim < 1.0:
        scale_factor = 8.5 / max(1e-5, max_dim)
        for o in mesh_objs:
            o.location *= scale_factor
            o.scale *= scale_factor
        bpy.ops.object.select_all(action="DESELECT")
        for o in mesh_objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = mesh_objs[0]
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    _ground_and_center(mesh_objs)
    mn, mx = L.scene_bounds(mesh_objs)
    dims = mx - mn
    tris = L.evaluated_tris(mesh_objs)
    L.export_glb(nyx_glb, objs=mesh_objs)
    print(
        f"NORMALIZED Nyxara.glb: tris={tris} "
        f"dims=({dims.x:.2f}, {dims.y:.2f}, {dims.z:.2f})"
    )


def _decimate_mesh_list(mesh_objs, target_tris=TARGET_TRIS, hard_max=HARD_MAX_TRIS):
    """Collapse-decimate larger sub-meshes cleanly until total tris < hard_max."""
    for attempt in range(4):
        cur = L.evaluated_tris(mesh_objs)
        if cur <= hard_max:
            return cur
        # Protect tiny detail sub-meshes (eyes, teeth, studs) on early passes.
        min_poly_thresh = 36 if attempt < 2 else 12
        eligible = []
        fixed_tris = 0
        for o in mesh_objs:
            t = L.evaluated_tris([o])
            if t > min_poly_thresh:
                eligible.append((o, t))
            else:
                fixed_tris += t
        elig_tris = sum(t for _, t in eligible)
        if elig_tris <= 0:
            break
        desired_elig = max(500, target_tris - fixed_tris)
        ratio = max(0.18, min(0.95, (desired_elig / float(elig_tris)) * (0.94 ** attempt)))
        for o, _ in eligible:
            md = o.modifiers.new("OptDecimate", "DECIMATE")
            md.decimate_type = "COLLAPSE"
            md.ratio = ratio
            bpy.ops.object.select_all(action="DESELECT")
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier="OptDecimate")
        bpy.context.view_layer.update()
    return L.evaluated_tris(mesh_objs)


def optimize_flagged_asset(name):
    src_glb = os.path.join(L.EXP, f"{name}.glb")
    if not os.path.isfile(src_glb):
        raise FileNotFoundError(f"Missing export to optimize: {src_glb}")

    mesh_objs = _import_clean_glb(src_glb)
    _ground_and_center(mesh_objs)
    tris_before = L.evaluated_tris(mesh_objs)
    tris_after = _decimate_mesh_list(mesh_objs, TARGET_TRIS, HARD_MAX_TRIS)
    if tris_after >= 10000:
        raise RuntimeError(f"Failed to decimate {name} below 10,000 tris (got {tris_after})")

    out_glb = os.path.join(OPT_DIR, f"{name}.glb")
    L.export_glb(out_glb, objs=mesh_objs)
    mn, mx = L.scene_bounds(mesh_objs)
    dims = mx - mn
    print(
        f"OPTIMIZED {name}: {tris_before} -> {tris_after} tris "
        f"dims=({dims.x:.2f}, {dims.y:.2f}, {dims.z:.2f}) -> {out_glb}"
    )


def main():
    normalize_nyxara()
    for name in FLAGGED_FILES:
        optimize_flagged_asset(name)
    print("ALL OPTIMIZATIONS COMPLETE")


if __name__ == "__main__":
    main()
