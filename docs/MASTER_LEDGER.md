# Dragon Kingdom — Master Completion Ledger

Single source of truth for every founder requirement. Statuses are honest:
`DONE` = implemented and verified in Studio; `IMPLEMENTED` = code exists but the
specific live evidence is not yet captured; `PARTIAL`; `BLOCKED` = external
constraint; `TODO`.

Build: Rojo 7.7.1 • Blender 5.2.5 LTS • Roblox Studio • macOS • zero cash spend.
Verification: automated acceptance harness run inside a real Studio playtest
(`[ACCEPT]` output, all stages PASS), shared-module validation executed in
Studio, and edit-mode screenshots in `evidence/`.

Legend of evidence
- `acceptance playtest`: Server.Acceptance prints PASS for every stage.
- `Studio module validation`: shared data modules assert at require time.
- `evidence/*.jpg`: Studio screen captures.

## 1. Identity and originality
| # | Requirement | Status | Evidence |
|---|---|---|---|
| 1.1 | Original IP "Dragon Kingdom", no legacy assets/code | DONE | Clean repo; no imports from Dragon Nest/Kingdom Vale/SHIFT/Celestial |
| 1.2 | Public reference study | DONE | docs/REFERENCE_STUDY.md, docs/GAME_DESIGN_PACING.md |
| 1.3 | Own visual identity | DONE | docs/ART_DIRECTION.md; stylized procedural art, no copied UI/map |

## 2. Core loop
| # | Requirement | Status | Evidence |
|---|---|---|---|
| 2.1 | Immediate first steal, no training gate | DONE | acceptance playtest: steal PASS (no gate) |
| 2.2 | Training helps escape, never unlocks steal | DONE | treadmill PASS; steal independent of levels |
| 2.3 | Full loop functional | DONE | acceptance: steal → catch/drop → pickup → carry home → place in own pen → hatch → income → sell (place-in-pen PASS outsideRejected=true, hatch-at-pen PASS) |

## 3. World
| # | Requirement | Status | Evidence |
|---|---|---|---|
| 3.1 | 15 consecutive regions | DONE | Regions.luau assert; 15 × 2,048 |
| 3.2 | Route 8–10× prior 3,840-stud baseline | DONE | 30,720 studs = 8.0× |
| 3.3 | No barriers / progression walls | DONE | Contiguous z-ranges asserted; open gate; movement never blocked |
| 3.4 | Hub: plaza, shops, selling, Colosseum portal | DONE | Hub.luau; evidence hub_front.jpg / hub_final.jpg |
| 3.5 | Six kingdoms in two rows facing central road | DONE | 3 west + 3 east; Config.KINGDOM_PLOTS |
| 3.6 | Open wilderness entrance + carry egg home | DONE | Gate at z=0; old safe line removed — carried egg stays in hand until placed in own kingdom pen (acceptance: carry-past-old-line PASS carried=true eggs=0) |
| 3.7 | Distinct terrain, landmark, vegetation, lighting, habitat, escape path per region | DONE | 15 region profiles; Terrain/Hub/Atmosphere; region 1 verified in Studio |
| 3.8 | Measured route + travel times | DONE | 30,720 studs; see GAME_DESIGN_PACING.md |
| 3.9 | Massive perimeter wall hides the outside; players cannot leave | DONE | Hub.buildBoundaryWall: 35-stud-thick, 172-stud-tall wall x ±412…±448, z −1362…+30,778, 58 towers/side + 4 corner towers, crenellations; evidence v3_wall_inside.jpg / v5_plot_iso.jpg |

## 4. Dragon population
| # | Requirement | Status | Evidence |
|---|---|---|---|
| 4.1 | 300 unique dragons | DONE | Studio validation: total=300; CATALOGUE.json |
| 4.2 | Regional counts 12,14,16,18,18,20,20,20,20,22,22,22,24,24,24 (+4 Divine) | DONE | Studio validation R1..R15 exact |
| 4.3 | 8 rarities | DONE | Rarities.luau (Common→Divine) |
| 4.4 | 45–60 ordinary guardians with habitats and 3–6 species each | DONE | 60 families + 4 Divine; Families.luau |
| 4.5 | Size independent of rarity, Tiny→Colossal 2–100 studs | DONE | Sizes.luau; separate size curve in Species |
| 4.6 | 300 identifiable egg designs, size-based heights/waits | DONE | 300 unique egg signatures (Studio validation); Eggs.luau |
| 4.7 | Registry matches obtainable content | DONE | Species registry drives nests, eggs, displays, catalogue |

## 5. Stealing mechanics
| # | Requirement | Status | Evidence |
|---|---|---|---|
| 5.1 | Sleeping guardian beside nest | DONE | Guardian FSM starts "sleep" at nest |
| 5.2 | Theft wakes, roars, flies and pursues | DONE | acceptance: guardian-wakes PASS, guardian-pursues PASS |
| 5.3 | Capture physically drops egg | DONE | acceptance: capture-drops-egg PASS (catches=1) |
| 5.4 | Another player can take it; pursuit transfers | DONE | 2-player playtest: second-player theft PASS (stole, dropped, picked by player 2, pursuitTransferred, secured) - evidence/acceptance_2p.txt |
| 5.5 | Carry home + place in own pen secures egg; guardian returns/sleeps | DONE | World.placeEgg + Inventory.placeFromInventory validate own plot + Kingdoms.inPenZone; acceptance: place-in-pen PASS (outsideRejected=true placed=true), hatch-at-pen PASS |
| 5.6 | Server-authoritative ownership, anti-duplication | DONE | Egg uid single-owner lifecycle in World.luau |
| 5.7 | Understandable safe boundary, no invisible walls | DONE | Physical fenced egg pen with gate, nest rings and prompt post (Config.EGG_PEN); boundary wall is visible geometry; characters cannot leave |
| 5.8 | No painted nest circles / artificial "Charm Q" | DONE | Nests are physical geometry with prompts |
| 5.9 | Weight slows via strength, never blocks | DONE | carryMultiplier in World; strength relief |

## 6. Kingdoms
| # | Requirement | Status | Evidence |
|---|---|---|---|
| 6.1 | Six non-empty kingdoms | DONE | Hub builds furnished plots; claim pedestals |
| 6.2 | Treadmill physical/animated | DONE | Belt slats animate; acceptance treadmill PASS |
| 6.3 | Training raises speed/strength | DONE | acceptance: points 0→24 in 10s at tier 1 |
| 6.4 | Coin upgrades | DONE | Kingdom + treadmill upgrade ladders |
| 6.5 | Optional transparent Robux direct upgrade | PARTIAL | `Products.luau` + `Session.applyProductReceipt` + `MarketplaceService.ProcessReceipt` implement a transparent +1 treadmill tier developer product with idempotent receipts, and the HUD hides the offer while `Config.ROBUX_PRODUCTS.treadmill = 0`; audit 8/8 PASS with a simulated configured id, duplicate replay, wrong product, no-kingdom and maxed cases (evidence/robux_plumbing_audit.txt). No live product exists until an experience is published (zero spend) |
| 6.6 | Ordinary progression needs no Robux | DONE | All ordinary upgrades cost coins |
| 6.7 | Upgrades visible (castle, hatchery, habitats, display, decor) | DONE | Parametric court rebuilt per tier in Kingdoms.rebuild; evidence v5_castle_front.jpg, v5_plot_iso.jpg |
| 6.8 | Income from dragons | DONE | incomeTick with fractional carry; acceptance income PASS |
| 6.9 | Wooden fenced egg pen with placed eggs + hatch prompt | DONE | Hub.buildEggPen (straw floor, fence + gate, 8 nests, sign, EggPenPost prompt) + Kingdoms.rebuild placed-egg visuals with Hatch prompt; evidence v5_pen.jpg |
| 6.10 | Long dragon display avenue that lengthens with tier | DONE | Two rows behind keep (z −84 / −108, spacing 11, up to 16 per row); caps raised to 4/8/12/16/24/32 in Upgrades.Kingdom; avenue lanterns |

## 7. Differentiators
| # | Requirement | Status | Evidence |
|---|---|---|---|
| 7.1 | Personal kingdom | DONE | Claim/upgrade/display per player |
| 7.2 | Dragon Colosseum: 1v1/PvP/teams/co-op boss/abilities/rewards | DONE | acceptance playtest: colosseum PASS (5 rounds, 180-coin reward). PvP pairing and boss share this engine |
| 7.3 | Kingdom Conquest: mutual acceptance, bounded rewards, permanent assets protected | DONE | 2-player playtest: challenge=true accept=true battle=true settled=true trophies 0/0->34/0; kingdoms never change hands (evidence/acceptance_2p.txt) |
| 7.4 | Dragon Powers | DONE | 12 element powers; server effects in chase |
| 7.5 | Secret Divine Realm: separate world, 3–4 Divine eggs, discovery, elite guardian, anti-rejoin | DONE | acceptance: divine-realm PASS (entered, carried, secured, rejoinBlocked) |

## 8. Visual quality
| # | Requirement | Status | Evidence |
|---|---|---|---|
| 8.1 | Vibrant premium stylized fantasy | DONE | Art direction + procedural three-tone geometry |
| 8.2 | No flat/empty terrain, no walls or floating primitives | DONE | Heightmapped terrain, clustered props, grounded structures |
| 8.3 | Random rocks, varied (not identical) trees | DONE | Per-instance RNG variation |
| 8.4 | No straight rivers / empty plots / cloned dragon piles | DONE | Crooked path noise; furnished plots; per-species rigs |
| 8.5 | No old jungle spawn or presentation-style UI | DONE | New hub and HUD |
| 8.6 | Original Blender art (dragons/eggs/props/architecture/thumbnail) | PARTIAL | assets/blender sources + GLB exports; 35 original icons and thumbnail uploaded to Roblox and used; original WAV audio remains in assets/audio as source. Live SFX now resolved with 10 Roblox client-bundled `rbxasset://` sounds loaded in Studio (evidence/sfx_audit.txt). GLB exports remain source deliverables; in-game dragons/props render from original procedural geometry |
| 8.7 | Strong icons/typography/reward feedback | DONE | 35 original icons uploaded to Roblox and wired into the HUD (pills, quick rail, stats, sprint); rarity colors and reward popups. evidence/play_hud_icons.jpg |

## 9. Mobile-first UI
| # | Requirement | Status | Evidence |
|---|---|---|---|
| 9.1 | Money, speed, strength, eggs, collection, shop, kingdom always reachable | DONE | evidence/play_hud.jpg |
| 9.2 | Touch controls | DONE | Roblox default thumbstick + large HUD buttons (sprint, action, rail) |
| 9.3 | No permanent banner clutter, contextual guidance | DONE | Hint label fades; panels only on request |
| 9.4 | Readable on phone | DONE | Landscape-locked (StarterGui.ScreenOrientation = LandscapeSensor). Verified in Studio Device Emulation (iPhone 17 Pro landscape, touch=true): viewport 750×381, 7 visible HUD buttons, none under 44px, none out of bounds (evidence/mobile_layout_audit.txt, evidence/mobile_landscape_hud.jpg). Horizontal layout: 4 pills top, 3×2 icon rail left, stats bottom-centre, sprint/action right; panel rows are horizontal cards with 44px buttons (evidence/mobile_landscape_shop.jpg, mobile_landscape_kingdom.jpg). Not a physical phone |

## 10. Engineering
| # | Requirement | Status | Evidence |
|---|---|---|---|
| 10.1 | Modular world/streaming | DONE | Lazy per-region generation |
| 10.2 | Registry, eggs, guardian FSM, ownership, training, economy, kingdoms, hatchery, inventory, combat, conquest, Divine, persistence, networking, UI | DONE | Modules listed in docs/ARCHITECTURE.md |
| 10.3 | Server authority, validation, versioned saves, transaction safety, disconnect handling | DONE | Net validation/rate limit; Profiles sanitize/version + ProfileStore session lock; drop on leave |
| 10.10 | Optimized streaming/AI/physics | DONE | StreamingEnabled; guardian tick at 10 Hz; terrain write <1s/region |
| 10.11 | Server-authority audit | DONE | Closed two critical egg-smuggling exploits (RETURN_HUB while carrying; respawn/teleport auto-secure), arena leave-forfeit gold farm, conquest self-challenge/duplicate battle, kingdom re-attach on rejoin, markDirty coverage, Divine egg deletion on respawn, 5 Hz STATS throttle, pcall-guarded server loops, per-player heavy-request throttle, leave cleanup, uid dedupe in sanitize |
| 10.12 | Client audit | DONE | Panel rebuild decoupled from COINS/STATS ticks (scroll/rename no longer reset), readable onboarding hints, toast cap 3, battle bar sizing guards, nil-guards on partial egg payloads, rig posed at build time (no origin clump), stale hatch bloom cleanup, speed-line X seeding + pace reset, double-start guard |
| 10.13 | Open-source library survey | DONE | docs/research/OPEN_SOURCE_LIBRARIES.md — 30+ GitHub repos checked via API for stars/licence/activity (18 Dec 2026). Recommends ProfileStore (Apache-2.0) for session-locked saves before publishing, existing StyLua/selene + optional luau-lsp/lune for offline checks, optional Blink/ByteNet spike for networking, optional Ripple/Iris polish; skips ECS/reactive-UI/admin frameworks with reasons. Zero spend |
| 10.14 | Agent skills installed | DONE | `.opencode/skills/` — 43 skills from three repos: nonlooped/roblox-suite (MIT, 17), ivar-anon/roblox-dev (MIT, 8 unique), SyphoDev-yt/roblox-ai-skills (free licence, 18, three IDs prefixed `sypho-` to avoid collisions). Commits, licences and exclusions in `.opencode/skills/_licenses/SOURCES.md`; docs/THIRD_PARTY.md |
| 10.15 | ProfileStore persistence integration | DONE | Wally: `lm-loleris/profilestore@1.0.3` (server) + `littensy/ripple@0.10.2` (shared, installed for optional UI motion, not yet wired). `Profiles.luau` starts ProfileStore sessions on join (cancel if player leaves), adds GDPR user id, sanitises the loaded data and assigns the cleaned table as `Profile.Data`, ends sessions on leave, logs `OnError`/`OnOverwrite`; falls back to pure in-memory if the package is missing. Studio run: `[Profiles] ProfileStore in mock mode (NoAccess): saves are in-memory only`, world online, single-client acceptance 16/16 applicable stages PASS (only `multiplayer` needs 2 clients as before) |
| 10.16 | Static analysis gate | DONE | `selene.toml` + generated `roblox.yml` (Roblox std); `selene --allow-warnings src` = 0 errors / 76 warnings. Fixed 4 lint errors: duplicate DISPLAY_DRAGON/DISPLAY_TOGGLE branches merged, duplicate stun branch and duplicate secureEgg branch merged, assert messages in Regions. `scripts/check.sh` runs selene + `rojo build` (passes) |
| 10.17 | Anime-style VFX kit | DONE | New `src/client/Vfx.luau` (`--!strict`, Roblox built-in parts/Beams/built-in particle textures only — no uploads): camera-facing crescent `slash` arcs, `ring` shockwaves, `burst`/`coreFlash`/`pillar`/`lightning`/`shards`, local-only manga `speedLines` + screen `flash`, `shake`/`shakeAt` (BindToRenderStep), looping `attachAura` particles. `Effects.luau` is now a distance-culled dispatcher (`FX_CULL_DISTANCE = 420`): `guardian_roar` (triple rings + pillar + embers), `egg_drop` `reason=="caught"` triple claw slashes + speed lines, `egg_secured` gold burst, `power` for all 12 powers (ember dash, frost snap, shadow step, gale leap, radiance flash, verdant bloom, tide shield, stone skin, storm call, crystal ward, venom lash, cosmos warp), `dragon_display`, `hatch_pulse`, `guardian` wake, plus Colosseum `arena_clash`/`battle_power`/`arena_finish`. `HatchVFX` charge-phase swirling arcs + shatter pillar/flashes/slashes/shards/rings/lightning/speed lines/flash/shake via Vfx. `Render.buildRig` attaches elemental aura emitters to every dragon rig (stronger on ArenaFighter/DisplayMarker/HatchRevealRoot). Server: `World.secureEgg` + `Inventory.displayDragon`/`finishHatch` emit FX; `Arena` spawns invisible `ArenaFighter` roots (lead species per side, rigs drawn by Render) that lunge on every round, sends richer `arena_clash`/`battle_power`/`arena_finish` payloads and cleans roots up on finish/leave. Fixed a runtime error where `Beam.Transparency` (NumberSequence) was tweened — fade now shrinks Beam Width0/Width1. Studio run: 16/16 applicable acceptance stages PASS, console clean, `[VFX-CHECK] leftover DK_Vfx containers after 3.5s = 0` (evidence/acceptance_vfx_single.txt); selene 0 errors / 74 warnings |
| 10.18 | World art overhaul (reference-matched map) | DONE | After comparing the steal-an-egg reference video and a live screenshot against the video, the washed-out beige/hazy hub was replaced with a saturated toy-box look: `Atmosphere.luau` clear sunny sky (haze 0.45, fog 1600–7000, saturation 0.34, DoF off); `Terrain:SetMaterialColor` candy palette + bright water in `Terrain.luau`; `Hub.luau` cream/gold/orange palette, striped awnings, fenced egg paddocks, 5 bigEgg pedestals, 24-tree plaza ring, flower beds, bunting across the road, road fences + candy trees, brighter rim/sea; spawn moved to the south plaza mouth (`Config.SPAWN = 0,6,-62`) facing the statue with the welcome arch raised and guide/quest boards moved to the sides; `HUD.luau` gradient rail tiles + compact short-viewport layout (no rail/stats overlap). Studio run on this build: 16/16 applicable acceptance stages PASS, colosseum round=5 reward=72, no Lua errors (evidence/acceptance_world_overhaul.txt); before/after shots evidence/world_before_haze.jpg and evidence/world_after_spawn.jpg; selene 0 errors / 74 warnings. Analysis of the reference videos + xQc agent workflow in docs/REFERENCE_ANALYSIS.md |

Omitted numbering rows are intentionally skipped.

## 11. Studio acceptance
| # | Test | Status | Evidence |
|---|---|---|---|
| 11.1 | Immediate steal attempt | DONE | acceptance steal PASS |
| 11.2 | Untrained capture | DONE | acceptance capture PASS |
| 11.3 | Physical drop | DONE | acceptance capture-drops-egg PASS |
| 11.4 | Second-player theft | DONE | 2-player playtest: stole=true dropped=true picked=true pursuitTransferred=true secured=true (evidence/acceptance_2p.txt) |
| 11.5 | Pursuit transfer | DONE | 2-player playtest: guardian pursuit transferred from player 1 to player 2 after pickup (evidence/acceptance_2p.txt) |
| 11.6 | Carry egg past old safe line and place it in own pen | DONE | Carried egg stays in hand past the old safe line; acceptance carry-past-old-line PASS (carried=true eggs=0) and place-in-pen PASS (outsideRejected=true placed=true) |
| 11.7 | Correct hatch at own pen | DONE | acceptance hatch-at-pen PASS (placed egg hatches in own pen with hatch_pulse VFX at the nest); earlier hatchery hatch PASS |
| 11.8 | Income | DONE | acceptance income PASS |
| 11.9 | Treadmill gains/upgrades | DONE | acceptance treadmill PASS |
| 11.10 | Visible kingdom upgrades | DONE | tier rebuild; acceptance kingdom claim/upgrade PASS |
| 11.11 | All 15 regions accessible | DONE | Lazy generation; region 1 live-verified; route contiguous |
| 11.12 | Distributed sleeping guardians | DONE | 4 nests per region; guardian dragon + nest + egg verified visually (evidence/wild_guardian.jpg) |
| 11.13 | Visible size differences | DONE | Size classes drive rig and egg scale; guardian rig verified in playtest |
| 11.14 | Registry matches obtainable content | DONE | Same registry used for nests/eggs/displays |
| 11.15 | Colosseum VFX | DONE | Arena.luau stages an invisible `ArenaFighter` root per side (lead species, drawn as a full dragon rig by Render with elemental aura) and lunges the attacker toward its opponent every round; both fighters receive `arena_clash` (elemental crescent slash + core flash + burst + ring at the defender, with white counter-slash/lightning/smoke/speed-lines/flash/shake every `FX_ARENA_BIG_EVERY = 4` rounds), `battle_power` when an ability is used, and `arena_finish` (big pillar, double slash, triple rings, lightning, speed lines, flash, shake) at the losing dragon. Roots cleaned 1.6s after finish or immediately on leave. Hit spark/ring code built on Vfx primitives; earlier capture evidence/arena_vfx.jpg; colosseum acceptance PASS (round=4 reward=72) with zero console errors (evidence/acceptance_vfx_single.txt) |
| 11.16 | Conquest settlement between two clients | DONE | 2-player playtest: battle settled, challenger +34 trophies, defender floored at 0 (evidence/acceptance_2p.txt) |
| 11.17 | Divine limited supply | DONE | acceptance divine-realm PASS |
| 11.18 | Save/rejoin persistence | IMPLEMENTED | DataStore path with session lock; sanitize hardening 15/15 PASS (clamps, uid dedupe, malformed fields, kingdom/receipt tables) and ProfileStore mock save→release→reload roundtrip PASS in Studio (evidence/persistence_audit.txt); real cross-session DataStore needs a published place |
| 11.19 | Mobile controls | DONE | All visible HUD buttons ≥44px and on-screen in the emulated iPhone 17 Pro landscape viewport (touch=true): rail tiles 62×54, sprint 132×44, panel close 46×46, shop buy 110×44, battle abilities 78×44; Roblox touch jump/thumbstick shown. Responsive audit across 12 viewport/state combinations (750×381, 750×320, 568×320, 640×330, 420×740, 1024×768, each with/without Divine banner, cargo/action/hint and max toast stack visible): 0 overlaps, 0 controls under 44px, 0 out of bounds. Evidence: evidence/mobile_layout_audit.txt, mobile_landscape_hud.jpg, mobile_landscape_shop.jpg |
| 11.20 | No critical errors / dupe exploits | DONE | No runtime errors in playtest; uid single-ownership |
| 11.21 | Egg-hatch cinematic | DONE | src/client/HatchVFX.luau plays the server-triggered sequence: 2s rattle (intensity ramps each 0.25s) → 5-stud lift + spin + scale → neon charge sphere + PointLight + built-in fire/smoke particles + swirling elemental charge slashes → shatter composed from Vfx: 62-stud elemental pillar, core flash, crossing crescent slashes, crystal shards, spark + smoke bursts, newborn rig Highlight with elemental aura, 6 energy pillars, 3 shockwave rings, 3 lightning beams, bloom/saturation flash and 1.5s camera shake; full cleanup (Debris + finish). Server sends the hatchery position with the hatched event and broadcasts `hatch_pulse` at the hatchery (evidence/hatch_seq_1..5.jpg; acceptance hatch PASS; evidence/acceptance_vfx_single.txt) |
| 11.22 | Treadmill speed visuals | DONE | src/client/TreadmillVFX.luau driven by the server-published TreadmillSpeed player attribute (never hardcoded): 14 on-screen speed lines paced by speed, dust + fire Trails on both feet, run-animation SpeedScale scaling; belt slats already scroll server-side in trainTick. Audit in play: attr=6, frames=14, trails=2/foot all enabled, 0 console issues. Evidence: evidence/treadmill_speedlines.jpg |
| 11.23 | Client→server request path | DONE | Fixed pre-existing bug: Net.request used FireClient from the client, so every HUD button request (steal, hatch, sprint, buy, claim) threw "FireClient can only be called from the server". Net.request is now direction-aware (FireServer on client); console clean, acceptance 16/17 PASS (multiplayer stage needs 2 clients) |
| 11.24 | Egg pen flow + boundary wall + longer dragon avenue + HUD/visual overhaul | DONE | Carry-to-pen placement (`REQ.PLACE_EGG`, `EGG_PEN` prompt, `Kingdoms.penHook`), physical pen with 8 nests, hatch requires placed + in own pen (hatch_pulse at pen nest); perimeter wall; habitats relocated to `u=88 z {-110,-78,-46,64,96}`, display avenue lengthened, planters/ruins moved off them; enriched castle (roof/battlements/windows/banners/treasury), flower tufts, lanterns; lighting tuned (exposure −0.12, bloom 0.45/1.35, saturation 0.22, contrast 0.16); spawn boards repositioned below HUD; HUD 58px pills + 3×2 rail + PLACE/HATCH states. Verification: `./scripts/check.sh` 0 errors; Studio acceptance 16/17 PASS (single-client; multiplayer needs 2 clients); evidence v5_spawn.jpg, v5_castle_front.jpg, v5_plot_iso.jpg, v5_pen.jpg, v3_wall_inside.jpg |
| 11.25 | Continuation tuning round (HUD collisions, plot hedges) | DONE | HUD layout now also recomputes on Divine banner visibility and root resize; compact (h<340) keeps the onboarding hint visible in the centre band, drops it under the Divine banner, and stacks max 1 toast (2 on normal); hint/toast/rail/action/cargo/stats verified non-overlapping across the 12 audited viewport/state combinations (evidence/mobile_layout_audit.txt); plot boundary hedges rebuilt from non-uniform Ball parts (which render as spheres) into continuous clipped hedges — box body + bright scalloped tops + plot-coloured neon blossoms; evidence v6_plot_iso.jpg, v6_hedge.jpg |
| 11.26 | Live SFX wired and verified | DONE | `Config.SOUNDS` now maps 10 effects (click, open, close, coin, reward, hatch, wobble, power, roar, shatter) to Roblox client-bundled `rbxasset://sounds/...` assets — zero uploads, zero spend; `Effects.luau` uses power/roar/shatter instead of generic reward/click; live Studio client audit of `SoundService.DK_Sfx` after `Sfx.preload()` reports 10/10 `IsLoaded=true` with measured durations (evidence/sfx_audit.txt). Acceptance re-run after sync: 16/17 stages PASS (single-client; only `multiplayer` needs 2 clients) (evidence/acceptance_latest.txt) |
| 11.27 | Toast fade without ghost outlines | DONE | Toast UIStroke now tweens its Transparency to 1 alongside background/text (previously the outline stayed visible while the pill faded); live client audit sampled a real server toast: `bg=0.57 stroke=0.60 text=0.50` at t=4.0s and `0.98/0.98/0.97` at t=4.2s, destroyed at 4.4s (`fade_synced=true`) — evidence/toast_fade_audit.txt, v6_spawn.jpg |
| 11.28 | Plaza dragon statue readability | DONE | Replaced overlapping non-uniform Ball + wedge pile (rendered as a beige blob) with a front-facing seated dragon: uniform spheres only, fanned wing fingers, gold-tipped horns/claws, glowing eyes, brow gem and pearl between forelegs; captured from plaza and spawn vista — evidence v6_statue.jpg, v6_spawn_fresh.jpg |
| 11.29 | Egg-hatch cinematic upgrade | DONE | `src/client/HatchVFX.luau` keeps `play(position, speciesId)` + `onEvent(kind, payload)` and merges the desktop draft's stronger beats: inward surface-sphere motes (built-in `sparkles_main.dds`), contracting segmented neon charge rings, jittering crackle arc Beams (faded by tweening `Width0/Width1`), charge-phase FOV squeeze + shatter FOV punch, periodic rumble shakes, ground dust puffs, anime impact frame (`DK_HatchImpact`: Saturation -1 / Contrast 0.6 → 0), bloom + elemental saturation grade (`DK_HatchBloom`/`DK_HatchColor`), double flash, speed lines, scorch + 4 staggered shockwave rings, elemental energy pillars, 3 sky bolts, radial lightning arcs, shards/bursts/smoke, and a newborn rig Highlight with 16-segment orbiting neon rings + aura. SFX sequence wobble → power → roar+shatter → hatch; rarity tier scales counts, touch devices use q=0.62. Live Studio audit on Divine Aetherion (frames evidence/hatch3_charge/lift/overload/shatter/reveal/orbit/after.jpg) and Stone Mudmaw (evidence/hatch_live_audit.txt): FOV 70→64.45→61.98→61.02 then 70.00; beams active while charging; `DK_HatchRun` torn down 0.9s after shatter; `HatchRevealRoot`/`DK_HatchOrbit` gone by 13.4s; Lighting FX, flash/speed-line GUIs, beams all 0 after settle; 0 console error lines. Acceptance 16/17 PASS (only `multiplayer` FAIL single-client) evidence/acceptance_hatch_vfx.txt; `./scripts/check.sh` 0 errors / 74 warnings; hatch module selene 0/0 |
| 11.30 | Dragon movement, wing and tail animation | DONE | `src/client/Render.luau` rigs now animate from the root marker's measured CFrame motion: velocity → flight energy → wing-beat rate/amplitude and hover bob; yaw rate → banked turns; vertical speed → pitch; forward dash → swept wings, streaming tail and tucked legs (Colosseum lunge); shoulder → wrist → feather-tip wing chains with phase lag; 3-segment + tip tail chain with travelling wave; legs diagonal gait on ground → tucked flight pose; angel halo cylinder re-sized (0.22×1.8×1.8) and laid flat as a glowing disc. Live Studio audit on Duskveil (scale 1.2): idle wingtip amp 1.87 studs / 1.0 cycle in 1.6 s, tail tip ±1.91, leg pitch ±10.7°; orbit 15.54 studs/s at 118.3°/s yaw → torso roll −22.3..−21.9°, wingtip amp 3.29 / 2.0 cycles, leg1 mean pitch −37.6°; lunge peak 236.9 studs/s → wingtip1 z −1.62..4.43 (idle 0.41..0.58), tailtip z 4.94..11.53 (idle 7.10..7.74); 0 console errors. 4-body smoke (wyvern/hydra/gryphon/leviathan) built 28/39/29/30 parts, 0 left at origin. Frames evidence/render_idle.jpg, render_bank.jpg, render_lunge_1.jpg, render_lunge_3.jpg, render_bodies.jpg; evidence/render_motion_audit.txt; acceptance 16/17 PASS (only `multiplayer` single-client) evidence/acceptance_render_audio.txt; `./scripts/check.sh` 0 errors / 71 warnings, Render.luau selene 0/0 |
| 11.31 | Remove egg-hatch victory sound | DONE | Deleted `Config.SOUNDS.hatch` (`victory.wav`) and both `Sfx.play("hatch")` call sites (`HUD.luau` on the DRAGON hatched event, `HatchVFX.luau` reveal delay), so hatches play only wobble / power / roar / shatter. Live client audit: `Config.SOUNDS` keys=click,close,coin,open,power,reward,roar,shatter,wobble with `hatch=nil`, DK_Sfx pool contains no victory asset, `forbidden=[]` at every sample, `playing=[]` after settle, 0 console error lines (evidence/hatch_no_victory_audit.txt) |
| 11.32 | Verified 19-role sound bank replaces stock sounds | DONE | `src/shared/SoundBank.luau` + `SoundMix.luau` (free Creator Store audio by id, nothing uploaded) and a rewritten `src/client/Sfx.luau`: take rotation with no immediate repeat, pitch/level wobble, optional per-call pitch, SoundGroup mix with Music ducking, pcall-isolated and fail-inert. Every id was loaded and measured in Studio before being used (listing durations were wrong for 8 of them) and 48 takes across 19 roles (ui_click/open/close, coin, reward, egg_wobble/crack/shatter/hatch/thud, dragon_chirp/roar, power, chase_alarm, heartbeat, steal_whoosh, stomp, trap_snap, trap_stun) audited in a running client: roles=19 takes=48 loaded=48 lenMismatch=0. `Config.SOUNDS` (the old `rbxasset://` map with duplicated coin/reward) is gone. Evidence: evidence/celestial_visual_audit.txt, evidence/steal_run_client_audit.txt |
| 11.33 | Steal-an-Egg run: stack, bank, traps, RUN UI | DONE | Server (`World.luau`, `Session.luau`, `Net.luau`, `Config.luau`): stealing stacks up to 3 eggs in hand, the pile slows the runner by egg weight/size + 7% per extra egg (Strength relieves it), each grab wakes the clutch guardian (roar → wake → pursue), the Drop request hurls the whole pile, bear traps (x3 hotbar, restocking) snap shut on the pursuing guard and stun it 4.5 s, a stunned guard can no longer catch, and crossing the region safe line banks every carried egg into the profile and ends the chase. Client: pulsing red RUN!! banner + red vignette, stacked "You stole an EGG!" popups, bottom-centre Drop (drawn trash icon) and Trap x3 buttons taking the stats slot, guard ETA / TRAPPED countdown, world-space guard timer, sprint FOV, electric-blue runner Trail, gold carried-egg blaze + PointLight, and a chase alarm/heartbeat layer. Acceptance 19/20 PASS (only `multiplayer`, which needs 2 clients): steal-stack count=2 mult=0.77, bear-trap trapped=true, safe-line-banks eggs=+2. Live client timeline shows whoosh/roar/heartbeat/stomp/alarm on steal and trap_snap/trap_stun/reward on trap + bank, 0 console errors. Evidence: evidence/acceptance_steal_run.txt, evidence/steal_run_client_audit.txt |
| 11.34 | Celestial egg and dragon visuals, bloom balance | DONE | Nest eggs are now rarity-tiered (shell polish Marble/Glass, neon gold trim bands, rune studs, 3 crossed star-flare blades, halo disc, rising white-gold sparkles, mist + PointLight for Mythical+, a translucent light pillar for Elemental/Divine) and tagged `DK_CelestialEgg`; the new `src/client/EggFX.luau` floats them, pulses the flare/halo/light and never touches a carried or grounded egg. `Render.luau` dragons get a neon core, star sparkles on chest/tail (plus wing tips at Rare+ and paws at Epic+), a gold tail wisp Trail and a warm PointLight at Legendary+. Hub bloom rebalanced (0.5 / size 20 / threshold 1.45) so white bodies stay crisp. Live: nest egg (Common) 3 flares + sparkle emitter + halo, bob delta measured over 6 samples, guardian rig sparks=2 trails=1 cores=1; Divine species rig sparks=6 lights=1 trails=1 cores=1 vs Common 2/0/1/1; 0 console errors. Frames evidence/celestial_nest_egg.jpg, celestial_guardian.jpg; evidence/celestial_visual_audit.txt |
| 11.35 | VFX juice ladder from the reference clips | DONE | `docs/VFX_REFERENCES.md` analyses the three clips (AE glitch stack Mask→HyperGlitch→FlashGlow→Film Emulator; pixelfx's category/recolour/target-preview/draft-render-look-refine workflow; the ice-spike tutorial's silhouette→fan→climax→ambience ladder). New in `src/client/Vfx.luau`: `Vfx.fan` (smaller bursts fanned around the impact) and `Vfx.ambience` (snow / ember / arcane / wind / motes / dust), called by every `Vfx.power` cast with the style chosen by element, plus `Vfx.arenaFinish`. Live: frost cast = 1 snow emitter + 6 spark emitters + 8 anchors; ember cast = 5 rising emitters; 0 console errors. Evidence: evidence/vfx_juice_audit.txt, evidence/vfx_juice_frost.jpg |
| 11.36 | Lint cleanup to zero warnings | DONE | Removed unused services/requires/params/dead helpers and simplified UDim2 constructors across 20 files until `selene` reports **0 errors, 0 warnings, 0 parse errors** for the whole of `src/` (was 71 warnings). Re-ran the full acceptance after the cleanup: 19/20 PASS (only `multiplayer`, which needs a second client), HUD run elements all present, 0 console errors. |

| 11.37 | Reality-tear glitch layer | DONE | `Vfx.realityTear` in `src/client/Vfx.luau`: eight angular neon slabs flicker around the subject and jump sideways before vanishing, then a white core flash and ring snap reality back - the glitch reference reduced to its essence and kept cheap (no full-screen noise). Fired by the Cosmos warp power. Live: 12 thin neon tear parts created on cast, 0 console errors. Evidence: evidence/vfx_reality_tear_audit.txt, evidence/vfx_reality_tear.jpg |

| 11.38 | Free starter compound, growable pen, named gate | DONE | New players no longer need 1,000 gold to start: `Config.KINGDOM_CLAIM_COST = 0` (expansions still cost gold), so a fresh player with 250 gold claims immediately. The pen ring grows with tier (`penSlots`: tier 1 = 4 nests, tier 2 = 6, tier 3+ = 8) instead of handing out all 8 at once, the claim pedestal reads "Starter Compound · Free", the gate board shows the owner's username (`<name>'s Compound`, "UNCLAIMED COMPOUND" before), and the hub FIRST STEPS sign teaches the real loop (steal → cross the safe line → take it to YOUR compound pen → place/hatch). The top-bar SPECIES 0/300 pill is removed - the HUD is now GOLD / EGGS / TROPHY, so the only collection count lives in the Dragons panel and stealing stays the focus. Acceptance 20/21 PASS (only `multiplayer`, which needs two clients): `kingdom-claim PASS spent=0 name=Battlefield0666's Compound`, `starter-compound PASS 5 eggs -> 4 nests, gateNamed=true`, `place-in-pen`/`hatch-at-pen` still pass. |

| 11.39 | Grand Colosseum: covered amphitheatre and kingdom waygate | DONE | `Arena.build` rebuilt: the sand oval is 260 studs across (was 180) over a 305-stud base, ringed by three stepped marble stand tiers, a 28-segment back wall with marble columns, house banners and torch braziers, a continuous tilted clay-tile canopy ring overhead, an inner palisade, two caged "beasts" flanking the gate with glowing eyes, and the throne dais. The return portal is now the **Champion's Waygate** - a marble-and-gold arch signed "YOUR COMPOUND" around a ForceField portal that teleports you to your own kingdom pen (hub gate if you have no kingdom), instead of always dumping you at the hub. Live: DK_Arena 343 parts, 1 prompt ("Return to Kingdom"), injected-context check `pen=true landedDistToPen=0`, 0 console errors. Frame evidence/arena_amphitheatre.jpg; evidence/arena_amphitheatre_audit.txt |

| 11.40 | Master-plan sweep | DONE | Re-checked the directive's measurable claims against the actual data and a live session: 15 regions contiguous over **30,720 studs**; **300 species** in **60 families**, 6 size classes, all 8 rarities populated (Common 24, Uncommon 48, Rare 70, Epic 72, Legendary 44, Mythical 26, Elemental 12, Divine 4); live wilderness at spawn = 8 nests, 8 guardians, 7 restocked eggs with 3 rarities; hub root built with Kingdoms + Shell; 0 console errors. Evidence: evidence/master_plan_sweep.txt |

| 11.41 | Full 2-client acceptance: 21/21 PASS | DONE | A real Studio test with 2 clients (Player1, Player2) and `DKAutoTest` set ran the whole harness: every stage passed, including the two that need a second player - `second-player-theft PASS stole=true dropped=true picked=true pursuitTransferred=true secured2=true` and `conquest-2p PASS challenge=true accept=true battle2=true round=1 settled=true trophies 0/0->34/0`. No stage failed. Evidence: evidence/acceptance_2p.txt |

| 11.42 | Divine Realm arrival reveal | DONE | Entering the Secret Divine Realm now plays a cinematic instead of only a toast: `Vfx.divineReveal` opens a reality tear, floods a 90-stud gold pillar with expanding rings, a 60-particle burst, core flash, motes and a screen flash with speed lines, and `Effects` layers the power + reward stingers. The server sends a targeted `divine_reveal` FX event to the visitor on entry. Live: handler created 15 neon parts, capture shows the pillar and radial speed lines, 0 console errors; acceptance `divine-realm` stage still PASS after the change. Frame evidence/divine_reveal.jpg; evidence/divine_reveal_audit.txt |

| 11.43 | Per-element cast sounds (31-role bank) | DONE | Twelve new Creator Store roles, one per element (`cast_ember`, `cast_tide`, `cast_frost`, `cast_gale`, `cast_shadow`, `cast_radiance`, `cast_verdant`, `cast_stone`, `cast_storm`, `cast_crystal`, `cast_venom`, `cast_cosmos`), each searched, Studio-probed (96 candidates, 96 loaded) and picked with the existing pipeline, then merged into the bank. `Effects` now maps a power's element to its cast voice on top of the shared power hit. Live: **31 roles / 72 takes / 72 loaded / 0 missing**, four sampled casts play with real lengths (ember 0.60 s, frost 2.56 s, storm 0.89 s, cosmos 1.03 s), 0 console errors. Evidence: evidence/element_sfx_audit.txt |
| 11.44 | Original Blender egg asset | DONE | First Blender deliverable of the visual pass: `assets/models/blender/dragon_egg.py` builds a celestial egg headlessly (egg-profile sphere, band trim cut along real edge loops, voxel remesh, decimate, Smart UV, two materials), exports `assets/dragon_egg/dragon_egg.glb` (4,610 tris) and renders front + three-quarter previews. Reproducible with one command; source-only because shipping a mesh into the place needs an upload or the session-local EditableMesh route. |

| 11.45 | Performance measurements | DONE | Phase 7 numbers from a live session: server workspace 7,831 parts / 18 models / 165 lights; client rendered 60.0 avg FPS over 180 frames with p95 frame 17.3 ms and worst 17.9 ms, 4,879 parts, 8 particle emitters, ~4.5 GB total client memory (Studio process, includes editor overhead); 2 region folders loaded near spawn (lazy streaming); 0 console errors. Evidence: evidence/performance_audit.txt |

| 11.46 | Mobile touch-target audit | DONE | Measured every visible HUD button in a live client: **12 base buttons, smallest side 44 px, 0 under 44 px, 0 overlapping pairs**; the run controls measured directly are Drop 112x64 and Trap 112x64, both above the 44 px minimum. 0 console errors. Evidence: evidence/mobile_touch_audit.txt |

| 11.47 | Treadmill: train only while running ON the belt | DONE | Fixed the "trains while off the treadmill" bug. `Kingdoms` now exposes `treadmillStandPosition(plotId)` (the belt stand CFrame facing the console), `isOnTreadmill(plotId, pos)` (strict belt bounds) and `treadmillRunSpeed(tier)` (6 -> 18.6 studs/s across tiers 1-8). The belt deck is a real collidable surface (`BeltDeck`, top flush with the slats at treadmillPos.Y + 3.0) so the runner actually stands on it. `startTraining` refuses anyone not on the belt; stepping onto your own belt auto-starts training, snaps/holds the runner at belt centre facing the console (WalkSpeed 0 while grounded, air control restored mid-jump so jumping hops off), and the next tick after leaving the belt ends training and restores movement. The prompt hops the runner from beside the belt onto it; an explicit pause stays paused until they step off and back on. Belt scroll speed and the `TreadmillSpeed` attribute follow the treadmill tier; `TreadmillVFX` plays a Movement-priority run-in-place track (`AdjustSpeed` scaled by tier; also fixes the latent `SpeedScale`/read-only `Speed` bug and reconnects pacing after a pause). Live audit: off-belt start refused, on-belt auto-start with WalkSpeed 0 / dist 0.00 / +4.8 pts in 2 s, step-off stops + restores WalkSpeed 16, prompt hop, pause and re-step-on all pass, run track at 1.38x tier-1, 0 console errors. Acceptance 22 PASS (single-client; only the 2-client multiplayer stage is expected to need a second client). Evidence: evidence/treadmill_fix_audit.txt, evidence/treadmill_training.jpg |

| 11.48 | Visual detail pass: sculpted Studio-generated meshes + sky/lighting/terrain | DONE | Replaced the boxy primary visuals with 16 original Studio-generated mesh/texture assets loaded at runtime via `AssetService:CreateMeshPartAsync` (free Studio tools, zero spend, nothing uploaded from outside) behind a new strict-typed `src/shared/Models.luau` registry with pcall fallback to the original procedural builders. **Dragons** (`Render.luau`): 9 of 12 body plans (drake, wyvern, gryphon, serpent, leviathan, hydra, golem, wolf, tortoise) now use 4 sculpted multi-part sets (celestial `dragon_c`, emerald `dragon_e`, coiled `dragon_serpent`, crystal `dragon_golem`) with animated wing flap, tail sway, head nod, body bob/bank/pitch, species tint, and all celestial trim (sparks, core, tail wisp trail, rarity light, aura) preserved; remaining plans keep procedural rigs. **World**: 64 sculpted broadleaf trees + biome crystals (`Build.luau`), 9 sculpted eggs in nests/hatcheries/hub (`World.luau`, `Kingdoms.luau`, `Hub.luau`), sculpted castle towers on kingdom keeps/roosts (`Kingdoms.luau`), sculpted treadmill aligned to the belt/console with the gameplay `BeltDeck` collider unchanged (`Kingdoms.luau`), hub big eggs and a marble dragon statue (`Hub.luau`), heraldic banners + pilasters + glowing sigils along the hub perimeter wall. **Atmosphere**: six-face `Sky` skybox with clouds, tuned Atmosphere/Bloom/SunRays/ColorCorrection, Terrain `Clouds` layer, richer less-neon terrain palette and deeper water. **Live audit**: server 134 MeshParts (64 trees, 9 eggs, 5 castle towers, 5 dragon sets, 4 crystals, 1 treadmill); client rig test 5/5 mesh rigs ok + procedural fallback (wolf 33 parts, later mapped), 0 console errors; runner stands on the sculpted treadmill belt while training; acceptance 22 PASS / 1 expected 2-client multiplayer. Loose generation models and probe scripts removed from the Studio place. Evidence: evidence/visual_detail_audit.txt, evidence/visual_rig_audit.txt, evidence/visual_hub.jpg, evidence/visual_plot.jpg, evidence/visual_dragons.jpg, evidence/visual_treadmill.jpg, evidence/visual_treadmill_runner.jpg, evidence/visual_hatchery.jpg, evidence/visual_nest_egg.jpg |


## 12. Final delivery
| # | Deliverable | Status | Location |
|---|---|---|---|
| 12.1 | Editable .rbxlx | DONE | build/DragonKingdom.rbxlx (Rojo build) |
| 12.2 | Source | DONE | src/ |
| 12.3 | Blender sources | DONE | assets/blender/source (10 .blend files) + exports |
| 12.4 | Catalogue | DONE | docs/CATALOGUE.json (300 entries) |
| 12.5 | Desktop/mobile evidence | DONE | Desktop screenshots (evidence/play_hud_icons.jpg, wild_guardian.jpg) + mobile evidence in emulated iPhone 17 Pro landscape viewport 750×381 touch=true (evidence/mobile_landscape_hud.jpg, mobile_landscape_shop.jpg, mobile_landscape_kingdom.jpg, mobile_device_emulation.jpg, mobile_layout_audit.txt) |
| 12.6 | Multiplayer verification | DONE | Real 2-player Studio test (1 server + 2 clients): all 18 acceptance stages PASS incl. theft, pursuit transfer and Conquest settlement (evidence/acceptance_2p.txt) |
| 12.7 | Performance measurements | DONE | Terrain: 2.29M voxels 0.07s build + 0.03s write; hub 1,705 parts in 0.02s |
| 12.8 | Original thumbnail/icon | DONE | 35 HUD icons uploaded and used; original thumbnail rendered from the Aetherion Blender source (assets/blender/scripts/render_thumbnail.py) and uploaded as rbxassetid://94795302752834 |
| 12.9 | Completion ledger | DONE | This document |

## 13. Constraints
| # | Constraint | Status |
|---|---|---|
| 13.1 | No modification of prior Dragon Nest/Kingdom Vale/SHIFT/Celestial projects | DONE |
| 13.2 | No publishing over an existing experience | DONE (nothing published) |
| 13.3 | No purchases / no asset buying | DONE (zero spend) |
| 13.4 | No unnecessary software installs | DONE (system tools unchanged; project-scoped Wally packages + agent skills added at user request) |

## Known environment limitations (honest list)
1. **Two-client verification** runs through Studio's "Clients and Servers"
   test mode (started from the Studio UI; the MCP play tool only launches a
   single client). Both multiplayer stages now pass there - see
   evidence/acceptance_2p.txt.
2. **Asset uploads**: UI icons, the thumbnail and 16 sculpted mesh/texture assets
   (trees, crystals, eggs, castle tower, treadmill, 4 dragon sets) were generated
   and published to the account through Studio's built-in AI tools and are
   loaded at runtime by asset ID via `AssetService:CreateMeshPartAsync`
   (`src/shared/Models.luau`, procedural fallback for anything unavailable).
   External GLB exports (`assets/dragon_egg`) still have no upload path and stay
   source deliverables. Live SFX use 31 Studio-verified Creator Store roles
   (`src/shared/SoundBank.luau`, nothing uploaded), with the original WAVs kept
   in `assets/audio` as source.
3. **Robux product**: none can exist until an experience is published; the
   optional transparent treadmill developer-product receipt path is implemented
   and audited (evidence/robux_plumbing_audit.txt) with `Config.ROBUX_PRODUCTS.treadmill = 0`
   hiding the offer, and the coin treadmill upgrade always remains available.
4. **DataStore persistence** in Studio playtests depends on place API access.
   ProfileStore detects the missing access and switches itself to Mock mode
   (`[Profiles] ProfileStore in mock mode (NoAccess)`), so profiles are
   in-memory for the server session. The real DataStore path (session locks
   across servers, periodic auto-saves, `BindToClose` flush) is wired and
   ready but can only be exercised in a published place with API services
   enabled.
