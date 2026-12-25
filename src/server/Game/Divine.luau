--!strict
-- The Secret Divine Realm: a separate world that opens on a timer, holds a
-- strictly limited number of Divine eggs per event, and is guarded by elite
-- guardians. Each player may enter an event once, and eggs are removed from the
-- event pool the moment they are taken, so rejoining cannot farm them.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Families = require(Shared.Families)
local Species = require(Shared.Species)
local Net = require(Shared.Net)
local Build = require(script.Parent.Parent.World.Build)
local Models = require(Shared.Models)
local Runtime = require(script.Parent.Runtime)
local Inventory = require(script.Parent.Inventory)

local Divine = {}

Divine.built = false
Divine.open = false
Divine.eventIndex = 0
Divine.closesAt = 0
Divine.opensAt = 0
Divine.eggs = {} :: { any }
Divine.entries = {} :: { [number]: number }
Divine.inside = {} :: { [number]: boolean }
Divine.carried = {} :: { [number]: any }
Divine.guardian = nil :: any
Divine.folder = nil :: Folder?

local CENTER = Config.DIVINE_REALM_CENTER
local RETURN_SPOT = Vector3.new(0, 906, 35984)
local PILLAR_CENTER = CENTER + Vector3.new(0, 10, 18) -- (0, 910, 36018)
local CLIMB_START = Vector3.new(0, 914, 35998)
local CATCH_Y = 892
local CLIMB_TIERS = 6
local TIER_HEIGHT = 18
local SUMMIT_Y = PILLAR_CENTER.Y + CLIMB_TIERS * TIER_HEIGHT -- 1018 (+108 studs)
local SUMMIT_POS = Vector3.new(PILLAR_CENTER.X, SUMMIT_Y, PILLAR_CENTER.Z)
local GAZE_TELEGRAPH_SEC = 1.8
local GAZE_INSPECT_SEC = 2.2
local GAZE_MOVE_THRESHOLD = 3.8
local SUMMIT_COOLDOWN_SEC = 60

local EGG_SPOTS = {
	Vector3.new(-58, 906, 36014),
	Vector3.new(46, 906, 36022),
	Vector3.new(0, 906, 36042),
	Vector3.new(28, 906, 35994),
}

local HALO_GOLD = Color3.fromRGB(255, 240, 166)
local HALO_WARN = Color3.fromRGB(255, 92, 46)
local HALO_GAZE = Color3.fromRGB(255, 36, 36)

local haloParts: { BasePart } = {}
local summitFolder: Folder? = nil
local summitPrompt: ProximityPrompt? = nil
local summitEggModel: Instance? = nil
local summitSpeciesId: string = ""
local summitCooldownUntil = 0
local summitCycle = 0
local motherRoot: BasePart? = nil
local MOTHER_HOME = SUMMIT_POS + Vector3.new(0, 14, 16)

local gazeState = {
	phase = "calm" :: string, -- "calm" | "telegraph" | "inspect"
	phaseUntil = 0,
	inspectStartedAt = 0,
	safeUntil = 0,
	shocked = {} :: { [number]: boolean },
	notified = {} :: { [number]: boolean },
	lastTask = {} :: { [number]: string },
}
local stepAccum = 0

local function setMotherState(state: string)
	if motherRoot and motherRoot.Parent then
		if motherRoot:GetAttribute("GuardianState") ~= state then
			motherRoot:SetAttribute("GuardianState", state)
		end
	end
end

local function setHaloColor(col: Color3)
	for _, p in haloParts do
		if p and p.Parent then
			p.Color = col
		end
	end
end

local function pickDivineSpecies(): any
	local pool = {}
	for _, family in Families.Divine do
		local list = Species.forFamily(family.id)
		if list and list[1] then
			table.insert(pool, list[1])
		end
	end
	if #pool == 0 then
		return Species.List[1]
	end
	summitCycle += 1
	return pool[((summitCycle - 1) % #pool) + 1]
end

local function spawnSummitEgg()
	if not summitFolder or not summitFolder.Parent then return end
	if summitEggModel and summitEggModel.Parent then
		summitEggModel:Destroy()
	end
	local sp = pickDivineSpecies()
	summitSpeciesId = sp.id
	local Eggs = require(Shared.Eggs)
	local design = Eggs.design(sp.id)

	local model = Instance.new("Model")
	model.Name = "SovereignSummitEgg"
	model.Parent = summitFolder

	local eggBase = SUMMIT_POS + Vector3.new(0, 2.2, 0)
	local sculpted = Models.egg(model, eggBase, 11, design.shellColor, false)
	if sculpted then
		local eggModel: Instance = if sculpted.Parent and sculpted.Parent:IsA("Model") and sculpted.Parent ~= model then sculpted.Parent else model
		eggModel.Name = "Egg_Colossal"
		Models.snapToGround(eggModel, SUMMIT_POS.Y + 1.8)
	else
		Build.ball(model, CFrame.new(SUMMIT_POS + Vector3.new(0, 7.5, 0)), Vector3.new(7.4, 9.6, 7.4), design.shellColor, Enum.Material.Marble)
		Build.ball(model, CFrame.new(SUMMIT_POS + Vector3.new(0, 11.2, 0)), Vector3.new(7.8, 2.0, 7.8), design.bandColor, Enum.Material.Neon)
	end
	local beacon = Build.glow(model, CFrame.new(SUMMIT_POS + Vector3.new(0, 14.5, 0)), Vector3.new(2.8, 2.8, 2.8), HALO_GOLD)
	beacon.Name = "SummitBeacon"

	local anchor = model:FindFirstChildWhichIsA("BasePart", true)
	if anchor then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ClaimDivineEggPrompt"
		prompt.ActionText = "Claim Divine Egg"
		prompt.ObjectText = "Sovereign's Egg · " .. sp.name
		prompt.HoldDuration = 2.6
		prompt.MaxActivationDistance = 18
		prompt.RequiresLineOfSight = false
		prompt.Parent = anchor
		summitPrompt = prompt

		prompt.PromptButtonHoldBegan:Connect(function(player)
			local profile = Runtime.profile(player.UserId)
			local str = profile and (profile.strengthLevel or 0) or 0
			local dragons = profile and #(profile.dragons or {}) or 0
			prompt.HoldDuration = math.clamp(3.2 - str * 0.08 - dragons * 0.04, 0.9, 3.2)
		end)

		prompt.Triggered:Connect(function(player)
			Divine.claimSummit(player)
		end)
	end
	summitEggModel = model
	if motherRoot and motherRoot.Parent then
		motherRoot:SetAttribute("SpeciesId", sp.id)
	end
end

local function buildCrackedShells(parent: Instance)
	local shellsFolder = Instance.new("Folder")
	shellsFolder.Name = "CrackedShellAbyss"
	shellsFolder.Parent = parent

	local placements = {
		{ offset = Vector3.new(-32, 9.5, 24), yaw = 0.4, scale = 1.15, col = Color3.fromRGB(238, 232, 248) },
		{ offset = Vector3.new(36, 9.5, 28), yaw = 1.9, scale = 1.3, col = Color3.fromRGB(246, 236, 214) },
		{ offset = Vector3.new(-42, 9.5, -8), yaw = 2.7, scale = 1.0, col = Color3.fromRGB(228, 220, 244) },
		{ offset = Vector3.new(44, 9.5, -14), yaw = 4.1, scale = 1.2, col = Color3.fromRGB(244, 228, 216) },
		{ offset = Vector3.new(-22, 9.5, 52), yaw = 5.2, scale = 1.05, col = Color3.fromRGB(236, 228, 250) },
		{ offset = Vector3.new(24, 9.5, 54), yaw = 0.9, scale = 1.25, col = Color3.fromRGB(250, 240, 220) },
	}

	for idx, spec in placements do
		local m = Instance.new("Model")
		m.Name = "CrackedGiantShell_" .. tostring(idx)
		m.Parent = shellsFolder
		local base = CENTER + spec.offset
		local s = spec.scale
		-- Tilted broken lower cup of a giant ancient egg
		local cup = Build.ball(m, CFrame.new(base + Vector3.new(0, 1.4 * s, 0)) * CFrame.Angles(math.rad(16), spec.yaw, math.rad(-14)), Vector3.new(9.5 * s, 6.2 * s, 9.5 * s), spec.col, Enum.Material.Marble)
		cup.CanCollide = true
		-- 3 jagged shell shards scattered around the break
		for j = 1, 3 do
			local a = spec.yaw + j * 2.1
			local shardPos = base + Vector3.new(math.cos(a) * (4.6 * s), 1.8 * s, math.sin(a) * (4.6 * s))
			local shard = Build.part({
				name = "ShellShard",
				size = Vector3.new(4.2 * s, 5.2 * s, 0.9 * s),
				cf = CFrame.new(shardPos) * CFrame.Angles(math.rad(28 + j * 8), a, math.rad(-18 + j * 12)),
				color = spec.col,
				material = Enum.Material.Marble,
			}, m)
			shard.CanCollide = true
		end
		-- Glowing astral crack inside the broken shell
		local crack = Build.glow(m, CFrame.new(base + Vector3.new(0, 2.2 * s, 0)), Vector3.new(3.4 * s, 0.8 * s, 3.4 * s), Color3.fromRGB(255, 206, 112))
		crack.CanCollide = false
	end
end

local function buildPowerGate(parent: Instance)
	local gatePos = Vector3.new(PILLAR_CENTER.X, PILLAR_CENTER.Y, 36001)
	local gateFolder = Instance.new("Folder")
	gateFolder.Name = "SovereignPowerGate"
	gateFolder.Parent = parent

	for side = -1, 1, 2 do
		local p = gatePos + Vector3.new(side * 9, 0, 0)
		local col = Build.cyl(gateFolder, CFrame.new(p + Vector3.new(0, 7, 0)), 14, 2.4, Color3.fromRGB(186, 176, 224), Enum.Material.Marble)
		col.CanCollide = true
		Build.glow(gateFolder, CFrame.new(p + Vector3.new(0, 14.8, 0)), Vector3.new(1.8, 1.8, 1.8), HALO_GOLD)
	end
	local lintel = Build.part({
		name = "PowerGateSign",
		size = Vector3.new(20, 4.4, 1.6),
		cf = CFrame.new(gatePos + Vector3.new(0, 14.5, 0)),
		color = Color3.fromRGB(34, 28, 56),
		material = Enum.Material.Marble,
	}, gateFolder)
	lintel.CanCollide = true

	local bb = Instance.new("BillboardGui")
	bb.Name = "PowerGateBoard"
	bb.Size = UDim2.fromOffset(360, 78)
	bb.StudsOffset = Vector3.new(0, 3.8, 0)
	bb.MaxDistance = 110
	bb.AlwaysOnTop = false
	bb.Adornee = lintel
	bb.Parent = lintel

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(20, 16, 36)
	bg.BackgroundTransparency = 0.12
	bg.Parent = bb
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = bg
	local st = Instance.new("UIStroke")
	st.Color = HALO_GOLD
	st.Thickness = 2
	st.Parent = bg

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -12, 0, 26)
	title.Position = UDim2.fromOffset(6, 4)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.Text = "THE SOVEREIGN'S NEST · DIVINE CLIMB"
	title.TextColor3 = HALO_GOLD
	title.TextScaled = true
	title.Parent = bg

	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.new(1, -12, 0, 20)
	sub.Position = UDim2.fromOffset(6, 32)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.GothamBold
	sub.Text = "RECOMMENDED: SPD 10+ · STR 10+ · FREEZE ON RED GAZE"
	sub.TextColor3 = Color3.fromRGB(255, 168, 128)
	sub.TextScaled = true
	sub.Parent = bg

	local tip = Instance.new("TextLabel")
	tip.Size = UDim2.new(1, -12, 0, 18)
	tip.Position = UDim2.fromOffset(6, 54)
	tip.BackgroundTransparency = 1
	tip.Font = Enum.Font.GothamMedium
	tip.Text = "Train on Treadmill for faster ascent, jump boost & shockwave resistance"
	tip.TextColor3 = Color3.fromRGB(190, 232, 255)
	tip.TextScaled = true
	tip.Parent = bg
end

local function buildSkyPillar(parent: Instance)
	local pillarFolder = Instance.new("Folder")
	pillarFolder.Name = "SovereignSkyPillar"
	pillarFolder.Parent = parent

	-- Central monolith spire rising from island floor (Y=910) to Summit (Y=1016)
	local coreH = SUMMIT_Y - PILLAR_CENTER.Y - 2
	local core = Build.cyl(pillarFolder, CFrame.new(PILLAR_CENTER + Vector3.new(0, coreH * 0.5, 0)), coreH, 16, Color3.fromRGB(98, 90, 134), Enum.Material.Slate)
	core.Name = "SkyPillarCore"
	core.CanCollide = true

	-- Glowing gold/astral bands wrapping the spire at each tier
	for tier = 1, CLIMB_TIERS do
		local ty = PILLAR_CENTER.Y + tier * TIER_HEIGHT
		local band = Build.cyl(pillarFolder, CFrame.new(PILLAR_CENTER.X, ty - 1, PILLAR_CENTER.Z), 1.4, 17.6, HALO_GOLD, Enum.Material.Neon)
		band.Name = "TierBand_" .. tostring(tier)
		band.CanCollide = false
		table.insert(haloParts, band)
	end

	-- 6 spiral tiers x 3 intermediate steps = 18 steps + 6 wide tier landings
	-- Start at angle -pi/2 (south, facing the arrival portal and Power Gate)
	local totalSteps = CLIMB_TIERS * 3
	for s = 1, totalSteps do
		local frac = s / totalSteps
		local stepY = PILLAR_CENTER.Y + frac * (SUMMIT_Y - PILLAR_CENTER.Y - 2)
		local isLanding = (s % 3 == 0)
		local angle = -math.pi * 0.5 + (s - 1) * (math.pi * 2 / 7.5)
		local radius = isLanding and 19.5 or 18.0
		local pos = Vector3.new(
			PILLAR_CENTER.X + math.cos(angle) * radius,
			stepY,
			PILLAR_CENTER.Z + math.sin(angle) * radius
		)
		local size = isLanding and Vector3.new(15, 2.6, 15) or Vector3.new(11, 2.0, 11)
		local mat = isLanding and Enum.Material.Marble or Enum.Material.SmoothPlastic
		local col = isLanding and Color3.fromRGB(224, 218, 246) or Color3.fromRGB(168, 158, 206)
		local stepPart = Build.part({
			name = isLanding and ("TierLanding_" .. tostring(s // 3)) or ("ClimbStep_" .. tostring(s)),
			size = size,
			cf = CFrame.new(pos) * CFrame.Angles(0, -angle, 0),
			color = col,
			material = mat,
		}, pillarFolder)
		stepPart.CanCollide = true

		-- Glowing edge rim for clear depth/sightline reading
		local rim = Build.part({
			name = "StepGlow",
			size = Vector3.new(size.X + 0.6, 0.5, size.Z + 0.6),
			cf = CFrame.new(pos + Vector3.new(0, size.Y * 0.5 + 0.1, 0)) * CFrame.Angles(0, -angle, 0),
			color = isLanding and HALO_GOLD or Color3.fromRGB(142, 224, 255),
			material = Enum.Material.Neon,
		}, pillarFolder)
		rim.CanCollide = false
		if isLanding then
			table.insert(haloParts, rim)
			-- AstralSpire accent on alternating landings
			if (s // 3) % 2 == 0 then
				local spirePos = pos + Vector3.new(math.cos(angle) * 5.2, 1.2, math.sin(angle) * 5.2)
				local crystal = Models.place("crystal", pillarFolder, spirePos, 10, angle, Color3.fromRGB(169, 139, 255), "celestial")
				if crystal then
					crystal.Name = "TierAstralSpire"
				end
			end
		end
	end

	-- Summit Nest Platform (Y = 1018)
	summitFolder = Instance.new("Folder")
	summitFolder.Name = "SovereignSummitNest"
	summitFolder.Parent = pillarFolder

	local deck = Build.cyl(summitFolder, CFrame.new(SUMMIT_POS), 3.6, 44, Color3.fromRGB(238, 234, 252), Enum.Material.Marble)
	deck.Name = "SummitDeck"
	deck.CanCollide = true
	local innerNest = Build.cyl(summitFolder, CFrame.new(SUMMIT_POS + Vector3.new(0, 1.9, 0)), 1.2, 18, Color3.fromRGB(58, 44, 88), Enum.Material.Slate)
	innerNest.Name = "SummitNestBowl"
	innerNest.CanCollide = true
	local summitRing = Build.cyl(summitFolder, CFrame.new(SUMMIT_POS + Vector3.new(0, 1.85, 0)), 0.7, 45.2, HALO_GOLD, Enum.Material.Neon)
	summitRing.Name = "SummitHaloRing"
	summitRing.CanCollide = false
	table.insert(haloParts, summitRing)

	-- Use sculpted Blender Divine_Summit_Nest when imported into ReplicatedStorage.BlenderAssets
	local blenderFolder = ReplicatedStorage:FindFirstChild("BlenderAssets")
	local nestTemplate = blenderFolder and blenderFolder:FindFirstChild("Divine_Summit_Nest")
	if nestTemplate then
		local nestClone = nestTemplate:Clone()
		nestClone.Name = "Divine_Summit_Nest"
		for _, d in nestClone:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CastShadow = false
			end
		end
		nestClone.Parent = summitFolder
		if nestClone:IsA("Model") then
			local _, sz = nestClone:GetBoundingBox()
			if sz.X > 0.01 then
				nestClone:ScaleTo(36 / math.max(sz.X, sz.Z))
			end
			nestClone:PivotTo(CFrame.new(SUMMIT_POS + Vector3.new(0, 1.8, 0)))
			Models.snapToGround(nestClone, SUMMIT_POS.Y + 1.8)
		elseif nestClone:IsA("BasePart") then
			nestClone.CFrame = CFrame.new(SUMMIT_POS + Vector3.new(0, 1.8, 0))
		end
	end

	-- 4 crowning AstralSpires framing the Sovereign's Nest
	for i = 0, 3 do
		local a = i * math.pi * 0.5 + math.pi * 0.25
		local spPos = SUMMIT_POS + Vector3.new(math.cos(a) * 18.5, 1.5, math.sin(a) * 18.5)
		local spire = Models.place("crystal", summitFolder, spPos, 16, a, HALO_GOLD, "celestial")
		if spire then
			spire.Name = "SummitSpire"
		end
	end

	-- Catch pad visual shimmer net below the island (Y = 890)
	local catchNet = Build.cyl(pillarFolder, CFrame.new(CENTER.X, CATCH_Y - 2, CENTER.Z), 1.2, 340, Color3.fromRGB(122, 198, 255), Enum.Material.ForceField)
	catchNet.Name = "AstralCatchNet"
	catchNet.Transparency = 0.68
	catchNet.CanCollide = false
	catchNet.CanQuery = false
	catchNet.CanTouch = false

	-- Colossal Sovereign Mother Dragon looming over the Summit Nest, watching climbers.
	local mRoot = Build.part({
		name = "SovereignMotherRoot",
		size = Vector3.new(6, 6, 6),
		cf = CFrame.lookAt(MOTHER_HOME, SUMMIT_POS + Vector3.new(0, 4, -22)),
		color = Color3.new(1, 1, 1),
		transparency = 1,
	}, summitFolder)
	mRoot.CanCollide = false
	mRoot.CanQuery = false
	mRoot.CanTouch = false
	mRoot:SetAttribute("RigScale", 3.4)
	mRoot:SetAttribute("GuardianState", "sleep")
	motherRoot = mRoot

	spawnSummitEgg()
	if #summitSpeciesId > 0 then
		mRoot:SetAttribute("SpeciesId", summitSpeciesId)
	end
	CollectionService:AddTag(mRoot, "DK_DragonRig")
end

function Divine.build()
	if Divine.built then return end
	Divine.built = true
	haloParts = {}
	local existing = Workspace:FindFirstChild("DK_DivineRealm")
	if existing then existing:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "DK_DivineRealm"
	folder.Parent = Workspace
	Divine.folder = folder
	-- Floating astral island.
	Build.ball(folder, CFrame.new(CENTER), Vector3.new(230, 40, 200), Color3.fromRGB(86, 78, 118), Enum.Material.Slate)
	Build.ball(folder, CFrame.new(CENTER + Vector3.new(0, 6, 0)), Vector3.new(210, 10, 180), Color3.fromRGB(206, 198, 230), Enum.Material.Marble)
	Build.cyl(folder, CFrame.new(CENTER + Vector3.new(0, 9, 0)), 2, 150, Color3.fromRGB(240, 236, 255), Enum.Material.Marble)
	for i = 0, 15 do
		local a = i / 16 * math.pi * 2
		local r = 96 + (i % 3) * 10
		local p = CENTER + Vector3.new(math.cos(a) * r, 8, math.sin(a) * r)
		Build.cyl(folder, CFrame.new(p + Vector3.new(0, 10, 0)), 22, 3.2, Color3.fromRGB(178, 168, 214), Enum.Material.Glass)
		local accent = (i % 2 == 0) and HALO_GOLD or Color3.fromRGB(169, 139, 255)
		-- Sculpted astral crystal crowning each halo pillar.
		local crystal = Models.place("crystal", folder, p + Vector3.new(0, 20.5, 0), 12, a, accent, "celestial")
		if crystal then
			crystal.Name = "HaloCrystal"
		else
			Build.ball(folder, CFrame.new(p + Vector3.new(0, 23, 0)), Vector3.new(3.2, 4.4, 3.2), accent, Enum.Material.Glass)
		end
		Build.glow(folder, CFrame.new(p + Vector3.new(0, 30, 0)), Vector3.new(1.8, 1.8, 1.8), accent)
	end
	-- Central halo (tints golden-red during Sovereign's Gaze).
	local ring = Instance.new("Folder")
	ring.Name = "Halo"
	ring.Parent = folder
	for i = 0, 23 do
		local a = i / 24 * math.pi * 2
		local seg = Build.part({ size = Vector3.new(1.6, 1.6, 7), cf = CFrame.new(CENTER + Vector3.new(math.cos(a) * 38, 42, math.sin(a) * 38)) * CFrame.Angles(0, -a, 0), color = HALO_GOLD, material = Enum.Material.Neon }, ring)
		seg.CanCollide = false
		table.insert(haloParts, seg)
	end
	-- Return portal, flanked by two sculpted astral spires.
	local portal = Build.cyl(folder, CFrame.new(RETURN_SPOT + Vector3.new(0, 6, 0)), 10, 12, Color3.fromRGB(169, 139, 255), Enum.Material.ForceField)
	portal.Transparency = 0.15
	portal.Name = "ReturnPortal"
	for side = -1, 1, 2 do
		local spirePos = RETURN_SPOT + Vector3.new(side * 9.5, 0, 0)
		local spire = Models.place("crystal", folder, spirePos, 15, side * 0.4, Color3.fromRGB(169, 139, 255), "celestial")
		if spire then
			spire.Name = "AstralSpire"
		else
			Build.cyl(folder, CFrame.new(spirePos + Vector3.new(0, 7.5, 0)), 15, 2.6, Color3.fromRGB(178, 168, 214), Enum.Material.Glass)
		end
		Build.glow(folder, CFrame.new(spirePos + Vector3.new(0, 17, 0)), Vector3.new(1.8, 1.8, 1.8), HALO_GOLD)
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Return"
	prompt.ObjectText = "Astral Gate"
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 16
	prompt.Parent = portal
	prompt.Triggered:Connect(function(player)
		Divine.leave(player)
	end)
	-- Pedestals for event eggs.
	for _, spot in EGG_SPOTS do
		Build.cyl(folder, CFrame.new(spot + Vector3.new(0, 1.4, 0)), 2.8, 9, Color3.fromRGB(210, 202, 232), Enum.Material.Marble)
		Build.glow(folder, CFrame.new(spot + Vector3.new(0, 4.6, 0)), Vector3.new(1.2, 1.2, 1.2), HALO_GOLD)
	end
	-- Elite guardian marker.
	local gRoot = Build.part({ name = "DivineGuardianRoot", size = Vector3.new(6, 6, 6), cf = CFrame.new(CENTER + Vector3.new(0, 14, 0)), color = Color3.new(1, 1, 1), transparency = 1 }, folder)
	gRoot.CanCollide = false
	gRoot.CanQuery = false
	Divine.guardian = {
		root = gRoot,
		home = CENTER + Vector3.new(0, 10, 0),
		target = nil,
		speed = Config.DIVINE_GUARDIAN_SPEED,
		stunUntil = 0,
		state = "sleep",
	}

	-- Mega-Ticket B: Sovereign's Nest Sky-Pillar, Cracked-Egg Floor & Power Gate.
	buildCrackedShells(folder)
	buildPowerGate(folder)
	buildSkyPillar(folder)
end

function Divine.isInRealm(player: Player): boolean
	if Divine.inside[player.UserId] then return true end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return false end
	local dx = root.Position.X - CENTER.X
	local dz = root.Position.Z - CENTER.Z
	return (dx * dx + dz * dz) <= (280 * 280) and root.Position.Y >= 860
end

-- Power-driven climb scaling inside DK_DivineRealm:
-- SPD boosts walk/climb agility and JumpPower (capped safely); low-SPD players
-- feel a slight climb weight so training on the treadmill visibly pays off.
function Divine.climbModifiers(_player: Player, profile: any): (number, number)
	local spd = profile and (tonumber(profile.speedLevel) or 0) or 0
	local speedDelta = spd < 5 and -2 or math.clamp((spd - 4) * 0.45, 0, 12)
	local jumpPower = math.clamp(Config.JUMP_POWER + spd * 0.65, Config.JUMP_POWER, 68)
	return speedDelta, jumpPower
end

function Divine.onCharacterRemoving(player: Player)
	local userId = player.UserId
	local wasInside = Divine.inside[userId] == true
	local carriedEgg = Divine.carried[userId]
	if carriedEgg then
		Divine.carried[userId] = nil
		carriedEgg.taken = false
		carriedEgg.carrier = nil
		if carriedEgg.model and carriedEgg.model.Parent then
			carriedEgg.model:PivotTo(CFrame.new(carriedEgg.spot + Vector3.new(0, 5, 0)))
			for _, d in carriedEgg.model:GetDescendants() do
				if d:IsA("ProximityPrompt") then
					d.Enabled = true
				end
			end
		end
	end
	if Divine.guardian and Divine.guardian.target == userId then
		Divine.guardian.target = nil
		Divine.guardian.state = "sleep"
		if Divine.guardian.root and Divine.guardian.root.Parent then
			Divine.guardian.root.CFrame = CFrame.new(Divine.guardian.home)
		end
	end
	Divine.inside[userId] = nil
	gazeState.shocked[userId] = nil
	gazeState.lastTask[userId] = nil
	if wasInside or gazeState.notified[userId] then
		gazeState.notified[userId] = nil
		Net.send(player, Net.EV.DIVINE, { gazePhase = "clear" })
	end
end

function Divine.releasePlayer(userId: number)
	Divine.inside[userId] = nil
	Divine.carried[userId] = nil
	gazeState.shocked[userId] = nil
	gazeState.notified[userId] = nil
	gazeState.lastTask[userId] = nil
end

function Divine.claimSummit(player: Player)
	local now = os.clock()
	if Divine.carried[player.UserId] then
		Runtime.toast(player, "You are already carrying a Divine egg! Reach the Astral Gate!", "bad")
		return
	end
	if now < summitCooldownUntil then
		Runtime.toast(player, "The Sovereign's Nest spawns 1 Supreme Egg per minute (" .. tostring(math.ceil(summitCooldownUntil - now)) .. "s left).", "info")
		return
	end
	local spId = summitSpeciesId
	if #spId == 0 then
		spId = pickDivineSpecies().id
	end
	summitCooldownUntil = now + SUMMIT_COOLDOWN_SEC
	if summitPrompt then summitPrompt.Enabled = false end
	local carriedModel = summitEggModel
	summitEggModel = nil
	if carriedModel and carriedModel.Parent then
		for _, d in carriedModel:GetDescendants() do
			if d:IsA("ProximityPrompt") then d.Enabled = false end
			if d:IsA("BasePart") then d.CanCollide = false end
		end
	end
	Divine.carried[player.UserId] = {
		index = 0,
		speciesId = spId,
		spot = SUMMIT_POS,
		model = carriedModel,
		taken = true,
		carrier = player.UserId,
		summit = true,
	}
	Net.broadcast(Net.EV.TOAST, { text = player.DisplayName .. " stole the Supreme Divine Egg! Intercept them before the Astral Gate!", kind = "good" })
	for _, p in Players:GetPlayers() do
		if Divine.isInRealm(p) then
			Net.send(p, Net.EV.FX, { kind = "divine_summit_claim", position = SUMMIT_POS, userId = player.UserId })
			Net.send(p, Net.EV.DIVINE, { gazePhase = "clear" })
		end
	end
	setHaloColor(HALO_GOLD)
	setMotherState("pursue")
	gazeState.phase = "calm"
	gazeState.phaseUntil = now + 5
	for _, p in Players:GetPlayers() do
		gazeState.lastTask[p.UserId] = nil
	end
end

function Divine.stealCarried(attacker: Player, defender: Player): boolean
	local egg = Divine.carried[defender.UserId]
	if not egg then return false end
	if Divine.carried[attacker.UserId] then
		Runtime.toast(attacker, "You are already carrying a Divine egg!", "bad")
		return false
	end
	Divine.carried[defender.UserId] = nil
	egg.carrier = attacker.UserId
	Divine.carried[attacker.UserId] = egg
	if Divine.guardian and Divine.guardian.target == defender.UserId then
		Divine.guardian.target = attacker.UserId
	end
	Net.broadcast(Net.EV.TOAST, { text = attacker.DisplayName .. " beat " .. defender.DisplayName .. " and stole the Divine Egg!", kind = "good" })
	return true
end

function Divine.schedule()
	Divine.opensAt = os.clock() + Config.DIVINE_FIRST_DELAY
	Divine.closesAt = 0
end

function Divine.startEvent()
	Divine.eventIndex += 1
	Divine.open = true
	Divine.closesAt = os.clock() + Config.DIVINE_DURATION
	Divine.eggs = {}
	Divine.entries = {}
	Divine.carried = {}
	Divine.inside = {}
	Divine.build()
	-- Fill the limited pool with distinct Divine species.
	local pool = {}
	for _, family in Families.Divine do
		table.insert(pool, Species.forFamily(family.id)[1])
	end
	for i = 1, math.min(Config.DIVINE_EGG_COUNT, #pool) do
		local sp = pool[((i - 1 + Divine.eventIndex) % #pool) + 1]
		local spot = EGG_SPOTS[i]
		local model = Instance.new("Model")
		model.Name = "DivineEgg_" .. i
		model.Parent = Divine.folder
		local design = require(Shared.Eggs).design(sp.id)
		local sculpted = Models.egg(model, spot + Vector3.new(0, 2.8, 0), 6.8, design.shellColor, false)
		if sculpted then
			sculpted.Name = "DivineEggShell"
			Build.glow(model, CFrame.new(spot + Vector3.new(0, 9.8, 0)), Vector3.new(2, 2, 2), design.accentColor)
		else
			Build.ball(model, CFrame.new(spot + Vector3.new(0, 5, 0)), Vector3.new(4.6, 6, 4.6), design.shellColor, Enum.Material.Marble)
			Build.ball(model, CFrame.new(spot + Vector3.new(0, 7.6, 0)), Vector3.new(4.8, 1.4, 4.8), design.bandColor, Enum.Material.Neon)
			Build.glow(model, CFrame.new(spot + Vector3.new(0, 9, 0)), Vector3.new(2, 2, 2), design.accentColor)
		end
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Take Divine Egg"
		prompt.ObjectText = sp.name
		prompt.HoldDuration = 1.2
		prompt.MaxActivationDistance = 14
		prompt.Parent = model:FindFirstChildWhichIsA("BasePart")
		local egg = { index = i, speciesId = sp.id, spot = spot, model = model, taken = false, carrier = nil }
		table.insert(Divine.eggs, egg)
		prompt.Triggered:Connect(function(player)
			Divine.take(player, egg)
		end)
	end
	Net.broadcast(Net.EV.DIVINE, { open = true, eventIndex = Divine.eventIndex, closesAt = Divine.closesAt, remaining = #Divine.eggs })
end

function Divine.endEvent()
	Divine.open = false
	for userId in Divine.carried do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			Runtime.toast(player, "The Divine Realm fades. Your egg slips into the astral sea.", "bad")
		end
	end
	Divine.carried = {}
	for userId in Divine.inside do
		local player = Players:GetPlayerByUserId(userId)
		if player then Divine.toHub(player) end
	end
	Divine.inside = {}
	for _, egg in Divine.eggs do
		if egg.model then egg.model:Destroy() end
	end
	Divine.eggs = {}
	if Divine.guardian then
		Divine.guardian.target = nil
		Divine.guardian.state = "sleep"
		Divine.guardian.root.CFrame = CFrame.new(Divine.guardian.home)
	end
	Net.broadcast(Net.EV.DIVINE, { open = false, eventIndex = Divine.eventIndex })
	Divine.opensAt = os.clock() + Config.DIVINE_INTERVAL
end

function Divine.enter(player: Player): boolean
	if not Divine.open then
		Runtime.toast(player, "The Divine Realm is sealed. It opens again soon.", "bad")
		return false
	end
	if Divine.entries[player.UserId] == Divine.eventIndex then
		Runtime.toast(player, "You have already entered this Divine event.", "bad")
		return false
	end
	local profile = Runtime.profile(player.UserId)
	if not profile or #profile.dragons < Config.DIVINE_MIN_DRAGONS then
		Runtime.toast(player, "The realm rejects you. Raise " .. Config.DIVINE_MIN_DRAGONS .. " dragons first.", "bad")
		return false
	end
	Divine.entries[player.UserId] = Divine.eventIndex
	Divine.inside[player.UserId] = true
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CFrame = CFrame.lookAt(CLIMB_START, Vector3.new(PILLAR_CENTER.X, CLIMB_START.Y, PILLAR_CENTER.Z))
		-- Arrival reveal: the client opens a tear, floods gold light in and
		-- plays the power stinger. Purely cosmetic, sent to the visitor only.
		Net.send(player, Net.EV.FX, { kind = "divine_reveal", position = root.Position })
	end
	Runtime.toast(player, "You step into the Secret Divine Realm. Ascend the Sovereign's Nest!", "good")
	return true
end

function Divine.leave(player: Player)
	local egg = Divine.carried[player.UserId]
	Divine.carried[player.UserId] = nil
	if egg then
		egg.carried = nil
		egg.carrier = nil
		if egg.model and egg.model.Parent then
			egg.model:Destroy()
		end
		local sizeClass = egg.summit and "Colossal" or "Titan"
		Inventory.addEgg(player.UserId, { speciesId = egg.speciesId, rarity = "Divine", sizeClass = sizeClass }, "divine")
		if egg.summit then
			Runtime.addCoins(player.UserId, 2500, "Sovereign's Nest Summit")
			Net.broadcast(Net.EV.TOAST, { text = player.DisplayName .. " escaped with the Supreme Divine Egg (+2,500 G)!", kind = "good" })
		else
			Runtime.toast(player, "A Divine egg hums in your satchel.", "good")
		end
	end
	gazeState.lastTask[player.UserId] = nil
	Net.send(player, Net.EV.DIVINE, { gazePhase = "clear" })
	Divine.toHub(player)
end

function Divine.toHub(player: Player)
	Divine.inside[player.UserId] = nil
	gazeState.notified[player.UserId] = nil
	gazeState.lastTask[player.UserId] = nil
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CFrame = CFrame.new(Config.SPAWN + Vector3.new(0, 4, 0))
	end
end

function Divine.take(player: Player, egg: any)
	if egg.taken or not Divine.open then return end
	if Divine.carried[player.UserId] then
		Runtime.toast(player, "You already carry a Divine egg.", "bad")
		return
	end
	egg.taken = true
	egg.carrier = player.UserId
	Divine.carried[player.UserId] = egg
	Divine.entries[player.UserId] = Divine.eventIndex
	if egg.model then
		for _, d in egg.model:GetDescendants() do
			if d:IsA("ProximityPrompt") then d.Enabled = false end
		end
	end
	if Divine.guardian then
		Divine.guardian.target = player.UserId
		Divine.guardian.state = "pursue"
	end
	Net.broadcast(Net.EV.DIVINE, { open = true, eventIndex = Divine.eventIndex, closesAt = Divine.closesAt, remaining = #Divine.eggs - 1 })
	Runtime.toast(player, "The guardian wakes. Reach the Astral Gate!", "bad")
end

-- High-frequency (0.1s) Sovereign's Gaze & Catch-Pad loop.
function Divine.step(dt: number)
	stepAccum += dt
	if stepAccum < 0.1 then return end
	stepAccum = 0
	if not Divine.built then return end

	local now = os.clock()
	-- Respawn summit egg cleanly once cooldown expires.
	if summitCooldownUntil > 0 and now >= summitCooldownUntil then
		summitCooldownUntil = 0
		spawnSummitEgg()
	end

	local realmPlayers: { Player } = {}
	local climbers: { { player: Player, root: BasePart } } = {}
	for _, player in Players:GetPlayers() do
		if Divine.isInRealm(player) then
			table.insert(realmPlayers, player)
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				-- Catch pad: falling below the island drops the climber right back to start with zero death.
				if root.Position.Y < CATCH_Y then
					root.AssemblyLinearVelocity = Vector3.zero
					root.CFrame = CFrame.lookAt(CLIMB_START, Vector3.new(PILLAR_CENTER.X, CLIMB_START.Y, PILLAR_CENTER.Z))
					Runtime.toast(player, "Astral Catch-Net saved you — instant retry!", "info")
				elseif root.Position.Y >= PILLAR_CENTER.Y + 4 and root.Position.Y < SUMMIT_Y - 2 then
					table.insert(climbers, { player = player, root = root })
				end
			end
		elseif gazeState.notified[player.UserId] then
			gazeState.notified[player.UserId] = nil
			gazeState.lastTask[player.UserId] = nil
			Net.send(player, Net.EV.DIVINE, { gazePhase = "clear" })
		end
	end

	-- Hover & orient the Sovereign Mother Dragon over the Summit Nest toward the highest climber.
	if motherRoot and motherRoot.Parent then
		local hoverY = math.sin(now * 1.4) * 1.6
		local watchTarget = SUMMIT_POS + Vector3.new(0, 4, -24)
		local bestY = -1e9
		for _, entry in climbers do
			if entry.root.Position.Y > bestY then
				bestY = entry.root.Position.Y
				watchTarget = entry.root.Position
			end
		end
		local mPos = MOTHER_HOME + Vector3.new(0, hoverY, 0)
		motherRoot.CFrame = CFrame.lookAt(mPos, Vector3.new(watchTarget.X, math.min(mPos.Y - 2, watchTarget.Y + 2), watchTarget.Z))
	end

	-- Push live 4-step Divine Task objective while Sovereign's Gaze is calm.
	if gazeState.phase == "calm" and now >= gazeState.safeUntil then
		for _, p in realmPlayers do
			local char = p.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local taskText: string
				if summitCooldownUntil > now then
					taskText = "DIVINE TASK  ·  Sovereign's Nest Recharging (" .. tostring(math.ceil(summitCooldownUntil - now)) .. "s)"
				elseif root.Position.Y < PILLAR_CENTER.Y + 4 then
					taskText = "DIVINE TASK 1/4  ·  Pass the Power Gate & Climb the Sky-Pillar"
				elseif root.Position.Y < SUMMIT_Y - 4 then
					local tier = math.clamp(math.floor((root.Position.Y - PILLAR_CENTER.Y) / TIER_HEIGHT) + 1, 1, CLIMB_TIERS)
					taskText = "DIVINE TASK 2/4  ·  Climb Tier " .. tostring(tier) .. "/6  ·  Freeze on Red Gaze"
				elseif (root.Position - SUMMIT_POS).Magnitude > 18 then
					taskText = "DIVINE TASK 3/4  ·  Approach the Sovereign's Summit Nest"
				else
					taskText = "DIVINE TASK 4/4  ·  Hold [E] to Claim the Divine Egg!"
				end
				if gazeState.lastTask[p.UserId] ~= taskText then
					gazeState.lastTask[p.UserId] = taskText
					gazeState.notified[p.UserId] = true
					Net.send(p, Net.EV.DIVINE, { gazePhase = "task", text = taskText })
				end
			end
		end
	end

	if #climbers == 0 or now < summitCooldownUntil then
		if gazeState.phase ~= "calm" then
			gazeState.phase = "calm"
			gazeState.phaseUntil = 0
			setHaloColor(HALO_GOLD)
			setMotherState("sleep")
			for _, p in realmPlayers do
				gazeState.lastTask[p.UserId] = nil
			end
		end
		return
	end

	-- Initialize cycle when first climber starts ascending.
	if gazeState.phaseUntil <= 0 then
		gazeState.phase = "calm"
		gazeState.phaseUntil = now + (4.2 + math.random() * 3.4) -- 8..12s total cycle with 1.8s + 2.2s
		setHaloColor(HALO_GOLD)
		return
	end

	if gazeState.phase == "calm" and now >= gazeState.phaseUntil then
		gazeState.phase = "telegraph"
		gazeState.phaseUntil = now + GAZE_TELEGRAPH_SEC
		gazeState.shocked = {}
		setHaloColor(HALO_WARN)
		setMotherState("wake")
		for _, p in realmPlayers do
			gazeState.notified[p.UserId] = true
			gazeState.lastTask[p.UserId] = nil
			Net.send(p, Net.EV.DIVINE, { gazePhase = "telegraph", text = "SOVEREIGN MOTHER IS WAKING — FREEZE!" })
			Net.send(p, Net.EV.FX, { kind = "divine_tap", position = PILLAR_CENTER + Vector3.new(0, 60, 0) })
		end
	elseif gazeState.phase == "telegraph" and now >= gazeState.phaseUntil then
		gazeState.phase = "inspect"
		gazeState.inspectStartedAt = now
		gazeState.phaseUntil = now + GAZE_INSPECT_SEC
		setHaloColor(HALO_GAZE)
		setMotherState("pursue")
		for _, p in realmPlayers do
			gazeState.notified[p.UserId] = true
			gazeState.lastTask[p.UserId] = nil
			Net.send(p, Net.EV.DIVINE, { gazePhase = "inspect", text = "SOVEREIGN'S GAZE — DO NOT MOVE!" })
		end
	elseif gazeState.phase == "inspect" then
		-- 0.15s grace period for network latency after telegraph ends.
		if now - gazeState.inspectStartedAt >= 0.15 then
			for _, entry in climbers do
				local uid = entry.player.UserId
				if not gazeState.shocked[uid] then
					local vel = entry.root.AssemblyLinearVelocity
					if vel.Magnitude > GAZE_MOVE_THRESHOLD then
						gazeState.shocked[uid] = true
						local profile = Runtime.profile(uid)
						local str = profile and (tonumber(profile.strengthLevel) or 0) or 0
						local resistance = math.clamp(str * 0.022, 0, 0.55)
						local force = 1 - resistance
						local out = Vector3.new(entry.root.Position.X - PILLAR_CENTER.X, 0, entry.root.Position.Z - PILLAR_CENTER.Z)
						local outDir = out.Magnitude > 0.5 and out.Unit or Vector3.new(0, 0, -1)
						entry.root.AssemblyLinearVelocity = outDir * (64 * force) + Vector3.new(0, 20 * force, 0)
						Net.send(entry.player, Net.EV.FX, { kind = "divine_shockwave", position = entry.root.Position, userId = uid })
						Net.send(entry.player, Net.EV.DIVINE, { gazePhase = "hit", text = "CAUGHT MOVING! SHOCKWAVE HIT!" })
					end
				end
			end
		end
		if now >= gazeState.phaseUntil then
			gazeState.phase = "calm"
			gazeState.phaseUntil = now + (4.0 + math.random() * 3.8)
			gazeState.safeUntil = now + 1.6
			setHaloColor(HALO_GOLD)
			setMotherState("sleep")
			for _, p in realmPlayers do
				gazeState.lastTask[p.UserId] = nil
			end
			for _, entry in climbers do
				if not gazeState.shocked[entry.player.UserId] then
					Net.send(entry.player, Net.EV.DIVINE, { gazePhase = "safe", text = "SAFE — KEEP CLIMBING" })
				end
			end
		end
	end
end

function Divine.tick()
	local t = os.clock()
	if Divine.open and t >= Divine.closesAt then
		Divine.endEvent()
	elseif not Divine.open and t >= Divine.opensAt and Divine.opensAt > 0 then
		Divine.startEvent()
	end
	local g = Divine.guardian
	for userId, egg in pairs(Divine.carried) do
		local player = Players:GetPlayerByUserId(userId)
		local char = player and player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not player then
			-- Carrier disconnected: put the egg back on its pedestal.
			Divine.carried[userId] = nil
			egg.taken = false
			egg.carrier = nil
			if egg.model then
				egg.model:PivotTo(CFrame.new(egg.spot + Vector3.new(0, 5, 0)))
				for _, d in egg.model:GetDescendants() do
					if d:IsA("ProximityPrompt") then d.Enabled = true end
				end
			end
		elseif root then
			if egg.model and egg.model.Parent then
				egg.model:PivotTo(root.CFrame * CFrame.new(0, 4.5, -3.2))
			end
			if g and g.target == userId then
				local delta = root.Position - g.root.Position
				local dist = delta.Magnitude
				if t > g.stunUntil and dist > 1 then
					local step = math.min(g.speed * 0.1, dist)
					g.root.CFrame = CFrame.lookAt(g.root.Position + delta.Unit * step, root.Position)
				end
				if dist < 8 and t > g.stunUntil then
					-- Caught: the egg returns to its pedestal for another player.
					Divine.carried[userId] = nil
					egg.taken = false
					egg.carrier = nil
					egg.model:PivotTo(CFrame.new(egg.spot + Vector3.new(0, 5, 0)))
					for _, d in egg.model:GetDescendants() do
						if d:IsA("ProximityPrompt") then d.Enabled = true end
					end
					g.target = nil
					g.state = "sleep"
					g.root.CFrame = CFrame.new(g.home)
					Runtime.toast(player, "The elite guardian reclaims the egg.", "bad")
					Divine.toHub(player)
				end
				if dist > Config.DIVINE_GUARDIAN_TERRITORY * 2 then
					g.target = nil
					g.state = "sleep"
				end
			end
		end
	end
end

return Divine
