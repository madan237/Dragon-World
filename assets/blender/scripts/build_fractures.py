"""Build pre-fractured low-poly egg shards and a cracked ground-slam slab.

Reads assets/blender/source/Egg_Kit.blend and fractures each of the six egg
shells into 8-12 closed low-poly shards (<1,500 tris total per egg) with
per-shard origins at each chunk's centroid, plus GroundSlam_Shards.glb.

Usage:
  /opt/homebrew/bin/blender --background --factory-startup --python assets/blender/scripts/build_fractures.py
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)
import dk_lib as L  # noqa: E402

FRAC_DIR = os.path.join(L.EXP, "fractures")
os.makedirs(FRAC_DIR, exist_ok=True)

EGG_KINDS = ("Tiny", "Small", "Medium", "Large", "Titan", "Colossal")
MAX_FRACTURE_TRIS = 1450


def _ensure_inner_material(egg_kind, shell_mat):
    """Create a contrasting interior fracture material for capped shard faces."""
    name = f"Egg_{egg_kind}_Inner"
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf:
        base = (0.85, 0.82, 0.76, 1.0)
        if shell_mat and shell_mat.use_nodes:
            src_bsdf = shell_mat.node_tree.nodes.get("Principled BSDF")
            if src_bsdf and "Base Color" in src_bsdf.inputs:
                c = src_bsdf.inputs["Base Color"].default_value
                base = (min(1.0, c[0] * 0.75 + 0.2),
                        min(1.0, c[1] * 0.75 + 0.2),
                        min(1.0, c[2] * 0.75 + 0.2), 1.0)
        L._set(bsdf, ["Base Color"], base)
        L._set(bsdf, ["Roughness"], 0.65)
    return mat


def _bm_bounds(bm):
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for v in bm.verts:
        for i in range(3):
            if v.co[i] < mn[i]:
                mn[i] = v.co[i]
            if v.co[i] > mx[i]:
                mx[i] = v.co[i]
    return mn, mx


def _bm_centroid(bm):
    if not bm.verts:
        return Vector((0, 0, 0))
    acc = Vector((0, 0, 0))
    for v in bm.verts:
        acc += v.co
    return acc / len(bm.verts)


def _bm_volume_proxy(bm):
    if len(bm.verts) < 4 or len(bm.faces) < 4:
        return 0.0
    mn, mx = _bm_bounds(bm)
    d = mx - mn
    return max(0.0, d.x) * max(0.0, d.y) * max(0.0, d.z)


def _bisect_bmesh(bm, plane_co, plane_no, keep_outer, cap_mat_idx=1):
    """Return a copy of bm sliced by a plane, capping the cut face."""
    nbm = bm.copy()
    geom = list(nbm.verts) + list(nbm.edges) + list(nbm.faces)
    res = bmesh.ops.bisect_plane(
        nbm,
        geom=geom,
        dist=1e-4,
        plane_co=plane_co,
        plane_no=plane_no.normalized(),
        use_snap_center=False,
        clear_outer=not keep_outer,
        clear_inner=keep_outer,
    )
    cut_edges = [e for e in res.get("geom_cut", []) if isinstance(e, bmesh.types.BMEdge)]
    if cut_edges:
        cap = bmesh.ops.edgenet_fill(nbm, edges=cut_edges)
        for f in cap.get("faces", []):
            f.material_index = cap_mat_idx
            f.smooth = False
    bmesh.ops.recalc_face_normals(nbm, faces=nbm.faces)
    return nbm


def _split_bmesh_recursive(base_bm, target_count=10, seed=42, cap_mat_idx=1):
    """Iteratively split the largest chunk until target_count shards exist."""
    rnd = random.Random(seed)
    chunks = [base_bm.copy()]
    attempts = 0
    while len(chunks) < target_count and attempts < target_count * 6:
        attempts += 1
        # Pick the chunk with largest bounding-box volume proxy.
        chunks.sort(key=_bm_volume_proxy, reverse=True)
        src = chunks[0]
        if len(src.faces) < 4 or _bm_volume_proxy(src) < 1e-6:
            break
        mn, mx = _bm_bounds(src)
        ext = mx - mn
        center = _bm_centroid(src)
        # Jitter cut point slightly around centroid.
        cut_co = center + Vector((
            rnd.uniform(-0.18, 0.18) * ext.x,
            rnd.uniform(-0.18, 0.18) * ext.y,
            rnd.uniform(-0.18, 0.18) * ext.z,
        ))
        # Prefer slicing perpendicular to the longest axis, with angular jitter.
        axes = [(ext.x, Vector((1, 0, 0))),
                (ext.y, Vector((0, 1, 0))),
                (ext.z, Vector((0, 0, 1)))]
        axes.sort(key=lambda t: t[0], reverse=True)
        base_no = axes[0][1]
        no = (base_no + Vector((
            rnd.uniform(-0.45, 0.45),
            rnd.uniform(-0.45, 0.45),
            rnd.uniform(-0.45, 0.45),
        ))).normalized()

        a = _bisect_bmesh(src, cut_co, no, keep_outer=True, cap_mat_idx=cap_mat_idx)
        b = _bisect_bmesh(src, cut_co, no, keep_outer=False, cap_mat_idx=cap_mat_idx)
        if len(a.faces) >= 4 and len(b.faces) >= 4:
            chunks.pop(0)
            src.free()
            chunks.append(a)
            chunks.append(b)
        else:
            a.free()
            b.free()
    return chunks


def _build_shard_objects(chunks, prefix, materials, coll, target_tris=MAX_FRACTURE_TRIS):
    """Create individual Blender Mesh objects centered at each shard's centroid."""
    objs = []
    for idx, bm in enumerate(chunks):
        centroid = _bm_centroid(bm)
        for v in bm.verts:
            v.co -= centroid
        me = bpy.data.meshes.new(f"{prefix}_Shard_{idx:02d}")
        bm.to_mesh(me)
        bm.free()
        for m in materials:
            me.materials.append(m)
        obj = bpy.data.objects.new(f"{prefix}_Shard_{idx:02d}", me)
        coll.objects.link(obj)
        obj.location = centroid
        objs.append(obj)

    # Ensure total tri count stays strictly under target_tris.
    cur_tris = L.evaluated_tris(objs)
    if cur_tris > target_tris and objs:
        ratio = max(0.25, (target_tris * 0.90) / cur_tris)
        for obj in objs:
            if len(obj.data.polygons) > 12:
                md = obj.modifiers.new("Decimate", "DECIMATE")
                md.decimate_type = "COLLAPSE"
                md.ratio = ratio
        bpy.context.view_layer.update()
        # Apply modifiers cleanly so geometry is baked.
        for obj in objs:
            if obj.modifiers:
                bpy.ops.object.select_all(action="DESELECT")
                obj.select_set(True)
                bpy.context.view_layer.objects.active = obj
                bpy.ops.object.modifier_apply(modifier="Decimate")
    return objs


def fracture_egg(kind):
    """Open Egg_Kit.blend, fracture Egg_<kind>_Shell, and export to fractures/."""
    egg_kit_path = os.path.join(L.SRC, "Egg_Kit.blend")
    bpy.ops.wm.open_mainfile(filepath=egg_kit_path)

    shell_name = f"Egg_{kind}_Shell"
    shell = bpy.data.objects.get(shell_name)
    if shell is None:
        raise RuntimeError(f"Could not find {shell_name} in {egg_kit_path}")

    shell_mat = shell.data.materials[0] if shell.data.materials else None
    inner_mat = _ensure_inner_material(kind, shell_mat)
    mats = [m for m in (shell_mat, inner_mat) if m is not None]

    # Duplicate shell world geometry into a clean centered bmesh (origin at bottom center).
    dg = bpy.context.evaluated_depsgraph_get()
    eval_obj = shell.evaluated_get(dg)
    tmp_mesh = eval_obj.to_mesh()
    bm = bmesh.new()
    bm.from_mesh(tmp_mesh)
    eval_obj.to_mesh_clear()

    # Transform to world space, then center XY and rest min Z at 0.
    bmesh.ops.transform(bm, matrix=shell.matrix_world, verts=bm.verts)
    mn, mx = _bm_bounds(bm)
    center_xy = Vector(((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z))
    for v in bm.verts:
        v.co -= center_xy

    # Target 10 shards (within 8-12 range).
    chunks = _split_bmesh_recursive(
        bm,
        target_count=10,
        seed=sum(ord(ch) for ch in kind) + 101,
        cap_mat_idx=1 if len(mats) > 1 else 0,
    )
    bm.free()

    frac_coll = bpy.data.collections.new(f"Egg_{kind}_Fractures")
    bpy.context.scene.collection.children.link(frac_coll)
    objs = _build_shard_objects(chunks, f"Egg_{kind}", mats, frac_coll, target_tris=MAX_FRACTURE_TRIS)

    bpy.context.view_layer.update()
    tris = L.evaluated_tris(objs)
    out_path = os.path.join(FRAC_DIR, f"Egg_{kind}_Shards.glb")
    L.export_glb(out_path, objs=objs)
    print(f"FRACTURE Egg_{kind}: shards={len(objs)} tris={tris} -> {out_path}")
    return {"name": f"Egg_{kind}_Shards", "shards": len(objs), "tris": tris, "path": out_path}


def build_ground_slam_shards():
    """Build a cracked octagonal basalt/ember ground-slam slab (10-12 shards, <1,500 tris)."""
    L.reset()
    bpy.context.scene.name = "GroundSlam_Shards"
    c = L.coll("GroundSlam_Fractures")

    top_mat = L.M("Slam_Basalt", "#38323B", rough=0.65, metallic=0.1, bump=0.2)
    crack_mat = L.mat("Slam_EmberCore", "#FF7138", rough=0.4, emis="#FF5E2B", emis_str=3.5)

    # Build a low-poly irregular octagonal impact slab (~3.6m diameter, 0.28m thick).
    bm = bmesh.new()
    sides = 12
    radius = 1.8
    thickness = 0.28
    rnd = random.Random(777)

    # Top & bottom rings + center vertex so radial fractures have clean geometry.
    top_center = bm.verts.new((0.0, 0.0, thickness * 0.55))
    bot_center = bm.verts.new((0.0, 0.0, 0.0))
    top_ring = []
    bot_ring = []
    for i in range(sides):
        a = L.TAU * i / sides
        r = radius * rnd.uniform(0.88, 1.12)
        z_top = thickness * rnd.uniform(0.85, 1.15)
        top_ring.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, z_top)))
        bot_ring.append(bm.verts.new((math.cos(a) * r * 0.94, math.sin(a) * r * 0.94, 0.0)))

    for i in range(sides):
        i2 = (i + 1) % sides
        bm.faces.new((top_center, top_ring[i], top_ring[i2]))
        bm.faces.new((bot_center, bot_ring[i2], bot_ring[i]))
        bm.faces.new((top_ring[i], bot_ring[i], bot_ring[i2], top_ring[i2]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    # Slice into 11 radial + concentric shards so they burst outward like an impact crater.
    chunks = [bm]
    # First cut a central hub ring using 5 radial planes through near-origin + 1 cross cut.
    pieces = [chunks[0]]
    target_shards = 11
    for step in range(target_shards - 1):
        pieces.sort(key=_bm_volume_proxy, reverse=True)
        src = pieces[0]
        mn, mx = _bm_bounds(src)
        center = _bm_centroid(src)
        if step < 5:
            # Radial vertical-ish fracture planes radiating from impact center.
            ang = L.TAU * step / 5.0 + rnd.uniform(-0.12, 0.12)
            no = Vector((math.cos(ang), math.sin(ang), rnd.uniform(-0.15, 0.15))).normalized()
            cut_co = Vector((rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15), thickness * 0.5))
        else:
            # Tangential / secondary chunking splits.
            ang = rnd.uniform(0, L.TAU)
            no = Vector((math.cos(ang), math.sin(ang), rnd.uniform(-0.2, 0.2))).normalized()
            cut_co = center + Vector((
                rnd.uniform(-0.12, 0.12) * (mx.x - mn.x),
                rnd.uniform(-0.12, 0.12) * (mx.y - mn.y),
                0.0,
            ))
        a = _bisect_bmesh(src, cut_co, no, keep_outer=True, cap_mat_idx=1)
        b = _bisect_bmesh(src, cut_co, no, keep_outer=False, cap_mat_idx=1)
        if len(a.faces) >= 4 and len(b.faces) >= 4:
            pieces.pop(0)
            src.free()
            pieces.append(a)
            pieces.append(b)
        else:
            a.free()
            b.free()

    objs = _build_shard_objects(pieces, "GroundSlam", [top_mat, crack_mat], c, target_tris=MAX_FRACTURE_TRIS)
    bpy.context.view_layer.update()
    tris = L.evaluated_tris(objs)
    out_path = os.path.join(FRAC_DIR, "GroundSlam_Shards.glb")
    L.export_glb(out_path, objs=objs)
    print(f"FRACTURE GroundSlam: shards={len(objs)} tris={tris} -> {out_path}")
    return {"name": "GroundSlam_Shards", "shards": len(objs), "tris": tris, "path": out_path}


def main():
    results = []
    for kind in EGG_KINDS:
        results.append(fracture_egg(kind))
    results.append(build_ground_slam_shards())
    for r in results:
        if not (8 <= r["shards"] <= 12):
            raise RuntimeError(f"{r['name']} shard count {r['shards']} outside 8-12!")
        if r["tris"] >= 1500:
            raise RuntimeError(f"{r['name']} tri count {r['tris']} exceeds 1500!")
    print("ALL FRACTURES COMPLETE:", len(results), "files")


if __name__ == "__main__":
    main()
