# Dragon Kingdom — Game Design

## Fantasy

You are a dragon thief in a kingdom of rival collectors. Beyond the plaza the
wilderness runs north for fifteen regions, each ruled by guardian families
sleeping on their clutches. Steal an egg, outrun its guardian, secure it, hatch
it, and your roost grows stronger. Strength buys speed on the treadmill; speed
buys deeper eggs.

## Core loop

1. **Steal** an egg from a sleeping guardian's nest (no training gate).
2. **Escape** the pursuit. Untrained thieves are slower and can be caught; a
   catch physically drops the egg.
3. **Secure** it by crossing the region's safe line.
4. **Hatch** it (size-based timer, speed-up with gold).
5. **Collect** the dragon: it adds income, unlocks its element's Power.
6. **Train** at your kingdom treadmill: speed and strength levels.
7. **Upgrade** your kingdom, hatchery and habitats for income and capacity.
8. **Steal deeper**: later regions hold rarer families and richer eggs.
9. **Compete**: Colosseum practice/PvP/boss, Kingdom Conquest duels.
10. **Discover**: the Secret Divine Realm opens on a timer for Divine eggs.

## World layout

- Hub plateau south of the wilderness: central road, plaza with the dragon
  statue, four shop stalls, Colosseum portal, six kingdom plots (three west,
  three east) facing the road, and the open Wilderness Gate at z = 0.
- Each wilderness region: biome terrain, original props, one landmark, a safe
  line arch at its entrance, and four nests spread along the route.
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
- Crossing the safe line secures the egg; the guardian returns and sleeps, and
  the nest restocks after a cooldown.
- Powers (one per element, unlocked by collecting that element) give real
  server-side escapes: stuns, untargetability, speed surges.

## Progression and economy

- Coins come from dragons in your kingdom (per-minute income), selling eggs and
  dragons, and Colosseum/Conquest rewards.
- Income bonuses: collection completion, kingdom tier, treadmill tier.
- Treadmill tiers raise training rate; kingdom tiers raise income, hatchery
  slots, habitats, display and decoration.
- Ordinary progression never requires Robux. A direct treadmill speed-up with
  Robux is intentionally plumbing-only until a real published product exists.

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

- **Egg-hatch cinematic** (client, triggered by the server's hatch event):
  the egg rattles with rising intensity, floats 5 studs while spinning and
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
