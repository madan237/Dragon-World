"""Build the six egg archetypes as one editable kit + six GLBs."""
import bpy
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dk_lib as L

PI = math.pi


def egg_profile(kind):
    return {
        "Tiny": [(0, 0), (.22, .02), (.31, .16), (.30, .36), (.2, .5), (0, .55)],
        "Small": [(0, 0), (.23, .02), (.34, .2), (.35, .46), (.28, .62), (.14, .76), (0, .8)],
        "Medium": [(0, 0), (.29, .02), (.41, .26), (.43, .6), (.36, .85), (.2, 1.0), (0, 1.04)],
        "Large": [(0, 0), (.31, .02), (.43, .26), (.46, .72), (.4, 1.1), (.25, 1.34), (0, 1.42)],
        "Titan": [(0, 0), (.42, .03), (.58, .26), (.64, .62), (.56, .98), (.36, 1.28), (.16, 1.46), (0, 1.5)],
        "Colossal": [(0, 0), (.38, .02), (.54, .2), (.48, .36), (.58, .56), (.5, .72),
                     (.62, .94), (.55, 1.16), (.4, 1.38), (.22, 1.56), (0, 1.62)],
    }[kind]


def build_egg(kind, xoff, coll, mats):
    shell, band, crystal, nestm, glow = mats
    prof = egg_profile(kind)
    ztop = prof[-1][1]
    # nest
    L.torus(f"Egg_{kind}_Nest", (0, 0, .07), .36 + ztop * .18, .07, nestm, coll,
            mseg=20, nseg=5)
    for i in range(5):
        a = L.TAU * i / 5 + .3
        L.ico(f"Egg_{kind}_NestRock{i}",
              (math.cos(a) * (.38 + ztop * .16), math.sin(a) * (.38 + ztop * .16), .1),
              (.12, .10, .08), nestm, coll, sub=1, rough=.2)
    # shell
    L.lathe(f"Egg_{kind}_Shell", prof, shell, coll, seg=24 if kind not in ("Titan", "Colossal") else 12,
            loc=(0, 0, .10), smooth=kind not in ("Titan",))
    # bands
    bands = {"Tiny": [(.26, .022)], "Small": [(.3, .025), (.52, .018)],
             "Medium": [(.22, .03), (.62, .024), (.84, .016)],
             "Large": [(.2, .03), (.58, .028), (1.05, .022)],
             "Titan": [(.24, .035), (.7, .03), (1.16, .022)],
             "Colossal": [(.18, .03), (.5, .028), (.9, .03), (1.3, .022)]}[kind]
    for i, (bz, br) in enumerate(bands):
        rr = max(p[0] for p in prof if abs(p[1] - bz) < .12) if any(abs(p[1] - bz) < .12 for p in prof) else .3
        # interpolate radius
        r = .3
        for j in range(len(prof) - 1):
            if prof[j][1] <= bz <= prof[j + 1][1] and prof[j + 1][1] > prof[j][1]:
                f = (bz - prof[j][1]) / (prof[j + 1][1] - prof[j][1])
                r = prof[j][0] * (1 - f) + prof[j + 1][0] * f
                break
        L.torus(f"Egg_{kind}_Band{i}", (0, 0, .10 + bz), r + .015, br, band, coll,
                mseg=24, nseg=5)
        # band studs
        for k in range(4):
            a = L.TAU * k / 4 + i * .5
            L.sphere(f"Egg_{kind}_Stud{i}_{k}",
                     (math.cos(a) * (r + .03), math.sin(a) * (r + .03), .10 + bz),
                     .035 if kind in ("Tiny", "Small") else .045, glow, coll, seg=8, ring=4)
    # crown crystal / horns
    top = .10 + ztop
    if kind in ("Tiny", "Small", "Medium"):
        L.crystal(f"Egg_{kind}_Crown", (0, 0, top - .02), .075 + ztop * .02,
                  .22 + ztop * .12, crystal, coll, sides=6)
    elif kind == "Large":
        for side in (-1, 1):
            pts = [(side * .16, 0, top - .14), (side * .34, 0, top + .08),
                   (side * .48, 0, top + .3)]
            L.tube(f"Egg_{kind}_Horn{'R' if side > 0 else 'L'}", pts,
                   [.06, .04, .006], crystal, coll, sides=6)
        L.crystal(f"Egg_{kind}_Crown", (0, 0, top - .02), .06, .26, crystal, coll, sides=5)
    elif kind == "Titan":
        for side in (-1, 1):
            for k in range(2):
                pts = [(side * (.22 + k * .12), .06 - k * .1, top - .2),
                       (side * (.4 + k * .1), .0, top + .1),
                       (side * (.55 + k * .08), -.05, top + .28 - k * .1)]
                L.tube(f"Egg_{kind}_Horn{side}{k}", pts, [.06, .045, .008],
                       crystal, coll, sides=6)
        L.crystal(f"Egg_{kind}_Crown", (0, 0, top - .06), .09, .34, crystal, coll, sides=6)
    else:  # Colossal
        for side in (-1, 1):
            for k in range(2):
                pts = [(side * (.3 + k * .1), .12 - k * .24, top - .25),
                       (side * (.55 + k * .12), .05 - k * .2, top + .08),
                       (side * (.7 + k * .15), 0, top + .3 - k * .06)]
                L.tube(f"Egg_{kind}_Horn{side}{k}", pts, [.075, .05, .008],
                       crystal, coll, sides=6)
        L.crystal(f"Egg_{kind}_Crown", (0, 0, top - .04), .11, .42, crystal, coll, sides=6)
        # floating shards + royal celestial halo ring
        for k in range(6):
            a = L.TAU * k / 6
            L.crystal(f"Egg_{kind}_Shard{k}",
                      (math.cos(a) * .82, math.sin(a) * .82, .52 + (k % 3) * .28),
                      .065, .30, crystal, coll, rot=(math.cos(a) * .38, math.sin(a) * .38, 0),
                      sides=5)
        L.torus(f"Egg_{kind}_HaloOuter", (0, 0, .10 + ztop * .55), .88, .024, glow, coll,
                rot=(.32, -.24, 0), mseg=24, nseg=5)
        L.torus(f"Egg_{kind}_HaloInner", (0, 0, .10 + ztop * .55), .76, .016, band, coll,
                rot=(-.28, .30, 0), mseg=20, nseg=5)
    # spiral filigree scale ribs wrapping the egg
    rib_count = 4 if kind in ("Tiny", "Small") else 6
    for k in range(rib_count):
        a0 = L.TAU * k / rib_count
        rpts = []
        for j in range(6):
            z = .08 + j * (ztop - .14) / 5
            rr = .3
            for q in range(len(prof) - 1):
                if prof[q][1] <= z <= prof[q + 1][1] and prof[q + 1][1] > prof[q][1]:
                    f = (z - prof[q][1]) / (prof[q + 1][1] - prof[q][1])
                    rr = prof[q][0] * (1 - f) + prof[q + 1][0] * f
                    break
            aa = a0 + j * 0.24
            rpts.append((math.cos(aa) * (rr + .018), math.sin(aa) * (rr + .018), .10 + z))
        L.tube(f"Egg_{kind}_Rib{k}", rpts, [.014, .018, .020, .018, .014, .008],
               band, coll, sides=4)
    # elemental crack runes
    for k in range(3):
        a = -.6 + k * .6
        pts = []
        for j in range(4):
            z = .22 + j * (ztop - .25) / 3
            rr = .3
            for q in range(len(prof) - 1):
                if prof[q][1] <= z <= prof[q + 1][1] and prof[q + 1][1] > prof[q][1]:
                    f = (z - prof[q][1]) / (prof[q + 1][1] - prof[q][1])
                    rr = prof[q][0] * (1 - f) + prof[q + 1][0] * f
                    break
            aa = a + math.sin(j * 2.1) * .18
            pts.append((math.cos(aa) * (rr + .015), math.sin(aa) * (rr + .015), .10 + z))
        L.tube(f"Egg_{kind}_Rune{k}", pts, [.012] * len(pts), glow, coll, sides=4)
    # small pedestal coins / shells
    for k in range(3):
        a = 1.2 + k * 2.1
        L.ico(f"Egg_{kind}_ShellChip{k}",
              (math.cos(a) * (.52 + ztop * .16), math.sin(a) * (.52 + ztop * .16), .14),
              (.09, .07, .05), shell, coll, sub=1)
    objs = [o for o in coll.objects]
    return objs


def main():
    L.reset()
    bpy.context.scene.name = "Egg_Kit"
    kit = bpy.data.collections.new("Egg_Kit")
    bpy.context.scene.collection.children.link(kit)

    specs = [
        ("Tiny", "#7ADB86", "#2F7A44", "#C8F06B", "#6B5136", "#B6F04A"),
        ("Small", "#7FE3E0", "#1B6E8C", "#78F0E1", "#3A5A55", "#38EFD2"),
        ("Medium", "#F2A05A", "#7C1F16", "#FFC24D", "#4A3028", "#FF7138"),
        ("Large", "#CDEFFF", "#4D7EC9", "#A9E7FF", "#4A5566", "#54C8FF"),
        ("Titan", "#9C8CFF", "#2B1C63", "#F4E455", "#3A3450", "#8B7BFF"),
        ("Colossal", "#2A2340", "#F5C451", "#FF86D8", "#2A1F33", "#FF5FA2"),
    ]
    x = 0.0
    for kind, shell, band, crystal, nest, glow in specs:
        c = bpy.data.collections.new(f"Egg_{kind}")
        kit.children.link(c)
        mshell = L.M(f"Egg_{kind}_Shell", shell, rough=.32, coat=.35, bump=.06)
        mband = L.M(f"Egg_{kind}_Band", band, metallic=.65, rough=.28)
        mcry = L.mat(f"Egg_{kind}_Crystal", crystal, metallic=.2, rough=.2,
                     emis=glow, emis_str=2.4)
        mnest = L.M(f"Egg_{kind}_Nest", nest, rough=.7, bump=.2)
        mglow = L.mat(f"Egg_{kind}_Glow", glow, emis=glow, emis_str=4.0)
        objs = build_egg(kind, x, c, (mshell, mband, mcry, mnest, mglow))
        bpy.context.view_layer.update()
        print("EGG", kind, "tris", L.evaluated_tris(objs),
              "dims", tuple(round(v, 2) for v in (L.scene_bounds(objs)[1] - L.scene_bounds(objs)[0])))
        L.export_glb(os.path.join(L.EXP, f"Egg_{kind}.glb"), objs=objs)
        # move to kit row
        for o in objs:
            if o.parent is None:
                o.location.x += x
        x += 1.9 + {"Tiny": 0, "Small": .2, "Medium": .4, "Large": .7,
                    "Titan": 1.0, "Colossal": 1.4}[kind]
    L.save_blend(os.path.join(L.SRC, "Egg_Kit.blend"))


if __name__ == "__main__":
    main()
