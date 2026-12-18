--!strict
-- Fifteen consecutive wilderness regions. Geometry, palette, lighting, props
-- and landmark metadata all live here. Region z-ranges are contiguous and are
-- asserted below so there are no seams or progression walls on the route.

local Config = require(script.Parent.Config)

local Regions = {}

export type LightingProfile = {
	clock: number,
	brightness: number,
	ambient: string,
	outdoor: string,
	fogColor: string,
	fogStart: number,
	fogEnd: number,
	haze: number,
	density: number,
	tint: string,
	bloom: number,
	exposure: number,
	stars: number,
}

export type Region = {
	id: number,
	name: string,
	epithet: string,
	zStart: number,
	zEnd: number,
	safeZ: number,
	biome: string,
	elements: { string },
	palette: { ground: string, ground2: string, rock: string, accent: string, water: string, foliage: string },
	terrain: {
		base: number,
		hills: number,
		ridges: number,
		roughness: number,
		pathWidth: number,
		pathAmp: number,
		pathFreq: number,
		pathAmp2: number,
		waterLevel: number,
		water: boolean,
		coast: boolean,
		snowLine: number,
		lava: boolean,
		flatNests: number,
	},
	lighting: LightingProfile,
	props: { trees: { string }, rocks: number, crystals: number, flowers: number, ruins: number, ambient: string },
	landmark: { kind: string, name: string, blurb: string, z: number, xOffset: number },
	difficulty: number,
}

local function region(
	id: number,
	name: string,
	epithet: string,
	biome: string,
	elements: { string },
	palette: { any },
	terrain: { any },
	lighting: { any },
	props: { any },
	landmark: { any },
	difficulty: number
): Region
	local base = id == 1 and 0 or (id - 1) * Config.REGION_LENGTH
	return {
		id = id,
		name = name,
		epithet = epithet,
		zStart = base,
		zEnd = base + Config.REGION_LENGTH,
		safeZ = base + Config.SAFE_LINE_OFFSET,
		biome = biome,
		elements = elements,
		palette = {
			ground = palette[1],
			ground2 = palette[2],
			rock = palette[3],
			accent = palette[4],
			water = palette[5],
			foliage = palette[6] or palette[2],
		},
		terrain = {
			base = terrain[1],
			hills = terrain[2],
			ridges = terrain[3],
			roughness = terrain[4],
			pathWidth = terrain[5],
			pathAmp = terrain[6],
			pathFreq = terrain[7],
			pathAmp2 = terrain[8],
			waterLevel = terrain[9],
			water = terrain[10] == 1,
			coast = terrain[11] == 1,
			snowLine = terrain[12],
			lava = terrain[13] == 1,
			flatNests = terrain[14],
		},
		lighting = {
			clock = lighting[1],
			brightness = lighting[2],
			ambient = palette[7] or "#8A8F9E",
			outdoor = palette[8] or "#BFC9D9",
			fogColor = palette[9] or "#D5E6F5",
			fogStart = lighting[3],
			fogEnd = lighting[4],
			haze = lighting[5],
			density = lighting[6],
			tint = palette[10] or "#FFF4DC",
			bloom = lighting[7],
			exposure = lighting[8],
			stars = lighting[9],
		},
		props = {
			trees = props[1],
			rocks = tonumber(props[2]) or 0,
			crystals = tonumber(props[3]) or 0,
			flowers = tonumber(props[4]) or 0,
			ruins = tonumber(props[5]) or 0,
			ambient = props[6],
		},
		landmark = {
			kind = landmark[1],
			name = landmark[2],
			blurb = landmark[3],
			z = base + tonumber(landmark[4]),
			xOffset = tonumber(landmark[5]),
		},
		difficulty = difficulty,
	}
end

Regions.List = {
	region(1, "Beginner Wildlands", "Where every legend takes its first breath", "meadow",
		{ "Verdant", "Ember" },
		{ "#4E9E4A", "#7FBF4E", "#7A7468", "#F5C451", "#4FB6D6", "#8FE07A", "#8B94A6", "#C8D6E6", "#CFE8FF", "#FFF4DC" },
		{ 14, 9, 3, 0.42, 46, 26, 0.006, 13, 5, 1, 0, 999, 0, 34 },
		{ 14.6, 2.6, 260, 1450, 1.8, 0.24, 0.35, 0.12, 0 },
		{ { "meadow_broadleaf", "meadow_fern", "wild_blossom" }, 22, 0, 65, 2, "pollen" },
		{ "windmill", "The Wayfarer's Mill", "The old mill still turns, though no one remembers who built it.", 920, -150 },
		1),

	region(2, "Emerald Valley", "Terraces of green and water bright enough to drink", "valley",
		{ "Verdant", "Tide" },
		{ "#3F8F4A", "#7ED06A", "#6F7F68", "#78F0E1", "#4FD6C6", "#A8F08A", "#7F9A92", "#BEDCCE", "#D8F6EF", "#F0FFF6" },
		{ 16, 20, 6, 0.55, 50, 40, 0.005, 20, 7, 1, 0, 999, 0, 40 },
		{ 13.8, 2.4, 320, 1650, 2.2, 0.28, 0.42, 0.1, 0 },
		{ { "emerald_fern", "meadow_broadleaf", "valley_willow" }, 18, 4, 90, 3, "leaves" },
		{ "waterfall", "Emerald Falls", "Seven terraces, seven songs; the water never sings them in the same order.", 1180, 170 },
		2),

	region(3, "Mystic Swamp", "A drowned temple breathes under the moss", "swamp",
		{ "Venom", "Shadow", "Tide" },
		{ "#3B5A3A", "#6C8A4E", "#4A4438", "#B6F04A", "#3A6B5E", "#7FA05A", "#4A5560", "#6E7F71", "#9AB9A2", "#D8FFE8" },
		{ 11, 7, 2, 0.7, 44, 32, 0.008, 17, 8, 1, 0, 999, 0, 38 },
		{ 19.4, 1.9, 190, 1050, 3.4, 0.4, 0.45, 0.06, 40 },
		{ { "swamp_willow", "mystic_mangrove", "glow_reed" }, 14, 10, 55, 4, "fireflies" },
		{ "sunken_temple", "The Sunken Serpent Temple", "Its bells still ring when the swamp is perfectly still.", 1040, -180 },
		3),

	region(4, "Deep Jungle", "Sunlight arrives in emerald spears", "jungle",
		{ "Verdant", "Shadow" },
		{ "#2F6B3A", "#5EAA4C", "#5D4A32", "#C8F06B", "#3A8F7A", "#70C45A", "#4A6450", "#7E9B78", "#B8D6A8", "#F4FFD8" },
		{ 15, 16, 5, 0.62, 40, 36, 0.007, 22, 8, 1, 0, 999, 0, 42 },
		{ 12.8, 2.2, 240, 1180, 2.6, 0.36, 0.5, 0.08, 0 },
		{ { "jungle_giant", "jungle_palm", "jungle_fern" }, 16, 2, 80, 3, "leaves" },
		{ "colossus_tree", "The Colossus Fig", "A tree with its own weather and its own opinions.", 1010, 160 },
		4),

	region(5, "Ancient Desert", "The sun keeps every secret it has ever been told", "desert",
		{ "Stone", "Radiance", "Crystal" },
		{ "#C9A06A", "#E8C88A", "#8A6A48", "#57C8E8", "#57B6C8", "#A8A06A", "#9A8468", "#D8C0A0", "#F0D8B8", "#FFF0D0" },
		{ 17, 13, 4, 0.5, 52, 44, 0.004, 26, 4, 0, 0, 999, 0, 46 },
		{ 16.8, 2.8, 420, 2100, 1.4, 0.18, 0.3, 0.16, 0 },
		{ { "desert_palm", "desert_thorn", "sun_obelisk" }, 20, 6, 25, 4, "dust" },
		{ "obelisk", "The Sun Obelisk", "A needle of white stone that casts a shadow no one can follow.", 1060, -160 },
		5),

	region(6, "Frozen Mountains", "The quiet here has weight", "snow",
		{ "Frost", "Gale" },
		{ "#A8C8D8", "#D8ECF4", "#6A7A88", "#A9E7FF", "#5A9EC8", "#B8E8E0", "#66808E", "#C8D8E0", "#D8ECF8", "#FFFFFF" },
		{ 20, 34, 12, 0.75, 46, 52, 0.005, 28, 6, 1, 0, 52, 0, 44 },
		{ 15.2, 2.9, 330, 1750, 1.6, 0.22, 0.4, 0.14, 0 },
		{ { "frozen_pine", "snow_willow", "ice_bloom" }, 24, 12, 12, 3, "snow" },
		{ "ice_arch", "The Glacier Crown", "An arch of blue ice older than the mountains it spans.", 1200, 170 },
		6),

	region(7, "Volcanic Lands", "The ground remembers how to be a star", "volcano",
		{ "Ember", "Stone", "Venom" },
		{ "#4A3430", "#6E4A3A", "#2E2A2E", "#FF7138", "#FF7138", "#6E5A3A", "#4A3030", "#7A5A50", "#B88A70", "#FFE0C8" },
		{ 18, 26, 10, 0.8, 48, 40, 0.006, 24, 3, 0, 0, 999, 1, 46 },
		{ 17.2, 1.8, 230, 1150, 4.2, 0.5, 0.35, 0.04, 20 },
		{ { "volcanic_ash", "basalt_spire", "ember_fern" }, 26, 8, 10, 4, "embers" },
		{ "caldera_forge", "The Caldera Forge", "The first smiths did not build here. They woke it.", 1000, -170 },
		7),

	region(8, "Abyssal Coast", "A green sea, a black horizon, and one light that never goes out", "coast",
		{ "Tide", "Storm", "Shadow" },
		{ "#3A6E6A", "#6FA89A", "#5A6660", "#38EFD2", "#1E7A8A", "#7AC8B0", "#4A6070", "#7A98A0", "#A8C8D0", "#E8FFF8" },
		{ 9, 18, 7, 0.6, 50, 38, 0.005, 24, 9, 1, 1, 999, 0, 40 },
		{ 16.2, 2.6, 380, 1900, 2.4, 0.3, 0.45, 0.12, 0 },
		{ { "coastal_cypress", "sea_palm", "drift_blossom" }, 16, 6, 40, 4, "seamist" },
		{ "shipwreck", "The Last Lantern", "A wreck that sails nowhere, and a lamp that refuses the dark.", 1100, 180 },
		8),

	region(9, "Prehistoric Valley", "Ferns taller than towers, bones older than names", "prehistoric",
		{ "Verdant", "Stone", "Ember" },
		{ "#4A7A3A", "#8FAE5A", "#6E5A40", "#D9A25C", "#3A7A6A", "#6E9A50", "#5A6A48", "#8A9A70", "#C0D0A0", "#F4FFE0" },
		{ 15, 15, 6, 0.66, 44, 42, 0.006, 20, 7, 1, 0, 999, 0, 42 },
		{ 13.6, 2.2, 300, 1500, 2.0, 0.3, 0.4, 0.1, 0 },
		{ { "prehistoric_tree_fern", "bone_tree", "giant_horsetail" }, 18, 4, 50, 6, "spores" },
		{ "bone_bridge", "The Bone Bridge", "The first kings built a road out of what they could not defeat.", 1080, -170 },
		9),

	region(10, "Titan Mountains", "Clouds live here. So do older things", "titan",
		{ "Stone", "Gale", "Frost" },
		{ "#7A7A70", "#A8A890", "#5A5A50", "#F5C451", "#6A8AA0", "#8A9A6A", "#6A6E70", "#A8B0B0", "#D8DCD8", "#FFF8E8" },
		{ 24, 38, 14, 0.8, 48, 50, 0.004, 28, 5, 1, 0, 62, 0, 46 },
		{ 14.4, 2.9, 420, 2400, 1.8, 0.24, 0.38, 0.16, 0 },
		{ { "titan_pine", "mountain_thorn", "cloud_bloom" }, 22, 14, 16, 4, "clouds" },
		{ "titan_statue", "The Sleeping Titan", "A mountain with a heartbeat; do not wake it to ask whose.", 1160, 180 },
		10),

	region(11, "Thunder Peaks", "The sky is a blade sharpened on stone", "thunder",
		{ "Storm", "Crystal", "Shadow" },
		{ "#4A4A6E", "#7A7AA0", "#4A4A58", "#F4E455", "#5A7AB8", "#8A8AB0", "#6A6A80", "#9A9AB8", "#C8C8E0", "#FFFDE0" },
		{ 22, 30, 12, 0.8, 46, 54, 0.006, 30, 5, 1, 0, 72, 0, 46 },
		{ 16.0, 2.4, 260, 1300, 2.8, 0.34, 0.4, 0.08, 120 },
		{ { "storm_pine", "thunder_reed", "static_bloom" }, 16, 12, 18, 3, "static" },
		{ "storm_spire", "The Storm Spire", "The tallest thing for a hundred miles, and therefore the loneliest.", 1040, -170 },
		11),

	region(12, "Crystal Kingdom", "A country that fell upward and kept its crown", "crystal",
		{ "Crystal", "Radiance", "Shadow" },
		{ "#6A5A8A", "#A89AC8", "#4A4258", "#FF86D8", "#8CF4FF", "#B09AD8", "#6A5A88", "#9A8AB0", "#C8B8E0", "#FFF0FF" },
		{ 17, 24, 10, 0.72, 46, 46, 0.005, 24, 5, 1, 0, 999, 0, 44 },
		{ 15.8, 2.1, 300, 1600, 2.2, 0.3, 0.42, 0.1, 80 },
		{ { "crystal_tree", "prism_bloom", "glass_fern" }, 14, 26, 30, 5, "crystals" },
		{ "crystal_palace", "The Prism Palace", "Every window shows a different sky, and none of them are ours.", 1120, 170 },
		12),

	region(13, "Ancient Dragon Empire", "Marble remembers the weight of crowns", "empire",
		{ "Radiance", "Stone", "Ember" },
		{ "#8A8A70", "#B8B898", "#6A6250", "#FFC44D", "#6A9A9A", "#9A9A7A", "#7A7468", "#B0A898", "#D8D0C0", "#FFF6E0" },
		{ 18, 18, 7, 0.5, 52, 40, 0.004, 22, 6, 1, 0, 999, 0, 48 },
		{ 15.0, 2.6, 360, 1800, 1.6, 0.22, 0.36, 0.14, 0 },
		{ { "imperial_cypress", "golden_laurel", "marble_bloom" }, 14, 8, 28, 8, "golddust" },
		{ "imperial_ruins", "The Sky Throne", "A throne built for a king who thought the clouds were a staircase.", 1080, -160 },
		13),

	region(14, "Shadow Realm", "The dark is not empty. It is patient", "shadow",
		{ "Shadow", "Venom", "Cosmos" },
		{ "#3A2E50", "#5A4A78", "#2A2238", "#B18CFF", "#38EFD2", "#6A4A88", "#3A2E48", "#5A4A68", "#8A7AA0", "#E8D8FF" },
		{ 14, 18, 8, 0.7, 44, 38, 0.006, 26, 4, 0, 0, 999, 0, 46 },
		{ 21.0, 1.6, 170, 900, 3.8, 0.46, 0.5, 0.02, 3000 },
		{ { "shadow_willow", "void_thorn", "ghost_bloom" }, 20, 12, 30, 6, "wisp" },
		{ "shadow_cathedral", "The Obsidian Cathedral", "Its bells are silent, but the dark still kneels.", 1100, 180 },
		14),

	region(15, "Celestial Highlands", "The last stair before the sky becomes a door", "celestial",
		{ "Cosmos", "Radiance", "Storm" },
		{ "#7A8AA8", "#A8B8D0", "#6A7A98", "#FFF0A6", "#A98BFF", "#B8C8E0", "#7A88A0", "#B8C8D8", "#E0E8FF", "#FFFBE8" },
		{ 26, 28, 10, 0.6, 48, 44, 0.004, 24, 6, 1, 0, 48, 0, 50 },
		{ 14.0, 3.1, 380, 2300, 1.2, 0.16, 0.55, 0.2, 1800 },
		{ { "celestial_blossom", "star_pine", "aura_fern" }, 12, 22, 60, 5, "stars" },
		{ "astral_stair", "The Astral Stair", "It does not lead to the moon. It leads to whatever the moon is hiding.", 1180, 0 },
		15),
}

Regions.ById = {}
for _, r in Regions.List do
	Regions.ById[r.id] = r
end
assert(#Regions.List == 15, "Expected 15 regions")

-- Contiguous route validation.
for i = 2, #Regions.List do
	local prev = Regions.List[i - 1]
	local cur = Regions.List[i]
	assert(cur.zStart == prev.zEnd, string.format("Region gap between %d and %d", prev.id, cur.id))
end
assert(Regions.List[1].zStart == 0, "First region must start at the hub gate")
assert(Regions.List[#Regions.List].zEnd == Config.ROUTE_LENGTH, "Last region must end at the route end")

function Regions.get(id: number): Region
	local r = Regions.ById[id]
	if not r then error("Unknown region: " .. tostring(id)) end
	return r
end

function Regions.atZ(z: number): Region
	if z < 0 then return Regions.List[1] end
	for _, r in Regions.List do
		if z >= r.zStart and z < r.zEnd then return r end
	end
	return Regions.List[#Regions.List]
end

function Regions.pathCenter(regionId: number, z: number): number
	local r = Regions.get(regionId)
	local localZ = z - r.zStart
	local t = r.terrain
	return math.sin(localZ * t.pathFreq + regionId * 1.7) * t.pathAmp
		+ math.sin(localZ * t.pathFreq * 2.73 + regionId) * t.pathAmp2
end

function Regions.pathWidth(regionId: number): number
	return Regions.get(regionId).terrain.pathWidth
end

function Regions.isInHub(z: number): boolean
	return z < Config.SAFE_LINE_OFFSET
end

-- Detailed terrain height used by both terrain voxels and guardian flight.
function Regions.heightAt(regionId: number, x: number, z: number): number
	local r = Regions.get(regionId)
	local t = r.terrain
	local localZ = z - r.zStart
	local cx = Regions.pathCenter(regionId, z)
	local dx = math.abs(x - cx)
	local path = 1 - math.clamp((dx - t.pathWidth * 0.5) / math.max(20, t.pathWidth), 0, 1)

	local broad = math.noise(x * 0.0075 + regionId * 17, localZ * 0.0055) * t.hills
	local medium = math.noise(x * 0.022 + regionId * 7, localZ * 0.018) * t.hills * 0.32
	local fine = math.noise(x * 0.09, localZ * 0.075) * t.roughness * 1.7
	local ridge = (1 - math.abs(math.noise(x * 0.012, localZ * 0.009 + regionId))) * t.ridges
	local h = t.base + broad + medium + fine + ridge

	-- Bring the road corridor to a comfortable, readable grade.
	h = h * (1 - path * 0.82) + (t.base + 1.5) * (path * 0.82)

	-- Coastal shelf drops away on the east side.
	if t.coast then
		local coast = math.clamp((x - 120) / 320, 0, 1)
		h -= coast * 11
	end

	-- Keep nest clearings flat and walkable.
	if t.flatNests > 0 then
		for slot = 1, 4 do
			local nz = r.zStart + 260 + (slot - 1) * 500
			local nx = Regions.pathCenter(regionId, nz) + ((slot % 2 == 0) and 92 or -92)
			local d = math.sqrt((x - nx) ^ 2 + (z - nz) ^ 2)
			if d < t.flatNests then
				local blend = 1 - math.clamp(d / t.flatNests, 0, 1)
				h = h * (1 - blend * 0.85) + (t.base + 0.8) * (blend * 0.85)
			end
		end
	end
	return h
end

return Regions
