--!strict
-- Deterministic 300-species registry. Each entry is generated from its guardian
-- family plus a separate rarity curve and an independent size curve, so rarity
-- never dictates anatomy or scale. The same registry is built on server/client.

local Families = require(script.Parent.Families)
local Rarities = require(script.Parent.Rarities)
local Elements = require(script.Parent.Elements)
local Sizes = require(script.Parent.Sizes)
local Regions = require(script.Parent.Regions)
local Util = require(script.Parent.Util)

local Species = {}

export type SpeciesEntry = {
	id: string,
	globalIndex: number,
	familyId: string,
	familyName: string,
	regionId: number,
	name: string,
	element: string,
	body: string,
	rarity: string,
	sizeClass: string,
	height: number,
	eggHeight: number,
	hatchSeconds: number,
	weight: number,
	colors: { primary: Color3, secondary: Color3, deep: Color3, accent: Color3 },
	pattern: string,
	ornament: string,
	features: { string },
	abilityId: string,
	abilityName: string,
	abilityPower: number,
	hp: number,
	atk: number,
	speed: number,
	incomePerMinute: number,
	sellValue: number,
	description: string,
	guardianName: string,
	guardianSize: number,
	guardianSpeed: number,
	divine: boolean,
}

local PATTERNS = {
	"scale", "chevron", "stripe", "rosette", "speckle", "rune", "web", "sunburst", "mottle", "band", "crackle", "constellation",
}
local ORNAMENTS = {
	"none", "horns", "crystals", "spines", "feathers", "frill", "lantern", "halo", "bloom", "chains",
}

local RARITY_CURVES: { [number]: { string } } = {
	[1] = { "Common", "Uncommon", "Rare", "Rare", "Epic", "Legendary" },
	[2] = { "Common", "Uncommon", "Rare", "Rare", "Epic", "Legendary" },
	[3] = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical" },
	[4] = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical" },
	[5] = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical" },
	[6] = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical" },
	[7] = { "Uncommon", "Rare", "Rare", "Epic", "Legendary", "Mythical" },
	[8] = { "Uncommon", "Rare", "Rare", "Epic", "Legendary", "Mythical" },
	[9] = { "Uncommon", "Rare", "Epic", "Epic", "Legendary", "Mythical" },
	[10] = { "Uncommon", "Rare", "Epic", "Epic", "Legendary", "Mythical" },
	[11] = { "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Mythical" },
	[12] = { "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Mythical" },
	[13] = { "Rare", "Epic", "Epic", "Legendary", "Mythical", "Elemental" },
	[14] = { "Rare", "Epic", "Epic", "Legendary", "Mythical", "Elemental" },
	[15] = { "Rare", "Epic", "Epic", "Legendary", "Mythical", "Elemental" },
}

local regionRarityTotals: { [string]: number } = {}

local function shiftColor(hex: string, i: number, familyIndex: number): Color3
	local c = Util.hexToColor(hex)
	local h, s, v = Color3.toHSV(c)
	h = (h + ((i * 0.037 + familyIndex * 0.011) % 0.11) - 0.055) % 1
	s = math.clamp(s + ((i % 3) - 1) * 0.035, 0.18, 0.96)
	v = math.clamp(v + ((i % 2) * 0.035), 0.25, 1)
	return Color3.fromHSV(h, s, v)
end

local function extraFeature(body: string, element: string, i: number): string
	local byBody: { [string]: { string } } = {
		drake = { "A broad, shield-like chest", "A tail that ends in a stone club", "A low, prowling gait" },
		wyvern = { "Wings that double as forelegs", "A whip-thin tail with a blade tip", "A neck that folds like a spring" },
		serpent = { "A ribbon body that never quite touches the ground", "A hood of overlapping scales", "A jaw that unhinges" },
		leviathan = { "A tail that moves like a tide", "Fins that glow from within", "A song that carries through water and air" },
		gryphon = { "Forelegs built for perching", "A beak hidden behind a dragon's smile", "Flight feathers longer than a sail" },
		stag = { "Antlers that branch with every season", "Hooves that ring like bells", "A mane of living blossoms" },
		tortoise = { "A shell that is also a small landscape", "A slow, deliberate turn of the head", "A beak with a surprising bite" },
		beetle = { "An iridescent carapace", "A second pair of wings folded beneath the first", "Antennae that taste the air" },
		wolf = { "Shoulder quills that rise before a pounce", "A pack-scent that lingers", "Paws that leave no sound" },
		hydra = { "More heads than the stories agree on", "A chorus of voices that never sync", "Regrowing crests in different colors" },
		golem = { "Joints of floating stone", "A core that glows through the cracks", "A body that reassembles when broken" },
		angel = { "A halo not made of light but of memory", "Wings that fold into a cloak", "A voice that arrives before the mouth moves" },
	}
	local byElement: { [string]: string } = {
		Ember = "Smoke curls from its nostrils even in sleep.",
		Tide = "Its scales hold the memory of rain.",
		Verdant = "Small blossoms open along its spine.",
		Stone = "Dust never settles on its hide.",
		Gale = "Its breath carries the smell of high places.",
		Frost = "Frost blooms in the shape of its footsteps.",
		Storm = "The air hums before it moves.",
		Shadow = "Its shadow lags a half-second behind.",
		Radiance = "It casts light without a visible source.",
		Crystal = "Its edges catch colors that are not in the room.",
		Venom = "Where it steps, the ground remembers to be careful.",
		Cosmos = "Tiny stars drift in the hollows of its scales.",
	}
	local list = byBody[body] or { "A silhouette unlike any other" }
	local pick = list[((i - 1) % #list) + 1]
	return pick .. " " .. (byElement[element] or "")
end

local globalIndex = 0
local familyIndex = 0

for _, family in Families.List do
	familyIndex += 1
	local region = Regions.get(family.regionId)
	local curve = RARITY_CURVES[family.regionId]
	local familySpecies = {}
	local seenSizes = {}

	for i = 1, #family.species do
		globalIndex += 1
		local speciesName = family.species[i]
		local rarityId = curve[math.min(i, #curve)]
		local rarity = Rarities.get(rarityId)
		regionRarityTotals[rarityId] = (regionRarityTotals[rarityId] or 0) + 1

		local rand = Util.rng(family.id .. ":" .. i)
		local sizeOrder = math.clamp(family.sizeBias + ((i - 1) % 3) - 1 + ((familyIndex + family.regionId) % 2), 1, 6)
		-- Avoid a family collapsing into one size while preserving independence
		-- from rarity.
		if seenSizes[sizeOrder] and #family.species > 2 then
			sizeOrder = (sizeOrder % 6) + 1
		end
		seenSizes[sizeOrder] = true
		local size = Sizes.List[sizeOrder]
		local height = Sizes.heightFor(size.id, 0.3 + rand() * 0.66)
		local eggHeight = Sizes.eggHeightFor(size.id, 0.28 + rand() * 0.68)

		local primary = shiftColor(family.palette[1], i, familyIndex)
		local secondary = shiftColor(family.palette[2], i + 2, familyIndex)
		local deep = shiftColor(family.palette[3], i + 4, familyIndex)
		local accent = shiftColor(family.palette[4] or family.palette[2], i + 1, familyIndex)

		local element = Elements.get(family.element)
		local pattern = PATTERNS[((familyIndex * 3 + i * 5) % #PATTERNS) + 1]
		local ornament = ORNAMENTS[((familyIndex * 2 + i * 3) % #ORNAMENTS) + 1]

		local hp = math.floor(size.combatHp * rarity.combatMultiplier)
		local atk = math.floor(size.combatAtk * rarity.combatMultiplier)
		local speedStat = size.combatSpeed + rarity.tier * 0.35

		local abilityPower = element.ability.power * (0.85 + rarity.tier * 0.045)

		local entry: SpeciesEntry = {
			id = family.id .. "_" .. i,
			globalIndex = globalIndex,
			familyId = family.id,
			familyName = family.name,
			regionId = family.regionId,
			name = speciesName,
			element = family.element,
			body = family.body,
			rarity = rarityId,
			sizeClass = size.id,
			height = math.floor(height * 10 + 0.5) / 10,
			eggHeight = math.floor(eggHeight * 10 + 0.5) / 10,
			hatchSeconds = size.hatchSeconds,
			weight = size.weight,
			colors = { primary = primary, secondary = secondary, deep = deep, accent = accent },
			pattern = pattern,
			ornament = ornament,
			features = { family.feature, extraFeature(family.body, family.element, i) },
			abilityId = element.ability.id,
			abilityName = element.ability.name,
			abilityPower = math.floor(abilityPower * 100 + 0.5) / 100,
			hp = hp,
			atk = atk,
			speed = math.floor(speedStat * 10 + 0.5) / 10,
			incomePerMinute = math.floor(rarity.incomePerMinute * (1 + (size.order - 1) * 0.025) * 10 + 0.5) / 10,
			sellValue = math.floor(rarity.sellDragon * size.sellMultiplier),
			description = string.format("A %s %s %s from %s. %s", string.lower(size.name), string.lower(rarity.name), string.lower(family.title), region.name, extraFeature(family.body, family.element, i)),
			guardianName = family.guardianName,
			guardianSize = family.guardianSize,
			guardianSpeed = family.guardianSpeed,
			divine = false,
		}
		table.insert(familySpecies, entry)
	end

	Species.ByFamily = Species.ByFamily or {}
	Species.ByFamily[family.id] = familySpecies
end

for _, family in Families.Divine do
	familyIndex += 1
	globalIndex += 1
	local rarity = Rarities.get("Divine")
	regionRarityTotals["Divine"] = (regionRarityTotals["Divine"] or 0) + 1
	local rand = Util.rng(family.id .. ":divine")
	local size = Sizes.get(family.sizeBias >= 6 and "Colossal" or "Titan")
	local height = size.maxHeight * (0.82 + rand() * 0.12)
	local eggHeight = size.eggMax * 0.95
	local element = Elements.get(family.element)
	local entry: SpeciesEntry = {
		id = family.id .. "_1",
		globalIndex = globalIndex,
		familyId = family.id,
		familyName = family.name,
		regionId = 0,
		name = family.species[1],
		element = family.element,
		body = family.body,
		rarity = "Divine",
		sizeClass = size.id,
		height = math.floor(height * 10 + 0.5) / 10,
		eggHeight = math.floor(eggHeight * 10 + 0.5) / 10,
		hatchSeconds = size.hatchSeconds,
		weight = size.weight,
		colors = {
			primary = Util.hexToColor(family.palette[1]),
			secondary = Util.hexToColor(family.palette[2]),
			deep = Util.hexToColor(family.palette[3]),
			accent = Util.hexToColor(family.palette[4]),
		},
		pattern = PATTERNS[(family.slot * 3) % #PATTERNS + 1],
		ornament = ORNAMENTS[(family.slot * 2) % #ORNAMENTS + 1],
		features = { family.feature, "Its presence bends the light around it." },
		abilityId = element.ability.id,
		abilityName = family.name .. "'s " .. element.ability.name,
		abilityPower = element.ability.power * 1.5,
		hp = math.floor(size.combatHp * rarity.combatMultiplier),
		atk = math.floor(size.combatAtk * rarity.combatMultiplier),
		speed = size.combatSpeed + 3,
		incomePerMinute = rarity.incomePerMinute,
		sellValue = 0,
		description = family.feature .. ". One of the four Divine guardians of the secret realm.",
		guardianName = family.guardianName,
		guardianSize = family.guardianSize,
		guardianSpeed = family.guardianSpeed,
		divine = true,
	}
	Species.ByFamily[family.id] = { entry }
end

-- Indexing ------------------------------------------------------------------
Species.ById = {}
Species.List = {}
Species.ByRegion = {}
Species.ByRarity = {}
local namesSeen: { [string]: boolean } = {}

for _, family in Families.List do
	for _, entry in Species.ByFamily[family.id] do
		assert(not namesSeen[entry.name], "Duplicate species name: " .. entry.name)
		namesSeen[entry.name] = true
		assert(not Species.ById[entry.id], "Duplicate species id: " .. entry.id)
		Species.ById[entry.id] = entry
		table.insert(Species.List, entry)
		Species.ByRegion[entry.regionId] = Species.ByRegion[entry.regionId] or {}
		table.insert(Species.ByRegion[entry.regionId], entry)
		Species.ByRarity[entry.rarity] = Species.ByRarity[entry.rarity] or {}
		table.insert(Species.ByRarity[entry.rarity], entry)
	end
end
for _, family in Families.Divine do
	local entry = Species.ByFamily[family.id][1]
	assert(not namesSeen[entry.name], "Duplicate species name: " .. entry.name)
	namesSeen[entry.name] = true
	Species.ById[entry.id] = entry
	table.insert(Species.List, entry)
	Species.ByRarity[entry.rarity] = Species.ByRarity[entry.rarity] or {}
	table.insert(Species.ByRarity[entry.rarity], entry)
end

-- Validation ----------------------------------------------------------------
assert(#Species.List == 300, "Species registry must contain 300 entries, got " .. #Species.List)
for regionId = 1, 15 do
	local list = Species.ByRegion[regionId] or {}
	local expected = Families.SpeciesByRegion[regionId]
	assert(#list == expected, string.format("Region %d registry count %d ~= %d", regionId, #list, expected))
end
assert(#Species.ByRarity["Divine"] == 4, "Expected 4 Divine species")
assert(#Families.List == 60, "Expected 60 ordinary guardian families")

function Species.get(id: string): SpeciesEntry
	local entry = Species.ById[id]
	if not entry then error("Unknown species: " .. tostring(id)) end
	return entry
end

function Species.forFamily(familyId: string): { SpeciesEntry }
	return Species.ByFamily[familyId] or {}
end

function Species.randomForFamily(familyId: string, rand: () -> number, luckMultiplier: number?): SpeciesEntry
	local list = Species.forFamily(familyId)
	assert(#list > 0, "No species for family " .. familyId)
	local mult = (type(luckMultiplier) == "number" and luckMultiplier > 1) and luckMultiplier or 1
	local entries = {}
	for _, entry in list do
		local rarity = Rarities.get(entry.rarity)
		local weight = math.max(1, 46 / (rarity.tier ^ 1.6))
		if mult > 1 and (entry.rarity == "Rare" or entry.rarity == "Mythical") then
			weight *= mult
		end
		table.insert(entries, { value = entry, weight = weight })
	end
	return Util.weighted(rand, entries) or list[1]
end

function Species.stats(): { [string]: any }
	return {
		total = #Species.List,
		ordinary = #Species.List - 4,
		divine = 4,
		rarities = regionRarityTotals,
		families = #Families.List,
		regions = 15,
	}
end

return Species
