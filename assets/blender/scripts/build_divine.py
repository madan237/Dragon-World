"""Build the four Divine dragons: Aetherion, Nyxara, Verdanthea, Pyraxis."""
import bpy
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dk_lib as L
from mathutils import Vector, Euler

PI = math.pi


# ---------------------------------------------------------------------------
# shared wing builders
# ---------------------------------------------------------------------------
def wing(name, side, shoulder, elbow, wrist, tips, bone_mat, membrane_mat,
         edge_mat, c, parent, sag=0.24, glow_edges=True, bone_r=0.10,
         fingers=True):
    s = side
    sh = Vector((shoulder[0] * s, shoulder[1], shoulder[2]))
    el = Vector((elbow[0] * s, elbow[1], elbow[2]))
    wr = Vector((wrist[0] * s, wrist[1], wrist[2]))
    tp = [Vector((t[0] * s, t[1], t[2])) for t in tips]
    bones = []
    arm_mid1 = sh.lerp(el, .5) + Vector((0, 0, .10))
    arm_mid2 = el.lerp(wr, .5) + Vector((0, 0, -.04))
    bones.append(L.tube(f"{name}_Arm", [sh, arm_mid1, el, arm_mid2, wr],
                        [bone_r * 1.7, bone_r * 1.25, bone_r * 1.05,
                         bone_r * .82, bone_r * .62], bone_mat, c, parent, sides=9))
    bones.append(L.sphere(f"{name}_Shoulder", tuple(sh), bone_r * 1.7, bone_mat, c, parent,
                          seg=12, ring=6))
    bones.append(L.sphere(f"{name}_Wrist", tuple(wr), bone_r * 1.25, bone_mat, c, parent,
                          seg=12, ring=6))
    if fingers:
        for i, t in enumerate(tp):
            mid = wr.lerp(t, .55) + Vector((0, 0, .06 * (1 - i * .2)))
            bones.append(L.tube(f"{name}_Finger{i}", [wr, mid, t],
                                [bone_r * .62, bone_r * .38, bone_r * .10], bone_mat,
                                c, parent, sides=7))
    joined = L.join_objs(bones, f"{name}_Bones")
    parts = [joined]
    parts.append(L.membrane(f"{name}_Membrane", tuple(wr), [tuple(t) for t in tp],
                            membrane_mat, c, parent, sag=sag, billow=0.20,
                            U=7, V=4, thickness=0.028))
    # propatagium: fills the inner arm triangle and gives the wing a solid silhouette
    parts.append(L.membrane(f"{name}_Inner", tuple(sh), [tuple(el), tuple(wr), tuple(tp[0])],
                            membrane_mat, c, parent, sag=0.10, billow=0.10,
                            U=6, V=3, thickness=0.024))
    if glow_edges:
        # luminous trailing edge between tips
        edges = []
        for i in range(len(tp) - 1):
            a, b = tp[i], tp[i + 1]
            pts = []
            for k in range(5):
                f = k / 4
                p = a.lerp(b, f)
                p = wr.lerp(p, 1.0 - sag * math.sin(PI * f))
                pts.append(tuple(p))
            edges.append(L.tube(f"{name}_Edge{i}", pts, 0.018, edge_mat, c, parent,
                                sides=5))
        L.join_objs(edges, f"{name}_Edge")
        parts.append(bpy.data.objects[f"{name}_Edge"])
    return parts


def feather_wing(name, side, shoulder, elbow, wrist, tips, bone_mat, membrane_mat,
                 feather_mat, accent_mat, c, parent, count=5):
    parts = wing(name, side, shoulder, elbow, wrist, tips, bone_mat, membrane_mat,
                 accent_mat, c, parent, sag=0.20, glow_edges=False, bone_r=0.09)
    s = side
    wr = Vector((wrist[0] * s, wrist[1], wrist[2]))
    tp = [Vector((t[0] * s, t[1], t[2])) for t in tips]
    f_main, f_acc = [], []
    for i in range(len(tp) - 1):
        a, b = tp[i], tp[i + 1]
        for k in range(count):
            t = (k + .5) / count
            edge = a.lerp(b, t)
            edge = wr.lerp(edge, 1.0 - 0.20 * math.sin(PI * t))
            inward = (wr - edge).normalized()
            down = Vector((0, 0, -1))
            tip = edge + inward * 0.46 + down * 0.10
            item = (tuple(edge), tuple(tip), 0.10 + 0.03 * math.sin(PI * t))
            (f_acc if (i + k) % 3 == 0 else f_main).append(item)
    if f_main:
        parts.append(L.feather_batch(f"{name}_Plumes", f_main, feather_mat, c, parent))
    if f_acc:
        parts.append(L.feather_batch(f"{name}_PlumesGold", f_acc, accent_mat, c, parent))
    # leading edge gold
    sh = Vector((shoulder[0] * s, shoulder[1], shoulder[2]))
    el = Vector((elbow[0] * s, elbow[1], elbow[2]))
    parts.append(L.tube(f"{name}_GoldEdge", [sh, el, wr], [0.045, 0.035, 0.02],
                        accent_mat, c, parent, sides=6))
    return parts


def feather_mane(name, center, radius, count, mats, c, parent, length=0.5,
                 tilt=-0.35, layers=2, scale=(1.0, 1.0)):
    parts = []
    buckets = {}
    for layer in range(layers):
        rr = radius * (1.0 + layer * 0.22)
        for i in range(count):
            a = L.TAU * i / count + layer * 0.18
            base = Vector((center[0] + math.cos(a) * rr * scale[0],
                           center[1] + math.sin(a) * rr * scale[1],
                           center[2] + layer * 0.04))
            d = Vector((math.cos(a) * .9, math.sin(a) * .9, tilt)).normalized()
            tip = base + d * (length * (1.0 - layer * .18))
            m = mats[(i + layer) % len(mats)]
            buckets.setdefault(m.name, (m, []))[1].append(
                (tuple(base), tuple(tip), 0.10 + 0.02 * layer))
    for mn, (m, items) in buckets.items():
        parts.append(L.feather_batch(f"{name}_{mn}", items, m, c, parent))
    return parts


# ---------------------------------------------------------------------------
# head builder
# ---------------------------------------------------------------------------
def build_head(name, loc, rot, cfg, c, parent):
    h = L.empty(name, (0, 0, 0), c, parent, size=0.4)
    B = cfg["body"]
    BL = cfg["belly"]
    AC = cfg["accent"]
    GL = cfg["glow"]
    HORN = cfg["horn"]
    parts = []

    cw, cl, ch = cfg.get("cranium", (.45, .5, .42))
    sl = cfg.get("snout_len", .5)
    sw = cfg.get("snout_w", .30)
    sz = cfg.get("snout_z", -.08)
    nz = cfg.get("nose_z", -.02)
    # Sculpted angular dragon skull lofted from occiput to chiseled muzzle
    skull_pts = [
        (0, -cl * 0.92, ch * 0.16),
        (0, -cl * 0.25, ch * 0.18),
        (0, cl * 0.35, ch * 0.06),
        (0, sl * 0.88, sz + 0.02),
        (0, sl * 1.48, nz - 0.02),
        (0, sl * 1.72, nz - 0.06),
    ]
    skull_rx = [cw * 0.72, cw * 1.06, cw * 0.90, sw * 0.96, sw * 0.66, sw * 0.34]
    skull_rz = [ch * 0.70, ch * 1.02, ch * 0.86, sw * 0.76, sw * 0.50, sw * 0.26]
    parts.append(L.dragon_body(f"{name}_Skull", skull_pts, skull_rx, skull_rz,
                               B, c, h, sides=12, ridge=0.22, keel=0.05))
    # Flared nostrils
    for sx in (-1, 1):
        parts.append(L.sphere(f"{name}_Nostril{'R' if sx > 0 else 'L'}",
                              (sx * sw * 0.44, sl * 1.38, nz + sw * 0.16),
                              (sw * 0.22, sw * 0.26, sw * 0.18), B, c, h, seg=8, ring=4))
    # Sculpted tapered lower jaw
    jz = cfg.get("jaw_z", -.30)
    jr = cfg.get("jaw_open", 0.10)
    jaw_pts = [
        (0, -cl * 0.15, jz + 0.06),
        (0, sl * 0.52, jz - 0.02),
        (0, sl * 1.25, jz - 0.06),
        (0, sl * 1.58, jz - 0.03),
    ]
    jaw = L.dragon_body(f"{name}_Jaw", jaw_pts,
                        [sw * 0.88, sw * 0.78, sw * 0.56, sw * 0.28],
                        [sw * 0.34, sw * 0.32, sw * 0.24, sw * 0.14],
                        BL, c, h, sides=10, ridge=0.04, keel=0.22)
    jaw.rotation_euler = Euler((jr, 0, 0))
    parts.append(jaw)
    # Recessed glowing/dark inner maw
    parts.append(L.sphere(f"{name}_Mouth", (0, sl * .85, jz + .12),
                          (sw * .64, sl * .52, sw * .18), cfg["mouth"], c, h,
                          seg=10, ring=5))
    # teeth
    for i in range(4):
        for sx in (-1, 1):
            ty = sl * (0.62 + i * 0.13)
            tx = sx * sw * (0.62 - i * 0.05)
            parts.append(L.cone(f"{name}_Tooth{i}{'R' if sx > 0 else 'L'}",
                                (tx, ty, jz + .12), 0.030, 0.004, 0.11,
                                cfg["tooth"], c, h, verts=6, rot=(PI, 0, 0)))
    # eyes
    ex = cfg.get("eye_x", cw * .62)
    ey = cfg.get("eye_y", .26)
    ez = cfg.get("eye_z", .10)
    er = cfg.get("eye_r", .095)
    for sx in (-1, 1):
        parts += L.eye(f"{name}_Eye{'R' if sx > 0 else 'L'}",
                       (sx * ex, ey, ez), er, GL, cfg["eye_white"], c, h,
                       slit=cfg.get("slit", False))
        # brow
        brow = L.sphere(f"{name}_Brow{'R' if sx > 0 else 'L'}",
                        (sx * (ex + .01), ey - .02, ez + er * 1.05),
                        (er * 1.5, er * 2.0, er * .55), B, c, h, seg=10, ring=5)
        brow.rotation_euler = Euler((0, sx * cfg.get("brow_y", .18),
                                     -sx * cfg.get("brow_z", .22)))
        parts.append(brow)
    # cheek plates / fins
    for sx in (-1, 1):
        if cfg.get("cheek_fin", True):
            lf = L.leaf(f"{name}_CheekFin{'R' if sx > 0 else 'L'}",
                        (sx * cw * .92, .04, -.02), cfg.get("cheek_len", .34),
                        cfg.get("cheek_w", .18), cfg.get("cheek_mat", AC), c, h,
                        rot=(0, sx * .25, sx * PI / 2))
            parts.append(lf)
    # horns
    for hi, horn in enumerate(cfg.get("horns", [])):
        for sx in (-1, 1):
            pts = [(sx * p[0], p[1], p[2]) for p in horn["pts"]]
            parts.append(L.tube(f"{name}_Horn{hi}{'R' if sx > 0 else 'L'}", pts,
                                horn["radii"], horn.get("mat", HORN), c, h, sides=8))
            parts.append(L.sphere(f"{name}_HornBase{hi}{'R' if sx > 0 else 'L'}",
                                  pts[0], horn["radii"][0] * 1.15,
                                  horn.get("mat", HORN), c, h, seg=10, ring=5))
    # nose horn
    if cfg.get("nose_horn", False):
        parts.append(L.cone(f"{name}_NoseHorn", (0, sl * 1.22, cfg.get("nose_z", 0) + .16),
                            .075, .005, .28, HORN, c, h, verts=8,
                            rot=(-.25, 0, 0)))
    # crest spikes along skull
    for i, sp in enumerate(cfg.get("crest", [])):
        parts.append(L.cone(f"{name}_Crest{i}", tuple(sp["loc"]), sp["r"], .004,
                            sp["h"], sp.get("mat", AC), c, h, verts=7,
                            rot=sp.get("rot", (0, 0, 0))))
    # forehead jewel
    if cfg.get("jewel", False):
        parts.append(L.crystal(f"{name}_Jewel", (0, sl * .48, ch * .85), .055, .17,
                               GL, c, h, rot=(PI / 2, 0, 0)))
    # whiskers
    if cfg.get("whiskers", False):
        for sx in (-1, 1):
            parts.append(L.tube(f"{name}_Whisker{'R' if sx > 0 else 'L'}",
                                [(sx * sw * .8, sl * 1.05, -.12),
                                 (sx * sw * 1.7, sl * 1.35, -.24),
                                 (sx * sw * 2.4, sl * 1.65, -.18)],
                                [0.018, 0.012, 0.004], HORN, c, h, sides=6))
    h.location = loc
    h.rotation_euler = Euler(rot)
    return h, parts


# ---------------------------------------------------------------------------
# AETHERION - six-winged celestial lion-dragon
# ---------------------------------------------------------------------------
def build_aetherion():
    L.reset()
    sc = bpy.context.scene
    sc.name = "Aetherion"
    c = L.coll("Aetherion_Divine")
    root = L.empty("Aetherion_Root", (0, 0, 0), c, size=0.6)

    body = L.M("Aeth_Ivory", "#FFF3C9", rough=.44, sheen=.3)
    belly = L.M("Aeth_IvoryBelly", "#F7DE9E", rough=.5)
    gold = L.M("Aeth_Gold", "#F5C451", metallic=.9, rough=.24, bump=0)
    gold_e = L.mat("Aeth_GoldGlow", "#FFD77A", metallic=.5, rough=.25,
                   emis="#FFC24D", emis_str=2.2)
    rose = L.mat("Aeth_RoseGlow", "#FF9EC5", emis="#FF86B8", emis_str=3.0)
    mem = L.M("Aeth_Membrane", "#F4D69C", rough=.42, sheen=.5, bump=.04)
    mem2 = L.M("Aeth_MembraneRose", "#FFC9D8", rough=.4, sheen=.6, bump=.03)
    horn = L.M("Aeth_Horn", "#FFE2A0", rough=.28, metallic=.25)
    eye_w = L.mat("Aeth_EyeWhite", "#2A3A55", rough=.15)
    eye = L.mat("Aeth_EyeGlow", "#FFD35E", emis="#FFC24D", emis_str=8.0)
    mouth = L.mat("Aeth_Mouth", "#7A3040", rough=.6)
    tooth = L.M("Aeth_Tooth", "#FFF8E6", rough=.25)
    claw = L.M("Aeth_Claw", "#F5C451", rough=.2, metallic=.7)

    # sculpted muscular celestial dragon torso
    aeth_spine = [(0, -2.35, 2.12), (0, -1.55, 2.14), (0, -0.55, 2.12),
                  (0, 0.35, 2.24), (0, 1.15, 2.46), (0, 1.55, 2.72)]
    aeth_rx = [0.42, 0.90, 0.78, 1.02, 0.96, 0.56]
    aeth_rz = [0.40, 0.92, 0.76, 1.04, 1.02, 0.56]
    L.dragon_body("Aeth_Torso", aeth_spine, aeth_rx, aeth_rz, body, c, root,
                  sides=16, ridge=0.18, keel=0.16)
    L.belly_plates("Aeth_Belly", aeth_spine[1:-1], aeth_rx[1:-1], aeth_rz[1:-1],
                   belly, c, root, count=7)
    L.dorsal_spines("Aeth_DorsalSpines",
                    [(0, 1.25 - i * 0.52, 3.05 + (0.12 if i == 0 else -i * 0.04)) for i in range(7)],
                    [0.36, 0.44, 0.42, 0.38, 0.32, 0.26, 0.20], gold, c, root, lean=0.52)
    # gold chest band
    L.torus("Aeth_Collar", (0, 1.38, 2.55), .62, .035, gold, c, root,
            rot=(PI / 2 - .25, 0, 0), scale=(1.0, 1.0, 1.0), mseg=16, nseg=6)

    # neck
    neck_pts = [(0, 1.5, 2.75), (0, 1.68, 3.02), (0, 1.78, 3.32), (0, 1.82, 3.52)]
    L.tube("Aeth_Neck", neck_pts, [.55, .46, .38, .34], body, c, root, sides=12)
    for i, p in enumerate(neck_pts[1:], 1):
        L.sphere(f"Aeth_NeckJoint{i}", p, (.4, .4, .4), body, c, root, 10, 5)
    # neck scales / plates
    for i, p in enumerate(neck_pts[1:], 1):
        L.sphere(f"Aeth_NeckBelly{i}", (p[0], p[1] + .18, p[2] - .08),
                 (.28, .18, .28), belly, c, root, 10, 5)

    head_cfg = dict(
        body=body, belly=belly, accent=gold, glow=eye, horn=horn,
        mouth=mouth, tooth=tooth, eye_white=eye_w,
        cranium=(.46, .5, .42), snout_len=.5, snout_w=.30, jaw_open=.12,
        eye_x=.30, eye_y=.27, eye_z=.10, eye_r=.10, brow_z=.26,
        cheek_fin=True, cheek_len=.40, cheek_w=.20, cheek_mat=gold,
        nose_horn=True, jewel=True, whiskers=True,
        horns=[dict(pts=[(.22, .02, .30), (.30, -.30, .52), (.34, -.64, .62),
                         (.32, -.92, .54)], radii=[.105, .075, .045, .015],
                   mat=gold),
               dict(pts=[(.36, -.02, .16), (.50, -.26, .26), (.58, -.48, .20)],
                    radii=[.055, .035, .008], mat=horn)],
        crest=[dict(loc=(0, -.18, .34), r=.055, h=.18, rot=(-.4, 0, 0)),
               dict(loc=(0, -.30, .30), r=.045, h=.14, rot=(-.5, 0, 0))],
    )
    head, head_parts = build_head("Aeth_Head", (0, 2.25, 3.62), (0.08, 0.06, 0.10),
                                  head_cfg, c, root)
    head.scale = (1.12, 1.12, 1.12)
    # halo
    L.torus("Aeth_Halo", (0, 1.98, 4.22), .68, .028, gold_e, c, root,
            rot=(PI / 2 + .18, 0, 0), scale=(1.0, 1.0, 1.0), mseg=24, nseg=5)
    L.torus("Aeth_HaloInner", (0, 1.99, 4.22), .53, .012, rose, c, root,
            rot=(PI / 2 + .18, 0, 0), mseg=20, nseg=5)
    # halo rays
    rays = []
    for i in range(12):
        a = L.TAU * i / 12
        x = math.cos(a) * .68
        z = 4.22 + math.sin(a) * .68
        rays.append(L.tube(f"Aeth_HaloRay{i}", [(x, 1.99, z), (x * 1.16, 1.99, 4.22 + math.sin(a) * .79)],
                           [.014, .002], gold_e, c, root, sides=5))
    L.join_objs(rays, "Aeth_HaloRays")

    # mane - layered celestial feathers
    feather_mane("Aeth_Mane", (0, 1.55, 2.95), .50, 15, [body, gold, body, mem],
                 c, root, length=.62, tilt=-.30, layers=2, scale=(1.05, .95))
    feather_mane("Aeth_ChestMane", (0, 1.32, 2.35), .55, 11,
                 [belly, gold, mem], c, root, length=.55, tilt=-.9, layers=1,
                 scale=(1.0, .55))

    # legs
    L.build_leg("Aeth_LegFL", -1, (.72, 1.05, 2.05), (.88, 1.32, 1.15),
                (.88, 1.26, .42), (.88, 1.58, .17), body, belly, claw, c, root,
                thick=.19, toe_len=.34)
    L.build_leg("Aeth_LegFR", 1, (.72, 1.02, 2.05), (1.05, 1.42, 1.30),
                (1.02, 1.72, .78), (.96, 1.92, .58), body, belly, claw, c, root,
                thick=.19, toe_len=.32, raised=True)
    L.build_leg("Aeth_LegBL", -1, (.68, -1.45, 1.98), (.86, -1.72, 1.12),
                (.84, -1.52, .40), (.84, -1.22, .17), body, belly, claw, c, root,
                thick=.21, toe_len=.34)
    L.build_leg("Aeth_LegBR", 1, (.68, -1.45, 1.98), (.86, -1.72, 1.12),
                (.84, -1.52, .40), (.84, -1.22, .17), body, belly, claw, c, root,
                thick=.21, toe_len=.34)
    # gold leg bands
    for nm, p in (("FL", (-.88, 1.26, .50)), ("FR", (1.02, 1.72, .84)),
                  ("BL", (-.84, -1.52, .48)), ("BR", (.84, -1.52, .48))):
        L.torus(f"Aeth_Band{nm}", p, .15, .022, gold, c, root, rot=(0, 0, 0),
                mseg=12, nseg=5)

    # six wings
    wing_sets = [
        ((.82, .55, 3.02), (1.78, 1.12, 4.02), (3.15, .74, 4.38),
         [(5.42, -.18, 4.66), (5.08, -1.08, 4.02), (4.48, -1.72, 3.28),
          (3.86, -2.02, 2.62)], "A"),
        ((.70, -.30, 2.88), (1.58, .06, 3.58), (2.74, -.16, 3.80),
         [(4.58, -1.14, 3.88), (4.16, -1.86, 3.28), (3.62, -2.28, 2.70)], "B"),
        ((.60, -1.00, 2.64), (1.38, -.88, 3.04), (2.28, -1.14, 3.14),
         [(3.68, -2.22, 3.18), (3.32, -2.78, 2.76), (2.90, -3.04, 2.34)], "C"),
    ]
    for si, (sh, el, wr, tips, tag) in enumerate(wing_sets):
        for side in (-1, 1):
            feather_wing(f"Aeth_Wing{tag}{'L' if side < 0 else 'R'}", side, sh, el, wr,
                         tips, body, mem if si % 2 == 0 else mem2, body, gold,
                         c, root, count=5)
    # small gold wrist claws
    for si, (sh, el, wr, tips, tag) in enumerate(wing_sets):
        for side in (-1, 1):
            L.cone(f"Aeth_WingClaw{tag}{'L' if side < 0 else 'R'}",
                   (wr[0] * side, wr[1], wr[2] + .06), .035, .002, .18, gold, c, root,
                   verts=6, rot=(0, 0, 0))
    # shoulder pauldrons + gold chest plate
    for sx in (-1, 1):
        L.sphere(f"Aeth_Pauldron{'R' if sx > 0 else 'L'}", (sx * .88, .78, 3.02),
                 (.36, .42, .13), gold, c, root, 14, 7, rot=(0, sx * .2, 0))
        L.torus(f"Aeth_PauldronRim{'R' if sx > 0 else 'L'}", (sx * .88, .78, 3.00),
                .34, .025, gold_e, c, root, mseg=14, nseg=5,
                rot=(0, sx * .2, 0))
    L.sphere("Aeth_ChestPlate", (0, 1.42, 2.38), (.56, .18, .5), gold, c, root, 16, 8)
    L.crystal("Aeth_ChestGem", (0, 1.60, 2.40), .09, .26, rose, c, root,
              rot=(PI / 2, 0, 0))
    # dorsal gold plates
    for i in range(6):
        y = 1.35 - i * .58
        L.cone(f"Aeth_SpinePlate{i}", (0, y, 3.05 + (0 if i else .1)), .15, .01, .36,
               gold, c, root, verts=4, rot=(-.55, 0, 0), scale=(1.0, .35, 1.0))
    # haunch tufts
    for sx in (-1, 1):
        L.feather(f"Aeth_HaunchTuft{'R' if sx > 0 else 'L'}", (sx * .82, -1.7, 2.65),
                  (sx * 1.12, -2.1, 2.25), .18, gold, c, root)

    # tail
    tail_pts = [(0, -2.35, 2.12), (.14, -3.15, 2.38), (.38, -3.95, 2.55),
                (.66, -4.62, 2.42), (.88, -5.02, 2.08), (.98, -5.22, 1.80)]
    L.tube("Aeth_Tail", tail_pts, [.38, .31, .24, .17, .12, .09], body, c, root,
           sides=10)
    for i, p in enumerate(tail_pts[1:], 1):
        L.sphere(f"Aeth_TailJoint{i}", p, (.15, .15, .15), body, c, root, 8, 4)
    # tail spade
    L.membrane("Aeth_TailFin", (0.98, -5.22, 1.80),
               [(1.10, -5.95, 2.15), (1.42, -6.15, 1.62), (1.02, -6.30, 1.10)],
               mem2, c, root, sag=.30, billow=.12, U=6, V=4, thickness=.02)
    L.tube("Aeth_TailFinEdge", [(1.10, -5.95, 2.15), (1.42, -6.15, 1.62),
                                (1.02, -6.30, 1.10)], [.022, .018, .004], gold, c, root,
           sides=6)
    # tail ridge feathers
    for i, p in enumerate(tail_pts[1:5], 1):
        L.feather(f"Aeth_TailFeather{i}", (p[0], p[1], p[2] + .12),
                  (p[0] - .05, p[1] - .35, p[2] + .38), .13, gold, c, root)
    # dorsal feathers along spine
    for i in range(6):
        y = 1.1 - i * .5
        L.feather(f"Aeth_SpineFeather{i}", (0, y, 3.02 - abs(y) * .12),
                  (0, y - .18, 3.55 - abs(y) * .15), .13, body, c, root)

    # aura motes
    for i in range(8):
        a = L.TAU * i / 8
        L.sphere(f"Aeth_Mote{i}", (math.cos(a) * 2.2, 1.5 + math.sin(a) * .8,
                                   3.3 + math.sin(a * 2) * .5), .035, rose, c, root,
                 seg=8, ring=4)

    # finish
    bpy.context.view_layer.update()
    tris = L.evaluated_tris()
    mn, mx = L.scene_bounds()
    print("AETHERION tris", tris, "dims", tuple(round(v, 2) for v in (mx - mn)))
    L.save_blend(os.path.join(L.SRC, "Aetherion.blend"))
    L.export_glb(os.path.join(L.EXP, "Aetherion.glb"))


# ---------------------------------------------------------------------------
# NYXARA - slender shadow-void serpent with crescent fins
# ---------------------------------------------------------------------------
def build_nyxara():
    L.reset()
    bpy.context.scene.name = "Nyxara"
    c = L.coll("Nyxara_Divine")
    root = L.empty("Nyxara_Root", (0, 0, 0), c, size=0.5)

    body = L.M("Nyx_Body", "#241A3D", rough=.38, sheen=.5, coat=.25, bump=.08)
    belly = L.M("Nyx_Belly", "#6D4BB5", rough=.42, sheen=.4, bump=.06)
    mem = L.M("Nyx_Membrane", "#38265C", rough=.36, sheen=.6, coat=.2, bump=.02)
    accent = L.mat("Nyx_Accent", "#B18CFF", metallic=.35, rough=.3, emis="#6D4BB5",
                   emis_str=.8)
    glow = L.mat("Nyx_Glow", "#5FFFE2", emis="#38EFD2", emis_str=5.0)
    eye_w = L.mat("Nyx_EyeDark", "#101226", rough=.2)
    horn = L.M("Nyx_Horn", "#C9C2E8", rough=.3, metallic=.25)
    mouth = L.mat("Nyx_Mouth", "#0B0A16", rough=.5)
    tooth = L.M("Nyx_Tooth", "#E8E4FF", rough=.2)

    nyx_spine = [(0, -2.05, 2.20), (0, -1.40, 2.24), (0, -0.45, 2.30),
                 (0, 0.45, 2.46), (0, 1.05, 2.78)]
    nyx_rx = [0.34, 0.54, 0.52, 0.72, 0.42]
    nyx_rz = [0.34, 0.56, 0.54, 0.78, 0.44]
    L.dragon_body("Nyx_Torso", nyx_spine, nyx_rx, nyx_rz, body, c, root,
                  sides=14, ridge=0.22, keel=0.14)
    L.belly_plates("Nyx_BellyLine", nyx_spine[1:-1], nyx_rx[1:-1], nyx_rz[1:-1],
                   belly, c, root, count=7)
    L.dorsal_spines("Nyx_DorsalSpines",
                    [(0, 0.65 - i * 0.48, 2.95 - i * 0.08) for i in range(6)],
                    [0.34, 0.42, 0.38, 0.32, 0.26, 0.20], glow, c, root, lean=0.60)
    # serpentine neck S-curve
    neck = [(0, 1.05, 2.8), (.12, 1.32, 3.24), (.1, 1.28, 3.66),
            (-.06, 1.48, 4.02), (0, 1.72, 4.2)]
    L.tube("Nyx_Neck", neck, [.42, .34, .28, .24, .20], body, c, root, sides=12)
    for i, p in enumerate(neck[1:], 1):
        L.sphere(f"Nyx_NeckJoint{i}", p, (.21, .21, .21), body, c, root, 10, 5)
    # belly plates
    for i, p in enumerate(neck[1:], 1):
        L.sphere(f"Nyx_ThroatPlate{i}", (p[0], p[1] + .13, p[2] - .06),
                 (.15, .10, .16), belly, c, root, 10, 5)

    head_cfg = dict(
        body=body, belly=belly, accent=accent, glow=glow, horn=horn,
        mouth=mouth, tooth=tooth, eye_white=eye_w,
        cranium=(.30, .42, .28), snout_len=.55, snout_w=.18, jaw_open=.16,
        jaw_z=-.26, eye_x=.205, eye_y=.22, eye_z=.075, eye_r=.075,
        brow_y=.28, brow_z=.34, slit=True,
        cheek_fin=True, cheek_len=.28, cheek_w=.12, cheek_mat=mem,
        nose_horn=True,
        horns=[dict(pts=[(.13, .02, .20), (.23, -.34, .40), (.33, -.70, .36),
                         (.38, -.96, .18)], radii=[.07, .05, .032, .008], mat=horn),
               dict(pts=[(.20, .10, .10), (.38, -.06, .24), (.5, -.22, .16)],
                    radii=[.035, .02, .004], mat=horn)],
        crest=[dict(loc=(0, -.12, .25), r=.04, h=.18, rot=(-.5, 0, 0))],
    )
    head, _ = build_head("Nyx_Head", (0, 1.92, 4.30), (.10, .05, .06), head_cfg, c, root)
    head.scale = (1.05, 1.05, 1.05)
    # forehead crest crescent
    L.crescent("Nyx_HeadCrest", (0, 1.88, 4.52), .30, .16, mem, c, root,
               rot=(PI / 2, 0, PI / 2), seg=14, thick=.02)
    L.crescent("Nyx_HeadCrestGlow", (0, 1.885, 4.52), .30, .035, glow, c, root,
               rot=(PI / 2, 0, PI / 2), seg=14, thick=.01)

    # legs
    L.build_leg("Nyx_LegFL", -1, (.5, .82, 2.18), (.66, 1.08, 1.40),
                (.70, 1.38, .82), (.66, 1.56, .56), body, belly, accent, c, root,
                thick=.115, toe_len=.24, raised=True)
    L.build_leg("Nyx_LegFR", 1, (.5, .82, 2.18), (.62, 1.02, 1.28),
                (.6, .96, .38), (.6, 1.2, .13), body, belly, accent, c, root,
                thick=.115, toe_len=.24)
    L.build_leg("Nyx_LegBL", -1, (.48, -1.36, 2.08), (.62, -1.62, 1.20),
                (.6, -1.42, .34), (.6, -1.16, .12), body, belly, accent, c, root,
                thick=.12, toe_len=.25)
    L.build_leg("Nyx_LegBR", 1, (.48, -1.36, 2.08), (.62, -1.62, 1.20),
                (.6, -1.42, .34), (.6, -1.16, .12), body, belly, accent, c, root,
                thick=.12, toe_len=.25)

    # large crescent shoulder fins + hip fins
    for side in (-1, 1):
        sx = side
        L.crescent(f"Nyx_FinA{sx}", (sx * .62, .35, 2.95), 1.45, .52, mem, c, root,
                   rot=(PI / 2, 0, PI / 2), seg=20, thick=.025)
        L.crescent(f"Nyx_FinAGlow{sx}", (sx * .645, .35, 2.95), 1.45, .055, glow, c, root,
                   rot=(PI / 2, 0, PI / 2), seg=20, thick=.012)
        L.crescent(f"Nyx_FinB{sx}", (sx * .54, -1.05, 2.55), 1.10, .42, mem, c, root,
                   rot=(PI / 2, 0, PI / 2), seg=18, thick=.022)
        L.crescent(f"Nyx_FinBGlow{sx}", (sx * .565, -1.05, 2.55), 1.10, .045, glow, c, root,
                   rot=(PI / 2, 0, PI / 2), seg=18, thick=.01)
        # fin membrane to body
        L.membrane(f"Nyx_FinWeb{sx}", (sx * .45, .35, 2.95),
                   [(sx * .9, .35, 4.15), (sx * .95, -.5, 3.65), (sx * .8, -.85, 2.7)],
                   mem, c, root, sag=.22, billow=.08, U=5, V=3, thickness=.018)
    # dorsal crescents along neck and tail
    for i in range(1, 4):
        p = neck[i]
        L.crescent(f"Nyx_NeckFin{i}", (0, p[1] - .02, p[2] + .18), .32 - i * .03, .16,
                   mem, c, root, rot=(PI / 2, 0, PI / 2), seg=14, thick=.018)
    # tail
    tail = [(0, -2.05, 2.2), (.3, -2.85, 2.05), (.7, -3.6, 1.78),
            (1.08, -4.35, 1.52), (1.4, -4.95, 1.28), (1.65, -5.35, 1.02)]
    L.tube("Nyx_Tail", tail, [.34, .27, .21, .16, .12, .09], body, c, root, sides=10)
    for i, p in enumerate(tail[1:], 1):
        L.sphere(f"Nyx_TailJoint{i}", p, (.11, .11, .11), body, c, root, 8, 4)
    for i in range(1, 5):
        p = tail[i]
        L.crescent(f"Nyx_TailFin{i}", (0, p[1], p[2] + .08), .34 - i * .04, .14,
                   mem, c, root, rot=(PI / 2, 0, PI / 2), seg=12, thick=.016)
    # tail spear
    L.crescent("Nyx_TailSpear", (1.65, -5.35, 1.02), .62, .20, mem, c, root,
               rot=(PI / 2, 0, PI / 2), seg=16, thick=.02)
    L.crescent("Nyx_TailSpearGlow", (1.655, -5.35, 1.02), .62, .035, glow, c, root,
               rot=(PI / 2, 0, PI / 2), seg=16, thick=.01)
    # void motes
    motes = []
    for i in range(9):
        a = L.TAU * i / 9
        motes.append(L.sphere(f"Nyx_Mote{i}",
                              (math.cos(a) * 1.8, -1.0 + math.sin(a) * 2.2,
                               2.7 + math.sin(a * 2) * .8), .035, glow, c, root,
                              seg=8, ring=4))
    L.join_objs(motes, "Nyx_Motes")
    # collar
    L.torus("Nyx_Collar", (0, 1.1, 2.83), .44, .02, accent, c, root,
            rot=(PI / 2 - .2, 0, 0), mseg=16, nseg=5)

    bpy.context.view_layer.update()
    print("NYXARA tris", L.evaluated_tris(),
          "dims", tuple(round(v, 2) for v in (L.scene_bounds()[1] - L.scene_bounds()[0])))
    L.save_blend(os.path.join(L.SRC, "Nyxara.blend"))
    L.export_glb(os.path.join(L.EXP, "Nyxara.glb"))


# ---------------------------------------------------------------------------
# VERDANTHEA - many-antlered forest guardian with blossom canopy
# ---------------------------------------------------------------------------
def build_verdanthea():
    L.reset()
    bpy.context.scene.name = "Verdanthea"
    c = L.coll("Verdanthea_Divine")
    root = L.empty("Verdanthea_Root", (0, 0, 0), c, size=0.6)

    body = L.M("Ver_Body", "#55BE6C", rough=.5, sheen=.35, bump=.16)
    belly = L.M("Ver_Belly", "#C8E48A", rough=.55, bump=.12)
    bark = L.M("Ver_Bark", "#6B4A2E", rough=.62, bump=.22, bump_scale=6)
    moss = L.M("Ver_Moss", "#3E7A46", rough=.6, bump=.2)
    leafm = L.M("Ver_Leaf", "#4FAE5C", rough=.44, sheen=.4, bump=.08)
    leaf2 = L.M("Ver_LeafLight", "#88D06A", rough=.42, sheen=.4, bump=.06)
    bloss = L.mat("Ver_Blossom", "#FFB7D5", rough=.4, emis="#FF86B8", emis_str=.5)
    blossom2 = L.mat("Ver_BlossomGold", "#FFE6A0", rough=.35, emis="#FFC24D", emis_str=.8)
    gold = L.M("Ver_Gold", "#E8C468", metallic=.7, rough=.3)
    amber = L.mat("Ver_Eye", "#FFD36E", emis="#FFB13D", emis_str=4.0)
    eyew = L.mat("Ver_EyeWhite", "#2B2A1A", rough=.2)
    mouth = L.mat("Ver_Mouth", "#5A2E33", rough=.6)
    tooth = L.M("Ver_Tooth", "#F5EDD2", rough=.3)

    ver_spine = [(0, -2.30, 2.20), (0, -1.48, 2.24), (0, -0.45, 2.26),
                 (0, 0.55, 2.42), (0, 1.28, 2.68), (0, 1.52, 2.84)]
    ver_rx = [0.42, 0.98, 0.96, 1.08, 0.88, 0.56]
    ver_rz = [0.40, 0.95, 0.92, 1.08, 0.90, 0.55]
    L.dragon_body("Ver_Torso", ver_spine, ver_rx, ver_rz, body, c, root,
                  sides=16, ridge=0.14, keel=0.12)
    L.belly_plates("Ver_Belly", ver_spine[1:-1], ver_rx[1:-1], ver_rz[1:-1],
                   belly, c, root, count=7)
    L.dorsal_spines("Ver_DorsalSpines",
                    [(0, 1.05 - i * 0.50, 3.10 - i * 0.05) for i in range(6)],
                    [0.32, 0.38, 0.36, 0.32, 0.26, 0.20], bark, c, root, lean=0.45)
    L.tube("Ver_Neck", [(0, 1.45, 2.82), (0, 1.62, 3.08), (0, 1.74, 3.3)],
           [.55, .48, .44], body, c, root, sides=12)

    head_cfg = dict(
        body=body, belly=belly, accent=bark, glow=amber, horn=bark,
        mouth=mouth, tooth=tooth, eye_white=eyew,
        cranium=(.50, .52, .46), snout_len=.46, snout_w=.32, jaw_open=.05,
        jaw_z=-.30, eye_x=.33, eye_y=.27, eye_z=.10, eye_r=.10,
        brow_y=.10, brow_z=.10, slit=False,
        cheek_fin=True, cheek_len=.32, cheek_w=.18, cheek_mat=leafm,
        nose_horn=False, jewel=False,
        horns=[], crest=[dict(loc=(0, -.2, .35), r=.06, h=.2, rot=(-.4, 0, 0),
                              mat=moss)],
    )
    head, _ = build_head("Ver_Head", (0, 1.98, 3.42), (.06, .05, .04), head_cfg, c, root)
    head.scale = (1.1, 1.1, 1.1)

    # antler forest: four branching stems
    antler_bases = [(-.22, 1.95, 3.68), (.22, 1.95, 3.68),
                    (-.36, 1.82, 3.58), (.36, 1.82, 3.58)]
    for ai, (bx, by, bz) in enumerate(antler_bases):
        side = -1 if bx < 0 else 1
        main = [(bx, by, bz), (bx + side * .22, by - .12, bz + .38),
                (bx + side * .38, by - .30, bz + .72),
                (bx + side * .45, by - .48, bz + 1.02)]
        L.tube(f"Ver_Antler{ai}", main, [.095, .07, .045, .018], bark, c, root, sides=7)
        for bi in range(3):
            t = .35 + bi * .22
            px = bx + side * .22 * t / .35
            py = by - .15 - bi * .14
            pz = bz + .35 + bi * .2
            tip = (px + side * (.28 - bi * .05), py - .28, pz + .32 - bi * .05)
            L.tube(f"Ver_Antler{ai}_Branch{bi}", [(px, py, pz), ((px + tip[0]) / 2, py - .12, pz + .16), tip],
                   [.045, .026, .006], bark, c, root, sides=6)
            L.sphere(f"Ver_AntlerTip{ai}_{bi}", tip, .055, gold, c, root, 8, 4)
    # blossom canopy over the back
    canopy_pts = [(-.95, 1.35, 4.45), (-.45, .85, 4.62), (0, .55, 4.75),
                  (.5, .8, 4.6), (1.0, 1.25, 4.4), (-.6, .1, 4.45),
                  (.65, .05, 4.42), (0, -.55, 4.35)]
    for ci, (cx, cy, cz) in enumerate(canopy_pts):
        L.tube(f"Ver_CanopyStem{ci}", [(0, cy, 3.2), (cx * .5, cy, 3.9), (cx, cy, cz)],
               [.07, .045, .02], bark, c, root, sides=6)
        for bi in range(4):
            a = L.TAU * bi / 4 + ci
            bx = cx + math.cos(a) * .18
            by = cy + math.sin(a) * .18
            bz = cz + (bi % 2) * .1
            L.sphere(f"Ver_Blossom{ci}_{bi}", (bx, by, bz), .115, bloss, c, root, 10, 5)
            L.sphere(f"Ver_BlossomCore{ci}_{bi}", (bx, by, bz + .10), .045, blossom2,
                     c, root, 8, 4)
        for li in range(3):
            a = L.TAU * li / 3 + ci * .6
            L.leaf(f"Ver_CanopyLeaf{ci}_{li}", (cx + math.cos(a) * .35,
                                              cy + math.sin(a) * .35, cz - .05),
                   .48, .24, leafm if li % 2 else leaf2, c, root,
                   rot=(math.radians(50 + li * 12), 0, a))

    # legs
    L.build_leg("Ver_LegFL", -1, (.78, 1.0, 2.15), (.95, 1.28, 1.18),
                (.95, 1.22, .44), (.95, 1.5, .18), body, bark, gold, c, root,
                thick=.24, toe_len=.34)
    L.build_leg("Ver_LegFR", 1, (.78, 1.0, 2.15), (1.08, 1.38, 1.35),
                (1.05, 1.62, .78), (1.0, 1.82, .58), body, bark, gold, c, root,
                thick=.24, toe_len=.32, raised=True)
    L.build_leg("Ver_LegBL", -1, (.76, -1.42, 2.08), (.94, -1.7, 1.12),
                (.92, -1.48, .4), (.92, -1.18, .17), body, bark, gold, c, root,
                thick=.26, toe_len=.36)
    L.build_leg("Ver_LegBR", 1, (.76, -1.42, 2.08), (.94, -1.7, 1.12),
                (.92, -1.48, .4), (.92, -1.18, .17), body, bark, gold, c, root,
                thick=.26, toe_len=.36)
    # moss cuffs
    for nm, p in (("FL", (-.95, 1.22, .52)), ("FR", (1.05, 1.62, .84)),
                  ("BL", (-.92, -1.48, .48)), ("BR", (.92, -1.48, .48))):
        L.torus(f"Ver_Cuff{nm}", p, .19, .045, moss, c, root, mseg=12, nseg=5)

    # leaf wings (two pairs)
    for side in (-1, 1):
        for pair, (sh, el, wr, tips) in enumerate([
            ((.85, .55, 3.0), (1.8, .55, 3.8), (2.65, .35, 4.0),
             [(3.55, 1.1, 4.05), (3.15, 1.5, 3.4), (2.7, 1.7, 2.85)]),
            ((.75, -.55, 2.85), (1.6, -.7, 3.5), (2.35, -.8, 3.65),
             [(3.15, -.05, 3.7), (2.8, .35, 3.2), (2.4, .55, 2.75)]),
        ]):
            wing(f"Ver_Wing{pair}{'L' if side < 0 else 'R'}", side, sh, el, wr, tips,
                 bark, leafm if pair == 0 else leaf2, gold, c, root, sag=.26,
                 glow_edges=False, bone_r=.075)
            # leaf fringe
            s = side
            w = Vector((wr[0] * s, wr[1], wr[2]))
            tp = [Vector((t[0] * s, t[1], t[2])) for t in tips]
            for i in range(len(tp) - 1):
                for k in range(3):
                    t = (k + .5) / 3
                    base = tp[i].lerp(tp[i + 1], t)
                    base = w.lerp(base, .80)
                    d = (base - w).normalized()
                    L.leaf(f"Ver_LeafFringe{pair}{'L' if side < 0 else 'R'}{i}_{k}",
                           tuple(base), .34, .15, leafm if k % 2 else leaf2, c, root,
                           rot=(math.radians(35), 0, math.atan2(d.y, d.x) - PI / 2))

    # leafy tail
    tail = [(0, -2.3, 2.2), (.2, -3.05, 2.32), (.5, -3.8, 2.28),
            (.85, -4.4, 2.05), (1.15, -4.8, 1.7)]
    L.tube("Ver_Tail", tail, [.38, .31, .24, .18, .12], body, c, root, sides=10)
    for i, p in enumerate(tail[1:], 1):
        L.sphere(f"Ver_TailJoint{i}", p, (.14, .14, .14), body, c, root, 8, 4)
    for i in range(9):
        a = -PI / 2 + (i - 4) * .28
        L.leaf(f"Ver_TailLeaf{i}", (1.15 + math.cos(a) * .1, -4.8 + math.sin(a) * .1, 1.7 + .1),
               .8 - abs(i - 4) * .05, .3, leafm if i % 2 else leaf2, c, root,
               rot=(math.radians(55), 0, a - PI / 2))
    # moss dots + mushrooms
    for i in range(5):
        L.ico(f"Ver_MossPatch{i}", (math.cos(i * 2.1) * 1.0, -.2 + i * .35, 2.85),
              (.22, .16, .06), moss, c, root, sub=1)
    for i, (mx, my, mz) in enumerate([(-.95, .55, 3.05), (.95, .5, 3.05), (.7, -1.1, 2.95)]):
        L.cyl(f"Ver_MushStem{i}", (mx, my, mz), .05, .18, belly, c, root, verts=8)
        L.cone(f"Ver_MushCap{i}", (mx, my, mz + .12), .18, .02, .12, bloss, c, root,
               verts=12)

    bpy.context.view_layer.update()
    print("VERDANTHEA tris", L.evaluated_tris(),
          "dims", tuple(round(v, 2) for v in (L.scene_bounds()[1] - L.scene_bounds()[0])))
    L.save_blend(os.path.join(L.SRC, "Verdanthea.blend"))
    L.export_glb(os.path.join(L.EXP, "Verdanthea.glb"))


# ---------------------------------------------------------------------------
# PYRAXIS - colossal obsidian / ember armored dragon
# ---------------------------------------------------------------------------
def build_pyraxis():
    L.reset()
    bpy.context.scene.name = "Pyraxis"
    c = L.coll("Pyraxis_Divine")
    root = L.empty("Pyraxis_Root", (0, 0, 0), c, size=0.7)

    body = L.M("Pyr_Obsidian", "#1B1722", rough=.32, metallic=.25, coat=.4, bump=.14)
    plate = L.M("Pyr_Plate", "#2E2836", rough=.38, metallic=.4, coat=.3, bump=.12)
    belly = L.M("Pyr_Belly", "#3A2A2E", rough=.4, bump=.1)
    ember = L.mat("Pyr_Ember", "#FF7138", emis="#FF7138", emis_str=6.0)
    ember2 = L.mat("Pyr_EmberGold", "#FFC24D", emis="#FFB13D", emis_str=4.0)
    gold = L.M("Pyr_Gold", "#F0A33E", metallic=.85, rough=.26)
    mem = L.M("Pyr_Membrane", "#241B26", rough=.4, sheen=.5, bump=.04)
    eye = L.mat("Pyr_Eye", "#FFB13D", emis="#FF4E4E", emis_str=8.0)
    eye_w = L.mat("Pyr_EyeWhite", "#120C0C", rough=.2)
    mouth = L.mat("Pyr_Mouth", "#FF5A22", emis="#FF4E4E", emis_str=2.2)
    tooth = L.M("Pyr_Tooth", "#F2E3C4", rough=.3)
    horn = L.M("Pyr_Horn", "#3B3340", rough=.3, metallic=.35)

    pyr_spine = [(0, -2.55, 2.55), (0, -1.68, 2.58), (0, -0.55, 2.66),
                 (0, 0.55, 2.92), (0, 1.35, 3.20), (0, 1.75, 3.42)]
    pyr_rx = [0.54, 1.16, 1.10, 1.40, 1.24, 0.74]
    pyr_rz = [0.52, 1.12, 1.06, 1.34, 1.20, 0.72]
    L.dragon_body("Pyr_Torso", pyr_spine, pyr_rx, pyr_rz, body, c, root,
                  sides=16, ridge=0.20, keel=0.18)
    L.belly_plates("Pyr_Belly", pyr_spine[1:-1], pyr_rx[1:-1], pyr_rz[1:-1],
                   belly, c, root, count=8)
    L.tube("Pyr_Neck", [(0, 1.7, 3.4), (0, 2.0, 3.7), (0, 2.15, 3.92)],
           [.72, .62, .56], body, c, root, sides=12)

    head_cfg = dict(
        body=body, belly=belly, accent=gold, glow=eye, horn=horn,
        mouth=mouth, tooth=tooth, eye_white=eye_w,
        cranium=(.58, .62, .50), snout_len=.56, snout_w=.40, jaw_open=.32,
        jaw_z=-.38, eye_x=.36, eye_y=.30, eye_z=.14, eye_r=.095,
        brow_y=.26, brow_z=.32, slit=True,
        cheek_fin=True, cheek_len=.4, cheek_w=.2, cheek_mat=plate,
        nose_horn=True,
        horns=[dict(pts=[(.28, .0, .36), (.42, -.38, .70), (.50, -.78, .82),
                         (.46, -1.08, .62)], radii=[.14, .10, .06, .015], mat=horn),
               dict(pts=[(.44, .08, .18), (.62, -.14, .38), (.74, -.38, .42)],
                    radii=[.07, .05, .01], mat=horn)],
        crest=[dict(loc=(0, -.22, .38), r=.08, h=.26, rot=(-.4, 0, 0), mat=plate),
               dict(loc=(0, -.36, .30), r=.06, h=.20, rot=(-.5, 0, 0), mat=plate)],
    )
    head, _ = build_head("Pyr_Head", (0, 2.55, 4.05), (.06, .06, .05), head_cfg, c, root)
    head.scale = (1.12, 1.12, 1.12)
    # jaw open with visible ember throat
    L.sphere("Pyr_ThroatGlow", (0, 3.02, 3.72), (.22, .35, .16), mouth, c, root, 12, 6)

    # legs - heavy
    L.build_leg("Pyr_LegFL", -1, (1.0, 1.02, 2.6), (1.25, 1.32, 1.5),
                (1.22, 1.25, .5), (1.2, 1.55, .2), body, plate, gold, c, root,
                thick=.28, toe_len=.42)
    L.build_leg("Pyr_LegFR", 1, (1.0, 1.02, 2.6), (1.25, 1.32, 1.5),
                (1.22, 1.25, .5), (1.2, 1.55, .2), body, plate, gold, c, root,
                thick=.28, toe_len=.42)
    L.build_leg("Pyr_LegBL", -1, (1.0, -1.62, 2.45), (1.28, -1.92, 1.42),
                (1.25, -1.68, .48), (1.22, -1.32, .2), body, plate, gold, c, root,
                thick=.32, toe_len=.46)
    L.build_leg("Pyr_LegBR", 1, (1.0, -1.62, 2.45), (1.28, -1.92, 1.42),
                (1.25, -1.68, .48), (1.22, -1.32, .2), body, plate, gold, c, root,
                thick=.32, toe_len=.46)
    # leg armor cuffs
    for nm, p in (("FL", (-1.22, 1.25, .58)), ("FR", (1.22, 1.25, .58)),
                  ("BL", (-1.25, -1.68, .56)), ("BR", (1.25, -1.68, .56))):
        L.torus(f"Pyr_Cuff{nm}", p, .25, .06, plate, c, root, mseg=14, nseg=5)
        L.torus(f"Pyr_CuffGold{nm}", p, .26, .018, gold, c, root, mseg=14, nseg=5)

    # huge bat wings
    for side in (-1, 1):
        wing(f"Pyr_Wing{'L' if side < 0 else 'R'}", side,
             (1.05, .3, 3.5), (2.25, .6, 4.65), (3.9, .2, 4.95),
             [(6.35, .3, 5.3), (5.95, -1.0, 4.6), (5.15, -1.9, 3.85), (4.35, -2.35, 3.2)],
             plate, mem, ember, c, root, sag=.26, glow_edges=True, bone_r=.16)
    # wing shoulder spikes
    for side in (-1, 1):
        L.cone(f"Pyr_WingSpike{'L' if side < 0 else 'R'}",
               (1.3 * side, .45, 3.72), .13, .005, .7, horn, c, root, verts=7,
               rot=(.4, side * .5, 0))

    # armor: pauldrons, back plates, chest plate
    for side in (-1, 1):
        L.sphere(f"Pyr_Pauldron{'L' if side < 0 else 'R'}", (1.22 * side, .85, 3.45),
                 (.58, .66, .34), plate, c, root, 16, 8, rot=(0, side * .25, 0))
        L.torus(f"Pyr_PauldronGold{'L' if side < 0 else 'R'}",
                (1.22 * side, .85, 3.42), .5, .035, gold, c, root,
                rot=(0, side * .25, 0), mseg=16, nseg=5)
        for i in range(3):
            L.cone(f"Pyr_PauldronSpike{'L' if side < 0 else 'R'}{i}",
                   (1.45 * side, .7 + i * .2, 3.65), .075, .004, .34, horn, c, root,
                   verts=6, rot=(0, side * .85, 0))
    L.sphere("Pyr_ChestPlate", (0, 1.98, 3.1), (.78, .18, .7), plate, c, root, 16, 8)
    L.torus("Pyr_ChestTrim", (0, 2.02, 3.08), .72, .035, gold, c, root,
            rot=(PI / 2, 0, 0), mseg=18, nseg=5)
    L.crystal("Pyr_ChestCore", (0, 2.18, 3.08), .14, .36, ember, c, root,
              rot=(PI / 2, 0, 0))
    # back plates
    for i in range(6):
        y = 1.3 - i * .58
        L.cone(f"Pyr_SpinePlate{i}", (0, y, 3.35 + (0 if i else .1)), .22, .01, .55,
               plate, c, root, verts=4, rot=(-.5, 0, 0), scale=(1.0, .4, 1.0))
        L.torus(f"Pyr_SpineTrim{i}", (0, y, 3.44 + (0 if i else .1)), .17, .018, gold,
                c, root, rot=(0, 0, 0), mseg=10, nseg=4)
    # shoulder / spine ember
    for i in range(4):
        L.sphere(f"Pyr_SpineEmber{i}", (0, 1.2 - i * .7, 3.62), .045, ember, c, root,
                 8, 4)

    # tail
    tail = [(0, -2.55, 2.55), (.18, -3.35, 2.62), (.45, -4.1, 2.6),
            (.8, -4.75, 2.45), (1.1, -5.25, 2.2)]
    L.tube("Pyr_Tail", tail, [.5, .42, .34, .25, .16], body, c, root, sides=12)
    for i, p in enumerate(tail[1:], 1):
        L.sphere(f"Pyr_TailJoint{i}", p, (.2, .2, .2), body, c, root, 8, 4)
    for i in range(5):
        p = tail[1 + i] if i < 4 else tail[-1]
        L.cone(f"Pyr_TailSpike{i}", (p[0], p[1], p[2] + .18), .11, .004, .36, plate,
               c, root, verts=4, rot=(-.4, 0, 0), scale=(1, .45, 1))
    L.cone("Pyr_TailBlade", (1.22, -5.45, 2.2), .16, .003, .9, plate, c, root,
           verts=4, rot=(1.1, 0, 0), scale=(1, .35, 1))
    L.tube("Pyr_TailBladeEdge", [(1.22, -5.85, 2.2), (1.22, -6.0, 2.55)],
           [.03, .005], ember, c, root, sides=5)

    # magma cracks
    cracks = [
        [(.55, 1.78, 3.25), (.32, 1.95, 3.0), (.48, 1.92, 2.72), (.28, 1.82, 2.5)],
        [(-.6, 1.7, 3.2), (-.4, 1.9, 2.9), (-.55, 1.8, 2.6)],
        [(.3, 2.18, 3.65), (.15, 2.32, 3.82), (.28, 2.4, 3.98)],
        [(1.05, .25, 3.1), (1.18, -.05, 2.9), (1.05, -.4, 2.7), (1.15, -.7, 2.55)],
        [(-1.08, .2, 3.05), (-1.2, -.1, 2.85), (-1.05, -.45, 2.65)],
        [(.8, -1.4, 3.0), (.95, -1.7, 2.75), (.8, -2.0, 2.55)],
        [(-.85, -1.35, 3.05), (-1.0, -1.65, 2.8), (-.9, -1.95, 2.6)],
        [(1.18, 1.35, 1.55), (1.3, 1.25, 1.2), (1.2, 1.38, .85)],
        [(-1.18, -1.85, 1.55), (-1.32, -1.72, 1.2), (-1.2, -1.78, .9)],
        [(.2, -3.3, 2.86), (.4, -3.7, 2.8), (.3, -4.0, 2.72)],
    ]
    for i, pts in enumerate(cracks):
        L.tube(f"Pyr_Crack{i}", pts, [.028] * len(pts), ember, c, root, sides=5)
    # crack branches
    for i in range(4):
        base = cracks[i][1]
        L.tube(f"Pyr_CrackBranch{i}", [base, (base[0] + .12, base[1] - .08, base[2] - .12),
                                       (base[0] + .2, base[1] - .05, base[2] - .2)],
               [.018, .012, .003], ember2, c, root, sides=4)
    # ember motes around chest
    for i in range(7):
        a = L.TAU * i / 7
        L.sphere(f"Pyr_Mote{i}", (math.cos(a) * 1.6, 1.6 + math.sin(a) * .6,
                                  3.2 + math.sin(a * 2) * .5), .035, ember, c, root,
                 8, 4)

    bpy.context.view_layer.update()
    print("PYRAXIS tris", L.evaluated_tris(),
          "dims", tuple(round(v, 2) for v in (L.scene_bounds()[1] - L.scene_bounds()[0])))
    L.save_blend(os.path.join(L.SRC, "Pyraxis.blend"))
    L.export_glb(os.path.join(L.EXP, "Pyraxis.glb"))


if __name__ == "__main__":
    which = "all"
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1:]
        if args:
            which = args[0]
    if which in ("all", "aeth"):
        build_aetherion()
    if which in ("all", "nyx"):
        build_nyxara()
    if which in ("all", "ver"):
        build_verdanthea()
    if which in ("all", "pyr"):
        build_pyraxis()
