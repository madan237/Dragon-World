--!strict
-- 60 ordinary guardian families (4 per region) + 4 Divine families.
-- Each family owns a habitat, one sleeping guardian, and a nest family of
-- 3-6 related but genuinely distinct species. Regional species counts are
-- validated in Species.luau: 12,14,16,18,18,20,20,20,20,22,22,22,24,24,24 + 4.

local Families = {}

export type Family = {
	id: string,
	name: string,
	title: string,
	regionId: number,
	element: string,
	body: string,
	palette: { string },
	habitat: string,
	slot: number,
	sizeBias: number,
	guardianName: string,
	guardianSize: number,
	guardianSpeed: number,
	species: { string },
	feature: string,
	divine: boolean?,
}

local SPECIES_BY_REGION = {
	[1] = 12, [2] = 14, [3] = 16, [4] = 18, [5] = 18,
	[6] = 20, [7] = 20, [8] = 20, [9] = 20, [10] = 22,
	[11] = 22, [12] = 22, [13] = 24, [14] = 24, [15] = 24,
}
Families.SpeciesByRegion = SPECIES_BY_REGION
Families.TotalOrdinarySpecies = 296
Families.TotalSpecies = 300

local function f(regionId: number, id: string, name: string, title: string, element: string, body: string, palette: { string }, habitat: string, slot: number, sizeBias: number, guardianName: string, guardianSize: number, guardianSpeed: number, species: { string }, feature: string, divine: boolean?): Family
	return {
		id = id,
		name = name,
		title = title,
		regionId = regionId,
		element = element,
		body = body,
		palette = palette,
		habitat = habitat,
		slot = slot,
		sizeBias = sizeBias,
		guardianName = guardianName,
		guardianSize = guardianSize,
		guardianSpeed = guardianSpeed,
		species = species,
		feature = feature,
		divine = divine,
	}
end

Families.List = {
	-- Region 1: Beginner Wildlands (12) — curated multi-tone fantasy palettes
	f(1, "mossmaw", "Mossmaw", "Mossback Drake", "Verdant", "drake",
		{ "#2B6E42", "#C4D97A", "#1E3524", "#98E06A" }, "Mossy Hollow", 1, 3, "Mossmaw the Grovekeeper", 24, 21,
		{ "Mossmaw Whelp", "Fernhorn Grazer", "Verdant Bulwark" }, "Moss-covered antlers"),
	f(1, "emberwing", "Emberwing", "Cinder Finch Drake", "Ember", "wyvern",
		{ "#C94A2A", "#E8B86A", "#3B1E1A", "#FFB84D" }, "Sunbaked Burrow", 2, 2, "Emberwing the First Spark", 18, 23,
		{ "Emberwing Hatchling", "Coalcrest Scrapper", "Sunspark Glider" }, "Coal-tipped wing claws"),
	f(1, "dewtail", "Dewtail", "Brook Newt", "Tide", "serpent",
		{ "#287E9C", "#A8E2D8", "#142E47", "#6EE6F0" }, "Dewdrop Pool", 3, 1, "Dewtail the Quiet Pool", 12, 20,
		{ "Dewtail Sprite", "Brookscale Paddler", "Mistfin Coil" }, "Glass-clear fin frills"),
	f(1, "pebblepaw", "Pebblepaw", "Cliff Cub", "Stone", "tortoise",
		{ "#B88652", "#D6C29C", "#3D3229", "#E8B454" }, "Pebble Terrace", 4, 4, "Pebblepaw the Old Wall", 28, 19,
		{ "Pebblepaw Scamp", "Slateback Grazer", "Cragjaw Sentinel" }, "A shell of stacked river stones"),

	-- Region 2: Emerald Valley (14)
	f(2, "thornwick", "Thornwick", "Bramblewing", "Verdant", "wyvern",
		{ "#57CC6A", "#E6F59A", "#20572B", "#9FE07A" }, "Thornwick Thicket", 1, 3, "Thornwick the Bramble King", 26, 22,
		{ "Bramble Hatchling", "Thornwick Prickle", "Emerald Lash" }, "Whip-thin thorn tail"),
	f(2, "petalfin", "Petalfin", "Lily Koi Dragon", "Tide", "leviathan",
		{ "#78F0E1", "#FF9EC4", "#0D3C6E", "#FFF1B8" }, "Lily Cascade", 2, 2, "Petalfin the Cascade Dancer", 20, 21,
		{ "Petalfin Fry", "Lilyglide", "Bloomtail" }, "Petal-fringed whiskers"),
	f(2, "glimmermoth", "Glimmermoth", "Lantern Moth", "Radiance", "beetle",
		{ "#FFF0A6", "#FFC44D", "#8A5D12", "#FFF9DC" }, "Glowfern Glade", 3, 1, "Glimmermoth the Lantern", 10, 24,
		{ "Glowmoth Larva", "Lanternwing", "Dawnveil", "Sunpetal" }, "Antennae that glow at dusk"),
	f(2, "bouldershell", "Bouldershell", "Jade Tortoise", "Stone", "tortoise",
		{ "#57CC6A", "#8C6743", "#2C4A2A", "#D3E7A0" }, "Jade Terraces", 4, 5, "Bouldershell the Terrace Warden", 34, 19,
		{ "Pebbleshell", "Mossback Tortoise", "Jade Bulwark", "Emerald Colossus" }, "Terraced jade shell plates"),

	-- Region 3: Mystic Swamp (16)
	f(3, "mirefang", "Mirefang", "Bog Serpent", "Venom", "serpent",
		{ "#B6F04A", "#4A7C2B", "#2B1636", "#6E9E3A" }, "Mirefang Slough", 1, 3, "Mirefang the Patient", 22, 22,
		{ "Bogfang", "Mire Adder", "Fencoil", "Venomveil" }, "Venom sacs along the throat"),
	f(3, "lanternjaw", "Lanternjaw", "Marsh Angler", "Shadow", "leviathan",
		{ "#6D4BB5", "#B18CFF", "#201432", "#4FC9B0" }, "Lanternreed Bank", 2, 3, "Lanternjaw the Lost Light", 24, 21,
		{ "Glowjaw", "Marshlurker", "Wispwing", "Duskdrifter" }, "A glowing lure above the eyes"),
	f(3, "sablefin", "Sablefin", "Murk Eel", "Tide", "serpent",
		{ "#37B7E8", "#2C4A6E", "#101F33", "#8CF4FF" }, "Sable Channel", 3, 2, "Sablefin the Undercurrent", 18, 23,
		{ "Sablefry", "Murkfin", "Whispercoil", "Abyssfang" }, "Ribbon fins that trail like smoke"),
	f(3, "rotbloom", "Rotbloom", "Fungal Horror", "Verdant", "hydra",
		{ "#8FE07A", "#B18CFF", "#2B1636", "#D8FFB0" }, "Rotbloom Ring", 4, 4, "Rotbloom the Spore Mother", 30, 20,
		{ "Sporeling", "Blightbud", "Fungal Maw", "Witherbloom" }, "Crown of bioluminescent mushrooms"),

	-- Region 4: Deep Jungle (18)
	f(4, "canopystalker", "Canopystalker", "Leaf Panther", "Verdant", "wolf",
		{ "#57CC6A", "#C8F06B", "#1E4D27", "#F0FFC0" }, "Canopy Blind", 1, 2, "Canopystalker the Green Shadow", 18, 25,
		{ "Leafleaper", "Vineclaw", "Canopy Stalker", "Emerald Ambusher" }, "Leaf-blade shoulder quills"),
	f(4, "sunfeather", "Sunfeather", "Quetzal Dragon", "Radiance", "gryphon",
		{ "#FFF0A6", "#57CC6A", "#8A5D12", "#FF9E5C" }, "Sunfeather Spire", 2, 3, "Sunfeather the Morning Herald", 26, 24,
		{ "Sunfletch", "Quetzalin", "Plume Dancer", "Solar Crest" }, "A tail of impossible plumes"),
	f(4, "mudmaw", "Mudmaw", "River Behemoth", "Stone", "tortoise",
		{ "#8C6743", "#D9A25C", "#3A2A1C", "#6F8F4A" }, "Mudmaw Basin", 3, 5, "Mudmaw the Riverbed", 36, 18,
		{ "Mudlet", "Siltjaw", "Riverstone", "Bog Behemoth", "Terra Muncher" }, "A back like a muddy riverbank"),
	f(4, "shadefang", "Shadefang", "Jungle Panther", "Shadow", "wolf",
		{ "#6D4BB5", "#201432", "#B18CFF", "#4FC9B0" }, "Shadefang Ruins", 4, 2, "Shadefang the Unseen", 17, 26,
		{ "Nightkit", "Shadowprowl", "Duskfang", "Umbral Stalker", "Eclipse Maw" }, "Eyes that swallow torchlight"),

	-- Region 5: Ancient Desert (18)
	f(5, "sandscale", "Sandscale", "Dune Wyrm", "Stone", "serpent",
		{ "#D9A25C", "#F2D7A6", "#8C6743", "#FFC24D" }, "Sandscale Dunes", 1, 4, "Sandscale the Sun-Buried", 28, 22,
		{ "Sandlet", "Dunecrest", "Mirage Coil", "Sunbask Wyrm" }, "Scales like sunlit glass"),
	f(5, "scarabwing", "Scarabwing", "Gilded Beetle", "Venom", "beetle",
		{ "#B6F04A", "#FFC44D", "#4A7C2B", "#2B1636" }, "Scarab Crypt", 2, 2, "Scarabwing the Tomb Keeper", 15, 24,
		{ "Grubwing", "Scarab Knight", "Dune Beetle", "Goldshell" }, "A carapace of gilded plates"),
	f(5, "sunpriest", "Sunpriest", "Solar Oracle", "Radiance", "angel",
		{ "#FFF0A6", "#FFC44D", "#8A5D12", "#FFFBE3" }, "Sunpriest Obelisk", 3, 3, "Sunpriest the Noon Choir", 24, 21,
		{ "Sun Initiate", "Sun Disk", "Dawn Choir", "Aurelian", "Sun Sovereign" }, "A halo of carved sun discs"),
	f(5, "mirage", "Mirage", "Glass Dancer", "Crystal", "wyvern",
		{ "#FF86D8", "#8CF4FF", "#6A2D8F", "#FFE7FB" }, "Mirage Mirrorflat", 4, 3, "Mirage the Heat Shimmer", 21, 25,
		{ "Glasswing", "Mirage Dancer", "Prismtail", "Glasswright", "Mirage Empress" }, "Wings that are half rainbow, half heat haze"),

	-- Region 6: Frozen Mountains (20)
	f(6, "frostfang", "Frostfang", "Snow Wolf-Drake", "Frost", "wolf",
		{ "#A9E7FF", "#E8FBFF", "#4D7EC9", "#FFFFFF" }, "Frostfang Den", 1, 3, "Frostfang the White Hunger", 22, 24,
		{ "Snowpup", "Icefang", "Glacier Howl", "Rime Gnaw", "Permafrost Alpha" }, "Breath that hangs like crystals"),
	f(6, "glacia", "Glacia", "Glacier Serpent", "Frost", "serpent",
		{ "#8CF4FF", "#A9E7FF", "#2C4A6E", "#FFFFFF" }, "Glacia Crevasse", 2, 5, "Glacia the Blue Silence", 38, 21,
		{ "Frostling", "Icecoil", "Glacier Serpent", "Aurora Coil", "Crystal Glacier" }, "A spine of blue ice spires"),
	f(6, "snowmane", "Snowmane", "Storm Gryphon", "Gale", "gryphon",
		{ "#E8F7FF", "#9BD8FF", "#3C78A8", "#FFFFFF" }, "Snowmane Eyrie", 3, 3, "Snowmane the Winter Gale", 26, 25,
		{ "Snowchick", "Flurrystorm", "Blizzard Crest", "Winter Gale", "Snowmane" }, "A mane that never stops blowing"),
	f(6, "boreal", "Boreal", "Aurora Stag", "Radiance", "stag",
		{ "#E8FBFF", "#9BFFD9", "#4D7EC9", "#FFE2A3" }, "Boreal Crown", 4, 4, "Boreal the Crown of Winter", 30, 22,
		{ "Fawnlight", "Frost Antlers", "Winter Star", "Aurora Stag", "Boreal Crown" }, "Antlers that branch into aurora light"),

	-- Region 7: Volcanic Lands (20)
	f(7, "cinderpeak", "Cinderpeak", "Ash Wyvern", "Ember", "wyvern",
		{ "#FF7138", "#FFC24D", "#3A1C16", "#FFD98A" }, "Cinderpeak Caldera", 1, 4, "Cinderpeak the Ashen Wing", 31, 25,
		{ "Ashling", "Cinderclaw", "Magma Whelp", "Emberpeak", "Caldera" }, "Wings edged in cooling lava"),
	f(7, "moltenmaw", "Moltenmaw", "Forge Golem", "Ember", "golem",
		{ "#FF7138", "#7C1F16", "#2B1B17", "#FFC24D" }, "Moltenmaw Forge", 2, 5, "Moltenmaw the Forgeheart", 40, 20,
		{ "Slagling", "Lava Fist", "Obsidian Guard", "Magma Maw", "Forgeheart" }, "A chest cavity of living magma"),
	f(7, "sulfurwing", "Sulfurwing", "Ash Bat", "Venom", "beetle",
		{ "#B6F04A", "#FFC44D", "#2B1636", "#6E9E3A" }, "Sulfur Vents", 3, 1, "Sulfurwing the Fume Choir", 11, 27,
		{ "Fumelet", "Acidwing", "Sulfur Bat", "Brimstone", "Plaguevent" }, "Wings that vent acid steam"),
	f(7, "obsidian", "Obsidian", "Glass Shard Drake", "Shadow", "drake",
		{ "#6D4BB5", "#201432", "#0C0914", "#B18CFF" }, "Obsidian Mirror", 4, 3, "Obsidian the Black Mirror", 27, 24,
		{ "Smoke Shard", "Obsidian Shade", "Shardwing", "Volcanic Nightmare", "Obsidian Sovereign" }, "A hide of razor obsidian facets"),

	-- Region 8: Abyssal Coast (20)
	f(8, "tidecaller", "Tidecaller", "Coast Leviathan", "Tide", "leviathan",
		{ "#37B7E8", "#78F0E1", "#0D3C6E", "#B6F4FF" }, "Tidecaller Shelf", 1, 6, "Tidecaller the Deep Bell", 54, 21,
		{ "Brinelet", "Wavecrest", "Tidal Serpent", "Abyss Wave", "Leviathan" }, "A tail that rings like a drowned bell"),
	f(8, "stormgull", "Stormgull", "Squall Gryphon", "Storm", "gryphon",
		{ "#8B7BFF", "#E8F7FF", "#2B1C63", "#F4E455" }, "Stormgull Bluff", 2, 2, "Stormgull the Squall", 19, 26,
		{ "Windfletch", "Thunder Gull", "Squallwing", "Tempest Beak", "Maelstrom" }, "Feathers that crackle before rain"),
	f(8, "coralback", "Coralback", "Pearl Tortoise", "Crystal", "tortoise",
		{ "#FF86D8", "#8CF4FF", "#6A2D8F", "#FFF1E8" }, "Coralback Reef", 3, 4, "Coralback the Pearl Garden", 32, 19,
		{ "Coral Sprite", "Reefback", "Pearlhide", "Coral Guardian", "Prism Reef" }, "A living reef growing on its shell"),
	f(8, "deepfin", "Deepfin", "Trench Angler", "Shadow", "leviathan",
		{ "#6D4BB5", "#201432", "#080B18", "#38EFD2" }, "Deepfin Trench", 4, 4, "Deepfin the Lightless", 34, 23,
		{ "Glowfin", "Trench Angler", "Abyssal Lure", "Midnight Fin", "Void Trench" }, "A lure that mimics a drowning star"),

	-- Region 9: Prehistoric Valley (22)
	f(9, "raptorclaw", "Raptorclaw", "Sickle Raptor", "Verdant", "wolf",
		{ "#57CC6A", "#C8F06B", "#2B1636", "#F2D7A6" }, "Raptorclaw Basin", 1, 3, "Raptorclaw the Pack Mother", 24, 27,
		{ "Raptor Hatchling", "Sickleclaw", "Packrunner", "Frillback", "Apex Raptor" }, "A sickle claw the size of a sail"),
	f(9, "bonespike", "Bonespike", "Bone Tyrant", "Stone", "drake",
		{ "#F2D7A6", "#8C6743", "#3A2A1C", "#D9A25C" }, "Bonespike Graveyard", 2, 5, "Bonespike the Bone King", 42, 22,
		{ "Fossilwing", "Ribgnasher", "Spineback", "Bone Knight", "Tar Pit Horror" }, "Armor grown from fossil bone"),
	f(9, "amberhide", "Amberhide", "Amber Drake", "Radiance", "drake",
		{ "#FFC44D", "#FFB13D", "#8A5D12", "#FFF0A6" }, "Amberhide Grove", 3, 3, "Amberhide the Golden Sleep", 26, 24,
		{ "Amberling", "Sapfang", "Honeywing", "Sun Amber", "Amber Monarch" }, "Wings suspended in golden amber"),
	f(9, "meteorfang", "Meteorfang", "Crater Wyvern", "Ember", "wyvern",
		{ "#FF7138", "#FFC24D", "#2B1B17", "#F2D7A6" }, "Meteorfang Crater", 4, 4, "Meteorfang the Falling Star", 33, 26,
		{ "Impact Pup", "Ashen Tooth", "Craterjaw", "Comet Tail", "Meteor Tyrant" }, "A tail that burns with re-entry fire"),

	-- Region 10: Titan Mountains (22)
	f(10, "stoneheart", "Stoneheart", "Mountain Colossus", "Stone", "golem",
		{ "#D9A25C", "#8C6743", "#4E3A2A", "#F2D7A6" }, "Stoneheart Pass", 1, 6, "Stoneheart the Mountain's Memory", 58, 19,
		{ "Pebblekin", "Cliff Walker", "Granite Fist", "Mountainback", "Stoneheart" }, "A heartbeat like a rockslide"),
	f(10, "cloudwing", "Cloudwing", "Cloud Roc", "Gale", "gryphon",
		{ "#E8F7FF", "#9BD8FF", "#3C78A8", "#FFFFFF" }, "Cloudwing Roost", 2, 5, "Cloudwing the White Horizon", 46, 27,
		{ "Nestling", "Cloudglide", "Stormcrest", "Skybreaker", "Roc Sovereign" }, "Wings wide enough to shade a valley"),
	f(10, "goldvein", "Goldvein", "Ore Drake", "Radiance", "drake",
		{ "#FFC44D", "#D9A25C", "#8A5D12", "#FFFBE3" }, "Goldvein Mine", 3, 4, "Goldvein the Deep Seam", 37, 23,
		{ "Fleckling", "Gilded Claw", "Orehide", "Goldenscale", "Aurum Titan", "Crown of Peaks" }, "Veins of true gold beneath the scales"),
	f(10, "rimeshard", "Rimeshard", "Permafrost Wyrm", "Frost", "serpent",
		{ "#A9E7FF", "#E8FBFF", "#2C4A6E", "#8CF4FF" }, "Rimeshard Glacier", 4, 5, "Rimeshard the Eternal Winter", 49, 22,
		{ "Icecub", "Frostbite", "Glacier Fang", "Permafrost", "Rime Titan", "Eternal Winter" }, "A body that remembers the last ice age"),

	-- Region 11: Thunder Peaks (22)
	f(11, "voltfang", "Voltfang", "Storm Wolf", "Storm", "wolf",
		{ "#8B7BFF", "#F4E455", "#2B1C63", "#9BD8FF" }, "Voltfang Ridge", 1, 3, "Voltfang the Thunder Runner", 25, 28,
		{ "Sparkpup", "Staticfang", "Thunderclaw", "Voltwing", "Stormfang" }, "Fur that stands up before every strike"),
	f(11, "skyshear", "Skyshear", "Wind Blade Gryphon", "Gale", "gryphon",
		{ "#9BD8FF", "#E8F7FF", "#3C78A8", "#F4E455" }, "Skyshear Needle", 2, 4, "Skyshear the Cutting Wind", 34, 28,
		{ "Breezeling", "Windblade", "Skyscythe", "Gale Force", "Cloudcutter" }, "Wingtips that whistle like blades"),
	f(11, "prismwing", "Prismwing", "Spectrum Drake", "Crystal", "wyvern",
		{ "#FF86D8", "#8CF4FF", "#6A2D8F", "#FFF0A6" }, "Prismwing Mirror", 3, 2, "Prismwing the Seven Lights", 20, 26,
		{ "Glassfletch", "Spectrum", "Prismdance", "Glimmerwing", "Prism Sovereign", "Rainbow Storm" }, "Wings that split light into ribbons"),
	f(11, "nightbolt", "Nightbolt", "Eclipse Hunter", "Shadow", "wyvern",
		{ "#6D4BB5", "#201432", "#080B18", "#F4E455" }, "Nightbolt Roost", 4, 4, "Nightbolt the Black Lightning", 31, 27,
		{ "Dusklet", "Shadowspark", "Umbrabolt", "Voidwing", "Nightbolt", "Eclipse Thunder" }, "Wings that leave a trail of static"),

	-- Region 12: Crystal Kingdom (24)
	f(12, "geodeheart", "Geodeheart", "Crystal Guardian", "Crystal", "golem",
		{ "#FF86D8", "#8CF4FF", "#6A2D8F", "#FFF1E8" }, "Geodeheart Vault", 1, 5, "Geodeheart the Facet Crown", 44, 22,
		{ "Shardlet", "Crystalback", "Geode Knight", "Prismclaw", "Facet Guardian" }, "A chest of living geode"),
	f(12, "opaline", "Opaline", "Opal Seraph", "Radiance", "angel",
		{ "#FFF1E8", "#8CF4FF", "#6A2D8F", "#FF86D8" }, "Opaline Terrace", 2, 3, "Opaline the Aurora Veil", 27, 25,
		{ "Dewdrop", "Opalwing", "Iridescent", "Lightprism", "Opal Sovereign" }, "Feathers that shift color with every step"),
	f(12, "amethyst", "Amethyst", "Violet Shade", "Shadow", "serpent",
		{ "#B18CFF", "#6D4BB5", "#201432", "#FF86D8" }, "Amethyst Hollow", 3, 4, "Amethyst the Violet Echo", 33, 24,
		{ "Violetling", "Amethyst Claw", "Shadefacet", "Crystal Shade", "Violet Crown", "Umbral Geode" }, "Crystals that drink light"),
	f(12, "quartzwing", "Quartzwing", "Clearwing Drake", "Gale", "wyvern",
		{ "#8CF4FF", "#E8FBFF", "#3C78A8", "#FF86D8" }, "Quartzwing Spires", 4, 3, "Quartzwing the Clear Sky", 28, 27,
		{ "Quartz Hatchling", "Quartz Glider", "Clearwing", "Crystal Gale", "Prism Gale", "Shatterstorm" }, "Transparent wings like cut glass"),

	-- Region 13: Ancient Dragon Empire (24)
	f(13, "aurelian", "Aurelian", "Imperial Sun Dragon", "Radiance", "angel",
		{ "#FFC44D", "#FFF0A6", "#8A5D12", "#FF7138" }, "Aurelian Throne", 1, 5, "Aurelian the Sun Throne", 48, 24,
		{ "Gold Whelp", "Laurelwing", "Imperial Guard", "Solar Throne", "Aurelian Emperor", "Radiant Dynasty" }, "A laurel crown of molten gold"),
	f(13, "crimson", "Crimson", "Legion Drake", "Ember", "drake",
		{ "#FF4E4E", "#FFC24D", "#7C1F16", "#2B1B17" }, "Crimson Barracks", 2, 4, "Crimson the Unbroken Line", 36, 26,
		{ "Crimson Hatchling", "Legionnaire", "Crimson General", "Bloodscale", "Imperial Flame", "Crimson Emperor" }, "Battle scars that glow like coals"),
	f(13, "ivory", "Ivory", "Marble Sentinel", "Stone", "golem",
		{ "#FFF1E8", "#D9A25C", "#8C6743", "#3A2A1C" }, "Ivory Colonnade", 3, 6, "Ivory the Marble Vigil", 58, 20,
		{ "Ivory Cub", "Marble Guard", "Sentinel Prime", "Pale Colossus", "Ivory Throne", "Eternal Sentinel" }, "A body carved like a temple"),
	f(13, "regalia", "Regalia", "Jewel Crown", "Crystal", "serpent",
		{ "#FF86D8", "#FFC44D", "#6A2D8F", "#8CF4FF" }, "Regalia Treasury", 4, 3, "Regalia the Crown Keeper", 29, 25,
		{ "Crownling", "Scepterwing", "Jewel Crest", "Regal Gem", "Regalia Dragon", "Imperial Crown" }, "A living crown of cut jewels"),

	-- Region 14: Shadow Realm (24)
	f(14, "umbrafang", "Umbrafang", "Void Hound", "Shadow", "wolf",
		{ "#6D4BB5", "#201432", "#B18CFF", "#080B18" }, "Umbrafang Gate", 1, 3, "Umbrafang the Threshold", 26, 28,
		{ "Shade Pup", "Nightfang", "Void Stalker", "Voidjaw", "Eclipse Hound", "Umbra Alpha" }, "A shadow that bites before it arrives"),
	f(14, "wraithwing", "Wraithwing", "Specter Drake", "Shadow", "wyvern",
		{ "#B18CFF", "#6D4BB5", "#201432", "#38EFD2" }, "Wraithwing Chapel", 2, 4, "Wraithwing the Hollow Choir", 37, 26,
		{ "Wispling", "Phantom Wing", "Spectral Claw", "Wraith Drake", "Ghostfire", "Nightmare Wing" }, "Wings with nothing inside them"),
	f(14, "duskveil", "Duskveil", "Twilight Seraph", "Cosmos", "angel",
		{ "#A98BFF", "#FF9EE8", "#15133F", "#FFF0A6" }, "Duskveil Observatory", 3, 4, "Duskveil the Last Light", 35, 24,
		{ "Duskling", "Veilwing", "Twilight Coil", "Shadowveil", "Eventide", "Dusk Seraph" }, "A veil of captured twilight"),
	f(14, "nethermaw", "Nethermaw", "Void Devourer", "Venom", "hydra",
		{ "#B6F04A", "#6D4BB5", "#2B1636", "#080B18" }, "Nethermaw Pit", 4, 6, "Nethermaw the Endless Hunger", 55, 22,
		{ "Netherling", "Gloomfang", "Abyss Maw", "Venom Shade", "Nether Hydra", "Void Devourer" }, "Too many heads, all smiling"),

	-- Region 15: Celestial Highlands (24)
	f(15, "astraeus", "Astraeus", "Star Serpent", "Cosmos", "serpent",
		{ "#A98BFF", "#FF9EE8", "#15133F", "#FFF0A6" }, "Astraeus Observatory", 1, 5, "Astraeus the Star Cartographer", 46, 26,
		{ "Starling", "Cometwing", "Astra Scout", "Nova Drake", "Galaxy Serpent", "Astraeus Prime" }, "Scales that hold tiny constellations"),
	f(15, "luminarch", "Luminarch", "Dawn Sovereign", "Radiance", "angel",
		{ "#FFF0A6", "#FFC44D", "#8A5D12", "#FFFBE3" }, "Luminarch Sanctum", 2, 4, "Luminarch the Eternal Dawn", 39, 25,
		{ "Dawnling", "Lightwing", "Solar Herald", "Radiance", "Luminarch", "Eternal Dawn" }, "A corona of soft, endless dawn"),
	f(15, "celestine", "Celestine", "Astral Coil", "Cosmos", "leviathan",
		{ "#8CF4FF", "#A98BFF", "#15133F", "#FFF1E8" }, "Celestine Tidepool", 3, 5, "Celestine the Sky Current", 47, 23,
		{ "Sparkling", "Skyfin", "Astral Coil", "Starweaver", "Celestine", "Cosmic Crown" }, "Fins that trail stardust through air"),
	f(15, "eclipsar", "Eclipsar", "Eclipse Storm", "Storm", "wyvern",
		{ "#8B7BFF", "#F4E455", "#15133F", "#201432" }, "Eclipsar Peak", 4, 4, "Eclipsar the Crowned Eclipse", 41, 27,
		{ "Stormlet", "Darkbolt", "Eclipsewing", "Thunder Eclipse", "Eclipsar", "Storm Sovereign" }, "Wings that carry a personal eclipse"),
}

Families.Divine = {
	f(0, "aetherion", "Aetherion", "Six-Winged Celestial Lion", "Radiance", "angel",
		{ "#FFF3C9", "#FFC44D", "#8A5D12", "#FFFBE3" }, "The Ivory Throne", 1, 6, "Aetherion, the First Light", 62, 29,
		{ "Aetherion" }, "Three pairs of wings and a crown of golden flame", true),
	f(0, "nyxara", "Nyxara", "Void Serpent of Crescent Fins", "Shadow", "serpent",
		{ "#6D4BB5", "#201432", "#B18CFF", "#38EFD2" }, "The Hollow Between Stars", 2, 5, "Nyxara, the Quiet Dark", 58, 30,
		{ "Nyxara" }, "Crescent fins that cut the light", true),
	f(0, "verdanthea", "Verdanthea", "Many-Antlered Forest Guardian", "Verdant", "stag",
		{ "#57CC6A", "#C8F06B", "#25602F", "#FF86B8" }, "The First Grove", 3, 6, "Verdanthea, the Root of Worlds", 64, 28,
		{ "Verdanthea" }, "Antlers that blossom with an entire forest", true),
	f(0, "pyraxis", "Pyraxis", "Obsidian-Ember Armored Dragon", "Ember", "golem",
		{ "#FF7138", "#FFC24D", "#2B1B17", "#7C1F16" }, "The First Forge", 4, 6, "Pyraxis, the World Forge", 68, 27,
		{ "Pyraxis" }, "Armor of obsidian split by rivers of magma", true),
}

Families.ById = {}
for _, family in Families.List do
	Families.ById[family.id] = family
end
for _, family in Families.Divine do
	Families.ById[family.id] = family
end

function Families.get(id: string): Family
	local fam = Families.ById[id]
	if not fam then error("Unknown family: " .. tostring(id)) end
	return fam
end

function Families.forRegion(regionId: number): { Family }
	local out = {}
	for _, family in Families.List do
		if family.regionId == regionId then table.insert(out, family) end
	end
	return out
end

-- Basic structural checks that must hold before any content is generated.
local counts = {}
for _, family in Families.List do
	counts[family.regionId] = (counts[family.regionId] or 0) + #family.species
	assert(#family.species >= 3 and #family.species <= 6, "Family " .. family.id .. " must have 3-6 species")
end
for regionId = 1, 15 do
	assert(counts[regionId] == SPECIES_BY_REGION[regionId], string.format("Region %d species count %s ~= %d", regionId, tostring(counts[regionId]), SPECIES_BY_REGION[regionId]))
end
assert(#Families.List == 60, "Expected 60 ordinary guardian families, got " .. #Families.List)
assert(#Families.Divine == 4, "Expected 4 Divine families")

return Families
