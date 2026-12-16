# DRAGON KINGDOM — Master Execution Ledger

Single source of truth for every founder requirement. Statuses are honest: `DONE` means
implemented and verified in Studio, `IMPLEMENTED` means code/assets exist but live evidence is
still pending, `PARTIAL`, `BLOCKED` (external constraint), or `TODO`.

Build: Rojo 7.7.1 • Blender 5.2.5 LTS • Roblox Studio 0.751 • macOS • zero cash spend
Target: 6-player mobile-first fantasy dragon collection + kingdom game.

## 1. Game identity
| # | Requirement | Status | Evidence / notes |
|---|---|---|---|
| 1.1 | Original IP: Dragon Kingdom, no legacy assets/code | DONE | Clean repo, no imports from sibling projects |
| 1.2 | Reference study of Steal An Egg / top Roblox loops | IMPLEMENTED | Design brief in docs/GAME_DESIGN.md (public mechanic study; no proprietary assets) |
| 1.3 | Own visual identity | IMPLEMENTED | Elemental-palette stylized fantasy; no copied UI or map geometry |

## 2. Core loop
Steal → escape → secure → incubate → hatch → collect → income → train → upgrade → steal deeper eggs.
| # | Requirement | Status |
|---|---|---|
| 2.1 | Immediate first steal attempt, no training gate | TODO |
| 2.2 | Training improves escape, never unlocks stealing | TODO |
| 2.3 | Loop fully functional | TODO |

## 3. World
| # | Requirement | Target |
|---|---|---|
| 3.1 | Longitudinal world, 8–10× previous rejected route | 30,750 stud route (≈8.0× 3,840 baseline), 900-stud wilds width |
| 3.2 | 6 kingdoms in two rows facing central road | 3 north + 3 south |
| 3.3 | Commercial plaza, shops, selling station, Colosseum portal | Plaza at road head |
| 3.4 | Visible open wilderness entrance + safe exit, no invisible walls on route | Sanctuary Gate threshold |
| 3.5 | 15 consecutive regions, listed order | 15 regions × 2,050 studs |
| 3.6 | Distinct terrain, landmark, vegetation, lighting, habitat, escape path each | Per-region biome profiles |
| 3.7 | Measured route length + travel times | In docs/WORLD_MEASUREMENTS.md |

Region checklist lives in docs/REGIONS.md and is updated as each one is built.

## 4. Dragon population
| # | Requirement | Status |
|---|---|---|
| 4.1 | 300 unique species with exact regional counts | TODO (generator) |
| 4.2 | 8 rarities incl. Elemental, Divine | TODO |
| 4.3 | Non-recolour differentiation: anatomy, habitat, egg, movement, ability, income, rarity | TODO |
| 4.4 | 45–60 ordinary wild guardians, distributed, individual habitats | Planned 60 (4 × 15) + 4 Divine |
| 4.5 | Guardian egg families | Planned 60 families (3–6 species each) |
| 4.6 | Scalable Blender / modular creature pipeline | TODO |

## 5. Size & nature
| # | Requirement | Status |
|---|---|---|
| 5.1 | Size from anatomy, independent of rarity | Data model: size class separate from rarity |
| 5.2 | Tiny 2–4, Small 5–8, Medium 9–15, Large 16–30, Titan 31–60, Colossal 61–100 studs | |
| 5.3 | Distinct anatomy by habitat | 12 body plans |
| 5.4 | Sleep/breathe/wake/roar/run/fly/pursue/land/return | Client animator + server states |

## 6. Eggs
| # | Requirement | Status |
|---|---|---|
| 6.1 | 300 identifiable eggs | |
| 6.2 | Shape/material/pattern/colour/crystals/horns/element/hatch VFX | |
| 6.3 | Height ranges and wait ranges per size | |
| 6.4 | Weight affects speed, never blocks steal | |
| 6.5 | Mutations supported without new species | |

## 7. Sleeping guardian + stealing
Steps 1–10 (wake, eyes/roar/wings, flight pursuit, physical escape, catch, physical drop, second carrier,
transfer, recovery, return/sleep) + server-authoritative ownership, duplication/disconnect exploit
protection, visible safe boundary, no Charm Q, no painted nest circles.

## 8. Personal kingdoms
6 estates; treadmill + station, hatchery, habitats, income, castle, display, expansion, trophies,
decorations, visible evolution; must be visitable/admirable.

## 9. Treadmill & progression
Physical animated treadmill; run-on-belt feedback; readable numbers; coin upgrades; Robux instant tier
(transparent; product must exist after publish); speed/strength; income; kingdom; collection; equipment;
mobile-controllable high stats with slow-mode option.

## 10. Five differentiators
A. Personal Dragon Kingdom — TODO
B. Dragon Colosseum: 1v1, teams, co-op boss, abilities, meaningful rewards — TODO
C. Kingdom Conquest: consensual challenge, bounded rewards, permanent assets protected — TODO
D. Dragon Powers: exploration + combat abilities with original VFX — TODO
E. Secret Divine Realm: separate, no ordinary ads/countdowns, 3–4 eggs on event, discovery, elite guardians,
   duplicate/rejoin protection. Paid random / deceptive scarcity is NOT implemented: deceptive scarcity is
   rejected on player-protection and policy grounds; any future randomized paid item requires published odds.

## 11. Visual quality
No flat terrain, random rocks, identical trees, floating primitive structures, straight rivers, empty
fenced plots, clustered identical dragons, lifeless dark biomes, unnecessary walls, floating GILDED/NEXT
labels, presentation interfaces. Blender-sourced hero art. Premium stylized world.

## 12. Mobile-first UI/UX
HUD: money, speed, strength, eggs, collection, shop, upgrades; readable icons/type; reward animations;
touch targets; no permanent banners; short contextual first-run guidance that disappears during play.

## 13. Engineering
Modular services; server authority + validation; versioned saves, session lock, retries, transaction-safe
settlement, disconnect handling; streaming, spatial activation, no distant AI; no unsafe runtime mesh
dependency; maintainable source.

## 14. Execution phases
Phase 1 architecture/world/pipeline → Phase 2 core loop → Phase 3 all regions/kingdoms → Phase 4 roster →
Phase 5 powers/arena/conquest/divine → Phase 6 audio/VFX/UI polish → Phase 7 multiplayer/persistence/security/perf.

## 15. Acceptance
All 21 mandatory checks verified in actual Studio and recorded in docs/ACCEPTANCE.md with screenshots,
console output, travel measurements and honest blockers.

## 16. Final delivery
Editable .rbxlx, source, Blender files, catalogue, evidence, measurements, thumbnail/icon, completion ledger.
No publish over an existing experience. No spend. No modification of sibling projects.
