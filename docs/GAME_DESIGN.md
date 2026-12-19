# Dragon Kingdom — Game Design

## Fantasy

You are a dragon thief in a kingdom of rival collectors. Beyond the plaza the
wilderness runs north for fifteen regions, each ruled by guardian families
sleeping on their clutches. Steal an egg, outrun its guardian, carry it home to
your own kingdom's fenced egg pen, place it in a nest, hatch it, and your roost
grows stronger. Strength buys speed on the treadmill; speed buys deeper eggs.

## Core loop

1. **Steal** an egg from a sleeping guardian's nest (no training gate).
2. **Escape** the pursuit. Untrained thieves are slower and can be caught; a
   catch physically drops the egg.
3. **Carry** it home yourself: crossing the old safe line no longer secures
   anything — the egg stays in your hands across the wilderness and hub until
   you reach your own plot's fenced egg pen.
4. **Place** it in the pen (or use the pen prompt / Eggs panel). Placement is
   server-validated against your own pen's bounds; an unplaced egg shows
   `PLACE` in the HUD.
5. **Hatch** it in the pen (size-based timer, speed-up with gold). The hatch
   cinematic plays at the nest and the dragon emerges; hatching requires the
   egg to be placed and you to be inside your own pen.
6. **Collect** the dragon: it adds income, unlocks its element's Power.
7. **Train** at your kingdom treadmill: speed and strength levels.
8. **Upgrade** your kingdom, hatchery and habitats for income and capacity.
9. **Steal deeper**: later regions hold rarer families and richer eggs.
10. **Compete**: Colosseum practice/PvP/boss, Kingdom Conquest duels.
11. **Discover**: the Secret Divine Realm opens on a timer for Divine eggs.

## World layout

- Hub plateau south of the wilderness: central road, plaza with the dragon
  statue, four shop stalls, Colosseum portal, six kingdom plots (three west,
  three east) facing the road, and the open Wilderness Gate at z = 0.
- **Perimeter wall**: a massive crenellated boundary wall (35 studs thick,
  172 studs tall, 58 towers per side plus corner towers) encloses the hub and
  all 15 regions (x ±412…±448, z −1362…+30,778). Players cannot see outside or
  leave; terrain edges stay below the crest.
- Each kingdom plot: castle keep with towers and treasury, hatchery,
  treadmill, dragon habitats along the road edge, a fenced **egg pen** on the
  far-from-road side with eight straw nests and a placement prompt post, and
  a long **dragon display avenue** behind the keep. The avenue is two rows of
  pedestals that lengthen with the tier's display cap (4 / 8 / 12 / 16 / 24 /
  32 dragons — up to 16 per row) rather than bunching up.
- Each wilderness region: biome terrain, original props, one landmark, and
  four nests spread along the route.
- Six-player servers: every kingdom plot can belong to a real player.

## Dragons

- 300 species: 296 ordinary across 15 regions (12,14,16,18,18,20,20,20,20,22,
  22,22,24,24,24) plus 4 Divine.
- Rarity and size are independent: any rarity can be Tiny through Colossal.
- Guardian families: 60 ordinary + 4 Divine, each with its own habitat and
  3–6 related species.
- Body plans, elements, patterns and ornaments are drawn from original data and
  rendered procedurally.

## Stealing and guardians

- Nests hold one visible egg; the guardian sleeps beside it.
- Stealing wakes the guardian: it roars, takes flight and pursues the carrier.
- Carrying heavy eggs slows you; strength training relieves the penalty but
  never prevents stealing.
- A catch drops the egg as a physical object. Anyone can grab it; the guardian
  then pursues the new carrier.
- Crossing the old safe line does nothing: the egg stays visibly in the
  carrier's hands through the hub. It is placed only by the egg pen prompt
  (`EGG_PEN` / `PLACE_EGG`), which validates that the player is on their own
  plot inside the pen bounds; placed eggs appear in the pen's straw nests with
  a Hatch prompt. The guardian returns and sleeps and the nest restocks after
  a cooldown once the egg is placed.
- Powers (one per element, unlocked by collecting that element) give real
  server-side escapes: stuns, untargetability, speed surges.

## Progression and economy

- Coins come from dragons in your kingdom (per-minute income), selling eggs and
  dragons, and Colosseum/Conquest rewards.
- Income bonuses: collection completion, kingdom tier, treadmill tier.
- Treadmill tiers raise training rate; kingdom tiers raise income, hatchery
  slots, habitats, decoration and display cap (4 at tier 0 up to 32 at tier 5).
- Ordinary progression never requires Robux. A direct treadmill speed-up with
  Robux (+1 tier) is wired behind `Config.ROBUX_PRODUCTS.treadmill`; it is set
  to 0 (offer hidden, zero spend) until a real developer product is created in
  a published experience. The coin upgrade stays visible in every case.

## Competing

- **Dragon Colosseum**: 1v1 and team battles, practice against scaled teams,
  PvP pairing, boss bouts, element abilities, coin rewards. Every exchange in
  the ring throws a gold (side 1) or violet (side 2) shock ring and spark burst
  across the arena floor (`arena_clash` FX, double ring every 4th round).
- **Kingdom Conquest**: challenge another kingdom holder; both must accept.
  Rewards are bounded (coins + trophies). Kingdoms and dragons are never
  transferred, so permanent assets are always protected.

## Secret Divine Realm

A separate astral world opens on a timer for a limited window. Each event has a
strictly limited number of Divine eggs (3), elite guardians, and each player may
enter a given event once. Eggs are removed from the pool when taken, so
rejoining cannot farm them.

## Feel and feedback

- **Egg-hatch cinematic** (client, triggered by the server's hatch event and
  anchored at the pen nest or pen centre): the egg rattles with rising
  intensity, floats 5 studs while spinning and
  scaling, charges inside a neon sphere with fire and smoke, then shatters —
  revealing the newborn dragon under an orange highlight with energy pillars,
  shockwave rings, lightning beams, a 1.5s camera shake and a brief bloom /
  saturation flash. Every temporary object and connection is cleaned up.
- **Treadmill visuals**: belt slats scroll while anyone trains; the trainer
  gets on-screen speed lines, dust and fire trails at the feet, and a faster
  run animation. All of it is driven by the server-published `TreadmillSpeed`
  attribute, so the client never guesses the pace.
- **Colosseum clash**: alternating gold/violet shock rings and spark bursts
  every attack round (see Competing).

## Fair-play commitments

No deceptive scarcity. No paid random items. Loot-box style mechanics are not
used; the only optional purchase is a transparent direct speed-up.
