# OPEN-SOURCE LIBRARIES — survey for Dragon Kingdom

**Prepared:** 18 December 2026. **Star counts, licences and last-push dates read from the GitHub REST API on 18 December 2026** (`gh api`, authenticated). Stars move; treat the numbers as a snapshot, not a ranking.
**Goal:** find mature, free, permissively licensed GitHub projects that can be used *in* Dragon Kingdom without spending money, publishing anything, or importing anything from Dragon Nest, Kingdom Vale, SHIFT or Celestial.

## Method and rules applied

- Every candidate was checked for: stars, SPDX licence, `pushed_at` date and archived flag. Repos that could not be resolved are marked **not found** and not recommended.
- Search results were noisy: `gh api search/repositories` returned many freshly created, unlicensed repos with SEO-style names ("... 2026 ...", all ~68 stars, pushed the same day). Those are excluded on sight. Only repos with a real history, a recognised author and an explicit licence are listed below.
- **Constraints kept:** zero spend, nothing published, nothing installed. This document is a recommendation; nothing from it has been added to the build or pushed to Studio.
- **Licence hygiene:** MIT/Apache-2.0 items are safe to vendor into the runtime (keep the notice). MPL-2.0 items (Rojo, Wally, Lune, StyLua, Selene) are dev-time tools only — not linked into the game. CC-BY-4.0 (`Roblox/creator-docs`) is documentation; do not copy text into the game without attribution. Unlicensed repos (`Roblox-Client-Tracker`) are reference dumps only, read, never copy.
- If any library is later adopted, record it in `docs/THIRD_PARTY.md` with licence text and commit SHA.

## Surveyed repositories (snapshot 18 Dec 2026)

| Repo | Stars | Licence | Last push | State | What it is |
|---|---:|---|---|---|---|
| [rojo-rbx/rojo](https://github.com/rojo-rbx/rojo) | 1,984 | MPL-2.0 | 2026-12-18 | active | Source → `.rbxlx` build tool (**already used**) |
| [UpliftGames/wally](https://github.com/UpliftGames/wally) | 531 | MPL-2.0 | 2026-10-12 | active | Package manager for Roblox (**installed, no manifest yet**) |
| [lune-org/lune](https://github.com/lune-org/lune) | 1,019 | MPL-2.0 | 2026-11-30 | active | Standalone Luau runtime for offline scripts/tests |
| [luau-lang/luau](https://github.com/luau-lang/luau) | 6,238 | MIT | 2026-12-16 | active | Upstream Luau language + CLI (`luau`, `luau-analyze`) |
| [JohnnyMorganz/StyLua](https://github.com/JohnnyMorganz/StyLua) | 2,379 | MPL-2.0 | 2026-12-13 | active | Lua/Luau formatter (**installed, no config**) |
| [Kampfkarren/selene](https://github.com/Kampfkarren/selene) | 861 | MPL-2.0 | 2026-11-30 | active | Lua/Luau linter (**installed, no config**) |
| [JohnnyMorganz/luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) | 589 | MIT | 2026-12-17 | active | Language server + type checker + Rojo sourcemap |
| [Roblox/creator-docs](https://github.com/Roblox/creator-docs) | 957 | CC-BY-4.0 | 2026-12-17 | active | Official Creator Docs source (reference) |
| [MaximumADHD/Roblox-Client-Tracker](https://github.com/MaximumADHD/Roblox-Client-Tracker) | 587 | none | 2026-12-14 | active | Automated API dumps / reflection metadata (reference) |
| [Roblox/studio-rust-mcp-server](https://github.com/Roblox/studio-rust-mcp-server) | 515 | MIT | 2026-04-03 | **archived** | Old standalone Studio MCP server (we already drive Studio via MCP) |
| [Intelfy-Co/rbx-headless](https://github.com/Intelfy-Co/rbx-headless) | 101 | MIT | 2026-12-17 | new, unvetted | Headless Luau test runner without Studio |
| **Persistence** | | | | | |
| [MadStudioRoblox/ProfileStore](https://github.com/MadStudioRoblox/ProfileStore) | 384 | Apache-2.0 | 2025-07-31 | active | Session-locked DataStore profiles, retries, autosave (successor to ProfileService) |
| [MadStudioRoblox/ProfileService](https://github.com/MadStudioRoblox/ProfileService) | 332 | Apache-2.0 | 2024-10-13 | legacy | Previous generation of ProfileStore |
| [MadStudioRoblox/Replica](https://github.com/MadStudioRoblox/Replica) | 79 | Apache-2.0 | 2025-08-07 | active | Server→client state replication built on ProfileStore |
| **Networking** | | | | | |
| [1Axen/blink](https://github.com/1Axen/blink) | 209 | MIT | 2026-12-11 | active | IDL compiler → buffer networking |
| [ffrostfall/ByteNet](https://github.com/ffrostfall/ByteNet) | 190 | MIT | 2025-08-01 | active | Buffer-based networking library |
| [roblox-aurora/rbx-net](https://github.com/roblox-aurora/rbx-net) | 108 | MIT | 2025-01-30 | slow | Multi-language networking framework |
| **UI / state / motion** | | | | | |
| [dphfox/Fusion](https://github.com/dphfox/Fusion) | 836 | MIT | 2026-02-02 | active | Reactive state + UI |
| [jsdotlua/react-lua](https://github.com/jsdotlua/react-lua) | 590 | MIT | 2025-05-23 | active | React port for Roblox |
| [centau/vide](https://github.com/centau/vide) | 377 | MIT | 2026-10-26 | active | Reactive Luau UI library |
| [littensy/charm](https://github.com/littensy/charm) | 280 | MIT | 2026-11-27 | active | Atomic state management |
| [littensy/ripple](https://github.com/littensy/ripple) | 146 | MIT | 2026-07-18 | active | Motion / spring library |
| [SirMallard/Iris](https://github.com/SirMallard/Iris) | 375 | MIT | 2026-12-12 | active | Immediate-mode debug GUI |
| [Roblox/roact](https://github.com/Roblox/roact) | 625 | Apache-2.0 | 2023-12-13 | **archived** | Legacy React port |
| **Gameplay / ECS / spatial** | | | | | |
| [Ukendio/jecs](https://github.com/Ukendio/jecs) | 491 | MIT | 2026-12-04 | active | Fast ECS for Luau |
| [matter-ecs/matter](https://github.com/matter-ecs/matter) | 121 | MIT | 2024-12-31 | stale | Older ECS |
| [1ForeverHD/ZonePlus](https://github.com/1ForeverHD/ZonePlus) | 102 | MIT | 2024-07-04 | slow | Part-based zones/region checking |
| **Frameworks & utilities** | | | | | |
| [Quenty/NevermoreEngine](https://github.com/Quenty/NevermoreEngine) | 653 | MIT | 2026-12-17 | active | Very large game framework / loader |
| [Sleitnick/Knit](https://github.com/Sleitnick/Knit) | 634 | MIT | 2024-07-31 | **archived** | Lightweight service framework |
| [Sleitnick/RbxUtil](https://github.com/Sleitnick/RbxUtil) | 485 | MIT | 2026-11-21 | active | Grab-bag of utility modules |
| [evaera/roblox-lua-promise](https://github.com/evaera/roblox-lua-promise) | 362 | MIT | 2024-08-06 | stable | Promise implementation |
| [howmanysmall/Janitor](https://github.com/howmanysmall/Janitor) | 157 | MIT | 2026-07-28 | active | Cleanup / connection management |
| [evaera/Cmdr](https://github.com/evaera/Cmdr) | 564 | MIT | 2026-11-26 | active | In-game command console |
| [Epix-Incorporated/Adonis](https://github.com/Epix-Incorporated/Adonis) | 530 | MIT | 2026-12-12 | active | Server administration suite |

Not found under the names checked: `Sleitnick/Trove`, `Sleitnick/CameraShaker`, `nayrdeki/SimplePath`, `Data-Oriented-House/t`, `Quenty/Brio`, `Quenty/Signal`. Not recommended or not needed; listed only so the search is reproducible.

## What Dragon Kingdom already does itself

| Need | Current implementation | Verdict on outside libraries |
|---|---|---|
| Persistence, sanitising, session lock | `src/server/Data/Profiles.luau` (in-memory fallback, versioned, uid dedupe, `markDirty`) | **ProfileStore is the one upgrade worth doing before publishing** |
| Remotes & validation | `src/shared/Net.luau` + `Remotes.luau` (rate limits, request/response direction fixed, 5 Hz STATS throttle) | Not needed at 6-player scale; measure before touching |
| Egg/guardian ownership, theft, flight, capture, conquest, Divine | `src/server/Game/*` custom state machines | No library fits; ECS would be a rewrite with no player-visible gain |
| Regions, hub, wilderness boundary | `src/shared/Regions.luau` deterministic grid (15 regions × 2,048 long = 30,720 studs; 840 wide) | ZonePlus is part-based and would duplicate this; skip |
| HUD / panels / toasts | `src/client/HUD.luau` imperative, landscape, 44 px targets, rebuilds decoupled from ticks | Reactive UI libs (Fusion/Vide/React-lua) are a rewrite risk; skip for core HUD |
| VFX/rigs/audio | `src/client/Render.luau`, `Effects.luau`, `HatchVFX.luau`, `TreadmillVFX.luau`, `Sfx.luau` | Optional Ripple for UI springs; Iris for a dev-only tuning panel |
| Build/sync | Rojo + `scripts/sync_studio.mjs` | Already assembled from the best of the list |

## Recommendations

### 1. Adopt: ProfileStore for the save layer (before publishing) — highest impact
**Why:** our economy is the thing most likely to be exploited or lost. ProfileStore (Apache-2.0, same author as the well-known ProfileService) provides cross-server session locking, retry/backoff on DataStore errors, periodic autosave and safe `:Release()` on leave — exactly the guarantees a player-run economy needs. Our `Profiles.luau` covers versioning/sanitising but the session locking is home-grown.
**How:** add `Packages = { ["@wally"] = "..." }` in `default.project.json`, `wally.toml` with `madstudioroblox/profilestore`, route `Profiles.load/save/remove` through the profile handle, keep `sanitize()` and `makeDirty()` as the single validation boundary.
**Caveats:** DataStore only works in a published place, so the local Studio acceptance remains on the in-memory fallback; test the real path in a separate published test place later (not in scope now, costs nothing but we are not publishing yet). Medium effort — schedule as its own task, not a drive-by change.
**Status: ADOPTED 18 Dec 2026.** Installed via Wally (`lm-loleris/profilestore@1.0.3`) into `ServerPackages/` — see `docs/MASTER_LEDGER.md` 10.15; local Studio runs it in Mock mode until the place is published and API access is enabled.

### 2. Adopt: offline tooling with what is already installed (zero runtime risk)
- **`selene` + `StyLua`**: **selene adopted 18 Dec 2026** (`selene.toml`, `roblox.yml`, `scripts/check.sh`: 0 errors / 76 warnings); both binaries are already on this machine but there is no `selene.toml`/`stylua.toml` and no CI. Add configs matched to the codebase's existing style (don't reformat the world in the same commit), then lint. Selene catches shadowing, unused variables, unsafe globals across 300-species tables far faster than Studio.
  - Note: a default `stylua --check src` reports every file as unformatted because the project doesn't follow stylua defaults; adding a `stylua.toml` tuned to current style (or a one-time format commit) is the precondition.
- **`luau-lsp`** (MIT, not installed): type checking + go-to-definition for the shared data tables and remotes. Optional install, dev-only, no game dependency. Use `rojo sourcemap default.project.json -o sourcemap.json`.
- **`lune`** (MPL-2.0, not installed): run offline scripts, e.g. assert `docs/CATALOGUE.json` has 300 species / 300 eggs / 8 rarities / 60 families / 15 regions without launching Studio. Pure-Luau shared modules can be loaded directly; modules touching `Vector3`/`Instance` need small stubs.
- **`Roblox/creator-docs` + `Roblox-Client-Tracker`**: reference only; check an API property name before guessing (already how `rbx-device-simulator`, `rbx-input-action-system`, Streaming properties were verified).

### 3. Evaluate: buffer networking (Blink or ByteNet) — only if bandwidth shows up in profiling
**Why:** both give typed, IDL-defined, buffer-serialised remotes, reducing packet size and malformed-payload bugs. Blink is the more actively developed (Dec 2026) and is a compiler; ByteNet is simpler and stable.
**How:** a 1-day spike: replace one high-traffic event (egg state broadcast or battle frames) behind the existing `Net` façade, compare client `Stats` network in/out in a 2-player session. **Do not** migrate all remotes blindly; current payloads are small and the custom `Net` already has request direction, per-player throttling and 5 Hz stats.
**Status: EVALUATE.** Skip `rbx-net`.

### 4. Optional: Ripple for UI motion — small, low risk
MIT, tiny, made by the same author as `charm`/`flux`. Could drive HUD panel slide-ins, toast enter/exit and the battle bar fill smoothly instead of manual `TweenService`. Keep it off the hot path; test on the mobile emulator (44 px targets and frame pacing must not regress). **Status: INSTALLED 18 Dec 2026 (`littensy/ripple@0.10.2`, `Packages/`), not yet referenced by gameplay code — wire a small motion case and measure on mobile before wider use.**

### 5. Optional: Iris as a dev-only tuning panel — do not ship to players
Iris (MIT, active) is an immediate-mode debug GUI. A single `if RunService:IsStudio()` overlay could expose the VFX tunables (`Config.VFX`), guardian counts per region and the STATS counters that the ledger calls "tuned in play". It is MIT, so shipping is allowed, but hiding it behind a Studio/attribute flag avoids a mobile HUD regression. **Status: OPTIONAL, dev-only.**

### 6. Explicitly skip

| Repo / family | Why not |
|---|---|
| ECS (Jecs, Matter) | Guardians are a small fixed set ticked at 10 Hz; converting is a rewrite with no player-visible benefit. |
| Fusion / Vide / React-lua / Roact / Charm | Our imperative HUD is already decoupled and verified on mobile (landscape, 44 px, rebuilds no longer reset scroll/rename). Adopting a reactive UI layer would touch every screen and risk the acceptance evidence. |
| ZonePlus | Regions are deterministic math; adding part-based zones duplicates logic and adds instances. |
| Knit, NevermoreEngine | Framework-level rewrites; Knit is archived, Nevermore is enormous. |
| Adonis, Cmdr (in shipped game) | Admin suites expand the attack surface for a PvP egg-stealing game and require admins; Cmdr as a dev-only command bar is unnecessary because the 18-stage Acceptance harness already drives everything. |
| TestEZ / Roact | It is **archived**; if we add unit tests use `jest-lua` or Lune scripts instead. |
| `roblox-suite` / AI-skill repos and SEO-named repos | No licence / no track record / same-day creation; not dependencies. |
| `studio-rust-mcp-server` | Archived; we already have a working Studio MCP path. |

## Suggested order if we act

1. Add `stylua.toml` + `selene.toml` + a lint script (no runtime change, binaries already installed).
2. Add `lune` offline catalogue assertions (optional install) if data-file drift is a concern.
3. Plan the ProfileStore migration as a separate, tested change; keep the in-memory fallback for local Studio.
4. One networking spike with Blink or ByteNet; adopt only if the numbers justify it.
5. Optional polish: Ripple on HUD motion; Iris dev overlay for `Config.VFX`.

Nothing in this list costs money, publishes an experience, or imports code or assets from any prior project.
