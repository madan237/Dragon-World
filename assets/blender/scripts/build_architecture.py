"""Build the modular kingdom architecture kit."""
import bpy
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dk_lib as L

PI = math.pi


def mats():
    stone = L.M("Arch_Stone", "#E8DCC0", rough=.55, bump=.1)
    stone2 = L.M("Arch_StoneDark", "#C9B68F", rough=.6, bump=.12)
    trim = L.M("Arch_Gold", "#F5C451", metallic=.8, rough=.28)
    roof = L.M("Arch_Roof", "#2F8FA6", rough=.42, metallic=.15, bump=.06)
    roof2 = L.M("Arch_RoofDeep", "#1F6478", rough=.4, metallic=.2)
    wood = L.M("Arch_Wood", "#8A5A38", rough=.62, bump=.18)
    cloth = L.M("Arch_Banner", "#FF7A59", rough=.6, sheen=.3)
    glow = L.mat("Arch_WindowGlow", "#FFD77A", emis="#FFC24D", emis_str=4.0)
    rune = L.mat("Arch_RuneGlow", "#8CF4FF", emis="#54C8FF", emis_str=4.5)
    portal = L.mat("Arch_Portal", "#B18CFF", emis="#A879FF", emis_str=3.0)
    dark = L.M("Arch_Iron", "#3A3A46", metallic=.6, rough=.35)
    leaf = L.M("Arch_Vine", "#4E8E4E", rough=.5, bump=.1)
    return dict(stone=stone, stone2=stone2, trim=trim, roof=roof, roof2=roof2,
                wood=wood, cloth=cloth, glow=glow, rune=rune, portal=portal,
                dark=dark, leaf=leaf)


def roof(name, loc, radius, height, m, c, seg=16, scale=(1, 1, 1), finial=True,
         trim=None):
    prof = [(0, 0), (radius * .98, .06), (radius * .8, .28), (radius * .45, .68),
            (radius * .14, .92), (0, 1.0)]
    L.lathe(name, prof, m, c, seg=seg, loc=loc, scale=(scale[0], scale[1], height * scale[2]),
            smooth=True)
    if finial:
        L.sphere(name + "_Finial", (loc[0], loc[1], loc[2] + height * scale[2] + .06),
                 .09, trim or m, c, seg=10, ring=5)
        L.cone(name + "_Spike", (loc[0], loc[1], loc[2] + height * scale[2] + .28),
               .05, .002, .4, trim or m, c, verts=6)


def window(name, loc, w, h, m, c, frame=None, rot=(0, 0, 0)):
    L.box(name, loc, (w, .06, h), m, c, rot=rot, bevel=.02)
    if frame:
        L.box(name + "_Frame", (loc[0], loc[1] - .02, loc[2]), (w + .12, .05, h + .12),
              frame, c, rot=rot, bevel=.02)


def banner(name, loc, w, h, m, c, rot=(0, 0, 0), pole=False):
    if pole:
        L.cyl(name + "_Pole", (loc[0], loc[1], loc[2] + h * .5), .035, h + .4, L.M(
            "Arch_Pole", "#5A4632", rough=.6), c, verts=8)
    verts = [(-w / 2, 0, 0), (w / 2, 0, 0), (w / 2, 0, -h), (0, 0, -h * .78),
             (-w / 2, 0, -h)]
    faces = [(0, 1, 2, 3, 4)]
    o = L.mesh_obj(name, verts, faces, m, c, smooth=False)
    md = o.modifiers.new("Solidify", "SOLIDIFY")
    md.thickness = .02
    o.location = loc
    o.rotation_euler = rot
    return o


def crenels(name, x, y, z, w, d, m, c, count=5):
    for i in range(count):
        L.box(f"{name}_{i}", (x - w / 2 + w * (i + .5) / count, y, z + .18),
              (w / count * .55, d, .36), m, c, bevel=.03)


def tower(name, x, y, r, h, roof_h, M, c, seg=16, banner_side=1):
    L.cyl(name, (x, y, h / 2), r, h, M["stone"], c, verts=seg)
    L.cyl(name + "_Base", (x, y, .25), r * 1.12, .5, M["stone2"], c, verts=seg)
    L.torus(name + "_Band", (x, y, h * .72), r * 1.03, .06, M["trim"], c,
            mseg=16, nseg=5)
    # windows
    for k in range(4):
        a = PI / 2 * k + PI / 4
        wx = x + math.cos(a) * (r + .02)
        wy = y + math.sin(a) * (r + .02)
        window(f"{name}_Win{k}", (wx, wy, h * .52), .22, .5, M["glow"], c,
               M["trim"], rot=(0, 0, a + PI / 2))
    # crenellations
    for k in range(8):
        a = L.TAU * k / 8
        L.box(f"{name}_Cren{k}", (x + math.cos(a) * r * .95, y + math.sin(a) * r * .95,
                                  h + .16), (.22, .22, .36), M["stone"], c, bevel=.02)
    roof(name + "_Roof", (x, y, h + .28), r * 1.15, roof_h, M["roof"], c, seg=seg,
         finial=True, trim=M["trim"])
    banner(f"{name}_Banner", (x + banner_side * r * .98, y, h * .95), .55, 1.3,
           M["cloth"], c, rot=(0, 0, 0))


def wall(name, loc, dims, M, c, windows=True):
    L.box(name, loc, dims, M["stone"], c, bevel=.05)
    if windows:
        n = max(2, int(dims[0] / 1.4))
        for i in range(n):
            wx = loc[0] - dims[0] / 2 + dims[0] * (i + .5) / n
            window(f"{name}_Win{i}", (wx, loc[1] - dims[1] / 2 - .02, loc[2] + .2),
                   .26, .62, M["glow"], c, M["trim"])
        # crenellations along front
        for i in range(n):
            wx = loc[0] - dims[0] / 2 + dims[0] * (i + .5) / n
            L.box(f"{name}_Cren{i}", (wx, loc[1] - dims[1] / 2 + .2, loc[2] + dims[2] / 2 + .16),
                  (.3, .32, .32), M["stone"], c, bevel=.02)


def castle(tier, M, c):
    base = 4 + tier * 1.4
    L.box(f"Castle_T{tier}_Base", (0, 0, .2), (base, base * .9, .4), M["stone2"], c,
          bevel=.12)
    L.box(f"Castle_T{tier}_Steps", (0, -base * .48, .1), (base * .45, .7, .2),
          M["stone"], c, bevel=.04)
    if tier == 1:
        wall("Castle_T1_Hall", (0, 0, 1.9), (5.2, 3.6, 3.0), M, c)
        roof("Castle_T1_Roof", (0, 0, 3.45), 3.4, 2.0, M["roof"], c, seg=4,
             scale=(1.0, .75, 1.0))
        tower("Castle_T1_TowerL", -2.9, 1.0, .62, 4.0, 1.8, M, c, 12, -1)
        tower("Castle_T1_TowerR", 2.9, 1.0, .62, 4.0, 1.8, M, c, 12, 1)
        L.box("Castle_T1_Door", (0, -1.83, 1.15), (1.1, .12, 1.9), M["wood"], c,
              bevel=.06)
        window("Castle_T1_DoorWin", (0, -1.92, 2.05), .5, .5, M["glow"], c, M["trim"])
        banner("Castle_T1_BannerL", (-1.6, -1.84, 3.2), .6, 1.4, M["cloth"], c)
        banner("Castle_T1_BannerR", (1.6, -1.84, 3.2), .6, 1.4, M["cloth"], c)
        L.torus("Castle_T1_Crest", (0, -1.87, 3.0), .42, .04, M["trim"], c,
                rot=(PI / 2, 0, 0), mseg=18, nseg=5)
    elif tier == 2:
        wall("Castle_T2_Hall", (0, 0, 2.3), (6.8, 4.4, 3.8), M, c)
        roof("Castle_T2_Roof", (0, 0, 4.2), 4.3, 2.5, M["roof"], c, seg=4,
             scale=(1.0, .8, 1.0))
        for sx in (-1, 1):
            wall(f"Castle_T2_Wing{sx}", (sx * 4.6, .6, 1.9), (2.4, 3.0, 3.0), M, c)
            roof(f"Castle_T2_WingRoof{sx}", (sx * 4.6, .6, 3.4), 1.8, 1.5,
                 M["roof2"], c, seg=4, scale=(1, 1.1, 1))
            tower(f"Castle_T2_Tower{sx}", sx * 4.9, -1.3, .75, 5.4, 2.1, M, c, 14, sx)
            tower(f"Castle_T2_Back{sx}", sx * 2.8, 2.4, .55, 4.6, 1.8, M, c, 12, sx)
        L.box("Castle_T2_Gate", (0, -2.25, 2.4), (2.0, .8, 4.8), M["stone2"], c,
              bevel=.08)
        L.box("Castle_T2_Door", (0, -2.68, 1.25), (1.2, .12, 2.0), M["wood"], c,
              bevel=.08)
        window("Castle_T2_DoorWin", (0, -2.76, 2.25), .6, .55, M["glow"], c, M["trim"])
        for i, sx in enumerate((-1, 1)):
            banner(f"Castle_T2_Banner{i}", (sx * 1.2, -2.72, 4.4), .65, 1.6,
                   M["cloth"], c)
        L.crystal("Castle_T2_Crest", (0, -2.4, 5.4), .16, .55, M["glow"], c,
                  rot=(PI / 2, 0, 0), sides=6)
    else:
        wall("Castle_T3_Keep", (0, .2, 3.0), (7.6, 5.2, 5.2), M, c)
        roof("Castle_T3_Roof", (0, .2, 5.6), 5.2, 3.4, M["roof"], c, seg=4,
             scale=(1, .82, 1))
        for sx in (-1, 1):
            wall(f"Castle_T3_Wing{sx}", (sx * 5.4, .8, 2.4), (3.2, 3.8, 3.8), M, c)
            roof(f"Castle_T3_WingRoof{sx}", (sx * 5.4, .8, 4.3), 2.4, 2.0,
                 M["roof2"], c, seg=4, scale=(1, 1.15, 1))
            tower(f"Castle_T3_Front{sx}", sx * 5.4, -2.0, .95, 7.2, 2.8, M, c, 16, sx)
            tower(f"Castle_T3_Back{sx}", sx * 3.4, 3.2, .72, 6.2, 2.4, M, c, 14, sx)
            tower(f"Castle_T3_Mid{sx}", sx * 7.2, 1.0, .6, 5.2, 2.0, M, c, 12, sx)
            # flying buttress
            L.tube(f"Castle_T3_Buttress{sx}",
                   [(sx * 3.8, 2.2, 4.8), (sx * 5.2, 2.6, 4.1), (sx * 6.4, 2.2, 3.3)],
                   [.16, .12, .1], M["stone2"], c, sides=7)
        L.box("Castle_T3_Gate", (0, -2.85, 3.0), (2.8, .9, 6.0), M["stone2"], c,
              bevel=.1)
        L.box("Castle_T3_Door", (0, -3.34, 1.6), (1.6, .12, 2.6), M["wood"], c,
              bevel=.1)
        L.torus("Castle_T3_DoorArch", (0, -3.36, 2.9), .8, .08, M["trim"], c,
                rot=(PI / 2, 0, 0), mseg=18, nseg=5)
        window("Castle_T3_DoorWin", (0, -3.4, 3.1), .7, .7, M["glow"], c, M["trim"])
        for i, sx in enumerate((-1, 1)):
            banner(f"Castle_T3_Banner{i}", (sx * 1.7, -3.32, 5.5), .8, 2.0,
                   M["cloth"], c)
            L.cone(f"Castle_T3_Spire{i}", (sx * 5.4, -2.0, 10.3), .12, .002, 1.2,
                   M["trim"], c, verts=6)
        L.crystal("Castle_T3_Crown", (0, -3.0, 7.0), .22, .8, M["glow"], c,
                  rot=(PI / 2, 0, 0), sides=6)
        # courtyard lamps
        for sx in (-1, 1):
            L.cyl(f"Castle_T3_LampPole{sx}", (sx * 2.0, -3.7, .9), .06, 1.8,
                  M["dark"], c, verts=8)
            L.sphere(f"Castle_T3_Lamp{sx}", (sx * 2.0, -3.7, 1.9), .16, M["glow"], c,
                     seg=10, ring=5)
    # foundation trim
    L.torus(f"Castle_T{tier}_BaseTrim", (0, 0, .42), base * .52, .05, M["trim"], c,
            rot=(0, 0, 0), mseg=20, nseg=5, scale=(1, .9, 1))


def gazebo(M, c):
    L.cyl("Gazebo_Base", (0, 0, .22), 3.1, .44, M["stone2"], c, verts=20)
    L.cyl("Gazebo_Floor", (0, 0, .5), 2.8, .16, M["stone"], c, verts=20)
    for i in range(6):
        a = L.TAU * i / 6
        x, y = math.cos(a) * 2.35, math.sin(a) * 2.35
        L.cyl(f"Gazebo_Col{i}", (x, y, 2.0), .17, 3.0, M["stone"], c, verts=10)
        L.torus(f"Gazebo_ColBase{i}", (x, y, .6), .22, .05, M["trim"], c,
                mseg=10, nseg=5)
        L.torus(f"Gazebo_ColCap{i}", (x, y, 3.5), .24, .05, M["trim"], c,
                mseg=10, nseg=5)
        # hanging lantern
        L.cyl(f"Gazebo_LanternChain{i}", (x, y, 3.2), .015, .5, M["dark"], c, verts=6)
        L.sphere(f"Gazebo_Lantern{i}", (x, y, 2.9), .14, M["glow"], c, seg=10, ring=5)
    L.cyl("Gazebo_Ring", (0, 0, 3.6), 2.55, .2, M["stone2"], c, verts=24)
    prof = [(2.7, 0), (2.55, .35), (2.1, .9), (1.4, 1.35), (.6, 1.6), (0, 1.7)]
    L.lathe("Gazebo_Dome", prof, M["roof"], c, seg=24, loc=(0, 0, 3.65))
    L.torus("Gazebo_DomeBand", (0, 0, 3.85), 2.62, .05, M["trim"], c, mseg=24, nseg=5)
    L.sphere("Gazebo_Finial", (0, 0, 5.45), .18, M["trim"], c, seg=12, ring=6)
    L.cone("Gazebo_FinialSpike", (0, 0, 5.8), .07, .002, .5, M["trim"], c, verts=6)
    # central egg pedestal
    L.cyl("Gazebo_Pedestal", (0, 0, .95), .55, .9, M["stone2"], c, verts=12)
    L.torus("Gazebo_PedestalRim", (0, 0, 1.4), .58, .05, M["trim"], c, mseg=16, nseg=5)
    L.sphere("Gazebo_Egg", (0, 0, 1.85), (.3, .3, .45), M["glow"], c, seg=18, ring=9)
    L.torus("Gazebo_EggBand", (0, 0, 1.9), .32, .035, M["trim"], c, mseg=16, nseg=5)
    # vines
    for i in range(4):
        a = L.TAU * i / 4 + .3
        L.tube(f"Gazebo_Vine{i}", [(math.cos(a) * 2.5, math.sin(a) * 2.5, 3.4),
                                   (math.cos(a) * 2.2, math.sin(a) * 2.2, 2.6),
                                   (math.cos(a) * 2.5, math.sin(a) * 2.5, 1.9)],
               [.03, .025, .01], M["leaf"], c, sides=5)
    for i in range(4):
        L.cone(f"Gazebo_Flag{i}", (math.cos(i * 1.5) * 2.5, math.sin(i * 1.5) * 2.5, 3.8),
               .25, .0, .4, M["cloth"], c, verts=3, rot=(0, 0, i * 1.5))


def treadmill(M, c):
    L.box("Tread_Base", (0, 0, .18), (6.4, 2.6, .36), M["stone2"], c, bevel=.08)
    L.box("Tread_Belt", (0, 0, .52), (5.2, 1.5, .22), M["dark"], c, bevel=.1)
    for i in range(8):
        L.box(f"Tread_Slat{i}", (-2.3 + i * .66, 0, .65), (.5, 1.45, .06),
              M["stone"], c, bevel=.02)
    for sy in (-1, 1):
        L.box(f"Tread_Frame{sy}", (0, sy * .95, 1.05), (5.4, .18, .9), M["wood"], c,
              bevel=.05)
        L.cyl(f"Tread_Roller{sy}", (0, sy * .9, .55), .18, 5.2, M["dark"], c,
              verts=12, rot=(0, PI / 2, 0))
        for sx in (-1, 1):
            L.cyl(f"Tread_Post{sy}{sx}", (sx * 2.55, sy * .95, 1.55), .1, 2.1,
                  M["wood"], c, verts=8)
            L.torus(f"Tread_PostTrim{sy}{sx}", (sx * 2.55, sy * .95, 2.3), .14, .035,
                    M["trim"], c, mseg=10, nseg=5)
    L.box("Tread_Console", (0, -.95, 2.2), (1.8, .25, 1.1), M["stone"], c, bevel=.06)
    L.box("Tread_Screen", (0, -1.1, 2.35), (1.3, .04, .7), M["glow"], c, bevel=.02)
    L.box("Tread_ScreenFrame", (0, -1.08, 2.35), (1.5, .05, .9), M["trim"], c, bevel=.03)
    L.cone("Tread_Finial", (0, -.95, 3.0), .12, .002, .5, M["trim"], c, verts=6)
    for sx in (-1, 1):
        banner(f"Tread_Banner{sx}", (sx * 2.9, -1.05, 2.5), .6, 1.4, M["cloth"], c)
        L.cyl(f"Tread_BannerPole{sx}", (sx * 2.9, -1.05, 3.0), .03, 2.2, M["wood"], c,
              verts=6)


def arch_frame(name, loc, radius, tube_r, m, c, depth=0.0):
    pts = []
    for i in range(13):
        a = PI - PI * i / 12
        pts.append((loc[0] + math.cos(a) * radius, loc[1] + depth,
                    loc[2] + math.sin(a) * radius))
    L.tube(name, pts, tube_r, m, c, sides=8)
    for sx in (-1, 1):
        L.cyl(f"{name}_Post{sx}", (loc[0] + sx * radius, loc[1] + depth,
                                   loc[2] - radius * .45), tube_r * 1.4,
              radius * 1.1, m, c, verts=10)


def sanctuary_gate(M, c):
    L.box("Gate_Base", (0, 0, .25), (8.0, 2.8, .5), M["stone2"], c, bevel=.1)
    for i in range(3):
        L.box(f"Gate_Step{i}", (0, -1.8 - i * .35, .12 - i * .04),
              (6.0 - i * .6, .5, .24), M["stone"], c, bevel=.03)
    for sx in (-1, 1):
        L.box(f"Gate_Pillar{sx}", (sx * 3.0, 0, 3.3), (1.2, 1.4, 6.2), M["stone"], c,
              bevel=.1)
        L.box(f"Gate_PillarBase{sx}", (sx * 3.0, 0, .55), (1.6, 1.8, 1.1), M["stone2"],
              c, bevel=.08)
        L.torus(f"Gate_PillarBand{sx}", (sx * 3.0, 0, 4.2), .72, .06, M["trim"], c,
                rot=(PI / 2, 0, 0), mseg=16, nseg=5)
        for k in range(3):
            L.sphere(f"Gate_Rune{sx}{k}", (sx * 3.0, -0.73, 2.0 + k * .8), .07,
                     M["rune"], c, seg=8, ring=4)
        banner(f"Gate_Banner{sx}", (sx * 2.2, -.7, 5.8), .7, 1.8, M["cloth"], c)
    arch_frame("Gate_Arch", (0, 0, 4.6), 2.6, .28, M["stone"], c, depth=0)
    L.torus("Gate_ArchTrim", (0, 0, 4.6), 2.6, .07, M["trim"], c,
            rot=(PI / 2, 0, 0), mseg=24, nseg=5)
    # hanging sanctuary seal
    L.sphere("Gate_Seal", (0, 0, 4.3), (.55, .12, .55), M["rune"], c, seg=16, ring=8)
    L.torus("Gate_SealRing", (0, 0, 4.3), .62, .05, M["trim"], c,
            rot=(PI / 2, 0, 0), mseg=18, nseg=5)
    # braziers
    for sx in (-1, 1):
        L.cyl(f"Gate_Brazier{sx}", (sx * 4.3, -1.2, .7), .28, 1.2, M["stone2"], c,
              verts=10)
        L.cone(f"Gate_BrazierBowl{sx}", (sx * 4.3, -1.2, 1.45), .45, .18, .3,
               M["trim"], c, verts=12)
        L.sphere(f"Gate_Flame{sx}", (sx * 4.3, -1.2, 1.7), .16, M["glow"], c, seg=10, ring=5)
    # vines
    for i in range(5):
        a = L.TAU * i / 5
        L.tube(f"Gate_Vine{i}", [(math.cos(a) * 3.0, -.75, 5.6),
                                 (math.cos(a) * 2.6, -.8, 4.2),
                                 (math.cos(a) * 2.2, -.7, 3.0)],
               [.03, .02, .008], M["leaf"], c, sides=4)


def colosseum_portal(M, c):
    L.cyl("Colo_Base", (0, 0, .25), 4.6, .5, M["stone2"], c, verts=20)
    for i in range(3):
        L.cyl(f"Colo_Step{i}", (0, 0, .62 + i * .16), 4.0 - i * .5, .18,
              M["stone"], c, verts=20)
    L.torus("Colo_Ring", (0, 0, 4.4), 2.9, .34, M["stone"], c,
            rot=(PI / 2, 0, 0), mseg=28, nseg=8, scale=(1, 1.25, 1))
    L.torus("Colo_RingTrim", (0, 0, 4.4), 3.15, .09, M["trim"], c,
            rot=(PI / 2, 0, 0), mseg=28, nseg=5, scale=(1, 1.25, 1))
    # portal surface
    L.lathe("Colo_PortalSurface", [(0, 0), (2.6, 0), (2.6, .02), (0, .02)],
            M["portal"], c, seg=28, loc=(0, 0, 4.4), rot=(PI / 2, 0, 0),
            scale=(1, 1.25, 1))
    for i in range(8):
        a = L.TAU * i / 8
        L.cone(f"Colo_Spike{i}", (math.cos(a) * 3.05, math.sin(a) * 3.05, 4.4),
               .16, .002, .9, M["stone2"], c, verts=4,
               rot=(math.sin(a) * 1.3, math.cos(a) * 1.3, 0))
        L.sphere(f"Colo_Rune{i}", (math.cos(a) * 2.95, math.sin(a) * 2.95, 4.4),
                 .08, M["rune"], c, seg=8, ring=4)
    for sx in (-1, 1):
        L.box(f"Colo_Pillar{sx}", (sx * 3.9, 0, 2.6), (1.0, 1.0, 4.4), M["stone"], c,
              bevel=.08)
        L.cone(f"Colo_PillarSpike{sx}", (sx * 3.9, 0, 5.2), .18, .002, .9,
               M["trim"], c, verts=5)
        banner(f"Colo_Banner{sx}", (sx * 3.9, -.55, 4.5), .65, 1.6, M["cloth"], c)
    # lava / energy braziers
    for sx in (-1, 1):
        L.cyl(f"Colo_Brazier{sx}", (sx * 4.8, -1.8, .6), .25, 1.0, M["stone2"], c,
              verts=8)
        L.sphere(f"Colo_Flame{sx}", (sx * 4.8, -1.8, 1.25), .17, M["portal"], c, seg=10, ring=5)


def divine_summit_nest(M, c):
    """Single high-altitude Divine Dragon Summit Nest & Supreme Egg Altar."""
    # Stepped octagonal summit dais
    L.cyl("Summit_Base0", (0, 0, .25), 5.6, .5, M["stone2"], c, verts=8)
    L.cyl("Summit_Base1", (0, 0, .65), 4.6, .35, M["stone"], c, verts=8)
    L.cyl("Summit_Base2", (0, 0, .98), 3.6, .32, M["stone2"], c, verts=16)
    L.torus("Summit_GoldRingOuter", (0, 0, 1.15), 3.7, .08, M["trim"], c, mseg=24, nseg=5)
    L.torus("Summit_RuneRing", (0, 0, 1.16), 2.8, .06, M["rune"], c, mseg=24, nseg=5)
    # Central Supreme Egg cradle
    L.cyl("Summit_Cradle", (0, 0, 1.42), 1.65, .56, M["stone"], c, verts=16)
    L.torus("Summit_CradleRim", (0, 0, 1.72), 1.72, .12, M["trim"], c, mseg=20, nseg=6)
    L.torus("Summit_CradleGlow", (0, 0, 1.74), 1.38, .05, M["glow"], c, mseg=20, nseg=5)
    # 6 curving dragon-wing monolith ribs embracing the nest
    for i in range(6):
        a = L.TAU * i / 6
        ca, sa = math.cos(a), math.sin(a)
        pts = [
            (ca * 3.8, sa * 3.8, 0.9),
            (ca * 4.5, sa * 4.5, 2.8),
            (ca * 4.1, sa * 4.1, 4.9),
            (ca * 2.9, sa * 2.9, 6.4),
        ]
        L.tube(f"Summit_WingRib{i}", pts, [0.46, 0.36, 0.24, 0.08], M["stone"], c, sides=6)
        L.crystal(f"Summit_Spire{i}", (ca * 2.9, sa * 2.9, 6.35), 0.16, 0.85,
                  M["glow"] if i % 2 == 0 else M["rune"], c,
                  rot=(sa * 0.28, -ca * 0.28, 0), sides=6)
        # Brazier at each rib base
        L.cyl(f"Summit_Brazier{i}", (ca * 4.9, sa * 4.9, 0.8), 0.28, 1.0, M["stone2"], c, verts=8)
        L.sphere(f"Summit_Flame{i}", (ca * 4.9, sa * 4.9, 1.42), 0.22, M["glow"], c, seg=10, ring=5)
    # Hovering celestial halo crown above the nest
    L.torus("Summit_CrownHalo", (0, 0, 6.9), 2.4, 0.08, M["trim"], c, mseg=28, nseg=5)
    L.torus("Summit_CrownRune", (0, 0, 6.9), 2.1, 0.04, M["portal"], c, mseg=24, nseg=5)


def main():
    L.reset()
    bpy.context.scene.name = "Architecture_Kit"
    kit = bpy.data.collections.new("Architecture_Kit")
    bpy.context.scene.collection.children.link(kit)
    M = mats()
    builders = [("Castle_Tier1", lambda c: castle(1, M, c)),
                ("Castle_Tier2", lambda c: castle(2, M, c)),
                ("Castle_Tier3", lambda c: castle(3, M, c)),
                ("Hatchery_Gazebo", lambda c: gazebo(M, c)),
                ("Treadmill_Station", lambda c: treadmill(M, c)),
                ("Sanctuary_Gate", lambda c: sanctuary_gate(M, c)),
                ("Colosseum_Portal", lambda c: colosseum_portal(M, c)),
                ("Divine_Summit_Nest", lambda c: divine_summit_nest(M, c))]
    x = 0
    for name, fn in builders:
        c = bpy.data.collections.new(name)
        kit.children.link(c)
        fn(c)
        objs = list(c.objects)
        bpy.context.view_layer.update()
        print("ARCH", name, "tris", L.evaluated_tris(objs),
              "dims", tuple(round(v, 2) for v in (L.scene_bounds(objs)[1] - L.scene_bounds(objs)[0])))
        L.export_glb(os.path.join(L.EXP, name + ".glb"), objs=objs)
        span = L.scene_bounds(objs)[1].x - L.scene_bounds(objs)[0].x
        for o in objs:
            if o.parent is None:
                o.location.x += x
        x += span + 4.0
    L.save_blend(os.path.join(L.SRC, "Architecture_Kit.blend"))


if __name__ == "__main__":
    main()
