"""Build the vegetation / landmark kit."""
import bpy
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dk_lib as L

PI = math.pi


def trunk(name, pts, radii, m, c, sides=9):
    L.tube(name, pts, radii, m, c, sides=sides)
    for i, p in enumerate(pts[1:], 1):
        L.sphere(f"{name}_Node{i}", p, radii[i] * 1.1, m, c, seg=8, ring=4)


def broadleaf(M, c):
    trunk("Tree_Broadleaf_Trunk", [(0, 0, 0), (0, .05, 2.0), (.1, .1, 3.4),
                                   (.15, .05, 4.3)], [.45, .32, .22, .12], M["bark"], c)
    for i in range(5):
        a = L.TAU * i / 5
        L.tube(f"Tree_Broadleaf_Branch{i}",
               [(.1, .05, 3.2), (math.cos(a) * 1.1, .05 + math.sin(a) * .9, 4.1),
                (math.cos(a) * 1.8, .05 + math.sin(a) * 1.4, 4.7)],
               [.14, .09, .03], M["bark"], c, sides=6)
    canopy = [(0, 0, 5.5, 1.7), (1.2, .6, 5.1, 1.3), (-1.3, .3, 5.2, 1.25),
              (.4, -1.2, 5.0, 1.2), (-.5, 1.2, 5.3, 1.15), (.9, 1.2, 5.6, 1.0),
              (-1.0, -.9, 5.6, 1.0)]
    for i, (x, y, z, r) in enumerate(canopy):
        L.ico(f"Tree_Broadleaf_Canopy{i}", (x, y, z), (r, r * .9, r * .78),
              M["leaf"] if i % 2 else M["leaf2"], c, sub=2, rough=.18)
    for i in range(5):
        a = L.TAU * i / 5 + .4
        L.leaf(f"Tree_Broadleaf_Leaf{i}", (math.cos(a) * 1.9, math.sin(a) * 1.9, 4.9),
               .5, .22, M["leaf2"], c, rot=(math.radians(55), 0, a))


def fern_tree(M, c):
    trunk("Tree_Fern_Trunk", [(0, 0, 0), (0, 0, 2.2), (.1, 0, 4.3), (0, 0, 5.4)],
          [.35, .26, .16, .08], M["bark"], c)
    for tier in range(4):
        z = 3.2 + tier * .9
        r = 1.6 - tier * .18
        n = 9 - tier
        for i in range(n):
            a = L.TAU * i / n + tier * .35
            L.leaf(f"Tree_Fern_Frond{tier}_{i}",
                   (math.cos(a) * .1, math.sin(a) * .1, z),
                   r * 1.25, .38, M["leaf"] if i % 2 else M["leaf2"], c,
                   rot=(math.radians(28 + tier * 8), 0, a - PI / 2))
            # fern leaflets
            for k in range(3):
                d = .45 + k * .28
                L.leaf(f"Tree_Fern_Leaflet{tier}_{i}_{k}",
                       (math.cos(a) * d, math.sin(a) * d, z + .15 + k * .06),
                       .35, .12, M["leaf2"], c,
                       rot=(math.radians(55), 0, a - PI / 2 + (k - 1) * .5))
    L.leaf("Tree_Fern_Crown", (0, 0, 5.6), 1.4, .4, M["leaf2"], c,
           rot=(0, 0, 0))


def willow(M, c):
    trunk("Tree_Willow_Trunk", [(0, 0, 0), (.2, 0, 2.2), (.5, .1, 3.8),
                                (.3, .1, 4.7)], [.42, .3, .22, .14], M["bark"], c)
    for i in range(6):
        a = L.TAU * i / 6
        L.tube(f"Tree_Willow_Branch{i}",
               [(.3, .1, 4.1), (math.cos(a) * 1.4, .1 + math.sin(a) * 1.2, 4.8),
                (math.cos(a) * 2.4, .1 + math.sin(a) * 2.0, 4.3)],
               [.12, .08, .03], M["bark"], c, sides=6)
    for i, (x, y, z, r) in enumerate([(0, .1, 5.3, 1.5), (1.3, .5, 5.1, 1.2),
                                      (-1.3, .4, 5.2, 1.15), (.2, -1.2, 5.0, 1.1)]):
        L.ico(f"Tree_Willow_Canopy{i}", (x, y, z), (r, r * .9, r * .55),
              M["leaf"], c, sub=2, rough=.2)
    # drooping curtains
    for i in range(12):
        a = L.TAU * i / 12
        x, y = math.cos(a) * 2.3, .1 + math.sin(a) * 2.0
        L.tube(f"Tree_Willow_Drop{i}", [(x, y, 4.9), (x * 1.02, y * 1.02, 3.6),
                                        (x * 1.06, y * 1.06, 2.4)],
               [.025, .018, .008], M["leaf2"], c, sides=4)
        for k in range(4):
            L.leaf(f"Tree_Willow_Hang{i}_{k}", (x * (1 + k * .01), y, 4.4 - k * .55),
                   .55, .09, M["leaf2"], c, rot=(math.radians(180), 0, a))
    # glowing swamp mushrooms
    for i in range(3):
        x, y = math.cos(i * 2.1) * 1.2, .1 + math.sin(i * 2.1) * 1.0
        L.cyl(f"Tree_Willow_Mush{i}", (x, y, .2), .05, .4, M["bark"], c, verts=6)
        L.sphere(f"Tree_Willow_Glow{i}", (x, y, .42), .12, M["glow"], c, seg=10, ring=5)


def frozen_pine(M, c):
    trunk("Tree_Pine_Trunk", [(0, 0, 0), (0, 0, 2.4), (0, 0, 5.0), (0, 0, 7.6)],
          [.42, .3, .18, .06], M["bark"], c)
    for i in range(5):
        z = 1.8 + i * 1.25
        r = 2.4 - i * .4
        L.cone(f"Tree_Pine_Tier{i}", (0, 0, z), r, r * .18, 1.9, M["leaf"], c,
               verts=12, rot=(0, 0, i * .3))
        L.cone(f"Tree_Pine_Snow{i}", (0, 0, z + .72), r * .78, r * .10, 1.0,
               M["snow"], c, verts=12, rot=(0, 0, i * .3))
    L.cone("Tree_Pine_Top", (0, 0, 8.1), .45, .01, 1.0, M["leaf"], c, verts=10)
    L.sphere("Tree_Pine_Star", (0, 0, 8.75), .16, M["glow"], c, seg=10, ring=5)


def celestial(M, c):
    trunk("Tree_Celestial_Trunk", [(0, 0, 0), (.05, 0, 2.3), (.15, .1, 4.2),
                                   (.1, 0, 5.2)], [.34, .26, .16, .08], M["bark"], c)
    for i in range(6):
        a = L.TAU * i / 6
        L.tube(f"Tree_Celestial_Branch{i}",
               [(.1, 0, 4.0), (math.cos(a) * 1.2, math.sin(a) * 1.1, 4.8),
                (math.cos(a) * 2.0, math.sin(a) * 1.7, 5.3)],
               [.1, .06, .02], M["bark"], c, sides=6)
    for i in range(14):
        a = L.TAU * i / 14
        r = 1.0 + (i % 3) * .55
        x, y, z = math.cos(a) * r, math.sin(a) * r, 5.0 + (i % 4) * .35
        # 5 petal blossom
        for k in range(5):
            b = L.TAU * k / 5
            L.leaf(f"Tree_Celestial_Petal{i}_{k}",
                   (x + math.cos(b) * .12, y + math.sin(b) * .12, z),
                   .32, .16, M["blossom"], c,
                   rot=(math.radians(90), 0, b))
        L.sphere(f"Tree_Celestial_Core{i}", (x, y, z + .06), .07, M["glow"], c,
                 seg=8, ring=4)
    for i in range(6):
        a = L.TAU * i / 6
        L.sphere(f"Tree_Celestial_Orb{i}", (math.cos(a) * 1.8, math.sin(a) * 1.8,
                                            5.8 + (i % 3) * .3), .06, M["glow"], c,
                 seg=8, ring=4)
    L.sphere("Tree_Celestial_CrownStar", (.1, 0, 6.2), .14, M["glow"], c, seg=10, ring=5)


def crystal_cluster(M, c):
    L.ico("Crystal_Base", (0, 0, .35), (1.6, 1.4, .7), M["rock"], c, sub=2, rough=.22)
    specs = [(0, 0, 1.0, 3.2, 0), (.7, .3, .8, 2.3, .2), (-.6, .4, .75, 2.0, -.25),
             (.2, -.7, .65, 1.8, .3), (-.5, -.5, .5, 1.4, -.3), (1.0, -.2, .4, 1.1, .1)]
    for i, (x, y, r, h, tilt) in enumerate(specs):
        L.crystal(f"Crystal_Shard{i}", (x, y, .55), r, h, M["crystal"] if i % 2 else M["crystal2"],
                  c, rot=(tilt, tilt * .5, i * .7), sides=6)
        L.tube(f"Crystal_Vein{i}", [(x, y, .6), (x + tilt * .3, y, .6 + h * .5)],
               [.02, .005], M["glow"], c, sides=4)
    for i in range(4):
        a = L.TAU * i / 4
        L.sphere(f"Crystal_Mote{i}", (math.cos(a) * 1.2, math.sin(a) * 1.1, 1.8 + i * .25),
                 .05, M["glow"], c, seg=8, ring=4)


def rock_cluster(M, c):
    for i, (x, y, z, r) in enumerate([(0, 0, .7, 1.4), (.9, .3, .45, .85),
                                      (-.8, -.2, .5, .95), (.1, -.8, .35, .7)]):
        L.ico(f"Rock_Cluster_Boulder{i}", (x, y, z), (r, r * .9, r * .7), M["rock"], c,
              sub=2, rough=.28)
    for i in range(5):
        L.ico(f"Rock_Cluster_Moss{i}", (math.cos(i * 1.7) * 1.1, math.sin(i * 1.7) * .9,
                                        .9 + (i % 2) * .3), (.35, .3, .08), M["moss"], c,
              sub=1, rough=.1)
    L.tube("Rock_Cluster_Crack", [(0, -.9, .4), (.1, -.6, .55), (-.1, -.3, .5)],
           [.03, .02, .005], M["glow"], c, sides=4)


def frozen_geode(M, c):
    L.ico("Geode_Base", (0, 0, .45), (1.7, 1.5, .8), M["rock"], c, sub=2, rough=.24)
    for i in range(7):
        a = L.TAU * i / 7
        L.crystal(f"Geode_Crystal{i}", (math.cos(a) * .55, math.sin(a) * .55, .7),
                  .28 + (i % 2) * .08, 1.3 + (i % 3) * .35, M["crystal"], c,
                  rot=(math.cos(a) * .3, math.sin(a) * .3, a), sides=6)
    L.sphere("Geode_Core", (0, 0, .95), .5, M["glow"], c, seg=14, ring=7)
    for i in range(5):
        L.sphere(f"Geode_Mote{i}", (math.cos(i * 1.4) * 1.0, math.sin(i * 1.4) * 1.0,
                                    1.6 + (i % 2) * .3), .05, M["glow"], c, seg=8, ring=4)


def astral_stair(M, c):
    # base
    L.cyl("Astral_Base", (0, 0, .3), 4.2, .6, M["stone"], c, verts=24)
    L.torus("Astral_BaseTrim", (0, 0, .62), 4.25, .06, M["gold"], c, mseg=28, nseg=5)
    # spiral steps
    for i in range(14):
        a = i * .48
        r = 3.1 - i * .09
        x, y = math.cos(a) * r, math.sin(a) * r
        z = .75 + i * .62
        L.box(f"Astral_Step{i}", (x, y, z), (1.5, .8, .28), M["stone2"], c,
              rot=(0, 0, a + PI / 2), bevel=.05)
        L.box(f"Astral_StepGold{i}", (x, y, z + .16), (1.52, .82, .05), M["gold"], c,
              rot=(0, 0, a + PI / 2), bevel=.01)
        L.sphere(f"Astral_StepRune{i}", (x, y, z + .04), .06, M["glow"], c,
                 seg=8, ring=4)
    # central spire
    L.lathe("Astral_Spire", [(0, 0), (1.3, .5), (.9, 2.0), (.55, 5.0), (.32, 8.2),
                             (.15, 10.2), (0, 11.2)], M["stone"], c, seg=16)
    for i in range(4):
        L.torus(f"Astral_SpireBand{i}", (0, 0, 2.4 + i * 2.2), .62 - i * .1, .06,
                M["gold"], c, mseg=18, nseg=5)
    # top ring / crown
    L.torus("Astral_Crown", (0, 0, 10.7), 2.4, .12, M["gold"], c,
            rot=(PI / 2, 0, 0), mseg=28, nseg=6)
    L.torus("Astral_CrownGlow", (0, 0, 10.7), 2.55, .035, M["glow"], c,
            rot=(PI / 2, 0, 0), mseg=28, nseg=5)
    L.sphere("Astral_CrownStar", (0, 0, 11.4), .45, M["glow"], c, seg=16, ring=8)
    for i in range(8):
        a = L.TAU * i / 8
        L.tube(f"Astral_CrownRay{i}", [(math.cos(a) * 2.4, math.sin(a) * 2.4, 10.7),
                                       (math.cos(a) * 3.1, math.sin(a) * 3.1, 11.2)],
               [.04, .005], M["gold"], c, sides=5)
    # floating rune stones
    for i in range(6):
        a = L.TAU * i / 6 + .3
        x, y = math.cos(a) * 4.3, math.sin(a) * 4.3
        z = 2.2 + (i % 3) * 1.8
        L.ico(f"Astral_RuneStone{i}", (x, y, z), (.4, .3, .55), M["stone2"], c,
              sub=1, rough=.15, rot=(0, 0, a))
        L.sphere(f"Astral_RuneGlow{i}", (x, y, z + .1), .09, M["glow"], c, seg=8, ring=4)
        L.leaf(f"Astral_Flag{i}", (x, y, z - .2), .6, .25, M["cloth"], c,
               rot=(0, 0, a))
    # floating steps / shards
    for i in range(5):
        a = .8 + i * 1.2
        L.box(f"Astral_FloatStep{i}", (math.cos(a) * 2.6, math.sin(a) * 2.6,
                                       8.0 + i * .5), (.7, .4, .16), M["stone2"], c,
              rot=(0, 0, a), bevel=.03)


def main():
    L.reset()
    bpy.context.scene.name = "Vegetation_Kit"
    kit = bpy.data.collections.new("Vegetation_Kit")
    bpy.context.scene.collection.children.link(kit)
    M = dict(
        bark=L.M("Veg_Bark", "#6B4A2E", rough=.65, bump=.2),
        leaf=L.M("Veg_Leaf", "#5FAE4C", rough=.48, sheen=.3, bump=.08),
        leaf2=L.M("Veg_LeafLight", "#9ACF5C", rough=.45, sheen=.35, bump=.06),
        snow=L.M("Veg_Snow", "#EEF8FF", rough=.5, bump=.04),
        rock=L.M("Veg_Rock", "#6A6660", rough=.7, bump=.18),
        moss=L.M("Veg_Moss", "#5E8E4A", rough=.7, bump=.2),
        stone=L.M("Veg_Stone", "#D8CBB0", rough=.55, bump=.1),
        stone2=L.M("Veg_StoneDark", "#B7A88C", rough=.6, bump=.12),
        gold=L.M("Veg_Gold", "#F5C451", metallic=.8, rough=.28),
        crystal=L.mat("Veg_Crystal", "#FF86D8", emis="#FF86D8", emis_str=1.6),
        crystal2=L.mat("Veg_CrystalCyan", "#8CF4FF", emis="#54C8FF", emis_str=1.8),
        glow=L.mat("Veg_Glow", "#FFF0A6", emis="#FFC24D", emis_str=3.0),
        blossom=L.M("Veg_Blossom", "#FFB7D5", rough=.4, sheen=.4, emis="#FF86B8",
                    emis_str=.4),
        cloth=L.M("Veg_Cloth", "#A879FF", rough=.55),
    )
    builders = [("Tree_MeadowBroadleaf", lambda c: broadleaf(M, c)),
                ("Tree_EmeraldFern", lambda c: fern_tree(M, c)),
                ("Tree_SwampWillow", lambda c: willow(M, c)),
                ("Tree_FrozenPine", lambda c: frozen_pine(M, c)),
                ("Tree_CelestialBlossom", lambda c: celestial(M, c)),
                ("Cluster_Crystal", lambda c: crystal_cluster(M, c)),
                ("Cluster_BasaltRock", lambda c: rock_cluster(M, c)),
                ("Cluster_FrozenGeode", lambda c: frozen_geode(M, c)),
                ("Landmark_AstralStair", lambda c: astral_stair(M, c))]
    x = 0
    for name, fn in builders:
        c = bpy.data.collections.new(name)
        kit.children.link(c)
        fn(c)
        objs = list(c.objects)
        bpy.context.view_layer.update()
        print("VEG", name, "tris", L.evaluated_tris(objs),
              "dims", tuple(round(v, 2) for v in (L.scene_bounds(objs)[1] - L.scene_bounds(objs)[0])))
        L.export_glb(os.path.join(L.EXP, name + ".glb"), objs=objs)
        span = L.scene_bounds(objs)[1].x - L.scene_bounds(objs)[0].x
        for o in objs:
            if o.parent is None:
                o.location.x += x
        x += span + 5.0
    L.save_blend(os.path.join(L.SRC, "Vegetation_Kit.blend"))


if __name__ == "__main__":
    main()
