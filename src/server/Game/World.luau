--!strict
-- The wilderness: lazy per-region terrain/props/landmarks, nests with sleeping
-- guardians, server-authoritative egg ownership, pursuit, physical drops,
-- second-player theft with pursuit transfer, and carry-home egg handling.
--
-- Stealing is a RUN, Steal-an-Egg style: each grab stacks another egg in your
-- hands (up to Config.STOLEN_EGG_STACK_MAX), the pile slows you, grabbing wakes
-- the clutch guardian which roars and chases, bear traps can pin it, pressing
-- Drop hurls the whole pile on the ground, and crossing the region's safe line
-- banks every carried egg straight into your profile while the guard gives up.
-- One egg uid exists exactly once in the world or in a profile.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Regions = require(Shared.Regions)
local Families = require(Shared.Families)
local Species = require(Shared.Species)
local Eggs = require(Shared.Eggs)
local Rarities = require(Shared.Rarities)
local Util = require(Shared.Util)
local Net = require(Shared.Net)
local Models = require(Shared.Models)

local Build = require(script.Parent.Parent.World.Build)
local TerrainService = require(script.Parent.Parent.World.Terrain)
local Runtime = require(script.Parent.Runtime)
local Inventory = require(script.Parent.Inventory)
local Kingdoms = require(script.Parent.Kingdoms)
local Products = require(script.Parent.Products)
local Events = require(script.Parent.Events)
local Retention = require(script.Parent.Retention)

local World = {}
-- Hook set by Session for AnalyticsService onboarding funnel events.
World.onSteal = nil :: ((Player) -> ())?

type Guardian = {
	nestId: string,
	root: BasePart,
	home: Vector3,
	state: string,
	target: number?,
	speciesId: string,
	speed: number,
	size: number,
	wakeAt: number,
	stunUntil: number,
	stompAt: number,
	untargetable: { [number]: number },
	lastPosition: Vector3,
	roarAt: number,
}

type Nest = {
	id: string,
	regionId: number,
	familyId: string,
	position: Vector3,
	slot: number,
	egg: any?,
	guardian: Guardian,
	restockAt: number,
	model: Model,
	glowRing: BasePart?,
	prompt: ProximityPrompt?,
}

World.regionsReady = {}
World.nests = {} :: { [string]: Nest }
World.nestsByRegion = {} :: { [number]: { Nest } }
World.eggById = {} :: { [string]: any }
-- userId -> stack of carried eggs (1..Config.STOLEN_EGG_STACK_MAX)
World.carried = {} :: { [number]: { any } }
World.stealStreak = {} :: { [number]: number }
World.traps = {} :: { [string]: any }
World.trapCount = {} :: { [number]: number }
World.trapRestockAt = {} :: { [number]: number }
World.trapReadyAt = {} :: { [number]: number }
World.regionFolders = {}
World.divineEggs = {} :: { any }
World.divineOpen = false
World.divineWindow = { opensAt = 0, closesAt = 0, index = 0 }
World.playerEntries = {} :: { [number]: number }
World.cooldowns = {} :: { [number]: { [string]: number } }

local NESTS_PER_REGION = 4
local TICK = Config.GUARDIAN_TICK

local function now(): number
	return os.clock()
end

-- Props / landmarks ----------------------------------------------------------

local LANDMARK_COLORS = {
	windmill = Color3.fromRGB(226, 216, 196),
	waterfall = Color3.fromRGB(126, 214, 208),
	sunken_temple = Color3.fromRGB(118, 140, 104),
	colossus_tree = Color3.fromRGB(86, 138, 74),
	obelisk = Color3.fromRGB(240, 224, 178),
	ice_arch = Color3.fromRGB(168, 226, 244),
	caldera_forge = Color3.fromRGB(90, 74, 70),
	shipwreck = Color3.fromRGB(110, 86, 62),
	bone_bridge = Color3.fromRGB(214, 204, 180),
	titan_statue = Color3.fromRGB(150, 152, 142),
	storm_spire = Color3.fromRGB(96, 98, 128),
	crystal_palace = Color3.fromRGB(178, 148, 230),
	imperial_ruins = Color3.fromRGB(226, 212, 176),
	shadow_cathedral = Color3.fromRGB(66, 54, 88),
	astral_stair = Color3.fromRGB(206, 216, 236),
}

local function landmark(folder: Instance, region: any, pos: Vector3)
	local kind = region.landmark.kind
	local c = LANDMARK_COLORS[kind] or Color3.fromRGB(200, 192, 176)
	local glow = Color3.fromHex(region.palette.accent)
	local rng = Util.rng("landmark_" .. region.id)
	local rot = rng() * math.pi * 2
	local cf = CFrame.new(pos) * CFrame.Angles(0, rot, 0)

	if kind == "windmill" then
		Build.cyl(folder, cf * CFrame.new(0, 16, 0), 34, 10, c, Enum.Material.Plaster)
		Build.ball(folder, cf * CFrame.new(0, 35, 0), Vector3.new(15, 12, 15), Color3.fromRGB(150, 92, 66), Enum.Material.Slate)
		Build.box(folder, cf * CFrame.new(0, 26, 6.5), Vector3.new(3, 18, 0.6), Color3.fromRGB(120, 84, 58), Enum.Material.WoodPlanks)
		for i = 0, 3 do
			Build.box(folder, cf * CFrame.Angles(0, 0, i * math.pi / 2) * CFrame.new(0, 26, 7.2), Vector3.new(2.4, 17, 0.4), Color3.fromRGB(236, 228, 208), Enum.Material.Fabric)
		end
		Build.box(folder, cf * CFrame.new(0, 8, 7), Vector3.new(9, 14, 0.8), Color3.fromRGB(92, 64, 44), Enum.Material.Wood)
	elseif kind == "waterfall" then
		Build.ball(folder, cf * CFrame.new(0, 20, -6), Vector3.new(70, 46, 40), Color3.fromRGB(104, 108, 100), Enum.Material.Rock)
		for i = 0, 4 do
			local w = Build.part({ size = Vector3.new(18 - i * 2, 26, 2), cf = cf * CFrame.new(0, 26 - i * 5, 4 + i * 3), color = Color3.fromRGB(126, 214, 208), material = Enum.Material.Glass, transparency = 0.18 }, folder)
			w.CastShadow = false
		end
		Build.cyl(folder, cf * CFrame.new(0, 2, 26), 3, 34, Color3.fromRGB(104, 160, 170), Enum.Material.Glass)
		Build.glow(folder, cf * CFrame.new(0, 22, 6), Vector3.new(3, 3, 3), glow)
	elseif kind == "sunken_temple" then
		for i = 0, 4 do
			local h = 12 + (i % 2) * 10
			Build.cyl(folder, cf * CFrame.new(-14 + (i % 3) * 14, h * 0.5, (i // 3) * 12), h, 4, c, Enum.Material.Limestone)
		end
		Build.box(folder, cf * CFrame.new(0, 1.2, 0), Vector3.new(44, 2.4, 30), Color3.fromRGB(96, 110, 88), Enum.Material.Limestone)
		Build.wedge(folder, cf * CFrame.new(0, 12, 0), Vector3.new(30, 8, 18), c, Enum.Material.Limestone)
		Build.glow(folder, cf * CFrame.new(0, 5, 0), Vector3.new(2, 2, 2), glow)
	elseif kind == "colossus_tree" then
		local h = 90
		Build.cyl(folder, cf * CFrame.new(0, h * 0.5, 0), h, 22, Color3.fromRGB(96, 70, 46), Enum.Material.Wood)
		for i = 1, 8 do
			local a = i / 8 * math.pi * 2
			Build.cyl(folder, cf * CFrame.new(math.cos(a) * 8, 6, math.sin(a) * 8) * CFrame.Angles(0, -a, math.rad(64)), 26, 5, Color3.fromRGB(96, 70, 46), Enum.Material.Wood)
		end
		Build.canopy(folder, pos + Vector3.new(0, h, 0), 42, { Color3.fromRGB(74, 136, 66), Color3.fromRGB(96, 164, 78), Color3.fromRGB(58, 112, 58) }, rng, 8, Enum.Material.LeafyGrass)
		Build.glow(folder, cf * CFrame.new(0, 20, 14), Vector3.new(2.4, 2.4, 2.4), glow)
	elseif kind == "obelisk" then
		Build.box(folder, cf * CFrame.new(0, 2, 0), Vector3.new(16, 4, 16), Color3.fromRGB(150, 130, 96), Enum.Material.Sandstone)
		Build.part({ size = Vector3.new(6, 46, 6), cf = cf * CFrame.new(0, 27, 0) * CFrame.Angles(0, math.rad(45), 0), color = c, material = Enum.Material.Sandstone }, folder)
		Build.part({ size = Vector3.new(3.4, 8, 3.4), cf = cf * CFrame.new(0, 53, 0) * CFrame.Angles(0, math.rad(45), 0), color = glow, material = Enum.Material.Neon }, folder)
		for i = 1, 5 do
			Build.box(folder, cf * CFrame.new(0, 8 + i * 7, 3.2), Vector3.new(2.4, 1.2, 0.3), glow, Enum.Material.Neon)
		end
	elseif kind == "ice_arch" then
		for i = 0, 15 do
			local a = i / 16 * math.pi
			local p = cf * CFrame.new(math.cos(a) * 20, 4 + math.sin(a) * 22, 0)
			Build.part({ size = Vector3.new(5, 10, 5), cf = CFrame.new(p.Position) * CFrame.Angles(0, rot, a), color = c, material = Enum.Material.Ice, transparency = 0.15 }, folder)
		end
		Build.glow(folder, cf * CFrame.new(0, 26, 0), Vector3.new(2.4, 2.4, 2.4), glow)
	elseif kind == "caldera_forge" then
		Build.cyl(folder, cf * CFrame.new(0, 3, 0), 6, 40, Color3.fromRGB(72, 60, 58), Enum.Material.Basalt)
		Build.cyl(folder, cf * CFrame.new(0, 7, 0), 5, 26, Color3.fromRGB(240, 96, 40), Enum.Material.Neon)
		Build.box(folder, cf * CFrame.new(0, 14, -8), Vector3.new(20, 18, 6), Color3.fromRGB(84, 70, 66), Enum.Material.Basalt)
		Build.wedge(folder, cf * CFrame.new(0, 24, -8), Vector3.new(20, 8, 8), Color3.fromRGB(84, 70, 66), Enum.Material.Basalt)
		for i = 1, 4 do
			Build.box(folder, cf * CFrame.new(-8 + i * 4, 6.4, 4), Vector3.new(1, 6, 1), glow, Enum.Material.Neon)
		end
		Build.glow(folder, cf * CFrame.new(0, 8, 0), Vector3.new(3, 3, 3), Color3.fromRGB(255, 120, 60))
	elseif kind == "shipwreck" then
		Build.part({ size = Vector3.new(8, 6, 34), cf = cf * CFrame.new(4, 5, 0) * CFrame.Angles(0, 0, math.rad(14)), color = c, material = Enum.Material.WoodPlanks }, folder)
		for i = 1, 4 do
			Build.cyl(folder, cf * CFrame.new(4 + i, 8 + i, -10 + i * 6) * CFrame.Angles(math.rad(76), 0, math.rad(14)), 8, 1.2, Color3.fromRGB(84, 64, 44), Enum.Material.Wood)
		end
		Build.cyl(folder, cf * CFrame.new(-2, 18, -8), 24, 1.4, Color3.fromRGB(64, 50, 38), Enum.Material.Wood)
		Build.box(folder, cf * CFrame.new(-2, 24, -8), Vector3.new(1.4, 8, 5), Color3.fromRGB(60, 74, 66), Enum.Material.Fabric)
		Build.glow(folder, cf * CFrame.new(6, 10, 14), Vector3.new(1.8, 1.8, 1.8), Color3.fromRGB(255, 220, 140))
	elseif kind == "bone_bridge" then
		for i = 0, 5 do
			Build.ball(folder, cf * CFrame.new(0, 4 + math.sin(i / 5 * math.pi) * 8, -20 + i * 8), Vector3.new(4, 3, 4), c, Enum.Material.Sandstone)
			Build.box(folder, cf * CFrame.new(0, 6 + math.sin(i / 5 * math.pi) * 8, -20 + i * 8), Vector3.new(12, 1.4, 8), c, Enum.Material.Sandstone)
		end
		for side = -1, 1, 2 do
			Build.cyl(folder, cf * CFrame.new(side * 6, 10, 0) * CFrame.Angles(math.rad(90), 0, math.rad(18)), 16, 2, c, Enum.Material.Sandstone)
		end
	elseif kind == "titan_statue" then
		Build.ball(folder, cf * CFrame.new(0, 12, 0), Vector3.new(42, 40, 34), c, Enum.Material.Granite)
		Build.ball(folder, cf * CFrame.new(0, 42, 2), Vector3.new(20, 18, 20), c, Enum.Material.Granite)
		Build.ball(folder, cf * CFrame.new(0, 56, 2), Vector3.new(12, 10, 12), c, Enum.Material.Granite)
		for side = -1, 1, 2 do
			Build.ball(folder, cf * CFrame.new(side * 12, 54, 2), Vector3.new(1.4, 1.4, 1.4), glow, Enum.Material.Neon)
			Build.wedge(folder, cf * CFrame.new(side * 16, 34, -6) * CFrame.Angles(0, side > 0 and math.rad(-30) or math.rad(210), math.rad(12)), Vector3.new(26, 24, 2), c, Enum.Material.Granite)
		end
		Build.ball(folder, cf * CFrame.new(0, 26, 12), Vector3.new(4, 3, 3), c, Enum.Material.Granite)
	elseif kind == "storm_spire" then
		for i = 1, 6 do
			local h = i * 12
			Build.box(folder, cf * CFrame.new(0, h, 0) * CFrame.Angles(0, i * 0.4, math.rad(2)), Vector3.new(14 - i * 1.4, 13, 14 - i * 1.4), c, Enum.Material.Slate)
		end
		Build.cyl(folder, cf * CFrame.new(0, 80, 0), 8, 1.2, Color3.fromRGB(80, 82, 100), Enum.Material.Metal)
		Build.glow(folder, cf * CFrame.new(0, 78, 0), Vector3.new(3, 3, 3), Color3.fromRGB(244, 228, 85))
	elseif kind == "crystal_palace" then
		Build.cyl(folder, cf * CFrame.new(0, 3, 0), 6, 34, Color3.fromRGB(120, 104, 150), Enum.Material.Marble)
		for i = 0, 5 do
			local a = i / 6 * math.pi * 2
			local h = 16 + (i % 2) * 12
			Build.part({ size = Vector3.new(4, h, 4), cf = cf * CFrame.new(math.cos(a) * 14, h * 0.5 + 5, math.sin(a) * 14) * CFrame.Angles(math.rad(4), a, math.rad(4)), color = c, material = Enum.Material.Glass, transparency = 0.12, reflectance = 0.2 }, folder)
		end
		Build.part({ size = Vector3.new(8, 26, 8), cf = cf * CFrame.new(0, 18, 0), color = glow, material = Enum.Material.Glass, transparency = 0.2 }, folder)
		Build.glow(folder, cf * CFrame.new(0, 32, 0), Vector3.new(4, 4, 4), glow)
	elseif kind == "imperial_ruins" then
		for i = 0, 4 do
			Build.cyl(folder, cf * CFrame.new(-20 + i * 10, 9, -8 + (i % 2) * 12), 18, 3.4, c, Enum.Material.Marble)
		end
		Build.box(folder, cf * CFrame.new(0, 1.6, 0), Vector3.new(46, 3.2, 30), c, Enum.Material.Marble)
		Build.wedge(folder, cf * CFrame.new(0, 22, -10), Vector3.new(32, 8, 16), c, Enum.Material.Marble)
		Build.box(folder, cf * CFrame.new(0, 10, 8), Vector3.new(12, 2, 8), glow, Enum.Material.Marble)
		Build.glow(folder, cf * CFrame.new(0, 12, 8), Vector3.new(1.6, 1.6, 1.6), glow)
	elseif kind == "shadow_cathedral" then
		for x = -1, 1 do
			Build.box(folder, cf * CFrame.new(x * 14, 16, 0), Vector3.new(6, 32, 6), c, Enum.Material.Slate)
		end
		Build.wedge(folder, cf * CFrame.new(0, 26, 0) * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(18, 14, 34), c, Enum.Material.Slate)
		Build.cyl(folder, cf * CFrame.new(0, 4, 0), 4, 22, Color3.fromRGB(48, 40, 60), Enum.Material.Slate)
		Build.glow(folder, cf * CFrame.new(0, 8, 6), Vector3.new(2.4, 2.4, 2.4), glow)
	elseif kind == "astral_stair" then
		local _, stairYaw = cf:ToEulerAnglesYXZ()
		local __snapped = Models.placeBlender("Landmark_AstralStair", folder, cf.Position, 44, stairYaw, nil)
		if __snapped then
			if typeof(__snapped) == "Instance" and __snapped:IsA("Model") then Models.snapToGround(__snapped, cf.Position.Y, stairYaw) end
		else
			for i = 0, 11 do
				local a = i / 11 * math.pi * 0.9
				Build.box(folder, cf * CFrame.new(math.cos(a) * 18, i * 3.4, -math.sin(a) * 18) * CFrame.Angles(0, -a, 0), Vector3.new(12, 1.2, 7), c, Enum.Material.Marble)
				if i % 3 == 0 then
					Build.part({ size = Vector3.new(1.4, 6, 1.4), cf = cf * CFrame.new(math.cos(a) * 18 + 7, i * 3.4 + 3, -math.sin(a) * 18), color = glow, material = Enum.Material.Neon }, folder)
				end
			end
			Build.glow(folder, cf * CFrame.new(0, 42, 0), Vector3.new(4, 4, 4), glow)
		end
	else
		Build.ruinCluster(folder, pos, region, rng, 2)
	end
end

-- Region building -----------------------------------------------------------

local function regionFolder(regionId: number): Folder
	local existing = World.regionFolders[regionId]
	if existing then return existing end
	local f = Instance.new("Folder")
	f.Name = "Region_" .. regionId .. "_" .. Regions.get(regionId).name:gsub("%s", "")
	f.Parent = Workspace:FindFirstChild("DK_Wilderness") or Workspace
	World.regionFolders[regionId] = f
	return f
end

local function buildRegionProps(region: any, folder: Folder)
	local rng = Util.rng("props_" .. region.id)
	local t = region.terrain
	local trees = region.props.trees
	-- Trim redundant distant decorative filler in Regions 7-15 for mobile memory & part diet.
	local density = region.id >= 7 and 0.55 or 1.0
	local count = math.max(12, math.floor((Config.REGION_LENGTH / 46) * density))
	for i = 1, count do
		local z = region.zStart + 60 + (i - 1) * (Config.REGION_LENGTH - 120) / count + rng() * 30
		local side = (i % 2 == 0) and 1 or -1
		local x = Regions.pathCenter(region.id, z) + side * (t.pathWidth * 0.5 + 40 + rng() * 240)
		local y = Regions.heightAt(region.id, x, z)
		local kind = trees[(i - 1) % #trees + 1]
		Build.tree(kind, folder, Vector3.new(x, y, z), region, rng, 0.8 + rng() * 0.7)
	end
	for _ = 1, math.max(4, math.floor(region.props.rocks * density)) do
		local z = region.zStart + rng() * Config.REGION_LENGTH
		local x = Regions.pathCenter(region.id, z) + (rng() - 0.5) * 2 * (Config.REGION_WIDTH * 0.5 - 60)
		local y = Regions.heightAt(region.id, x, z)
		Build.rockCluster(folder, Vector3.new(x, y, z), region, rng, 0.7 + rng() * 1.2)
	end
	for _ = 1, math.max(2, math.floor(region.props.crystals * density)) do
		local z = region.zStart + rng() * Config.REGION_LENGTH
		local x = Regions.pathCenter(region.id, z) + (rng() - 0.5) * 2 * (Config.REGION_WIDTH * 0.5 - 80)
		local y = Regions.heightAt(region.id, x, z)
		Build.crystalCluster(folder, Vector3.new(x, y, z), region, rng, 0.6 + rng() * 1.1)
	end
	for _ = 1, math.max(4, math.floor((region.props.flowers / 6) * density)) do
		local z = region.zStart + rng() * Config.REGION_LENGTH
		local x = Regions.pathCenter(region.id, z) + (rng() - 0.5) * t.pathWidth * 1.3
		local y = Regions.heightAt(region.id, x, z)
		Build.flowerPatch(folder, Vector3.new(x, y, z), region, rng, region.id >= 7 and 3 or 5)
	end
	for _ = 1, math.max(5, math.floor((region.props.flowers / 5) * density)) do
		local z = region.zStart + rng() * Config.REGION_LENGTH
		local side = (rng() < 0.5) and -1 or 1
		local x = Regions.pathCenter(region.id, z) + side * (t.pathWidth * 0.5 + 8 + rng() * 70)
		local y = Regions.heightAt(region.id, x, z)
		Build.bushCluster(folder, Vector3.new(x, y, z), region, rng, 0.7 + rng() * 0.8)
	end
	for _ = 1, region.props.ruins do
		local z = region.zStart + rng() * Config.REGION_LENGTH
		local x = Regions.pathCenter(region.id, z) + (rng() - 0.5) * 2 * (Config.REGION_WIDTH * 0.4)
		local y = Regions.heightAt(region.id, x, z)
		Build.ruinCluster(folder, Vector3.new(x, y, z), region, rng, 0.7 + rng() * 0.8)
	end
	-- Landmark off the road.
	local lz = region.landmark.z
	local lx = Regions.pathCenter(region.id, lz) + region.landmark.xOffset
	local ly = Regions.heightAt(region.id, lx, lz)
	landmark(folder, region, Vector3.new(lx, ly, lz))
	-- Safe line: a low arch + glowing threshold stones, no barrier.
	local sz = region.safeZ
	local sx = Regions.pathCenter(region.id, sz)
	local sy = Regions.heightAt(region.id, sx, sz)
	local safe = Instance.new("Folder")
	safe.Name = "SafeLine"
	safe.Parent = folder
	for side = -1, 1, 2 do
		local px = sx + side * (region.terrain.pathWidth * 0.5 + 4)
		Build.cyl(safe, CFrame.new(px, sy + 7, sz), 15, 2.4, Color3.fromRGB(226, 214, 190), Enum.Material.Marble)
		Build.glow(safe, CFrame.new(px, sy + 15, sz), Vector3.new(1.6, 1.6, 1.6), Color3.fromHex(region.palette.accent))
		Build.wedge(safe, CFrame.new(px, sy + 15.4, sz) * CFrame.Angles(0, side > 0 and math.pi or 0, 0), Vector3.new(region.terrain.pathWidth + 12, 5, 1.4), Color3.fromRGB(226, 214, 190), Enum.Material.Marble)
	end
	Build.sign(safe, CFrame.new(sx, sy + 3.4, sz + 1) * CFrame.Angles(0, 0, 0), Vector2.new(20, 3.2), "SAFE GROUND", Color3.fromRGB(58, 52, 46), Color3.fromRGB(245, 232, 200))
	for i = -4, 4 do
		local px = sx + i * 7
		local py = Regions.heightAt(region.id, px, sz)
		Build.box(safe, CFrame.new(px, py + 0.4, sz), Vector3.new(5, 0.5, 2.2), (i % 2 == 0) and Color3.fromRGB(245, 232, 200) or Color3.fromRGB(196, 176, 140), Enum.Material.Pavement)
	end
end

function World.ensureRegion(regionId: number)
	if World.regionsReady[regionId] then return end
	World.regionsReady[regionId] = true
	task.spawn(function()
		local region = Regions.get(regionId)
		TerrainService.generateRegion(regionId)
		local folder = regionFolder(regionId)
		buildRegionProps(region, folder)
		for slot = 1, NESTS_PER_REGION do
			World.createNest(regionId, slot)
		end
	end)
end

function World.ensureAround(position: Vector3)
	local region = Regions.atZ(position.Z)
	World.ensureRegion(region.id)
	for _, id in { region.id - 1, region.id + 1 } do
		if id >= 1 and id <= 15 then
			World.ensureRegion(id)
		end
	end
end

-- Nests ---------------------------------------------------------------------

function World.nestPosition(regionId: number, slot: number): Vector3
	local region = Regions.get(regionId)
	local z = region.zStart + 260 + (slot - 1) * 500
	local x = Regions.pathCenter(regionId, z) + ((slot % 2 == 0) and 150 or -150)
	local y = Regions.heightAt(regionId, x, z)
	return Vector3.new(x, y, z)
end

local GOLD = Color3.fromRGB(255, 205, 96)
local WHITE_GOLD = Color3.fromRGB(255, 240, 200)
local SPARKLE_TEX = "rbxasset://textures/particles/sparkles_main.dds"
local WILD_EGG_SCALE = 1.4

local function groundSurfaceY(x: number, z: number, fallbackY: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	local hit = Workspace:Raycast(Vector3.new(x, fallbackY + 40, z), Vector3.new(0, -100, 0), params)
	if hit then
		return hit.Position.Y
	end
	return fallbackY
end

local function eggShell(model: Model): BasePart?
	local primary = model.PrimaryPart
	if primary and primary:IsA("BasePart") then
		return primary
	end
	local found = model:FindFirstChild("Shell", true)
	if found and found:IsA("BasePart") then
		return found
	end
	return model:FindFirstChildWhichIsA("BasePart", true)
end

-- Every nest egg is celestial: rarity sets the shell polish, gold trim, runes,
-- halo, sparkles and (for the rarest) a light pillar visible across the region.
-- The client EggFX module bobs the egg and pulses the star flare.
local function buildEggVisual(parent: Instance, speciesId: string, mutation: string?): Model
	local sp = Species.get(speciesId)
	local tier = Rarities.get(sp.rarity).tier
	local design = Eggs.design(speciesId)
	local mutInfo = Eggs.mutationInfo(mutation)
	local model = Instance.new("Model")
	model.Name = "Egg"
	model.Parent = parent
	model:SetAttribute("SpeciesId", speciesId)
	model:SetAttribute("Rarity", sp.rarity)
	model:SetAttribute("RarityTier", tier)
	if mutation then
		model:SetAttribute("Mutation", mutation)
	end
	CollectionService:AddTag(model, "DK_CelestialEgg")
	-- Section 6 size-tiered egg height scaled 1.4x for clearer wild-nest sightlines.
	local baseH = math.clamp(design.height, 0.8, 12.0)
	local h = baseH * WILD_EGG_SCALE
	local w = h * 0.72
	local shellMaterial = Enum.Material.SmoothPlastic
	if tier >= 7 then
		shellMaterial = Enum.Material.Glass
	elseif tier >= 5 then
		shellMaterial = Enum.Material.Marble
	end
	-- Always build a guaranteed-visible solid grounded 3D egg shell (using
	-- ReplicatedStorage/BlenderAssets Egg_* meshes when present).
	local blenderFolder = ReplicatedStorage:FindFirstChild("BlenderAssets")
	local sculpted: BasePart? = nil
	if blenderFolder and (blenderFolder:FindFirstChild("Egg_Medium") or blenderFolder:FindFirstChild("Egg_Small") or blenderFolder:FindFirstChild("Egg_Tiny")) then
		sculpted = Models.egg(model, Vector3.zero, h, design.shellColor, tier < 4, baseH)
	end
	local body: BasePart
	if sculpted then
		body = sculpted
		if sculpted.Name == "EggRoot" then
			if tier >= 5 then
				for _, d in model:GetDescendants() do
					if d:IsA("BasePart") and d ~= sculpted and d.Transparency < 0.95 then
						local lower = string.lower(d.Name)
						if not lower:find("nest", 1, true) and not lower:find("rock", 1, true) then
							d.Reflectance = 0.14
						end
					end
				end
			end
		else
			body.Name = "Shell"
			body.Transparency = 0
			if tier >= 5 then body.Reflectance = 0.14 end
		end
	else
		local ball = Build.ball(model, CFrame.new(0, h * 0.5, 0), Vector3.new(w, h, w), design.shellColor, shellMaterial)
		ball.Name = "Shell"
		ball.Transparency = 0
		if tier >= 5 then ball.Reflectance = 0.14 end
		body = ball
	end
	model.PrimaryPart = body
	-- Trim: polished colour bands low, subtle gold accents high.
	for i = 1, (sculpted and 0 or design.bandCount) do
		local y = h * (i / (design.bandCount + 1))
		local bandColor
		if tier >= 4 then
			bandColor = GOLD:Lerp(design.accentColor, (i % 3) * 0.18)
		else
			bandColor = (i % 2 == 0) and design.bandColor or design.accentColor
		end
		local band = Build.part({
			size = Vector3.new(w * 1.02, h * 0.055, w * 1.02),
			cf = CFrame.new(0, y, 0),
			color = bandColor,
			material = Enum.Material.SmoothPlastic,
			shape = Enum.PartType.Ball,
		}, model)
		band.Name = "Band"
	end
	-- Rune studs around the shell for Rare and above (procedural fallback only).
	if tier >= 3 and not sculpted then
		for i = 1, 4 do
			local a = i / 4 * math.pi * 2
			local rune = Build.part({
				size = Vector3.new(0.14, h * 0.16, 0.42),
				cf = CFrame.new(math.cos(a) * w * 0.5, h * 0.52, math.sin(a) * w * 0.5) * CFrame.Angles(0, -a, 0),
				color = GOLD,
				material = Enum.Material.SmoothPlastic,
			}, model)
			rune.Name = "Rune"
		end
	end
	for i = 1, (sculpted and 0 or math.min(5, design.spotCount)) do
		local a = (i / 5) * math.pi * 2
		Build.ball(model, CFrame.new(math.cos(a) * w * 0.42, h * 0.45 + math.sin(a * 1.7) * h * 0.24, math.sin(a) * w * 0.42), Vector3.new(w * 0.14, w * 0.14, w * 0.14), design.accentColor, Enum.Material.SmoothPlastic)
	end
	-- Rising white-gold sparkles, brighter with rarity.
	local sparkAnchor = Build.part({ name = "SparkAnchor", size = Vector3.new(0.2, 0.2, 0.2), cf = CFrame.new(0, h * 0.7, 0), color = Color3.new(1, 1, 1), transparency = 1 }, model)
	local spark = Instance.new("ParticleEmitter")
	spark.Name = "CelestialSparkle"
	spark.Texture = SPARKLE_TEX
	spark.Color = ColorSequence.new(tier >= 4 and WHITE_GOLD or design.accentColor, design.accentColor)
	spark.LightEmission = 1
	spark.LightInfluence = 0
	spark.Rate = 1.5 + tier * 1.6
	spark.Lifetime = NumberRange.new(0.8, 1.8)
	spark.Speed = NumberRange.new(0.4, 1.4)
	spark.SpreadAngle = Vector2.new(60, 60)
	spark.Acceleration = Vector3.new(0, 2.2, 0)
	spark.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7 + tier * 0.08),
		NumberSequenceKeypoint.new(0.5, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	spark.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
	spark.ZOffset = 1
	spark.Parent = sparkAnchor
	-- Halo mist around the shell for Mythical+ eggs.
	if tier >= 5 then
		local mist = Instance.new("ParticleEmitter")
		mist.Name = "CelestialMist"
		mist.Texture = SPARKLE_TEX
		mist.Color = ColorSequence.new(GOLD:Lerp(WHITE_GOLD, 0.4))
		mist.LightEmission = 0.8
		mist.LightInfluence = 0
		mist.Rate = 6
		mist.Lifetime = NumberRange.new(1.2, 2.4)
		mist.Speed = NumberRange.new(0.2, 0.8)
		mist.SpreadAngle = Vector2.new(180, 180)
		mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0) })
		mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
		mist.Parent = sparkAnchor
	end
	-- Rare+ eggs project a rarity-tinted beacon pillar so players spot valuable
	-- nests from across the region (Steal-an-Egg sightline pop).
	if tier >= 3 then
		local pillarW = tier >= 8 and 2.8 or (tier >= 6 and 2.2 or (1.3 + (tier - 3) * 0.25))
		local pillarH = tier >= 8 and (h * 16) or (tier >= 6 and (h * 14) or (h * (7 + tier)))
		local pillarCol = mutInfo and Color3.fromHex(mutInfo.outlineHex)
			or (tier >= 8 and Color3.fromRGB(255, 250, 220) or (tier >= 6 and GOLD or design.accentColor))
		local pillarTrans = math.clamp(0.90 - (tier - 3) * 0.025 - (mutInfo and 0.05 or 0), 0.76, 0.90)
		local pillar = Build.part({
			name = "LightPillar",
			size = Vector3.new(pillarW, pillarH, pillarW),
			cf = CFrame.new(0, pillarH * 0.5, 0),
			color = pillarCol,
			material = Enum.Material.Neon,
			transparency = pillarTrans,
			castShadow = false,
		}, model)
		pillar.CanCollide = false
		pillar.CanTouch = false
		pillar.CanQuery = false
	end
	if tier >= 5 then
		local light = Instance.new("PointLight")
		light.Name = "CelestialLight"
		light.Color = tier >= 8 and WHITE_GOLD or GOLD
		light.Brightness = 0.8 + tier * 0.15
		light.Range = math.min(18, 10 + tier)
		light.Shadows = false
		light.Parent = body
		CollectionService:AddTag(light, "DK_DecorLight")
	end
	if mutInfo then
		local mutColor = Color3.fromHex(mutInfo.colorHex)
		local outlineColor = Color3.fromHex(mutInfo.outlineHex)
		local particleColor = Color3.fromHex(mutInfo.particleHex)
		if body.Name == "EggRoot" then
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and d ~= body and d.Transparency < 0.95 then
					local lower = string.lower(d.Name)
					if not lower:find("nest", 1, true) and not lower:find("rock", 1, true) then
						d.Color = d.Color:Lerp(mutColor, 0.45)
					end
				end
			end
		else
			body.Color = body.Color:Lerp(mutColor, 0.45)
		end
		local hl = Instance.new("Highlight")
		hl.Name = "MutationHighlight"
		hl.FillColor = mutColor
		hl.FillTransparency = 0.62
		hl.OutlineColor = outlineColor
		hl.OutlineTransparency = 0.05
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = model
		local mutVfx = Instance.new("ParticleEmitter")
		mutVfx.Name = "MutationVFX"
		mutVfx.Texture = SPARKLE_TEX
		mutVfx.Color = ColorSequence.new(outlineColor, particleColor)
		mutVfx.LightEmission = 1
		mutVfx.LightInfluence = 0
		mutVfx.Rate = 10
		mutVfx.Lifetime = NumberRange.new(0.7, 1.5)
		mutVfx.Speed = NumberRange.new(1.0, 2.6)
		mutVfx.SpreadAngle = Vector2.new(90, 90)
		mutVfx.Acceleration = Vector3.new(0, 3.0, 0)
		mutVfx.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9),
			NumberSequenceKeypoint.new(0.5, 0.6),
			NumberSequenceKeypoint.new(1, 0),
		})
		mutVfx.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.08), NumberSequenceKeypoint.new(1, 1) })
		mutVfx.Parent = sparkAnchor
		local mLight = Instance.new("PointLight")
		mLight.Name = "MutationLight"
		mLight.Color = mutColor
		mLight.Brightness = 1.6
		mLight.Range = 16
		mLight.Shadows = false
		mLight.Parent = body
		CollectionService:AddTag(mLight, "DK_DecorLight")
		local bb = Instance.new("BillboardGui")
		bb.Name = "MutationBadge"
		bb.Size = UDim2.fromOffset(118, 26)
		bb.StudsOffset = Vector3.new(0, h * 0.65 + 1.8, 0)
		bb.MaxDistance = 120
		bb.AlwaysOnTop = false
		bb.Adornee = body
		local pill = Instance.new("Frame")
		pill.Size = UDim2.fromScale(1, 1)
		pill.BackgroundColor3 = Color3.fromRGB(20, 16, 30)
		pill.BackgroundTransparency = 0.14
		pill.Parent = bb
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 13)
		c.Parent = pill
		local st = Instance.new("UIStroke")
		st.Color = outlineColor
		st.Thickness = 2
		st.Parent = pill
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBlack
		lbl.Text = mutInfo.label
		lbl.TextColor3 = outlineColor
		lbl.TextScaled = true
		lbl.Parent = pill
		bb.Parent = body
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CastShadow = false
			if not d.CanCollide and not d:FindFirstChildWhichIsA("ProximityPrompt") then
				d.CanTouch = false
				d.CanQuery = false
			end
		end
	end
	return model
end

function World.createNest(regionId: number, slot: number)
	local id = "n" .. regionId .. "_" .. slot
	if World.nests[id] then return World.nests[id] end
	local region = Regions.get(regionId)
	local rawPos = World.nestPosition(regionId, slot)
	local surfaceY = groundSurfaceY(rawPos.X, rawPos.Z, rawPos.Y)
	local pos = Vector3.new(rawPos.X, surfaceY, rawPos.Z)
	local families = {}
	for _, family in Families.List do
		if family.regionId == regionId then table.insert(families, family) end
	end
	local family = families[(slot - 1) % math.max(1, #families) + 1]
	local folder = regionFolder(regionId)
	local model = Instance.new("Model")
	model.Name = "Nest_" .. id
	model.Parent = folder

	local rng = Util.rng("nest_" .. id)
	-- Dark earthy contact apron seated flush under NestPad to blend into terrain.
	local apron = Build.cyl(model, CFrame.new(pos + Vector3.new(0, 0.14, 0)), 0.28, 26.5, Color3.fromRGB(58, 46, 32), Enum.Material.Ground)
	apron.Name = "NestApron"
	apron.CastShadow = false; apron.CanCollide = false; apron.CanTouch = false; apron.CanQuery = false
	-- Strictly horizontal nest bowl seated flush on terrain (zero pitch/roll; yaw only).
	local pad = Build.cyl(model, CFrame.new(pos + Vector3.new(0, 0.35, 0)), 0.7, 20, Color3.fromRGB(74, 58, 40), Enum.Material.Ground)
	pad.Name = "NestPad"
	local bed = Build.cyl(model, CFrame.new(pos + Vector3.new(0, 0.62, 0)), 0.52, 14.5, Color3.fromRGB(92, 74, 50), Enum.Material.Ground)
	bed.Name = "NestBed"
	-- Subtle rarity-colored shimmer ring inside the nest bowl (pulsed by client EggFX).
	local glowRing = Build.cyl(model, CFrame.new(pos + Vector3.new(0, 0.68, 0)), 0.16, 15.2, Color3.fromHex(family.palette[2]), Enum.Material.Neon)
	glowRing.Name = "NestGlowRing"
	glowRing.Transparency = 0.62
	glowRing.CanCollide = false
	glowRing.CanQuery = false
	glowRing.CastShadow = false
	-- Woven rim branches and stones around the flat bowl.
	for i = 1, 12 do
		local a = i / 12 * math.pi * 2
		local r = 7.4 + rng() * 1.6
		local twig = Build.cyl(model, CFrame.new(pos + Vector3.new(math.cos(a) * r, 0.78, math.sin(a) * r)) * CFrame.Angles(0, -a, math.rad(82 + rng() * 8)), 7.5 + rng() * 3, 0.65, Color3.fromRGB(96, 72, 48), Enum.Material.Wood)
		twig.CastShadow = false; twig.CanCollide = false; twig.CanTouch = false; twig.CanQuery = false
	end
	for _ = 1, 9 do
		local a = rng() * math.pi * 2
		local r = 9.2 + rng() * 2.4
		local st = Build.ball(model, CFrame.new(pos + Vector3.new(math.cos(a) * r, 0.52, math.sin(a) * r)), Vector3.new(2 + rng() * 1.8, 1.1, 2 + rng() * 1.8), Color3.fromRGB(128, 122, 108):Lerp(Color3.fromRGB(88, 84, 74), rng()), Enum.Material.Limestone)
		st.CastShadow = false; st.CanCollide = false; st.CanTouch = false; st.CanQuery = false
	end
	-- Perch rocks for the guardian.
	for _ = 1, 3 do
		local a = rng() * math.pi * 2
		local perch = Build.ball(model, CFrame.new(pos + Vector3.new(math.cos(a) * 14, 1.1, math.sin(a) * 14)), Vector3.new(5 + rng() * 3, 2.8 + rng() * 1.8, 5 + rng() * 3), Color3.fromRGB(104, 100, 92), Enum.Material.Slate)
		perch.CastShadow = false; perch.CanTouch = false; perch.CanQuery = false
	end
	-- Natural Region 1 nest framing: 4 low mossy river boulders, 2 wildflower
	-- clusters, and 3 well-spaced Blender trees on the back/flank (+Z) arc so
	-- the direct -Z / road escape path stays 100% clear.
	if regionId == 1 then
		local roadDirX = (pos.X > Regions.pathCenter(regionId, pos.Z)) and 1 or -1
		local boulderAngles = { 0.35, 1.15, 2.05, 2.85 }
		for bi, ba in ipairs(boulderAngles) do
			local bx = pos.X + math.cos(ba) * (14.5 + (bi % 2) * 2.5)
			local bz = pos.Z + math.sin(ba) * (14.5 + (bi % 2) * 2.5)
			local by = groundSurfaceY(bx, bz, surfaceY)
			local bCol = (bi % 2 == 0) and Color3.fromRGB(108, 114, 98) or Color3.fromRGB(124, 118, 104)
			local boulder = Build.ball(model, CFrame.new(bx, by + 0.85, bz), Vector3.new(4.8 + (bi % 2) * 1.4, 2.4 + (bi % 2) * 0.6, 4.4), bCol, Enum.Material.Limestone)
			boulder.CastShadow = false; boulder.CanCollide = false; boulder.CanTouch = false; boulder.CanQuery = false
		end
		local flowerOffsets = { Vector3.new(roadDirX * 13.5, 0, 5.5), Vector3.new(-roadDirX * 12.5, 0, 8.5) }
		for _, fOff in ipairs(flowerOffsets) do
			local fx, fz = pos.X + fOff.X, pos.Z + fOff.Z
			local fy = groundSurfaceY(fx, fz, surfaceY)
			Build.flowerPatch(model, Vector3.new(fx, fy, fz), region, rng, 4)
		end
		local treeArc = {
			Vector3.new(roadDirX * 22, 0, 14),
			Vector3.new(0, 0, 26),
			Vector3.new(-roadDirX * 20, 0, 18),
		}
		for ti, tOff in ipairs(treeArc) do
			local tx, tz = pos.X + tOff.X, pos.Z + tOff.Z
			local ty = groundSurfaceY(tx, tz, surfaceY)
			local tree = Models.place("tree", model, Vector3.new(tx, ty, tz), 13.5 + ti * 1.4, rng() * math.pi * 2, Color3.fromRGB(82, 168, 72), "meadow")
			if tree then
				for _, td in tree:GetDescendants() do
					if td:IsA("BasePart") then
						td.CastShadow = false
						td.CanTouch = false
						td.CanQuery = false
					end
				end
			end
		end
	end
	-- Family banner and nameplate anchored cleanly beside the nest.
	Build.banner(model, pos + Vector3.new(-11, 0, -8), Color3.fromHex(family.palette[1]), Color3.fromHex(family.palette[2]), 10)
	Build.sign(model, CFrame.new(pos + Vector3.new(0, 2.6, 12)) * CFrame.Angles(0, math.pi, 0), Vector2.new(14, 2.4), family.name .. "  ·  " .. family.guardianName, Color3.fromRGB(52, 46, 40), Color3.fromRGB(240, 226, 196))

	local eggHolder = Instance.new("Folder")
	eggHolder.Name = "Eggs"
	eggHolder.Parent = model

	-- Guardian root marker (visuals are built by the client from species data).
	local guardSurfaceY = groundSurfaceY(pos.X + 10, pos.Z + 10, surfaceY)
	local guardHome = Vector3.new(pos.X + 10, guardSurfaceY + 2, pos.Z + 10)
	local guardianRoot = Build.part({
		name = "GuardianRoot",
		size = Vector3.new(4, 4, 4),
		cf = CFrame.new(guardHome + Vector3.new(0, 2, 0)),
		color = Color3.new(1, 1, 1),
		transparency = 1,
		material = Enum.Material.SmoothPlastic,
	}, model)
	guardianRoot.CanCollide = false
	guardianRoot.CanQuery = false

	local guardianSpecies = Species.forFamily(family.id)[1]
	guardianRoot:SetAttribute("SpeciesId", guardianSpecies.id)
	guardianRoot:SetAttribute("NestId", id)
	guardianRoot:SetAttribute("GuardianState", "sleep")
	CollectionService:AddTag(guardianRoot, "DK_DragonRig")
	local guardian: Guardian = {
		nestId = id,
		root = guardianRoot,
		home = guardHome,
		state = "sleep",
		target = nil,
		speciesId = guardianSpecies.id,
		speed = Config.GUARDIAN_BASE_SPEED + region.difficulty * 0.5 + (family.guardianSpeed - 20) * 0.4,
		size = family.guardianSize,
		wakeAt = 0,
		stunUntil = 0,
		stompAt = 0,
		untargetable = {},
		lastPosition = pos,
		roarAt = 0,
	}

	local nest: Nest = {
		id = id,
		regionId = regionId,
		familyId = family.id,
		position = pos,
		slot = slot,
		egg = nil,
		guardian = guardian,
		restockAt = 0,
		model = model,
		glowRing = glowRing,
		prompt = nil,
	}
	World.nests[id] = nest
	World.nestsByRegion[regionId] = World.nestsByRegion[regionId] or {}
	table.insert(World.nestsByRegion[regionId], nest)
	World.restockNest(nest, true)

	local promptAnchor = Build.part({
		name = "StealAnchor",
		size = Vector3.new(2, 2, 2),
		cf = CFrame.new(pos + Vector3.new(0, 3, 0)),
		color = Color3.new(1, 1, 1),
		transparency = 1,
	}, model)
	promptAnchor.CanCollide = false
	promptAnchor.CanQuery = false
	local stealPrompt = Instance.new("ProximityPrompt")
	stealPrompt.ActionText = "Steal Egg"
	stealPrompt.ObjectText = family.guardianName .. "'s Clutch"
	stealPrompt.HoldDuration = 0.7
	stealPrompt.MaxActivationDistance = Config.STEAL_RADIUS + 8
	stealPrompt.RequiresLineOfSight = false
	stealPrompt.Parent = promptAnchor
	stealPrompt.Triggered:Connect(function(player)
		World.steal(player, id)
	end)
	nest.prompt = stealPrompt
	return nest
end

function World.restockNest(nest: Nest, immediate: boolean, forcedRng: (() -> number)?)
	if nest.egg then return end
	if not immediate and now() < nest.restockAt then return end
	local family = Families.get(nest.familyId)
	local rng = forcedRng or Util.rng(nest.id .. "_" .. tostring(math.floor(now())))
	local species = Species.randomForFamily(family.id, rng, Products.serverLuckMultiplier() * Retention.serverLuckMultiplier())
	local mutation = Events.rollEggMutation(rng)
	local holder = nest.model:FindFirstChild("Eggs") :: Folder
	local visual = buildEggVisual(holder, species.id, mutation)
	local design = Eggs.design(species.id)
	local tier = Rarities.get(species.rarity).tier
	local mutInfo = Eggs.mutationInfo(mutation)
	local baseH = math.clamp(design.height, 0.8, 12.0)
	local h = baseH * WILD_EGG_SCALE
	local surfaceY = groundSurfaceY(nest.position.X, nest.position.Z, nest.position.Y)
	local nestTopY = surfaceY + 0.88
	local targetY = nestTopY - 0.18
	local eggYaw = math.rad(18)
	visual:PivotTo(CFrame.new(nest.position.X, targetY + h * 0.5, nest.position.Z) * CFrame.Angles(0, eggYaw, 0))
	Models.snapToGround(visual, targetY, eggYaw)
	if nest.glowRing then
		nest.glowRing.Color = mutInfo and Color3.fromHex(mutInfo.outlineHex) or design.accentColor
		nest.glowRing.Transparency = math.clamp(0.60 - tier * 0.055 - (mutation and 0.14 or 0), 0.18, 0.60)
		nest.glowRing:SetAttribute("RarityTier", tier)
		nest.glowRing:SetAttribute("Mutated", mutation ~= nil)
	end
	if nest.regionId == 1 then
		local bboxCF, bboxSize = visual:GetBoundingBox()
		local minY = bboxCF.Position.Y - bboxSize.Y * 0.5
		local maxY = bboxCF.Position.Y + bboxSize.Y * 0.5
		print(string.format("[World] NestEgg %s (%s) Y=[%.2f..%.2f] groundY=%.2f targetY=%.2f", nest.id, species.id, minY, maxY, surfaceY, targetY))
	end
	local egg = {
		uid = Util.uid("egg"),
		speciesId = species.id,
		familyId = family.id,
		rarity = species.rarity,
		sizeClass = species.sizeClass,
		mutation = mutation,
		nestId = nest.id,
		regionId = nest.regionId,
		model = visual,
		carrier = nil,
		grounded = false,
		secured = false,
	}
	nest.egg = egg
	World.eggById[egg.uid] = egg
	Net.broadcast(Net.EV.WORLD_EGG, {
		action = "spawn",
		nestId = nest.id,
		egg = { uid = egg.uid, speciesId = egg.speciesId, rarity = egg.rarity, sizeClass = egg.sizeClass, mutation = egg.mutation, position = nest.position },
	})
end

-- Guardian behaviour ---------------------------------------------------------

local function guardianTargetPosition(guardian: Guardian): Vector3?
	if not guardian.target then return nil end
	local player = Players:GetPlayerByUserId(guardian.target)
	if not player or not player.Character then return nil end
	local root = player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position or nil
end

local GUARDIAN_BROADCAST_RADIUS_SQ = 350 * 350

local function sendGuardianUpdate(guardian: Guardian, payload: any, alwaysTarget: boolean)
	local pos = payload.position or (guardian.root and guardian.root.Position)
	if not pos then return end
	local targetId = alwaysTarget and guardian.target or nil
	for _, plr in Players:GetPlayers() do
		local shouldSend = (targetId ~= nil and plr.UserId == targetId)
		if not shouldSend then
			local char = plr.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				local d = hrp.Position - pos
				if (d.X * d.X + d.Y * d.Y + d.Z * d.Z) <= GUARDIAN_BROADCAST_RADIUS_SQ then
					shouldSend = true
				end
			end
		end
		if shouldSend then
			Net.send(plr, Net.EV.GUARDIAN, payload)
		end
	end
end

local function setGuardianState(guardian: Guardian, state: string)
	if guardian.state == state then return end
	guardian.state = state
	if guardian.root and guardian.root.Parent then
		guardian.root:SetAttribute("GuardianState", state)
	end
	sendGuardianUpdate(guardian, {
		nestId = guardian.nestId,
		state = state,
		position = guardian.root.Position,
		target = guardian.target,
	}, true)
end

-- Carried eggs: one STACK per player ----------------------------------------

function World.carriedEggs(userId: number): { any }
	return World.carried[userId] or {}
end

local function carriedCount(userId: number): number
	return #(World.carried[userId] or {})
end

local function cargoPayload(userId: number): any
	local stack = World.carried[userId] or {}
	local list = {}
	local allSafe = #stack > 0
	for _, egg in stack do
		if not egg.safeCleared then allSafe = false end
		table.insert(list, { uid = egg.uid, speciesId = egg.speciesId, rarity = egg.rarity, sizeClass = egg.sizeClass, mutation = egg.mutation })
	end
	return { eggs = list, count = #list, safe = allSafe, traps = World.trapCount[userId] or Config.BEAR_TRAP_COUNT, streak = World.stealStreak[userId] or 0 }
end

local function sendCargo(player: Player)
	Net.send(player, Net.EV.CARGO, cargoPayload(player.UserId))
end

-- Where each carried egg sits in the runner's hands in front of their chest.
local function holdCFrame(rootCF: CFrame, index: number, total: number): CFrame
	if total <= 1 then
		return rootCF
			* CFrame.new(0, 0.35, -2.05)
			* CFrame.Angles(math.rad(-10), 0, 0)
	end
	local row = math.floor((index - 1) / 2)
	local side = ((index - 1) % 2 == 0) and -1 or 1
	return rootCF
		* CFrame.new(side * (0.48 + row * 0.14), 0.35 + row * 1.15, -2.05)
		* CFrame.Angles(math.rad(-10), side * 0.18, side * 0.08)
end

-- The whole pile's slowdown: every egg's size/weight penalty plus a flat extra
-- per egg beyond the first, relieved by Strength.
local function stackPenalty(player: Player, stack: { any }): number
	local profile = Runtime.profile(player.UserId)
	local strength = profile and profile.strengthLevel or 0
	local penalty = 0
	for _, egg in stack do
		local sp = Species.get(egg.speciesId)
		penalty += math.clamp(
			sp.weight / (Config.CARRY_PENALTY_SIZE * 100) * Config.CARRY_PENALTY_MAX - strength * Config.STRENGTH_PENALTY_RELIEF,
			Config.CARRY_PENALTY_MIN,
			Config.CARRY_PENALTY_MAX
		)
	end
	penalty += math.max(0, #stack - 1) * Config.CARRY_STACK_SLOW
	return math.clamp(penalty, 0, 0.85)
end

local function groundPrompt(egg: any, shell: BasePart)
	local oldPrompt = shell:FindFirstChild("PickupPrompt")
	if oldPrompt then oldPrompt:Destroy() end
	local pickup = Instance.new("ProximityPrompt")
	pickup.Name = "PickupPrompt"
	pickup.ActionText = "Grab Egg"
	pickup.ObjectText = Species.get(egg.speciesId).name .. " Egg"
	pickup.HoldDuration = 0.2
	pickup.MaxActivationDistance = Config.DROPPED_EGG_PICKUP_RADIUS + 6
	pickup.RequiresLineOfSight = false
	pickup.Parent = shell
	local eggUid = egg.uid
	pickup.Triggered:Connect(function(player)
		World.pickupEgg(player, eggUid)
	end)
end

-- Put one egg back on the ground as a free, grabbable shell seated flush on
-- terrain (anchored with zero velocity so it never slides/rolls away forever).
local function releaseEggToGround(egg: any, pos: Vector3)
	egg.carrier = nil
	egg.grounded = true
	egg.droppedAt = now()
	egg.model:SetAttribute("Carried", false)
	egg.model:SetAttribute("Grounded", true)
	local regionId = Regions.atZ(pos.Z).id
	local fallbackY = Regions.heightAt(regionId, pos.X, pos.Z)
	local surfaceY = groundSurfaceY(pos.X, pos.Z, fallbackY)
	local targetY = surfaceY + 0.25
	for _, d in egg.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.AssemblyLinearVelocity = Vector3.zero
			d.AssemblyAngularVelocity = Vector3.zero
		end
	end
	egg.model:PivotTo(CFrame.new(pos.X, targetY + 1.5, pos.Z))
	Models.snapToGround(egg.model, targetY)
	local shell = eggShell(egg.model)
	if shell then
		groundPrompt(egg, shell)
	end
	egg.dropRegion = regionId
end

-- Put the whole carried pile down (Drop button, guardian catch, respawn,
-- leaving). Every nest whose egg was carried gives up the chase.
function World.dropEgg(player: Player, reason: string)
	local stack = World.carried[player.UserId]
	if not stack or #stack == 0 then return end
	World.carried[player.UserId] = nil
	if reason == "caught" then
		World.stealStreak[player.UserId] = 0
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local pos = root and root.Position or stack[1].model:GetPivot().Position
	local touched: { [string]: boolean } = {}
	for i, egg in stack do
		local side = (i - (#stack + 1) / 2) * 2.4
		local at = pos + Vector3.new(side, 0, 0)
		releaseEggToGround(egg, at)
		Net.broadcast(Net.EV.WORLD_EGG, { action = "drop", egg = { uid = egg.uid, speciesId = egg.speciesId, position = at } })
		local nest = World.nests[egg.nestId]
		if nest and not touched[nest.id] then
			touched[nest.id] = true
			nest.guardian.target = nil
			setGuardianState(nest.guardian, "return")
		end
	end
	Net.broadcast(Net.EV.FX, { kind = "egg_drop", position = pos, reason = reason, userId = player.UserId })
	sendCargo(player)
end

-- Crossing the safe line banks every carried egg: it leaves the runner's hands
-- and lands in their profile, and the guardian loses the trail. Returns how
-- many eggs were banked.
function World.bankCarried(player: Player): number
	local stack = World.carried[player.UserId]
	if not stack or #stack == 0 then return 0 end
	local profile = Runtime.profile(player.UserId)
	if not profile then return 0 end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local pos = root and root.Position or stack[1].model:GetPivot().Position
	World.carried[player.UserId] = nil
	local banked = 0
	local touched: { [string]: boolean } = {}
	for _, egg in stack do
		local stored = Inventory.addEgg(player.UserId, {
			uid = egg.uid,
			speciesId = egg.speciesId,
			rarity = egg.rarity,
			sizeClass = egg.sizeClass,
			mutation = egg.mutation,
			mutationRolled = true,
		}, "wilderness")
		if stored then
			banked += 1
			egg.carrier = nil
			egg.secured = true
			World.eggById[egg.uid] = nil
			if egg.model then egg.model:Destroy() end
		else
			-- Egg storage full: never eat the egg, leave it grabbable.
			releaseEggToGround(egg, pos)
		end
		local nest = World.nests[egg.nestId]
		if nest and not touched[nest.id] then
			touched[nest.id] = true
			if stored and nest.egg == egg then
				nest.egg = nil
				nest.restockAt = now() + Config.NEST_RESTOCK_SECONDS
			end
			nest.guardian.target = nil
			setGuardianState(nest.guardian, "return")
		end
	end
	sendCargo(player)
	Net.broadcast(Net.EV.FX, { kind = "safe_bank", position = pos, userId = player.UserId, count = banked })
	if banked > 0 then
		Net.send(player, Net.EV.TOAST, { text = "Banked " .. banked .. " egg" .. (banked == 1 and "" or "s") .. "! Check your egg bag.", kind = "good" })
	end
	return banked
end

function World.pickupEgg(player: Player, eggId: string): boolean
	local egg = World.eggById[eggId]
	if not egg or egg.secured or egg.carrier then return false end
	if carriedCount(player.UserId) >= Config.STOLEN_EGG_STACK_MAX then
		Runtime.toast(player, "Your hands are full! Bank or drop eggs first.", "bad")
		return false
	end
	local char = player.Character
	if not char then return false end
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return false end
	if (egg.model:GetPivot().Position - root.Position).Magnitude > Config.DROPPED_EGG_PICKUP_RADIUS + 8 then return false end
	egg.carrier = player.UserId
	egg.grounded = false
	egg.model:SetAttribute("Carried", true)
	egg.model:SetAttribute("Grounded", false)
	local stack = World.carried[player.UserId]
	if not stack then
		stack = {}
		World.carried[player.UserId] = stack
	end
	table.insert(stack, egg)
	local shell = eggShell(egg.model)
	if shell then
		shell.Anchored = true
		shell.CanCollide = false
		shell.AssemblyLinearVelocity = Vector3.zero
		shell.AssemblyAngularVelocity = Vector3.zero
		local pickup = shell:FindFirstChild("PickupPrompt")
		if pickup then pickup:Destroy() end
	end
	-- Pursuit transfers to the new carrier.
	local nest = World.nests[egg.nestId]
	if nest then
		nest.guardian.target = player.UserId
		nest.guardian.wakeAt = now() + 0.5
		setGuardianState(nest.guardian, "wake")
	end
	Net.send(player, Net.EV.FX, { kind = "egg_grab", position = root.Position })
	sendCargo(player)
	return true
end

-- Snatch one egg from a nest onto the carried pile. Wakes the guardian.
function World.steal(player: Player, nestId: string): boolean
	local nest = World.nests[nestId]
	if not nest or not nest.egg or nest.egg.secured or nest.egg.carrier then return false end
	if carriedCount(player.UserId) >= Config.STOLEN_EGG_STACK_MAX then
		Runtime.toast(player, "Your hands are full! Bank or drop eggs first.", "bad")
		return false
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return false end
	if (root.Position - nest.position).Magnitude > Config.STEAL_RADIUS + 26 then return false end
	local egg = nest.egg
	egg.carrier = player.UserId
	egg.model:SetAttribute("Carried", true)
	egg.model:SetAttribute("Grounded", false)
	local stack = World.carried[player.UserId]
	if not stack then
		stack = {}
		World.carried[player.UserId] = stack
	end
	table.insert(stack, egg)
	local shell = eggShell(egg.model)
	if shell then shell.Anchored = true; shell.CanCollide = false end
	if nest.glowRing then nest.glowRing.Transparency = 1 end
	local guardian = nest.guardian
	guardian.target = player.UserId
	guardian.wakeAt = now() + Config.GUARDIAN_WAKE_DELAY
	guardian.roarAt = now()
	setGuardianState(guardian, "wake")
	Net.send(player, Net.EV.FX, { kind = "egg_grab", position = root.Position, rarity = egg.rarity, count = #stack })
	Net.broadcast(Net.EV.FX, { kind = "guardian_roar", position = nest.position })
	sendCargo(player)
	if World.onSteal then pcall(World.onSteal, player) end
	return true
end

-- PvP mid-run steal: transfer the defender's top carried wild egg to the attacker.
function World.stealCarriedFromPlayer(attacker: Player, defender: Player): boolean
	local defStack = World.carried[defender.UserId]
	if not defStack or #defStack == 0 then return false end
	if carriedCount(attacker.UserId) >= Config.STOLEN_EGG_STACK_MAX then
		World.dropEgg(defender, "caught")
		Runtime.toast(attacker, "Knocked " .. defender.DisplayName .. "'s eggs loose!", "good")
		return true
	end
	local egg = table.remove(defStack)
	if #defStack == 0 then World.carried[defender.UserId] = nil end
	egg.carrier = attacker.UserId
	egg.safeCleared = false
	local attStack = World.carried[attacker.UserId]
	if not attStack then
		attStack = {}
		World.carried[attacker.UserId] = attStack
	end
	table.insert(attStack, egg)
	local nest = World.nests[egg.nestId]
	if nest then
		nest.guardian.target = attacker.UserId
		setGuardianState(nest.guardian, "pursue")
	end
	sendCargo(defender)
	sendCargo(attacker)
	local sp = Species.get(egg.speciesId)
	Net.broadcast(Net.EV.TOAST, { text = attacker.DisplayName .. " stole " .. defender.DisplayName .. "'s " .. sp.name .. " Egg mid-run!", kind = "good" })
	return true
end

-- Place the top carried egg in the player's own kingdom pen.
function World.placeEgg(player: Player): boolean
	local stack = World.carried[player.UserId]
	if not stack or #stack == 0 then
		Runtime.toast(player, "You are not carrying an egg.", "bad")
		return false
	end
	local egg = stack[#stack]
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then
		Runtime.toast(player, "Claim a kingdom first, then carry eggs to its pen.", "bad")
		return false
	end
	local plotId = profile.kingdom.plotId
	local plot = Kingdoms.plots[plotId]
	if not plot or plot.ownerUserId ~= player.UserId then
		Runtime.toast(player, "This pen is not yours.", "bad")
		return false
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not Kingdoms.inPenZone(plotId, root.Position) then
		Runtime.toast(player, "Carry the egg inside your kingdom's wooden egg pen to place it.", "bad")
		return false
	end
	if #profile.eggs >= Config.EGG_MAX_INVENTORY + 12 then
		Runtime.toast(player, "Egg storage is full. Hatch or sell an egg first.", "bad")
		return false
	end
	local stored = Inventory.placeEgg(player, {
		uid = egg.uid,
		speciesId = egg.speciesId,
		rarity = egg.rarity,
		sizeClass = egg.sizeClass,
		mutation = egg.mutation,
		mutationRolled = true,
	}, "wilderness")
	if not stored then return false end
	-- The world egg is consumed exactly once: remove it from the carrier and
	-- from the wilderness registry, then free the nest to restock.
	table.remove(stack)
	if #stack == 0 then World.carried[player.UserId] = nil end
	egg.carrier = nil
	egg.secured = true
	World.eggById[egg.uid] = nil
	if egg.model then egg.model:Destroy() end
	local nest = World.nests[egg.nestId]
	if nest and nest.egg == egg then
		nest.egg = nil
		nest.restockAt = now() + Config.NEST_RESTOCK_SECONDS
		nest.guardian.target = nil
		setGuardianState(nest.guardian, "return")
	end
	local streak = (World.stealStreak[player.UserId] or 0) + 1
	World.stealStreak[player.UserId] = streak
	local mult = math.min(2.0, 1.0 + math.max(0, streak - 1) * 0.25)
	local baseBonus = math.max(15, math.floor(Eggs.value(stored) * 0.25))
	local bonusGold = math.floor(baseBonus * mult)
	Runtime.addCoins(player.UserId, bonusGold)
	if mult > 1.0 then
		stored.luckBonus = math.min(0.35, (stored.luckBonus or 0) + (mult - 1.0) * 0.15)
	end
	sendCargo(player)
	Kingdoms.rebuild(plotId)
	local eggPos = Kingdoms.placedEggPosition(plotId, stored.uid) or Kingdoms.penPosition(plotId) or root.Position
	Net.broadcast(Net.EV.FX, { kind = "egg_placed", position = eggPos, userId = player.UserId, streak = streak, streakMult = mult, bonusGold = bonusGold })
	if streak >= 2 then
		local pct = math.floor((mult - 1.0) * 100 + 0.5)
		local luckPct = math.floor((stored.luckBonus or 0) * 100 + 0.5)
		Net.send(player, Net.EV.TOAST, { text = string.format("Egg placed! +%d%% STREAK BONUS (+%d G · +%d%% Hatch Luck)", pct, bonusGold, luckPct), kind = "good" })
	else
		Net.send(player, Net.EV.TOAST, { text = string.format("Egg placed (+%d G)! Press [E] to warm it for faster hatch & luck.", bonusGold), kind = "good" })
	end
	return true
end

-- Bear traps ----------------------------------------------------------------

local TRAP_FOLDER = "DK_Traps"

-- Drop one bear trap at your feet. Traps are a per-run hotbar (x3 by default):
-- they restock one at a time, and a snapping trap stuns the guardian chasing
-- the trap's owner.
function World.placeTrap(player: Player): boolean
	local count = World.trapCount[player.UserId]
	if count == nil then count = Config.BEAR_TRAP_COUNT end
	if count <= 0 then
		Runtime.toast(player, "No bear traps left! They restock over time.", "bad")
		return false
	end
	if now() < (World.trapReadyAt[player.UserId] or 0) then return false end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return false end
	local raw = (root.CFrame * CFrame.new(0, -2.6, -2.4)).Position
	local region = Regions.atZ(raw.Z)
	local ground = Regions.heightAt(region.id, raw.X, raw.Z)
	local pos = Vector3.new(raw.X, ground, raw.Z)
	World.trapCount[player.UserId] = count - 1
	World.trapReadyAt[player.UserId] = now() + Config.BEAR_TRAP_COOLDOWN
	World.trapRestockAt[player.UserId] = World.trapRestockAt[player.UserId] or (now() + Config.BEAR_TRAP_RESTOCK)
	local folder = Workspace:FindFirstChild(TRAP_FOLDER)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = TRAP_FOLDER
		folder.Parent = Workspace
	end
	local model = Instance.new("Model")
	model.Name = "BearTrap"
	model.Parent = folder
	local cf = CFrame.new(pos)
	Build.cyl(model, cf * CFrame.new(0, 0.25, 0), 0.5, 5.2, Color3.fromRGB(70, 64, 60), Enum.Material.Metal)
	for side = -1, 1, 2 do
		Build.box(model, cf * CFrame.new(side * 1.4, 0.5, 0) * CFrame.Angles(0, 0, side * 0.5), Vector3.new(2.6, 0.3, 4.6), Color3.fromRGB(96, 90, 84), Enum.Material.Metal)
		for i = 1, 4 do
			local z = (i - 2.5) * 1.0
			Build.wedge(model, cf * CFrame.new(side * 1.9, 0.62, z) * CFrame.Angles(0, side * math.pi / 2, side * 0.5), Vector3.new(0.5, 0.7, 0.9), Color3.fromRGB(140, 134, 126), Enum.Material.Metal)
		end
	end
	Build.neon(model, cf * CFrame.new(0, 0.55, 0), Vector3.new(1.2, 0.15, 1.2), Color3.fromRGB(255, 196, 81))
	World.traps[Util.uid("trap")] = {
		owner = player.UserId,
		position = pos,
		armedAt = now() + Config.BEAR_TRAP_ARM_SECONDS,
		expiresAt = now() + Config.BEAR_TRAP_LIFETIME,
		snapped = false,
		model = model,
	}
	Net.broadcast(Net.EV.FX, { kind = "trap_placed", position = pos, owner = player.UserId })
	sendCargo(player)
	return true
end

local function tickTraps(t: number)
	for id, trap in World.traps do
		if t >= trap.expiresAt or (trap.snapped and t >= (trap.snappedAt or 0) + 2.5) then
			if trap.model then trap.model:Destroy() end
			World.traps[id] = nil
		elseif not trap.snapped and t >= trap.armedAt then
			for _, nest in World.nests do
				local g = nest.guardian
				if g.target == trap.owner and (g.state == "pursue" or g.state == "wake")
					and (g.root.Position - trap.position).Magnitude <= Config.BEAR_TRAP_RADIUS then
					g.stunUntil = now() + Config.BEAR_TRAP_STUN
					trap.snapped = true
					trap.snappedAt = t
					Net.broadcast(Net.EV.FX, { kind = "trap_snap", position = trap.position })
					sendGuardianUpdate(g, { nestId = nest.id, state = g.state, position = g.root.Position, stun = Config.BEAR_TRAP_STUN }, true)
					break
				end
			end
		end
	end
	-- One trap back every BEAR_TRAP_RESTOCK seconds, up to the hotbar size.
	for userId, count in World.trapCount do
		if count < Config.BEAR_TRAP_COUNT and t >= (World.trapRestockAt[userId] or 0) then
			World.trapCount[userId] = count + 1
			World.trapRestockAt[userId] = t + Config.BEAR_TRAP_RESTOCK
			local p = Players:GetPlayerByUserId(userId)
			if p then sendCargo(p) end
		end
	end
end

-- Powers during a chase. Each has a real server-side effect.
function World.usePower(player: Player, powerId: string): boolean
	local powers = require(Shared.Powers)
	local power = powers.ById[powerId]
	if not power then return false end
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	if not table.find(powers.unlockedFor(profile.dragons), powerId) then
		Net.send(player, Net.EV.TOAST, { text = "Collect a " .. power.element .. " dragon to unlock " .. power.name, kind = "bad" })
		return false
	end
	local cooldownKey = "power_" .. powerId
	World.cooldowns = World.cooldowns or {}
	local readyAt = World.cooldowns[player.UserId] and World.cooldowns[player.UserId][cooldownKey] or 0
	if now() < readyAt then
		Net.send(player, Net.EV.TOAST, { text = power.name .. " is not ready", kind = "bad" })
		return false
	end
	World.cooldowns[player.UserId] = World.cooldowns[player.UserId] or {}
	World.cooldowns[player.UserId][cooldownKey] = now() + power.cooldown
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return false end
	-- Affect every guardian pursuing this player nearby.
	for _, nest in World.nests do
		local g = nest.guardian
		if g.target == player.UserId and (g.root.Position - root.Position).Magnitude < 220 then
			if powerId == "frost_snap" or powerId == "radiance_flash" then
				g.stunUntil = now() + power.duration
			elseif powerId == "shadow_step" then
				g.untargetable[player.UserId] = now() + power.duration
			elseif powerId == "ember_dash" then
				g.stunUntil = math.max(g.stunUntil, now() + 0.6)
			elseif powerId == "gale_leap" then
				g.stunUntil = math.max(g.stunUntil, now() + 0.8)
			end
		end
	end
	if powerId == "ember_dash" or powerId == "gale_leap" then
		local boost = powerId == "ember_dash" and power.power or 1.3
		local humanoid = char:FindFirstChildOfClass("Humanoid")
		if humanoid then
			local base = humanoid.WalkSpeed
			humanoid.WalkSpeed = base * boost
			task.delay(power.duration, function()
				if humanoid.Parent then humanoid.WalkSpeed = base end
			end)
		end
	end
	Net.send(player, Net.EV.POWER, { powerId = powerId, readyAt = World.cooldowns[player.UserId][cooldownKey], vfx = power.vfx })
	Net.broadcast(Net.EV.FX, { kind = "power", powerId = powerId, position = root.Position, userId = player.UserId })
	return true
end

local function tickAutoCollect()
	local magnetRadius = Config.AUTO_COLLECT_MAGNET_RADIUS or 38
	for _, player in Players:GetPlayers() do
		if Products.hasAutoCollect(player) and carriedCount(player.UserId) < Config.STOLEN_EGG_STACK_MAX then
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				for uid, egg in World.eggById do
					if egg.grounded and not egg.secured and not egg.carrier and egg.model then
						local eggPos = egg.model:GetPivot().Position
						local delta = root.Position - eggPos
						local dist = delta.Magnitude
						if dist <= Config.DROPPED_EGG_PICKUP_RADIUS + 4 then
							World.pickupEgg(player, uid)
							break
						elseif dist <= magnetRadius then
							local pull = math.min(dist, 65 * TICK)
							local nextPos = eggPos + delta.Unit * pull
							local shell = eggShell(egg.model)
							if shell then
								shell.AssemblyLinearVelocity = Vector3.zero
								shell.CFrame = CFrame.new(nextPos)
							end
							egg.model:PivotTo(CFrame.new(nextPos))
						end
					end
				end
			end
		end
	end
end

local ACTIVE_PLAYER_RADIUS_SQ = 320 * 320
local nestLastIdle: { [string]: number } = {}

function World.tick()
	local t = now()
	local playerPositions: { Vector3 } = {}
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			table.insert(playerPositions, hrp.Position)
		end
	end
	for _, nest in World.nests do
		local g = nest.guardian
		local root = g.root
		if root and root.Parent then
			local targetPos = guardianTargetPosition(g)
			if g.state == "sleep" then
				local nearPlayer = false
				local home = g.home
				for _, pPos in playerPositions do
					local dx = pPos.X - home.X
					local dy = pPos.Y - home.Y
					local dz = pPos.Z - home.Z
					if (dx * dx + dy * dy + dz * dz) <= ACTIVE_PLAYER_RADIUS_SQ then
						nearPlayer = true
						break
					end
				end
				if nearPlayer then
					nestLastIdle[nest.id] = t
					-- Section 7: ordinary wild guardians strictly sleep beside their nest until an egg is stolen.
					root.CFrame = CFrame.new(home + Vector3.new(0, math.sin(t * 1.2 + nest.slot) * 0.08, 0))
					if not nest.egg and t >= nest.restockAt then
						World.restockNest(nest, false)
					end
				else
					local last = nestLastIdle[nest.id] or 0
					if t - last >= 1.0 then
						nestLastIdle[nest.id] = t
						if not nest.egg and t >= nest.restockAt then
							World.restockNest(nest, false)
						end
					end
				end
			elseif g.state == "wake" then
				root.CFrame = CFrame.new(g.home + Vector3.new(0, 2 + math.sin(t * 3) * 1.4, 0))
				if targetPos and t >= g.wakeAt then
					setGuardianState(g, "pursue")
				elseif not targetPos then
					setGuardianState(g, "return")
				end
			elseif g.state == "pursue" then
				if not targetPos then
					setGuardianState(g, "return")
				else
					local blocked = (g.untargetable[Players:GetPlayerByUserId(g.target or 0) and g.target or 0] or 0) > t
					local stunned = g.stunUntil > t
					local desired = targetPos
					if blocked then
						desired = g.home
					elseif stunned then
						desired = root.Position
					end
					local delta = desired - root.Position
					local dist = delta.Magnitude
					local speed = g.speed * (blocked and 1.15 or 1) * TICK
					if dist > 0.5 then
						local step = math.min(speed, dist)
						local newPos = root.Position + delta.Unit * step
						local ground = Regions.heightAt(Regions.atZ(newPos.Z).id, newPos.X, newPos.Z)
						newPos = Vector3.new(newPos.X, math.max(newPos.Y, ground + 6 + math.sin(t * 2.2) * 1.2), newPos.Z)
						root.CFrame = CFrame.lookAt(newPos, newPos + Vector3.new(delta.X, 0, delta.Z).Unit)
					end
					local user = g.target
					local carrier = user and World.carried[user]
					-- Heavy stomps while closing in; louder (closer) on the client.
					if t >= g.stompAt then
						g.stompAt = t + 0.55
						Net.broadcast(Net.EV.FX, { kind = "guardian_stomp", position = root.Position })
					end
					-- A stunned (trapped) guardian cannot grab anyone.
					if dist < Config.GUARDIAN_CATCH_RADIUS and carrier and not blocked and not stunned then
						local p = Players:GetPlayerByUserId(user)
						if p then
							World.dropEgg(p, "caught")
							local profile = Runtime.profile(p.UserId)
							if profile then profile.stats.catches += 1 end
							Net.send(p, Net.EV.TOAST, { text = "The guardian caught you! Your eggs fell.", kind = "bad" })
						end
					end
					if dist > Config.GUARDIAN_MAX_CHASE then
						-- Broadcast "return" BEFORE clearing g.target so the chased player
						-- always receives it even when >350 studs away.
						setGuardianState(g, "return")
						g.target = nil
					else
						sendGuardianUpdate(g, { nestId = g.nestId, state = g.state, position = root.Position, target = g.target, stun = math.max(0, g.stunUntil - t) }, true)
					end
				end
			elseif g.state == "return" then
				local delta = g.home - root.Position
				local dist = delta.Magnitude
				if dist < 3 then
					setGuardianState(g, "sleep")
				else
					local step = math.min(g.speed * 0.8 * TICK, dist)
					root.CFrame = CFrame.lookAt(root.Position + delta.Unit * step, g.home)
					sendGuardianUpdate(g, { nestId = g.nestId, state = g.state, position = root.CFrame.Position }, false)
				end
			end
		end
	end
	tickTraps(t)
	tickAutoCollect()
end

-- Carried eggs stay physically in the player's hands all the way home.
-- Crossing the Safe Zone stops guardian pursuit without vanishing the egg;
-- stepping into your own Kingdom pen automatically places the carried eggs.
function World.updateCarriers(_dt: number)
	for userId, stack in pairs(World.carried) do
		local player = Players:GetPlayerByUserId(userId)
		local char = player and player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if #stack == 0 then
			World.carried[userId] = nil
		elseif not player or not root then
			if player then World.dropEgg(player, "left") end
			World.carried[userId] = nil
		else
			local total = #stack
			for i, egg in stack do
				egg.model:PivotTo(holdCFrame(root.CFrame, i, total))
			end
			local mult = math.max(Config.CARRY_SPEED_FLOOR / Config.WALK_SPEED, 1 - stackPenalty(player, stack))
			for _, egg in stack do egg.carryMultiplier = mult end
			local region = Regions.atZ(root.Position.Z)
			if root.Position.Z <= region.safeZ then
				local newlySafe = false
				for _, egg in stack do
					if not egg.safeCleared then
						egg.safeCleared = true
						newlySafe = true
					end
					local nest = World.nests[egg.nestId]
					if nest and nest.guardian.target == userId then
						setGuardianState(nest.guardian, "return")
						nest.guardian.target = nil
					end
				end
				if newlySafe then
					sendCargo(player)
					Net.broadcast(Net.EV.FX, { kind = "safe_relief", position = root.Position, userId = userId })
				end
			end
			local profile = Runtime.profile(userId)
			if profile and profile.kingdom and Kingdoms.inPenZone(profile.kingdom.plotId, root.Position) then
				while World.carried[userId] and #World.carried[userId] > 0 do
					if not World.placeEgg(player) then break end
				end
			end
		end
	end
end

function World.start()
	local existing = Workspace:FindFirstChild("DK_Wilderness")
	if existing then existing:Destroy() end
	local wild = Instance.new("Folder")
	wild.Name = "DK_Wilderness"
	wild.Parent = Workspace
	World.ensureRegion(1)
	RunService.Heartbeat:Connect(function(dt)
		World.updateCarriers(dt)
	end)
	task.spawn(function()
		while true do
			task.wait(TICK)
			World.tick()
		end
	end)
end

-- Clear per-player state when a player leaves the server.
function World.releasePlayer(userId: number)
	World.cooldowns[userId] = nil
	World.playerEntries[userId] = nil
	World.trapCount[userId] = nil
	World.trapRestockAt[userId] = nil
	World.trapReadyAt[userId] = nil
	World.carried[userId] = nil
	World.stealStreak[userId] = nil
end

return World
