--!strict
-- Lazy Roblox Terrain generation. A full region (~3.4M voxels) writes in well
-- under a second on the target machine; water is written through the liquid
-- channel so coastlines and swamps are real terrain, not blue parts.

local Workspace = game:GetService("Workspace")
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Regions = require(game:GetService("ReplicatedStorage").Shared.Regions)

local Terrain = workspace.Terrain
local TerrainService = {}

local REGION_TOP = 112
local REGION_BOTTOM = -20
local HUB_TOP = 32
local HUB_BOTTOM = -8

TerrainService.generated = {}
TerrainService.visited = {}

local BIOME_MATERIALS: { [string]: { top: Enum.Material, sub: Enum.Material, rock: Enum.Material, path: Enum.Material } } = {
	meadow = { top = Enum.Material.Grass, sub = Enum.Material.Ground, rock = Enum.Material.Rock, path = Enum.Material.Cobblestone },
	valley = { top = Enum.Material.LeafyGrass, sub = Enum.Material.Ground, rock = Enum.Material.Rock, path = Enum.Material.Cobblestone },
	swamp = { top = Enum.Material.Mud, sub = Enum.Material.Ground, rock = Enum.Material.Slate, path = Enum.Material.Ground },
	jungle = { top = Enum.Material.LeafyGrass, sub = Enum.Material.Mud, rock = Enum.Material.Rock, path = Enum.Material.Ground },
	desert = { top = Enum.Material.Sand, sub = Enum.Material.Sandstone, rock = Enum.Material.Rock, path = Enum.Material.Sandstone },
	snow = { top = Enum.Material.Snow, sub = Enum.Material.Glacier, rock = Enum.Material.Rock, path = Enum.Material.Pavement },
	volcano = { top = Enum.Material.Basalt, sub = Enum.Material.Rock, rock = Enum.Material.CrackedLava, path = Enum.Material.Basalt },
	coast = { top = Enum.Material.Sand, sub = Enum.Material.Ground, rock = Enum.Material.Rock, path = Enum.Material.Cobblestone },
	prehistoric = { top = Enum.Material.Grass, sub = Enum.Material.Mud, rock = Enum.Material.Rock, path = Enum.Material.Ground },
	titan = { top = Enum.Material.Slate, sub = Enum.Material.Granite, rock = Enum.Material.Rock, path = Enum.Material.Pavement },
	thunder = { top = Enum.Material.Slate, sub = Enum.Material.Ground, rock = Enum.Material.Rock, path = Enum.Material.Pavement },
	crystal = { top = Enum.Material.Slate, sub = Enum.Material.Granite, rock = Enum.Material.Rock, path = Enum.Material.Pavement },
	empire = { top = Enum.Material.Grass, sub = Enum.Material.Limestone, rock = Enum.Material.Marble, path = Enum.Material.CeramicTiles },
	shadow = { top = Enum.Material.Slate, sub = Enum.Material.Ground, rock = Enum.Material.Basalt, path = Enum.Material.Slate },
	celestial = { top = Enum.Material.Snow, sub = Enum.Material.Slate, rock = Enum.Material.Glacier, path = Enum.Material.Pavement },
}

local function makeColumnArrays(sx: number, sy: number, sz: number)
	local mats = table.create(sx)
	local occ = table.create(sx)
	local liquid = table.create(sx)
	for x = 1, sx do
		mats[x] = table.create(sy)
		occ[x] = table.create(sy)
		liquid[x] = table.create(sy)
		for y = 1, sy do
			mats[x][y] = table.create(sz, Enum.Material.Air)
			occ[x][y] = table.create(sz, 0)
			liquid[x][y] = table.create(sz, 0)
		end
	end
	return mats, occ, liquid
end

-- Candy-bright terrain palette. Roblox terrain materials default to muted
-- real-world colours; the reference look is saturated toy-box green and warm
-- sand, so every material used by the hub and regions is recoloured once.
local TERRAIN_PALETTE: { [Enum.Material]: Color3 } = {
	-- Richer, less neon greens; warmer earth and deeper water so props and
	-- characters pop against the ground instead of washing into it.
	[Enum.Material.Grass] = Color3.fromRGB(80, 148, 72),
	[Enum.Material.LeafyGrass] = Color3.fromRGB(64, 124, 64),
	[Enum.Material.Ground] = Color3.fromRGB(212, 174, 114),
	[Enum.Material.Cobblestone] = Color3.fromRGB(226, 204, 158),
	[Enum.Material.Pavement] = Color3.fromRGB(238, 222, 182),
	[Enum.Material.Sand] = Color3.fromRGB(240, 212, 148),
	[Enum.Material.Sandstone] = Color3.fromRGB(230, 186, 116),
	[Enum.Material.Rock] = Color3.fromRGB(156, 146, 134),
	[Enum.Material.Slate] = Color3.fromRGB(118, 108, 124),
	[Enum.Material.Mud] = Color3.fromRGB(146, 106, 72),
	[Enum.Material.Snow] = Color3.fromRGB(244, 248, 255),
	[Enum.Material.Glacier] = Color3.fromRGB(188, 222, 244),
	[Enum.Material.Basalt] = Color3.fromRGB(88, 76, 90),
	[Enum.Material.Granite] = Color3.fromRGB(164, 148, 140),
	[Enum.Material.Limestone] = Color3.fromRGB(236, 220, 178),
	[Enum.Material.Marble] = Color3.fromRGB(248, 242, 230),
}

local paletteApplied = false

function TerrainService.applyPalette()
	if paletteApplied then return end
	paletteApplied = true
	for mat, color in TERRAIN_PALETTE do
		pcall(function()
			Terrain:SetMaterialColor(mat, color)
		end)
	end
	pcall(function()
		Terrain.WaterColor = Color3.fromRGB(44, 152, 196)
		Terrain.WaterTransparency = 0.08
		Terrain.WaterWaveSize = 0.12
		Terrain.WaterWaveSpeed = 6
		Terrain.WaterReflectance = 0.18
	end)
	-- Soft cumulus layer for depth against the skybox.
	pcall(function()
		local clouds = Terrain:FindFirstChildOfClass("Clouds")
		if not clouds then
			clouds = Instance.new("Clouds")
			;(clouds :: Clouds).Parent = Terrain
		end
		local c = clouds :: Clouds
		c.Coverage = 8.4
		c.Density = 0.45
		c.Color = Color3.fromRGB(255, 252, 246)
		c.Enabled = true
	end)
end

function TerrainService.hubHeight(x: number, z: number): number
	local edgeX = math.clamp((math.abs(x) - 300) / 160, 0, 1)
	local edgeZ = math.clamp((-z - 1060) / 180, 0, 1)
	local edge = math.min(1, edgeX + edgeZ)
	local n = math.noise(x * 0.012, z * 0.012)
	local h = 12 + edge * (4 + n * 7) + n * 0.5
	-- Kingdom terraces sit on a strict flat shelf.
	if math.abs(x) > 150 and math.abs(x) < 460 and z < -286 and z > -1160 then
		h = 12
	end
	return h
end

function TerrainService.generateHub(): Folder
	if TerrainService.generated.hub then return Workspace:FindFirstChild("DK_Hub") :: Folder end
	local sx, sz = 226, 340
	local minX, minZ = -452, -1360
	local region = Region3.new(Vector3.new(minX, HUB_BOTTOM, minZ), Vector3.new(minX + sx * 4, HUB_TOP, minZ + sz * 4)):ExpandToGrid(4)
	local mats, occ = makeColumnArrays(sx, 10, sz)
	local pathMaterial = Enum.Material.Cobblestone
	for x = 1, sx do
		local wx = minX + (x - 0.5) * 4
		for z = 1, sz do
			local wz = minZ + (z - 0.5) * 4
			local h = TerrainService.hubHeight(wx, wz)
			-- Carve the central road and plaza so it reads as a designed place.
			local onRoad = math.abs(wx) < 42 and wz > -1120
			local inPlaza = (wx * wx + (wz + 220) * (wz + 220)) < 190 * 190
			if onRoad or inPlaza then h = 12.0 end
			local top = pathMaterial
			if not (onRoad or inPlaza) then
				top = Enum.Material.Grass
			end
			for y = 1, 10 do
				local bottom = HUB_BOTTOM + (y - 1) * 4
				local o = math.clamp((h - bottom) / 4, 0, 1)
				if o > 0.001 then
					local m = top
					if bottom < 8 then m = Enum.Material.Ground end
					if bottom < 2 then m = Enum.Material.Rock end
					mats[x][y][z] = m
					occ[x][y][z] = o
				end
			end
		end
	end
	Terrain:WriteVoxels(region, 4, mats, occ)
	local folder = Instance.new("Folder")
	folder.Name = "DK_Hub"
	folder.Parent = Workspace
	TerrainService.generated.hub = true
	return folder
end

local function materialAt(region: any, x: number, _z: number, height: number, slope: number, localZ: number, pathDistance: number, waterLevel: number): Enum.Material
	local mats = BIOME_MATERIALS[region.biome] or BIOME_MATERIALS.meadow
	if pathDistance < region.terrain.pathWidth * 0.5 + 5 then
		return mats.path
	end
	if slope > 0.55 then return mats.rock end
	local n = math.noise(x * 0.035 + region.id * 3, localZ * 0.03)
	if n > 0.44 then return mats.sub end
	if region.biome == "coast" and height < waterLevel + 2.5 then return Enum.Material.Sand end
	if region.biome == "snow" and height > 58 then return Enum.Material.Glacier end
	if region.biome == "volcano" and height < region.terrain.base + 2 then return Enum.Material.CrackedLava end
	if region.biome == "empire" and n < -0.55 then return Enum.Material.Limestone end
	return mats.top
end

function TerrainService.generateRegion(regionId: number): boolean
	if TerrainService.generated[regionId] then return true end
	TerrainService.applyPalette()
	local region = Regions.get(regionId)
	local sx = Config.REGION_WIDTH / 4
	local sz = Config.REGION_LENGTH / 4
	local minX = -Config.REGION_WIDTH / 2
	local minZ = region.zStart
	local yCells = (REGION_TOP - REGION_BOTTOM) / 4
	local terrainRegion = Region3.new(Vector3.new(minX, REGION_BOTTOM, minZ), Vector3.new(minX + sx * 4, REGION_TOP, minZ + sz * 4)):ExpandToGrid(4)
	local mats, occ, liquid = makeColumnArrays(sx, yCells, sz)
	local waterLevel = region.terrain.waterLevel
	local hasWater = region.terrain.water or region.terrain.coast

	for x = 1, sx do
		local wx = minX + (x - 0.5) * 4
		for z = 1, sz do
			local wz = minZ + (z - 0.5) * 4
			local h = Regions.heightAt(regionId, wx, wz)
			local pathCenter = Regions.pathCenter(regionId, wz)
			local pathDistance = math.abs(wx - pathCenter)
			local hLeft = Regions.heightAt(regionId, wx - 2, wz)
			local hRight = Regions.heightAt(regionId, wx + 2, wz)
			local hDown = Regions.heightAt(regionId, wx, wz - 2)
			local hUp = Regions.heightAt(regionId, wx, wz + 2)
			local slope = math.max(math.abs(hRight - hLeft), math.abs(hUp - hDown)) / 4
			local topMaterial = materialAt(region, wx, wz, h, slope, wz - minZ, pathDistance, waterLevel)

			for y = 1, yCells do
				local bottom = REGION_BOTTOM + (y - 1) * 4
				local solid = math.clamp((h - bottom) / 4, 0, 1)
				if solid > 0.001 then
					local m = topMaterial
					if bottom < h - 6 then m = Enum.Material.Rock end
					if bottom < h - 22 then m = Enum.Material.Basalt end
					mats[x][y][z] = m
					occ[x][y][z] = solid
				end
				if hasWater and bottom <= waterLevel and bottom + 4 > h + 0.6 then
					liquid[x][y][z] = 1
				end
			end

			-- Lava lakes: solid glowing crust instead of water.
			if region.terrain.lava and h < region.terrain.base + 0.5 then
				local lavaY = math.floor((h - REGION_BOTTOM) / 4) + 1
				if lavaY >= 1 and lavaY <= yCells and occ[x][lavaY][z] < 0.01 then
					mats[x][lavaY][z] = Enum.Material.CrackedLava
					occ[x][lavaY][z] = 0.55
				end
			end
		end
	end

	Terrain:WriteVoxels(terrainRegion, 4, mats, occ)
	if hasWater then
		local liquidOk, liquidErr = pcall(function()
			Terrain:WriteVoxelChannels(terrainRegion, 4, { LiquidOccupancy = liquid })
		end)
		if not liquidOk then
			warn("[Terrain] water write failed:", liquidErr)
		end
	end
	TerrainService.generated[regionId] = true
	return true
end

function TerrainService.ensureHub()
	TerrainService.applyPalette()
	TerrainService.generateHub()
end

function TerrainService.clearRegion(regionId: number)
	local region = Regions.get(regionId)
	local r = Region3.new(Vector3.new(-Config.REGION_WIDTH / 2, REGION_BOTTOM, region.zStart), Vector3.new(Config.REGION_WIDTH / 2, REGION_TOP, region.zEnd))
	Terrain:FillRegion(r, 4, Enum.Material.Air)
	TerrainService.generated[regionId] = false
end

return TerrainService
