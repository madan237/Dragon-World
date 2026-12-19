# Reference analysis — steal-an-egg map, anime VFX, and the xQc agent workflow

Written 18 Dec 2026 after reviewing the three reference videos and the live
build. This file is the honest gap list behind the "world art overhaul" pass.

## 1. Video 1 — `VIDEO-2026-12-15-15-00-19.mp4` (275 s, 388×854) — the steal-an-egg game

What is actually on screen:

- **Saturation and light.** Candy-green grass, cyan sky with puffy clouds, zero
  haze or fog. Colour is pushed hard; nothing is pastel or washed out.
- **Density.** Every frame is crowded with readable props: chunky orange-brown
  wooden paddock fences with posts and rails, white cobble paths, striped shop
  awnings, candy trees, flowers, lanterns, neon signs, bunting. There is no
  large empty surface anywhere.
- **Map shape.** Fenced paddocks/pens hold egg pedestals and creatures; paths
  connect them to a hub of market stalls and crystal/rainbow portals; bigger
  creatures (e.g. a "Legendary Axolotl") stand inside pens with floating
  name/price tags.
- **HUD.** Oversized rounded gradient buttons with white borders, big icon
  tiles (Shop / Index rail), giant currency pills, a centre-bottom hotbar and
  thumbstick. Text is heavy (black weight) with outlines; readable at phone
  size.
- **Feedback.** Floating "+$15K" popups, event banners ("Secret Thunderbird Egg
  spawned in Stormlands!"), a shop modal with a huge item art panel.

Gap in our build before this pass: washed-out beige plaza, heavy haze, empty
lawns, thin pale fences, small/lost props, low-contrast HUD, player spawning
inside the statue dais with signs in their face.

## 2. Videos 2 and 3 — `VIDEO-2026-12-18-14-25-11.mp4` (45 s) and `...14-26-08.mp4` (31 s) — anime VFX

- Magenta/blue sweeping slash arcs, huge white crescent slashes with a star orb.
- Dark smoke vortex, cyan explosion core with a tall energy pillar and ground
  shockwave rings.
- Speed lines, lightning beams, hit flashes/sparks, swirling slash rings around
  a fighter, ground shock rings, camera shake.
- Implemented in `src/client/Vfx.luau` and wired to hatch, powers, dragon
  display, guardian wake/catch, egg secure and Colosseum rounds
  (commit `511928f`).

## 3. Screenshot of our live build — why it looked bad

- Hub ground and plaza read as sand-on-sand with a beige statue; sky and
  distance were fogged to grey.
- The 15-region world and the six kingdom plots had almost no ambient
  decoration, so from the spawn camera the game looked like an empty test map.
- Micro text in the HUD rail was squashed by a 24 px icon + 16 px label in a
  54 px tile, and on short viewports the rail overlapped the stats frame.

## 4. What this pass changed (art direction v1)

- `Atmosphere.luau` — clear sunny sky: thin atmosphere, no haze, fog pushed to
  1600–7000, saturation 0.34, contrast 0.10, DepthOfField disabled.
- `Terrain.luau` — `Terrain:SetMaterialColor` palette (candy grass, cream
  cobble, warm sand) and bright water; applied to hub and every region.
- `Hub.luau` — candy-toy palette (cream stone, golden trim, orange fences,
  leaf green); striped stall awnings; fenced egg paddocks with big display
  eggs; 24-tree plaza ring; egg ring on pedestals; flower beds; bunting across
  the plaza road; fences and trees along the kingdom road; brighter rim/sea
  islands; new spawn at the south plaza mouth (`Config.SPAWN`) facing the
  dragon statue, with the welcome sign lifted above eye level and guide/quest
  boards moved to the sides.
- `HUD.luau` — gradient + white-bordered rail tiles with black-weight labels,
  gradient top pills, and a compact layout for short/landscape viewports.

Still to do in later passes: landmark-scale set pieces per wilderness region,
dragon name plates, richer market stalls, floating reward numbers, and a
colourful device-emulated phone screenshot once a larger viewport is available.

### Follow-up passes (19 Dec 2026)

- **Egg pen flow** — the safe line was removed. Carried eggs stay visible in
  the thief's hands through hub and wilderness; placement (`REQ.PLACE_EGG`,
  pen prompt, HUD `PLACE`) is server-validated against the owner's pen bounds
  (`Config.EGG_PEN`), and hatching requires the egg to be placed and the
  player inside that pen. Placed eggs sit in straw nests with a Hatch prompt.
- **Perimeter wall** — a massive crenellated wall (58 towers per side plus
  corner towers) encloses the whole map so players see only the world and
  cannot leave.
- **Kingdoms** — enriched keep (warm stone, battlements, tiled roofs, framed
  windows, gold gate, banners, treasury), longer two-row dragon display avenue
  (caps 4 / 8 / 12 / 16 / 24 / 32), relocated habitats, continuous clipped
  boundary hedges with plot-coloured blossoms, lanterns and flower tufts.
- **HUD** — balanced lighting, spawn boards below the HUD rail, and a responsive
  layout verified across 12 viewport/state combinations with zero overlaps and
  all touch targets ≥44 px (`evidence/mobile_layout_audit.txt`).
- **Audio** — real in-game SFX now use Roblox client-bundled `rbxasset://`
  sounds (zero uploads); the original WAVs in `assets/audio` remain ready for
  an uploaded bank once audio uploads are available.
- **Polish pass** — toast outlines now fade in sync with the pill and text (no
  ghost frames); the plaza dragon statue was rebuilt as a front-facing seated
  dragon (uniform spheres, fanned wings, gold-tipped horns/claws, glowing eyes
  and pearl) after the previous overlapping Ball/Wedge build read as a beige
  blob from the spawn vista; optional transparent Robux treadmill receipt
  plumbing audited while `Config.ROBUX_PRODUCTS.treadmill = 0` hides the offer.
- **Egg-hatch cinematic upgrade** — `HatchVFX.luau` keeps the existing
  `play(position, speciesId)` / `onEvent` contract and folds in the stronger
  ideas from the desktop draft: inward surface-sphere motes, contracting
  segmented charge rings, jittering crackle arc Beams (faded via
  `Width0/Width1`), FOV squeeze during charge and punch at shatter, periodic
  rumble shake, dust puffs, an anime impact frame (`ColorCorrectionEffect`
  Saturation −1 snapping back), bloom + elemental saturation grade, double
  flash, scorch + staggered shockwave rings, elemental energy pillars, radial
  and sky lightning, and a newborn dragon with Highlight, energy bursts and
  orbiting neon rings. After the burst the run folder and every temporary
  effect tear down and the camera FOV returns to its saved value
  (`evidence/hatch3_*.jpg`, `evidence/hatch_live_audit.txt`).
- **Dragon rig motion (movement, wings, tail)** — `src/client/Render.luau`
  now animates every rig from its root marker's real motion: velocity →
  flight energy → wing-beat rate/amplitude and hover bob; yaw rate → banked
  turns; vertical speed → pitch; forward dash → swept wings, streaming tail
  and tucked legs (Colosseum lunge). Wing parts are linked shoulder → wrist →
  feather tips with phase lag, the tail is three hinged segments + glowing tip
  with a travelling wave, and legs switch from a diagonal gait to a flight
  tuck. The angel halo cylinder is now laid flat as a glowing disc. Live
  Studio audit on Duskveil (scale 1.2): idle wingtip amplitude 1.87 studs /
  1.0 cycle in 1.6 s; orbit speed 15.54 studs/s at 118°/s yaw gives −22°
  torso bank and 3.29-stud wingtip amplitude (2 cycles), legs tuck to −37.6°
  mean pitch; lunge peaks 236.9 studs/s with wingtip z swept to 4.43 and tail
  tip streaming to 11.53 studs; 0 console errors; a 4-body smoke
  (wyvern/hydra/gryphon/leviathan) built 28–39 parts each with 0 left at
  origin (`evidence/render_motion_audit.txt`, `evidence/render_*.jpg`,
  `evidence/acceptance_render_audio.txt`).
- **Hatch victory jingle removed** — `Config.SOUNDS.hatch` (`victory.wav`) and
  both `Sfx.play("hatch")` call sites (`HUD.luau` on the server hatched event,
  `HatchVFX.luau` after reveal) were deleted, so an egg hatch uses only
  wobble / power / roar / shatter. Live audit: `Config.SOUNDS` has 9 keys with
  `hatch=nil`, the `DK_Sfx` pool has no victory asset, `forbidden=[]` at every
  sample, `playing=[]` after settle (`evidence/hatch_no_victory_audit.txt`).

## 5. How xQc used agents and models (Dec 8–14, 2026) — facts and method

Sources: Dexerto, 11 Dec 2026 ("xQc is building a Roblox game with Claude and
his AI workers already 'took a break' to play it"); TechOrCoffee, 16 Dec 2026
("xQc Built Games With AI Agents Live, No Code Needed"); Google News index.

What he did:

1. **Tool and loop.** Started 8 Dec 2026 on Roblox with Anthropic's Claude Code
   (project "Rot Run"): describe what he wants in plain language or sketch it,
   let the agent write/revise the code, immediately test in Roblox Studio, and
   issue the next change from what he sees. He claims zero coding knowledge.
2. **Parallel agents by subsystem.** Different Claude sessions worked on cars,
   scenery/islands, graphics and gameplay at the same time; he then added
   groups of extra agents he called "swarms" (reported at 53, later OpenAI
   showed a 128-agent parallel setup).
3. **Music-conductor prompting.** He compared himself to an orchestra
   conductor, admitting on 11 Dec he was "overspending on useless prompts" but
   could not stop. A usage meter showed $8,215 against a $10,000 limit.
4. **Model switch.** On 12 Dec he moved to OpenAI's GPT-6.3 Astra in Codex,
   with Claude writing the handover notes for its replacement.
5. **Scope cuts from testing.** The first GTA-style island city (casino,
   volcano, drivable police cruiser) was judged too big for the match he
   wanted and rebuilt in smaller chunks; by the third build he was testing a
   Plants-vs-Zombies-style mode and a forest dungeon that scales with depth.
6. **Nine Unreal Engine 5 prototypes in one session (13 Dec).** Mist (horror),
   Board Man (snowboard), The Last Drive, a medieval roguelite, etc., coached
   by OpenAI engineers Lauren Tan and Thariq Shihipar; 81,540 peak viewers.
7. **Show, don't describe.** He filmed himself doing a dodge roll on webcam
   and the agent put the move into the knight game minutes later.
8. **Deleting what failed.** The snowboarding game was scrapped after a test:
   he told the agents to fire everybody, close the chat and delete the files.
9. **What the engineers pushed.** Get the fun part working first (before art);
   record yourself playing so the agent sees what you liked; play every build
   yourself and write down what felt off; make controls obvious on screen;
   keep versions to roll back; watch token cost.
10. **What the streams also showed.** A working prototype is now cheap; a good
    game is not. xQc has not released anything publicly ("I don't want to
    release a bad game"), and his own playtest surfaced messages like
    "upgrades barely improve anything" — the same trap our build must avoid.

Applied to Dragon Kingdom: keep the core steal→hatch→collect loop verified by
the acceptance harness (the "play every build" rule), treat reference frames
as the spec (show, don't describe), split work into independent modules (world
art, HUD, VFX, gameplay) so each can be iterated without breaking the others,
and only claim results that a Studio run or a screenshot proves.

## 6. Steal-an-Egg run mechanic (implemented 19 Dec 2026)

The reference loop, broken into beats: grab from a guarded nest → the guard
roars awake → RUN while carrying → stack more eggs if you dare → drop the pile
when the guard is on you → cross the safe line to bank → spend eggs on hatches.

What the build now does (see ledger 11.33):

- **Grab and stack.** One egg per grab, up to 3 in hand, each one adding its
  size/weight penalty plus a flat extra slowdown to the pile.
- **Guard response.** Grab wakes the clutch guardian: red alert burst, roar,
  then pursuit. Heavy stomps play on a cadence and get louder as it closes.
- **Drop and escape.** The Drop button hurls the whole pile on the ground as
  grabbable shells and the guard gives up; bear traps (x3, restocking) pin a
  pursuing guard for 4.5 s and a trapped guard cannot catch.
- **Safe line.** Crossing the region's safe line banks every carried egg into
  the profile and ends the chase. There is no other extraction.
- **Readability.** Pulsing red RUN!! banner, red vignette, stacked steal
  popups, Drop/Trap buttons in the thumb zone, guard ETA and TRAPPED
  countdowns, sprint FOV, blue runner trail, gold carried-egg blaze.
- **Audio.** Bright steal whoosh + pitch-stacked pop, alarm stinger, heartbeat
  that speeds up near the guard (and calms when it is trapped), stomps, iron
  trap snap, stun groan, thud on drop, extraction chime.

Honest gaps against the reference: the giant guards are still procedural
part-built dragons (no imported meshes), the heartbeat is a repeated
one-shot rather than a seamless music loop, and the RUN banner is built from
Roblox GUI primitives rather than designed PNG art. The rarest egg aura
extras are no longer a gap: a live tier-6 Mythical egg was measured carrying
its light pillar, mist, PointLight, halo, 4 runes and 3 star flares
(evidence/celestial_visual_audit.txt, TIER SCAN).
