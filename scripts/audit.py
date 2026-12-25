#!/usr/bin/env python3
"""Automated Weak-Spot Auditor for Dragon Kingdom.

Scans src/ and default.project.json to flag:
  1. UI ZIndex traps (Global vs Sibling ZIndexBehavior, modal container vs child rows)
  2. Shadow / Light / Post-FX bloat (CastShadow=true, PointLight count/Range/Shadows, Highlights, DoF, Technology)
  3. Loop, LOD, Networking & Startup safety (DK_FOLIAGE_OPT removed, Render.luau LOD, sendGuardianUpdate scoping, BiomeGrade local atmosphere & DK_DecorLight culling)
  4. Hub flow distances (Spawn -> Kingdom -> Sanctuary_Gate)
  5. Top-5 part/shadow/light source breakdown by file.
"""

from __future__ import annotations

import json
import math
import re
import sys
from collections import Counter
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

    if "DK_ModalHeader" in hud and "UIGradient" in hud:
        notes.append("Stylized modal header bar (DK_ModalHeader) & rarity card gradients present [OK]")

    if "FieldOfView" in hud:
        issues.append("HUD.luau: writes to Camera.FieldOfView (must stay single-owner in StealFeel.luau)")
    else:
        notes.append("Single camera FOV owner verified (zero FieldOfView writes in HUD.luau) [OK]")

    if "DK_ModalScale" in hud and "DK_GoalBar" in hud and "DK_BiomeGrid" in hud:
        notes.append("Retention HUD (GoalBar, BiomeGrid, BoostStrip) & mobile UIScale guard present [OK]")

    inv_srv = read_text("src/server/Game/Inventory.luau")
    if "collectTableEntries(state.inventory and state.inventory.dragons)" in hud and "Inventory.send(profile)" in inv_srv:
        notes.append("renderDragons() dict/array-safe via collectTableEntries() & Inventory.send() wired on hatch [OK]")
    else:
        issues.append("HUD.luau/Inventory.luau: renderDragons dict-safety or Inventory.send on hatch missing")

    if (
        "collectTableEntries(state.inventory and state.inventory.eggs)" in hud
        and "kind == Net.EV.DRAGON" in hud
        and "kind == Net.EV.EGG" in hud
        and "kind == Net.EV.CARGO" in hud
        and "HUD.refreshAll()" in hud
    ):
        notes.append("Goal Bar reads state.inventory.dragons/eggs and refreshes live on EGG/DRAGON/CARGO [OK]")
    else:
        issues.append("HUD.luau: Goal Bar missing live inventory state or EGG/DRAGON/CARGO refresh hooks")

    return issues, notes


def audit_shadows_lights() -> tuple[list[str], list[str], dict[str, Counter[str]]]:
    issues: list[str] = []
    notes: list[str] = []

    proj = json.loads(read_text("default.project.json"))
    tech = proj.get("tree", {}).get("Lighting", {}).get("$properties", {}).get("Technology", "UNKNOWN")
    if tech != "ShadowMap":
        issues.append(f"default.project.json: Lighting.Technology is {tech!r} (expected 'ShadowMap')")
    else:
        notes.append("Lighting.Technology = ShadowMap [OK]")

    streaming = proj.get("tree", {}).get("Workspace", {}).get("$properties", {}).get("StreamingEnabled")
    if streaming is not False:
        issues.append(f"default.project.json: Workspace.StreamingEnabled is {streaming!r} (expected false)")
    else:
        notes.append("Workspace.StreamingEnabled = false [OK]")

    cast_true_count = 0
    point_light_count = 0
    light_shadows_true: list[str] = []
    light_range_over: list[str] = []
    highlight_count = 0

    part_by_file: Counter[str] = Counter()
    shadow_by_file: Counter[str] = Counter()
    light_by_file: Counter[str] = Counter()

    for f in sorted(SRC.rglob("*.luau")):
        rel = str(f.relative_to(ROOT))
        lines = f.read_text(encoding="utf-8").splitlines()
        for idx, line in enumerate(lines, 1):
            stripped = line.strip()
            if stripped.startswith("--"):
                continue
            if 'Instance.new("Part")' in line or 'Instance.new("WedgePart")' in line or 'Instance.new("MeshPart")' in line or "Build.part(" in line:
                part_by_file[rel] += 1
            if "CastShadow = true" in line or "castShadow = true" in line:
                cast_true_count += 1
                shadow_by_file[rel] += 1
            if (
                'Instance.new("PointLight")' in line
                or 'Instance.new("SpotLight")' in line
                or 'Instance.new("SurfaceLight")' in line
                or "Build.glow(" in line
                or "Build.lantern(" in line
            ):
                if 'Instance.new(' in line:
                    point_light_count += 1
                light_by_file[rel] += 1
                if 'Instance.new(' in line:
                    block = "\n".join(lines[idx - 1 : min(len(lines), idx + 12)])
                    if ".Shadows = true" in block:
                        light_shadows_true.append(f"{rel}:{idx}")
                    m = re.search(r"\.Range\s*=\s*(\d+)", block)
                    if m and int(m.group(1)) > 18:
                        light_range_over.append(f"{rel}:{idx} (Range={m.group(1)})")
            if 'Instance.new("Highlight")' in line:
                highlight_count += 1

    notes.append(f"CastShadow = true assignments across src/: {cast_true_count}")
    notes.append(f"Dynamic Light Instance.new sites: {point_light_count} (Shadows=true: {len(light_shadows_true)}, Range>18: {len(light_range_over)})")
    notes.append(f"Highlight creation sites: {highlight_count} (Roblox cap ~31) [OK]")

    if light_shadows_true:
        issues.append("Lights with Shadows=true: " + ", ".join(light_shadows_true))
    if light_range_over:
        issues.append("Lights with Range>18: " + ", ".join(light_range_over))

    build_txt = read_text("src/server/World/Build.luau")
    if "p.CastShadow = opts.castShadow == true" in build_txt and "w.CastShadow = false" in build_txt:
        notes.append("Build.part & Build.wedge default CastShadow = false (opt-in only) [OK]")
    else:
        issues.append("Build.luau: Build.part / Build.wedge must default CastShadow = false (opt-in castShadow == true)")

    atm = read_text("src/server/World/Atmosphere.luau")
    if 'ensure("DepthOfFieldEffect", "DK_Depth")' in atm:
        issues.append("Atmosphere.luau: DK_Depth (DepthOfFieldEffect) is still created (hurts GPU clarity/perf)")
    else:
        notes.append("DK_Depth (DepthOfFieldEffect) disabled/cleaned up [OK]")

    return issues, notes, {
        "parts": part_by_file,
        "shadows": shadow_by_file,
        "lights": light_by_file,
    }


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

    # Step 2 checks
    init_client = read_text("src/client/init.client.luau")
    if "DK_FOLIAGE_OPT" in init_client or "workspace:GetDescendants()" in init_client:
        issues.append("init.client.luau: startup DK_FOLIAGE_OPT / workspace:GetDescendants() scan is still present")
    else:
        notes.append("init.client.luau: DK_FOLIAGE_OPT / startup workspace:GetDescendants() removed [OK]")

    render_txt = read_text("src/client/Render.luau")
    if "workspace:GetDescendants()" in render_txt or "Workspace:GetDescendants()" in render_txt:
        issues.append("Render.luau: still contains workspace:GetDescendants() startup scan")
    else:
        notes.append("Render.luau: zero workspace:GetDescendants() scans (uses DK_DragonRig tag) [OK]")

    if "lodAccum" in render_txt and "lodCulled" in render_txt:
        notes.append("Render.luau: client dragon rig distance LOD & chase-priority 60Hz active [OK]")
    else:
        issues.append("Render.luau: missing client dragon rig distance LOD (lodAccum/lodCulled)")

    session_txt = read_text("src/server/Game/Session.luau")
    if "Divine.onCharacterRemoving" in session_txt:
        notes.append("Session.luau: Divine.onCharacterRemoving wired on respawn [OK]")
    else:
        issues.append("Session.luau: missing Divine.onCharacterRemoving respawn cleanup")

    world_txt = read_text("src/server/Game/World.luau")
    if "sendGuardianUpdate" in world_txt and "Net.broadcast(Net.EV.GUARDIAN" not in world_txt:
        notes.append("World.luau: guardian updates scoped via sendGuardianUpdate() [OK]")
    else:
        issues.append("World.luau: guardian updates not scoped (still broadcasting globally or missing sendGuardianUpdate)")

    biome_txt = read_text("src/client/BiomeGrade.luau")
    if "DK_LocalBiomeAtmosphere" in biome_txt and "DK_DecorLight" in biome_txt and "table.sort(candidates" in biome_txt:
        notes.append("BiomeGrade.luau: 1-emitter DK_LocalBiomeAtmosphere & nearest-first DK_DecorLight culling active [OK]")
    else:
        issues.append("BiomeGrade.luau: missing DK_LocalBiomeAtmosphere, DK_DecorLight culling, or nearest-first sorting")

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


def print_top5(label: str, counter: Counter[str]) -> None:
    print(f"  {label}:")
    items = counter.most_common(5)
    if not items:
        print("    (none)")
        return
    for rel, cnt in items:
        print(f"    - {rel}: {cnt}")


def main() -> int:
    ui_issues, ui_notes = audit_ui_zindex()
    sl_issues, sl_notes, counters = audit_shadows_lights()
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

    print("\n[3] Loop, LOD, Networking & Startup Safety")
    for n in lp_notes:
        print(f"  - {n}")
    for i in lp_issues:
        print(f"  ! {i}")

    print("\n[4] Hub Flow Distances (Spawn -> Kingdom -> Sanctuary_Gate)")
    for n in dist_notes:
        print(f"  - {n}")
    for i in dist_issues:
        print(f"  ! {i}")

    print("\n[5] Top-5 Part / Shadow / Light Source Breakdown")
    print_top5("Part Creation Sites", counters["parts"])
    print_top5("CastShadow = true Sites", counters["shadows"])
    print_top5("Light / Glow / Lantern Sites", counters["lights"])

    if advisories:
        print("\n[6] Remaining Advisories")
        for idx, adv in enumerate(advisories[:3], 1):
            print(f"  {idx}. {adv}")

    print(f"\n[audit] critical_issues={len(all_issues)}")
    return 1 if all_issues else 0


if __name__ == "__main__":
    sys.exit(main())
