# DRAGON KINGDOM — Art Direction & Asset Spec

## North star
"Sunlit mythic fantasy you can read at a glance." Chunky, rounded, original silhouettes. Three-tone
materials (base / shadow / rim), selective emissive accents, soft atmospheric depth. Premium and warm,
never grimdark, never flat, never a wall of random stock primitives.

## Master palette
| Role | Hex |
|---|---|
| Ink / UI deep | `#11162B` |
| Panel glass | `#1B2445` @ 88% |
| Parchment text | `#F8F2E4` |
| Soft text | `#C6CBE0` |
| Royal gold | `#F5C451` |
| Sunset coral | `#FF7A59` |
| Life jade | `#43D6A0` |
| Sky cyan | `#54C8FF` |
| Arcane violet | `#A879FF` |
| Rose quartz | `#FF86B8` |
| Divine ivory | `#FFF3C9` |
| Danger ember | `#FF4E4E` |

Rarity: Common `#C3CBD9`, Uncommon `#6EE28A`, Rare `#57A8FF`, Epic `#B678FF`,
Legendary `#FFB13D`, Mythical `#FF5FA2`, Elemental `#38EFD2`, Divine `#FFF2A8`.

## Elements
Ember `#FF7138/#FFC24D/#7C1F16`; Tide `#37B7E8/#78F0E1/#0D3C6E`;
Verdant `#57CC6A/#C8F06B/#25602F`; Stone `#D9A25C/#8C6743/#4E3A2A`;
Gale `#9BD8FF/#E8F7FF/#3C78A8`; Frost `#A9E7FF/#E8FBFF/#4D7EC9`;
Storm `#8B7BFF/#F4E455/#2B1C63`; Shadow `#6D4BB5/#201432/#B18CFF`;
Radiance `#FFF0A6/#FFC44D/#8A5D12`; Crystal `#FF86D8/#8CF4FF/#6A2D8F`;
Venom `#B6F04A/#4A7C2B/#2B1636`; Cosmos `#A98BFF/#FF9EE8/#15133F`.

## Region palettes
1 Beginner Wildlands — meadow jade, warm gold, cream stone, clear blue sky
2 Emerald Valley — emerald terraces, white water, jade mist
3 Mystic Swamp — teal murk, moon-violet bioluminescence, moss brown
4 Deep Jungle — rainforest jade, sun-shaft lime, ochre earth
5 Ancient Desert — sandstone apricot, turquoise tile, deep umber shade
6 Frozen Mountains — glacier blue, snow ivory, pine slate
7 Volcanic Lands — basalt charcoal, magma orange, ash violet
8 Abyssal Coast — deep ocean teal, foam white, storm indigo
9 Prehistoric Valley — fern green, bone ivory, tar black, rust
10 Titan Mountains — granite slate, cloud white, deep gold seams
11 Thunder Peaks — indigo storm, electric periwinkle, silver
12 Crystal Kingdom — magenta crystal, cyan light, pearl
13 Ancient Dragon Empire — ivory marble, imperial crimson, burnished gold
14 Shadow Realm — midnight violet, umbral blue, ghost teal
15 Celestial Highlands — silver-blue, lavender, aurora green, warm star gold
Divine Realm — ivory/gold, rose-starfield, prism accents

## Shape language
- Dragons: readable 3-part silhouette — head/neck, body/hunch, wings or dorsal shape, tail. Legs must not
  blend into the body at thumbnails. Eyes are large, luminous and directional.
- Eggs: single iconic oval/teardrop with 1–2 bold ornaments, not noise. Pattern bands must be visible
  from 20 studs.
- Architecture: vertical towers + broad welcoming bases. Roofs sweep; no plain boxes with flat tops.
- Vegetation: three species minimum per biome, clustered in families of 3–7, varied rotations/scales.
- Never float gameplay labels in the sky. Text lives on carved signs, banners, or UI.

## 3D budgets (game)
- Guardian/display dragon: 25–45 anchored parts, ≤12 emissive parts, 1 particle emitter max by default.
- Egg: 8–18 parts.
- Tree: 4–10 parts; cluster/instancing at generation time.
- Kingdom estate: ≤900 parts fully upgraded, ≤500 at tier 1.
- No uploaded textures required for core play. Blender GLBs are hero art / optional MeshParts.

## Blender deliverables
Units: metres, Z-up in Blender; GLB Y-up. Origin at ground contact centre unless stated.
Scale: 1 m = 3.57 studs (Roblox). Report triangle counts in the manifest.
Source `.blend` files must remain editable; exports in `assets/blender/exports/`, renders under
`assets/blender/renders/`. Hero game icon `assets/thumbnails/game_icon_1024.png`, thumbnail
`assets/thumbnails/thumbnail_1920x1080.png`.

## UI icon style
256×256 (export 256 and 64), transparent, rounded 24px corner grid, 18–28px strokes, two-tone fill
(base + darker back plate), one highlight wedge, optional 1–2px warm outline. No text, no emoji.

## Motion & VFX principles
- Every reward: anticipation (scale 0.92) → overshoot (1.06) → settle; gold particle burst; rising number.
- Every hit: 80ms white flash + 120ms camera-shake ≤0.35 studs + elemental burst.
- Guardian wake: eyes brighten → body rises → wings unfold → roar cone + dust. 1.4s total.
- Hatching: wobble 3 beats → crack flash → shell fragments (client-side parts) → beam → dragon scale-in.
- No screen-filling bloom; effects must not obscure HUD or touch targets.

## Originality rules
No copied branding, UI layout, map geometry, names, logos, code, audio or model files from any existing
game. Reference study is mechanical only (pacing, readability, feedback density).
