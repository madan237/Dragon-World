"""Build a Roblox-compatible skeletal rig and 4 animations for a dragon template.

Adds a clean hierarchical Armature:
  Root
    Spine -> Neck -> Head -> Jaw
          -> LeftWing -> LeftWingTip
          -> RightWing -> RightWingTip
          -> Tail -> TailTip
    FrontLeftLeg -> FrontLeftLowerLeg
    FrontRightLeg -> FrontRightLowerLeg
    BackLeftLeg -> BackLeftLowerLeg
    BackRightLeg -> BackRightLowerLeg

Assigns clean semantic + spatial vertex weights (max 4 influences, normalized
to 1.0), enforces <10,000 tris, and authors 4 actions:
  - PatrolWalk (looped)
  - AlertRoar (one-shot)
  - LungeAttack (one-shot)
  - RideGlide (looped)

Usage:
  /opt/homebrew/bin/blender --background --factory-startup --python assets/blender/scripts/build_skeletal_rig.py
  /opt/homebrew/bin/blender --background --factory-startup --python assets/blender/scripts/build_skeletal_rig.py -- --source assets/blender/source/Mossmaw.blend --out assets/blender/exports/rigged/Mossmaw_Rigged.glb
"""
import argparse
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)
import dk_lib as L  # noqa: E402

RIGGED_DIR = os.path.join(L.EXP, "rigged")
os.makedirs(RIGGED_DIR, exist_ok=True)

MAX_RIGGED_TRIS = 9500


def _parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser(description="Rig a dragon template for Roblox.")
    p.add_argument("--source", default=os.path.join(L.SRC, "Mossmaw.blend"))
    p.add_argument("--out", default=None)
    return p.parse_args(argv)


def _world_bounds(objs):
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            for i in range(3):
                mn[i] = min(mn[i], w[i])
                mx[i] = max(mx[i], w[i])
    return mn, mx


def _center_of_objs(objs):
    mn, mx = _world_bounds(objs)
    if mn.x > 1e8:
        return Vector((0, 0, 0)), mn, mx
    return (mn + mx) * 0.5, mn, mx


def _classify_object(name):
    """Map procedural dragon part names to semantic anatomical regions."""
    n = name.lower()
    if "_jaw" in n or "_mouth" in n or "throatglow" in n:
        return "Jaw"
    if "_head" in n or "ramhorn" in n or "halo" in n or "crown" in n or "antler" in n:
        return "Head"
    if "_neck" in n or "mane" in n or "collar" in n:
        return "Neck"
    if "wing" in n or "fina" in n or "finb" in n or "finweb" in n:
        if "l_" in n or n.endswith("l") or "wingl" in n or "wingal" in n or "wingbl" in n or "wingcl" in n or "-1" in n:
            return "LeftWing"
        if "r_" in n or n.endswith("r") or "wingr" in n or "wingar" in n or "wingbr" in n or "wingcr" in n or "a1" in n or "b1" in n or "web1" in n:
            return "RightWing"
    if "tail" in n:
        return "Tail"
    if "legfl" in n or "bandfl" in n or "cufffl" in n:
        return "FrontLeftLeg"
    if "legfr" in n or "bandfr" in n or "cufffr" in n:
        return "FrontRightLeg"
    if "legbl" in n or "bandbl" in n or "cuffbl" in n:
        return "BackLeftLeg"
    if "legbr" in n or "bandbr" in n or "cuffbr" in n:
        return "BackRightLeg"
    return "Spine"


def _bake_world_transforms_and_ground(mesh_objs):
    """Unparent, apply world transforms so scale=(1,1,1), and ground min.z=0."""
    bpy.context.view_layer.update()
    # Preserve world matrix while clearing parent hierarchy.
    for o in mesh_objs:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw

    # Remove empty objects from old rig/hierarchy.
    for o in list(bpy.data.objects):
        if o.type == "EMPTY":
            bpy.data.objects.remove(o, do_unlink=True)

    # Ensure single-user mesh data so modifiers and transform_apply never fail.
    for o in mesh_objs:
        if o.data and o.data.users > 1:
            o.data = o.data.copy()

    # Bake modifiers & transforms.
    bpy.ops.object.select_all(action="DESELECT")
    for o in mesh_objs:
        o.select_set(True)
    if mesh_objs:
        bpy.context.view_layer.objects.active = mesh_objs[0]
        bpy.ops.object.convert(target="MESH")
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Center X at 0 and ground min Z at 0.
    mn, mx = _world_bounds(mesh_objs)
    cx = (mn.x + mx.x) * 0.5
    cy = (mn.y + mx.y) * 0.5
    shift = Vector((-cx, -cy, -mn.z))
    for o in mesh_objs:
        o.location += shift
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    bpy.context.view_layer.update()


def _decimate_if_needed(mesh_objs, max_tris=MAX_RIGGED_TRIS):
    """Collapse-decimate large sub-meshes before skinning if over max_tris."""
    cur = L.evaluated_tris(mesh_objs)
    if cur <= max_tris:
        return cur
    ratio = max(0.20, (max_tris * 0.88) / cur)
    for o in mesh_objs:
        tris = sum(max(1, len(p.vertices) - 2) for p in o.data.polygons)
        if tris > 48:
            md = o.modifiers.new("PreRigDecimate", "DECIMATE")
            md.decimate_type = "COLLAPSE"
            md.ratio = ratio
            bpy.ops.object.select_all(action="DESELECT")
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier="PreRigDecimate")
    bpy.context.view_layer.update()
    return L.evaluated_tris(mesh_objs)


def _compute_skeleton_joints(mesh_objs):
    """Infer anatomical bone head/tail joints from semantic mesh groups."""
    groups = {}
    for o in mesh_objs:
        groups.setdefault(_classify_object(o.name), []).append(o)

    all_c, all_mn, all_mx = _center_of_objs(mesh_objs)

    def grp_bounds(key, fallback_min, fallback_max):
        objs = groups.get(key, [])
        if not objs:
            return (fallback_min + fallback_max) * 0.5, fallback_min, fallback_max
        return _center_of_objs(objs)

    sp_c, sp_mn, sp_mx = grp_bounds("Spine", all_mn, all_mx)
    nk_c, nk_mn, nk_mx = grp_bounds("Neck", sp_c, sp_mx)
    hd_c, hd_mn, hd_mx = grp_bounds("Head", nk_c, all_mx)
    jw_c, jw_mn, jw_mx = grp_bounds("Jaw", hd_mn, hd_c)
    tl_c, tl_mn, tl_mx = grp_bounds("Tail", all_mn, sp_c)

    # Spine runs from hips (back) to chest (front, +Y).
    spine_head = Vector((0.0, sp_mn.y * 0.65, sp_c.z * 0.92))
    spine_tail = Vector((0.0, sp_mx.y * 0.65, nk_mn.z * 0.92 if nk_mn.z > 0 else sp_c.z * 1.1))
    if (spine_tail - spine_head).length < 0.2:
        spine_tail = spine_head + Vector((0.0, 0.8, 0.2))

    neck_head = spine_tail.copy()
    neck_tail = Vector((0.0, hd_mn.y + (hd_mx.y - hd_mn.y) * 0.25, hd_c.z))
    if (neck_tail - neck_head).length < 0.15:
        neck_tail = neck_head + Vector((0.0, 0.3, 0.5))

    head_head = neck_tail.copy()
    head_tail = Vector((0.0, hd_mx.y, hd_c.z))
    if (head_tail - head_head).length < 0.15:
        head_tail = head_head + Vector((0.0, 0.5, 0.0))

    jaw_head = Vector((0.0, jw_mn.y + (jw_mx.y - jw_mn.y) * 0.1, jw_c.z + 0.04))
    jaw_tail = Vector((0.0, jw_mx.y, jw_c.z - 0.02))
    if (jaw_tail - jaw_head).length < 0.1:
        jaw_tail = jaw_head + Vector((0.0, 0.35, -0.05))

    # Wings (Left = -X, Right = +X in Blender dragon scripts).
    def wing_joints(key, side_sign):
        wc, wmn, wmx = grp_bounds(
            key,
            Vector((side_sign * 0.6, sp_c.y, sp_c.z)),
            Vector((side_sign * 3.0, sp_c.y, sp_c.z + 1.0)),
        )
        inner_x = wmx.x if side_sign < 0 else wmn.x
        outer_x = wmn.x if side_sign < 0 else wmx.x
        if abs(outer_x - inner_x) < 0.3:
            inner_x = side_sign * 0.6
            outer_x = side_sign * 2.8
        sh = Vector((inner_x * 0.9, sp_c.y + 0.2, sp_mx.z * 0.88))
        tip = Vector((outer_x, wc.y, wmx.z * 0.88))
        mid = sh.lerp(tip, 0.45) + Vector((0.0, 0.0, 0.15))
        return sh, mid, tip

    lw_sh, lw_mid, lw_tip = wing_joints("LeftWing", -1.0)
    rw_sh, rw_mid, rw_tip = wing_joints("RightWing", 1.0)

    # Tail extends along -Y.
    tail_base = Vector((0.0, sp_mn.y * 0.85, sp_c.z * 0.95))
    tail_end = Vector((tl_c.x, tl_mn.y, tl_c.z))
    if (tail_end - tail_base).length < 0.2:
        tail_end = tail_base + Vector((0.0, -1.5, -0.2))
    tail_mid = tail_base.lerp(tail_end, 0.5)

    # Legs (4 limbs).
    def leg_joints(key, sx, sy):
        lc, lmn, lmx = grp_bounds(
            key,
            Vector((sx * 0.7, sy, 0.0)),
            Vector((sx * 1.1, sy + 0.3, sp_c.z)),
        )
        hip = Vector((lc.x, lc.y, lmx.z * 0.92))
        paw = Vector((lc.x, lc.y + 0.08, max(0.05, lmn.z + 0.05)))
        knee = hip.lerp(paw, 0.50) + Vector((0.0, 0.12 if sy > 0 else -0.12, 0.0))
        return hip, knee, paw

    fl_hip, fl_knee, fl_paw = leg_joints("FrontLeftLeg", -1.0, sp_mx.y * 0.55)
    fr_hip, fr_knee, fr_paw = leg_joints("FrontRightLeg", 1.0, sp_mx.y * 0.55)
    bl_hip, bl_knee, bl_paw = leg_joints("BackLeftLeg", -1.0, sp_mn.y * 0.75)
    br_hip, br_knee, br_paw = leg_joints("BackRightLeg", 1.0, sp_mn.y * 0.75)

    return {
        "Root": (Vector((0.0, 0.0, 0.0)), Vector((0.0, 0.0, 0.55)), None),
        "Spine": (spine_head, spine_tail, "Root"),
        "Neck": (neck_head, neck_tail, "Spine"),
        "Head": (head_head, head_tail, "Neck"),
        "Jaw": (jaw_head, jaw_tail, "Head"),
        "LeftWing": (lw_sh, lw_mid, "Spine"),
        "LeftWingTip": (lw_mid, lw_tip, "LeftWing"),
        "RightWing": (rw_sh, rw_mid, "Spine"),
        "RightWingTip": (rw_mid, rw_tip, "RightWing"),
        "Tail": (tail_base, tail_mid, "Spine"),
        "TailTip": (tail_mid, tail_end, "Tail"),
        "FrontLeftLeg": (fl_hip, fl_knee, "Root"),
        "FrontLeftLowerLeg": (fl_knee, fl_paw, "FrontLeftLeg"),
        "FrontRightLeg": (fr_hip, fr_knee, "Root"),
        "FrontRightLowerLeg": (fr_knee, fr_paw, "FrontRightLeg"),
        "BackLeftLeg": (bl_hip, bl_knee, "Root"),
        "BackLeftLowerLeg": (bl_knee, bl_paw, "BackLeftLeg"),
        "BackRightLeg": (br_hip, br_knee, "Root"),
        "BackRightLowerLeg": (br_knee, br_paw, "BackRightLeg"),
    }


def _create_armature(name, joints):
    arm_data = bpy.data.armatures.new(name)
    arm_obj = bpy.data.objects.new(name, arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.object.mode_set(mode="EDIT")
    ebones = arm_data.edit_bones
    created = {}
    for bname, (head, tail, parent_name) in joints.items():
        b = ebones.new(bname)
        b.head = head
        b.tail = tail if (tail - head).length > 0.02 else head + Vector((0, 0.2, 0))
        b.use_deform = True
        if parent_name and parent_name in created:
            b.parent = created[parent_name]
            # Connect chain children cleanly where appropriate.
            if bname in ("Neck", "Head", "LeftWingTip", "RightWingTip", "TailTip",
                         "FrontLeftLowerLeg", "FrontRightLowerLeg",
                         "BackLeftLowerLeg", "BackRightLowerLeg"):
                b.use_connect = True
        created[bname] = b
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def _project_t(pt, a, b):
    ab = b - a
    d2 = ab.length_squared
    if d2 < 1e-9:
        return 0.0
    return max(0.0, min(1.0, (pt - a).dot(ab) / d2))


def _assign_weights_per_part(mesh_objs, joints):
    """Assign smooth, guaranteed-normalized semantic vertex weights before joining."""
    all_bone_names = list(joints.keys())

    lw_a, lw_mid, _ = joints["LeftWing"]
    _, lw_tip, _ = joints["LeftWingTip"]
    rw_a, rw_mid, _ = joints["RightWing"]
    _, rw_tip, _ = joints["RightWingTip"]
    tl_a, tl_mid, _ = joints["Tail"]
    _, tl_tip, _ = joints["TailTip"]
    sp_a, sp_b, _ = joints["Spine"]
    nk_a, nk_b, _ = joints["Neck"]

    leg_knees = {
        "FrontLeftLeg": joints["FrontLeftLeg"][1].z,
        "FrontRightLeg": joints["FrontRightLeg"][1].z,
        "BackLeftLeg": joints["BackLeftLeg"][1].z,
        "BackRightLeg": joints["BackRightLeg"][1].z,
    }
    leg_lower = {
        "FrontLeftLeg": "FrontLeftLowerLeg",
        "FrontRightLeg": "FrontRightLowerLeg",
        "BackLeftLeg": "BackLeftLowerLeg",
        "BackRightLeg": "BackRightLowerLeg",
    }

    for o in mesh_objs:
        region = _classify_object(o.name)
        for bname in all_bone_names:
            if bname not in o.vertex_groups:
                o.vertex_groups.new(name=bname)

        for v in o.data.vertices:
            co = o.matrix_world @ v.co
            weights = {}

            if region == "Jaw":
                weights["Jaw"] = 1.0
            elif region == "Head":
                # Lower teeth/chin below jaw hinge can follow Head unless clearly Jaw.
                weights["Head"] = 1.0
            elif region == "Neck":
                t = _project_t(co, nk_a, nk_b)
                if t < 0.25:
                    w_neck = 0.5 + t * 2.0
                    weights["Neck"] = w_neck
                    weights["Spine"] = 1.0 - w_neck
                else:
                    weights["Neck"] = 1.0
            elif region == "LeftWing":
                t = _project_t(co, lw_a, lw_tip)
                if t < 0.15:
                    weights["LeftWing"] = 0.75
                    weights["Spine"] = 0.25
                elif t < 0.55:
                    w_tip = max(0.0, (t - 0.35) / 0.20)
                    weights["LeftWing"] = 1.0 - w_tip
                    if w_tip > 0.0:
                        weights["LeftWingTip"] = w_tip
                else:
                    weights["LeftWingTip"] = 1.0
            elif region == "RightWing":
                t = _project_t(co, rw_a, rw_tip)
                if t < 0.15:
                    weights["RightWing"] = 0.75
                    weights["Spine"] = 0.25
                elif t < 0.55:
                    w_tip = max(0.0, (t - 0.35) / 0.20)
                    weights["RightWing"] = 1.0 - w_tip
                    if w_tip > 0.0:
                        weights["RightWingTip"] = w_tip
                else:
                    weights["RightWingTip"] = 1.0
            elif region == "Tail":
                t = _project_t(co, tl_a, tl_tip)
                if t < 0.20:
                    w_tail = 0.6 + t * 2.0
                    weights["Tail"] = w_tail
                    weights["Spine"] = 1.0 - w_tail
                elif t < 0.60:
                    w_tip = max(0.0, (t - 0.40) / 0.20)
                    weights["Tail"] = 1.0 - w_tip
                    if w_tip > 0.0:
                        weights["TailTip"] = w_tip
                else:
                    weights["TailTip"] = 1.0
            elif region in leg_knees:
                kz = leg_knees[region]
                low = leg_lower[region]
                if co.z > kz + 0.12:
                    weights[region] = 1.0
                elif co.z < kz - 0.12:
                    weights[low] = 1.0
                else:
                    f = (kz + 0.12 - co.z) / 0.24
                    weights[region] = max(0.0, 1.0 - f)
                    weights[low] = min(1.0, f)
            else:
                # Spine & torso attachments.
                t = _project_t(co, sp_a, sp_b)
                if t > 0.92:
                    weights["Spine"] = 0.85
                    weights["Neck"] = 0.15
                elif t < 0.05:
                    weights["Spine"] = 0.85
                    weights["Tail"] = 0.15
                else:
                    weights["Spine"] = 1.0

            total = sum(weights.values()) or 1.0
            for bname, w in weights.items():
                if w > 1e-4:
                    o.vertex_groups[bname].add([v.index], w / total, "REPLACE")


def _world_rot_to_pose_quat(arm_obj, bone_name, world_euler_xyz):
    """Convert a desired world-space XYZ rotation into bone-local pose quaternion."""
    bone = arm_obj.data.bones[bone_name]
    rest_3x3 = bone.matrix_local.to_3x3()
    r_world = Euler(world_euler_xyz, "XYZ").to_matrix()
    r_local = rest_3x3.inverted() @ r_world @ rest_3x3
    return r_local.to_quaternion()


def _set_pose(arm_obj, frame, rot_map=None, loc_map=None):
    rot_map = rot_map or {}
    loc_map = loc_map or {}
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        if pb.name in rot_map:
            pb.rotation_quaternion = _world_rot_to_pose_quat(arm_obj, pb.name, rot_map[pb.name])
        else:
            pb.rotation_quaternion = Quaternion((1, 0, 0, 0))
        if pb.name in loc_map:
            rest_3x3 = pb.bone.matrix_local.to_3x3()
            pb.location = rest_3x3.inverted() @ Vector(loc_map[pb.name])
        else:
            pb.location = Vector((0.0, 0.0, 0.0))
        pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
        if pb.name in loc_map or pb.name in ("Root", "Spine"):
            pb.keyframe_insert(data_path="location", frame=frame)


def _iter_action_fcurves(act):
    """Yield F-Curves across both Blender 4.x legacy and Blender 5.x slotted actions."""
    if hasattr(act, "fcurves"):
        for fc in act.fcurves:
            yield fc
    if hasattr(act, "layers"):
        for layer in act.layers:
            for strip in getattr(layer, "strips", []):
                if hasattr(strip, "channelbags"):
                    for cb in strip.channelbags:
                        for fc in getattr(cb, "fcurves", []):
                            yield fc


def _author_actions(arm_obj):
    """Create PatrolWalk, AlertRoar, LungeAttack, and RideGlide actions + NLA tracks."""
    if not arm_obj.animation_data:
        arm_obj.animation_data_create()

    actions = []
    rad = math.radians

    def start_action(name, frame_end):
        act = bpy.data.actions.new(name=name)
        act.use_fake_user = True
        arm_obj.animation_data.action = act
        bpy.context.scene.frame_start = 1
        bpy.context.scene.frame_end = frame_end
        return act

    # 1. PatrolWalk (looped, 48 frames @ 30fps)
    act_walk = start_action("PatrolWalk", 48)
    for f, phase in ((1, 0.0), (13, math.pi * 0.5), (25, math.pi),
                     (37, math.pi * 1.5), (49, math.pi * 2.0)):
        s = math.sin(phase)
        c = math.cos(phase)
        bob = 0.06 * abs(math.sin(phase))
        _set_pose(
            arm_obj, f,
            rot_map={
                "Spine": (rad(2.0 * c), rad(2.5 * s), rad(3.0 * s)),
                "Neck": (rad(-4.0 * c), 0.0, rad(-4.0 * s)),
                "Head": (rad(3.0 * c), 0.0, rad(-2.0 * s)),
                "Jaw": (rad(-4.0), 0.0, 0.0),
                "LeftWing": (0.0, rad(-6.0 + 4.0 * c), 0.0),
                "RightWing": (0.0, rad(6.0 - 4.0 * c), 0.0),
                "Tail": (rad(4.0 * c), 0.0, rad(-10.0 * s)),
                "TailTip": (rad(3.0 * s), 0.0, rad(-14.0 * s)),
                "FrontLeftLeg": (rad(22.0 * s), 0.0, 0.0),
                "FrontLeftLowerLeg": (rad(max(0.0, -24.0 * c)), 0.0, 0.0),
                "BackRightLeg": (rad(20.0 * s), 0.0, 0.0),
                "BackRightLowerLeg": (rad(max(0.0, -20.0 * c)), 0.0, 0.0),
                "FrontRightLeg": (rad(-22.0 * s), 0.0, 0.0),
                "FrontRightLowerLeg": (rad(max(0.0, 24.0 * c)), 0.0, 0.0),
                "BackLeftLeg": (rad(-20.0 * s), 0.0, 0.0),
                "BackLeftLowerLeg": (rad(max(0.0, 20.0 * c)), 0.0, 0.0),
            },
            loc_map={"Spine": (0.0, 0.0, bob)},
        )
    actions.append(("PatrolWalk", act_walk, True, 48))

    # 2. AlertRoar (one-shot, 45 frames @ 30fps)
    act_roar = start_action("AlertRoar", 45)
    _set_pose(arm_obj, 1, rot_map={})
    _set_pose(
        arm_obj, 10,
        rot_map={
            "Spine": (rad(-8.0), 0.0, 0.0),
            "Neck": (rad(-14.0), 0.0, 0.0),
            "Head": (rad(10.0), 0.0, 0.0),
            "Jaw": (rad(-5.0), 0.0, 0.0),
            "LeftWing": (0.0, rad(14.0), rad(-10.0)),
            "RightWing": (0.0, rad(-14.0), rad(10.0)),
            "Tail": (rad(-8.0), 0.0, 0.0),
        },
        loc_map={"Spine": (0.0, -0.08, -0.08)},
    )
    _set_pose(
        arm_obj, 20,
        rot_map={
            "Spine": (rad(18.0), 0.0, 0.0),
            "Neck": (rad(24.0), 0.0, rad(4.0)),
            "Head": (rad(22.0), 0.0, rad(-4.0)),
            "Jaw": (rad(-38.0), 0.0, 0.0),
            "LeftWing": (rad(8.0), rad(-34.0), rad(14.0)),
            "LeftWingTip": (0.0, rad(-16.0), 0.0),
            "RightWing": (rad(8.0), rad(34.0), rad(-14.0)),
            "RightWingTip": (0.0, rad(16.0), 0.0),
            "Tail": (rad(10.0), 0.0, rad(12.0)),
            "TailTip": (rad(8.0), 0.0, rad(15.0)),
            "FrontLeftLeg": (rad(18.0), 0.0, 0.0),
            "FrontRightLeg": (rad(18.0), 0.0, 0.0),
        },
        loc_map={"Spine": (0.0, -0.05, 0.22)},
    )
    _set_pose(
        arm_obj, 31,
        rot_map={
            "Spine": (rad(14.0), 0.0, 0.0),
            "Neck": (rad(18.0), 0.0, rad(-5.0)),
            "Head": (rad(18.0), 0.0, rad(5.0)),
            "Jaw": (rad(-34.0), 0.0, 0.0),
            "LeftWing": (rad(4.0), rad(-26.0), rad(10.0)),
            "RightWing": (rad(4.0), rad(26.0), rad(-10.0)),
            "Tail": (rad(6.0), 0.0, rad(-12.0)),
        },
        loc_map={"Spine": (0.0, -0.04, 0.16)},
    )
    _set_pose(arm_obj, 45, rot_map={})
    actions.append(("AlertRoar", act_roar, False, 45))

    # 3. LungeAttack (one-shot, 36 frames @ 30fps)
    act_lunge = start_action("LungeAttack", 36)
    _set_pose(arm_obj, 1, rot_map={})
    _set_pose(
        arm_obj, 9,
        rot_map={
            "Spine": (rad(-12.0), 0.0, 0.0),
            "Neck": (rad(-16.0), 0.0, 0.0),
            "Head": (rad(12.0), 0.0, 0.0),
            "Jaw": (rad(-10.0), 0.0, 0.0),
            "LeftWing": (0.0, rad(20.0), rad(-15.0)),
            "RightWing": (0.0, rad(-20.0), rad(15.0)),
            "FrontLeftLeg": (rad(-24.0), 0.0, 0.0),
            "FrontLeftLowerLeg": (rad(28.0), 0.0, 0.0),
            "FrontRightLeg": (rad(-24.0), 0.0, 0.0),
            "FrontRightLowerLeg": (rad(28.0), 0.0, 0.0),
            "BackLeftLeg": (rad(22.0), 0.0, 0.0),
            "BackRightLeg": (rad(22.0), 0.0, 0.0),
        },
        loc_map={"Spine": (0.0, -0.28, -0.14)},
    )
    _set_pose(
        arm_obj, 18,
        rot_map={
            "Spine": (rad(8.0), 0.0, 0.0),
            "Neck": (rad(-12.0), 0.0, 0.0),
            "Head": (rad(-8.0), 0.0, 0.0),
            "Jaw": (rad(-36.0), 0.0, 0.0),
            "LeftWing": (rad(-8.0), rad(-28.0), rad(12.0)),
            "RightWing": (rad(-8.0), rad(28.0), rad(-12.0)),
            "Tail": (rad(12.0), 0.0, 0.0),
            "FrontLeftLeg": (rad(38.0), 0.0, 0.0),
            "FrontRightLeg": (rad(38.0), 0.0, 0.0),
            "BackLeftLeg": (rad(-28.0), 0.0, 0.0),
            "BackRightLeg": (rad(-28.0), 0.0, 0.0),
        },
        loc_map={"Root": (0.0, 0.65, 0.18), "Spine": (0.0, 0.15, 0.05)},
    )
    _set_pose(
        arm_obj, 23,
        rot_map={
            "Spine": (rad(4.0), 0.0, 0.0),
            "Neck": (rad(-6.0), 0.0, 0.0),
            "Head": (rad(2.0), 0.0, 0.0),
            "Jaw": (rad(0.0), 0.0, 0.0),
            "LeftWing": (0.0, rad(-12.0), 0.0),
            "RightWing": (0.0, rad(12.0), 0.0),
        },
        loc_map={"Root": (0.0, 0.35, 0.05)},
    )
    _set_pose(arm_obj, 36, rot_map={}, loc_map={"Root": (0.0, 0.0, 0.0)})
    actions.append(("LungeAttack", act_lunge, False, 36))

    # 4. RideGlide (looped, 60 frames @ 30fps)
    act_glide = start_action("RideGlide", 60)
    for f, phase in ((1, 0.0), (16, math.pi * 0.5), (31, math.pi),
                     (46, math.pi * 1.5), (61, math.pi * 2.0)):
        s = math.sin(phase)
        c = math.cos(phase)
        _set_pose(
            arm_obj, f,
            rot_map={
                "Spine": (rad(-4.0 + 3.0 * c), rad(4.0 * s), 0.0),
                "Neck": (rad(-8.0 - 2.0 * c), 0.0, 0.0),
                "Head": (rad(8.0 + 2.0 * c), 0.0, 0.0),
                "Jaw": (rad(-4.0), 0.0, 0.0),
                "LeftWing": (0.0, rad(-18.0 + 22.0 * s), rad(-4.0)),
                "LeftWingTip": (0.0, rad(-8.0 + 18.0 * c), 0.0),
                "RightWing": (0.0, rad(18.0 - 22.0 * s), rad(4.0)),
                "RightWingTip": (0.0, rad(8.0 - 18.0 * c), 0.0),
                "Tail": (rad(-6.0 + 4.0 * c), 0.0, rad(8.0 * s)),
                "TailTip": (rad(-4.0 + 6.0 * s), 0.0, rad(12.0 * c)),
                "FrontLeftLeg": (rad(-42.0), 0.0, 0.0),
                "FrontLeftLowerLeg": (rad(52.0), 0.0, 0.0),
                "FrontRightLeg": (rad(-42.0), 0.0, 0.0),
                "FrontRightLowerLeg": (rad(52.0), 0.0, 0.0),
                "BackLeftLeg": (rad(-48.0), 0.0, 0.0),
                "BackLeftLowerLeg": (rad(40.0), 0.0, 0.0),
                "BackRightLeg": (rad(-48.0), 0.0, 0.0),
                "BackRightLowerLeg": (rad(40.0), 0.0, 0.0),
            },
            loc_map={"Spine": (0.0, 0.0, 0.25 + 0.14 * c)},
        )
    actions.append(("RideGlide", act_glide, True, 60))

    # Set smooth interpolation & push all 4 actions to NLA tracks for glTF export.
    for _, act, looped, _ in actions:
        for fc in _iter_action_fcurves(act):
            for kp in fc.keyframe_points:
                kp.interpolation = "BEZIER"
        trk = arm_obj.animation_data.nla_tracks.new()
        trk.name = act.name
        strip = trk.strips.new(act.name, 1, act)
        strip.name = act.name
        trk.mute = False

    arm_obj.animation_data.action = act_walk
    bpy.context.scene.frame_set(1)
    return actions


def _export_rigged_glb(path, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        if o and o.name in bpy.data.objects:
            o.select_set(True)
    props = set(bpy.ops.export_scene.gltf.get_rna_type().properties.keys())
    kwargs = dict(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_animations=True,
        export_cameras=False,
        export_lights=False,
        export_materials="EXPORT",
        export_extras=False,
    )
    if "export_animation_mode" in props:
        kwargs["export_animation_mode"] = "ACTIONS"
    if "export_skins" in props:
        kwargs["export_skins"] = True
    if "export_def_bones" in props:
        kwargs["export_def_bones"] = False
    if "export_force_sampling" in props:
        kwargs["export_force_sampling"] = True
    bpy.ops.export_scene.gltf(**kwargs)
    print("EXPORTED RIGGED", path)


def main():
    args = _parse_args()
    src_path = os.path.abspath(args.source)
    base_name = os.path.splitext(os.path.basename(src_path))[0]
    out_path = os.path.abspath(args.out) if args.out else os.path.join(RIGGED_DIR, f"{base_name}_Rigged.glb")

    bpy.ops.wm.open_mainfile(filepath=src_path)
    mesh_objs = [o for o in bpy.data.objects if o.type == "MESH"]
    if not mesh_objs:
        raise RuntimeError(f"No meshes found in {src_path}")

    _bake_world_transforms_and_ground(mesh_objs)
    tris_before = L.evaluated_tris(mesh_objs)
    tris_after = _decimate_if_needed(mesh_objs, MAX_RIGGED_TRIS)

    joints = _compute_skeleton_joints(mesh_objs)
    _assign_weights_per_part(mesh_objs, joints)

    # Join all weighted sub-meshes into one clean Roblox-ready skinned mesh.
    skinned_mesh = L.join_objs(mesh_objs, f"{base_name}_Skinned")
    bpy.ops.object.select_all(action="DESELECT")
    skinned_mesh.select_set(True)
    bpy.context.view_layer.objects.active = skinned_mesh
    try:
        bpy.ops.object.vertex_group_limit_total(limit=4)
        bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    except Exception:
        pass

    arm_obj = _create_armature(f"{base_name}_Armature", joints)
    skinned_mesh.parent = arm_obj
    mod = skinned_mesh.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True

    actions = _author_actions(arm_obj)
    bpy.context.view_layer.update()

    _export_rigged_glb(out_path, [arm_obj, skinned_mesh])
    print(
        f"RIGGED {base_name}: tris={tris_after} (raw {tris_before}) "
        f"bones={len(arm_obj.data.bones)} actions={[a[0] for a in actions]} -> {out_path}"
    )


if __name__ == "__main__":
    main()
