--!strict
-- The hub: central plaza, shops, six kingdom plots, wilderness gate, sea horizon
-- and the Colosseum portal. Built once at server start from original part
-- geometry. Plot furniture is deliberately non-empty even while unclaimed so
-- the world never looks like an empty set of slots.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Build = require(script.Parent.Build)
local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local Hub = {}

-- Set by the session layer so prompts can route interactions without Hub
-- depending on gameplay modules.
Hub.promptHook = nil :: any

local GROUND = 12.0
local STONE = Color3.fromRGB(216, 208, 190)
local STONE_DARK = Color3.fromRGB(150, 143, 130)
local STONE_WARM = Color3.fromRGB(190, 176, 150)
local GOLD = Color3.fromRGB(245, 196, 81)
local CORAL = Color3.fromRGB(255, 113, 56)
local TEAL = Color3.fromRGB(56, 239, 210)
local INK = Color3.fromRGB(38, 34, 42)
local WOOD = Color3.fromRGB(96, 68, 46)

local PLOTS = {
	{ id = 1, name = "Emberfall", a = CORAL, b = GOLD, banner = "E" },
	{ id = 2, name = "Tidewell", a = Color3.fromRGB(79, 214, 198), b = Color3.fromRGB(235, 246, 240), banner = "T" },
	{ id = 3, name = "Thornhallow", a = Color3.fromRGB(139, 224, 122), b = Color3.fromRGB(92, 66, 118), banner = "H" },
	{ id = 4, name = "Skyward", a = Color3.fromRGB(87, 168, 255), b = Color3.fromRGB(226, 232, 245), banner = "S" },
	{ id = 5, name = "Ashvale", a = Color3.fromRGB(245, 164, 66), b = Color3.fromRGB(120, 46, 40), banner = "A" },
	{ id = 6, name = "Moonmere", a = Color3.fromRGB(177, 140, 255), b = Color3.fromRGB(220, 240, 220), banner = "M" },
}

local function box(parent: Instance, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material?): BasePart
	return Build.box(parent, cf, size, color, material)
end

local function trim(parent: Instance, cf: CFrame, size: Vector3, material: Enum.Material?)
	return Build.box(parent, cf, size, STONE_WARM, material or Enum.Material.Limestone)
end

local function signBoard(parent: Instance, cf: CFrame, width: number, height: number, text: string, bg: Color3, fg: Color3, font: Enum.Font?): BasePart
	local board = box(parent, cf, Vector3.new(width, height, 0.4), bg, Enum.Material.WoodPlanks)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 55
	sg.LightInfluence = 0.6
	sg.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = font or Enum.Font.GothamBold
	label.Text = text
	label.TextColor3 = fg
	label.TextScaled = true
	label.TextWrapped = true
	label.Parent = sg
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.07, 0)
	pad.PaddingRight = UDim.new(0.07, 0)
	pad.PaddingTop = UDim.new(0.09, 0)
	pad.PaddingBottom = UDim.new(0.09, 0)
	pad.Parent = label
	return board
end

local function railing(parent: Instance, from: Vector3, to: Vector3, color: Color3)
	local mid = (from + to) * 0.5
	local len = (to - from).Magnitude
	local cf = CFrame.lookAt(mid, to)
	box(parent, cf, Vector3.new(len, 0.5, 0.6), color, Enum.Material.Limestone)
	for i = 0, math.floor(len / 9) do
		local t = i / math.max(1, math.floor(len / 9))
		local p = from:Lerp(to, t)
		box(parent, CFrame.new(p + Vector3.new(0, 2.2, 0)), Vector3.new(0.9, 4.2, 0.9), color, Enum.Material.Limestone)
	end
end

local function brazier(parent: Instance, pos: Vector3, color: Color3)
	box(parent, CFrame.new(pos + Vector3.new(0, 0.5, 0)), Vector3.new(3.2, 1, 3.2), STONE_DARK, Enum.Material.Slate)
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 3, 0)), 4.4, 1.9, Color3.fromRGB(70, 62, 64), Enum.Material.Metal)
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 5.1, 0)), 0.8, 3.1, Color3.fromRGB(54, 48, 50), Enum.Material.Metal)
	Build.glow(parent, CFrame.new(pos + Vector3.new(0, 5.6, 0)), Vector3.new(2.2, 2.2, 2.2), color)
	for i = 1, 3 do
		local a = (i / 3) * math.pi * 2
		Build.ball(parent, CFrame.new(pos + Vector3.new(math.cos(a) * 0.8, 6.2 + i * 0.25, math.sin(a) * 0.8)), Vector3.new(0.9, 1.6, 0.9), color, Enum.Material.Neon)
	end
end

local function planter(parent: Instance, pos: Vector3, color: Color3)
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 1.4, 0)), 2.8, 5.6, STONE_WARM, Enum.Material.Limestone)
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 2.9, 0)), 0.5, 5.2, Color3.fromRGB(64, 82, 52), Enum.Material.Ground)
	for i = 1, 7 do
		local a = (i / 7) * math.pi * 2
		local r = 1.5
		Build.cyl(parent, CFrame.new(pos + Vector3.new(math.cos(a) * r, 3.9, math.sin(a) * r)), 2.2, 0.2, Color3.fromRGB(70, 110, 60), Enum.Material.Grass)
		Build.ball(parent, CFrame.new(pos + Vector3.new(math.cos(a) * r, 5, math.sin(a) * r)), Vector3.new(0.8, 0.6, 0.8), color, Enum.Material.Neon)
	end
end

local function lampPost(parent: Instance, pos: Vector3, color: Color3)
	box(parent, CFrame.new(pos + Vector3.new(0, 0.4, 0)), Vector3.new(1.6, 0.8, 1.6), STONE_DARK, Enum.Material.Slate)
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 4.6, 0)), 8.4, 0.55, Color3.fromRGB(56, 50, 52), Enum.Material.Metal)
	box(parent, CFrame.new(pos + Vector3.new(0, 9, 0)), Vector3.new(2.2, 2.2, 2.2), Color3.fromRGB(48, 42, 44), Enum.Material.Metal)
	Build.glow(parent, CFrame.new(pos + Vector3.new(0, 9, 0)), Vector3.new(1.5, 1.5, 1.5), color)
	for i = 1, 4 do
		box(parent, CFrame.new(pos + Vector3.new(0, 7.6 + i * 0.5, 0)), Vector3.new(2.8, 0.16, 0.16), color, Enum.Material.Metal)
	end
end

local function bench(parent: Instance, pos: Vector3, facing: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, facing, 0)
	box(parent, cf * CFrame.new(0, 2, 0), Vector3.new(7, 0.6, 2.2), WOOD, Enum.Material.WoodPlanks)
	box(parent, cf * CFrame.new(0, 3.4, -0.9), Vector3.new(7, 2.4, 0.5), WOOD, Enum.Material.WoodPlanks)
	for _, sx in { -2.8, 2.8 } do
		box(parent, cf * CFrame.new(sx, 1, 0), Vector3.new(0.5, 2.2, 1.8), STONE_DARK, Enum.Material.Metal)
	end
end

local function dragonStatue(parent: Instance, pos: Vector3, facing: number, stone: Color3, accent: Color3)
	local cf = CFrame.new(pos) * CFrame.Angles(0, facing, 0)
	-- plinth
	box(parent, cf * CFrame.new(0, 1, 0), Vector3.new(16, 2, 16), STONE_DARK, Enum.Material.Slate)
	box(parent, cf * CFrame.new(0, 2.6, 0), Vector3.new(12, 1.4, 12), stone, Enum.Material.Marble)
	-- coiled body
	for i = 1, 9 do
		local t = i / 9
		local a = t * math.pi * 2.1
		local r = 4.4 * (1 - t * 0.55)
		local y = 4.4 + t * 7.4
		Build.ball(parent, cf * CFrame.new(math.cos(a) * r, y, math.sin(a) * r), Vector3.new(3.1, 2.6, 3.1) * (1 - t * 0.28), stone, Enum.Material.Marble)
	end
	-- neck and head
	Build.ball(parent, cf * CFrame.new(2.2, 13.4, 0.6) * CFrame.Angles(0, 0, math.rad(-22)), Vector3.new(2.6, 5.2, 2.8), stone, Enum.Material.Marble)
	local head = Build.ball(parent, cf * CFrame.new(3.6, 16.4, 0.6), Vector3.new(4.4, 3.2, 3.6), stone, Enum.Material.Marble)
	head.CFrame = cf * CFrame.new(3.6, 16.4, 0.6) * CFrame.Angles(0, 0, math.rad(-12))
	box(parent, cf * CFrame.new(6.2, 15.9, 0.6), Vector3.new(2.4, 1.7, 2.6), stone, Enum.Material.Marble)
	Build.ball(parent, cf * CFrame.new(4.3, 16.5, 1.7), Vector3.new(0.5, 0.5, 0.5), accent, Enum.Material.Neon)
	Build.ball(parent, cf * CFrame.new(4.3, 16.5, -0.5), Vector3.new(0.5, 0.5, 0.5), accent, Enum.Material.Neon)
	for _, s in { -1, 1 } do
		Build.cyl(parent, cf * CFrame.new(2.6, 18.2, 0.6 + s * 0.9) * CFrame.Angles(0, 0, math.rad(-28)), 3.4, 0.5, stone, Enum.Material.Marble)
	end
	-- wings
	for _, s in { -1, 1 } do
		local wing = Build.wedge(parent, cf * CFrame.new(-1.6, 12.6, s * 3.6) * CFrame.Angles(0, s > 0 and 0 or math.pi, math.rad(14)), Vector3.new(11, 10, 0.7), stone, Enum.Material.Marble)
		wing.CastShadow = true
		local wing2 = Build.wedge(parent, cf * CFrame.new(-4.6, 11.6, s * 5.6) * CFrame.Angles(0, s > 0 and math.rad(-16) or (math.pi + math.rad(-16)), math.rad(-18)), Vector3.new(8, 7, 0.5), stone, Enum.Material.Marble)
		wing2.CastShadow = true
	end
	-- tail
	for i = 1, 5 do
		local a = -0.4 - i * 0.34
		Build.ball(parent, cf * CFrame.new(math.cos(a) * 6.4, 4 + i * 0.4, math.sin(a) * 6.4), Vector3.new(1.6, 1.2, 1.6) * (1 - i * 0.1), stone, Enum.Material.Marble)
	end
	Build.glow(parent, CFrame.new(pos + Vector3.new(0, 22, 0)), Vector3.new(1.4, 1.4, 1.4), accent)
end

-- Hub shell ---------------------------------------------------------------

local Banner

local function buildSeaAndRim(root: Instance)
	local sea = box(root, CFrame.new(0, 2.2, -300), Vector3.new(3400, 5, 3200), Color3.fromRGB(64, 178, 186), Enum.Material.Water)
	sea.Transparency = 0.28
	sea.Reflectance = 0.12
	sea.CastShadow = false
	local deep = box(root, CFrame.new(0, -8, -300), Vector3.new(3400, 16, 3200), Color3.fromRGB(30, 96, 112), Enum.Material.Slate)
	deep.CastShadow = false
	-- Distant island silhouettes.
	local rng = Util.rng("hub_horizon")
	for i = 1, 26 do
		local a = rng() * math.pi * 2
		local r = 1250 + rng() * 520
		local x = math.cos(a) * r
		local z = -300 + math.sin(a) * r * 0.9
		if math.abs(x) > 620 or z < -1300 or z > 240 then
			local h = 26 + rng() * 64
			local w = 90 + rng() * 130
			local far = Color3.fromRGB(86, 118, 122):Lerp(Color3.fromRGB(126, 152, 150), rng())
			local island = Build.ball(root, CFrame.new(x, 6 + h * 0.18, z) * CFrame.Angles(rng() * 3, rng() * 3, rng() * 3), Vector3.new(w, h, w * 0.8), far, Enum.Material.Rock)
			island.CastShadow = false
			if rng() > 0.4 then
				Build.ball(root, CFrame.new(x, 10 + h * 0.52, z), Vector3.new(w * 0.72, h * 0.3, w * 0.55), Color3.fromRGB(74, 122, 84):Lerp(Color3.fromRGB(96, 140, 100), rng()), Enum.Material.LeafyGrass).CastShadow = false
			end
		end
	end
	-- Cliff shoulders directly beside the plateau.
	for side = -1, 1, 2 do
		for i = 0, 13 do
			local z = 40 - i * 96
			local x = side * (452 + (i % 3) * 18)
			local h = 14 + (i % 4) * 7
			local rock = Build.ball(root, CFrame.new(x, GROUND - 12 + h * 0.3, z) * CFrame.Angles(0.2, i * 0.7, 0.15), Vector3.new(48 + (i % 3) * 14, h, 82), Color3.fromRGB(118, 120, 108), Enum.Material.Rock)
			rock.CastShadow = false
			Build.ball(root, CFrame.new(x, GROUND + h * 0.3, z), Vector3.new(42, 7, 72), Color3.fromRGB(84, 132, 72), Enum.Material.LeafyGrass).CastShadow = false
		end
	end
	-- Back range.
	for i = 0, 9 do
		local x = -620 + i * 138
		local h = 44 + (i % 3) * 26
		local ridge = Build.ball(root, CFrame.new(x, GROUND - 12, -1480 - (i % 2) * 70) * CFrame.Angles(0.1, i, 0.1), Vector3.new(160, h, 150), Color3.fromRGB(104, 126, 120), Enum.Material.Rock)
		ridge.CastShadow = false
	end
end

Banner = function(parent: Instance, cf: CFrame, a: Color3, b: Color3, height: number?)
	local h = height or 12
	Build.cyl(parent, cf * CFrame.new(0, h * 0.5, 0), h, 0.4, WOOD, Enum.Material.Wood)
	local cloth = box(parent, cf * CFrame.new(0, h - 2.8, 0.3), Vector3.new(3, 5.4, 0.14), a, Enum.Material.Fabric)
	cloth.CastShadow = true
	box(parent, cf * CFrame.new(0, h - 5.4, 0.3), Vector3.new(3.2, 0.5, 0.18), b, Enum.Material.Fabric)
	Build.ball(parent, cf * CFrame.new(0, h - 2.7, 0.42), Vector3.new(0.9, 0.9, 0.2), b, Enum.Material.Neon)
	Build.ball(parent, cf * CFrame.new(0, h + 0.3, 0), Vector3.new(0.6, 0.6, 0.6), b, Enum.Material.Metal)
end

local function buildGate(root: Instance)
	local g = Instance.new("Folder")
	g.Name = "WildernessGate"
	g.Parent = root
	local z = 2
	-- Gate platform bridging hub and region one.
	box(g, CFrame.new(0, GROUND - 0.2, z - 6), Vector3.new(150, 2.4, 26), STONE_WARM, Enum.Material.Cobblestone)
	for _, side in { -1, 1 } do
		local x = side * 58
		box(g, CFrame.new(x, GROUND + 13, z), Vector3.new(18, 26, 18), STONE, Enum.Material.Limestone)
		box(g, CFrame.new(x, GROUND + 25, z), Vector3.new(22, 3, 22), GOLD, Enum.Material.Metal)
		box(g, CFrame.new(x, GROUND + 27.5, z), Vector3.new(14, 4, 14), STONE, Enum.Material.Limestone)
		Build.cyl(g, CFrame.new(x, GROUND + 33, z), 8, 2, GOLD, Enum.Material.Metal)
		Build.glow(g, CFrame.new(x, GROUND + 37.5, z), Vector3.new(2.4, 2.4, 2.4), CORAL)
		Banner(g, CFrame.new(x + side * 11, GROUND + 18, z), CORAL, GOLD, 12)
	end
	box(g, CFrame.new(0, GROUND + 30, z), Vector3.new(134, 7, 22), STONE, Enum.Material.Limestone)
	box(g, CFrame.new(0, GROUND + 34, z), Vector3.new(140, 2, 24), GOLD, Enum.Material.Metal)
	signBoard(g, CFrame.new(0, GROUND + 39, z - 0.5), 86, 8, "THE WILDERNESS  ·  15 REGIONS  ·  STEAL AT YOUR OWN RISK", INK, GOLD, Enum.Font.GothamBlack)
	-- Threshold strip: visually the last safe stones.
	for i = -4, 4 do
		box(g, CFrame.new(i * 14, GROUND + 0.9, 8), Vector3.new(12, 0.4, 6), (i % 2 == 0) and GOLD or STONE_WARM, Enum.Material.Cobblestone)
	end
end

local function buildPlaza(root: Instance)
	local p = Instance.new("Folder")
	p.Name = "Plaza"
	p.Parent = root
	local c = Vector3.new(0, GROUND, -220)
	-- Inlaid rings.
	Build.cyl(p, CFrame.new(c + Vector3.new(0, 0.32, 0)), 0.5, 186, STONE_WARM, Enum.Material.Pavement)
	Build.cyl(p, CFrame.new(c + Vector3.new(0, 0.5, 0)), 0.25, 172, STONE_DARK, Enum.Material.Pavement)
	Build.cyl(p, CFrame.new(c + Vector3.new(0, 0.6, 0)), 0.2, 158, Color3.fromRGB(196, 174, 128), Enum.Material.Pavement)
	Build.cyl(p, CFrame.new(c + Vector3.new(0, 0.72, 0)), 0.2, 96, Color3.fromRGB(168, 148, 112), Enum.Material.Pavement)
	-- Center dais.
	Build.cyl(p, CFrame.new(c + Vector3.new(0, 1.2, 0)), 2.4, 54, STONE_WARM, Enum.Material.Marble)
	Build.cyl(p, CFrame.new(c + Vector3.new(0, 2.6, 0)), 0.5, 62, GOLD, Enum.Material.Metal)
	dragonStatue(p, (c + Vector3.new(0, 2.8, 0)) :: any, 0.15, STONE, TEAL)
	-- Fountain basins flanking the statue.
	for _, sx in { -62, 62 } do
		local pos = c + Vector3.new(sx, 0, 26)
		Build.cyl(p, CFrame.new(pos + Vector3.new(0, 1.2, 0)), 1.6, 26, STONE_WARM, Enum.Material.Limestone)
		Build.cyl(p, CFrame.new(pos + Vector3.new(0, 1.8, 0)), 0.5, 22, Color3.fromRGB(54, 160, 178), Enum.Material.Glass)
		Build.cyl(p, CFrame.new(pos + Vector3.new(0, 4.4, 0)), 5.4, 1.4, STONE_DARK, Enum.Material.Limestone)
		Build.cyl(p, CFrame.new(pos + Vector3.new(0, 7, 0)), 0.6, 6.4, STONE_WARM, Enum.Material.Limestone)
		Build.glow(p, CFrame.new(pos + Vector3.new(0, 7.4, 0)), Vector3.new(1.6, 1.6, 1.6), TEAL)
	end
	-- Ring of lamps and planters.
	for i = 0, 15 do
		local a = (i / 16) * math.pi * 2
		local pos = c + Vector3.new(math.cos(a) * 172, 0, math.sin(a) * 172)
		if math.abs(pos.X) > 62 then
			lampPost(p, pos, (i % 2 == 0) and GOLD or TEAL)
		end
	end
	for i = 0, 7 do
		local a = (i / 8) * math.pi * 2 + 0.2
		local pos = c + Vector3.new(math.cos(a) * 132, 0, math.sin(a) * 132)
		planter(p, pos, (i % 3 == 0) and CORAL or (i % 3 == 1) and GOLD or Color3.fromRGB(255, 158, 196))
	end
	-- Benches facing the statue.
	for i = 0, 7 do
		local a = (i / 8) * math.pi * 2 + 0.4
		local pos = c + Vector3.new(math.cos(a) * 86, 0, math.sin(a) * 86)
		bench(p, pos, -a + math.pi / 2)
	end
	-- Entrance marker from spawn, south side.
	signBoard(p, CFrame.new(c + Vector3.new(0, 5, 110)), 44, 4.5, "DRAGON KINGDOM", INK, GOLD, Enum.Font.GothamBlack)
	-- Compass rose inlay.
	for i = 0, 3 do
		local a = i * math.pi / 2
		local cf = CFrame.new(c + Vector3.new(math.cos(a) * 30, 0.9, math.sin(a) * 30)) * CFrame.Angles(0, -a, 0)
		box(p, cf, Vector3.new(3, 0.3, 20), GOLD, Enum.Material.Metal)
	end
end

local function stall(root: Instance, pos: Vector3, facing: number, title: string, color: Color3, icon: Color3)
	local cf = CFrame.new(pos) * CFrame.Angles(0, facing, 0)
	local f = Instance.new("Folder")
	f.Name = title
	f.Parent = root
	box(f, cf * CFrame.new(0, 0.6, 0), Vector3.new(20, 1.2, 14), STONE_WARM, Enum.Material.WoodPlanks)
	for _, s in { -1, 1 } do
		box(f, cf * CFrame.new(s * 8.6, 6, -5.4), Vector3.new(0.8, 10, 0.8), WOOD, Enum.Material.Wood)
	end
	box(f, cf * CFrame.new(0, 11, -5.4), Vector3.new(19, 1, 4.4), color, Enum.Material.Fabric)
	box(f, cf * CFrame.new(0, 11.8, -3.6), Vector3.new(19.5, 1.6, 3), color, Enum.Material.Fabric)
	local counter = box(f, cf * CFrame.new(0, 4.6, -2.4), Vector3.new(18, 1, 9), WOOD, Enum.Material.WoodPlanks)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Browse"
	prompt.ObjectText = title
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter
	prompt.Triggered:Connect(function(player)
		if Hub.promptHook then Hub.promptHook(player, title) end
	end)
	box(f, cf * CFrame.new(0, 8.2, -5.2), Vector3.new(16, 3.6, 0.4), INK, Enum.Material.WoodPlanks)
	-- Goods on the counter.
	for i = -2, 2 do
		if title == "EGG MARKET" then
			local egg = Build.ball(f, cf * CFrame.new(i * 3, 5.8, -2.4), Vector3.new(1.9, 2.6, 1.9), color:Lerp(Color3.new(1, 1, 1), 0.4 + i * 0.06), Enum.Material.Marble)
			egg.CastShadow = true
			Build.ball(f, cf * CFrame.new(i * 3, 5.2, -2.4), Vector3.new(2.1, 0.5, 2.1), GOLD, Enum.Material.Metal)
		elseif title == "DRAGON EXCHANGE" then
			Build.ball(f, cf * CFrame.new(i * 3, 5.8, -2.4), Vector3.new(2, 2, 2), (i % 2 == 0) and color or GOLD, Enum.Material.Neon)
		else
			Build.cyl(f, cf * CFrame.new(i * 3, 6, -2.4), 2, 1.4, (i % 2 == 0) and color or TEAL, Enum.Material.Neon)
		end
	end
	-- Sign hung over the counter.
	local signCf = cf * CFrame.new(0, 8.2, -4.95) * CFrame.Angles(0, math.pi, 0)
	signBoard(f, signCf, 15.4, 3.2, title, INK, color, Enum.Font.GothamBlack)
	-- Lanterns at the posts.
	Build.glow(f, cf * CFrame.new(-8.6, 10.6, -5.4), Vector3.new(1.2, 1.2, 1.2), icon)
	Build.glow(f, cf * CFrame.new(8.6, 10.6, -5.4), Vector3.new(1.2, 1.2, 1.2), icon)
	return f
end

local function buildShops(root: Instance)
	local p = Instance.new("Folder")
	p.Name = "Shops"
	p.Parent = root
	local c = Vector3.new(0, GROUND, -220)
	stall(p, c + Vector3.new(-245, 0, -54), math.rad(90), "EGG MARKET", Color3.fromRGB(245, 164, 66), CORAL)
	stall(p, c + Vector3.new(-245, 0, -4), math.rad(90), "SUPPLY POST", Color3.fromRGB(87, 168, 255), TEAL)
	stall(p, c + Vector3.new(245, 0, -54), math.rad(-90), "DRAGON EXCHANGE", Color3.fromRGB(139, 224, 122), GOLD)
	stall(p, c + Vector3.new(245, 0, -4), math.rad(-90), "TROPHY HALL", Color3.fromRGB(177, 140, 255), CORAL)
end

local function buildColosseumPortal(root: Instance)
	local p = Instance.new("Folder")
	p.Name = "ColosseumPortal"
	p.Parent = root
	local base = Vector3.new(128, GROUND, -300)
	Build.cyl(p, CFrame.new(base + Vector3.new(0, 0.4, 0)), 0.8, 62, STONE_WARM, Enum.Material.Pavement)
	Build.cyl(p, CFrame.new(base + Vector3.new(0, 0.9, 0)), 0.4, 52, STONE_DARK, Enum.Material.Pavement)
	for i = 0, 5 do
		local a = (i / 6) * math.pi * 2 + 0.4
		Build.cyl(p, CFrame.new(base + Vector3.new(math.cos(a) * 24, 4, math.sin(a) * 24)), 6, 1.6, STONE, Enum.Material.Marble)
	end
	-- Ring arch.
	local ring = Instance.new("Folder")
	ring.Name = "Arch"
	ring.Parent = p
	for i = 0, 19 do
		local a = (i / 20) * math.pi * 2
		local pos = base + Vector3.new(math.cos(a) * 16, 20 + math.sin(a) * 16, 0)
		local seg = Build.cyl(ring, CFrame.new(pos) * CFrame.Angles(0, 0, a + math.pi / 2), 5.4, 2.6, STONE, Enum.Material.Marble)
		seg.CastShadow = true
	end
	local disc = Build.part({
		size = Vector3.new(29, 29, 0.4),
		cf = CFrame.new(base + Vector3.new(0, 20, 0)) * CFrame.Angles(0, math.pi / 2, 0),
		color = Color3.fromRGB(64, 28, 92),
		material = Enum.Material.ForceField,
		transparency = 0.15,
		shape = Enum.PartType.Cylinder,
	}, ring)
	disc.CanQuery = false
	for i = 0, 5 do
		local a = i * math.pi / 3
		Build.part({
			size = Vector3.new(18, 0.6, 1.4),
			cf = CFrame.new(base + Vector3.new(0, 20, 0)) * CFrame.Angles(0, 0, a) * CFrame.new(0, 0, 1),
			color = TEAL,
			material = Enum.Material.Neon,
			transparency = 0.2,
		}, ring)
	end
	Build.glow(p, CFrame.new(base + Vector3.new(0, 20, 0)), Vector3.new(3, 3, 3), Color3.fromRGB(177, 140, 255))
	local portalPromptPart = Build.cyl(p, CFrame.new(base + Vector3.new(0, 1.2, -12)), 2.4, 6, Color3.fromRGB(177, 140, 255), Enum.Material.Metal)
	local portalPrompt = Instance.new("ProximityPrompt")
	portalPrompt.ActionText = "Enter the Arena"
	portalPrompt.ObjectText = "Colosseum Portal"
	portalPrompt.HoldDuration = 0.4
	portalPrompt.MaxActivationDistance = 16
	portalPrompt.RequiresLineOfSight = false
	portalPrompt.Parent = portalPromptPart
	portalPrompt.Triggered:Connect(function(player)
		if Hub.promptHook then Hub.promptHook(player, "COLOSSEUM") end
	end)
	signBoard(p, CFrame.new(base + Vector3.new(0, 40.5, 0)) * CFrame.Angles(0, math.pi / 2, 0), 30, 3.4, "COLOSSEUM", INK, GOLD, Enum.Font.GothamBlack)
	signBoard(p, CFrame.new(base + Vector3.new(-26, 8, 0)) * CFrame.Angles(0, math.pi / 2, 0), 16, 2.2, "1v1 · TEAMS · BOSS", INK, TEAL, Enum.Font.GothamBold)
	Banner(p, CFrame.new(base + Vector3.new(-30, 0, -12)), Color3.fromRGB(177, 140, 255), GOLD, 14)
	Banner(p, CFrame.new(base + Vector3.new(-30, 0, 12)), Color3.fromRGB(87, 168, 255), CORAL, 14)
end

local function buildPlotBase(root: Instance, plot: any, index: number)
	local f = Instance.new("Folder")
	f.Name = "Plot" .. plot.id
	f.Parent = root
	local center = Vector3.new(plot.centerX, GROUND, plot.centerZ)
	local towardRoad = plot.side == "West" and 1 or -1

	-- Terrace and retaining walls.
	box(f, CFrame.new(center + Vector3.new(0, 0.4, 0)), Vector3.new(240, 1.6, 264), Color3.fromRGB(198, 190, 172), Enum.Material.Pavement)
	box(f, CFrame.new(center + Vector3.new(0, 0.9, 0)), Vector3.new(222, 0.6, 246), Color3.fromRGB(176, 168, 150), Enum.Material.Pavement)
	box(f, CFrame.new(center + Vector3.new(0, 0.4, 0)), Vector3.new(196, 0.8, 222), Color3.fromRGB(126, 152, 92), Enum.Material.Grass)
	-- Steps from the road.
	local stepX = center.X + towardRoad * 122
	for i = 0, 5 do
		box(f, CFrame.new(stepX - towardRoad * i * 2.6, GROUND + 0.2 + i * 0.28, center.Z), Vector3.new(3, 0.6 + i * 0.28, 44), STONE_WARM, Enum.Material.Limestone)
	end
	box(f, CFrame.new(center.X + towardRoad * 70, GROUND + 0.35, center.Z), Vector3.new(96, 0.7, 14), STONE_WARM, Enum.Material.Cobblestone)
	-- Boundary hedges and low walls.
	for _, dz in { -124, 124 } do
		for i = -4, 4 do
			local x = center.X + i * 24
			Build.ball(f, CFrame.new(x, GROUND + 2.4, center.Z + dz), Vector3.new(16, 6, 8), Color3.fromRGB(74, 108, 62), Enum.Material.LeafyGrass)
		end
	end
	railing(f, center + Vector3.new(towardRoad * 118, 2.4, -126), center + Vector3.new(towardRoad * 118, 2.4, 126), STONE_WARM)
	-- Gate posts and banner.
	local gateX = center.X + towardRoad * 116
	for _, s in { -1, 1 } do
		local pos = Vector3.new(gateX, GROUND, center.Z + s * 26)
		box(f, CFrame.new(pos + Vector3.new(0, 6, 0)), Vector3.new(5, 12, 5), STONE, Enum.Material.Limestone)
		box(f, CFrame.new(pos + Vector3.new(0, 12.6, 0)), Vector3.new(6.4, 1.2, 6.4), GOLD, Enum.Material.Metal)
		Build.glow(f, CFrame.new(pos + Vector3.new(0, 14, 0)), Vector3.new(1.4, 1.4, 1.4), plot.b)
	end
	Banner(f, CFrame.new(center.X + towardRoad * 106, GROUND, center.Z - 34), plot.a, plot.b, 17)
	-- Heraldic floor mosaic.
	local mosaic = CFrame.new(center + Vector3.new(towardRoad * 62, 1.3, 0)) * CFrame.Angles(0, towardRoad > 0 and 0 or math.pi, 0)
	Build.cyl(f, mosaic, 0.2, 26, plot.a, Enum.Material.Pavement)
	Build.cyl(f, mosaic * CFrame.new(0, 0.1, 0), 0.2, 20, plot.b, Enum.Material.Pavement)
	Build.cyl(f, mosaic * CFrame.new(0, 0.2, 0), 0.2, 8, plot.a, Enum.Material.Pavement)
	-- Name stone by the steps.
	signBoard(f, CFrame.new(center.X + towardRoad * 96, GROUND + 4.4, center.Z + 34) * CFrame.Angles(0, towardRoad > 0 and math.pi / 2 or -math.pi / 2, 0), 16, 3.4, "PLOT " .. plot.id .. "  ·  " .. string.upper(plot.name), INK, plot.a, Enum.Font.GothamBlack)
	-- Ruined old court at the back, so even unclaimed land tells a story.
	local backX = center.X - towardRoad * 54
	local rng = Util.rng("plot_ruin_" .. plot.id)
	for i = 1, 5 do
		local z = center.Z - 60 + i * 26
		local h = 8 + rng() * 10
		Build.cyl(f, CFrame.new(backX + (rng() - 0.5) * 34, GROUND + h * 0.5, z), h, 2 + rng(), STONE_DARK, Enum.Material.Limestone)
		if i % 2 == 0 then
			box(f, CFrame.new(backX + (rng() - 0.5) * 30, GROUND + h, z), Vector3.new(10, 2, 2.4), STONE_DARK, Enum.Material.Limestone)
		end
	end
	for i = 1, 6 do
		local x = backX - 40 + i * 15
		box(f, CFrame.new(x, GROUND + 1 + rng() * 2, center.Z + 74 + rng() * 12), Vector3.new(11, 2 + rng() * 5, 2), STONE_DARK, Enum.Material.Limestone)
	end
	-- A weathered keeper statue on every plot.
	Build.cyl(f, CFrame.new(center + Vector3.new(towardRoad * 34, 2.4, 38)), 4.4, 10, STONE_DARK, Enum.Material.Slate)
	Build.ball(f, CFrame.new(center + Vector3.new(towardRoad * 34, 7.4, 38)), Vector3.new(6, 6.4, 4.6), STONE, Enum.Material.Marble)
	Build.ball(f, CFrame.new(center + Vector3.new(towardRoad * 34, 11.2, 38)), Vector3.new(3.4, 3, 3.4), STONE, Enum.Material.Marble)
	for _, s in { -1, 1 } do
		Build.wedge(f, CFrame.new(center + Vector3.new(towardRoad * 34 - 2.6, 8.6, 38 + s * 2.4)) * CFrame.Angles(0, s > 0 and math.pi or 0, math.rad(16)), Vector3.new(6, 5, 0.5), STONE, Enum.Material.Marble)
	end
	-- Planters and braziers at the entrance.
	for _, s in { -1, 1 } do
		brazier(f, Vector3.new(gateX - towardRoad * 8, GROUND, center.Z + s * 30), plot.a)
		planter(f, Vector3.new(gateX - towardRoad * 24, GROUND, center.Z + s * 44), plot.b)
	end
	-- Path from gate to old court.
	for i = 0, 9 do
		local x = center.X + towardRoad * (92 - i * 15)
		box(f, CFrame.new(x, GROUND + 1.15, center.Z), Vector3.new(13, 0.3, 12), STONE_WARM, Enum.Material.Cobblestone)
	end
	return f
end

local function buildLampsAlongRoad(root: Instance)
	local f = Instance.new("Folder")
	f.Name = "RoadFurniture"
	f.Parent = root
	for z = -60, -1120, -80 do
		for _, sx in { -52, 52 } do
			if z < -260 or math.abs(z + 220) > 190 then
				lampPost(f, Vector3.new(sx, GROUND, z), (math.floor(-z / 80) % 2 == 0) and GOLD or TEAL)
			end
		end
		if z < -400 and z > -1060 then
			local side = (math.floor(-z / 80) % 2 == 0) and -1 or 1
			bench(f, Vector3.new(side * 62, GROUND, z - 40), side > 0 and math.pi / 2 or -math.pi / 2)
		end
	end
	-- Roadside banners marking the six realms.
	for i, plot in PLOTS do
		local z = -430 - (i - 1) % 3 * 290
		local side = (i <= 3) and -1 or 1
		Banner(f, CFrame.new(side * 66, GROUND, z + 60), plot.a, plot.b, 15)
	end
end

local function buildSpawn(root: Instance)
	local f = Instance.new("Folder")
	f.Name = "Spawn"
	f.Parent = root
	local pos = Vector3.new(0, GROUND, -235)
	Build.cyl(f, CFrame.new(pos + Vector3.new(0, 0.3, 0)), 0.6, 40, STONE_WARM, Enum.Material.Pavement)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "DragonKingdomSpawn"
	spawn.Size = Vector3.new(34, 1, 34)
	spawn.CFrame = CFrame.new(pos + Vector3.new(0, 1, 0))
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = f
	Build.cyl(f, CFrame.new(pos + Vector3.new(0, 0.7, 0)), 0.3, 32, Color3.fromRGB(168, 148, 112), Enum.Material.Pavement)
	for i = 0, 5 do
		local a = (i / 6) * math.pi * 2
		Build.ball(f, CFrame.new(pos + Vector3.new(math.cos(a) * 15, 1.2, math.sin(a) * 15)), Vector3.new(2.4, 1.2, 2.4), GOLD, Enum.Material.Neon)
	end
	signBoard(f, CFrame.new(pos + Vector3.new(0, 6, -24)) * CFrame.Angles(0, math.pi, 0), 26, 3.6, "WELCOME, DRAGON THIEF", INK, GOLD, Enum.Font.GothamBlack)
	local guide = box(f, CFrame.new(pos + Vector3.new(18, 4.2, 6)) * CFrame.Angles(0, math.rad(-24), 0), Vector3.new(18, 8, 0.5), INK, Enum.Material.WoodPlanks)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 42
	sg.Parent = guide
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamMedium
	t.TextColor3 = Color3.fromRGB(242, 232, 208)
	t.TextWrapped = true
	t.TextScaled = true
	t.Text = "STEAL  →  HATCH  →  COLLECT\n\nFollow the road north to the Wilderness Gate.\nThe Colosseum portal waits east of the plaza."
	t.Parent = sg
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.08, 0)
	pad.PaddingRight = UDim.new(0.08, 0)
	pad.PaddingTop = UDim.new(0.08, 0)
	pad.PaddingBottom = UDim.new(0.08, 0)
	pad.Parent = t
	-- Quest board.
	signBoard(f, CFrame.new(pos + Vector3.new(-22, 3.4, 10)) * CFrame.Angles(0, math.rad(26), 0), 16, 6.4, "FIRST STEPS\n\n1  Steal an egg\n2  Carry it home\n3  Hatch it\n4  Claim a kingdom", INK, TEAL, Enum.Font.GothamMedium)
end

function Hub.build(): Folder
	local existing = workspace:FindFirstChild("DK_Hub_Structures")
	if existing then existing:Destroy() end
	local root = Instance.new("Folder")
	root.Name = "DK_Hub_Structures"
	root.Parent = workspace

	local decor = Instance.new("Folder")
	decor.Name = "Shell"
	decor.Parent = root
	local function step(name: string, fn: () -> any)
		local ok, err = pcall(fn)
		if not ok then error(name .. ": " .. tostring(err), 0) end
	end
	step("SeaAndRim", function() buildSeaAndRim(decor) end)
	step("Gate", function() buildGate(decor) end)
	step("Plaza", function() buildPlaza(decor) end)
	step("Shops", function() buildShops(decor) end)
	step("ColosseumPortal", function() buildColosseumPortal(decor) end)
	step("RoadFurniture", function() buildLampsAlongRoad(decor) end)
	step("Spawn", function() buildSpawn(decor) end)

	local plots = Instance.new("Folder")
	plots.Name = "Kingdoms"
	plots.Parent = root
	for i, plot in PLOTS do
		local cfg = Config.KINGDOM_PLOTS[i]
		plot.centerX = cfg.center.X
		plot.centerZ = cfg.center.Z
		plot.side = cfg.side
		step("Plot" .. i, function() buildPlotBase(plots, plot, i) end)
	end
	return root
end

Hub.PLOTS = PLOTS

return Hub
