"""Build the three representative wild guardian dragons."""
import bpy
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dk_lib as L
from build_divine import build_head, wing, feather_wing, feather_mane

PI = math.pi


def finish(name, glb):
    bpy.context.view_layer.update()
    print(name.upper(), "tris", L.evaluated_tris(),
          "dims", tuple(round(v, 2) for v in (L.scene_bounds()[1] - L.scene_bounds()[0])))
    L.save_blend(os.path.join(L.SRC, name + ".blend"))
    L.export_glb(os.path.join(L.EXP, glb))


def build_mossmaw():
    L.reset()
    bpy.context.scene.name = "Mossmaw"
    c = L.coll("Mossmaw_BeginnerWildlands")
    root = L.empty("Mossmaw_Root", (0, 0, 0), c, size=0.4)
    body = L.M("Moss_Body", "#6E9B4E", rough=.55, sheen=.3, bump=.18)
    belly = L.M("Moss_Belly", "#C8D98A", rough=.55, bump=.1)
    bark = L.M("Moss_Bark", "#7A5A3A", rough=.65, bump=.2)
    leafm = L.M("Moss_Leaf", "#4E8E4E", rough=.45, bump=.08)
    moss = L.M("Moss_Moss", "#8FB35C", rough=.7, bump=.25)
    mushroom = L.M("Moss_Mushroom", "#E8B7A0", rough=.4)
    gold = L.M("Moss_Gold", "#E0B45E", metallic=.6, rough=.3)
    eye = L.mat("Moss_Eye", "#FFD36E", emis="#FFB13D", emis_str=4.0)
    eyew = L.mat("Moss_EyeWhite", "#2A2A18", rough=.2)
    mouth = L.mat("Moss_Mouth", "#6A3436", rough=.55)
    tooth = L.M("Moss_Tooth", "#F5EDD2", rough=.3)

    moss_spine = [(0, -1.75, 1.64), (0, -1.08, 1.66), (0, -0.20, 1.68),
                  (0, 0.65, 1.84), (0, 1.28, 2.08)]
    moss_rx = [0.36, 0.88, 1.04, 1.00, 0.56]
    moss_rz = [0.34, 0.80, 0.94, 0.96, 0.54]
    L.dragon_body("Moss_Torso", moss_spine, moss_rx, moss_rz, body, c, root,
                  sides=14, ridge=0.16, keel=0.12)
    L.belly_plates("Moss_Belly", moss_spine[1:-1], moss_rx[1:-1], moss_rz[1:-1],
                   belly, c, root, count=6)
    L.dorsal_spines("Moss_DorsalSpines",
                    [(0, 0.85 - i * 0.42, 2.48 - i * 0.05) for i in range(6)],
                    [0.26, 0.32, 0.30, 0.26, 0.22, 0.16], moss, c, root, lean=0.45)
    L.tube("Moss_Neck", [(0, 1.35, 2.1), (0, 1.5, 2.35), (0, 1.55, 2.55)],
           [.55, .48, .44], body, c, root, sides=11)
    head_cfg = dict(
        body=body, belly=belly, accent=moss, glow=eye, horn=gold,
        mouth=mouth, tooth=tooth, eye_white=eyew,
        cranium=(.56, .56, .50), snout_len=.52, snout_w=.40, jaw_open=.20,
        jaw_z=-.36, eye_x=.36, eye_y=.26, eye_z=.12, eye_r=.115,
        brow_y=.10, brow_z=.06, slit=False,
        cheek_fin=True, cheek_len=.34, cheek_w=.22, cheek_mat=leafm,
        nose_horn=False, whiskers=False,
        horns=[dict(pts=[(.28, -.02, .34), (.42, -.28, .52), (.52, -.55, .5)],
                    radii=[.09, .055, .012], mat=gold)],
        crest=[dict(loc=(0, -.20, .38), r=.07, h=.22, rot=(-.4, 0, 0), mat=moss)],
    )
    head, _ = build_head("Moss_Head", (0, 1.8, 2.6), (.05, .05, .04), head_cfg, c, root)
    head.scale = (1.12, 1.12, 1.12)
    # leafy collar
    feather_mane("Moss_LeafCollar", (0, 1.3, 2.22), .5, 12, [leafm, moss, body],
                 c, root, length=.45, tilt=-.65, layers=2, scale=(1.05, .85))
    # legs
    L.build_leg("Moss_LegFL", -1, (.75, .8, 1.55), (.92, 1.05, .9),
                (.9, .98, .3), (.9, 1.22, .13), body, bark, gold, c, root,
                thick=.24, toe_len=.34)
    L.build_leg("Moss_LegFR", 1, (.75, .8, 1.55), (.92, 1.05, .9),
                (.9, .98, .3), (.9, 1.22, .13), body, bark, gold, c, root,
                thick=.24, toe_len=.34)
    L.build_leg("Moss_LegBL", -1, (.75, -1.1, 1.5), (.9, -1.32, .85),
                (.88, -1.12, .28), (.88, -.88, .12), body, bark, gold, c, root,
                thick=.26, toe_len=.36)
    L.build_leg("Moss_LegBR", 1, (.75, -1.1, 1.5), (.9, -1.32, .85),
                (.88, -1.12, .28), (.88, -.88, .12), body, bark, gold, c, root,
                thick=.26, toe_len=.36)
    # stubby wings
    for side in (-1, 1):
        wing(f"Moss_Wing{'L' if side < 0 else 'R'}", side, (.8, .2, 2.05),
             (1.5, .0, 2.6), (2.2, -.15, 2.7),
             [(3.1, .4, 2.72), (2.9, .9, 2.35), (2.5, 1.1, 2.0)],
             body, leafm, gold, c, root, sag=.3, glow_edges=False, bone_r=.07)
    # short club tail
    tail = [(0, -1.75, 1.65), (.1, -2.3, 1.62), (.25, -2.75, 1.5), (.35, -3.0, 1.35)]
    L.tube("Moss_Tail", tail, [.33, .28, .22, .16], body, c, root, sides=9)
    L.ico("Moss_TailClub", (.35, -3.08, 1.38), (.36, .34, .32), moss, c, root, sub=2,
          rough=.2)
    for i in range(4):
        L.sphere(f"Moss_ClubMoss{i}", (.35 + math.cos(i * 1.6) * .22,
                                      -3.08 + math.sin(i * 1.6) * .2, 1.55),
                 .07, leafm, c, root, 8, 4)
    # back mushrooms and moss
    for i, (mx, my, mz) in enumerate([(-.5, .25, 2.55), (.45, -.15, 2.52), (.05, -.8, 2.4)]):
        L.cyl(f"Moss_MushStem{i}", (mx, my, mz), .06, .18, belly, c, root, verts=8)
        L.cone(f"Moss_MushCap{i}", (mx, my, mz + .13), .22, .02, .14, mushroom, c, root,
               verts=12)
    for i in range(5):
        L.ico(f"Moss_Patch{i}", (math.cos(i * 1.9) * .9, -.4 + i * .32, 2.3),
              (.28, .2, .07), moss, c, root, sub=1)
    # tail leaves
    for i in range(4):
        a = -PI / 2 + (i - 1.5) * .35
        L.leaf(f"Moss_TailLeaf{i}", (.35, -3.05, 1.55), .5, .2, leafm, c, root,
               rot=(math.radians(45), 0, a - PI / 2))
    # gold collar
    L.torus("Moss_Collar", (0, 1.38, 2.3), .48, .03, gold, c, root,
            rot=(PI / 2 - .2, 0, 0), mseg=16, nseg=5)
    finish("Mossmaw", "Mossmaw.glb")


def build_cinderpeak():
    L.reset()
    bpy.context.scene.name = "Cinderpeak"
    c = L.coll("Cinderpeak_Volcanic")
    root = L.empty("Cinderpeak_Root", (0, 0, 0), c, size=0.5)
    body = L.M("Cin_Basalt", "#3A3439", rough=.42, metallic=.2, coat=.25, bump=.16)
    plate = L.M("Cin_Plate", "#4A4248", rough=.4, metallic=.35, bump=.14)
    belly = L.M("Cin_Belly", "#6E5A50", rough=.5, bump=.1)
    ember = L.mat("Cin_Ember", "#FF7138", emis="#FF7138", emis_str=6.0)
    gold = L.M("Cin_Gold", "#E8A24A", metallic=.8, rough=.3)
    horn = L.M("Cin_Horn", "#5A4E4E", rough=.35, metallic=.2)
    eye = L.mat("Cin_Eye", "#FFB13D", emis="#FF4E4E", emis_str=6.0)
    eyew = L.mat("Cin_EyeWhite", "#160E0E", rough=.2)
    mouth = L.mat("Cin_Mouth", "#FF5A22", emis="#FF4E4E", emis_str=2.0)
    tooth = L.M("Cin_Tooth", "#F2E3C4", rough=.3)

    cin_spine = [(0, -2.00, 1.88), (0, -1.30, 1.86), (0, -0.25, 1.90),
                 (0, 0.65, 2.00), (0, 1.35, 2.22)]
    cin_rx = [0.46, 1.08, 1.18, 1.18, 0.62]
    cin_rz = [0.44, 0.96, 1.04, 1.08, 0.60]
    L.dragon_body("Cin_Torso", cin_spine, cin_rx, cin_rz, body, c, root,
                  sides=14, ridge=0.20, keel=0.14)
    L.belly_plates("Cin_Belly", cin_spine[1:-1], cin_rx[1:-1], cin_rz[1:-1],
                   belly, c, root, count=7)
    L.tube("Cin_Neck", [(0, 1.35, 2.2), (0, 1.6, 2.5), (0, 1.75, 2.72)],
           [.6, .55, .5], body, c, root, sides=11)
    head_cfg = dict(
        body=body, belly=belly, accent=gold, glow=eye, horn=horn,
        mouth=mouth, tooth=tooth, eye_white=eyew,
        cranium=(.54, .56, .46), snout_len=.5, snout_w=.38, jaw_open=.24,
        jaw_z=-.34, eye_x=.34, eye_y=.28, eye_z=.12, eye_r=.09,
        brow_y=.22, brow_z=.26, slit=True,
        cheek_fin=True, cheek_len=.34, cheek_w=.18, cheek_mat=plate,
        nose_horn=True,
        horns=[dict(pts=[(.30, .0, .3), (.5, -.3, .5), (.55, -.6, .38),
                         (.42, -.8, .1)], radii=[.12, .09, .06, .02], mat=horn)],
        crest=[dict(loc=(0, -.2, .3), r=.07, h=.22, rot=(-.4, 0, 0), mat=plate)],
    )
    head, _ = build_head("Cin_Head", (0, 1.98, 2.78), (.04, .04, .03), head_cfg, c, root)
    head.scale = (1.18, 1.18, 1.18)
    # heavy legs
    L.build_leg("Cin_LegFL", -1, (.95, .85, 1.7), (1.18, 1.1, .95),
                (1.15, 1.0, .32), (1.15, 1.25, .14), body, plate, gold, c, root,
                thick=.28, toe_len=.4)
    L.build_leg("Cin_LegFR", 1, (.95, .85, 1.7), (1.18, 1.1, .95),
                (1.15, 1.0, .32), (1.15, 1.25, .14), body, plate, gold, c, root,
                thick=.28, toe_len=.4)
    L.build_leg("Cin_LegBL", -1, (.95, -1.35, 1.65), (1.18, -1.6, .9),
                (1.15, -1.35, .3), (1.15, -1.05, .13), body, plate, gold, c, root,
                thick=.3, toe_len=.42)
    L.build_leg("Cin_LegBR", 1, (.95, -1.35, 1.65), (1.18, -1.6, .9),
                (1.15, -1.35, .3), (1.15, -1.05, .13), body, plate, gold, c, root,
                thick=.3, toe_len=.42)
    # ram horns curling on sides of head
    for side in (-1, 1):
        pts = [(side * .42, 1.98, 3.05), (side * .72, 1.95, 3.0),
               (side * .85, 2.1, 2.85), (side * .78, 2.25, 2.72),
               (side * .6, 2.22, 2.7)]
        L.tube(f"Cin_RamHorn{'L' if side < 0 else 'R'}", pts,
               [.1, .085, .065, .045, .012], horn, c, root, sides=8)
    # small bat wings
    for side in (-1, 1):
        wing(f"Cin_Wing{'L' if side < 0 else 'R'}", side, (.9, .1, 2.4),
             (1.8, .0, 3.0), (2.7, -.2, 3.1),
             [(3.8, .5, 3.15), (3.5, 1.0, 2.65), (3.0, 1.25, 2.3)],
             body, body, ember, c, root, sag=.3, glow_edges=True, bone_r=.11)
    # back armor plates
    for i in range(7):
        y = 1.1 - i * .4
        L.cone(f"Cin_BackPlate{i}", (0, y, 2.7 - abs(y) * .1), .22, .015, .4,
               plate, c, root, verts=4, rot=(-.55, 0, 0), scale=(1, .45, 1))
        L.sphere(f"Cin_PlateEmber{i}", (0, y, 2.92 - abs(y) * .1), .035, ember, c, root,
                 8, 4)
    # magma cracks
    for i, pts in enumerate([
        [(.7, 1.25, 2.3), (.5, 1.4, 2.0), (.65, 1.35, 1.7)],
        [(-.7, 1.2, 2.25), (-.5, 1.38, 1.95), (-.62, 1.3, 1.65)],
        [(1.05, .2, 1.9), (1.22, -.1, 1.7), (1.1, -.35, 1.5)],
        [(-1.05, .15, 1.85), (-1.2, -.12, 1.65), (-1.05, -.4, 1.45)],
        [(.8, -1.3, 2.15), (.95, -1.55, 1.95), (.85, -1.8, 1.75)],
    ]):
        L.tube(f"Cin_Crack{i}", pts, [.03] * len(pts), ember, c, root, sides=5)
    # club tail
    tail = [(0, -2.0, 1.9), (.15, -2.65, 1.95), (.4, -3.2, 1.9), (.6, -3.55, 1.75)]
    L.tube("Cin_Tail", tail, [.42, .34, .26, .2], body, c, root, sides=10)
    L.ico("Cin_TailClub", (.6, -3.65, 1.78), (.38, .4, .3), plate, c, root, sub=2,
          rough=.15)
    for i in range(3):
        L.cone(f"Cin_ClubSpike{i}", (.6, -3.8 + i * .12, 1.95), .06, .003, .3, horn,
               c, root, verts=4, rot=(-.6, 0, 0))
    # gold cuffs
    for nm, p in (("FL", (-1.15, 1.0, .45)), ("FR", (1.15, 1.0, .45)),
                  ("BL", (-1.15, -1.35, .44)), ("BR", (1.15, -1.35, .44))):
        L.torus(f"Cin_Cuff{nm}", p, .22, .04, gold, c, root, mseg=12, nseg=5)
    finish("Cinderpeak", "Cinderpeak.glb")


def build_astraea():
    L.reset()
    bpy.context.scene.name = "Astraea"
    c = L.coll("Astraea_Celestial")
    root = L.empty("Astraea_Root", (0, 0, 0), c, size=0.5)
    body = L.M("Ast_Body", "#C9D8F0", rough=.35, sheen=.4, coat=.3, bump=.05)
    belly = L.M("Ast_Belly", "#EEF2FF", rough=.4, sheen=.5)
    lav = L.M("Ast_Lavender", "#A98BFF", rough=.38, sheen=.45, coat=.2, bump=.04)
    mem = L.M("Ast_Membrane", "#B9C4F2", rough=.36, sheen=.6, bump=.02)
    gold = L.M("Ast_Gold", "#FFD77A", metallic=.85, rough=.25)
    glow = L.mat("Ast_Glow", "#FFF0A6", emis="#FFC24D", emis_str=5.0)
    eye = L.mat("Ast_Eye", "#8CF4FF", emis="#54C8FF", emis_str=7.0)
    eyew = L.mat("Ast_EyeWhite", "#1B2340", rough=.2)
    mouth = L.mat("Ast_Mouth", "#6A4B72", rough=.55)
    tooth = L.M("Ast_Tooth", "#FFF8E6", rough=.25)

    ast_spine = [(0, -2.00, 2.10), (0, -1.30, 2.14), (0, -0.30, 2.20),
                 (0, 0.65, 2.46), (0, 1.35, 2.82)]
    ast_rx = [0.30, 0.64, 0.66, 0.76, 0.40]
    ast_rz = [0.28, 0.68, 0.72, 0.84, 0.40]
    L.dragon_body("Ast_Torso", ast_spine, ast_rx, ast_rz, body, c, root,
                  sides=14, ridge=0.20, keel=0.14)
    L.belly_plates("Ast_Belly", ast_spine[1:-1], ast_rx[1:-1], ast_rz[1:-1],
                   belly, c, root, count=6)
    L.dorsal_spines("Ast_DorsalSpines",
                    [(0, 0.80 - i * 0.45, 2.95 - i * 0.08) for i in range(6)],
                    [0.28, 0.34, 0.30, 0.26, 0.20, 0.16], gold, c, root, lean=0.55)
    L.tube("Ast_Neck", [(0, 1.4, 2.85), (0, 1.58, 3.2), (0, 1.65, 3.5)],
           [.38, .3, .26], body, c, root, sides=11)
    head_cfg = dict(
        body=body, belly=belly, accent=gold, glow=eye, horn=gold,
        mouth=mouth, tooth=tooth, eye_white=eyew,
        cranium=(.38, .44, .36), snout_len=.46, snout_w=.24, jaw_open=.08,
        jaw_z=-.28, eye_x=.27, eye_y=.25, eye_z=.09, eye_r=.09,
        brow_y=.14, brow_z=.18, slit=True,
        cheek_fin=True, cheek_len=.3, cheek_w=.14, cheek_mat=lav,
        nose_horn=True, jewel=True,
        horns=[dict(pts=[(.2, .0, .28), (.3, -.3, .46), (.36, -.62, .4),
                         (.34, -.85, .22)], radii=[.06, .045, .025, .006], mat=gold)],
        crest=[dict(loc=(0, -.15, .3), r=.04, h=.16, rot=(-.4, 0, 0), mat=gold)],
    )
    head, _ = build_head("Ast_Head", (0, 1.88, 3.55), (.05, .05, .05), head_cfg, c, root)
    head.scale = (1.1, 1.1, 1.1)
    # crown star
    L.torus("Ast_Halo", (0, 1.72, 3.95), .46, .02, glow, c, root,
            rot=(PI / 2 + .2, 0, 0), mseg=20, nseg=5)
    for i in range(5):
        a = -PI / 2 + i * PI * .5
        L.cone(f"Ast_HaloRay{i}", (math.cos(a) * .46, 1.73, 3.95 + math.sin(a) * .46),
               .025, .002, .2, glow, c, root, verts=4,
               rot=(0, 0, a))
    # slender legs
    L.build_leg("Ast_LegFL", -1, (.6, .72, 2.15), (.78, .98, 1.3),
                (.76, .95, .4), (.76, 1.18, .14), body, belly, gold, c, root,
                thick=.14, toe_len=.26)
    L.build_leg("Ast_LegFR", 1, (.6, .72, 2.15), (.85, 1.12, 1.45),
                (.82, 1.38, .82), (.78, 1.55, .6), body, belly, gold, c, root,
                thick=.14, toe_len=.26, raised=True)
    L.build_leg("Ast_LegBL", -1, (.58, -1.3, 2.02), (.75, -1.52, 1.18),
                (.73, -1.32, .36), (.73, -1.08, .13), body, belly, gold, c, root,
                thick=.15, toe_len=.28)
    L.build_leg("Ast_LegBR", 1, (.58, -1.3, 2.02), (.75, -1.52, 1.18),
                (.73, -1.32, .36), (.73, -1.08, .13), body, belly, gold, c, root,
                thick=.15, toe_len=.28)
    # big star wings
    for side in (-1, 1):
        wing(f"Ast_Wing{'L' if side < 0 else 'R'}", side, (.65, .3, 2.9),
             (1.7, .3, 3.9), (3.1, -.05, 4.25),
             [(5.3, -.8, 4.35), (4.95, -1.5, 3.75), (4.3, -1.9, 3.1),
              (3.65, -2.05, 2.6)], body, mem, gold, c, root, sag=.24,
             glow_edges=True, bone_r=.07)
        # stars on membrane
        for i in range(4):
            t = .25 + i * .18
            sx = side * (3.3 + i * .45)
            sy = -.9 - i * .2
            sz = 4.1 - i * .3
            L.sphere(f"Ast_WingStar{side}{i}", (sx, sy, sz), .07, glow, c, root, 8, 4)
            for k in range(4):
                a = k * PI / 2
                L.tube(f"Ast_WingStarRay{side}{i}_{k}",
                       [(sx, sy, sz), (sx + math.cos(a) * .16, sy, sz + math.sin(a) * .16)],
                       [.016, .003], glow, c, root, sides=4)
    # long tail with star fan
    tail = [(0, -2.0, 2.1), (.15, -2.8, 2.2), (.4, -3.5, 2.25),
            (.7, -4.1, 2.15), (.95, -4.55, 1.95)]
    L.tube("Ast_Tail", tail, [.26, .21, .16, .12, .08], body, c, root, sides=9)
    for i in range(5):
        a = -PI / 2 + (i - 2) * .3
        L.tube(f"Ast_TailStar{i}", [(.95, -4.55, 1.95),
                                    (.95 + math.cos(a) * .48, -4.55, 1.95 + math.sin(a) * .48)],
               [.03, .004], glow, c, root, sides=4)
    L.sphere("Ast_TailCore", (.95, -4.55, 1.95), .09, glow, c, root, 10, 5)
    # star crown on antler-like stems
    for side in (-1, 1):
        L.tube(f"Ast_CrownStem{'L' if side < 0 else 'R'}",
               [(side * .3, 1.9, 3.8), (side * .55, 1.8, 4.15), (side * .7, 1.75, 4.3)],
               [.04, .028, .012], gold, c, root, sides=5)
        L.sphere(f"Ast_CrownStar{'L' if side < 0 else 'R'}", (side * .7, 1.75, 4.3),
                 .10, glow, c, root, 10, 5)
    # chest gem and collar
    L.crystal("Ast_ChestGem", (0, 1.5, 2.55), .07, .2, eye, c, root,
              rot=(PI / 2, 0, 0))
    L.torus("Ast_Collar", (0, 1.32, 2.78), .38, .022, gold, c, root,
            rot=(PI / 2 - .22, 0, 0), mseg=16, nseg=5)
    # hovering motes
    for i in range(7):
        a = L.TAU * i / 7
        L.sphere(f"Ast_Mote{i}", (math.cos(a) * 1.4, -.4 + math.sin(a) * 1.5,
                                  2.8 + math.sin(a * 2) * .6), .03, glow, c, root, 8, 4)
    finish("Astraea", "Astraea.glb")


if __name__ == "__main__":
    build_mossmaw()
    build_cinderpeak()
    build_astraea()
