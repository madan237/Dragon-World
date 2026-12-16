--!strict
-- Element identities, palettes, palettes for VFX, and combat abilities.

local Elements = {}

export type Ability = {
	id: string,
	name: string,
	description: string,
	power: number,
	cooldown: number,
	kind: string,
	rider: string,
}

export type Element = {
	id: string,
	name: string,
	primary: Color3,
	secondary: Color3,
	deep: Color3,
	particle: string,
	blurb: string,
	ability: Ability,
}

local function make(id: string, name: string, p: string, s: string, d: string, particle: string, blurb: string, abilityName: string, desc: string, power: number, cooldown: number, kind: string, rider: string): Element
	return {
		id = id,
		name = name,
		primary = Color3.fromHex(p),
		secondary = Color3.fromHex(s),
		deep = Color3.fromHex(d),
		particle = particle,
		blurb = blurb,
		ability = {
			id = id .. "_" .. string.lower(abilityName):gsub("%s+", "_"),
			name = abilityName,
			description = desc,
			power = power,
			cooldown = cooldown,
			kind = kind,
			rider = rider,
		},
	}
end

Elements.List = {
	make("Ember", "Ember", "#FF7138", "#FFC24D", "#7C1F16", "ember", "Burning courage and sudden fury.", "Cinder Rush", "Blasts the enemy with a cone of living fire.", 1.25, 9, "damage", "burn"),
	make("Tide", "Tide", "#37B7E8", "#78F0E1", "#0D3C6E", "bubble", "Patient, reshaping, impossible to hold.", "Undertow", "Wraps the team in restorative water.", 0.9, 12, "heal", "heal"),
	make("Verdant", "Verdant", "#57CC6A", "#C8F06B", "#25602F", "leaf", "Life that grows through stone.", "Bloomguard", "Roots grant the team a regenerative shield.", 1.0, 13, "shield", "regen"),
	make("Stone", "Stone", "#D9A25C", "#8C6743", "#4E3A2A", "rock", "The mountain remembers every blow.", "Tectonic Slam", "A heavy strike that staggers the enemy.", 1.4, 11, "damage", "stun"),
	make("Gale", "Gale", "#9BD8FF", "#E8F7FF", "#3C78A8", "wind", "Freedom with a sharp edge.", "Skyrend", "Rakes the enemy with compressed air.", 1.15, 8, "damage", "haste"),
	make("Frost", "Frost", "#A9E7FF", "#E8FBFF", "#4D7EC9", "snow", "Stillness that bites.", "Glacier Snare", "Freezes the enemy's next action.", 1.05, 12, "control", "freeze"),
	make("Storm", "Storm", "#8B7BFF", "#F4E455", "#2B1C63", "spark", "A heartbeat before the thunder.", "Chain Tempest", "Lightning leaps across the enemy team.", 1.1, 10, "damage", "chain"),
	make("Shadow", "Shadow", "#6D4BB5", "#201432", "#B18CFF", "smoke", "What the light forgets.", "Umbral Veil", "Fades the team from the enemy's sight.", 1.2, 12, "control", "dodge"),
	make("Radiance", "Radiance", "#FFF0A6", "#FFC44D", "#8A5D12", "sparkle", "A promise made visible.", "Solar Flare", "A blinding burst that scorches and dazes.", 1.3, 10, "damage", "blind"),
	make("Crystal", "Crystal", "#FF86D8", "#8CF4FF", "#6A2D8F", "shard", "Beauty with a cutting edge.", "Prism Ward", "A faceted shield reflects a portion of damage.", 1.15, 13, "shield", "reflect"),
	make("Venom", "Venom", "#B6F04A", "#4A7C2B", "#2B1636", "bubble", "Patience, distilled.", "Venom Lash", "Poisons the enemy for steady damage.", 0.85, 9, "damage", "poison"),
	make("Cosmos", "Cosmos", "#A98BFF", "#FF9EE8", "#15133F", "star", "The distance between stars.", "Starfall", "Calls a meteor shower onto the enemy.", 1.5, 14, "damage", "stun"),
}

Elements.ById = {}
Elements.ByName = {}
for _, e in Elements.List do
	Elements.ById[e.id] = e
	Elements.ByName[e.name] = e
end

function Elements.get(id: string): Element
	local e = Elements.ById[id]
	if not e then error("Unknown element: " .. tostring(id)) end
	return e
end

function Elements.abilityFor(elementId: string): Ability
	return Elements.get(elementId).ability
end

return Elements
