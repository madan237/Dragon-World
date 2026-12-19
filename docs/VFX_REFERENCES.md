# VFX references worth stealing from

Three clips the user dropped on 19 Dec 2026, watched frame by frame
(1 frame per 4 s extracted with ffmpeg), and what each one actually teaches
this game.

## 1. `VIDEO-2026-12-19-19-13-39.mp4` (20.7 s, 478×850)

An After Effects breakdown over a train platform shot. The layers, in the
order they appear on screen:

1. **Mask** – the train is cut out on black.
2. **HyperGlitch** – RGB split, block displacement, scanline tearing.
3. **FlashGlow** – the glitch is wrapped in a bloom flash.
4. **Film Emulator** – grain, gate weave, colour grade over the whole frame.

**Lesson:** a look is a *stack* of small layers, not one big effect. Mask
keeps the silhouette readable, glitch adds the energy, glow sells it, film
emulation unifies everything.

**In our game:** the same stack works for "corrupted" moments – a Divine egg
hatching, a guardian enraging, a rare drop. Keep the dragon/egg silhouette
(the mask), add neon tear strips, a bloom flash, and a light grade. Our
`Vfx.burst` / `Vfx.coreFlash` / `Vfx.flash` already cover layers 2–4; the
missing piece is a *confined* glitch layer that respects the subject's shape.

## 2. `VIDEO-2026-12-19-19-13-44.mp4` (52.8 s, 720×1280)

An ad for **pixelfx** (free, MIT, 244 effects, a Claude Code skill). What it
demonstrates is mostly *product design* around VFX:

- **21 categories** – fire, explosions, arcane, weather, ui, moves… – each a
  thumbnail grid with a count badge.
- **Recolour palette** – any effect recoloured from one swatch.
- **Mirror / new seed** – one click each to flip or reroll variation.
- **Acted out with a target** – 61 effects shown around a dummy character,
  so you see the effect at gameplay scale, not floating in a void.
- **Timing lives in the data** – `meta.pixelfx.act` in the JSON.
- **Workflow:** draft → render → look → refine.

**In our game:** `Vfx.luau` is already a smaller version of this idea
(effect per element colour, target position). Concrete takeaways:

- keep one catalogue with categories and counts, so we can see what we have;
- every effect should preview *on a target*, which is why the audit captures
  use a guardian rig and a nest egg;
- timing constants belong in one place (`Config`), not scattered in calls;
- iterate from rendered frames (our `evidence/*.jpg`), never from guesses.

## 3. `VIDEO-2026-12-19-19-13-48.mp4` (35.1 s, 720×1280)

"How to make ice spikes juicy" – a numbered tutorial on a grid, two capsule
dummies as caster and victim. The ladder on screen:

1. plain spikes along the line – "this ice attack works… but it feels like nothing";
2. **spikes!** – actual pointed geometry instead of a flat streak;
3. **fan out!** – smaller spikes on the sides;
4. **big finish!** – a huge cluster around the enemy;
5. **frost!** – snow, mist and tiny sparkles in the air.

**Lesson – the juice ladder:** silhouette → variation → climax on the
target → ambience. Most amateur effects stop at step 1.

**In our game:** we already have the first three for powers
(`Vfx.shards`, `Vfx.burst`, `Vfx.coreFlash`, `Vfx.slash`). The ambience layer
is the cheapest missing win: falling snow/ash, low mist and tiny in-air
sparkles per element, plus a fan of smaller shards around the main impact.

## What I'd do next (not built yet)

1. ~~`Vfx.ambience(position, color, style)` – one emitter set for frost / ember /
   arcane / storm, called after elemental impacts and at hatch.~~ **Built** –
   `Vfx.ambience` with snow / ember / arcane / wind / motes / dust styles,
   wired into every `Vfx.power` cast (style chosen by element) and
   `Vfx.arenaFinish`.
2. ~~A `Vfx.fan` helper: the main effect plus N smaller copies fanned around it.~~
   **Built** – `Vfx.fan` fans smaller bursts around the epicentre, used by
   every power cast and the arena finish.
3. ~~A confined glitch layer (masked neon strips + flash) for Divine moments.~~
   **Built** – `Vfx.realityTear`: eight angular neon slabs flicker and jump
   sideways, then snap back with a white flash and a ring; fired by the
   Cosmos warp power.
4. Keep every effect previewed on a target rig and captured to `evidence/`.

Evidence: `evidence/vfx_juice_audit.txt` (live counts: frost = 1 snow emitter +
6 spark emitters + 8 anchors; ember = 5 rising emitters; 0 console errors),
`evidence/vfx_juice_frost.jpg`.

Honest limits: the references are composited 2D video effects and a paid
asset library's preview; we render procedural parts and particles in Roblox,
so we can copy the *structure and timing*, not the exact look.
