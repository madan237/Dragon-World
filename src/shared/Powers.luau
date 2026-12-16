--!strict
-- Dragon Powers: exploration/escape and combat abilities unlocked by collecting
-- a dragon of the matching element. Every effect has server-side state.

local Powers = {}

export type Power = {
	id: string,
	name: string,
	element: string,
	description: string,
	cooldown: number,
	duration: number,
	kind: string,
	power: number,
	vfx: string,
	hint: string,
}

local function p(id: string, name: string, element: string, description: string, cooldown: number, duration: number, kind: string, power: number, vfx: string, hint: string): Power
	return {
		id = id,
		name = name,
		element = element,
		description = description,
		cooldown = cooldown,
		duration = duration,
		kind = kind,
		power = power,
		vfx = vfx,
		hint = hint,
	}
end

Powers.List = {
	p("ember_dash", "Ember Dash", "Ember", "Surge forward on a trail of fire. Guardians cannot close the gap for a moment.", 26, 3.5, "explore", 1.45, "fire_trail", "A burst of speed that leaves a burning trail."),
	p("frost_snap", "Frost Snap", "Frost", "Freeze the nearest guardian in place long enough to break line of sight.", 32, 2.6, "explore", 1.0, "frost_nova", "A ring of ice that locks a guardian's wings."),
	p("shadow_step", "Shadow Step", "Shadow", "Melt into shadow. Guardians lose your trail and forget which egg they were guarding.", 38, 3.0, "explore", 1.0, "shadow_melt", "Become untargetable for a few precious seconds."),
	p("gale_leap", "Gale Leap", "Gale", "Ride a rising wind into a long, high leap.", 22, 3.0, "explore", 1.0, "wind_burst", "Jump far higher than any trainer should."),
	p("radiance_flash", "Radiance Flash", "Radiance", "A burst of daylight blinds nearby guardians and staggers enemies in battle.", 34, 3.2, "both", 1.0, "solar_flash", "Light that buys you a moment."),
	p("verdant_bloom", "Verdant Bloom", "Verdant", "A healing bloom restores you and your team.", 42, 2.0, "both", 0.28, "bloom_burst", "Life finds a way, usually through the floor."),
	p("tide_shield", "Tide Shield", "Tide", "A shell of water softens the next guardian catch and protects your team in battle.", 45, 8.0, "both", 0.32, "water_shield", "A patient shield that wears the blow for you."),
	p("stone_skin", "Stone Skin", "Stone", "Your team's scales harden, reducing incoming damage.", 40, 9.0, "combat", 0.3, "stone_armor", "Become the mountain."),
	p("storm_call", "Storm Call", "Storm", "Call lightning down on the enemy team.", 36, 1.0, "combat", 1.6, "storm_chain", "A storm with your name in it."),
	p("crystal_ward", "Crystal Ward", "Crystal", "A prismatic ward reflects part of the next enemy attack.", 44, 8.0, "combat", 0.35, "prism_ward", "Let them break themselves on you."),
	p("venom_lash", "Venom Lash", "Venom", "Coat your team's attacks in lingering venom.", 30, 6.0, "combat", 0.9, "venom_burst", "Patience, distilled into a sting."),
	p("cosmos_warp", "Cosmos Warp", "Cosmos", "Tear a shortcut home. In battle, call a meteor shower instead.", 65, 1.0, "both", 1.8, "starfall", "The stars are closer than they look."),
}

Powers.ById = {}
Powers.ByElement = {}
for _, power in Powers.List do
	Powers.ById[power.id] = power
	Powers.ByElement[power.element] = power
end

function Powers.get(id: string): Power
	local power = Powers.ById[id]
	if not power then error("Unknown power: " .. tostring(id)) end
	return power
end

-- Requires a collection of species entries (server-side profile.dragons).
function Powers.unlockedFor(dragons: { any }): { string }
	local elements: { [string]: boolean } = {}
	for _, dragon in dragons do
		elements[dragon.element] = true
	end
	local out = {}
	for _, power in Powers.List do
		if elements[power.element] then
			table.insert(out, power.id)
		end
	end
	return out
end

return Powers
