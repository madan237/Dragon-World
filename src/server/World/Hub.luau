--!strict
-- The hub: central plaza, shops, six kingdom plots, wilderness gate, sea horizon
-- and the Colosseum portal. Built once at server start from original part
-- geometry. Plot furniture is deliberately non-empty even while unclaimed so
-- the world never looks like an empty set of slots.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Build = require(script.Parent.Build)
local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local Models = require(ReplicatedStorage.Shared.Models)

local Hub = {}

-- Set by the session layer so prompts can route interactions without Hub
-- depending on gameplay modules.
Hub.promptHook = nil :: any

local GROUND = 12.0
-- Stylized fantasy sanctuary palette: carved warm limestone, weathered sandstone,
-- mossy stone curbs, aged cedar timber, and layered botanical greens.
local STONE = Color3.fromRGB(232, 220, 196)
local STONE_DARK = Color3.fromRGB(118, 108, 96)
local STONE_WARM = Color3.fromRGB(206, 186, 148)
local MOSS_CURB = Color3.fromRGB(98, 118, 86)
local SLATE_ACCENT = Color3.fromRGB(88, 98, 112)
local GOLD = Color3.fromRGB(238, 194, 86)
local CORAL = Color3.fromRGB(236, 108, 72)
local TEAL = Color3.fromRGB(64, 204, 194)
local INK = Color3.fromRGB(40, 32, 28)
local WOOD = Color3.fromRGB(168, 112, 64)
local LEAF = Color3.fromRGB(92, 176, 82)
local LEAF_DARK = Color3.fromRGB(58, 128, 66)
local FLOWER_COLORS = {
	Color3.fromRGB(255, 122, 170),
	Color3.fromRGB(255, 214, 74),
	Color3.fromRGB(126, 200, 255),
	Color3.fromRGB(196, 140, 255),
	Color3.fromRGB(255, 150, 80),
}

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

local function solid(p: BasePart): BasePart
	p.CanCollide = true
	p.CanQuery = true
	return p
end

local function signBoard(parent: Instance, cf: CFrame, width: number, height: number, text: string, bg: Color3, fg: Color3, font: Enum.Font?): BasePart
	-- The text sits on the board's Front face (local -Z). Pass a cf whose
	-- LookVector points at the viewer, or use CFrame.lookAt(pos, pos + dir).
	local board = box(parent, cf, Vector3.new(width, height, 0.4), bg, Enum.Material.WoodPlanks)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 55
	sg.LightInfluence = 0.35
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
	local stroke = Instance.new("UIStroke")
	stroke.Color = (bg.R + bg.G + bg.B) > 1.8 and Color3.fromRGB(255, 252, 240) or Color3.fromRGB(44, 30, 26)
	stroke.Thickness = 2.4
	stroke.Transparency = 0.15
	stroke.Parent = label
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
	solid(box(parent, cf, Vector3.new(len, 0.5, 0.6), color, Enum.Material.Limestone))
	for i = 0, math.floor(len / 9) do
		local t = i / math.max(1, math.floor(len / 9))
		local p = from:Lerp(to, t)
		solid(box(parent, CFrame.new(p + Vector3.new(0, 2.2, 0)), Vector3.new(0.9, 4.2, 0.9), color, Enum.Material.Limestone))
	end
end

local function brazier(parent: Instance, pos: Vector3, color: Color3)
	solid(box(parent, CFrame.new(pos + Vector3.new(0, 0.5, 0)), Vector3.new(3.2, 1, 3.2), STONE_DARK, Enum.Material.Slate))
	solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 3, 0)), 4.4, 1.9, Color3.fromRGB(70, 62, 64), Enum.Material.Metal))
	solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 5.1, 0)), 0.8, 3.1, Color3.fromRGB(54, 48, 50), Enum.Material.Metal))
	Build.glow(parent, CFrame.new(pos + Vector3.new(0, 5.6, 0)), Vector3.new(2.2, 2.2, 2.2), color)
	for i = 1, 3 do
		local a = (i / 3) * math.pi * 2
		Build.ball(parent, CFrame.new(pos + Vector3.new(math.cos(a) * 0.8, 6.2 + i * 0.25, math.sin(a) * 0.8)), Vector3.new(0.9, 1.6, 0.9), color, Enum.Material.Neon)
	end
end

local function planter(parent: Instance, pos: Vector3, color: Color3)
	solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 1.4, 0)), 2.8, 5.6, STONE_WARM, Enum.Material.Limestone))
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 2.9, 0)), 0.5, 5.2, Color3.fromRGB(64, 82, 52), Enum.Material.Ground)
	for i = 1, 7 do
		local a = (i / 7) * math.pi * 2
		local r = 1.5
		Build.cyl(parent, CFrame.new(pos + Vector3.new(math.cos(a) * r, 3.9, math.sin(a) * r)), 2.2, 0.2, Color3.fromRGB(70, 110, 60), Enum.Material.Grass)
		Build.ball(parent, CFrame.new(pos + Vector3.new(math.cos(a) * r, 5, math.sin(a) * r)), Vector3.new(0.8, 0.6, 0.8), color, Enum.Material.Neon)
	end
end

local function dualLanternHead(parent: Instance, center: Vector3, coreSize: Vector3, shellSize: Vector3, coreColor: Color3?, withLight: boolean?)
	local warm = coreColor or Color3.fromRGB(255, 214, 128)
	local capH = 0.28
	local capW = shellSize.X + 0.45
	local capD = shellSize.Z + 0.45
	local topCap = box(parent, CFrame.new(center + Vector3.new(0, shellSize.Y * 0.5 + capH * 0.5, 0)), Vector3.new(capW, capH, capD), STONE_DARK, Enum.Material.Metal)
	local botCap = box(parent, CFrame.new(center - Vector3.new(0, shellSize.Y * 0.5 + capH * 0.5, 0)), Vector3.new(capW * 0.9, capH, capD * 0.9), STONE_DARK, Enum.Material.Metal)
	topCap.CastShadow = false; topCap.CanTouch = false; topCap.CanQuery = false
	botCap.CastShadow = false; botCap.CanTouch = false; botCap.CanQuery = false
	local shell = Build.part({
		name = "LanternGlass",
		size = shellSize,
		cf = CFrame.new(center),
		color = Color3.fromRGB(255, 244, 218),
		material = Enum.Material.Glass,
		transparency = 0.45,
		castShadow = false,
	}, parent)
	shell.Reflectance = 0.12
	shell.CanCollide = false; shell.CanTouch = false; shell.CanQuery = false
	if withLight then
		local core = Build.glow(parent, CFrame.new(center), coreSize, warm)
		core.CastShadow = false; core.CanTouch = false; core.CanQuery = false
	else
		local core = Build.neon(parent, CFrame.new(center), coreSize, warm)
		core.CastShadow = false; core.CanTouch = false; core.CanQuery = false
	end
end

local function lampPost(parent: Instance, pos: Vector3, _color: Color3)
	local plinth = solid(box(parent, CFrame.new(pos + Vector3.new(0, 0.5, 0)), Vector3.new(2.2, 1.0, 2.2), STONE_DARK, Enum.Material.Limestone))
	plinth.CastShadow = false
	local post = solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 4.6, 0)), 8.2, 0.72, STONE_DARK, Enum.Material.WoodPlanks))
	post.CastShadow = false
	dualLanternHead(parent, pos + Vector3.new(0, 9.7, 0), Vector3.new(1.3, 1.3, 1.3), Vector3.new(2.0, 2.0, 2.0), Color3.fromRGB(255, 214, 128), true)
end

local function bench(parent: Instance, pos: Vector3, facing: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, facing, 0)
	solid(box(parent, cf * CFrame.new(0, 2, 0), Vector3.new(7, 0.6, 2.2), WOOD, Enum.Material.WoodPlanks))
	solid(box(parent, cf * CFrame.new(0, 3.4, -0.9), Vector3.new(7, 2.4, 0.5), WOOD, Enum.Material.WoodPlanks))
	for _, sx in { -2.8, 2.8 } do
		solid(box(parent, cf * CFrame.new(sx, 1, 0), Vector3.new(0.5, 2.2, 1.8), STONE_DARK, Enum.Material.Metal))
	end
end

local function fenceLine(parent: Instance, from: Vector3, to: Vector3, color: Color3?): number
	local c = color or WOOD
	-- Keep the caller's Y (GROUND): the old code flattened to y=0, burying
	-- every road fence and paddock below the hub terrain.
	local flatFrom = Vector3.new(from.X, from.Y, from.Z)
	local flatTo = Vector3.new(to.X, to.Y, to.Z)
	local len = (to - from).Magnitude
	if len < 1 then return 0 end
	local dir = (flatTo - flatFrom) / len
	local posts = math.max(1, math.floor(len / 12 + 0.5))
	for i = 0, posts do
		local p = flatFrom + dir * (len * i / posts)
		solid(box(parent, CFrame.new(p + Vector3.new(0, 3.1, 0)), Vector3.new(1.7, 6.2, 1.7), c, Enum.Material.WoodPlanks))
		box(parent, CFrame.new(p + Vector3.new(0, 6.45, 0)), Vector3.new(2.1, 0.7, 2.1), GOLD, Enum.Material.Metal)
	end
	local mid = (flatFrom + flatTo) * 0.5
	local cf = CFrame.lookAt(mid, flatTo)
	for _, y in { 2.3, 4.6 } do
		solid(box(parent, cf * CFrame.new(0, y, 0), Vector3.new(0.7, 1.1, len), c, Enum.Material.WoodPlanks))
	end
	return posts
end

local function paddock(parent: Instance, center: Vector3, halfX: number, halfZ: number, color: Color3?)
	local a = Vector3.new(center.X - halfX, center.Y, center.Z - halfZ)
	local b = Vector3.new(center.X + halfX, center.Y, center.Z - halfZ)
	local d = Vector3.new(center.X + halfX, center.Y, center.Z + halfZ)
	local e = Vector3.new(center.X - halfX, center.Y, center.Z + halfZ)
	fenceLine(parent, a, b, color)
	fenceLine(parent, b, d, color)
	fenceLine(parent, d, e, color)
	fenceLine(parent, e, a, color)
end

local function candyTree(parent: Instance, pos: Vector3, scale: number?)
	local s = scale or 1
	-- Sculpted broadleaf mesh (trunk, roots and layered canopy) first; the
	-- procedural candy tree below is the fallback when the mesh is unavailable.
	local sculpted = Models.place("tree", parent, pos, 15.81 * s * 0.78, math.random() * math.pi * 2, LEAF, "hub")
	if sculpted then
		for i = 1, 4 do
			local a = i * 1.7
			Build.ball(parent, CFrame.new(pos + Vector3.new(math.cos(a) * 2.6 * s, 6.4 * s + (i % 2) * 0.8 * s, math.sin(a) * 2.6 * s)), Vector3.new(0.95, 0.95, 0.95) * s, FLOWER_COLORS[(i % #FLOWER_COLORS) + 1], Enum.Material.Neon)
		end
		return
	end
	local trunkH = 5.8 * s
	solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(0, trunkH * 0.5 - 0.5, 0)), trunkH + 1.0, 1.6 * s, Color3.fromRGB(150, 92, 48), Enum.Material.Wood))
	for i = 1, 3 do
		local a = (i / 3) * math.pi * 2
		Build.cyl(parent, CFrame.new(pos + Vector3.new(math.cos(a) * 1.4 * s, trunkH * 0.78, math.sin(a) * 1.4 * s)) * CFrame.Angles(0, -a, math.rad(38)), 3.2 * s, 0.7 * s, Color3.fromRGB(136, 82, 42), Enum.Material.Wood)
	end
	local crown = pos + Vector3.new(0, trunkH + 1.1 * s, 0)
	Build.ball(parent, CFrame.new(crown), Vector3.new(7.4, 6.2, 7.4) * s, LEAF, Enum.Material.LeafyGrass)
	Build.ball(parent, CFrame.new(crown + Vector3.new(-2.8 * s, -0.9 * s, 1.4 * s)), Vector3.new(5.2, 4.6, 5.2) * s, LEAF_DARK, Enum.Material.LeafyGrass)
	Build.ball(parent, CFrame.new(crown + Vector3.new(2.8 * s, -0.6 * s, -1.6 * s)), Vector3.new(5.4, 4.8, 5.4) * s, LEAF, Enum.Material.LeafyGrass)
	for i = 1, 4 do
		local a = i * 1.7
		Build.ball(parent, CFrame.new(crown + Vector3.new(math.cos(a) * 2.6 * s, 1.0 * s + (i % 2) * 0.6 * s, math.sin(a) * 2.6 * s)), Vector3.new(0.95, 0.95, 0.95) * s, FLOWER_COLORS[(i % #FLOWER_COLORS) + 1], Enum.Material.Neon)
	end
end

local function flowerBed(parent: Instance, pos: Vector3, radius: number?)
	local r = radius or 5
	solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 0.3, 0)), 0.6, r * 2.2, STONE_WARM, Enum.Material.Limestone))
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 0.62, 0)), 0.2, r * 2.0, Color3.fromRGB(92, 170, 70), Enum.Material.Grass)
	-- Sculpted flowering bushes anchoring the bed, tinted toward the hub leaf.
	local sculpted = 0
	for i = 1, 2 do
		local a = i * 2.4 + r
		local bp = pos + Vector3.new(math.cos(a) * r * 0.45, 0.55, math.sin(a) * r * 0.45)
		if Models.place("bush", parent, bp, r * (0.62 + 0.12 * i), a, LEAF, "hub") then
			sculpted += 1
		end
	end
	if sculpted > 0 then
		for i = 1, 4 do
			local a = i * 1.6 + r
			Build.ball(parent, CFrame.new(pos + Vector3.new(math.cos(a) * r * 0.78, 1.35, math.sin(a) * r * 0.78)), Vector3.new(0.8, 0.55, 0.8), FLOWER_COLORS[(i % #FLOWER_COLORS) + 1], Enum.Material.Neon)
		end
		return
	end
	local n = math.max(8, math.floor(r * 2.2))
	for i = 1, n do
		local a = (i / n) * math.pi * 2
		local rr = r * (0.25 + (i % 3) * 0.28)
		local p = pos + Vector3.new(math.cos(a) * rr, 0.75, math.sin(a) * rr)
		Build.cyl(parent, CFrame.new(p + Vector3.new(0, 0.6, 0)), 1.2, 0.16, Color3.fromRGB(60, 150, 60), Enum.Material.Grass)
		Build.ball(parent, CFrame.new(p + Vector3.new(0, 1.35, 0)), Vector3.new(1.0, 0.7, 1.0), FLOWER_COLORS[(i % #FLOWER_COLORS) + 1], Enum.Material.Neon)
	end
end

local function bunting(parent: Instance, from: Vector3, to: Vector3, topY: number, colors: { Color3 })
	local span = to - from
	local len = span.Magnitude
	if len < 8 then return end
	local dir = span / len
	local count = math.floor(len / 5)
	for i = 0, count do
		local t = i / count
		local p = from + dir * (len * t)
		local y = topY - math.sin(t * math.pi) * 2.4
		if i == 0 or i == count then
			Build.cyl(parent, CFrame.new(p.X, topY - 2.5, p.Z), 13, 0.6, STONE_DARK, Enum.Material.Metal)
		end
		if i > 0 and i < count then
			local c = colors[(i % #colors) + 1]
			box(parent, CFrame.new(p + Vector3.new(0, y, 0)) * CFrame.Angles(0, math.atan2(-dir.Z, dir.X), math.rad(45)), Vector3.new(2.4, 2.4, 0.16), c, Enum.Material.Fabric)
		end
	end
end

local function bigEgg(parent: Instance, pos: Vector3, color: Color3, scale: number?)
	local s = scale or 1
	local eggH = math.clamp(2.8 * s, 2.4, 3.2)
	local eggW = eggH * 0.74
	solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 0.6, 0)), 1.2, 8.0 * s, STONE_DARK, Enum.Material.Limestone))
	solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 1.4, 0)), 0.5, 6.2 * s, STONE, Enum.Material.Marble))
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 1.75, 0)), 0.25, 7.0 * s, GOLD, Enum.Material.Metal)
	-- Sculpted celestial egg seated cleanly on the plinth (2.4-3.2 studs tall).
	local sculpted = Models.egg(parent, pos + Vector3.new(0, 1.9, 0), eggH, color, false)
	if sculpted then
		sculpted.Reflectance = 0.08
		return
	end
	Build.ball(parent, CFrame.new(pos + Vector3.new(0, 1.9 + eggH * 0.5, 0)), Vector3.new(eggW, eggH, eggW), color, Enum.Material.Marble)
	for i = 1, 4 do
		local a = i * 1.5
		Build.ball(parent, CFrame.new(pos + Vector3.new(math.cos(a) * eggW * 0.42, 1.9 + eggH * (0.35 + i * 0.1), math.sin(a) * eggW * 0.42)), Vector3.new(0.45, 0.4, 0.45), Color3.fromRGB(255, 250, 236), Enum.Material.SmoothPlastic)
	end
end

local function dragonStatue(parent: Instance, pos: Vector3, facing: number, stone: Color3, accent: Color3)
	local cf = CFrame.new(pos) * CFrame.Angles(0, facing, 0)
	-- Stepped plinth with a gold trim ring.
	solid(box(parent, cf * CFrame.new(0, 1, 0), Vector3.new(16, 2, 16), STONE_DARK, Enum.Material.Slate))
	solid(box(parent, cf * CFrame.new(0, 2.6, 0), Vector3.new(12, 1.4, 12), stone, Enum.Material.Marble))
	solid(box(parent, cf * CFrame.new(0, 3.55, 0), Vector3.new(9.6, 0.7, 9.6), GOLD, Enum.Material.Metal))

	-- Sculpted marble dragon statue (celestial mesh strongly tinted toward the
	-- marble colour) rising from the plinth, with glowing accent eyes.
	local statue = Models.dragon(parent, cf * CFrame.new(0, 3.9, 0) * CFrame.Angles(0, math.pi, 0), 2.55, "dragon_c", stone:Lerp(Color3.new(1, 1, 1), 0.15), "Statue")
	if statue then
		for _, p in statue:GetChildren() do
			if p:IsA("MeshPart") then
				p.Material = Enum.Material.Marble
			end
		end
		Build.glow(parent, cf * CFrame.new(0, 17.4, 5.4), Vector3.new(1.4, 1.4, 1.4), accent)
		Build.glow(parent, cf * CFrame.new(0, 6.0, 4.6), Vector3.new(1.9, 1.9, 1.9), accent)
		return
	end

	-- Uniform-diameter spheres only: Roblox renders non-uniform Ball parts as
	-- a sphere sized on the smallest axis, so every body form uses one size.
	local function ball(x: number, y: number, z: number, d: number, color: Color3?, material: Enum.Material?): BasePart
		return Build.ball(parent, cf * CFrame.new(x, y, z), Vector3.new(d, d, d), color or stone, material or Enum.Material.Marble)
	end

	-- Coiled tail wrapped around the plinth.
	for i = 1, 12 do
		local a = (i / 12) * math.pi * 2
		local taper = 2.6 + (i % 4) * 0.28
		ball(math.cos(a) * 5.1, 4.5 + (i % 2) * 0.22, math.sin(a) * 5.1, taper)
	end

	-- Seated torso: heavy hips, broad chest and rising neck, facing the plaza.
	ball(0, 8.0, 0, 7.8)
	ball(0, 11.8, 0.2, 6.4)
	ball(0, 14.8, 0.5, 5.0)
	ball(0, 17.2, 1.1, 3.8)
	ball(0, 18.8, 1.8, 3.2)

	-- Limestone belly plates down the chest.
	box(parent, cf * CFrame.new(0, 6.8, 3.45) * CFrame.Angles(math.rad(-8), 0, 0), Vector3.new(3.6, 1.0, 0.9), STONE_WARM, Enum.Material.Limestone)
	box(parent, cf * CFrame.new(0, 8.3, 3.62), Vector3.new(3.2, 1.0, 0.9), STONE_WARM, Enum.Material.Limestone)
	box(parent, cf * CFrame.new(0, 9.7, 3.25) * CFrame.Angles(math.rad(10), 0, 0), Vector3.new(2.6, 0.9, 0.8), STONE_WARM, Enum.Material.Limestone)

	-- Forelegs flank a glowing pearl resting on the plinth.
	for _, s in { -1, 1 } do
		box(parent, cf * CFrame.new(s * 3.1, 6.0, 1.9) * CFrame.Angles(math.rad(-12), 0, s * math.rad(8)), Vector3.new(1.9, 4.8, 1.9), stone, Enum.Material.Marble)
		ball(s * 2.5, 4.5, 3.4, 2.6)
		for c = -1, 1 do
			box(parent, cf * CFrame.new(s * 2.5 + c * 0.7, 3.85, 4.7), Vector3.new(0.42, 0.42, 0.9), GOLD, Enum.Material.Metal)
		end
	end
	Build.glow(parent, cf * CFrame.new(0, 5.0, 4.4), Vector3.new(2.0, 2.0, 2.0), accent)

	-- Spread wings behind the shoulders: three fanned marble fingers per side
	-- (a readable silhouette from the spawn vista, not overlapping slabs).
	for _, s in { -1, 1 } do
		local sx, sy, sz = 1.9, 14.2, -1.2
		ball(s * sx, sy, sz, 3.0)
		local fingers = {
			{ angle = math.rad(16), len = 11.4, thick = 1.15 },
			{ angle = math.rad(40), len = 9.2, thick = 1.0 },
			{ angle = math.rad(64), len = 6.6, thick = 0.9 },
		}
		for f, spec in fingers do
			local a = spec.angle
			local cx = s * (sx + math.cos(a) * spec.len * 0.5)
			local cy = sy + math.sin(a) * spec.len * 0.5
			local cz = sz - (f - 1) * 0.38
			box(parent, cf * CFrame.new(cx, cy, cz) * CFrame.Angles(0, 0, s * a), Vector3.new(spec.len, spec.thick, 0.72), stone, Enum.Material.Marble)
		end
		local tipA = math.rad(16)
		ball(s * (sx + math.cos(tipA) * 11.4), sy + math.sin(tipA) * 11.4, sz, 1.1, GOLD, Enum.Material.Metal)
	end

	-- Head: cranium, snout, jaw, glowing eyes, swept horns and brow gem.
	ball(0, 20.4, 2.6, 4.6)
	box(parent, cf * CFrame.new(0, 19.9, 5.1) * CFrame.Angles(math.rad(-4), 0, 0), Vector3.new(3.2, 2.1, 3.0), stone, Enum.Material.Marble)
	box(parent, cf * CFrame.new(0, 18.55, 4.9) * CFrame.Angles(math.rad(8), 0, 0), Vector3.new(2.7, 1.0, 2.4), STONE_WARM, Enum.Material.Limestone)
	for _, s in { -1, 1 } do
		ball(s * 0.9, 20.25, 6.55, 0.42, STONE_DARK, Enum.Material.Slate)
		ball(s * 1.45, 20.85, 4.55, 0.72, accent, Enum.Material.Neon)
		ball(s * 1.25, 22.0, 1.7, 1.55)
		ball(s * 1.55, 23.1, 0.7, 1.15)
		ball(s * 1.75, 23.85, -0.3, 0.85, GOLD, Enum.Material.Metal)
	end
	Build.glow(parent, cf * CFrame.new(0, 22.15, 4.0), Vector3.new(0.95, 0.95, 0.95), accent)
end

-- Hub shell ---------------------------------------------------------------

local Banner

local function buildBoundaryWall(root: Instance)
	-- Massive perimeter wall around the whole map (hub + all 15 wilderness
	-- regions). Players cannot see outside it or escape over/through it.
	-- Built from long anchored slabs in chunks so the part count stays mobile
	-- friendly; the far walls are never the closest rendered geometry.
	local f = Instance.new("Folder")
	f.Name = "BoundaryWall"
	f.Parent = root

	local INNER_X = 412
	local THICK = 36
	local WALL_X = INNER_X + THICK * 0.5 -- 430
	local HALF_W = WALL_X + THICK * 0.5 -- 448
	local BOTTOM = -44
	local TOP = 128
	local BACK_Z = -1344
	local FRONT_Z = Config.ROUTE_LENGTH + 10
	local z0 = BACK_Z - THICK * 0.5
	local z1 = FRONT_Z - THICK * 0.5
	local span = z1 - z0

	local function slab(cf: CFrame, size: Vector3, color: Color3, material: Enum.Material, collide: boolean?)
		return Build.part({
			size = size,
			cf = cf,
			color = color,
			material = material,
			collide = collide == true,
			query = collide == true,
			castShadow = false,
		}, f)
	end

	local function wallTower(x: number, z: number, accent: Color3, scale: number)
		local s = scale or 1
		local dia = 62 * s
		local base = Build.cyl(f, CFrame.new(x, (TOP + 26 + BOTTOM) * 0.5, z), (TOP + 26) - BOTTOM, dia, STONE_DARK, Enum.Material.Limestone)
		base.CanCollide = true
		base.CastShadow = false
		local drum = Build.cyl(f, CFrame.new(x, TOP - 6, z), 46, dia + 8, STONE, Enum.Material.Limestone)
		drum.CanCollide = true
		drum.CastShadow = false
		local bandCol = accent
		Build.cyl(f, CFrame.new(x, TOP + 18, z), 7, dia + 15, GOLD, Enum.Material.Metal).CastShadow = false
		Build.cyl(f, CFrame.new(x, TOP - 22, z), 8, dia + 11, bandCol, Enum.Material.Fabric).CastShadow = false
		local dome = Build.ball(f, CFrame.new(x, TOP + 30, z), Vector3.new(dia + 10, 58 * s, dia + 10), bandCol, Enum.Material.Slate)
		dome.CastShadow = false
		Build.ball(f, CFrame.new(x, TOP + 62 * s, z), Vector3.new(7, 9, 7), GOLD, Enum.Material.Neon)
		for _, sx in { -1, 1 } do
			slab(CFrame.new(x + sx * (dia * 0.5 + 2), TOP + 30, z), Vector3.new(6, 12, 18), accent, Enum.Material.Fabric)
		end
	end

	local WALL_PLINTH = Color3.fromRGB(118, 102, 86)
	local WALL_SAND = Color3.fromRGB(168, 144, 112)
	local WALL_PILASTER = Color3.fromRGB(148, 126, 98)
	local WALL_ARCH = Color3.fromRGB(98, 92, 88)
	local WALL_CORNICE = Color3.fromRGB(204, 166, 76)
	local HILL_GREENS = {
		Color3.fromRGB(62, 120, 62),
		Color3.fromRGB(76, 136, 70),
		Color3.fromRGB(52, 104, 58),
	}

	-- Side walls running the length of the route, split into <= 1900-stud
	-- slabs (Roblox parts cap at 2048 studs). Solid warm sandstone avoids
	-- chalk-white sky washout and dark-dash artifacts from altitude.
	local chunks = math.ceil(span / 1900)
	local segLen = span / chunks
	for _, sx in { -1, 1 } do
		local xc = sx * WALL_X
		for i = 1, chunks do
			local cz = z0 + (i - 0.5) * segLen
			-- Full-height collision core in warm sandstone.
			slab(CFrame.new(xc, (TOP + BOTTOM) * 0.5, cz), Vector3.new(THICK, TOP - BOTTOM, segLen), WALL_SAND, Enum.Material.Sandstone, true)
			-- Grounded darker stone base plinth rising cleanly above Hub terrain.
			slab(CFrame.new(xc, (38 + BOTTOM) * 0.5, cz), Vector3.new(THICK + 10, 38 - BOTTOM, segLen), WALL_PLINTH, Enum.Material.Limestone)
			-- Solid continuous warm sandstone curtain facade.
			slab(CFrame.new(xc, (TOP + 38) * 0.5, cz), Vector3.new(THICK + 6, TOP - 38, segLen), WALL_SAND, Enum.Material.Sandstone)
			-- Warm bronze-gold cornice and continuous sandstone parapet.
			slab(CFrame.new(xc, TOP + 3, cz), Vector3.new(THICK + 14, 6, segLen), WALL_CORNICE, Enum.Material.Metal)
			slab(CFrame.new(xc, TOP + 11, cz), Vector3.new(THICK + 10, 12, segLen), WALL_SAND, Enum.Material.Sandstone)
		end
	end

	-- Continuous pilasters, recessed warm-umber blind arches, and banners along
	-- the full Hub perimeter + layered green hillside mounds outside the wall.
	local bannerCols = { CORAL, Color3.fromRGB(134, 104, 198), TEAL, GOLD }
	for _, sx in { -1, 1 } do
		local faceX = sx * (WALL_X - THICK * 0.5 - 3.6)
		local k = 0
		for z = 20, -1300, -112 do
			k += 1
			local c = bannerCols[(k % #bannerCols) + 1]
			-- pilaster column + sandstone capital
			slab(CFrame.new(sx * (WALL_X - THICK * 0.5 - 4.8), 64, z + 56), Vector3.new(8, 134, 14), WALL_PILASTER, Enum.Material.Sandstone)
			slab(CFrame.new(sx * (WALL_X - THICK * 0.5 - 5.6), 133, z + 56), Vector3.new(12, 6, 18), WALL_CORNICE, Enum.Material.Metal)
			-- recessed warm-umber blind arch panel breaking up wall spans
			slab(CFrame.new(faceX + sx * 1.4, 52, z), Vector3.new(2.4, 62, 62), WALL_ARCH, Enum.Material.Slate)
			slab(CFrame.new(faceX + sx * 0.6, 85, z), Vector3.new(4.2, 8, 66), WALL_PLINTH, Enum.Material.Limestone)
			-- hanging banner with bronze-gold rod and crest
			slab(CFrame.new(faceX, 84, z), Vector3.new(1.2, 48, 22), c, Enum.Material.Fabric)
			slab(CFrame.new(faceX, 109, z), Vector3.new(2.2, 3.2, 27), WALL_CORNICE, Enum.Material.Metal)
			slab(CFrame.new(faceX - sx * 0.9, 86, z), Vector3.new(0.8, 11, 11), WALL_CORNICE, Enum.Material.Metal)
			slab(CFrame.new(faceX, 55, z), Vector3.new(1.6, 6, 25), WALL_PLINTH, Enum.Material.Limestone)
		end
		-- Layered uniform-diameter green hillside mounds seated smoothly into
		-- terrain outside the perimeter wall (uniform spheres avoid Ball collapse).
		for h = 0, 8 do
			local hz = -1240 + h * 185
			local dMain = 148 + (h % 3) * 26
			local dSub = 104 + (h % 2) * 22
			local mainCol = HILL_GREENS[(h % #HILL_GREENS) + 1]
			local subCol = HILL_GREENS[((h + 1) % #HILL_GREENS) + 1]
			local m1 = Build.ball(f, CFrame.new(sx * (WALL_X + 76), GROUND - dMain * 0.28, hz), Vector3.new(dMain, dMain, dMain), mainCol, Enum.Material.Grass)
			m1.CastShadow = false; m1.CanCollide = false; m1.CanTouch = false; m1.CanQuery = false
			local m2 = Build.ball(f, CFrame.new(sx * (WALL_X + 48), GROUND - dSub * 0.30, hz + 64), Vector3.new(dSub, dSub, dSub), subCol, Enum.Material.Grass)
			m2.CastShadow = false; m2.CanCollide = false; m2.CanTouch = false; m2.CanQuery = false
		end
	end

	-- Cross walls sealing the back of the hub and the far end of region 15.
	for _, cz in { BACK_Z, FRONT_Z } do
		slab(CFrame.new(0, (TOP + BOTTOM) * 0.5, cz), Vector3.new(HALF_W * 2, TOP - BOTTOM, THICK), WALL_SAND, Enum.Material.Sandstone, true)
		slab(CFrame.new(0, (38 + BOTTOM) * 0.5, cz), Vector3.new(HALF_W * 2, 38 - BOTTOM, THICK + 10), WALL_PLINTH, Enum.Material.Limestone)
		slab(CFrame.new(0, (TOP + 38) * 0.5, cz), Vector3.new(HALF_W * 2, TOP - 38, THICK + 6), WALL_SAND, Enum.Material.Sandstone)
		slab(CFrame.new(0, TOP + 3, cz), Vector3.new(HALF_W * 2, 6, THICK + 14), WALL_CORNICE, Enum.Material.Metal)
		slab(CFrame.new(0, TOP + 11, cz), Vector3.new(HALF_W * 2, 12, THICK + 10), WALL_SAND, Enum.Material.Sandstone)
	end

	-- Perimeter towers along both sides plus four big corner towers.
	local towerStep = 560
	local towerCount = math.max(1, math.floor(span / towerStep))
	for k = 0, towerCount do
		local z = z0 + 30 + k * ((span - 60) / towerCount)
		for _, sx in { -1, 1 } do
			wallTower(sx * WALL_X, z, (k % 2 == 0) and CORAL or Color3.fromRGB(150, 108, 232), 1)
		end
	end
	for _, cz in { BACK_Z, FRONT_Z } do
		for _, sx in { -1, 1 } do
			wallTower(sx * WALL_X, cz, CORAL, 1.18)
		end
	end
end

Banner = function(parent: Instance, cf: CFrame, a: Color3, b: Color3, height: number?)
	local h = height or 12
	Build.cyl(parent, cf * CFrame.new(0, h * 0.5, 0), h, 0.4, WOOD, Enum.Material.Wood)
	local cloth = box(parent, cf * CFrame.new(0, h - 2.8, 0.3), Vector3.new(3, 5.4, 0.14), a, Enum.Material.Fabric)
	cloth.CastShadow = false
	box(parent, cf * CFrame.new(0, h - 5.4, 0.3), Vector3.new(3.2, 0.5, 0.18), b, Enum.Material.Fabric)
	Build.ball(parent, cf * CFrame.new(0, h - 2.7, 0.42), Vector3.new(0.9, 0.9, 0.2), b, Enum.Material.Neon)
	Build.ball(parent, cf * CFrame.new(0, h + 0.3, 0), Vector3.new(0.6, 0.6, 0.6), b, Enum.Material.Metal)
end

local function buildGate(root: Instance)
	local g = Instance.new("Folder")
	g.Name = "WildernessGate"
	g.Parent = root
	local z = 2
	-- Warm sandstone gate platform with mossy stone curb borders.
	box(g, CFrame.new(0, GROUND - 0.2, z - 6), Vector3.new(150, 2.4, 26), STONE_WARM, Enum.Material.Sandstone)
	for _, sz in { -19.2, 7.2 } do
		local curb = box(g, CFrame.new(0, GROUND + 0.9, z + sz), Vector3.new(152, 0.7, 1.8), MOSS_CURB, Enum.Material.Slate)
		curb.CastShadow = false; curb.CanCollide = false; curb.CanTouch = false; curb.CanQuery = false
	end
	local __snapped = Models.placeBlender("Sanctuary_Gate", g, Vector3.new(0, GROUND, z), 56, 0, nil)
	if __snapped then
		if typeof(__snapped) == "Instance" and __snapped:IsA("Model") then Models.snapToGround(__snapped, GROUND, 0) end
	else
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
	end
	-- Bracketed dual-layer warm lanterns anchored cleanly into Sanctuary_Gate pillars.
	for _, side in { -1, 1 } do
		for _, ly in { 18, 32 } do
			local lx = side * 34
			local bracket = box(g, CFrame.new(lx, GROUND + ly, z - 2.0), Vector3.new(0.8, 0.7, 4.4), STONE_DARK, Enum.Material.Metal)
			bracket.CastShadow = false; bracket.CanTouch = false; bracket.CanQuery = false
			dualLanternHead(g, Vector3.new(lx, GROUND + ly - 0.6, z - 4.2), Vector3.new(1.3, 2.0, 1.3), Vector3.new(1.9, 2.6, 1.9), Color3.fromRGB(255, 214, 128), false)
		end
	end
	-- Kept inside the lantern pillars (x = ±34) and close to the arch face, so it
	-- does not read as a loose yellow bar beside the gate.
	local gateSignPos = Vector3.new(0, GROUND + 59, z - 6)
	signBoard(g, CFrame.lookAt(gateSignPos, gateSignPos + Vector3.new(0, 0, -1)), 62, 6, "THE WILDERNESS  ·  15 REGIONS  ·  STEAL AT YOUR OWN RISK", GOLD, INK, Enum.Font.GothamBlack)
	-- Threshold strip: carved limestone & sandstone safe-line pavers.
	for i = -4, 4 do
		local paver = box(g, CFrame.new(i * 14, GROUND + 0.9, 8), Vector3.new(12, 0.4, 6), (i % 2 == 0) and GOLD or STONE, Enum.Material.Limestone)
		paver.CastShadow = false; paver.CanCollide = false; paver.CanTouch = false; paver.CanQuery = false
	end
	-- Inset stepping-stone trail from Plot 1 Quick-Gate straight to Sanctuary_Gate.
	local p1Start = Vector3.new(-42, GROUND + 0.16, -54)
	local p1End = Vector3.new(-8, GROUND + 0.16, -12)
	for step = 0, 7 do
		local t = step / 7
		local sp = p1Start:Lerp(p1End, t)
		local yaw = (step % 2 == 0) and 0.12 or -0.14
		local stone = box(g, CFrame.new(sp) * CFrame.Angles(0, yaw, 0), Vector3.new(5.6, 0.32, 4.4), (step % 2 == 0) and STONE or STONE_WARM, Enum.Material.Limestone)
		stone.CastShadow = false; stone.CanCollide = false; stone.CanTouch = false; stone.CanQuery = false
	end
end

local function buildPlaza(root: Instance)
	local p = Instance.new("Folder")
	p.Name = "Plaza"
	p.Parent = root
	local c = Vector3.new(0, GROUND, -460)
	-- Warm royal-stone courtyard paving (darker values prevent Bloom/chalk-white blowout)
	-- with crisp concentric slate and bronze-gold border trim rings.
	local COURT_OUTER = Color3.fromRGB(152, 134, 108)
	local COURT_MID = Color3.fromRGB(172, 154, 124)
	local COURT_INNER = Color3.fromRGB(156, 138, 110)
	local COURT_TRIM_SLATE = Color3.fromRGB(76, 84, 96)
	local COURT_TRIM_GOLD = Color3.fromRGB(198, 160, 74)
	local outerRing = Build.cyl(p, CFrame.new(c + Vector3.new(0, 0.28, 0)), 0.5, 184, COURT_OUTER, Enum.Material.Sandstone)
	local curbRing = Build.cyl(p, CFrame.new(c + Vector3.new(0, 0.44, 0)), 0.24, 172, COURT_TRIM_SLATE, Enum.Material.Slate)
	local midCourt = Build.cyl(p, CFrame.new(c + Vector3.new(0, 0.54, 0)), 0.2, 158, COURT_MID, Enum.Material.Sandstone)
	local midTrimSlate = Build.cyl(p, CFrame.new(c + Vector3.new(0, 0.62, 0)), 0.16, 128, COURT_TRIM_SLATE, Enum.Material.Slate)
	local midTrimGold = Build.cyl(p, CFrame.new(c + Vector3.new(0, 0.66, 0)), 0.14, 122, COURT_TRIM_GOLD, Enum.Material.Metal)
	local innerCourt = Build.cyl(p, CFrame.new(c + Vector3.new(0, 0.72, 0)), 0.18, 114, COURT_INNER, Enum.Material.Sandstone)
	local innerTrimSlate = Build.cyl(p, CFrame.new(c + Vector3.new(0, 0.78, 0)), 0.14, 72, COURT_TRIM_SLATE, Enum.Material.Slate)
	for _, disc in { outerRing, curbRing, midCourt, midTrimSlate, midTrimGold, innerCourt, innerTrimSlate } do
		disc.CastShadow = false
		disc.CanCollide = false
		disc.CanTouch = false
		disc.CanQuery = false
	end
	-- Carved tiered limestone dragon shrine plinth (replaces flat yellow/cyan disc).
	solid(Build.cyl(p, CFrame.new(c + Vector3.new(0, 0.9, 0)), 1.0, 56, MOSS_CURB, Enum.Material.Slate))
	solid(Build.cyl(p, CFrame.new(c + Vector3.new(0, 1.65, 0)), 0.9, 46, STONE_WARM, Enum.Material.Limestone))
	solid(Build.cyl(p, CFrame.new(c + Vector3.new(0, 2.35, 0)), 0.8, 36, STONE, Enum.Material.Marble))
	local goldInlay = Build.cyl(p, CFrame.new(c + Vector3.new(0, 2.8, 0)), 0.24, 38, GOLD, Enum.Material.Metal)
	goldInlay.CastShadow = false; goldInlay.CanCollide = false; goldInlay.CanTouch = false; goldInlay.CanQuery = false
	dragonStatue(p, (c + Vector3.new(0, 2.8, 0)) :: any, 0.15, STONE, TEAL)
	-- Fountain basins flanking the statue.
	for _, sx in { -62, 62 } do
		local pos = c + Vector3.new(sx, 0, 26)
		solid(Build.cyl(p, CFrame.new(pos + Vector3.new(0, 1.2, 0)), 1.6, 26, STONE_WARM, Enum.Material.Limestone))
		Build.cyl(p, CFrame.new(pos + Vector3.new(0, 1.8, 0)), 0.5, 22, Color3.fromRGB(54, 160, 178), Enum.Material.Glass)
		solid(Build.cyl(p, CFrame.new(pos + Vector3.new(0, 4.4, 0)), 5.4, 1.4, STONE_DARK, Enum.Material.Limestone))
		solid(Build.cyl(p, CFrame.new(pos + Vector3.new(0, 7, 0)), 0.6, 6.4, STONE_WARM, Enum.Material.Limestone))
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
	-- Entrance arch sign facing the spawn point, framing the statue vista.
	local archPos = c + Vector3.new(0, 13.5, 110)
	signBoard(p, CFrame.lookAt(archPos, archPos + Vector3.new(0, 0, 1)), 46, 5, "DRAGON KINGDOM", GOLD, INK, Enum.Font.GothamBlack)
	for _, sx in { -22, 22 } do
		solid(box(p, CFrame.new(c + Vector3.new(sx, 6.5, 110)), Vector3.new(2.4, 15, 2.4), WOOD, Enum.Material.WoodPlanks))
		box(p, CFrame.new(c + Vector3.new(sx, 14.4, 110)), Vector3.new(3.0, 1.2, 3.0), GOLD, Enum.Material.Metal)
		Build.glow(p, CFrame.new(c + Vector3.new(sx, 16.2, 110)), Vector3.new(1.6, 1.6, 1.6), CORAL)
	end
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
	solid(box(f, cf * CFrame.new(0, 0.6, 0), Vector3.new(20, 1.2, 14), STONE_WARM, Enum.Material.WoodPlanks))
	for _, s in { -1, 1 } do
		solid(box(f, cf * CFrame.new(s * 8.6, 6, -5.4), Vector3.new(0.8, 10, 0.8), WOOD, Enum.Material.Wood))
	end
	-- Candy-striped awning: alternating colour / cream bands on a tilted canopy.
	for i = 0, 5 do
		local x = -7.6 + i * 3.04
		local c = (i % 2 == 0) and color or Color3.fromRGB(255, 250, 240)
		box(f, cf * CFrame.new(x, 10.6, -4.8) * CFrame.Angles(math.rad(-14), 0, 0), Vector3.new(3.04, 0.6, 8.4), c, Enum.Material.Fabric)
	end
	box(f, cf * CFrame.new(0, 12.4, -8.9), Vector3.new(19.2, 1.5, 1.1), color, Enum.Material.Fabric)
	box(f, cf * CFrame.new(0, 11.9, -0.8), Vector3.new(19.2, 1.3, 1.1), color, Enum.Material.Fabric)
	local counter = solid(box(f, cf * CFrame.new(0, 4.6, -2.4), Vector3.new(18, 1, 9), WOOD, Enum.Material.WoodPlanks))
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
	solid(box(f, cf * CFrame.new(0, 8.2, -5.25), Vector3.new(16.4, 3.8, 0.4), color, Enum.Material.WoodPlanks))
	-- Goods on the counter.
	for i = -2, 2 do
		if title == "EGG MARKET" then
			local egg = Build.ball(f, cf * CFrame.new(i * 3, 5.8, -2.4), Vector3.new(1.9, 2.6, 1.9), color:Lerp(Color3.new(1, 1, 1), 0.4 + i * 0.06), Enum.Material.Marble)
			egg.CastShadow = false
			Build.ball(f, cf * CFrame.new(i * 3, 5.2, -2.4), Vector3.new(2.1, 0.5, 2.1), GOLD, Enum.Material.Metal)
		elseif title == "DRAGON EXCHANGE" then
			Build.ball(f, cf * CFrame.new(i * 3, 5.8, -2.4), Vector3.new(2, 2, 2), (i % 2 == 0) and color or GOLD, Enum.Material.Neon)
		else
			Build.cyl(f, cf * CFrame.new(i * 3, 6, -2.4), 2, 1.4, (i % 2 == 0) and color or TEAL, Enum.Material.Neon)
		end
	end
	-- Sign hung over the counter, facing the customers in front of the stall.
	-- (Front face is local -Z, so no Y rotation: shoppers stand at local -Z.)
	signBoard(f, cf * CFrame.new(0, 8.2, -5.48), 15.6, 3.2, title, color:Lerp(Color3.new(1, 1, 1), 0.66), INK, Enum.Font.GothamBlack)
	-- Lanterns at the posts.
	Build.glow(f, cf * CFrame.new(-8.6, 10.6, -5.4), Vector3.new(1.2, 1.2, 1.2), icon)
	Build.glow(f, cf * CFrame.new(8.6, 10.6, -5.4), Vector3.new(1.2, 1.2, 1.2), icon)
	return f
end

local function buildShops(root: Instance)
	local p = Instance.new("Folder")
	p.Name = "Shops"
	p.Parent = root
	local c = Vector3.new(0, GROUND, -460)
	-- Stalls face inward toward the plaza (front of the stall is local -Z).
	stall(p, c + Vector3.new(-145, 0, -54), math.rad(-90), "EGG MARKET", Color3.fromRGB(245, 164, 66), CORAL)
	stall(p, c + Vector3.new(-145, 0, -4), math.rad(-90), "SUPPLY POST", Color3.fromRGB(87, 168, 255), TEAL)
	stall(p, c + Vector3.new(145, 0, -54), math.rad(90), "DRAGON EXCHANGE", Color3.fromRGB(139, 224, 122), GOLD)
	stall(p, c + Vector3.new(145, 0, -4), math.rad(90), "TROPHY HALL", Color3.fromRGB(177, 140, 255), CORAL)
end

local function buildColosseumPortal(root: Instance)
	local p = Instance.new("Folder")
	p.Name = "ColosseumPortal"
	p.Parent = root
	local base = Vector3.new(128, GROUND, -560)
	Build.cyl(p, CFrame.new(base + Vector3.new(0, 0.4, 0)), 0.8, 62, STONE_WARM, Enum.Material.Pavement)
	Build.cyl(p, CFrame.new(base + Vector3.new(0, 0.9, 0)), 0.4, 52, STONE_DARK, Enum.Material.Pavement)
	-- Ring arch.
	local ring = Instance.new("Folder")
	ring.Name = "Arch"
	ring.Parent = p
	local colosseumPortal = Models.placeBlender("Colosseum_Portal", p, base + Vector3.new(0, 0.9, 0), 38, math.pi / 2, nil)
	if colosseumPortal then
		if colosseumPortal:IsA("Model") then Models.snapToGround(colosseumPortal, base.Y + 0.9, math.pi / 2) end
	else
		for i = 0, 5 do
			local a = (i / 6) * math.pi * 2 + 0.4
			Build.cyl(p, CFrame.new(base + Vector3.new(math.cos(a) * 24, 4, math.sin(a) * 24)), 6, 1.6, STONE, Enum.Material.Marble)
		end
		for i = 0, 19 do
			local a = (i / 20) * math.pi * 2
			local pos = base + Vector3.new(math.cos(a) * 16, 20 + math.sin(a) * 16, 0)
			local seg = Build.cyl(ring, CFrame.new(pos) * CFrame.Angles(0, 0, a + math.pi / 2), 5.4, 2.6, STONE, Enum.Material.Marble)
			seg.CastShadow = false
		end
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

-- Fenced wooden egg pen in every plot (claimed or not): straw floor, eight
-- nest rings matching Kingdoms.penSlotPosition, a gate on the road-facing
-- side with a bright sign, and the "Place Egg Here" prompt post. The server
-- validates placement/hatching against the same Config.EGG_PEN bounds.
local function buildEggPen(f: Instance, center: Vector3, towardRoad: number, plot: any)
	local EGG_PEN = Config.EGG_PEN
	local pc = center + Vector3.new(towardRoad * EGG_PEN.x, 0, EGG_PEN.z)
	local hx, hz = EGG_PEN.halfX, EGG_PEN.halfZ
	local rl = pc.X + towardRoad * hx -- road-facing fence line
	local fl = pc.X - towardRoad * hx -- far fence line
	-- The plot deck's grass top sits 0.8 above GROUND: build the pen on it so
	-- the straw floor, nests and posts are not sunk into the lawn.
	local base = GROUND + 0.8

	-- Straw floor inside the fence.
	local floor = box(f, CFrame.new(pc.X, base + 0.25, pc.Z), Vector3.new(hx * 2 - 2.4, 0.5, hz * 2 - 2.4), Color3.fromRGB(246, 216, 136), Enum.Material.Ground)
	floor.CanQuery = false

	-- Perimeter fence with a 14-stud gate opening on the road-facing side.
	local g = 7
	fenceLine(f, Vector3.new(fl, base, pc.Z - hz), Vector3.new(fl, base, pc.Z + hz), WOOD)
	fenceLine(f, Vector3.new(fl, base, pc.Z - hz), Vector3.new(rl, base, pc.Z - hz), WOOD)
	fenceLine(f, Vector3.new(fl, base, pc.Z + hz), Vector3.new(rl, base, pc.Z + hz), WOOD)
	fenceLine(f, Vector3.new(rl, base, pc.Z - hz), Vector3.new(rl, base, pc.Z - g), WOOD)
	fenceLine(f, Vector3.new(rl, base, pc.Z + g), Vector3.new(rl, base, pc.Z + hz), WOOD)

	-- Eight straw nest rings (same ring formula and heights as the placed-egg
	-- visuals in Kingdoms.penSlotPosition / Kingdoms.rebuild).
	for slot = 1, EGG_PEN.slots do
		local a = ((slot - 1) / EGG_PEN.slots) * math.pi * 2 + math.pi * 0.5
		local pos = Vector3.new(pc.X + math.cos(a) * hx * 0.62, base + 0.85, pc.Z + math.sin(a) * hz * 0.56)
		local nest = Build.cyl(f, CFrame.new(pos), 0.5, 8.4, Color3.fromRGB(214, 162, 72), Enum.Material.WoodPlanks)
		nest.CanQuery = false
		local hay = Build.cyl(f, CFrame.new(pos + Vector3.new(0, 0.2, 0)), 0.3, 6.4, Color3.fromRGB(250, 224, 132), Enum.Material.Ground)
		hay.CanQuery = false
	end

	-- Gate posts, sign and lanterns facing the road.
	for _, sz in { -1, 1 } do
		local post = solid(box(f, CFrame.new(rl, base + 5, pc.Z + sz * (g + 1.6)), Vector3.new(2.4, 10, 2.4), WOOD, Enum.Material.WoodPlanks))
		post.CastShadow = true
		box(f, CFrame.new(rl, base + 10.4, pc.Z + sz * (g + 1.6)), Vector3.new(3.0, 1.0, 3.0), GOLD, Enum.Material.Metal)
		Build.glow(f, CFrame.new(rl + towardRoad * 1.2, base + 11.2, pc.Z + sz * (g + 1.6)), Vector3.new(1.3, 1.3, 1.3), plot.a)
	end
	-- Place the pen sign cleanly above the gate lintel so it never clips or
	-- overlaps the ProximityPrompt on EggPenPost.
	local signPos = Vector3.new(rl + towardRoad * 1.45, base + 11.4, pc.Z)
	signBoard(f, CFrame.lookAt(signPos, signPos + Vector3.new(towardRoad, 0, 0)), 22, 3.8, "EGG PEN", GOLD, INK, Enum.Font.GothamBlack)

	-- Prompt post just inside the gate (client gates visibility to the owner
	-- only when carrying or holding an unplaced egg).
	local promptPos = Vector3.new(rl - towardRoad * 4.5, base, pc.Z)
	local post = solid(Build.cyl(f, CFrame.new(promptPos + Vector3.new(0, 2.2, 0)), 4.4, 2.2, WOOD, Enum.Material.WoodPlanks))
	post.Name = "EggPenPost"
	post.CastShadow = true
	post:SetAttribute("PlotId", plot.id)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PlaceEggPrompt"
	prompt.ActionText = "Place Egg Here"
	prompt.ObjectText = "Egg Pen"
	prompt.HoldDuration = 0.2
	prompt.MaxActivationDistance = 18
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("PlotId", plot.id)
	prompt.Parent = post
	prompt.Triggered:Connect(function(player)
		if Hub.promptHook then Hub.promptHook(player, "EGG_PEN") end
	end)
end

local function buildPlotBase(root: Instance, plot: any, _index: number)
	local f = Instance.new("Folder")
	f.Name = "Plot" .. plot.id
	f.Parent = root
	local center = Vector3.new(plot.centerX, GROUND, plot.centerZ)
	local towardRoad = plot.side == "West" and 1 or -1

	-- Terrace and retaining walls.
	box(f, CFrame.new(center + Vector3.new(0, 0.4, 0)), Vector3.new(240, 1.6, 264), STONE_WARM, Enum.Material.Pavement)
	box(f, CFrame.new(center + Vector3.new(0, 0.9, 0)), Vector3.new(222, 0.6, 246), Color3.fromRGB(255, 218, 140), Enum.Material.Pavement)
	box(f, CFrame.new(center + Vector3.new(0, 0.4, 0)), Vector3.new(196, 0.8, 222), Color3.fromRGB(104, 200, 78), Enum.Material.Grass)
	-- Steps from the road (seated cleanly down to GROUND so no step floats).
	local stepX = center.X + towardRoad * 122
	for i = 0, 5 do
		local stepH = 0.6 + i * 0.28
		box(f, CFrame.new(stepX - towardRoad * i * 2.6, GROUND + stepH * 0.5, center.Z), Vector3.new(3.2, stepH, 44), STONE_WARM, Enum.Material.Limestone)
	end
	box(f, CFrame.new(center.X + towardRoad * 70, GROUND + 0.35, center.Z), Vector3.new(96, 0.7, 14), STONE_WARM, Enum.Material.Sandstone)
	for _, cz in { -7.6, 7.6 } do
		local pCurb = box(f, CFrame.new(center.X + towardRoad * 70, GROUND + 0.55, center.Z + cz), Vector3.new(96, 0.45, 1.2), MOSS_CURB, Enum.Material.Slate)
		pCurb.CastShadow = false; pCurb.CanCollide = false; pCurb.CanTouch = false; pCurb.CanQuery = false
	end
	-- Organic mossy stone curb planters topped by layered foliage mounds and warm
	-- dual-layer mini-lantern posts (replaces brick hedges with neon spheres).
	for _, dz in { -124, 124 } do
		local hz = center.Z + dz
		solid(box(f, CFrame.new(center.X, GROUND + 1.0, hz), Vector3.new(198, 2.0, 6.8), MOSS_CURB, Enum.Material.Slate))
		local cap = box(f, CFrame.new(center.X, GROUND + 2.15, hz), Vector3.new(200, 0.45, 7.6), STONE_WARM, Enum.Material.Limestone)
		cap.CastShadow = false; cap.CanCollide = false; cap.CanTouch = false; cap.CanQuery = false
		for i = -4, 4 do
			local x = center.X + i * 22
			local m1 = Build.ball(f, CFrame.new(x, GROUND + 3.4, hz), Vector3.new(7.4, 4.8, 6.8), LEAF_DARK, Enum.Material.LeafyGrass)
			local m2 = Build.ball(f, CFrame.new(x - 4.8, GROUND + 3.0, hz + (i % 2 == 0 and 0.9 or -0.9)), Vector3.new(5.6, 3.8, 5.4), LEAF, Enum.Material.LeafyGrass)
			local m3 = Build.ball(f, CFrame.new(x + 5.2, GROUND + 3.2, hz + (i % 2 == 0 and -0.8 or 0.8)), Vector3.new(5.2, 4.0, 5.2), LEAF, Enum.Material.LeafyGrass)
			m1.CastShadow = false; m1.CanCollide = false; m1.CanTouch = false; m1.CanQuery = false
			m2.CastShadow = false; m2.CanCollide = false; m2.CanTouch = false; m2.CanQuery = false
			m3.CastShadow = false; m3.CanCollide = false; m3.CanTouch = false; m3.CanQuery = false
			if i == -3 or i == 0 or i == 3 then
				local post = box(f, CFrame.new(x, GROUND + 4.0, hz), Vector3.new(0.85, 3.8, 0.85), STONE_DARK, Enum.Material.WoodPlanks)
				post.CastShadow = false; post.CanCollide = false; post.CanTouch = false; post.CanQuery = false
				dualLanternHead(f, Vector3.new(x, GROUND + 6.4, hz), Vector3.new(0.85, 1.0, 0.85), Vector3.new(1.3, 1.5, 1.3), Color3.fromRGB(255, 214, 134), false)
			end
		end
	end
	-- Road-side balustrade with openings at the main steps (z=0) and North Quick-Gate (z=+100).
	railing(f, center + Vector3.new(towardRoad * 118, 2.4, -126), center + Vector3.new(towardRoad * 118, 2.4, -26), STONE_WARM)
	railing(f, center + Vector3.new(towardRoad * 118, 2.4, 26), center + Vector3.new(towardRoad * 118, 2.4, 84), STONE_WARM)
	-- North Quick-Gate steps leading straight to the Sanctuary_Gate boulevard (~60 studs).
	for i = 0, 4 do
		local qh = 0.6 + i * 0.25
		box(f, CFrame.new(stepX - towardRoad * i * 2.4, GROUND + qh * 0.5, center.Z + 100), Vector3.new(3.0, qh, 24), STONE_WARM, Enum.Material.Limestone)
	end
	-- Gate posts and banner.
	local gateX = center.X + towardRoad * 116
	for _, s in { -1, 1 } do
		local pos = Vector3.new(gateX, GROUND, center.Z + s * 26)
		solid(box(f, CFrame.new(pos + Vector3.new(0, 6, 0)), Vector3.new(5, 12, 5), STONE, Enum.Material.Limestone))
		box(f, CFrame.new(pos + Vector3.new(0, 12.6, 0)), Vector3.new(6.4, 1.2, 6.4), GOLD, Enum.Material.Metal)
		Build.glow(f, CFrame.new(pos + Vector3.new(0, 14, 0)), Vector3.new(1.4, 1.4, 1.4), plot.b)
	end
	Banner(f, CFrame.new(center.X + towardRoad * 106, GROUND, center.Z - 34), plot.a, plot.b, 17)
	-- Carved limestone courtyard medallion with recessed slate rim and subtle gold trim.
	local mosaic = CFrame.new(center + Vector3.new(towardRoad * 62, 1.25, 0)) * CFrame.Angles(0, towardRoad > 0 and 0 or math.pi, 0)
	local mBase = Build.cyl(f, mosaic, 0.26, 24, SLATE_ACCENT, Enum.Material.Slate)
	local mMid = Build.cyl(f, mosaic * CFrame.new(0, 0.14, 0), 0.24, 20, STONE, Enum.Material.Limestone)
	local mTrim = Build.cyl(f, mosaic * CFrame.new(0, 0.26, 0), 0.14, 12, GOLD, Enum.Material.Metal)
	local mCore = Build.cyl(f, mosaic * CFrame.new(0, 0.34, 0), 0.12, 8, STONE_WARM, Enum.Material.Marble)
	for _, mp in { mBase, mMid, mTrim, mCore } do
		mp.CastShadow = false; mp.CanCollide = false; mp.CanTouch = false; mp.CanQuery = false
	end
	-- Name stone by the steps (Front face must look toward the road).
	local namePos = Vector3.new(center.X + towardRoad * 96, GROUND + 4.4, center.Z + 34)
	signBoard(f, CFrame.lookAt(namePos, namePos + Vector3.new(towardRoad, 0, 0)), 18, 3.8, "PLOT " .. plot.id .. "  ·  " .. string.upper(plot.name), GOLD, INK, Enum.Font.GothamBlack)
	-- Ruined old court tucked into the far-from-road back corner, clear of
	-- the dragon avenue (z -84 / -108) and the treadmill.
	local rng = Util.rng("plot_ruin_" .. plot.id)
	for i = 1, 5 do
		local u = -95 + ((i - 1) % 3) * 7 + (rng() - 0.5) * 2.4
		local z = center.Z - 34 - math.floor((i - 1) / 3) * 18 - rng() * 4
		local h = 8 + rng() * 9
		local x = center.X + towardRoad * u
		solid(Build.cyl(f, CFrame.new(x, GROUND + h * 0.5, z), h, 2.2 + rng(), STONE_DARK, Enum.Material.Limestone))
		if i % 2 == 0 then
			solid(box(f, CFrame.new(x, GROUND + h, z + 1), Vector3.new(8, 2, 2.4), STONE_DARK, Enum.Material.Limestone))
		end
	end
	-- Fallen rubble from the old court between the treadmill and the pen.
	for i = 1, 6 do
		local u = -94 + i * 2.6
		local z = center.Z + 44 + math.floor((i - 1) / 3) * 8 + rng() * 3
		local x = center.X + towardRoad * u
		solid(box(f, CFrame.new(x, GROUND + 1 + rng() * 1.2, z), Vector3.new(7, 1.6 + rng() * 2.4, 2), STONE_DARK, Enum.Material.Limestone))
	end
	-- A weathered keeper statue on every plot.
	solid(Build.cyl(f, CFrame.new(center + Vector3.new(towardRoad * 34, 2.4, 38)), 4.4, 10, STONE_DARK, Enum.Material.Slate))
	solid(Build.ball(f, CFrame.new(center + Vector3.new(towardRoad * 34, 7.4, 38)), Vector3.new(6, 6.4, 4.6), STONE, Enum.Material.Marble))
	Build.ball(f, CFrame.new(center + Vector3.new(towardRoad * 34, 11.2, 38)), Vector3.new(3.4, 3, 3.4), STONE, Enum.Material.Marble)
	for _, s in { -1, 1 } do
		Build.wedge(f, CFrame.new(center + Vector3.new(towardRoad * 34 - 2.6, 8.6, 38 + s * 2.4)) * CFrame.Angles(0, s > 0 and math.pi or 0, math.rad(16)), Vector3.new(6, 5, 0.5), STONE, Enum.Material.Marble)
	end
	-- Planters and braziers at the entrance.
	for _, s in { -1, 1 } do
		brazier(f, Vector3.new(gateX - towardRoad * 8, GROUND, center.Z + s * 30), plot.a)
		planter(f, Vector3.new(gateX - towardRoad * 10, GROUND, center.Z + s * 50), plot.b)
	end
	-- Carved sandstone stepping path from gate to courtyard.
	for i = 0, 9 do
		local x = center.X + towardRoad * (92 - i * 15)
		local st = box(f, CFrame.new(x, GROUND + 1.15, center.Z), Vector3.new(13, 0.3, 12), (i % 2 == 0) and STONE_WARM or STONE, Enum.Material.Sandstone)
		st.CastShadow = false; st.CanCollide = false; st.CanTouch = false; st.CanQuery = false
	end
	-- Wooden egg pen on the far-from-road, +z side of every plot.
	buildEggPen(f, center, towardRoad, plot)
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
		local cfg = Config.KINGDOM_PLOTS[i]
		local z = cfg and cfg.center.Z or (-430 - (i - 1) % 3 * 290)
		local side = (i <= 3) and -1 or 1
		Banner(f, CFrame.new(side * 34, GROUND, z + 78), plot.a, plot.b, 15)
	end
end

local function decorate(root: Instance)
	local f = Instance.new("Folder")
	f.Name = "TownDecor"
	f.Parent = root
	local c = Vector3.new(0, GROUND, -460)

	-- Ring of candy trees around the plaza, skipping the road mouth.
	for i = 0, 23 do
		local a = (i / 24) * math.pi * 2
		local x = math.cos(a) * 214
		local z = c.Z + math.sin(a) * 214
		if math.abs(x) > 72 then
			candyTree(f, Vector3.new(x, GROUND, z), 1 + (i % 3) * 0.14)
		end
	end
	-- Big display eggs on marble pedestals around the plaza.
	local eggAngles = { 0, 36, 144, 180, 216 }
	for i, deg in eggAngles do
		local a = math.rad(deg)
		local pos = Vector3.new(math.cos(a) * 150, GROUND, c.Z + math.sin(a) * 150)
		bigEgg(f, pos, (i % 2 == 0) and CORAL or TEAL, 1.15)
	end
	-- Flower beds between the benches and the egg ring.
	for i = 0, 11 do
		local a = math.rad(i * 30 + 15)
		local pos = Vector3.new(math.cos(a) * 150, GROUND, c.Z + math.sin(a) * 150)
		if math.abs(pos.X) > 46 then
			flowerBed(f, pos, 5)
		end
		local b = math.rad(i * 30 + 30)
		local p2 = Vector3.new(math.cos(b) * 108, GROUND, c.Z + math.sin(b) * 108)
		if math.abs(p2.X) > 44 then
			flowerBed(f, p2, 4.2)
		end
	end
	-- Two fenced egg paddocks flanking the road between gate and plaza.
	for _, sx in { -1, 1 } do
		local center = Vector3.new(sx * 152, GROUND, -62)
		paddock(f, center, 36, 24)
		bigEgg(f, center + Vector3.new(-18, 0, 2), (sx > 0) and GOLD or Color3.fromRGB(255, 140, 200), 0.95)
		bigEgg(f, center + Vector3.new(14, 0, -6), (sx > 0) and Color3.fromRGB(196, 140, 255) or TEAL, 0.95)
		candyTree(f, center + Vector3.new(sx * 26, 0, 12), 1.15)
		flowerBed(f, center + Vector3.new(0, 0, 14), 4)
	end
	-- Fences lining both sides of the road through the kingdom plots, with
	-- candy trees and bunting strung across the road every 220 studs.
	for _, sx in { -1, 1 } do
		fenceLine(f, Vector3.new(sx * 46, GROUND, -414), Vector3.new(sx * 46, GROUND, -1080))
		for z = -470, -1060, -150 do
			candyTree(f, Vector3.new(sx * 78, GROUND, z + (sx > 0 and 30 or 0)), 1.05)
		end
	end
	for z = -340, -1010, -220 do
		bunting(f, Vector3.new(-46, GROUND, z), Vector3.new(46, GROUND, z), GROUND + 16, { CORAL, GOLD, TEAL, Color3.fromRGB(255, 140, 200) })
		flowerBed(f, Vector3.new(-56, GROUND, z - 40), 3.6)
		flowerBed(f, Vector3.new(56, GROUND, z - 40), 3.6)
	end
	-- Spawn-side welcome greenery.
	for _, pos in { Vector3.new(-40, GROUND, -186), Vector3.new(40, GROUND, -186), Vector3.new(-70, GROUND, -250), Vector3.new(70, GROUND, -250) } do
		candyTree(f, pos, 1.1)
	end
	for _, pos in { Vector3.new(-34, GROUND, -262), Vector3.new(34, GROUND, -262) } do
		flowerBed(f, pos, 4.6)
	end
	-- Colosseum approach: flower beds and trees framing the portal plaza.
	for _, pos in { Vector3.new(88, GROUND, -338), Vector3.new(168, GROUND, -338), Vector3.new(88, GROUND, -262), Vector3.new(168, GROUND, -262) } do
		flowerBed(f, pos, 4.4)
	end
	for _, pos in { Vector3.new(188, GROUND, -300), Vector3.new(72, GROUND, -300) } do
		candyTree(f, pos, 1.2)
	end
end

local function buildSpawn(root: Instance)
	local f = Instance.new("Folder")
	f.Name = "Spawn"
	f.Parent = root
	local pos = Vector3.new(Config.SPAWN.X, GROUND, Config.SPAWN.Z)
	local padOuter = Build.cyl(f, CFrame.new(pos + Vector3.new(0, 0.28, 0)), 0.56, 40, MOSS_CURB, Enum.Material.Slate)
	padOuter.CastShadow = false
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "DragonKingdomSpawn"
	spawn.Size = Vector3.new(34, 1, 34)
	spawn.CFrame = CFrame.lookAt(pos + Vector3.new(0, 1, 0), Vector3.new(0, GROUND + 1, 2))
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = f
	local padMid = Build.cyl(f, CFrame.new(pos + Vector3.new(0, 0.62, 0)), 0.3, 33, STONE_WARM, Enum.Material.Sandstone)
	local padInlay = Build.cyl(f, CFrame.new(pos + Vector3.new(0, 0.80, 0)), 0.18, 26, STONE, Enum.Material.Limestone)
	local padRing = Build.cyl(f, CFrame.new(pos + Vector3.new(0, 0.90, 0)), 0.12, 22, GOLD, Enum.Material.Metal)
	for _, sp in { padMid, padInlay, padRing } do
		sp.CastShadow = false; sp.CanCollide = false; sp.CanTouch = false; sp.CanQuery = false
	end
	for i = 0, 5 do
		local a = (i / 6) * math.pi * 2
		local bollard = Build.cyl(f, CFrame.new(pos + Vector3.new(math.cos(a) * 17, 1.0, math.sin(a) * 17)), 1.6, 1.4, STONE_DARK, Enum.Material.Limestone)
		bollard.CastShadow = false; bollard.CanCollide = false; bollard.CanTouch = false; bollard.CanQuery = false
	end
	-- Carved stone-and-timber notice pedestals (replaces bare stick signposts).
	local function noticePedestal(boardCf: CFrame, width: number, height: number, accent: Color3, text: string, paperBg: Color3)
		local plinthY = GROUND - boardCf.Position.Y
		local base = solid(box(f, boardCf * CFrame.new(0, plinthY + 0.7, 0.35), Vector3.new(width + 1.8, 1.4, 2.8), STONE_DARK, Enum.Material.Limestone))
		base.CastShadow = false
		local curb = box(f, boardCf * CFrame.new(0, plinthY + 1.55, 0.35), Vector3.new(width + 1.2, 0.4, 2.2), STONE, Enum.Material.Sandstone)
		curb.CastShadow = false; curb.CanCollide = false; curb.CanTouch = false; curb.CanQuery = false
		local backing = solid(box(f, boardCf * CFrame.new(0, 0, 0.3), Vector3.new(width + 0.8, height + 0.8, 0.6), WOOD, Enum.Material.WoodPlanks))
		backing.CastShadow = false
		signBoard(f, boardCf, width, height, text, paperBg, INK, Enum.Font.GothamBold)
		-- Sloped timber roof eaves + accent ridge cap
		local eave = box(f, boardCf * CFrame.new(0, height * 0.5 + 0.9, 0.15) * CFrame.Angles(math.rad(10), 0, 0), Vector3.new(width + 2.2, 0.7, 2.4), WOOD, Enum.Material.WoodPlanks)
		local ridge = box(f, boardCf * CFrame.new(0, height * 0.5 + 1.35, 0.25), Vector3.new(width + 2.4, 0.35, 0.7), accent, Enum.Material.Metal)
		eave.CastShadow = false; eave.CanCollide = false; eave.CanTouch = false; eave.CanQuery = false
		ridge.CastShadow = false; ridge.CanCollide = false; ridge.CanTouch = false; ridge.CanQuery = false
		local legH = math.max(2.0, (boardCf.Position.Y - height * 0.5) - (GROUND + 1.4))
		local legY = -height * 0.5 - legH * 0.5
		for _, sx in { -(width * 0.42), width * 0.42 } do
			local pillar = solid(box(f, boardCf * CFrame.new(sx, legY, 0.3), Vector3.new(1.15, legH + 0.6, 1.15), WOOD, Enum.Material.WoodPlanks))
			pillar.CastShadow = false
		end
	end
	local guidePos = pos + Vector3.new(12.5, 6.2, -34)
	local guideCf = CFrame.lookAt(guidePos, Vector3.new(pos.X + 2, guidePos.Y, pos.Z - 10))
	noticePedestal(guideCf, 12.5, 6.1, TEAL, "STEAL  →  CARRY HOME  →  PLACE  →  HATCH\n\nWilderness Gate is straight ahead (north).\nThe Colosseum portal waits across the plaza.", Color3.fromRGB(252, 244, 224))
	local questPos = pos + Vector3.new(-12.5, 5.4, -34)
	local questCf = CFrame.lookAt(questPos, Vector3.new(pos.X - 2, questPos.Y, pos.Z - 10))
	noticePedestal(questCf, 11.9, 6.2, CORAL, "FIRST STEPS\n\n1  Steal an egg in the wilderness\n2  Cross the safe line to bank it\n3  Take it to YOUR compound pen\n4  Place it, hatch it, grow your roost\n\nYour compound has your name on the gate.", Color3.fromRGB(252, 238, 198))
end

local function buildSanctuaryPond(root: Instance)
	local pond = Instance.new("Folder")
	pond.Name = "SanctuaryPond"
	pond.Parent = root
	local center = Vector3.new(46, GROUND, -22)
	-- Sunken sandy-slate basin & low stone bank (clear of Spawn -> Plot 1 -> Gate lane).
	local basin = Build.cyl(pond, CFrame.new(center + Vector3.new(0, 0.15, 0)), 0.3, 21.5, Color3.fromRGB(162, 152, 126), Enum.Material.Sand)
	basin.CastShadow = false; basin.CanCollide = false; basin.CanTouch = false; basin.CanQuery = false
	local rim = Build.cyl(pond, CFrame.new(center + Vector3.new(0, 0.35, 0)), 0.4, 23.2, Color3.fromRGB(122, 128, 134), Enum.Material.Slate)
	rim.CastShadow = false; rim.CanCollide = false; rim.CanTouch = false; rim.CanQuery = false
	-- Translucent turquoise water sheet.
	local water = Build.cyl(pond, CFrame.new(center + Vector3.new(0, 0.58, 0)), 0.16, 20.6, Color3.fromRGB(82, 206, 214), Enum.Material.Glass)
	water.Transparency = 0.35
	water.Reflectance = 0.25
	water.CastShadow = false; water.CanCollide = false; water.CanTouch = false; water.CanQuery = false
	-- 11 smooth riverbed pebbles (zero collision/shadow overhead).
	local rng = Util.rng("sanctuary_pond_pebbles")
	local pebbleCols = { Color3.fromRGB(142, 146, 150), Color3.fromRGB(178, 168, 144), Color3.fromRGB(112, 126, 132) }
	for i = 1, 11 do
		local a = (i / 11) * math.pi * 2 + rng() * 0.35
		local r = 3.2 + rng() * 6.8
		local s = 0.9 + rng() * 1.1
		local peb = Build.ball(pond, CFrame.new(center + Vector3.new(math.cos(a) * r, 0.42, math.sin(a) * r)), Vector3.new(s * 1.3, s * 0.55, s), pebbleCols[(i % #pebbleCols) + 1], Enum.Material.Pebble)
		peb.CastShadow = false; peb.CanCollide = false; peb.CanTouch = false; peb.CanQuery = false
	end
	-- Single low-rate mist emitter hovering gently over the water.
	local mist = Instance.new("ParticleEmitter")
	mist.Name = "PondMist"
	mist.Color = ColorSequence.new(Color3.fromRGB(220, 250, 255))
	mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.2), NumberSequenceKeypoint.new(1, 5.4) })
	mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.35, 0.84), NumberSequenceKeypoint.new(1, 1) })
	mist.Lifetime = NumberRange.new(4, 6)
	mist.Rate = 3
	mist.Speed = NumberRange.new(0.4, 1.0)
	mist.SpreadAngle = Vector2.new(35, 35)
	mist.LightInfluence = 0.5
	mist.Parent = water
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
	step("BoundaryWall", function() buildBoundaryWall(decor) end)
	step("Gate", function() buildGate(decor) end)
	step("Plaza", function() buildPlaza(decor) end)
	step("Shops", function() buildShops(decor) end)
	step("ColosseumPortal", function() buildColosseumPortal(decor) end)
	step("RoadFurniture", function() buildLampsAlongRoad(decor) end)
	step("Spawn", function() buildSpawn(decor) end)
	step("SanctuaryPond", function() buildSanctuaryPond(decor) end)
	step("TownDecor", function() decorate(decor) end)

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
	-- Performance pass: disable broadphase touch/query on non-collidable decorative
	-- parts (preserving ProximityPrompt hosts) and strip shadows from small decor.
	for _, inst in root:GetDescendants() do
		if inst:IsA("BasePart") then
			if not inst.CanCollide and not inst:FindFirstChildWhichIsA("ProximityPrompt") then
				inst.CanTouch = false
				inst.CanQuery = false
			end
			local sz = inst.Size
			if inst.Material == Enum.Material.Neon or (not inst.CanCollide and sz.X <= 4.5 and sz.Y <= 4.5 and sz.Z <= 4.5) then
				inst.CastShadow = false
			end
		end
	end
	return root
end

Hub.PLOTS = PLOTS

return Hub
