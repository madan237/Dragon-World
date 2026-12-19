# Dragon Kingdom — Architecture

## Overview

Dragon Kingdom is a mobile-first Roblox experience built entirely from original
code and procedural art. The world is generated at runtime from data modules;
there are no imported legacy assets from any earlier project.

```
src/
  shared/    deterministic data + protocol (runs on server and client)
    Config, Util, Rarities, Sizes, Elements, Families, Regions,
    Species, Eggs, Upgrades, Powers, Remotes, Net
  server/
    Main.luau                 bootstrap + periodic systems
    Acceptance.luau           dev acceptance harness (inert unless enabled)
    Data/Profiles.luau        profile schema, validation, DataStore persistence
    World/
      Terrain.luau            lazy Roblox Terrain generation per region and hub
      Build.luau             original stylized geometry builders
      Hub.luau               plaza, shops, six kingdom plots, gate, arena portal
      Atmosphere.luau        global + per-region lighting/atmosphere
    Game/
      Runtime.luau            shared runtime: profiles, coins, toasts
      World.luau             nests, guardians, stealing, drops, escape, realm
      Kingdoms.luau          claim, visible tier upgrades, treadmill, income
      Inventory.luau         eggs, hatching, dragons, team/display, selling
      Arena.luau             Colosseum battles + Kingdom Conquest
      Divine.luau            Secret Divine Realm event cycle
      Session.luau           join/leave, request routing, movement authority
  client/
    init.client.luau          entry: HUD, renderer, effects, network listener
    HUD.luau                  mobile-first HUD and all panels
    Render.luau               procedural dragon rigs driven by the registry (+ elemental aura)
    Effects.luau              server FX event dispatcher (distance-culled)
    Vfx.luau                  anime-style VFX kit: crescent slashes, shockwave rings,
                              core flashes, pillars, lightning beams, shards, speed
                              lines, screen flash, camera shake, dragon auras
    HatchVFX.luau             egg-hatch cinematic built from the Vfx primitives
```

## Data-driven content

- `Rarities` (8), `Sizes` (6, Tiny→Colossal, 2–100 studs), `Elements` (12),
  `Families` (60 ordinary guardians + 4 Divine), `Regions` (15 biome profiles).
- `Species` deterministically composes 300 entries from families × rarity curve
  × independent size curve. Validation asserts exactly 300 entries, exact
  regional counts, unique ids and names, and 4 Divine species.
- `Eggs` derives 300 distinct egg designs (shape, pattern, ornament, material,
  colours, height from size class). `docs/CATALOGUE.json` is generated from the
  live registry and confirms 300 unique ids, names and egg design signatures.

## World

- Route: 15 regions × 2,048 studs = 30,720 studs (~8.0× the rejected 3,840-stud
  baseline). Regions are contiguous (asserted), no barriers or progression walls.
- Terrain is written lazily per region with `WriteVoxels`, using the region's
  height function; water/lava use voxel channels. Hub terrain is a designed
  plateau with a plaza, roads and flattened kingdom terraces.
- Each region gets original props (trees, rocks, crystals, flowers, ruins),
  a unique landmark, and four nests. The old safe line is gone: a stolen egg
  stays in the carrier's hands through hub and wilderness until it is placed
  in the owner's own fenced kingdom egg pen.
- A 172-stud-tall perimeter wall (x ±412…±448, z −1362…+30,778) seals the
  hub and all 15 regions so the outside is never visible and cannot be left.
- Atmosphere (Atmosphere/Bloom/SunRays/ColorCorrection) shifts per region.

## Server authority

- One validated `RemoteEvent` (`Net`). Every request is rate-limited and
  validated server-side (distance, ownership, resource availability).
- Egg uid lifecycle is single-owner: world → carrier → dropped → carrier →
  profile. Secured eggs are removed from the world before being stored.
- Guardians run a server FSM (sleep → wake → pursue → return → sleep) and
  catch carriers based on server positions; a catch physically drops the egg
  and the next carrier inherits pursuit.
- Profiles are versioned, sanitized on load, and saved to DataStore with a
  session lock and autosave; in Studio without DataStores they run in memory.

## Client

- Procedural dragon rigs assembled from parts per species (body plan
  variations, colours, wings, tails, legs, horns, extras) attached to invisible
  server root markers; no uploaded meshes are required.
- HUD is scale-aware with large touch targets: resources, quick rail, stat
  bars, sprint toggle, contextual hints, toasts, reward feedback, and modal
  panels for eggs, dragons, shop, kingdom, powers and trophies.

## Persistence

`Profiles` stores a versioned schema (`Config.SAVE_VERSION`), sanitizes every
loaded field, and caps collections. DataStore name: `DragonKingdom_Profiles_v1`.
