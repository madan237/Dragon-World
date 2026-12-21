"""Render 3 transparent 4x4 GPU-particle flipbooks and 2 chromatic aberration overlays.

Outputs to assets/textures/:
  - flipbook_fire_4x4.png   (1024x1024 RGBA, 4x4 grid of 256x256 tiles)
  - flipbook_void_4x4.png   (1024x1024 RGBA, 4x4 grid of 256x256 tiles)
  - flipbook_frost_4x4.png  (1024x1024 RGBA, 4x4 grid of 256x256 tiles)
  - ca_red.png              (1024x1024 RGBA RGB-offset screen-edge overlay)
  - ca_cyan.png             (1024x1024 RGBA RGB-offset screen-edge overlay)

Uses Cycles CPU exclusively so headless rendering never touches Metal GPU.

Usage:
  /opt/homebrew/bin/blender --background --factory-startup --python assets/blender/scripts/build_flipbooks.py
"""
import math
import os
import shutil
import subprocess
import sys

import bpy
from mathutils import Euler, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", "..", ".."))
sys.path.insert(0, SCRIPT_DIR)
import dk_lib as L  # noqa: E402

TEX_DIR = os.path.join(PROJECT_ROOT, "assets", "textures")
TMP_FRAMES_DIR = os.path.join(L.REND, "flipbook_frames")
os.makedirs(TEX_DIR, exist_ok=True)
os.makedirs(TMP_FRAMES_DIR, exist_ok=True)

MAGICK = "/opt/homebrew/bin/magick"
TILE_SIZE = 256
GRID = 4
NUM_FRAMES = GRID * GRID


def _setup_cycles_cpu(samples=24):
    sc = L.reset()
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.adaptive_threshold = 0.03
    sc.cycles.use_denoising = False
    sc.cycles.max_bounces = 4
    sc.cycles.volume_bounces = 2
    sc.cycles.volume_step_rate = 0.75
    sc.cycles.volume_max_steps = 64
    sc.render.resolution_x = TILE_SIZE
    sc.render.resolution_y = TILE_SIZE
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.image_settings.color_depth = "8"
    sc.view_settings.view_transform = "AgX"
    try:
        sc.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    sc.view_settings.exposure = 0.15

    # Transparent black world so volume emission/alpha composites cleanly.
    w = bpy.data.worlds.new("FlipbookWorld")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.0, 0.0, 0.0, 1.0)
        bg.inputs[1].default_value = 0.0
    return sc


def _setup_ortho_camera_and_lights():
    camd = bpy.data.cameras.new("FlipbookCam")
    camd.type = "ORTHO"
    camd.ortho_scale = 2.25
    cam = bpy.data.objects.new("FlipbookCam", camd)
    bpy.context.scene.collection.objects.link(cam)
    cam.location = (0.0, -3.2, 0.0)
    cam.rotation_euler = Euler((math.pi * 0.5, 0.0, 0.0))
    bpy.context.scene.camera = cam

    # Subtle internal/rim point lights to illuminate volume density.
    L.point("FlipKey", (0.4, -1.5, 0.6), energy=45.0, color=(1.0, 0.96, 0.92), radius=0.4)
    L.point("FlipRim", (-0.6, 1.2, 0.5), energy=30.0, color=(0.85, 0.92, 1.0), radius=0.5)


def _create_volume_domain(kind):
    """Build a [-1, 1] cube volume domain with animated procedural 4D shader."""
    bpy.ops.mesh.primitive_cube_add(size=2.0, location=(0.0, 0.0, 0.0))
    dom = bpy.context.object
    dom.name = f"Volume_{kind}"

    mat = bpy.data.materials.new(f"Mat_Flipbook_{kind}")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    vol = nt.nodes.new("ShaderNodeVolumePrincipled")
    nt.links.new(vol.outputs["Volume"], out.inputs["Volume"])

    tc = nt.nodes.new("ShaderNodeTexCoord")

    # Driven value nodes for per-frame animation.
    val_time = nt.nodes.new("ShaderNodeValue")
    val_time.name = "AnimTime"
    val_env = nt.nodes.new("ShaderNodeValue")
    val_env.name = "AnimEnv"
    val_rad = nt.nodes.new("ShaderNodeValue")
    val_rad.name = "AnimRadius"

    # Optional swirl / upward drift on Object coords.
    vec_anim = nt.nodes.new("ShaderNodeCombineXYZ")
    if kind == "fire":
        # Upward rising flame scroll (-Z in object space shifts noise upward).
        mul_drift = nt.nodes.new("ShaderNodeMath")
        mul_drift.operation = "MULTIPLY"
        mul_drift.inputs[1].default_value = -1.6
        nt.links.new(val_time.outputs["Value"], mul_drift.inputs[0])
        nt.links.new(mul_drift.outputs["Value"], vec_anim.inputs["Z"])
    elif kind == "void":
        # Swirling vortex angle.
        mul_rot = nt.nodes.new("ShaderNodeMath")
        mul_rot.operation = "MULTIPLY"
        mul_rot.inputs[1].default_value = 3.2
        nt.links.new(val_time.outputs["Value"], mul_rot.inputs[0])
        rot = nt.nodes.new("ShaderNodeVectorRotate")
        rot.rotation_type = "Y_AXIS"
        nt.links.new(tc.outputs["Object"], rot.inputs["Vector"])
        nt.links.new(mul_rot.outputs["Value"], rot.inputs["Angle"])
        coord_src = rot.outputs["Vector"]
    else:
        # Frost expands outward radially.
        coord_src = tc.outputs["Object"]

    if kind == "fire":
        add_drift = nt.nodes.new("ShaderNodeVectorMath")
        add_drift.operation = "ADD"
        nt.links.new(tc.outputs["Object"], add_drift.inputs[0])
        nt.links.new(vec_anim.outputs["Vector"], add_drift.inputs[1])
        coord_src = add_drift.outputs["Vector"]

    # Spherical radial falloff: 1 at core -> 0 before domain wall.
    vlen = nt.nodes.new("ShaderNodeVectorMath")
    vlen.operation = "LENGTH"
    nt.links.new(tc.outputs["Object"], vlen.inputs[0])

    falloff = nt.nodes.new("ShaderNodeMapRange")
    falloff.clamp = True
    falloff.inputs["From Min"].default_value = 0.05
    falloff.inputs["To Min"].default_value = 1.0
    falloff.inputs["To Max"].default_value = 0.0
    nt.links.new(vlen.outputs["Value"], falloff.inputs["Value"])
    nt.links.new(val_rad.outputs["Value"], falloff.inputs["From Max"])

    # 4D procedural turbulence.
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.noise_dimensions = "4D"
    noise.inputs["Scale"].default_value = 2.6 if kind == "fire" else (3.1 if kind == "void" else 3.4)
    noise.inputs["Detail"].default_value = 6.0
    noise.inputs["Roughness"].default_value = 0.62
    noise.inputs["Distortion"].default_value = 0.85 if kind != "frost" else 0.35
    nt.links.new(coord_src, noise.inputs["Vector"])
    nt.links.new(val_time.outputs["Value"], noise.inputs["W"])

    if kind == "frost":
        # Blend Voronoi crystalline facets with noise for ice shards.
        vor = nt.nodes.new("ShaderNodeTexVoronoi")
        vor.voronoi_dimensions = "4D"
        vor.feature = "DISTANCE_TO_EDGE"
        vor.inputs["Scale"].default_value = 3.8
        nt.links.new(coord_src, vor.inputs["Vector"])
        nt.links.new(val_time.outputs["Value"], vor.inputs["W"])

        inv_vor = nt.nodes.new("ShaderNodeMapRange")
        inv_vor.clamp = True
        inv_vor.inputs["From Min"].default_value = 0.0
        inv_vor.inputs["From Max"].default_value = 0.45
        inv_vor.inputs["To Min"].default_value = 1.0
        inv_vor.inputs["To Max"].default_value = 0.25
        nt.links.new(vor.outputs["Distance"], inv_vor.inputs["Value"])

        mix_turb = nt.nodes.new("ShaderNodeMath")
        mix_turb.operation = "MULTIPLY"
        nt.links.new(noise.outputs["Fac"], mix_turb.inputs[0])
        nt.links.new(inv_vor.outputs["Result"], mix_turb.inputs[1])
        turb_out = mix_turb.outputs["Value"]
    else:
        turb_out = noise.outputs["Fac"]

    # Combine radial falloff and noise into sculpted particle mask.
    mul_mask = nt.nodes.new("ShaderNodeMath")
    mul_mask.operation = "MULTIPLY"
    nt.links.new(falloff.outputs["Result"], mul_mask.inputs[0])
    nt.links.new(turb_out, mul_mask.inputs[1])

    shape_ramp = nt.nodes.new("ShaderNodeMapRange")
    shape_ramp.clamp = True
    shape_ramp.inputs["From Min"].default_value = 0.18
    shape_ramp.inputs["From Max"].default_value = 0.72
    shape_ramp.inputs["To Min"].default_value = 0.0
    shape_ramp.inputs["To Max"].default_value = 1.0
    nt.links.new(mul_mask.outputs["Value"], shape_ramp.inputs["Value"])

    # Multiply by lifecycle envelope.
    env_mask = nt.nodes.new("ShaderNodeMath")
    env_mask.operation = "MULTIPLY"
    nt.links.new(shape_ramp.outputs["Result"], env_mask.inputs[0])
    nt.links.new(val_env.outputs["Value"], env_mask.inputs[1])

    # Density drives RGBA alpha cleanly in Cycles transparent renders.
    dens_gain = nt.nodes.new("ShaderNodeMath")
    dens_gain.operation = "MULTIPLY"
    dens_gain.inputs[1].default_value = 14.0
    nt.links.new(env_mask.outputs["Value"], dens_gain.inputs[0])
    nt.links.new(dens_gain.outputs["Value"], vol.inputs["Density"])

    # Emission Strength.
    emis_gain = nt.nodes.new("ShaderNodeMath")
    emis_gain.operation = "MULTIPLY"
    emis_gain.inputs[1].default_value = 9.0 if kind == "fire" else 7.5
    nt.links.new(env_mask.outputs["Value"], emis_gain.inputs[0])
    nt.links.new(emis_gain.outputs["Value"], vol.inputs["Emission Strength"])

    # Color Ramp per element.
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].position = 0.0
    cr.elements[1].position = 1.0
    if kind == "fire":
        cr.elements[0].color = L.srgb("#7A120A")
        e1 = cr.elements.new(0.40)
        e1.color = L.srgb("#FF6A28")
        e2 = cr.elements.new(0.75)
        e2.color = L.srgb("#FFC64D")
        cr.elements[1].color = L.srgb("#FFF7CC")
    elif kind == "void":
        cr.elements[0].color = L.srgb("#180C38")
        e1 = cr.elements.new(0.42)
        e1.color = L.srgb("#6D4BB5")
        e2 = cr.elements.new(0.76)
        e2.color = L.srgb("#B18CFF")
        cr.elements[1].color = L.srgb("#5FFFE2")
    else:  # frost
        cr.elements[0].color = L.srgb("#15537A")
        e1 = cr.elements.new(0.38)
        e1.color = L.srgb("#4DC4FF")
        e2 = cr.elements.new(0.75)
        e2.color = L.srgb("#BCEEFF")
        cr.elements[1].color = L.srgb("#FFFFFF")

    nt.links.new(shape_ramp.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], vol.inputs["Color"])
    nt.links.new(ramp.outputs["Color"], vol.inputs["Emission Color"])
    vol.inputs["Anisotropy"].default_value = 0.25

    dom.data.materials.append(mat)
    return dom, val_time, val_env, val_rad


def _render_flipbook(kind):
    sc = _setup_cycles_cpu(samples=20)
    _setup_ortho_camera_and_lights()
    dom, val_time, val_env, val_rad = _create_volume_domain(kind)

    frame_dir = os.path.join(TMP_FRAMES_DIR, kind)
    if os.path.isdir(frame_dir):
        shutil.rmtree(frame_dir)
    os.makedirs(frame_dir, exist_ok=True)

    frame_paths = []
    for idx in range(NUM_FRAMES):
        t = idx / float(NUM_FRAMES - 1)
        # Smooth ignite -> peak -> dissipate lifecycle envelope.
        env = math.sin(math.pi * (0.12 + 0.86 * t))
        radius = 0.45 + 0.50 * (t ** 0.65)
        val_time.outputs["Value"].default_value = t * 1.4
        val_env.outputs["Value"].default_value = max(0.05, env)
        val_rad.outputs["Value"].default_value = min(0.95, radius)

        out_frame = os.path.join(frame_dir, f"frame_{idx:02d}.png")
        sc.render.filepath = out_frame
        bpy.ops.render.render(write_still=True)
        frame_paths.append(out_frame)

    sheet_path = os.path.join(TEX_DIR, f"flipbook_{kind}_4x4.png")
    cmd = [
        MAGICK, "montage",
        *frame_paths,
        "-tile", f"{GRID}x{GRID}",
        "-geometry", f"{TILE_SIZE}x{TILE_SIZE}+0+0",
        "-background", "none",
        f"PNG32:{sheet_path}",
    ]
    subprocess.run(cmd, check=True)
    print(f"FLIPBOOK WRITTEN: {sheet_path} (1024x1024)")
    return sheet_path


def _build_ca_overlays():
    """Generate ca_red.png and ca_cyan.png RGB-offset edge overlays via ImageMagick."""
    tmp_dir = os.path.join(TMP_FRAMES_DIR, "ca_tmp")
    os.makedirs(tmp_dir, exist_ok=True)

    mask_path = os.path.join(tmp_dir, "edge_mask.png")
    # Clear center (~50% diameter), smooth falloff into screen edges and corners.
    subprocess.run([
        MAGICK, "-size", "1024x1024",
        "-define", "gradient:radii=680,680",
        "radial-gradient:black-white",
        "-level", "34%,100%",
        "-evaluate", "pow", "1.45",
        mask_path,
    ], check=True)

    specs = [
        ("ca_red.png", "+14+6", "+5+2", "-4-2", (1.00, 0.16, 0.28)),
        ("ca_cyan.png", "-4-2", "-8-3", "-14-6", (0.14, 0.92, 1.00)),
    ]
    outputs = []
    for fname, roll_r, roll_g, roll_b, (tr, tg, tb) in specs:
        r_p = os.path.join(tmp_dir, f"{fname}_r.png")
        g_p = os.path.join(tmp_dir, f"{fname}_g.png")
        b_p = os.path.join(tmp_dir, f"{fname}_b.png")
        a_p = os.path.join(tmp_dir, f"{fname}_a.png")
        out_p = os.path.join(TEX_DIR, fname)

        subprocess.run([MAGICK, mask_path, "-roll", roll_r, "-evaluate", "multiply", str(tr), "-colorspace", "Gray", r_p], check=True)
        subprocess.run([MAGICK, mask_path, "-roll", roll_g, "-evaluate", "multiply", str(tg), "-colorspace", "Gray", g_p], check=True)
        subprocess.run([MAGICK, mask_path, "-roll", roll_b, "-evaluate", "multiply", str(tb), "-colorspace", "Gray", b_p], check=True)
        subprocess.run([MAGICK, r_p, g_p, b_p, "-evaluate-sequence", "max", "-evaluate", "multiply", "0.85", "-colorspace", "Gray", a_p], check=True)

        subprocess.run([
            MAGICK, r_p, g_p, b_p, "-colorspace", "sRGB", "-combine",
            a_p, "-alpha", "Off", "-compose", "CopyOpacity", "-composite",
            f"PNG32:{out_p}",
        ], check=True)
        print(f"CA OVERLAY WRITTEN: {out_p} (1024x1024)")
        outputs.append(out_p)
    return outputs


def main():
    if not os.path.isfile(MAGICK):
        raise RuntimeError(f"ImageMagick not found at {MAGICK}")
    for kind in ("fire", "void", "frost"):
        _render_flipbook(kind)
    _build_ca_overlays()
    print("ALL FLIPBOOKS & CA OVERLAYS COMPLETE")


if __name__ == "__main__":
    main()
