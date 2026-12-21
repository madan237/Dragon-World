--!strict
-- Egg appearance and inventory helpers. 300 species produce 300 identifiable
-- egg designs through shape, pattern, ornament, color and material variation.

local Species = require(script.Parent.Species)
local Rarities = require(script.Parent.Rarities)
local Sizes = require(script.Parent.Sizes)
local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)

local Eggs = {}

export type EggDesign = {
	speciesId: string,
	height: number,
	width: number,
	depth: number,
	shape: string,
	pattern: string,
	ornament: string,
	shellMaterial: string,
	shellColor: Color3,
	bandColor: Color3,
	accentColor: Color3,
	deepColor: Color3,
	glow: number,
	bandCount: number,
	spotCount: number,
	description: string,
}

export type EggItem = {
	uid: string,
	speciesId: string,
	familyId: string,
	rarity: string,
	sizeClass: string,
	obtainedAt: number,
	incubating: boolean,
	readyAt: number,
	incubatedAt: number?,
	source: string,
	mutation: string?,
	hatched: boolean?,
}

local SHAPES = {
	"Round", "Teardrop", "Pointed", "Faceted", "Scaled", "Crystal", "Spiked", "Banded", "Speckled", "Rune", "Segmented", "Blossom",
}
local SHELL_MATERIALS = {
	"SmoothPlastic", "Marble", "Granite", "Limestone", "Slate", "Glass", "SmoothPlastic", "Marble",
}
local ORNAMENT_LABEL = {
	none = "smooth shell",
	horns = "curled shell horns",
	crystals = "crystal outcrops",
	spines = "ridge spines",
	feathers = "feather flutes",
	frill = "layered frill",
	lantern = "glowing lantern runes",
	halo = "a floating halo band",
	bloom = "shell blossoms",
	chains = "ornamental chains",
}

function Eggs.design(speciesId: string): EggDesign
	local sp = Species.get(speciesId)
	local variant = (sp.globalIndex * 7 + sp.globalIndex % 5) % #SHAPES + 1
	local shape = SHAPES[variant]
	local bodyFactor = 0.66 + (sp.globalIndex % 7) * 0.018
	local height = sp.eggHeight
	return {
		speciesId = sp.id,
		height = height,
		width = height * bodyFactor,
		depth = height * (bodyFactor * 0.94),
		shape = shape,
		pattern = sp.pattern,
		ornament = sp.ornament,
		shellMaterial = SHELL_MATERIALS[(sp.globalIndex * 3) % #SHELL_MATERIALS + 1],
		shellColor = sp.colors.primary,
		bandColor = sp.colors.secondary,
		accentColor = sp.colors.accent,
		deepColor = sp.colors.deep,
		glow = Rarities.get(sp.rarity).tier / 8,
		bandCount = 1 + (sp.globalIndex % 4),
		spotCount = 3 + (sp.globalIndex % 9),
		description = string.format("%s %s egg · %s · %s · %s", sp.rarity, shape, sp.pattern, ORNAMENT_LABEL[sp.ornament] or sp.ornament, sp.sizeClass),
	}
end

function Eggs.new(speciesId: string, source: string, guardianId: string?): EggItem
	local sp = Species.get(speciesId)
	return {
		uid = Util.uid("egg"),
		speciesId = sp.id,
		familyId = sp.familyId,
		rarity = sp.rarity,
		sizeClass = sp.sizeClass,
		obtainedAt = os.time(),
		incubating = false,
		readyAt = 0,
		source = source,
		mutation = nil,
		hatched = false,
		_guardianId = guardianId,
	} :: any
end

function Eggs.hatchSeconds(egg: EggItem): number
	return Sizes.get(egg.sizeClass).hatchSeconds
end

function Eggs.hatchReadyAt(egg: EggItem): number
	if not egg.incubating then return 0 end
	return egg.readyAt
end

function Eggs.isReady(egg: EggItem, now: number): boolean
	return egg.incubating and not egg.hatched and now >= egg.readyAt
end

function Eggs.startIncubation(egg: EggItem, now: number, overrideSeconds: number?): boolean
	if egg.incubating or egg.hatched then return false end
	local size = Sizes.get(egg.sizeClass)
	local duration = (type(overrideSeconds) == "number" and overrideSeconds > 0) and overrideSeconds or size.hatchSeconds
	egg.incubating = true
	egg.incubatedAt = now
	egg.readyAt = now + duration
	return true
end

function Eggs.speedUpCost(egg: EggItem, now: number): number
	if not egg.incubating or egg.hatched then return 0 end
	local remaining = math.max(0, egg.readyAt - now)
	return math.max(Config.HATCH_BOOST_MIN, math.ceil(remaining * Config.HATCH_BOOST_COST_PER_SECOND))
end

export type MutationTier = {
	name: string,
	multiplier: number,
	colorHex: string,
	outlineHex: string,
	particleHex: string,
	label: string,
}

export type MutationRollContext = {
	chance: number?,
	primaryMutation: string?,
}

function Eggs.mutationInfo(mutation: string?): MutationTier?
	if type(mutation) ~= "string" then return nil end
	return Config.MUTATION_TIERS and Config.MUTATION_TIERS[mutation] or nil
end

function Eggs.rollMutation(rand: () -> number, context: MutationRollContext?): string?
	local chance = (context and context.chance) or Config.MUTATION_CHANCE
	if rand() >= chance then
		return nil
	end
	local roll = rand()
	local primary = context and context.primaryMutation or nil
	if primary == "Volcanic" then
		if roll < 0.65 then return "Volcanic" end
		if roll < 0.90 then return "Frost" end
		return "Void"
	elseif primary == "Frost" then
		if roll < 0.65 then return "Frost" end
		if roll < 0.90 then return "Volcanic" end
		return "Void"
	elseif primary == "Void" then
		if roll < 0.50 then return "Void" end
		if roll < 0.75 then return "Volcanic" end
		return "Frost"
	else
		if roll < 0.60 then return "Volcanic" end
		if roll < 0.90 then return "Frost" end
		return "Void"
	end
end

function Eggs.mutationMultiplier(mutation: string?): number
	if type(mutation) ~= "string" or #mutation == 0 then
		return 1
	end
	local info = Eggs.mutationInfo(mutation)
	if info then
		return info.multiplier
	end
	return Config.MUTATION_MULTIPLIER
end

function Eggs.value(egg: EggItem): number
	local sp = Species.get(egg.speciesId)
	return math.floor(sp.sellValue * 0.75 * Eggs.mutationMultiplier(egg.mutation))
end

function Eggs.label(egg: EggItem): string
	local sp = Species.get(egg.speciesId)
	return (egg.mutation and (egg.mutation .. " ") or "") .. sp.name .. " Egg"
end

function Eggs.incubatorSlots(kingdomTier: number): number
	return Config.HATCH_BASE_SLOTS + math.max(0, kingdomTier)
end

function Eggs.incubatingCount(eggs: { EggItem }): number
	local n = 0
	for _, egg in eggs do
		if egg.incubating and not egg.hatched then n += 1 end
	end
	return n
end

-- Deterministic convenience for catalogue generation / world prop displays.
function Eggs.bySpecies(speciesId: string): EggDesign
	return Eggs.design(speciesId)
end

return Eggs
