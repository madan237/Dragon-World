--!strict
-- The eight rarities. Rarity drives income, combat multipliers and reward
-- presentation, but never which body size a dragon grows to.

local Rarities = {}

export type Rarity = {
	id: string,
	name: string,
	tier: number,
	color: Color3,
	glow: Color3,
	textColor: Color3,
	incomePerMinute: number,
	combatMultiplier: number,
	eggWeight: number,
	hatchVfx: string,
	sellEgg: number,
	sellDragon: number,
}

local function make(id: string, name: string, tier: number, hex: string, glowHex: string, income: number, combat: number, eggWeight: number): Rarity
	return {
		id = id,
		name = name,
		tier = tier,
		color = Color3.fromHex(hex),
		glow = Color3.fromHex(glowHex),
		textColor = Color3.fromRGB(255, 255, 255),
		incomePerMinute = income,
		combatMultiplier = combat,
		eggWeight = eggWeight,
		hatchVfx = id,
		sellEgg = math.floor(income * 7),
		sellDragon = math.floor(income * 26),
	}
end

Rarities.List = {
	make("Common", "Common", 1, "#C3CBD9", "#E8EDF5", 2, 1.00, 1.00),
	make("Uncommon", "Uncommon", 2, "#6EE28A", "#B9FFCB", 4, 1.12, 0.98),
	make("Rare", "Rare", 3, "#57A8FF", "#A9D6FF", 8, 1.28, 0.95),
	make("Epic", "Epic", 4, "#B678FF", "#DDC2FF", 16, 1.48, 0.92),
	make("Legendary", "Legendary", 5, "#FFB13D", "#FFE2A3", 32, 1.72, 0.88),
	make("Mythical", "Mythical", 6, "#FF5FA2", "#FFB5D2", 64, 2.02, 0.84),
	make("Elemental", "Elemental", 7, "#38EFD2", "#B4FFF4", 100, 2.38, 0.8),
	make("Divine", "Divine", 8, "#FFF2A8", "#FFFBE3", 250, 2.9, 0.75),
}

Rarities.ById = {}
Rarities.ByName = {}
for _, r in Rarities.List do
	Rarities.ById[r.id] = r
	Rarities.ByName[r.name] = r
end

function Rarities.get(id: string): Rarity
	local r = Rarities.ById[id]
	if not r then
		error("Unknown rarity: " .. tostring(id))
	end
	return r
end

function Rarities.next(rarityId: string): Rarity?
	local r = Rarities.ById[rarityId]
	if not r then return nil end
	return Rarities.List[r.tier + 1]
end

export type DropEntry = { value: string, weight: number }
function Rarities.rollWeights(rarityIds: { string }): { DropEntry }
	local entries = {}
	for _, id in rarityIds do
		local r = Rarities.ById[id]
		if r then
			-- Deeper rarities are exponentially rarer, but every family member
			-- remains obtainable.
			table.insert(entries, { value = id, weight = math.max(1, 42 / (r.tier ^ 1.55)) })
		end
	end
	return entries
end

return Rarities
