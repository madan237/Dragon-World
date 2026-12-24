--!strict
-- Upgrade ladders, shop stock, and visible kingdom feature progression.

local Config = require(script.Parent.Config)

local Upgrades = {}

Upgrades.Treadmill = {
	{ tier = 1, name = "Weathered Belt", cost = 0, rate = 2.4, belt = "Worn", trim = "#8C6743" },
	{ tier = 2, name = "Reinforced Belt", cost = 300, rate = 3.9, belt = "Reinforced", trim = "#D9A25C" },
	{ tier = 3, name = "Runed Runner", cost = 750, rate = 5.4, belt = "Runed", trim = "#57A8FF" },
	{ tier = 4, name = "Gilded Gallop", cost = 1800, rate = 6.9, belt = "Gilded", trim = "#FFC44D" },
	{ tier = 5, name = "Tempest Track", cost = 4200, rate = 8.4, belt = "Tempest", trim = "#8B7BFF" },
	{ tier = 6, name = "Crystal Circuit", cost = 9500, rate = 9.9, belt = "Crystal", trim = "#FF86D8" },
	{ tier = 7, name = "Dragonforge", cost = 21000, rate = 11.4, belt = "Forge", trim = "#FF7138" },
	{ tier = 8, name = "Astral Engine", cost = 46000, rate = 12.9, belt = "Astral", trim = "#38EFD2" },
}

Upgrades.Kingdom = {
	{ tier = 0, name = "Unclaimed Ruin", cost = Config.KINGDOM_CLAIM_COST, bonus = 0, hatchery = 0, habitats = 0, display = 4, decor = 0 },
	{ tier = 1, name = "Wayside Manor", cost = 1600, bonus = 0.1, hatchery = 1, habitats = 1, display = 8, decor = 1 },
	{ tier = 2, name = "Banner Hall", cost = 4200, bonus = 0.22, hatchery = 2, habitats = 2, display = 12, decor = 2 },
	{ tier = 3, name = "Dragon Court", cost = 9800, bonus = 0.36, hatchery = 3, habitats = 3, display = 16, decor = 4 },
	{ tier = 4, name = "Sky Citadel", cost = 23000, bonus = 0.55, hatchery = 4, habitats = 4, display = 24, decor = 6 },
	{ tier = 5, name = "Eternal Kingdom", cost = 52000, bonus = 0.8, hatchery = 5, habitats = 5, display = 32, decor = 9 },
}

Upgrades.Shop = {
	{
		id = "warm_ember",
		name = "Warm Ember",
		category = "Hatch",
		description = "Instantly removes 60 seconds from one incubating egg.",
		cost = 120,
		icon = "fire",
	},
	{
		id = "trail_rations",
		name = "Trail Rations",
		category = "Expedition",
		description = "Cuts Dash cooldown by 25% and grants +15% WalkSpeed for 3 minutes.",
		cost = 90,
		icon = "speed",
	},
	{
		id = "guardian_charm",
		name = "Guardian Ward",
		category = "Expedition",
		description = "The next guardian catch drops the egg instead of ending pursuit. One use.",
		cost = 260,
		icon = "shield",
	},
	{
		id = "banner_sun",
		name = "Sunrise Banner",
		category = "Kingdom",
		description = "A tall gold-and-coral banner for your kingdom. Permanent decoration.",
		cost = 400,
		icon = "castle",
	},
	{
		id = "lantern_garden",
		name = "Lantern Garden",
		category = "Kingdom",
		description = "Glowing lantern flowers along your kingdom path. Permanent decoration.",
		cost = 650,
		icon = "nature",
	},
	{
		id = "trophy_pedestal",
		name = "Trophy Pedestal",
		category = "Kingdom",
		description = "Displays your conquest trophies on the castle steps.",
		cost = 900,
		icon = "trophy",
	},
	{
		id = "egg_basket",
		name = "Woven Egg Basket",
		category = "Inventory",
		description = "+4 egg inventory slots.",
		cost = 700,
		icon = "egg",
	},
}

Upgrades.ShopById = {}
for _, item in Upgrades.Shop do
	Upgrades.ShopById[item.id] = item
end

function Upgrades.treadmill(tier: number)
	return Upgrades.Treadmill[math.clamp(tier, 1, #Upgrades.Treadmill)]
end

function Upgrades.treadmillNext(tier: number)
	return Upgrades.Treadmill[tier + 1]
end

function Upgrades.kingdom(tier: number)
	return Upgrades.Kingdom[math.clamp(tier, 0, #Upgrades.Kingdom - 1)]
end

function Upgrades.kingdomNext(tier: number)
	return Upgrades.Kingdom[tier + 1]
end

function Upgrades.trainRate(tier: number): number
	return Config.TRAIN_BASE_RATE + math.max(0, tier - 1) * Config.TRAIN_RATE_PER_TIER
end

function Upgrades.kingdomIncomeMultiplier(tier: number): number
	return 1 + (Upgrades.Kingdom[math.clamp(tier, 0, #Upgrades.Kingdom - 1)].bonus or 0)
end

return Upgrades
