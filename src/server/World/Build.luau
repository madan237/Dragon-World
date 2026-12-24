--!strict
-- Reusable stylized geometry builders. Everything is original, anchored part
-- geometry with deliberate three-tone colours; no downloaded meshes/textures.

local Build = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Models = require(ReplicatedStorage.Shared.Models)

local function v3(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

function Build.anchor(model: Instance, part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = model
	return part
end

export type PartOpts = {
	name: string?,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	reflectance: number?,
	shape: Enum.PartType?,
	collide: boolean?,
	query: boolean?,
	castShadow: boolean?,
	parent: Instance?,
}

function Build.part(opts: PartOpts, parent: Instance?): BasePart
	local p = Instance.new("Part")
	p.Name = opts.name or "Part"
	p.Size = opts.size
	p.CFrame = opts.cf
	p.Color = opts.color
	p.Material = opts.material or Enum.Material.SmoothPlastic
	p.Transparency = opts.transparency or 0
	p.Reflectance = opts.reflectance or 0
	if opts.shape then p.Shape = opts.shape end
	p.Anchored = true
	p.CanCollide = opts.collide == true
	p.CanQuery = opts.query == true
	p.CanTouch = false
	-- Default CastShadow = false for <600 mobile shadow budget; opt-in only on major silhouettes.
	p.CastShadow = opts.castShadow == true
	p.Parent = parent or opts.parent
	return p
end

function Build.ball(parent: Instance, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material?): BasePart
	return Build.part({ size = size, cf = cf, color = color, material = material or Enum.Material.SmoothPlastic, shape = Enum.PartType.Ball }, parent)
end

function Build.cyl(parent: Instance, cf: CFrame, height: number, diameter: number, color: Color3, material: Enum.Material?): BasePart
	local p = Build.part({
		size = v3(height, diameter, diameter),
		cf = cf * CFrame.Angles(0, 0, math.pi / 2),
		color = color,
		material = material or Enum.Material.SmoothPlastic,
		shape = Enum.PartType.Cylinder,
	}, parent)
	return p
end

function Build.box(parent: Instance, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material?): BasePart
	return Build.part({ size = size, cf = cf, color = color, material = material or Enum.Material.SmoothPlastic }, parent)
end

function Build.wedge(parent: Instance, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material?): WedgePart
	local w = Instance.new("WedgePart")
	w.Size = size
	w.CFrame = cf
	w.Color = color
	w.Material = material or Enum.Material.SmoothPlastic
	w.Anchored = true
	w.CanCollide = false
	w.CanQuery = false
	w.CanTouch = false
	w.CastShadow = false
	w.Parent = parent
	return w
end

function Build.neon(parent: Instance, cf: CFrame, size: Vector3, color: Color3): BasePart
	return Build.part({ size = size, cf = cf, color = color, material = Enum.Material.Neon, castShadow = false }, parent)
end

local CollectionService = game:GetService("CollectionService")

function Build.glow(parent: Instance, cf: CFrame, size: Vector3, color: Color3): BasePart
	local p = Build.neon(parent, cf, size, color)
	p.Transparency = 0.15
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = 1.6
	l.Range = math.min(18, math.max(size.X, size.Y, size.Z) * 2.4)
	l.Shadows = false
	l.Parent = p
	CollectionService:AddTag(l, "DK_DecorLight")
	return p
end

function Build.tint(hex: string): Color3
	return Color3.fromHex(hex)
end

function Build.clusterColors(region: any): { Color3 }
	local p = region.palette
	return {
		Color3.fromHex(p.foliage or p.ground2),
		Color3.fromHex(p.ground2),
		Color3.fromHex(p.ground),
		Color3.fromHex(p.accent),
	}
end

-- Foliage ---------------------------------------------------------------
function Build.canopy(parent: Instance, center: Vector3, radius: number, colors: { Color3 }, rng: () -> number, count: number, material: Enum.Material?)
	local m = material or Enum.Material.LeafyGrass
	for i = 1, count do
		local a = rng() * math.pi * 2
		local r = radius * (0.45 + rng() * 0.5)
		local c = colors[(i % #colors) + 1]
		local pos = center + v3(math.cos(a) * radius * 0.5, (rng() - 0.35) * radius * 0.45, math.sin(a) * radius * 0.5)
		local ball = Build.ball(parent, CFrame.new(pos) * CFrame.Angles(rng() * 3, rng() * 3, rng() * 3), v3(r * 2, r * 1.5, r * 2), c, m)
		ball.CastShadow = false
	end
end

function Build.broadleaf(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number)
	local colors = Build.clusterColors(region)
	-- Sculpted broadleaf mesh first: one textured MeshPart replaces the trunk,
	-- roots, canopy balls and pods, and reads far better at any distance.
	local size = scale * (0.85 + rng() * 0.3)
	local sculpted = Models.place("tree", parent, pos, 15.81 * size, rng() * math.pi * 2, colors[1], region and region.biome or nil)
	if sculpted then
		-- Keep the occasional glowing seed pod under the canopy for biome colour.
		if rng() > 0.72 then
			local a = rng() * math.pi * 2
			Build.ball(parent, CFrame.new(pos + v3(math.cos(a) * 2.4 * size, 3.4 * size, math.sin(a) * 2.4 * size)), v3(0.9, 1.1, 0.9) * size, colors[4], Enum.Material.Neon)
		end
		return
	end
	local trunkColor = Color3.fromHex(region.palette.rock):Lerp(Color3.fromRGB(95, 62, 38), 0.55)
	local h = (8 + rng() * 7) * scale
	local lean = CFrame.Angles((rng() - 0.5) * 0.06, 0, (rng() - 0.5) * 0.06)
	Build.cyl(parent, CFrame.new(pos) * lean * CFrame.new(0, h * 0.5 - 0.6, 0), h + 1.2, (1.3 + scale * 0.75), trunkColor, Enum.Material.Wood)
	-- visible roots + angled branches keep trunks grounded and connected to canopy
	for i = 1, 3 do
		local a = (i / 3) * math.pi * 2 + rng()
		Build.cyl(parent, CFrame.new(pos + v3(math.cos(a) * 1.4 * scale, 0.3, math.sin(a) * 1.4 * scale)) * CFrame.Angles(0, -a, math.rad(72)), 3.4 * scale, 0.85 * scale, trunkColor, Enum.Material.Wood)
		Build.cyl(parent, CFrame.new(pos + v3(math.cos(a) * 1.8 * scale, h * 0.78, math.sin(a) * 1.8 * scale)) * CFrame.Angles(0, -a, math.rad(40)), 4.0 * scale, 0.65 * scale, trunkColor, Enum.Material.Wood)
	end
	Build.canopy(parent, pos + v3(0, h - 0.4 * scale, 0), (5.2 + rng() * 2.2) * scale, colors, rng, 5 + math.floor(rng() * 2))
	if rng() > 0.55 then
		-- hanging vine + seed pods
		local a = rng() * math.pi * 2
		Build.cyl(parent, CFrame.new(pos + v3(math.cos(a) * 2 * scale, h * 0.65, math.sin(a) * 2 * scale)), h * 0.8, 0.28 * scale, colors[1], Enum.Material.LeafyGrass)
		for i = 1, 2 do
			Build.ball(parent, CFrame.new(pos + v3(math.cos(a) * 2 * scale, h * 0.4 - i * 1.4, math.sin(a) * 2 * scale)), v3(1.1, 1.4, 1.1) * scale, colors[4], Enum.Material.Neon)
		end
	end
end

function Build.fernTree(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number)
	local colors = Build.clusterColors(region)
	local trunkColor = Color3.fromHex(region.palette.rock):Lerp(Color3.fromRGB(86, 62, 36), 0.4)
	local h = (5 + rng() * 5) * scale
	Build.cyl(parent, CFrame.new(pos + v3(0, h * 0.5, 0)), h, 1.1 * scale, trunkColor, Enum.Material.Wood)
	local crown = pos + v3(0, h, 0)
	for i = 1, 8 + math.floor(rng() * 4) do
		local a = (i / 9) * math.pi * 2 + rng() * 0.5
		local len = (5 + rng() * 4) * scale
		local c = colors[(i % #colors) + 1]
		local cf = CFrame.new(crown + v3(math.cos(a) * len * 0.5, rng() * 1.8, math.sin(a) * len * 0.5)) * CFrame.Angles(0, -a, math.rad(18 + rng() * 18))
		local blade = Build.ball(parent, cf, v3(len, 0.45 * scale, 1.6 * scale), c, Enum.Material.LeafyGrass)
		blade.CastShadow = false
	end
end

function Build.willow(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number)
	local colors = Build.clusterColors(region)
	local trunkColor = Color3.fromHex(region.palette.rock):Lerp(Color3.fromRGB(70, 54, 38), 0.6)
	local h = (8 + rng() * 6) * scale
	Build.cyl(parent, CFrame.new(pos + v3(0, h * 0.5 - 0.6, 0)), h + 1.2, 1.45 * scale, trunkColor, Enum.Material.Wood)
	Build.canopy(parent, pos + v3(0, h - 0.4 * scale, 0), 5.6 * scale, colors, rng, 5)
	for i = 1, 10 do
		local a = rng() * math.pi * 2
		local r = (2 + rng() * 4) * scale
		local len = (3 + rng() * 6) * scale
		local c = colors[(i % #colors) + 1]
		local x = pos.X + math.cos(a) * r
		local z = pos.Z + math.sin(a) * r
		Build.ball(parent, CFrame.new(x, h + 1 - len * 0.5, z) * CFrame.Angles(0, a, 0), v3(0.5 * scale, len, 0.5 * scale), c, Enum.Material.LeafyGrass)
		Build.ball(parent, CFrame.new(x, h + 1 - len, z), v3(0.9, 0.7, 0.9) * scale, c, Enum.Material.LeafyGrass)
	end
end

function Build.pine(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number, snowy: boolean)
	local colors = Build.clusterColors(region)
	local size = scale * (0.85 + rng() * 0.3)
	local biome = snowy and "snow" or (region and region.biome or nil)
	local sculpted = Models.place("tree", parent, pos, 15.81 * size, rng() * math.pi * 2, snowy and nil or colors[1], biome)
	if sculpted then
		return
	end
	local trunkColor = Color3.fromHex(region.palette.rock):Lerp(Color3.fromRGB(66, 54, 40), 0.5)
	local h = (10 + rng() * 8) * scale
	Build.cyl(parent, CFrame.new(pos + v3(0, h * 0.45, 0)), h, 1.5 * scale, trunkColor, Enum.Material.Wood)
	local tierCount = 4
	for i = 1, tierCount do
		local t = i / tierCount
		local y = h * (0.38 + t * 0.68)
		local r = (7.2 - t * 4.6) * scale
		local c = colors[((i + 1) % #colors) + 1]:Lerp(Color3.fromRGB(34, 74, 52), 0.4)
		Build.ball(parent, CFrame.new(pos + v3(0, y, 0)) * CFrame.Angles(0, rng() * 3, 0), v3(r * 2, r * 0.9, r * 2), c, Enum.Material.LeafyGrass)
		if snowy then
			Build.ball(parent, CFrame.new(pos + v3(0, y + r * 0.33, 0)), v3(r * 1.7, r * 0.34, r * 1.7), Color3.fromRGB(240, 250, 255), Enum.Material.Snow)
		end
	end
	Build.ball(parent, CFrame.new(pos + v3(0, h + 0.4, 0)), v3(2.2, 3.2, 2.2) * scale, colors[1], Enum.Material.LeafyGrass)
end

function Build.palm(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number)
	local colors = Build.clusterColors(region)
	local trunkColor = Color3.fromHex(region.palette.rock):Lerp(Color3.fromRGB(120, 82, 44), 0.45)
	local h = (10 + rng() * 8) * scale
	local bend = v3((rng() - 0.5) * 4 * scale, 0, (rng() - 0.5) * 4 * scale)
	for i = 1, 5 do
		local t = i / 5
		local p = pos + v3(bend.X * t * t, h * t, bend.Z * t * t)
		Build.cyl(parent, CFrame.new(p) * CFrame.Angles(0, 0, (rng() - 0.5) * 0.2), h / 5 + 0.2, (1.3 - t * 0.5) * scale, trunkColor, Enum.Material.Wood)
	end
	local top = pos + v3(bend.X, h, bend.Z)
	for i = 1, 7 do
		local a = (i / 7) * math.pi * 2
		local len = (5 + rng() * 3) * scale
		local c = colors[(i % #colors) + 1]
		Build.ball(parent, CFrame.new(top + v3(math.cos(a) * len * 0.45, -0.3, math.sin(a) * len * 0.45)) * CFrame.Angles(0, -a, math.rad(-18)), v3(len, 0.4 * scale, 1.8 * scale), c, Enum.Material.LeafyGrass)
	end
	for _ = 1, 3 do
		local a = rng() * math.pi * 2
		Build.ball(parent, CFrame.new(top + v3(math.cos(a) * 1.2, -0.5, math.sin(a) * 1.2)), v3(1.1, 1.1, 1.1) * scale, Color3.fromRGB(120, 82, 44), Enum.Material.Wood)
	end
end

function Build.cypress(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number)
	local colors = Build.clusterColors(region)
	local trunkColor = Color3.fromHex(region.palette.rock):Lerp(Color3.fromRGB(78, 58, 40), 0.5)
	local h = (14 + rng() * 10) * scale
	Build.cyl(parent, CFrame.new(pos + v3(0, h * 0.45, 0)), h, 1.2 * scale, trunkColor, Enum.Material.Wood)
	for i = 1, 5 do
		local t = i / 5
		Build.ball(parent, CFrame.new(pos + v3(0, h * (0.35 + t * 0.58), 0)), v3((4.2 - t * 2.4) * scale, 4.4 * scale, (4.2 - t * 2.4) * scale), colors[((i + 1) % #colors) + 1]:Lerp(Color3.fromRGB(30, 62, 44), 0.3), Enum.Material.LeafyGrass)
	end
end

function Build.blossom(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number)
	local colors = Build.clusterColors(region)
	local trunkColor = Color3.fromHex(region.palette.rock):Lerp(Color3.fromRGB(94, 64, 46), 0.5)
	local h = (7 + rng() * 6) * scale
	Build.cyl(parent, CFrame.new(pos + v3(0, h * 0.5 - 0.6, 0)), h + 1.2, 1.25 * scale, trunkColor, Enum.Material.Wood)
	Build.canopy(parent, pos + v3(0, h - 0.3 * scale, 0), 5.2 * scale, { colors[2], colors[4], colors[1] }, rng, 5, Enum.Material.LeafyGrass)
	for _ = 1, 10 do
		local a = rng() * math.pi * 2
		local r = (2 + rng() * 4) * scale
		Build.ball(parent, CFrame.new(pos + v3(math.cos(a) * r, h + 1 + rng() * 4 * scale, math.sin(a) * r)), v3(0.5, 0.5, 0.5) * scale, Color3.fromHex(region.palette.accent), Enum.Material.Neon)
	end
end

function Build.crystalTree(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number)
	local colors = Build.clusterColors(region)
	local h = (10 + rng() * 8) * scale
	Build.cyl(parent, CFrame.new(pos + v3(0, h * 0.45, 0)), h, 1.0 * scale, Color3.fromRGB(42, 34, 54), Enum.Material.Slate)
	for i = 1, 7 do
		local a = rng() * math.pi * 2
		local up = h * (0.55 + rng() * 0.5)
		local len = (3 + rng() * 5) * scale
		Build.part({
			size = v3(0.9 * scale, len, 0.9 * scale),
			cf = CFrame.new(pos + v3(math.cos(a) * 1.2, up, math.sin(a) * 1.2)) * CFrame.Angles((rng() - 0.5) * 0.7, a, (rng() - 0.5) * 0.5),
			color = colors[(i % #colors) + 1],
			material = Enum.Material.Glass,
			transparency = 0.15,
			reflectance = 0.2,
		}, parent)
	end
	Build.glow(parent, CFrame.new(pos + v3(0, h * 0.9, 0)), v3(1.4, 1.4, 1.4) * scale, colors[4])
end

function Build.deadTree(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number, bone: boolean)
	local c = bone and Color3.fromRGB(206, 196, 170) or Color3.fromHex(region.palette.rock):Lerp(Color3.fromRGB(60, 48, 38), 0.6)
	local h = (10 + rng() * 8) * scale
	Build.cyl(parent, CFrame.new(pos + v3(0, h * 0.5, 0)), h, 1.1 * scale, c, bone and Enum.Material.Sandstone or Enum.Material.Wood)
	for _ = 1, 5 do
		local a = rng() * math.pi * 2
		local up = h * (0.5 + rng() * 0.45)
		Build.cyl(parent, CFrame.new(pos + v3(math.cos(a) * 1.8, up, math.sin(a) * 1.8)) * CFrame.Angles(0, -a, math.rad(52)), (3 + rng() * 4) * scale, 0.42 * scale, c, bone and Enum.Material.Sandstone or Enum.Material.Wood)
	end
end

function Build.reeds(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number)
	local colors = Build.clusterColors(region)
	for i = 1, 6 + math.floor(rng() * 5) do
		local a = rng() * math.pi * 2
		local off = v3(math.cos(a) * (1 + rng() * 3), 0, math.sin(a) * (1 + rng() * 3))
		local h = (2.5 + rng() * 3.5) * scale
		Build.cyl(parent, CFrame.new(pos + off + v3(0, h * 0.5, 0)), h, 0.16 * scale, colors[((i + 2) % #colors) + 1], Enum.Material.Grass)
		Build.ball(parent, CFrame.new(pos + off + v3(0, h + 0.2, 0)), v3(0.4, 0.8, 0.4), colors[4], Enum.Material.Neon)
	end
end

function Build.tree(kind: string, parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number)
	if kind == "meadow_broadleaf" or kind == "jungle_giant" then
		Build.broadleaf(parent, pos, region, rng, scale * (kind == "jungle_giant" and 1.8 or 1))
	elseif kind == "meadow_fern" or kind == "emerald_fern" or kind == "jungle_fern" or kind == "ember_fern" or kind == "glass_fern" or kind == "aura_fern" or kind == "prehistoric_tree_fern" then
		Build.fernTree(parent, pos, region, rng, scale)
	elseif kind == "valley_willow" or kind == "swamp_willow" or kind == "snow_willow" or kind == "shadow_willow" then
		Build.willow(parent, pos, region, rng, scale)
	elseif kind == "frozen_pine" or kind == "titan_pine" or kind == "storm_pine" or kind == "star_pine" then
		Build.pine(parent, pos, region, rng, scale, kind == "frozen_pine")
	elseif kind == "desert_palm" or kind == "sea_palm" or kind == "jungle_palm" then
		Build.palm(parent, pos, region, rng, scale)
	elseif kind == "coastal_cypress" or kind == "imperial_cypress" then
		Build.cypress(parent, pos, region, rng, scale)
	elseif kind == "wild_blossom" or kind == "blossom" or kind == "prism_bloom" or kind == "marble_bloom" or kind == "ghost_bloom" or kind == "celestial_blossom" or kind == "cloud_bloom" or kind == "drift_blossom" or kind == "static_bloom" or kind == "ice_bloom" then
		Build.blossom(parent, pos, region, rng, scale)
	elseif kind == "crystal_tree" then
		Build.crystalTree(parent, pos, region, rng, scale)
	elseif kind == "bone_tree" or kind == "basalt_spire" or kind == "mountain_thorn" or kind == "void_thorn" or kind == "desert_thorn" then
		Build.deadTree(parent, pos, region, rng, scale, kind == "bone_tree")
	elseif kind == "glow_reed" or kind == "thunder_reed" or kind == "giant_horsetail" or kind == "golden_laurel" or kind == "sun_obelisk" then
		Build.reeds(parent, pos, region, rng, scale * 1.2)
	else
		Build.broadleaf(parent, pos, region, rng, scale)
	end
end

-- Rocks / crystals / flora -------------------------------------------------
function Build.rockCluster(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number, count: number?)
	local base = Color3.fromHex(region.palette.rock)
	local moss = Color3.fromHex(region.palette.foliage)
	-- Sculpted mossy boulder mesh first, tinted to the region's rock colour.
	local rockSize = scale * (0.75 + rng() * 0.5)
	local biome = region and region.biome or nil
	local sculpted = Models.place("rock", parent, pos + v3(0, -0.35 * rockSize, 0), 5.0 * rockSize, rng() * math.pi * 2, base, biome)
	if sculpted then
		if rng() > 0.6 then
			local a = rng() * math.pi * 2
			Models.place("rock", parent, pos + v3(math.cos(a) * 4.2 * rockSize, -0.3 * rockSize, math.sin(a) * 4.2 * rockSize), 3.4 * rockSize, rng() * math.pi * 2, base, biome)
		end
		return
	end
	local n = count or (3 + math.floor(rng() * 4))
	for _ = 1, n do
		local r = (1.2 + rng() * 3.2) * scale
		local c = base:Lerp(Color3.new(1, 1, 1), rng() * 0.12)
		local p = Build.ball(parent, CFrame.new(pos + v3((rng() - 0.5) * 5 * scale, r * 0.35, (rng() - 0.5) * 5 * scale)) * CFrame.Angles(rng() * 3, rng() * 3, rng() * 3), v3(r * 2.2, r * 1.1, r * 1.8), c, Enum.Material.Rock)
		p.CastShadow = false
		if rng() > 0.55 then
			Build.ball(parent, CFrame.new(p.Position + v3(0, r * 0.55, 0)), v3(r * 1.4, r * 0.28, r * 1.1), moss, Enum.Material.LeafyGrass).CastShadow = false
		end
	end
end

-- Flowering shrub built from the sculpted bush mesh, tinted to the biome.
function Build.bushCluster(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number)
	local foliage = Color3.fromHex(region.palette.foliage)
	local accent = Color3.fromHex(region.palette.accent)
	local size = scale * (0.75 + rng() * 0.5)
	local sculpted = Models.place("bush", parent, pos + v3(0, -0.15 * size, 0), 5.0 * size, rng() * math.pi * 2, foliage, region and region.biome or nil)
	if sculpted then
		if rng() > 0.5 then
			local a = rng() * math.pi * 2
			Build.ball(parent, CFrame.new(pos + v3(math.cos(a) * 1.7 * size, 3.1 * size, math.sin(a) * 1.7 * size)), v3(0.8, 0.8, 0.8) * size, accent, Enum.Material.Neon).CastShadow = false
		end
		return
	end
	local r = 2.4 * scale
	Build.ball(parent, CFrame.new(pos + v3(0, r * 0.8, 0)), v3(r * 2.0, r * 1.5, r * 2.0), foliage, Enum.Material.LeafyGrass).CastShadow = false
	for i = 1, 3 do
		local a = i * 2.1 + rng()
		Build.ball(parent, CFrame.new(pos + v3(math.cos(a) * r * 0.8, r * (1.1 + 0.2 * i), math.sin(a) * r * 0.8)), v3(r * 0.9, r * 0.9, r * 0.9), accent, Enum.Material.Neon).CastShadow = false
	end
end

function Build.crystalCluster(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number, count: number?)
	local colors = Build.clusterColors(region)
	-- Sculpted crystal mesh first, tinted to the biome accent.
	local size = scale * (0.85 + rng() * 0.55)
	local sculpted = Models.place("crystal", parent, pos + v3(0, -0.4 * size, 0), 7.0 * size, rng() * math.pi * 2, colors[4], region and region.biome or nil)
	if sculpted then
		Build.glow(parent, CFrame.new(pos + v3(0, 1.4 * size, 0)), v3(1.2, 1.2, 1.2) * scale, colors[4])
		return
	end
	local n = count or (4 + math.floor(rng() * 5))
	for i = 1, n do
		local a = rng() * math.pi * 2
		local r = (0.6 + rng() * 2.4) * scale
		local h = (2.5 + rng() * 6) * scale
		Build.part({
			size = v3(r * 0.9, h, r * 0.9),
			cf = CFrame.new(pos + v3(math.cos(a) * r, h * 0.45, math.sin(a) * r)) * CFrame.Angles((rng() - 0.5) * 0.55, a, (rng() - 0.5) * 0.55),
			color = colors[(i % #colors) + 1],
			material = Enum.Material.Glass,
			transparency = 0.1,
			reflectance = 0.22,
			castShadow = false,
		}, parent)
	end
	Build.glow(parent, CFrame.new(pos + v3(0, 1.2, 0)), v3(1.2, 1.2, 1.2) * scale, colors[4])
end

function Build.flowerPatch(parent: Instance, pos: Vector3, region: any, rng: () -> number, count: number)
	local colors = { Build.tint(region.palette.accent), Build.tint(region.palette.ground2), Color3.fromRGB(255, 248, 221) }
	for i = 1, count do
		local a = rng() * math.pi * 2
		local r = rng() * 7
		local h = 0.6 + rng() * 1.2
		local p = pos + v3(math.cos(a) * r, 0, math.sin(a) * r)
		Build.cyl(parent, CFrame.new(p + v3(0, h * 0.5, 0)), h, 0.13, Color3.fromRGB(62, 96, 52), Enum.Material.Grass).CastShadow = false
		Build.ball(parent, CFrame.new(p + v3(0, h, 0)), v3(0.55, 0.35, 0.55), colors[(i % #colors) + 1], Enum.Material.Neon).CastShadow = false
	end
end

function Build.grassTuft(parent: Instance, pos: Vector3, region: any, rng: () -> number)
	local c = Color3.fromHex(region.palette.foliage)
	for i = 1, 3 do
		Build.part({ size = v3(0.18, 1.6 + rng(), 0.18), cf = CFrame.new(pos + v3((i - 2) * 0.3, 0.8, (rng() - 0.5) * 0.4)) * CFrame.Angles((rng() - 0.5) * 0.4, 0, (rng() - 0.5) * 0.4), color = c, material = Enum.Material.Grass, castShadow = false }, parent)
	end
end

function Build.ruinCluster(parent: Instance, pos: Vector3, region: any, rng: () -> number, scale: number)
	local mat = Enum.Material.Limestone
	if region.biome == "desert" then mat = Enum.Material.Sandstone end
	if region.biome == "snow" or region.biome == "titan" then mat = Enum.Material.Marble end
	if region.biome == "shadow" then mat = Enum.Material.Slate end
	local c = Color3.fromHex(region.palette.rock):Lerp(Color3.fromRGB(222, 214, 192), 0.45)
	for _ = 1, 3 do
		local h = (4 + rng() * 9) * scale
		local a = rng() * math.pi * 2
		local p = pos + v3(math.cos(a) * rng() * 8 * scale, 0, math.sin(a) * rng() * 8 * scale)
		Build.cyl(parent, CFrame.new(p + v3(0, h * 0.5, 0)), h, (1.5 + rng()) * scale, c, mat)
		if rng() > 0.4 then
			Build.cyl(parent, CFrame.new(p + v3(0, h + 0.8, 0)) * CFrame.Angles(0, 0, math.rad(90)), 3.5 * scale, 1.1 * scale, c, mat)
		end
	end
	if rng() > 0.35 then
		Build.box(parent, CFrame.new(pos + v3(0, 0.8, 0)) * CFrame.Angles(0, rng() * 3, (rng() - 0.5) * 0.3), v3(6, 1.6, 2.4) * scale, c, mat)
	end
end

function Build.lantern(parent: Instance, pos: Vector3, color: Color3, height: number?)
	local h = height or 7
	Build.cyl(parent, CFrame.new(pos + v3(0, h * 0.5, 0)), h, 0.4, Color3.fromRGB(42, 38, 42), Enum.Material.Metal)
	Build.box(parent, CFrame.new(pos + v3(0, h, 0)), v3(1.2, 1.2, 1.2), Color3.fromRGB(52, 44, 38), Enum.Material.Metal)
	local glow = Build.glow(parent, CFrame.new(pos + v3(0, h, 0)), v3(0.9, 0.9, 0.9), color)
	glow.Transparency = 0.05
end

function Build.banner(parent: Instance, pos: Vector3, colorA: Color3, colorB: Color3, height: number?)
	local h = height or 12
	Build.cyl(parent, CFrame.new(pos + v3(0, h * 0.5, 0)), h, 0.35, Color3.fromRGB(72, 58, 44), Enum.Material.Wood)
	local cloth = Build.box(parent, CFrame.new(pos + v3(0, h - 2.5, 0.25)), v3(2.8, 5.2, 0.12), colorA, Enum.Material.Fabric)
	cloth.CastShadow = false
	Build.box(parent, CFrame.new(pos + v3(0, h - 5.2, 0.25)), v3(2.9, 0.4, 0.16), colorB, Enum.Material.Fabric)
	Build.ball(parent, CFrame.new(pos + v3(0, h - 2.4, 0.36)), v3(0.8, 0.8, 0.2), colorB, Enum.Material.Neon)
	Build.ball(parent, CFrame.new(pos + v3(0, h + 0.25, 0)), v3(0.6, 0.6, 0.6), colorB, Enum.Material.Metal)
end

function Build.sign(parent: Instance, cf: CFrame, size: Vector2, text: string, bg: Color3, textColor: Color3)
	local board = Build.box(parent, cf, v3(size.X, size.Y, 0.3), bg, Enum.Material.WoodPlanks)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.TextColor3 = textColor
	label.TextScaled = true
	label.TextWrapped = true
	label.Parent = sg
	return board
end

function Build.roof(parent: Instance, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material?)
	local m = material or Enum.Material.ClayRoofTiles
	-- two overlapping slabs make a readable pitched silhouette
	local left = Build.wedge(parent, cf * CFrame.new(-size.X * 0.25, 0, 0) * CFrame.Angles(0, 0, math.rad(28)), v3(size.X * 0.55, size.Y, size.Z), color, m)
	local right = Build.wedge(parent, cf * CFrame.new(size.X * 0.25, size.Y * 0.5, 0) * CFrame.Angles(0, math.pi, math.rad(-28)), v3(size.X * 0.55, size.Y, size.Z), color, m)
	left.CastShadow = true
	right.CastShadow = true
end

return Build
