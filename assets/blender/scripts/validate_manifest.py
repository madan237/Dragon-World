"""Validate all exported GLBs and textures and write VISUAL_PIPELINE_MANIFEST.json."""
import datetime
import glob
import json
import os
import struct
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.dirname(SCRIPT_DIR)
PROJECT_ROOT = os.path.dirname(os.path.dirname(BLENDER_DIR))
EXP_DIR = os.path.join(BLENDER_DIR, "exports")
FRAC_DIR = os.path.join(EXP_DIR, "fractures")
RIGGED_DIR = os.path.join(EXP_DIR, "rigged")
OPT_DIR = os.path.join(EXP_DIR, "optimized")
TEX_DIR = os.path.join(PROJECT_ROOT, "assets", "textures")
MANIFEST_PATH = os.path.join(EXP_DIR, "VISUAL_PIPELINE_MANIFEST.json")

ROBLOX_TRI_LIMIT = 10000
FRACTURE_TRI_LIMIT = 1500
FLAGGED_NAMES = (
    "Aetherion",
    "Astraea",
    "Castle_Tier2",
    "Castle_Tier3",
    "Cinderpeak",
    "Nyxara",
    "Pyraxis",
    "Verdanthea",
)
EXPECTED_FRACTURES = (
    "Egg_Tiny_Shards.glb",
    "Egg_Small_Shards.glb",
    "Egg_Medium_Shards.glb",
    "Egg_Large_Shards.glb",
    "Egg_Titan_Shards.glb",
    "Egg_Colossal_Shards.glb",
    "GroundSlam_Shards.glb",
)
EXPECTED_ACTIONS = ("PatrolWalk", "AlertRoar", "LungeAttack", "RideGlide")
EXPECTED_TEXTURES = (
    "flipbook_fire_4x4.png",
    "flipbook_void_4x4.png",
    "flipbook_frost_4x4.png",
    "ca_red.png",
    "ca_cyan.png",
)


def _mat_mul(a, b):
    out = [0.0] * 16
    for col in range(4):
        for row in range(4):
            out[col * 4 + row] = sum(a[k * 4 + row] * b[col * 4 + k] for k in range(4))
    return out


def _quat_to_mat(q):
    x, y, z, w = q
    return [
        1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y), 0,
        2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x), 0,
        2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y), 0,
        0, 0, 0, 1,
    ]


def _node_mat(n):
    if "matrix" in n:
        return n["matrix"]
    t = n.get("translation", [0, 0, 0])
    r = n.get("rotation", [0, 0, 0, 1])
    s = n.get("scale", [1, 1, 1])
    rm = _quat_to_mat(r)
    m = [0.0] * 16
    for col in range(3):
        for row in range(3):
            m[col * 4 + row] = rm[col * 4 + row] * s[col]
    m[12], m[13], m[14], m[15] = t[0], t[1], t[2], 1.0
    return m


def _xform(m, p):
    return [
        m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12],
        m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13],
        m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14],
    ]


def inspect_glb(path):
    with open(path, "rb") as f:
        magic, _ver, _length = struct.unpack("<III", f.read(12))
        if magic != 0x46546C67:
            raise RuntimeError(f"Invalid GLB header in {path}")
        clen, _ctype = struct.unpack("<II", f.read(8))
        gltf = json.loads(f.read(clen).decode("utf-8"))

    accessors = gltf.get("accessors", [])
    meshes = gltf.get("meshes", [])
    nodes = gltf.get("nodes", [])

    total_tris = 0
    max_submesh_tris = 0
    raw_max_span = 0.0

    for m in meshes:
        mtris = 0
        for prim in m.get("primitives", []):
            if "indices" in prim:
                mtris += accessors[prim["indices"]]["count"] // 3
            elif "POSITION" in prim.get("attributes", {}):
                mtris += accessors[prim["attributes"]["POSITION"]]["count"] // 3
            pos_idx = prim.get("attributes", {}).get("POSITION")
            if pos_idx is not None:
                acc = accessors[pos_idx]
                if "min" in acc and "max" in acc:
                    span = max(acc["max"][k] - acc["min"][k] for k in range(3))
                    raw_max_span = max(raw_max_span, span)
        total_tris += mtris
        max_submesh_tris = max(max_submesh_tris, mtris)

    mn = [1e9, 1e9, 1e9]
    mx = [-1e9, -1e9, -1e9]

    def visit(idx, parent_m):
        n = nodes[idx]
        m = _mat_mul(parent_m, _node_mat(n))
        if "mesh" in n:
            for prim in meshes[n["mesh"]].get("primitives", []):
                pos_idx = prim.get("attributes", {}).get("POSITION")
                if pos_idx is None:
                    continue
                acc = accessors[pos_idx]
                amin, amax = acc["min"], acc["max"]
                for x in (amin[0], amax[0]):
                    for y in (amin[1], amax[1]):
                        for z in (amin[2], amax[2]):
                            pt = _xform(m, [x, y, z])
                            for k in range(3):
                                mn[k] = min(mn[k], pt[k])
                                mx[k] = max(mx[k], pt[k])
        for ch in n.get("children", []):
            visit(ch, m)

    ident = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
    for s in gltf.get("scenes", []):
        for r in s.get("nodes", []):
            visit(r, ident)

    dims = [round(mx[k] - mn[k], 3) for k in range(3)] if mn[0] < 1e8 else [0.0, 0.0, 0.0]
    anims = [a.get("name", "") for a in gltf.get("animations", [])]
    joints = []
    for skin in gltf.get("skins", []):
        for j in skin.get("joints", []):
            joints.append(nodes[j].get("name", ""))

    return {
        "file": os.path.basename(path),
        "rel_path": os.path.relpath(path, PROJECT_ROOT),
        "bytes": os.path.getsize(path),
        "tris": total_tris,
        "meshes": len(meshes),
        "max_submesh_tris": max_submesh_tris,
        "world_dims_yup": dims,
        "raw_max_span": round(raw_max_span, 3),
        "under_10k_tris": total_tris < ROBLOX_TRI_LIMIT,
        "animations": anims,
        "bones": joints,
    }


def inspect_png(path):
    with open(path, "rb") as f:
        sig = f.read(8)
        if sig != b"\x89PNG\r\n\x1a\n":
            raise RuntimeError(f"Invalid PNG signature: {path}")
        _ihdr_len, ihdr_type = struct.unpack(">I4s", f.read(8))
        if ihdr_type != b"IHDR":
            raise RuntimeError(f"Missing IHDR in {path}")
        width, height, bit_depth, color_type, _c, _f, _i = struct.unpack(">IIBBBBB", f.read(13))
    return {
        "file": os.path.basename(path),
        "rel_path": os.path.relpath(path, PROJECT_ROOT),
        "bytes": os.path.getsize(path),
        "width": width,
        "height": height,
        "bit_depth": bit_depth,
        "has_alpha": color_type in (4, 6),
    }


def main():
    errors = []

    fractures = [inspect_glb(p) for p in sorted(glob.glob(os.path.join(FRAC_DIR, "*.glb")))]
    frac_names = {f["file"] for f in fractures}
    for exp in EXPECTED_FRACTURES:
        if exp not in frac_names:
            errors.append(f"Missing fracture export: {exp}")
    for f in fractures:
        if not (8 <= f["meshes"] <= 12):
            errors.append(f"{f['file']}: expected 8-12 shards/meshes, got {f['meshes']}")
        if f["tris"] >= FRACTURE_TRI_LIMIT:
            errors.append(f"{f['file']}: {f['tris']} tris >= {FRACTURE_TRI_LIMIT}")

    rigged = [inspect_glb(p) for p in sorted(glob.glob(os.path.join(RIGGED_DIR, "*.glb")))]
    if not rigged:
        errors.append("No rigged GLB found in assets/blender/exports/rigged/")
    for r in rigged:
        if not r["under_10k_tris"]:
            errors.append(f"{r['file']}: {r['tris']} tris >= {ROBLOX_TRI_LIMIT}")
        missing_anims = [a for a in EXPECTED_ACTIONS if a not in r["animations"]]
        if missing_anims:
            errors.append(f"{r['file']}: missing animations {missing_anims}")
        for req_bone in ("Root", "Spine", "Neck", "Head", "Jaw", "LeftWing", "RightWing", "Tail"):
            if req_bone not in r["bones"]:
                errors.append(f"{r['file']}: missing bone {req_bone}")

    optimized = [inspect_glb(p) for p in sorted(glob.glob(os.path.join(OPT_DIR, "*.glb")))]
    opt_names = {o["file"] for o in optimized}
    for name in FLAGGED_NAMES:
        fn = f"{name}.glb"
        if fn not in opt_names:
            errors.append(f"Missing optimized export: {fn}")
    for o in optimized:
        if not o["under_10k_tris"]:
            errors.append(f"optimized/{o['file']}: {o['tris']} tris >= {ROBLOX_TRI_LIMIT}")

    base_exports = [inspect_glb(p) for p in sorted(glob.glob(os.path.join(EXP_DIR, "*.glb")))]
    nyx = next((b for b in base_exports if b["file"] == "Nyxara.glb"), None)
    if nyx is None:
        errors.append("Missing base export Nyxara.glb")
    elif nyx["raw_max_span"] > 15.0:
        errors.append(f"Nyxara.glb raw_max_span={nyx['raw_max_span']}m (>15m scale outlier)")

    textures = []
    for tex in EXPECTED_TEXTURES:
        tp = os.path.join(TEX_DIR, tex)
        if not os.path.isfile(tp):
            errors.append(f"Missing texture: {tp}")
            continue
        info = inspect_png(tp)
        if info["width"] != 1024 or info["height"] != 1024:
            errors.append(f"{tex}: expected 1024x1024, got {info['width']}x{info['height']}")
        if not info["has_alpha"]:
            errors.append(f"{tex}: missing RGBA alpha channel")
        textures.append(info)

    manifest = {
        "generated_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "roblox_tri_limit": ROBLOX_TRI_LIMIT,
        "fracture_tri_limit": FRACTURE_TRI_LIMIT,
        "validation_passed": len(errors) == 0,
        "validation_errors": errors,
        "nyxara_normalization": nyx,
        "optimized_exports": optimized,
        "fracture_exports": fractures,
        "rigged_exports": rigged,
        "base_exports": base_exports,
        "textures": textures,
    }

    with open(MANIFEST_PATH, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(f"WROTE MANIFEST: {MANIFEST_PATH}")

    if errors:
        print("VALIDATION FAILED:")
        for e in errors:
            print("  ERROR:", e)
        sys.exit(1)

    print(
        f"VALIDATION PASSED: {len(optimized)} optimized, {len(fractures)} fractures, "
        f"{len(rigged)} rigged, {len(textures)} textures — all under Roblox limits."
    )


if __name__ == "__main__":
    main()
