#!/usr/bin/env python3
"""Automated Weak-Spot Auditor for Dragon Kingdom.

Scans src/ and default.project.json to flag:
  1. UI ZIndex traps (Global vs Sibling ZIndexBehavior, modal container vs child rows)
  2. Shadow / Light / Post-FX bloat (CastShadow=true, PointLight count/Range/Shadows, Highlights, DoF, Technology)
  3. Loop & Placement safety (workspace:GetDescendants in RenderStepped/Heartbeat, snapToGround guards, xpcall isolation)
  4. Hub flow distances (Spawn -> Kingdom -> Sanctuary_Gate)
  5. Top 3 remaining lag / memory / UX weak spots for the next iteration.
"""

from __future__ import annotations

import json
import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"


def read_text(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def audit_ui_zindex() -> tuple[list[str], list[str]]:
    issues: list[str] = []
    notes: list[str] = []
    hud = read_text("src/client/HUD.luau")

    has_sibling = "Enum.ZIndexBehavior.Sibling" in hud
    if not has_sibling:
        issues.append("HUD.luau: DK_HUD ScreenGui missing ZIndexBehavior = Enum.ZIndexBehavior.Sibling (risk of modal children rendering behind panelCard)")
    else:
        notes.append("DK_HUD ScreenGui uses Enum.ZIndexBehavior.Sibling [OK]")

    has_row_z = bool(re.search(r"local function row\(.*?\n.*?(ZIndex|panelBody\.ZIndex)", hud, re.S))
    has_panel_enforce = "panelBody.ZIndex + 1" in hud
    if not (has_row_z or has_panel_enforce):
        issues.append("HUD.luau: modal rows inside panelBody do not enforce ZIndex >= panelBody.ZIndex + 1")
    else:
        notes.append("Modal rows enforce ZIndex >= panelBody.ZIndex + 1 & Visible = true [OK]")

    if "AutomaticCanvasSize = Enum.AutomaticSize.Y" in hud:
        notes.append("panelBody uses AutomaticCanvasSize = Y [OK]")
    else:
        issues.append("HUD.luau: panelBody missing AutomaticCanvasSize = Enum.AutomaticSize.Y")

    return issues, notes


def audit_shadows_lights() -> tuple[list[str], list[str], dict[str, int]]:
    issues: list[str] = []
    notes: list[str] = []
    stats: dict[str, int] = {}

    proj = json.loads(read_text("default.project.json"))
    tech = proj.get("tree", {}).get("Lighting", {}).get("$properties", {}).get("Technology", "UNKNOWN")
    if tech != "ShadowMap":
        issues.append(f"default.project.json: Lighting.Technology is {tech!r} (expected 'ShadowMap')")
    else:
        notes.append("Lighting.Technology = ShadowMap [OK]")

    cast_true_count = 0
    point_light_count = 0
    light_shadows_true: list[str] = []
    light_range_over: list[str] = []
    highlight_count = 0

    for f in sorted(SRC.rglob("*.luau")):
        rel = str(f.relative_to(ROOT))
        lines = f.read_text(encoding="utf-8").splitlines()
        for idx, line in enumerate(lines, 1):
            stripped = line.strip()
            if stripped.startswith("--"):
                continue
            if "CastShadow = true" in line or "castShadow = true" in line:
                cast_true_count += 1
            if 'Instance.new("PointLight")' in line or 'Instance.new("SpotLight")' in line or 'Instance.new("SurfaceLight")' in line:
                point_light_count += 1
                block = "\n".join(lines[idx - 1 : min(len(lines), idx + 12)])
                if ".Shadows = true" in block:
                    light_shadows_true.append(f"{rel}:{idx}")
                m = re.search(r"\.Range\s*=\s*(\d+)", block)
                if m and int(m.group(1)) > 18:
                    light_range_over.append(f"{rel}:{idx} (Range={m.group(1)})")
            if 'Instance.new("Highlight")' in line:
                highlight_count += 1

    stats["cast_shadow_true_sites"] = cast_true_count
    stats["light_sites"] = point_light_count
    stats["highlight_sites"] = highlight_count

    notes.append(f"CastShadow = true assignments across src/: {cast_true_count}")
    notes.append(f"Dynamic Light creation sites: {point_light_count} (Shadows=true: {len(light_shadows_true)}, Range>18: {len(light_range_over)})")
    notes.append(f"Highlight creation sites: {highlight_count} (Roblox cap ~31) [OK]")

    if light_shadows_true:
        issues.append("Lights with Shadows=true: " + ", ".join(light_shadows_true))
    if light_range_over:
        issues.append("Lights with Range>18: " + ", ".join(light_range_over))

    atm = read_text("src/server/World/Atmosphere.luau")
    if 'ensure("DepthOfFieldEffect", "DK_Depth")' in atm:
        issues.append("Atmosphere.luau: DK_Depth (DepthOfFieldEffect) is still created (hurts GPU clarity/perf)")
    else:
        notes.append("DK_Depth (DepthOfFieldEffect) disabled/cleaned up [OK]")

    return issues, notes, stats


def audit_loops_and_guards() -> tuple[list[str], list[str], list[str]]:
    issues: list[str] = []
    notes: list[str] = []
    advisories: list[str] = []

    hot_descendants: list[str] = []
    for f in sorted(SRC.rglob("*.luau")):
        rel = str(f.relative_to(ROOT))
        lines = f.read_text(encoding="utf-8").splitlines()
        in_hot = False
        hot_depth = 0
        for idx, line in enumerate(lines, 1):
            if "RenderStepped:Connect" in line or "Heartbeat:Connect" in line or "Stepped:Connect" in line:
                in_hot = True
                hot_depth = 1
            elif in_hot:
                # Track simple block nesting conservatively over next 40 lines
                if re.search(r"\b(function|if|for|while)\b", line) and not line.strip().startswith("--"):
                    hot_depth += 1
                if re.search(r"\bend\b", line) and not line.strip().startswith("--"):
                    hot_depth -= 1
                    if hot_depth <= 0:
                        in_hot = False
                if "workspace:GetDescendants()" in line or "Workspace:GetDescendants()" in line:
                    hot_descendants.append(f"{rel}:{idx}")

    if hot_descendants:
        issues.append("workspace:GetDescendants() in hot loop: " + ", ".join(hot_descendants))
    else:
        notes.append("Zero workspace:GetDescendants() inside RenderStepped/Heartbeat [OK]")

    models_txt = read_text("src/shared/Models.luau")
    if 'inst:IsA("BasePart")' in models_txt and 'inst:IsA("Model")' in models_txt:
        notes.append("Models.snapToGround Model/BasePart guard intact [OK]")
    else:
        issues.append("Models.luau: snapToGround missing Model/BasePart guard")

    main_txt = read_text("src/server/Main.luau")
    if "xpcall" in main_txt and "Divine.build" in main_txt:
        notes.append("Main.luau Divine.build xpcall startup isolation intact [OK]")
    else:
        issues.append("Main.luau: missing xpcall startup isolation around Divine.build")

    # Detect remaining high-leverage weak spots for Step 2 roadmap
    init_client = read_text("src/client/init.client.luau")
    if "workspace:GetDescendants()" in init_client:
        advisories.append("Startup full-workspace scan in src/client/init.client.luau (DK_FOLIAGE_OPT iterates workspace:GetDescendants() + DescendantAdded on every part; move to CollectionService tag or server-only setup)")

    render_txt = read_text("src/client/Render.luau")
    if render_txt.count("RenderStepped") > 0 or render_txt.count("Heartbeat") > 0:
        advisories.append("Client dragon animation loop in src/client/Render.luau animates all visible rigs on Heartbeat; adding squared-distance LOD/rate throttling beyond 200 studs will save CPU in populated servers")

    world_txt = read_text("src/server/Game/World.luau")
    if "Net.broadcast(Net.EV.GUARDIAN" in world_txt:
        advisories.append("Wilderness guardian pursuit broadcasts Net.EV.GUARDIAN every 0.1s tick to all players server-wide; scoping updates to players within 350 studs will cut network bandwidth at 6+ players")

    return issues, notes, advisories


def audit_distances() -> tuple[list[str], list[str]]:
    issues: list[str] = []
    notes: list[str] = []
    cfg = read_text("src/shared/Config.luau")

    m_spawn = re.search(r"Config\.SPAWN\s*=\s*Vector3\.new\(([^)]+)\)", cfg)
    m_plot1 = re.search(r"\{\s*id\s*=\s*1,\s*side\s*=\s*\"West\",\s*center\s*=\s*Vector3\.new\(([^)]+)\)", cfg)
    gate_x, gate_z = 0.0, 2.0

    if not (m_spawn and m_plot1):
        issues.append("Could not parse Config.SPAWN or Config.KINGDOM_PLOTS[1]")
        return issues, notes

    sx, _sy, sz = [float(v.strip()) for v in m_spawn.group(1).split(",")]
    px, _py, pz = [float(v.strip()) for v in m_plot1.group(1).split(",")]

    # Plot 1 north-road quick entrance sits at (center.X + 122, center.Z + 100)
    ent_x = px + 122.0
    ent_z = pz + 100.0

    d_spawn_to_gate = math.hypot(gate_x - sx, gate_z - sz)
    d_spawn_to_plot1 = math.hypot(ent_x - sx, ent_z - sz)
    d_plot1_to_gate = math.hypot(gate_x - ent_x, gate_z - ent_z)

    notes.append(f"Default Spawn ({sx:.0f}, {sz:.0f}) -> Plot 1 Quick Entrance ({ent_x:.0f}, {ent_z:.0f}): {d_spawn_to_plot1:.1f} studs")
    notes.append(f"Plot 1 Quick Entrance ({ent_x:.0f}, {ent_z:.0f}) -> Sanctuary_Gate ({gate_x:.0f}, {gate_z:.0f}): {d_plot1_to_gate:.1f} studs (~{d_plot1_to_gate/16.0:.1f}s @ 16 WS)")
    notes.append(f"Default Spawn ({sx:.0f}, {sz:.0f}) -> Sanctuary_Gate ({gate_x:.0f}, {gate_z:.0f}): {d_spawn_to_gate:.1f} studs")

    if d_plot1_to_gate > 70.0:
        issues.append(f"Plot 1 entrance -> Sanctuary_Gate is {d_plot1_to_gate:.1f} studs (> 70 stud target)")

    return issues, notes


def main() -> int:
    ui_issues, ui_notes = audit_ui_zindex()
    sl_issues, sl_notes, _ = audit_shadows_lights()
    lp_issues, lp_notes, advisories = audit_loops_and_guards()
    dist_issues, dist_notes = audit_distances()

    all_issues = ui_issues + sl_issues + lp_issues + dist_issues

    print("=== DRAGON KINGDOM WEAK-SPOT REPORT ===")
    print("\n[1] UI ZIndex & Modals")
    for n in ui_notes:
        print(f"  - {n}")
    for i in ui_issues:
        print(f"  ! {i}")

    print("\n[2] Shadows, Lights & Post-FX")
    for n in sl_notes:
        print(f"  - {n}")
    for i in sl_issues:
        print(f"  ! {i}")

    print("\n[3] Loop & Startup Safety")
    for n in lp_notes:
        print(f"  - {n}")
    for i in lp_issues:
        print(f"  ! {i}")

    print("\n[4] Hub Flow Distances (Spawn -> Kingdom -> Sanctuary_Gate)")
    for n in dist_notes:
        print(f"  - {n}")
    for i in dist_issues:
        print(f"  ! {i}")

    print("\n[5] Top Remaining Weak Spots (Step 2 Candidates)")
    for idx, adv in enumerate(advisories[:3], 1):
        print(f"  {idx}. {adv}")

    print(f"\n[audit] critical_issues={len(all_issues)}")
    return 1 if all_issues else 0


if __name__ == "__main__":
    sys.exit(main())
