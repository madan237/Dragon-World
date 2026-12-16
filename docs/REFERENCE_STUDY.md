# REFERENCE STUDY — Steal An Egg and comparable Roblox collection/tycoon games

**Purpose:** mechanical and pacing study only. No assets, code, map geometry, UI layouts, names or
branding are to be reused. See "Do not copy" at the end.
**Prepared:** 16 December 2026. **Access date for every source below: 16 December 2026.**
**Method + limits:** `websearch` returned HTTP 402 for this session, so research used direct fetches:
Roblox public web/API endpoints, the Roblox policy library, and YouTube search rendered through a
reader proxy. I could not watch video, hear audio, or inspect the game client. No internal telemetry
was available. Every claim carries a confidence tag.

## Confidence key

| Tag | Meaning |
|---|---|
| **C1** | Verified primary: Roblox platform data, official game description, or Roblox policy text. |
| **C2** | Verified secondary: public video titles, chapter markers, auto-summaries, fan wiki. Directional only. |
| **C3** | Reasoned inference from C1/C2. Plausible, not proven. |
| **C4** | Unverified / not publicly documented. Treat as unknown. |

## Sources

| # | Source | URL |
|---|---|---|
| S1 | Roblox experience page, *Steal An Egg* | https://www.roblox.com/games/107778070777162/Steal-An-Egg |
| S2 | Roblox games API, universe 10563114921 (visits, likes, max players, created date) | https://games.roblox.com/v1/games?universeIds=10563114921 |
| S3 | Roblox game-passes API, universe 10563114921 | https://apis.roblox.com/game-passes/v1/universes/10563114921/game-passes?limit=100 |
| S4 | Roblox badges API, universe 10563114921 | https://badges.roblox.com/v1/universes/10563114921/badges?limit=100&sortOrder=Desc |
| S5 | Roblox omni-search API, multiple queries (discovery + stats for Pet Simulator 99, Dragon Adventures, Grow a Garden, Steal a Brainrot and the "steal" clone field) | https://apis.roblox.com/search-api/omni-search (queries: `steal an egg`, `pet simulator 99`, `grow a garden`, `dragon adventures`) |
| S6 | Roblox games API, Steal a Brainrot + Grow a Garden | https://games.roblox.com/v1/games?universeIds=7709344486,7436755782 |
| S7 | Roblox Creator Docs — Paid random items policy guidelines | https://create.roblox.com/docs/production/monetization/paid-random-items |
| S8 | Roblox Community Standards (economy, deceptive content, paid item trading, off-platform links) | https://about.roblox.com/community-standards |
| S9 | YouTube search: "steal an egg roblox" (titles, chapters, auto-summaries) | https://www.youtube.com/results?search_query=steal+an+egg+roblox |
| S10 | YouTube search: "steal an egg beginner guide how to steal" | https://www.youtube.com/results?search_query=steal+an+egg+beginner+guide+how+to+steal |
| S11 | Fandom, *Steal An Egg Wiki* (pt-BR, near-empty, placeholder pages) | https://steal-an-egg.fandom.com/pt-br/wiki/Steal_An_Egg_Wiki |
| S12 | Apple Human Interface Guidelines — Buttons (44×44 pt minimum hit region) | https://developer.apple.com/design/human-interface-guidelines/buttons |
| S13 | Roblox experience page, *Steal a Brainrot* | https://www.roblox.com/games/109983668079237/Steal-a-Brainrot |
| S14 | Roblox experience page, *Grow a Garden* | https://www.roblox.com/games/126884695634066/Grow-a-Garden |
| S15 | Roblox experience page, *Dragon Adventures* | https://www.roblox.com/games/3475397644/Dragon-Adventures |

---

## 1. Market reality (why this genre is the reference)

| Game | Visits | Concurrent (at access) | Max/server | Likes / dislikes | Created |
|---|---|---|---|---|---|
| Steal An Egg | 13.31B | ~690k | **7** | 4.54M / 441k (91%) | 25 Jul 2026 |
| Steal a Brainrot | 74.83B | ~109k | **8** | 15.58M / 2.73M (85%) | 16 May 2025 |
| Grow a Garden | 36.06B | ~18k | **4** | 9.46M / 1.06M (90%) | 25 Mar 2025 |
| Pet Simulator 99 | — | ~59k | — | 3.09M / 172k (95%) | — |
| Dragon Adventures | — | ~3.6k | — | 1.13M / 80k (93%) | — |

Sources: S2, S5, S6, S13, S14, S15. **C1** for all figures; approval % computed from API likes/dislikes.
Computed (**C3**): Steal An Egg averaged ≈92M visits/day over its first 144 days.

Three observations that should shape our architecture:

1. **Small servers are the genre norm** — 4 to 8 players (S2, S6). Social density without crowding,
   cheap simulation, and every plot feels owned. Our 6-player target is aligned. **C1/C3**
2. **The "steal" frame is now a commodity.** Roblox search returns dozens of near-identical titles
   ("Steal an Anime Egg", "Steal Divine Eggs", "Break and Steal an Egg", and even "Steal An Dragon Egg",
   ~2.1k likes). **C1** (S5). Imitation is cheap; differentiation must be structural, not cosmetic.
3. **Approval is high but not universal** (85–95%). The two common failure modes in this genre are
   loss frustration and monetization pressure. **C3**

---

## 2. Steal An Egg — core loop

Official description (S1, **C1**) states the loop explicitly:

> steal eggs from pets → hatch eggs to collect rare pets → earn money from your pets → upgrade treadmill
> and base → train on the treadmill to gain Speed → steal eggs from other players → discover rarer eggs,
> pets, sizes and mutations.

So the designed loop is: **steal → hatch → collect → passive income → train → upgrade → steal deeper
eggs**. This is nearly identical in shape to our master-ledger loop, with one important difference: our
line adds *secure → incubate → kingdom*. Their "base" is a functional income plot, not a kingdom. **C1**

Documented systems adjacent to the loop:

| System | Evidence | Confidence |
|---|---|---|
| Egg **growth/incubation timer** | Game pass "X2 GROWTH SPEED! — Eggs grow x2 faster!" (S3) | **C1** |
| **Treadmill** as core speed upgrade, with named high tiers ("Owner Treadmill", "Angelic Treadmill" badge) | S3, S4, S9, S10 | **C1/C2** |
| **Mutations** applied to pets, with named types (Golden, Rainbow, Silver, Diamond, Scorched, Spirit Bloom, Mecha, Fractured, Solar, Snowy) | S11, S9 | **C2** (fan wiki is one page of placeholders — treat names as indicative only) |
| **Index / collection completion**, with "normal" and "limited" indexes | S9 chapter markers | **C2** |
| **Bosses** with health, farmed repeatedly (e.g. "Frost Dragon" in the Tundra) | S9, S10 | **C2** |
| **Biome progression**: Tundra/Winter, Prehistoric, Cosmic, Stormlands, Christmas event world, multi-floor mines | S9, S10 | **C2** |
| **Event currencies and vendors** (sparks, storm glass, cursed bells, candy canes; "Rumble the mole") | S9, S10 | **C2** |
| **Fusion** of eggs/pets; **egg locking**; **mounts**; racing event with a star system | S9, S10 | **C2** |
| **Stock/restock** economy (third-party 24/7 "stock tracker" stream) | S9 | **C2** |
| **Trading** — described as "upcoming" in a Dec 2026 update summary | S9 | **C2** |
| **Rebirth/prestige** | *Not* in the description or any source I found for this game. Present in Steal a Brainrot ("Rebirth", S13). Treat SAE rebirth as **C4** (not documented). |

**Rarity ladder evidence (C1, S4).** Badges exist for hatching Secret, Eternal and Divine pets. Lifetime
awards and past-day awards:

| Badge | Lifetime awards | Awards in past day |
|---|---|---|
| Hatched Secret! | 112,698,118 | 306,828 |
| Hatched Eternal! | 76,055,801 | 197,304 |
| Hatched Divine! | 16,503,463 | 32,598 |
| Divine Trail! (cosmetic reward) | 33,377,883 | 116,432 |
| Angelic Treadmill! | 23,913,581 | 110,025 |

**C3 interpretation:** top-rarity outcomes are *rare but routine* — roughly one Divine hatch badge per
~9 Secret badges per day. The lesson is not "make Divine common"; it is that the top tier must be
reachable by ordinary daily players, not a lottery myth. (Badges are likely one-per-account, so these
are player counts, not hatch counts — directionally useful, not exact drop rates.)

---

## 3. Steal An Egg — first-session experience (reconstruction)

**No public source documents minute-by-minute onboarding.** The following is the best-evidence
reconstruction. Treat timings as **C3**, not fact.

| Window | What the player most likely sees/does | Evidence |
|---|---|---|
| 0–1 min | Spawns at own base; short prompt; walks to the nearest nest and takes a first egg. A "starting the egg hunt" beat opens a long-form video with auto-generated chapters. | S9 chapter at 0:00 ("Starting the egg hunt"); **C2/C3** |
| 1–5 min | Hatches the first egg, upgrades treadmill/base, and is shown a **premium upgrade prompt around 3:40**. A separate "day 1" summary describes an experienced friend explaining biomes, gear and speed upgrades. | S9 chapters: "Hatching and upgrading" 1:36, "Purchasing premium upgrades" 3:40; **C2** |
| 5–15 min | Moves into a second biome; meets bosses/traps; starts index progress; starts managing egg growth timers. | S9 chapter "Distracted by the scrolling feed" 5:34; S10 summaries; **C2** |
| Session 2+ | Grind speed, farm a boss, chase a specific biome's set, complete index milestones, apply mutations. | S9 ("100 days", "300 days", "noob to pro") chapter lists; **C2** |

What this implies for us (**C3**): their first session is *fast, shallow and menu-light* — one steal, one
hatch, one upgrade inside ~2 minutes, then biome breadth. Depth arrives later through collection and
mutation layers, not through a tutorial gate.

**Onboarding timing lesson:** the first premium offer appears within ~4 minutes (S9 chapter marker,
**C2**). That is commercially effective and, in our judgement, too early for a game whose promise is
"cozy kingdom + fair steal". We should place the first paid offer *after* the first successful escape
and first hatch, and never during a chase.

---

## 4. Map, traversal, nests, guardians, base

| Topic | Finding | Confidence |
|---|---|---|
| **Map proportions** | Not publicly documented. No stud measurements, no map images analysed. What is documented is *shape*: several distinct biome areas plus event worlds plus multi-floor mines, all reached by traversal. | **C4** for proportions; **C2** for shape |
| **Traversal** | Speed is a stat trained on a treadmill; mounts were added later (mount update, racing event); "avoiding dangerous obstacles" is part of the loop. So traversal is **speed-gated**, not ability-gated. | **C2** |
| **Egg/nest interaction** | Eggs belong to pets ("steal eggs from pets"); eggs sit at player bases and grow on timers; players can lock eggs; a stock/restock layer exists; eggs can be fused. Exact interaction verb (tap/hold/proximity) is **not documented**. | **C1/C2** for systems, **C4** for input verb |
| **Guardian / chase** | I found **no public documentation of a sleeping guardian that wakes and chases the thief**. The documented steal friction is: other players' bases, player-placed traps, biome bosses with health bars, and traversal hazards. Absence of evidence is not evidence of absence, but the "wake → roar → pursuit → physical drop" fantasy appears to be *ours to own*. | **C4 / C3** |
| **Base / personal plot** | Personal base with pets generating money, base upgrades, egg growth, and theft by other players. The base is a functional income machine, not a decorated kingdom. | **C1** (description) + **C2** |
| **Passive income** | Pets generate money continuously; creator videos quote income per second up to the trillions late-game ("$67.7T/s"). Numbers escalate by orders of magnitude, with abbreviations (K/M/B/T/Qn). | **C2** |
| **Progression** | Speed stat, base upgrades, pet collection/index, mutations, bosses, event currencies, mounts, fusion, trading (planned). No documented rebirth for SAE; Brainrot has rebirth. | **C2/C4** |

**Design reading (C3):** SAE's steal is essentially *a shopping trip with risk*. The tension comes from
route choice, other players and timers. There is no diegetic predator. That is precisely where our
sleeping-guardian, wake-telegraph, physical-carry loop can feel different — and more memorable in clips.

---

## 5. What top games do for game feel

I could not observe frame-level feel. The following separates *evidence* from *judgement*.

**Evidenced (C1/C2):**
- **Short-session, high-frequency reward.** Videos with chapters show hatch/upgrade beats at ~90-second
  intervals early on (S9). Short-form clips about the game pull 10k–700k views routinely (S9), so the
  game is designed to produce screenshot/clip moments.
- **Numbers are the spectacle.** Income per second, tiered treadmills, and abbreviated huge numbers are
  the status display (S9). The treadmill is a physical object you stand on, not a menu.
- **Collection is the long tail.** Index completion, limited index, mutations, and rarity badges give
  goals beyond income (S4, S9).
- **Mobile is a first-class platform.** Description explicitly supports desktop, console, mobile and
  tablet (S1); 7-player servers keep mobile render load low (S2).
- **Offline growth is a retention hook in the adjacent genre.** Grow a Garden's description says the
  garden grows while offline (S14) — a promise SAE matches through egg growth timers.

**Judgement, not verified (C3):**
- Camera: third-person, high and slightly behind, so the carried egg and the guardian are both visible.
  This is the only framing that makes "carry weight vs chase" legible.
- Sound cadence: short, layered, repetitive-by-design stings; music ducked under chase; no long cinematic
  audio because sessions are short and interrupted.
- VFX density: low ambient, high event. Bursts are reserved for hatch, catch, upgrade and rare reveal.
- UI density on mobile: 3–5 persistent elements; everything else is a panel opened deliberately. This is
  consistent with the platform guidance that a 44×44 pt hit region is the floor for tappable controls
  (S12) and with the fact that these games are played one-thumbed in short bursts.

---

## 6. Monetization and player protection

### What Steal An Egg actually sells (C1, S3)

| Product | Type | Copy |
|---|---|---|
| X2 MONEY! | Game pass | "Earn x2 more money!" |
| X2 GROWTH SPEED! | Game pass | "Eggs grow x2 faster!" |

Developer-product pricing was not retrievable (endpoint 404), so **the full monetization surface is
unknown (C4)**. Public creator videos reference buying "premium upgrades" and "spending Robux" within
minutes (S9), which implies a broader catalogue than two passes (**C2**).

### Ethical vs dark patterns — explicit separation

| Acceptable, transparent | Not acceptable for us |
|---|---|
| Permanent, fixed-price boosts with the exact effect stated ("+100% coins, forever") | Paid eggs/chests/spins **without** published per-outcome odds |
| Cosmetic-only purchases (trails, banners, estate decor) | Bundling a random item into a paid "pack" to avoid odds disclosure |
| Time-skip that is clearly priced and never the only path | Selling "protection" from a loss the game itself creates |
| One-time account upgrades (extra nest, incubator tier) | Fake countdowns, fake "only 3 left", rotating fake scarcity |
| Battle-pass-like tracks with visible, fixed rewards | Lootboxes whose worst outcome is "you lose your payment" |
| Clear separation of paid vs earned currency | Pay-to-win walls placed immediately after a failure |

### Roblox policy constraints we must design around (C1)

From the Paid Random Items policy (S7):

- Hatching an egg for a pet is explicitly a **"capsule item"** when paid with Robux *or* with in-game
  currency bought with Robux. Our incubation/hatch flow is therefore in scope if any paid currency can
  buy eggs.
- **All possible outcomes and their numerical odds** must be shown before purchase. Odds must sum to
  100%; rounding rules apply; an "(i)" alone is not sufficient — the word "Info"/"Details" must be
  visible.
- **Every paid outcome must provide some benefit** — no "you lose your payment" result.
- **Probability modifiers** (luck boosts, pity systems) must be numerically explained and their live
  odds updated.
- `PolicyService:GetPolicyInfoForPlayerAsync()` must be used: `ArePaidRandomItemsRestricted` gates access;
  ineligible users must get an earnable path, fixed-order outcomes, direct purchase at expected value,
  or the feature hidden.

From the Community Standards (S8):

- Paid random items: odds disclosed, every outcome beneficial; `IsPaidItemTradingAllowed` gates trading
  of paid items.
- **Deceptive, sensational or misleading content/metadata** is prohibited, including content
  "confusingly similar to that of other creators". This is the clause that makes clone-naming and
  clone-branding a policy risk, not just an originality risk.
- Off-platform links are only permitted through Roblox's Social Links feature (16+ users).

**Our position:** no paid random eggs. Hatch odds for *earned* eggs can be published anyway as a trust
signal (it costs us nothing and pre-empts the genre's biggest reputation problem). If a paid random item
is ever added, it ships with a full odds panel and a PolicyService fallback — not before.

---

## 7. Gaps and opportunities for our five differentiators

| Our differentiator | What the reference does | Gap we can own | Risk |
|---|---|---|---|
| **A. Personal Dragon Kingdom** | A base that upgrades and generates money; no visitable, decorated, evolving estate documented. | A kingdom you can *walk a visitor through*: hatchery, habitats, castle, trophies, visible evolution. The base becomes a destination, not a number. | Build cost; empty plots read as cheap. Must ship with ≥1 finished showcase estate. |
| **B. Dragon Colosseum** | PvE bosses farmed for loot; no structured 1v1/team arena documented. | Consensual, short (60–90s) arena bouts using the same dragons, with cosmetic + bounded coin rewards. | Balance split; must not starve the main loop. |
| **C. Kingdom Conquest** | Nothing comparable in this set. Theft is the only PvP verb. | Consensual challenge with bounded stakes and **permanent assets protected**. This is the ethical answer to "steal" anxiety. | Needs airtight consent UI; any non-consensual version destroys trust. |
| **D. Dragon Powers** | Mounts, traps, gear, speed stat. Traversal is speed-gated. | Elemental traversal/combat abilities with original VFX — *earned by collection*, not bought. | Scope creep; powers must not trivialise the chase. |
| **E. Secret Divine Realm** | Divine rarity, secret codes, event worlds, FOMO stock. Crowded. | A **calm** secret: no ads, no countdown, 3–4 eggs on an event, discovery-based entry, duplicate/rejoin protection. | Being "the quiet one" is only a selling point if the reward is genuinely spectacular. |

Additional white space (**C3**): the reference's onboarding is fast but impersonal. A 30-second,
diegetic first steal with a named guardian and a visible kingdom payoff would feel warmer than anything
in the category — and warmth is defensible, because it is expensive to copy.

---

## 8. Do not copy

**Names and branding**
- "Steal An Egg", "Steal a Brainrot", "Pet Simulator", "Grow a Garden", "Dragon Adventures", and the
  "Steal a ___" / "Steal An ___ Egg" title formula (also avoid the existing clone "Steal An Dragon Egg").
- Their logos, icon composition, thumbnail typography, rarity colour ladder *as a set*, and UI skin.

**Content**
- Map geometry, plot rows, egg-mall corridors, treadmill rooms, biome portal rings, nest placement.
- Any model, texture, mesh, animation, particle, sound, music or UI sprite.
- Boss names/designs (e.g. the Tundra frost boss), vendor characters, mutation names, event names.
- Their exact rarity name sequence (Common → … → Secret/Eternal/Divine/Extreme/Unimaginable) as a
  one-to-one ladder; ours is Common → … → Elemental → Divine with different semantics.

**Systems and numbers**
- Their odds, prices, income curves, timer lengths, upgrade cost ladders, index counts.
- Their stock/restock FOMO loop and third-party stock-tracker culture.
- Their trap-placement and egg-locking implementations; their fusion recipe economy.
- Their code-reward puzzle cadence.

**Practice**
- No paid random eggs without odds; no fake scarcity; no upsell during a chase or immediately after a
  loss; no "confusingly similar" metadata (S8).

*Legal note (C3, not legal advice): game mechanics and ideas are generally not protected by copyright,
but specific expression — art, code, audio, text, layout — is. Roblox policy adds a separate,
stricter bar on confusing similarity. Originality is both a legal and a platform-survival strategy.*

---

## 9. Claim-by-claim confidence summary

| Claim | Confidence |
|---|---|
| Steal An Egg is a 7-player, Simulation/Tycoon experience created 25 Jul 2026 with 13.3B visits | **C1** (S2) |
| Its loop is steal → hatch → income → treadmill speed → base upgrade → steal | **C1** (S1) |
| It sells exactly two game passes: 2× money and 2× egg growth | **C1** for those two; **C4** for completeness |
| Eggs grow on timers; pets generate passive income | **C1** (S3) / **C2** (S9) |
| Biomes, bosses, index, mutations, fusion, mounts, event currencies exist | **C2** (S9/S10) |
| It has no documented sleeping-guardian chase | **C4** (absence of evidence) |
| Its first premium prompt lands ~4 minutes in | **C2** (auto chapter marker) |
| Its map proportions are unmeasured publicly | **C4** |
| Small (4–8 player) servers are the genre norm | **C1** (S2/S6) |
| Hatching paid eggs is a regulated paid random item on Roblox | **C1** (S7) |
| 44×44 pt is the floor for a tap target (iOS) | **C1** (S12) |
| Our guardian-chase fantasy is a genuine differentiator | **C3** — plausible, unproven with players |
