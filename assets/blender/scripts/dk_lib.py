"""Dragon Kingdom - procedural Blender asset library.

All geometry and materials are generated from scratch. No external textures,
models or HDRIs. Units are metres, Z-up, origin at ground-contact centre.
"""
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix, Euler

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "source")
EXP = os.path.join(ROOT, "exports")
REND = os.path.join(ROOT, "renders")
for _d in (SRC, EXP, REND):
    os.makedirs(_d, exist_ok=True)

TAU = math.pi * 2.0


# ----------------------------------------------------------------------------
# scene / colour
# ----------------------------------------------------------------------------
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    sc.unit_settings.scale_length = 1.0
    sc.render.fps = 30
    return sc


def srgb(hexstr):
    h = hexstr.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]

    def f(v):
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    return tuple(f(v) for v in c) + (1.0,)


def coll(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c


def move_to(obj, c):
    for uc in list(obj.users_collection):
        uc.objects.unlink(obj)
    c.objects.link(obj)


def empty(name, loc=(0, 0, 0), c=None, parent=None, size=0.25):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = size
    e.empty_display_type = "PLAIN_AXES"
    (c or bpy.context.scene.collection).objects.link(e)
    e.location = loc
    if parent is not None:
        set_parent(e, parent)
    return e


def set_parent(child, parent, keep=True):
    if keep:
        child.parent = parent
        child.matrix_parent_inverse = parent.matrix_world.inverted()
    else:
        child.parent = parent


def look_at(obj, target):
    d = Vector(target) - obj.location
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


# ----------------------------------------------------------------------------
# materials
# ----------------------------------------------------------------------------
def _set(bsdf, names, value):
    for n in names:
        if n in bsdf.inputs:
            bsdf.inputs[n].default_value = value
            return True
    return False


def mat(name, base, metallic=0.0, rough=0.5, emis=None, emis_str=0.0,
        alpha=1.0, coat=0.0, bump=0.0, bump_scale=12.0, sheen=0.0,
        transmission=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    _set(bsdf, ["Base Color"], srgb(base) if isinstance(base, str) else base)
    _set(bsdf, ["Metallic"], metallic)
    _set(bsdf, ["Roughness"], rough)
    _set(bsdf, ["Coat Weight", "Clearcoat"], coat)
    _set(bsdf, ["Sheen Weight", "Sheen"], sheen)
    _set(bsdf, ["Transmission Weight", "Transmission"], transmission)
    _set(bsdf, ["Alpha"], alpha)
    if alpha < 1.0:
        m.surface_render_method = "DITHERED"
    if emis is not None:
        _set(bsdf, ["Emission Color", "Emission"], srgb(emis) if isinstance(emis, str) else emis)
        _set(bsdf, ["Emission Strength"], emis_str)
    if bump > 0.0:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = bump_scale
        noise.inputs["Detail"].default_value = 5.0
        noise.inputs["Roughness"].default_value = 0.55
        bmp = nt.nodes.new("ShaderNodeBump")
        bmp.inputs["Strength"].default_value = bump
        bmp.inputs["Distance"].default_value = 0.08
        nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
        nt.links.new(noise.outputs["Fac"], bmp.inputs["Height"])
        nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def M(name, base, **kw):
    """material helper with bump on by default for organic surfaces"""
    kw.setdefault("bump", 0.12)
    return mat(name, base, **kw)


# ----------------------------------------------------------------------------
# shading helpers
# ----------------------------------------------------------------------------
def shade(obj, smooth=True, auto=True, angle=42):
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    if auto:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        try:
            bpy.ops.object.shade_auto_smooth(angle=math.radians(angle))
        except Exception:
            pass
        obj.select_set(False)


def _finish(obj, name, material, c, parent, smooth=True, auto=True):
    obj.name = name
    obj.data.name = name
    if material is not None:
        obj.data.materials.append(material)
    if c is not None:
        move_to(obj, c)
    if parent is not None:
        set_parent(obj, parent)
    if smooth:
        shade(obj, True, auto)
    return obj


# ----------------------------------------------------------------------------
# primitives
# ----------------------------------------------------------------------------
def sphere(name, loc, scale, material, c=None, parent=None, seg=20, ring=10,
           rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=ring, radius=1.0,
                                         location=loc)
    o = bpy.context.object
    o.scale = scale if isinstance(scale, (tuple, list)) else (scale,) * 3
    o.rotation_euler = Euler(rot)
    return _finish(o, name, material, c, parent, True, False)


def ico(name, loc, scale, material, c=None, parent=None, sub=2, rot=(0, 0, 0),
        rough=0.0):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=1.0, location=loc)
    o = bpy.context.object
    if rough > 0:
        rnd = random.Random(name)
        for v in o.data.vertices:
            v.co *= 1.0 + rnd.uniform(-rough, rough)
    o.scale = scale if isinstance(scale, (tuple, list)) else (scale,) * 3
    o.rotation_euler = Euler(rot)
    return _finish(o, name, material, c, parent, True, False)


def box(name, loc, dims, material, c=None, parent=None, rot=(0, 0, 0),
        bevel=0.06, seg=2):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    o = bpy.context.object
    o.scale = dims
    o.rotation_euler = Euler(rot)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        md = o.modifiers.new("Bevel", "BEVEL")
        md.width = bevel
        md.segments = seg
        md.limit_method = "ANGLE"
    return _finish(o, name, material, c, parent, True, True)


def cone(name, loc, r1, r2, depth, material, c=None, parent=None, verts=12,
         rot=(0, 0, 0), scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2,
                                    depth=depth, location=loc)
    o = bpy.context.object
    o.rotation_euler = Euler(rot)
    o.scale = scale
    return _finish(o, name, material, c, parent, True, True)


def cyl(name, loc, r, depth, material, c=None, parent=None, verts=16,
        rot=(0, 0, 0), scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth,
                                        location=loc)
    o = bpy.context.object
    o.rotation_euler = Euler(rot)
    o.scale = scale
    return _finish(o, name, material, c, parent, True, True)


def torus(name, loc, major, minor, material, c=None, parent=None, rot=(0, 0, 0),
          scale=(1, 1, 1), mseg=20, nseg=6):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                     major_segments=mseg, minor_segments=nseg,
                                     location=loc, rotation=rot)
    o = bpy.context.object
    o.scale = scale
    return _finish(o, name, material, c, parent, True, False)


def mesh_obj(name, verts, faces, material, c=None, parent=None, smooth=True,
             auto=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new(name, me)
    (c or bpy.context.scene.collection).objects.link(o)
    return _finish(o, name, material, c, parent, smooth, auto)


# ----------------------------------------------------------------------------
# custom organic geometry
# ----------------------------------------------------------------------------
def tube(name, pts, radii, material, c=None, parent=None, sides=8, caps=True,
         smooth=True):
    pts = [Vector(p) for p in pts]
    if isinstance(radii, (int, float)):
        radii = [radii] * len(pts)
    n = len(pts)
    tangents = []
    for i in range(n):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        if t.length < 1e-9:
            t = Vector((0, 0, 1))
        tangents.append(t.normalized())
    up = Vector((0, 0, 1))
    if abs(tangents[0].dot(up)) > 0.94:
        up = Vector((1, 0, 0))
    nrm = (up - tangents[0] * up.dot(tangents[0])).normalized()
    frames = []
    for i in range(n):
        if i > 0:
            v = tangents[i - 1].cross(tangents[i])
            if v.length > 1e-8:
                ang = math.atan2(v.length, tangents[i - 1].dot(tangents[i]))
                nrm = (Matrix.Rotation(ang, 3, v.normalized()) @ nrm)
            nrm = (nrm - tangents[i] * nrm.dot(tangents[i])).normalized()
        frames.append((nrm.copy(), tangents[i].cross(nrm).normalized()))
    verts = []
    for i in range(n):
        nv, bv = frames[i]
        for j in range(sides):
            a = TAU * j / sides
            verts.append(tuple(pts[i] + nv * (math.cos(a) * radii[i]) +
                               bv * (math.sin(a) * radii[i])))
    faces = []
    for i in range(n - 1):
        for j in range(sides):
            j2 = (j + 1) % sides
            faces.append((i * sides + j, i * sides + j2,
                          (i + 1) * sides + j2, (i + 1) * sides + j))
    if caps:
        # centres as extra verts
        c0 = len(verts)
        verts.append(tuple(pts[0]))
        c1 = len(verts)
        verts.append(tuple(pts[-1]))
        for j in range(sides):
            j2 = (j + 1) % sides
            faces.append((c0, j2, j))
            base = (n - 1) * sides
            faces.append((c1, base + j, base + j2))
    return mesh_obj(name, verts, faces, material, c, parent, smooth=smooth)


def lathe(name, profile, material, c=None, parent=None, seg=28, loc=(0, 0, 0),
          rot=(0, 0, 0), scale=(1, 1, 1), smooth=True):
    """profile = [(radius, z), ...] revolved around local Z."""
    verts = []
    faces = []
    rings = []
    for (r, z) in profile:
        if r <= 1e-6:
            rings.append([len(verts)])
            verts.append((0, 0, z))
        else:
            ring = []
            for j in range(seg):
                a = TAU * j / seg
                ring.append(len(verts))
                verts.append((math.cos(a) * r, math.sin(a) * r, z))
            rings.append(ring)
    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        if len(a) == 1 and len(b) > 1:
            for j in range(seg):
                faces.append((a[0], b[j], b[(j + 1) % seg]))
        elif len(b) == 1 and len(a) > 1:
            for j in range(seg):
                faces.append((a[j], b[0], a[(j + 1) % seg]))
        elif len(a) > 1 and len(b) > 1:
            for j in range(seg):
                j2 = (j + 1) % seg
                faces.append((a[j], b[j], b[j2], a[j2]))
    o = mesh_obj(name, verts, faces, material, c, parent, smooth=smooth)
    o.location = loc
    o.rotation_euler = Euler(rot)
    o.scale = scale
    return o


def membrane(name, origin, tips, material, c=None, parent=None, sag=0.22,
             billow=0.10, U=6, V=3, thickness=0.025):
    """Curved sail panels between wrist origin and adjacent finger tips."""
    origin = Vector(origin)
    verts, faces = [], []
    for k in range(len(tips) - 1):
        a, b = Vector(tips[k]), Vector(tips[k + 1])
        base = len(verts)
        nrm = (a - origin).cross(b - origin)
        nrm = nrm.normalized() if nrm.length > 1e-8 else Vector((1, 0, 0))
        for i in range(U + 1):
            t = i / U
            tip = a.lerp(b, t)
            d = tip - origin
            ln = d.length * (1.0 - sag * math.sin(math.pi * t))
            dr = d.normalized()
            for j in range(V + 1):
                f = j / V
                p = origin + dr * (ln * f)
                p += nrm * (math.sin(math.pi * f) * math.sin(math.pi * t) * billow)
                verts.append(tuple(p))
        for i in range(U):
            for j in range(V):
                p0 = base + i * (V + 1) + j
                p1 = p0 + 1
                p2 = base + (i + 1) * (V + 1) + j + 1
                p3 = p2 - 1
                faces.append((p0, p1, p2, p3))
    o = mesh_obj(name, verts, faces, material, c, parent, smooth=True)
    md = o.modifiers.new("Solidify", "SOLIDIFY")
    md.thickness = thickness
    md.offset = 0.0
    return o


def leaf(name, loc, length, width, material, c=None, parent=None, rot=(0, 0, 0),
         fold=0.10, thick=0.012):
    # leaf in local XY, tip +Y, slight fold
    verts = [(0, 0, 0), (width * .55, length * .28, fold * .3),
             (width * .42, length * .62, fold * .15), (0, length, 0),
             (-width * .42, length * .62, fold * .15),
             (-width * .55, length * .28, fold * .3),
             (0, length * .45, -fold)]
    faces = [(0, 1, 6), (1, 2, 6), (2, 3, 6), (3, 4, 6), (4, 5, 6), (5, 0, 6)]
    o = mesh_obj(name, verts, faces, material, c, parent, smooth=True)
    md = o.modifiers.new("Solidify", "SOLIDIFY")
    md.thickness = thick
    o.location = loc
    o.rotation_euler = Euler(rot)
    return o


def crescent(name, loc, radius, width, material, c=None, parent=None,
             rot=(0, 0, 0), seg=18, thick=0.02):
    """Crescent fin: outer arc and inner arc, in local XY plane, opening +Y."""
    verts = []
    for i in range(seg + 1):
        a = math.radians(-75 + 150 * i / seg)
        verts.append((math.sin(a) * radius, math.cos(a) * radius - radius * .15, 0))
    for i in range(seg + 1):
        a = math.radians(-75 + 150 * i / seg)
        r2 = radius - width * (0.55 + 0.45 * math.sin(math.pi * i / seg))
        verts.append((math.sin(a) * r2, math.cos(a) * r2 - radius * .15, 0))
    faces = []
    for i in range(seg):
        faces.append((i, i + 1, seg + 1 + i + 1, seg + 1 + i))
    o = mesh_obj(name, verts, faces, material, c, parent, smooth=True)
    md = o.modifiers.new("Solidify", "SOLIDIFY")
    md.thickness = thick
    o.location = loc
    o.rotation_euler = Euler(rot)
    return o


def crystal(name, loc, radius, height, material, c=None, parent=None,
            rot=(0, 0, 0), sides=6, tip=0.35):
    prof = [(0, 0), (radius, height * .18), (radius * .92, height * .68),
            (radius * .45, height * .88), (0, height)]
    return lathe(name, prof, material, c, parent, seg=sides, loc=loc, rot=rot)


def dragon_body(name, spine_pts, rx_list, rz_list, material, c=None, parent=None,
                sides=16, ridge=0.16, keel=0.12):
    """Continuous sculpted dragon torso with muscular flanks, dorsal ridge & keel."""
    pts = [Vector(p) for p in spine_pts]
    n = len(pts)
    tangents = []
    for i in range(n):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        if t.length < 1e-8:
            t = Vector((0, 1, 0))
        tangents.append(t.normalized())

    verts, faces = [], []
    world_up = Vector((0, 0, 1))
    for i in range(n):
        t = tangents[i]
        side_v = t.cross(world_up)
        if side_v.length < 1e-5:
            side_v = Vector((1, 0, 0))
        else:
            side_v.normalize()
        up_v = side_v.cross(t).normalized()
        rx = rx_list[i]
        rz = rz_list[i]
        for j in range(sides):
            a = TAU * j / sides
            ca, sa = math.cos(a), math.sin(a)
            x_off = ca * rx * (1.0 + 0.08 * math.cos(2.0 * a))
            z_off = sa * rz
            if sa > 0.0:
                z_off += (sa ** 3) * rz * ridge
            else:
                z_off -= ((-sa) ** 3) * rz * keel
            verts.append(tuple(pts[i] + side_v * x_off + up_v * z_off))

    for i in range(n - 1):
        for j in range(sides):
            j2 = (j + 1) % sides
            faces.append((i * sides + j, i * sides + j2,
                          (i + 1) * sides + j2, (i + 1) * sides + j))

    c0 = len(verts)
    verts.append(tuple(pts[0]))
    c1 = len(verts)
    verts.append(tuple(pts[-1]))
    base_end = (n - 1) * sides
    for j in range(sides):
        j2 = (j + 1) % sides
        faces.append((c0, j2, j))
        faces.append((c1, base_end + j, base_end + j2))

    return mesh_obj(name, verts, faces, material, c, parent, smooth=True)


def belly_plates(name, spine_pts, rx_list, rz_list, material, c=None, parent=None,
                 count=8):
    """Overlapping segmented ventral armor scutes along the torso underside."""
    pts = [Vector(p) for p in spine_pts]
    n = len(pts)
    plates = []
    span = max(0.5, (pts[-1] - pts[0]).length)
    for k in range(count):
        u = (k + 0.5) / count
        f = u * (n - 1)
        idx = min(n - 2, int(f))
        t = f - idx
        p = pts[idx].lerp(pts[idx + 1], t)
        rx = rx_list[idx] * (1 - t) + rx_list[idx + 1] * t
        rz = rz_list[idx] * (1 - t) + rz_list[idx + 1] * t
        tang = (pts[idx + 1] - pts[idx]).normalized()
        pitch = math.atan2(tang.z, max(1e-5, abs(tang.y)))
        plates.append(sphere(
            f"{name}_{k}",
            (p.x, p.y, p.z - rz * 0.80),
            (rx * 0.76, span / (count * 1.45), rz * 0.22),
            material, c, parent, seg=10, ring=5, rot=(pitch * 0.65, 0, 0),
        ))
    return join_objs(plates, name)


def dorsal_spines(name, spine_pts, heights, material, c=None, parent=None, lean=0.45):
    """Swept-back curved dorsal fin blades along the dragon spine."""
    pts = [Vector(p) for p in spine_pts]
    spines = []
    for i, (p, h) in enumerate(zip(pts, heights)):
        if h <= 0.02:
            continue
        base_v = Vector(p)
        mid = base_v + Vector((0, -h * lean * 0.45, h * 0.58))
        tip = base_v + Vector((0, -h * lean, h))
        r0 = max(0.03, h * 0.20)
        spines.append(tube(f"{name}_{i}", [base_v, mid, tip],
                           [r0, r0 * 0.52, 0.006], material, c, parent, sides=5))
    return join_objs(spines, name) if spines else None


# ----------------------------------------------------------------------------
# creature parts
# ----------------------------------------------------------------------------
def build_leg(name, side, hip, knee, ankle, paw, mat_upper, mat_lower, mat_claw,
              c=None, parent=None, thick=0.16, toe_len=0.32, claws=True,
              raised=False):
    """Four-part stylised leg. side = +1/-1 (X mirror)."""
    hip = Vector((hip[0] * side, hip[1], hip[2]))
    knee = Vector((knee[0] * side, knee[1], knee[2]))
    ankle = Vector((ankle[0] * side, ankle[1], ankle[2]))
    paw = Vector((paw[0] * side, paw[1], paw[2]))
    parts = []
    parts.append(tube(f"{name}_Upper", [hip, (hip + knee) * .5, knee],
                      [thick * 1.45, thick * 1.1, thick * .85], mat_upper, c, parent,
                      sides=10))
    parts.append(sphere(f"{name}_Knee", tuple(knee), thick * 1.0, mat_upper, c, parent,
                        seg=12, ring=6))
    parts.append(tube(f"{name}_Lower", [knee, (knee + ankle) * .5, ankle,
                                        ankle.lerp(paw, .55), paw + Vector((0, 0, .05))],
                      [thick * .95, thick * .78, thick * .66, thick * .62, thick * .58],
                      mat_lower, c, parent, sides=9))
    parts.append(sphere(f"{name}_Hock", tuple(ankle), thick * .72, mat_lower, c, parent,
                        seg=10, ring=5))
    # foot
    parts.append(sphere(f"{name}_Paw", tuple(paw + Vector((0, 0, thick * .30))),
                        (thick * 1.25, toe_len * .82, thick * .55), mat_lower, c, parent,
                        seg=14, ring=7))
    # toes
    for i, off in enumerate((-1, 0, 1)):
        tip = paw + Vector((off * thick * .58, toe_len * .80, thick * .02))
        base = paw + Vector((off * thick * .40, toe_len * .20, thick * .16))
        parts.append(tube(f"{name}_Toe{i}", [base, (base + tip) * .5, tip],
                          [thick * .30, thick * .22, thick * .11], mat_lower, c, parent,
                          sides=6))
        if claws:
            cl = tip + Vector((off * 0.02, toe_len * .18, -thick * .06))
            parts.append(tube(f"{name}_Claw{i}", [tip, (tip + cl) * .5, cl],
                              [thick * .13, thick * .08, 0.006], mat_claw, c, parent,
                              sides=6))
    return parts


def head_spike(name, pts, radii, material, c, parent, sides=7):
    return tube(name, pts, radii, material, c, parent, sides=sides)


def eye(name, loc, r, iris_mat, sclera_mat, c, parent, slit=False, look=(0, 1, 0)):
    x, y, z = loc
    s = sphere(f"{name}_Ball", (x, y, z), (r * .92, r * .82, r), sclera_mat, c, parent,
               seg=14, ring=7)
    ix = x * 1.06
    iris = sphere(f"{name}_Iris", (ix, y + r * .90, z), (r * .66, r * .16, r * .70),
                  iris_mat, c, parent, seg=12, ring=6)
    if slit:
        pup = sphere(f"{name}_Pupil", (ix, y + r * 1.02, z), (r * .10, r * .05, r * .46),
                     sclera_mat, c, parent, seg=10, ring=5)
        return s, iris, pup
    return s, iris


def mane_ring(name, center, radius, count, material, c, parent, scale=(1, 1, 1),
              length=0.55, width=0.16, tilt=0.3, phase=0.0, leaf_shape=False):
    out = []
    for i in range(count):
        a = TAU * i / count + phase
        px = math.cos(a) * radius * scale[0]
        py = math.sin(a) * radius * scale[1]
        pz = center[2]
        base = Vector((center[0] + px, center[1] + py, pz))
        d = Vector((math.cos(a) * .75, math.sin(a) * .75, tilt)).normalized()
        tip = base + d * length
        if leaf_shape:
            out.append(leaf(f"{name}_{i}", tuple(base), length, width, material, c, parent,
                            rot=(0, 0, a - math.pi / 2)))
        else:
            out.append(tube(f"{name}_{i}", [base, base + d * length * .55, tip],
                            [width, width * .7, 0.008], material, c, parent, sides=7))
    return out


def feather(name, base, tip, width, material, c, parent):
    b = Vector(base)
    t = Vector(tip)
    d = (t - b)
    mid = b + d * 0.45
    perp = d.normalized().cross(Vector((0, 0, 1)))
    if perp.length < 1e-5:
        perp = Vector((1, 0, 0))
    perp = perp.normalized() * width
    verts = [tuple(b), tuple(mid + perp), tuple(t), tuple(mid - perp),
             tuple(mid + d * 0.15 + Vector((0, 0, width * .25)))]
    faces = [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)]
    o = mesh_obj(name, verts, faces, material, c, parent, smooth=True)
    md = o.modifiers.new("Solidify", "SOLIDIFY")
    md.thickness = 0.012
    return o


def join_objs(objs, name):
    objs = [o for o in objs if o and o.name in bpy.data.objects]
    if not objs:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    o.data.name = name
    return o


def feather_batch(name, feathers, material, c=None, parent=None, thick=0.012):
    """feathers = [(base, tip, width), ...] -> single mesh object."""
    verts, faces = [], []
    for (base, tip, w) in feathers:
        b = Vector(base)
        t = Vector(tip)
        d = t - b
        if d.length < 1e-6:
            continue
        mid = b + d * .45
        perp = d.normalized().cross(Vector((0, 0, 1)))
        if perp.length < 1e-5:
            perp = Vector((1, 0, 0))
        perp = perp.normalized() * w
        up = d.normalized().cross(perp.normalized()).normalized() * (w * .28)
        base_i = len(verts)
        verts += [tuple(b), tuple(mid + perp), tuple(t), tuple(mid - perp),
                  tuple(mid + d * .12 + up)]
        faces += [(base_i, base_i + 1, base_i + 4), (base_i + 1, base_i + 2, base_i + 4),
                  (base_i + 2, base_i + 3, base_i + 4), (base_i + 3, base_i, base_i + 4)]
    o = mesh_obj(name, verts, faces, material, c, parent, smooth=True)
    md = o.modifiers.new("Solidify", "SOLIDIFY")
    md.thickness = thick
    return o


# ----------------------------------------------------------------------------
# export / save
# ----------------------------------------------------------------------------
def save_blend(path):
    bpy.ops.wm.save_as_mainfile(filepath=path)
    print("SAVED", path)


def export_glb(path, name=None, objs=None):
    bpy.ops.object.select_all(action="DESELECT")
    if objs:
        for o in objs:
            if o and o.name in bpy.data.objects:
                o.select_set(True)
    else:
        bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
        export_materials="EXPORT",
        export_extras=False,
    )
    print("EXPORTED", path)


def evaluated_tris(objs=None):
    dg = bpy.context.evaluated_depsgraph_get()
    total = 0
    for o in (objs or bpy.context.scene.objects):
        if o.type != "MESH":
            continue
        oe = o.evaluated_get(dg)
        me = oe.to_mesh()
        me.calc_loop_triangles()
        total += len(me.loop_triangles)
        oe.to_mesh_clear()
    return total


def scene_bounds(objs=None):
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for o in (objs or bpy.context.scene.objects):
        if o.type != "MESH":
            continue
        for corner in o.bound_box:
            p = o.matrix_world @ Vector(corner)
            for i in range(3):
                mn[i] = min(mn[i], p[i])
                mx[i] = max(mx[i], p[i])
    return mn, mx


# ----------------------------------------------------------------------------
# render helpers
# ----------------------------------------------------------------------------
def setup_render(res=(1600, 900), samples=128, engine="CYCLES", exposure=0.0,
                 transparent=False):
    sc = bpy.context.scene
    sc.render.engine = engine
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = transparent
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    if engine == "CYCLES":
        sc.cycles.device = "GPU"
        sc.cycles.samples = samples
        sc.cycles.use_denoising = True
        sc.cycles.denoiser = "OPENIMAGEDENOISE"
        sc.cycles.max_bounces = 8
        sc.cycles.diffuse_bounces = 4
        sc.cycles.glossy_bounces = 4
        sc.cycles.transmission_bounces = 4
        sc.cycles.volume_bounces = 2
        sc.cycles.caustics_reflective = False
        sc.cycles.caustics_refractive = False
        try:
            prefs = bpy.context.preferences.addons["cycles"].preferences
            prefs.compute_device_type = "METAL"
            prefs.refresh_devices()
            for d in prefs.devices:
                d.use = True
        except Exception as e:
            print("GPU setup", e)
    sc.view_settings.view_transform = "AgX"
    try:
        sc.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    sc.view_settings.exposure = exposure
    sc.render.use_persistent_data = True
    return sc


def add_camera(loc, target, lens=50, fstop=4.0, focus=None):
    camd = bpy.data.cameras.new("Camera")
    camd.lens = lens
    cam = bpy.data.objects.new("Camera", camd)
    bpy.context.scene.collection.objects.link(cam)
    cam.location = loc
    look_at(cam, target)
    camd.dof.use_dof = True
    camd.dof.aperture_fstop = fstop
    camd.dof.focus_distance = focus if focus else (Vector(target) - Vector(loc)).length
    bpy.context.scene.camera = cam
    return cam


def area(name, loc, target, energy, size, color=(1, 0.9, 0.8), shape="DISK"):
    ld = bpy.data.lights.new(name, "AREA")
    ld.energy = energy
    ld.shape = shape
    ld.size = size
    ld.color = color
    o = bpy.data.objects.new(name, ld)
    bpy.context.scene.collection.objects.link(o)
    o.location = loc
    look_at(o, target)
    return o


def point(name, loc, energy, color=(1, 0.8, 0.5), radius=0.3):
    ld = bpy.data.lights.new(name, "POINT")
    ld.energy = energy
    ld.color = color
    ld.shadow_soft_size = radius
    o = bpy.data.objects.new(name, ld)
    bpy.context.scene.collection.objects.link(o)
    o.location = loc
    return o


def sun(name, rot, energy=3.0, color=(1, .95, .85), angle=2.0):
    ld = bpy.data.lights.new(name, "SUN")
    ld.energy = energy
    ld.color = color
    ld.angle = math.radians(angle)
    o = bpy.data.objects.new(name, ld)
    bpy.context.scene.collection.objects.link(o)
    o.rotation_euler = Euler(rot)
    return o


def world_color(color, strength=1.0):
    w = bpy.data.worlds.new("World")
    bpy.context.scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = srgb(color) if isinstance(color, str) else color
    bg.inputs[1].default_value = strength
    return w


def gradient_backdrop(name, loc, rot, width, height, top, bottom, strength=1.0):
    """Large emissive cyclorama card with vertical gradient."""
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    o.scale = (width, height, 1)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    m = bpy.data.materials.new(name + "_Mat")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    out = nt.nodes["Material Output"]
    em = nt.nodes.new("ShaderNodeEmission")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs["Y"], ramp.inputs[0])
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = srgb(bottom)
    ramp.color_ramp.elements[1].position = 1.0
    ramp.color_ramp.elements[1].color = srgb(top)
    nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
    em.inputs["Strength"].default_value = strength
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    o.data.materials.append(m)
    return o


def fog_card(name, loc, rot, width, height, color, density=0.35):
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    o.scale = (width, height, 1)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    m = bpy.data.materials.new(name + "_Mat")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    out = nt.nodes["Material Output"]
    em = nt.nodes.new("ShaderNodeEmission")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs["Y"], ramp.inputs[0])
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (*srgb(color)[:3], density)
    ramp.color_ramp.elements[1].position = 0.85
    ramp.color_ramp.elements[1].color = (*srgb(color)[:3], 0.0)
    nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
    em.inputs["Strength"].default_value = 1.0
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(ramp.outputs["Color"], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    o.data.materials.append(m)
    return o


def add_compositor(bloom=0.8, vignette=0.25):
    sc = bpy.context.scene
    ng = bpy.data.node_groups.new("DK_Compositor", "CompositorNodeTree")
    sc.compositing_node_group = ng
    sc.render.use_compositing = True
    nt = ng
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    rl = nt.nodes.new("CompositorNodeRLayers")
    glare = nt.nodes.new("CompositorNodeGlare")
    glare.inputs["Type"].default_value = "Fog Glow"
    glare.inputs["Quality"].default_value = "High"
    glare.inputs["Threshold"].default_value = 1.0
    glare.inputs["Strength"].default_value = bloom
    glare.inputs["Size"].default_value = 8.0
    try:
        nt.interface.new_socket(name="Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    except Exception:
        pass
    comp = nt.nodes.new("NodeGroupOutput")
    nt.links.new(rl.outputs["Image"], glare.inputs["Image"])
    try:
        cb = nt.nodes.new("CompositorNodeColorBalance")
        cb.inputs["Factor"].default_value = 1.0
        cb.inputs[10].default_value = 0.06  # temperature
        nt.links.new(glare.outputs["Image"], cb.inputs["Image"])
        src = cb.outputs["Image"]
    except Exception:
        src = glare.outputs["Image"]
    try:
        ld = nt.nodes.new("CompositorNodeLensdist")
        ld.inputs["Distortion"].default_value = -0.012
        ld.inputs["Dispersion"].default_value = 0.012
        nt.links.new(src, ld.inputs["Image"])
        src = ld.outputs["Image"]
    except Exception:
        pass
    nt.links.new(src, comp.inputs["Image"])
    return nt


def import_glb(path, location=(0, 0, 0), rot_z=0.0, scale=1.0, sit=True):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    root = empty("PLACE_" + os.path.basename(path)[:-4], (0, 0, 0))
    for o in new:
        if o.parent is None:
            set_parent(o, root)
    root.location = location
    root.rotation_euler = Euler((0, 0, rot_z))
    root.scale = (scale, scale, scale)
    bpy.context.view_layer.update()
    if sit:
        mn, mx = scene_bounds(new)
        root.location.z += location[2] - mn.z
    bpy.context.view_layer.update()
    return root, new
