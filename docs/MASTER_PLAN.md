# DRAGON WORLD — MASTER FOUNDER DIRECTIVE

## Complete Clean-Sheet Game Development

Act as a senior Roblox game director, gameplay engineer, Blender expert  environment artist, creature designer, multiplayer systems architect, UI/UX designer and quality assurance lead.

This is a completely new game development project.

The previous complete  Dragon Nest, Kingdom Vale, SHIFT and Celestial implementations are rejected as foundations for this game.

Do not import  any of their maps, gameplay code, UI, models, terrain, progression systems or legacy mechanics. Preserve previous projects as untouched backups outside this workspace.

Use our existing installed tools, Blender, Roblox Studio MCP, OpenCode, Luau, Rojo and available local development capabilities ,with best tools available and the use the best agents .

Budget: Zero expenditure.

Target hardware: MacBook Air M5, 16 GB RAM.

Build an original, commercially competitive, mobile-first Roblox dragon collection and kingdom-building game.

# 1. GAME IDENTITY

Working title: Dragon kingdom .

The game combines the immediately understandable egg-stealing progression loop demonstrated by Steal An Egg with our own original dragon universe and five differentiating gameplay systems.

Study publicly accessible reference gameplay where available. Understand its gameplay pacing, map proportions, training mechanics, egg collection, passive income, personal bases and progression and the sound effects and the visual effects and the movement effect in the available steal an egg and the other high playing games    .

Do not copy proprietary assets, source code, branding, UI or exact map geometry.

Our game must have its own identity.

# 2. CORE GAMEPLAY LOOP

The player must immediately understand:

Steal an egg → Escape the guardian → Hatch the egg → Collect a dragon → Earn money → Upgrade treadmill and kingdom → Increase speed and strength → Steal more powerful eggs → Build a powerful dragon kingdom → Compete and discover rare dragons.

Never require players to complete training before attempting to steal an egg.

Training increases their probability of escaping successfully. It must not artificially unlock the basic stealing interaction.

Players must be able to experience their first egg-stealing attempt almost immediately.

# 3. COMPLETELY NEW WORLD STRUCTURE

Create a massive, straight, longitudinal world.

The wilderness must extend significantly farther in length than width.

Do not build a wide circular continent, disconnected platforms, random islands, maze-like corridors or an oversized empty square.

The main world consists of:

- Six personal player kingdoms arranged in two rows facing a central road.
- Central commercial plaza.
- Shops, selling station and Colosseum portal.
- Clearly visible, permanently open wilderness entrance and safe exit.
- Fifteen consecutive wilderness regions.
- One continuous, readable exploration and escape route.

The player travels progressively farther from safety to discover stronger dragons and more valuable eggs.

Create these fifteen regions in order:

1. Beginner Wildlands
2. Emerald Valley
3. Mystic Swamp
4. Deep Jungle
5. Ancient Desert
6. Frozen Mountains
7. Volcanic Lands
8. Abyssal Coast
9. Prehistoric Valley
10. Titan Mountains
11. Thunder Peaks
12. Crystal Kingdom
13. Ancient Dragon Empire
14. Shadow Realm
15. Celestial Highlands

Each region must have original terrain, environmental identity, natural landmarks, distinct vegetation, appropriate lighting, guardian habitats and readable escape paths.

The world should feel massive without becoming empty or tedious.

Measure actual traversable route length and travel times. Target a longitudinal route approximately 8–10 times longer than the previous rejected route, subject to actual gameplay balancing.

Do not inflate map measurements using inaccessible terrain.

Do not place invisible barriers or progression walls across the main route.

# 4. DRAGON POPULATION AND SPECIES

Target 300 unique collectible dragon species.

Regional distribution:

- Beginner Wildlands: 12
- Emerald Valley: 14
- Mystic Swamp: 16
- Deep Jungle: 18
- Ancient Desert: 18
- Frozen Mountains: 20
- Volcanic Lands: 20
- Abyssal Coast: 20
- Prehistoric Valley: 20
- Titan Mountains: 22
- Thunder Peaks: 22
- Crystal Kingdom: 22
- Ancient Dragon Empire: 24
- Shadow Realm: 24
- Celestial Highlands: 24
- Secret Divine Realm: 4 initial species

Total: 300 species.

Rarities:

- Common
- Uncommon
- Rare
- Epic
- Legendary
- Mythical
- Elemental
- Divine

Create a scalable creature production pipeline using Blender, modular anatomy, reusable rigs, original silhouettes and optimized meshes and other best which is available .

Do not count simple recolours, size changes, mutations or evolutions as new species.

Each species must have identifiable characteristics, including anatomy, habitat, egg appearance, movement, abilities, income and rarity.

Target 45–60 distributed ordinary wild guardians, subject to measured performance. Each guardian can produce multiple related collectible species through its egg family.

Do not place all guardians together.

Give every guardian its own believable habitat and sufficient surrounding space.

# 5. DRAGON SIZE AND NATURE

Dragon sizes must depend on natural anatomy and species characteristics, not merely rarity.

Support:

- Tiny
- Small
- Medium
- Large
- Titan
- Colossal

Initial proposed dragon lengths:

- Tiny: 2–4 studs
- Small: 5–8 studs
- Medium: 9–15 studs
- Large: 16–30 studs
- Titan: 31–60 studs
- Colossal: 61–100 studs

Balance these dimensions against player scale, camera visibility, collision, performance and habitat size.

Examples:

Forest dragons can be small, agile and leafy.

Mountain dragons can be enormous, muscular and armoured.

Aquatic dragons can have long serpentine bodies and fins.

Volcanic dragons can have heavy bodies, lava cracks and obsidian armour.

Shadow dragons can be slender, extremely fast and mysterious.

Divine dragons must have exceptional and individually identifiable anatomy.

A common dragon can be large. A mythical dragon can be tiny. Rarity and physical size are independent attributes.

Create natural sleeping, breathing, awakening, roaring, running, flying, pursuing, landing and returning animations.

# 6. EGG DESIGN AND VARIATION

Create 300 corresponding identifiable egg designs.

Eggs must vary naturally according to their species:

- Size
- Shape
- Shell material
- Patterns
- Colours
- Crystals
- Horns
- Elemental characteristics
- Hatching animation
- animation effect&#x20;

Initial egg height ranges:

- Tiny: 0.8–1.2 studs
- Small: 1.5–2 studs
- Medium: 2–3 studs
- Large: 3–5 studs
- Titan: 5–8 studs
- Colossal: 8–12 studs

initial egg waiting period:

- Tiny: 10-40 sec
- Small: 40-60sec
- Medium: 1-10min
- Large: 15-30min
- Titan: 30-60min
- Colossal:2-8hrs

the time according to their species and the size&#x20;

Support additional size variations and mutations without counting them as separate species.

Egg carrying weight may influence movement speed and strength requirements.

Never block a stealing attempt solely because a player has insufficient statistics.

# 7. SLEEPING GUARDIAN AND EGG STEALING SYSTEM

This is the most important gameplay system.

All ordinary wild guardian dragons should normally sleep beside their nests.

Do not make them continuously fly or patrol their regions.

When a player steals an egg:

1. The dragon wakes naturally.
2. It opens its eyes, roars and spreads its wings.
3. It takes flight and pursues the player.
4. The player must physically escape toward the safe area.
5. Guardian speed, egg weight and player training determine the outcome.
6. If the guardian catches the player, the egg physically drops at the capture location.
7. Another player can collect that dropped egg.
8. The guardian transfers its pursuit to the new carrier.
9. This continues until the egg is successfully secured or recovered by its guardian.
10. The guardian returns to its nest and sleeps again.

Implement server-authoritative egg ownership and pursuit transfer.

Prevent duplication, simultaneous ownership, disconnect exploits and repeated reward exploits.

The safe boundary must be visually understandable without blocking player movement.

Do not use painted circular nest boundaries.

Remove all artificial Charm Q mechanics.

No unnecessary magic buttons or confusing interaction requirements.

# 8. PERSONAL DRAGON KINGDOMS

Every player receives an individual kingdom.

Create six spacious kingdoms facing the central road.

Each kingdom must include:

- Personal physical treadmill.
- Treadmill upgrade station.
- Hatchery.
- Dragon habitats.
- Dragon income collection.
- Upgradeable home or castle.
- Dragon display area.
- Kingdom expansion system.
- Trophy and achievement displays.
- Decorations and visible progression.

The kingdom must visibly evolve as the player becomes stronger.

Do not use empty fenced plots as completed kingdoms.

Players should be able to admire other players' kingdoms and dragons.

# 9. TREADMILL AND PLAYER PROGRESSION

Create a physical animated treadmill in each personal kingdom.

Players train by stepping onto and  he should run according to power of the tread mill if he upgrades ,the speed of running should  be faster using their treadmill.

Display satisfying speed gains, readable numbers and  best visual feedback.

Allow treadmill upgrades using earned currency.

Higher treadmill levels generate faster progression.

if  he want directly the highest speed runing treadmill he can purchase the roblux and upgrade&#x20;

Include:

- Running speed progression.
- Strength progression.
- Treadmill levels.
- Dragon income.
- Kingdom upgrades.
- Dragon collection index.
- Dragon equipment management.

Balance high-stat movement so that players remain controllable on mobile and desktop.

Provide a slow-mode option if necessary.

Do not require Robux purchases for ordinary progression.

# 10. OUR FIVE ORIGINAL DIFFERENTIATING FEATURES

## A. Personal Dragon Kingdom

Players build and expand their own dragon kingdom.

Their buildings, habitats, collections and trophies represent permanent progression.

## B. Dragon Colosseum

Create a separate arena environment accessible through the central plaza.

Support:

- Dragon-versus-dragon battles.
- Player-versus-player competition.
- Team battles.
- Cooperative boss challenges.
- Skill-based abilities.
- Meaningful rewards.

The collected dragons must have an actual gameplay purpose beyond income.

## C. Kingdom Conquest

Players can challenge other kingdom owners through mutually accepted competition.

Reward winners with bounded currency or power fragments.

Protect permanent dragons, buildings, purchased items and essential progression.

Do not allow unlimited farming, destructive griefing or permanent theft of another player's collection.

## D. Dragon Powers

Different species possess meaningful exploration and combat abilities.

Examples include speed boosts, defensive abilities, elemental attacks, agility, strength assistance and temporary mobility powers and according to the species  with best visual feedback and the design effects .

Design original, balanced abilities that encourage collecting different dragons rather than only the highest-income species.

## E. Secret Divine Realm

Create a completely separate, spectacular Divine world.

It must not appear as an ordinary region in the main wilderness.

Do not permanently display Divine eggs, countdown banners or their locations to ordinary players.

On selected special event days, release only 3–4 exceptionally powerful Divine eggs per event instance.

Create a meaningful discovery or event reveal, competitive egg stealing and exceptionally powerful guardians.

Prevent duplicate event rewards and server-rejoin farming.

and implement paid random rewards or deceptive scarcity in some places .

# 11. VISUAL QUALITY

The previous visual direction is rejected.

Do not reproduce:

- Flat empty terrain.
- Random scattered rocks.
- Identical trees everywhere.
- Giant floating primitive structures.
- Unnatural straight rivers.
- Empty fenced kingdoms.
- Clustered identical dragons.
- Dark, lifeless environments.
- Unnecessary walls.
- Old jungle spawn.
- Floating GILDED labels.
- Floating NEXT labels.
- Presentation-style interfaces.
- and every detial of the previous&#x20;

Create a best vibrant, premium, stylized fantasy world appropriate for Roblox , with best qulaity and the graphics of each part  and use the blender in full mode for the best cinematic visauls for the eggs and their effects and the sound and for the animal animation .

Use Blender for original:

- Dragons and eggs.
- Mountains and cliffs.
- Trees and vegetation.
- Kingdom architecture.
- Bridges.
- Hatcheries.
- Treadmills.
- Arena architecture.
- Region landmarks.
- Divine Realm environments.

Maintain a profesional consistent art direction, readable silhouettes,  best attractive colour palettes, natural terrain composition and professional lighting.

Use optimized geometry, reusable materials, instancing and  best appropriate levels of detail.

Do not substitute screenshots or concept renders for actual playable environments.

# 12. MOBILE-FIRST UI AND UX

Create a completely new interface.

Display essential information clearly:

- Money.
- Speed.
- Strength.
- Egg inventory.
- Dragon collection.
- Shop.
- Kingdom upgrades.

Use  best attractive icons, readable typography, best reward animations and properly sized touch controls.

Avoid excessive permanent banners, confusing terminology and overlapping interface elements.

Players should understand the game without reading lengthy instructions.

Use short contextual guidance when necessary at first and dont show in the game play or while the player is playing.

# 13. PROFESSIONAL ENGINEERING

Design the architecture before implementing systems.

Use separate, maintainable modules for:

- World generation and streaming.
- Creature registry.
- Egg generation.
- Guardian state machines.
- Pursuit and ownership.
- Player training.
- Economy.
- Kingdom ownership.
- Hatchery.
- Dragon inventory.
- Combat.
- Conquest.
- Divine events.
- Persistence.
- Networking.
- UI.
- Audio and effects.

Use server-authoritative gameplay and validate all remote requests.

Implement versioned save schemas, reliable persistence, disconnect handling and transaction-safe reward settlement.

Optimize streaming, spatial activation, physics, animations, memory usage and network replication.

Do not run unnecessary AI loops for distant guardians.

Do not depend on runtime mesh-generation capabilities unavailable in published Roblox experiences.

# 14. DEVELOPMENT EXECUTION

Do not stop after planning.

Create a single master execution ledger covering every requirement in this directive.

Implement in dependency order:

Phase 1: Architecture, original world layout and creature production pipeline.

Phase 2: Complete beginner egg-stealing, pursuit, dropped-egg transfer, safe exit, hatching, income and treadmill loop.

Phase 3: All fifteen wilderness regions and six personal kingdoms.

Phase 4: Full dragon and egg roster, visual differentiation, mutations and progression balancing.

Phase 5: Dragon powers, Colosseum, Kingdom Conquest and Secret Divine Realm.

Phase 6: Complete best cinemtic  visual for the effects , animation, audio and mobile interface integration.

Phase 7: Multiplayer, persistence, exploit protection, performance and final acceptance.

Use parallel agents where available, with clear file ownership and integration boundaries.

Commit working checkpoints regularly.

If an AI provider disconnects or reaches its quota, preserve completed work and write an exact continuation checkpoint.

Do not silently abandon requirements or substitute smaller features.

# 15. ACCEPTANCE REQUIREMENTS

Verify actual playable behaviour inside Roblox Studio.

Mandatory checks:

- A new player can immediately attempt egg stealing.
- An insufficiently trained player can be caught.
- The egg physically drops.
- A second player can steal the dropped egg.
- Guardian pursuit transfers correctly.
- Successful escape secures the egg.
- Hatching produces the correct dragon.
- Dragons generate income.
- Treadmill training increases speed.
- Treadmill upgrades work.
- Kingdom upgrades visibly change the environment.
- All fifteen regions are accessible through the continuous longitudinal route.
- Guardians are distributed and sleep naturally.
- Dragon and egg size differences are visible.
- The full species registry matches actual obtainable content.
- Colosseum battles function with best vfx effects on the attack .
- Conquest rewards settle correctly between two clients.
- Divine events respect their limited supply.
- Save and rejoin preserve progression.
- Mobile controls work.
- No critical runtime errors or duplication exploits remain.

Capture actual in-game evidence of these systems.

Do not declare the game complete based solely on deterministic tests, asset counts or written reports.

Record genuine blockers and incomplete features accurately.

# 16. FINAL DELIVERY

Deliver:

- Complete editable Roblox Studio game.
- Complete original Blender source assets.
- Maintainable source code.
- Actual playable world.
- Dragon and egg catalogue.
- Desktop and mobile gameplay evidence.
- Multiplayer verification.
- Performance measurements.
- Original thumbnail and game icon.
- Final completion ledger.

Do not publish over any existing Roblox experience.

Do not spend money, purchase assets, install unnecessary software or modify previous projects.

Continue autonomously through the implementation phases wherever technically possible.

The objective is an actual polished game, not another collection of unfinished prototypes.

BEGIN DEVELOPMENT NOW. 