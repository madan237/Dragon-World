--!strict
-- Body size classes are deliberately independent of rarity. A Common dragon
-- can be Colossal and a Divine dragon can be Tiny.

local Sizes = {}

export type SizeClass = {
	id: string,
	name: string,
	order: number,
	minHeight: number,
	maxHeight: number,
	eggMin: number,
	eggMax: number,
	hatchSeconds: number,
	weight: number,
	combatHp: number,
	combatAtk: number,
	combatSpeed: number,
	sellMultiplier: number,
}

local function make(id: string, name: string, order: number, minH: number, maxH: number, eggMin: number, eggMax: number, hatch: number, weight: number, hp: number, atk: number, speed: number, sell: number): SizeClass
	return {
		id = id,
		name = name,
		order = order,
		minHeight = minH,
		maxHeight = maxH,
		eggMin = eggMin,
		eggMax = eggMax,
		hatchSeconds = hatch,
		weight = weight,
		combatHp = hp,
		combatAtk = atk,
		combatSpeed = speed,
		sellMultiplier = sell,
	}
end

Sizes.List = {
	make("Tiny", "Tiny", 1, 2, 4, 1.2, 1.8, 30, 0.6, 42, 8, 24, 1.0),
	make("Small", "Small", 2, 5, 8, 2.0, 2.8, 65, 2.2, 72, 12, 21, 1.15),
	make("Medium", "Medium", 3, 9, 15, 3.2, 4.4, 180, 8.0, 125, 18, 18, 1.35),
	make("Large", "Large", 4, 16, 30, 5.5, 7.5, 420, 34.0, 215, 27, 15, 1.65),
	make("Titan", "Titan", 5, 31, 60, 10.0, 14.0, 840, 210.0, 355, 39, 12, 2.1),
	make("Colossal", "Colossal", 6, 61, 100, 18.0, 26.0, 1500, 900.0, 590, 56, 9, 2.8),
}

Sizes.ById = {}
Sizes.ByName = {}
for _, s in Sizes.List do
	Sizes.ById[s.id] = s
	Sizes.ByName[s.name] = s
end

function Sizes.get(id: string): SizeClass
	local s = Sizes.ById[id]
	if not s then error("Unknown size class: " .. tostring(id)) end
	return s
end

function Sizes.heightFor(sizeId: string, t: number): number
	local s = Sizes.get(sizeId)
	t = math.clamp(t, 0, 1)
	-- Bias small within a class so the jump between classes remains dramatic.
	local eased = t ^ 1.35
	return s.minHeight + (s.maxHeight - s.minHeight) * eased
end

function Sizes.eggHeightFor(sizeId: string, t: number): number
	local s = Sizes.get(sizeId)
	t = math.clamp(t, 0, 1)
	return s.eggMin + (s.eggMax - s.eggMin) * (t ^ 1.2)
end

return Sizes
