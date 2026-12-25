--!strict
-- Personal kingdoms: claiming a plot, visible tier upgrades, the treadmill,
-- hatchery, habitats, dragon display, and income. Every structure is rebuilt
-- from the owner's tier so upgrades are physically visible.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Upgrades = require(Shared.Upgrades)
local Species = require(Shared.Species)
local Eggs = require(Shared.Eggs)
local Util = require(Shared.Util)
local Net = require(Shared.Net)
local Models = require(Shared.Models)

local Build = require(script.Parent.Parent.World.Build)
local Runtime = require(script.Parent.Runtime)
local Profiles = require(script.Parent.Parent.Data.Profiles)
local Products = require(script.Parent.Products)
local Retention = require(script.Parent.Retention)

local Kingdoms = {}

type PlotState = {
	id: number,
	center: Vector3,
	ownerUserId: number?,
	name: string,
	tier: number,
	treadmillTier: number,
	folder: Model,
	court: Model?,
	treadmill: Model?,
	treadmillPos: Vector3?,
	treadmillBelt: BasePart?,
	treadmillDeck: BasePart?,
	belt: { BasePart },
	beltOffset: number,
	trainers: { [number]: number },
	suppressed: { [number]: boolean },
	hatchery: { [number]: string },
}

Kingdoms.plots = {} :: { [number]: PlotState }
Kingdoms.profileProvider = nil :: any
Kingdoms.onHatch = nil :: any
-- Set by Session: hatch an egg uid from a pen prompt, and handle the pen's
-- "Place Egg Here" prompt (carried egg first, else an unplaced inventory egg).
Kingdoms.hatchHook = nil :: any
Kingdoms.penHook = nil :: any
Kingdoms.warmHook = nil :: any
-- Hook set by Session for AnalyticsService onboarding funnel events.
Kingdoms.onUpgrade = nil :: ((Player) -> ())?

local GROUND = 12.4 -- center terrace top
-- Per-player timestamp of the last treadmill stats broadcast (throttled).
local statsSentAt: { [number]: number } = {}
-- Per-player cooldown after jumping or walking off the treadmill belt so
-- auto-training never snaps them back onto the belt while exiting.
local EXIT_COOLDOWN = 1.2
local exitCooldown: { [number]: number } = {}
Players.PlayerRemoving:Connect(function(player)
	statsSentAt[player.UserId] = nil
	exitCooldown[player.UserId] = nil
end)

-- Treadmill geometry. The belt deck runs along local X with the console at the
-- -X end; the runner stands on the belt facing the console. Belt slats top out
-- at treadmillPos.Y + 3.0, so a standing HumanoidRootPart sits 6 studs above
-- treadmillPos (root is 3 studs above the feet).
local BELT_HALF_X = 12.2
local BELT_HALF_Z = 4.2
local BELT_STAND = Vector3.new(2, 6.0, 0)
local BELT_FACING = Vector3.new(-1, 0, 0)
local BELT_MIN_Y = 4.4 -- root must be at/above belt-top standing height
local BELT_MAX_Y = 9.2 -- higher means jumping/teleported off

local function treadmillStandCFrame(plot: PlotState): CFrame
	local p = plot.treadmillPos or (plot.center + Vector3.new(0, 0, 0))
	local stand = p + BELT_STAND
	return CFrame.lookAt(stand, stand + BELT_FACING)
end

-- World CFrame where a runner stands on the plot's treadmill belt, facing the
-- console. Returns nil for an unknown plot.
function Kingdoms.treadmillStandPosition(plotId: number): CFrame?
	local plot = Kingdoms.plots[plotId]
	if not plot or not plot.treadmillPos then return nil end
	return treadmillStandCFrame(plot)
end

-- True only when a world position is actually on the treadmill belt (not just
-- somewhere on the compound). Training is gated on this.
function Kingdoms.isOnTreadmill(plotId: number, pos: Vector3): boolean
	local plot = Kingdoms.plots[plotId]
	if not plot or not plot.treadmillPos then return false end
	if typeof(pos) ~= "Vector3" then return false end
	local rel = pos - plot.treadmillPos
	return math.abs(rel.X) <= BELT_HALF_X
		and math.abs(rel.Z) <= BELT_HALF_Z
		and rel.Y >= BELT_MIN_Y
		and rel.Y <= BELT_MAX_Y
end

-- Run speed (studs/sec) the belt drives while training: faster with every
-- treadmill upgrade. Tier 1 = 6, tier 8 = 18.6.
function Kingdoms.treadmillRunSpeed(tier: number): number
	local t = math.clamp(math.floor(tonumber(tier) or 1), 1, Config.TREADMILL_TIERS)
	return 6 + (t - 1) * 1.8
end

function Kingdoms.isTraining(player: Player): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then return false end
	local plot = Kingdoms.plots[profile.kingdom.plotId]
	return plot ~= nil and plot.trainers[player.UserId] ~= nil
end

local function towardRoadOf(plotId: number): number
	return (plotId <= 3) and 1 or -1
end

local function plotCenter(id: number): Vector3
	local cfg = Config.KINGDOM_PLOTS[id]
	return Vector3.new(cfg.center.X, GROUND, cfg.center.Z)
end

local EGG_PEN = Config.EGG_PEN

local function penCenter(plot: PlotState): Vector3
	local toward = towardRoadOf(plot.id)
	return plot.center + Vector3.new(toward * EGG_PEN.x, 0, EGG_PEN.z)
end

-- Pen capacity grows with the kingdom tier: a starter compound holds 4 eggs,
-- then 6, then the full ring of 8 (+2 with the Extra Slots gamepass).
local function penSlots(plot: PlotState): number
	local owner = plot.ownerUserId and Runtime.player(plot.ownerUserId) or nil
	local bonus = Products.extraDragonSlots(owner)
	return math.clamp(2 + (plot.tier or 1) * 2 + bonus, 4, EGG_PEN.slots + bonus)
end

-- Ground position of the fenced egg pen for a plot.
function Kingdoms.penPosition(plotId: number): Vector3?
	local plot = Kingdoms.plots[plotId]
	if not plot then return nil end
	local c = penCenter(plot)
	return Vector3.new(c.X, GROUND + 1.0, c.Z)
end

-- True when a world position is inside the pen's usable bounds (with a small
-- approach margin so the prompt at the gate still counts).
function Kingdoms.inPenZone(plotId: number, pos: Vector3): boolean
	local plot = Kingdoms.plots[plotId]
	if not plot or typeof(pos) ~= "Vector3" then return false end
	if math.abs(pos.Y - GROUND) > 42 then return false end
	local c = penCenter(plot)
	return math.abs(pos.X - c.X) <= EGG_PEN.halfX + 5 and math.abs(pos.Z - c.Z) <= EGG_PEN.halfZ + 5
end

-- Ring of straw nests inside the pen where placed eggs sit.
function Kingdoms.penSlotPosition(plotId: number, slot: number): Vector3?
	local plot = Kingdoms.plots[plotId]
	if not plot then return nil end
	local c = penCenter(plot)
	local count = math.max(1, penSlots(plot))
	local a = ((slot - 1) / count) * math.pi * 2 + math.pi * 0.5
	return Vector3.new(c.X + math.cos(a) * (EGG_PEN.halfX * 0.62), GROUND + 1.05, c.Z + math.sin(a) * (EGG_PEN.halfZ * 0.56))
end

local function placedEggList(plotId: number): { any }
	local plot = Kingdoms.plots[plotId]
	if not plot or not plot.ownerUserId then return {} end
	local profile = Runtime.profile(plot.ownerUserId)
	local list = {}
	if not profile then return list end
	for _, egg in profile.eggs do
		if egg.placed == true and not egg.hatched then table.insert(list, egg) end
	end
	return list
end

function Kingdoms.placedEggPosition(plotId: number, uid: string): Vector3?
	local list = placedEggList(plotId)
	local plot = Kingdoms.plots[plotId]
	local slots = plot and math.max(1, penSlots(plot)) or 1
	for i, egg in list do
		if egg.uid == uid then
			return Kingdoms.penSlotPosition(plotId, ((i - 1) % slots) + 1)
		end
	end
	return nil
end

local function ensurePlotFolder(id: number): Model
	local hub = Workspace:FindFirstChild("DK_Hub_Structures")
	local kingdoms = hub and hub:FindFirstChild("Kingdoms")
	local plot = kingdoms and kingdoms:FindFirstChild("Plot" .. id)
	if not plot then
		error("Missing plot base " .. id)
	end
	local court = plot:FindFirstChild("Court")
	if court then court:Destroy() end
	local folder = Instance.new("Model")
	folder.Name = "Court"
	folder.Parent = plot
	return folder
end

-- Castle --------------------------------------------------------------------

local STONE = Color3.fromRGB(220, 212, 194)
local STONE_DARK = Color3.fromRGB(150, 142, 128)
local GOLD = Color3.fromRGB(245, 196, 81)
local INK = Color3.fromRGB(42, 36, 34)

local function solid(p: BasePart): BasePart
	p.CanCollide = true
	p.CanQuery = true
	return p
end

local function tower(parent: Instance, pos: Vector3, height: number, radius: number, roofColor: Color3, tier: number)
	-- Sculpted keep tower (cream stone, arched glowing windows, conical roof and
	-- gold star finial) replaces the cylinder + cone stack when available.
	local sculpted = Models.create("castle")
	if sculpted then
		local native = Models.assetSize("castle") or Vector3.new(10.4, 26, 10.4)
		local targetW = radius * 2.3
		local fittedH = targetW / native.X * native.Y
		local baseY = pos.Y - 0.6
		sculpted.Size = Vector3.new(targetW, fittedH, targetW * (native.Z / native.X))
		sculpted.CFrame = CFrame.new(pos.X, baseY + fittedH * 0.5, pos.Z)
		sculpted.Color = Models.tintFor(roofColor, 0.16)
		solid(sculpted)
		sculpted.Parent = parent
		Build.glow(parent, CFrame.new(pos.X, baseY + fittedH + 1.2, pos.Z), Vector3.new(1.1, 1.1, 1.1), GOLD)
		return
	end
	solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(0, height * 0.5, 0)), height, radius, STONE, Enum.Material.Limestone))
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, height + 0.6, 0)), 1.2, radius * 1.18, STONE_DARK, Enum.Material.Limestone)
	-- crenellations
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		Build.box(parent, CFrame.new(pos + Vector3.new(math.cos(a) * radius * 0.9, height + 1.4, math.sin(a) * radius * 0.9)), Vector3.new(1.2, 2, 1.2), STONE_DARK, Enum.Material.Limestone)
	end
	-- conical roof scaled with tier
	local roofH = 6 + tier * 1.6
	Build.ball(parent, CFrame.new(pos + Vector3.new(0, height + roofH * 0.42, 0)), Vector3.new(radius * 1.9, roofH, radius * 1.9), roofColor, Enum.Material.Slate)
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, height + roofH, 0)), 3.4, 0.35, GOLD, Enum.Material.Metal)
	Build.glow(parent, CFrame.new(pos + Vector3.new(0, height + roofH + 2, 0)), Vector3.new(0.9, 0.9, 0.9), GOLD)
	if tier >= 3 then
		Build.cyl(parent, CFrame.new(pos + Vector3.new(0, height * 0.62, radius * 0.86)) * CFrame.Angles(math.rad(70), 0, 0), 5.2, 0.16, INK, Enum.Material.Metal)
		Build.box(parent, CFrame.new(pos + Vector3.new(0, height * 0.62 - 2.2, radius * 0.86 + 2.1)), Vector3.new(3, 4.4, 0.12), roofColor, Enum.Material.Fabric)
	end
end

local function habitat(parent: Instance, pos: Vector3, index: number, tier: number, color: Color3, facingYaw: number?)
	local height = 4 + tier
	solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(0, height * 0.5, 0)), height, 14, STONE_DARK, Enum.Material.Limestone))
	solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(0, height + 0.2, 0)), 0.8, 15.4, GOLD, Enum.Material.Metal))
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, height + 0.4, 0)), 0.4, 12.4, Color3.fromRGB(54, 160, 178), Enum.Material.Glass)
	-- Sculpted resident dragon perched on the roost (alternating sets so the
	-- row reads as a menagerie); fallback is the original silhouette.
	local setName = (index % 2 == 0) and "dragon_c" or "dragon_e"
	local resident = Models.dragon(
		parent,
		CFrame.new(pos + Vector3.new(0, height + 0.55, 0)) * CFrame.Angles(0, facingYaw or 0, 0),
		0.52 + tier * 0.055,
		setName,
		nil,
		"Roost"
	)
	if resident then
		Models.applyDragonColors(resident, {
			primary = color,
			secondary = color:Lerp(Color3.fromRGB(246, 234, 206), 0.35),
			accent = GOLD,
			deep = color:Lerp(INK, 0.45),
		})
		return
	end
	-- little resident silhouette
	local h = 5 + tier * 0.7
	Build.ball(parent, CFrame.new(pos + Vector3.new(0, height + h * 0.4, 0)), Vector3.new(3.4, 2.6, 3.4), color:Lerp(STONE, 0.2), Enum.Material.SmoothPlastic)
	Build.ball(parent, CFrame.new(pos + Vector3.new(1.4, height + h * 0.75, 0)), Vector3.new(1.7, 1.4, 1.7), color, Enum.Material.SmoothPlastic)
	for s = -1, 1, 2 do
		Build.wedge(parent, CFrame.new(pos + Vector3.new(-0.6, height + h * 0.6, s * 1.4)) * CFrame.Angles(0, s > 0 and 0 or math.pi, math.rad(20)), Vector3.new(4, 3.4, 0.3), color, Enum.Material.SmoothPlastic)
	end
end

local function hatchery(parent: Instance, pos: Vector3, _tier: number, slots: number, eggs: { string })
	local __snapped = Models.placeBlender("Hatchery_Gazebo", parent, pos, 25, 0, nil)
	if __snapped then
		if typeof(__snapped) == "Instance" and __snapped:IsA("Model") then Models.snapToGround(__snapped, pos.Y, 0) end
	else
		solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 0.7, 0)), 1.4, 24, STONE, Enum.Material.Marble))
		Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 9, 0)) * CFrame.Angles(0, 0, 0), 0.8, 26, GOLD, Enum.Material.Metal)
		for i = 0, 5 do
			local a = i / 6 * math.pi * 2
			solid(Build.cyl(parent, CFrame.new(pos + Vector3.new(math.cos(a) * 11, 5, math.sin(a) * 11)), 10, 0.8, STONE, Enum.Material.Marble))
		end
		Build.ball(parent, CFrame.new(pos + Vector3.new(0, 11.4, 0)), Vector3.new(26, 6, 26), Color3.fromRGB(120, 88, 60), Enum.Material.Slate)
	end
	-- Warm arcane floor halo & floating sanctuary crystal above the hatchery
	local floorRing = Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 1.35, 0)), 0.16, 17.5, GOLD, Enum.Material.Neon)
	floorRing.Transparency = 0.45
	floorRing.CanCollide = false
	local beacon = Build.ball(parent, CFrame.new(pos + Vector3.new(0, 14.5, 0)), Vector3.new(2.2, 3.6, 2.2), Color3.fromRGB(255, 224, 130), Enum.Material.Neon)
	beacon.CanCollide = false
	local beaconLight = Instance.new("PointLight")
	beaconLight.Color = Color3.fromRGB(255, 214, 130)
	beaconLight.Brightness = 2.0
	beaconLight.Range = 18
	beaconLight.Shadows = false
	beaconLight.Parent = beacon
	local bAtt = Instance.new("Attachment")
	bAtt.Parent = beacon
	local bEm = Instance.new("ParticleEmitter")
	bEm.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	bEm.Color = ColorSequence.new(Color3.fromRGB(255, 232, 150), Color3.fromRGB(120, 240, 255))
	bEm.LightEmission = 1
	bEm.Rate = 6
	bEm.Lifetime = NumberRange.new(1.2, 2.2)
	bEm.Speed = NumberRange.new(1.5, 3.5)
	bEm.SpreadAngle = Vector2.new(180, 180)
	bEm.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	bEm.Parent = bAtt
	-- Pedestal altars with golden rune rims
	for i = 1, math.min(slots, 8) do
		local a = (i - 1) / math.max(1, math.min(slots, 8)) * math.pi * 2
		local p = pos + Vector3.new(math.cos(a) * 7, 2.2, math.sin(a) * 7)
		solid(Build.cyl(parent, CFrame.new(p + Vector3.new(0, 0.55, 0)), 1.1, 4.4, STONE_DARK, Enum.Material.Marble))
		local rim = Build.cyl(parent, CFrame.new(p + Vector3.new(0, 1.12, 0)), 0.14, 4.7, GOLD, Enum.Material.Neon)
		rim.Transparency = 0.25
		rim.CanCollide = false
		if eggs[i] then
			local design = Eggs.design(eggs[i])
			local sculpted = Models.egg(parent, p + Vector3.new(0, 1.25, 0), 3.0, design.shellColor, false)
			if not sculpted then
				Build.ball(parent, CFrame.new(p + Vector3.new(0, 2.6, 0)), Vector3.new(2.2, 3.0, 2.2), design.shellColor, Enum.Material.Marble)
			end
		end
	end
end

local function setNonBlocking(inst: Instance)
	if inst:IsA("BasePart") then
		inst.CanCollide = false
		inst.CanQuery = false
		inst.CanTouch = false
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
end

local function treadmillStation(parent: Instance, pos: Vector3, tier: number, _plotId: number): Model
	local model = Instance.new("Model")
	model.Name = "Treadmill"
	model.Parent = parent
	local up = Upgrades.treadmill(tier)
	local trimColor = Color3.fromHex(up.trim)
	local beltColor = Color3.fromRGB(42, 40, 46)
	local blenderTread = Models.placeBlender("Treadmill_Station", model, pos, 15.6, math.pi, nil)
	local sculpted = if blenderTread then nil else Models.create("treadmill")
	local deck: BasePart
	if blenderTread then
		blenderTread.Name = "SculptedTreadmill"
		if blenderTread:IsA("Model") then Models.snapToGround(blenderTread, pos.Y, math.pi) end
		Models.applyStructureColors(blenderTread, "treadmill", {
			primary = Color3.fromRGB(54, 58, 70),
			accent = Color3.fromRGB(72, 236, 224),
			trim = trimColor,
		})
		-- Keep side rails, posts, and frame non-blocking; ONLY BeltDeck collides.
		setNonBlocking(blenderTread)
		deck = Build.part({
			name = "BeltDeck",
			size = Vector3.new(26, 1.0, 9),
			cf = CFrame.new(pos + Vector3.new(0, 2.5, 0)),
			color = beltColor,
			material = Enum.Material.Rubber,
			collide = true,
			query = true,
			transparency = 1,
		}, model)
		Build.glow(model, CFrame.new(pos + Vector3.new(-13.6, 9.6, 0)), Vector3.new(1.3, 1.3, 1.3), GOLD)
	elseif sculpted then
		-- Sculpted treadmill: wooden/gold side rails, sloped slat belt and a
		-- glowing rune console. Native mesh is long on Z with the console at one
		-- end, so it is yawed +90° to run along X with the console on -X (the
		-- side the runner faces).
		sculpted.Name = "SculptedTreadmill"
		sculpted.Size = Vector3.new(10.4, 11.6, 28.6)
		sculpted.CFrame = CFrame.new(pos + Vector3.new(0, 4.75, 0)) * CFrame.Angles(0, -math.pi * 0.5, 0)
		setNonBlocking(sculpted)
		sculpted.Parent = model
		-- Invisible collidable belt deck keeps the gameplay surface identical
		-- (top = pos.Y + 3.0) regardless of the sculpted art.
		deck = Build.part({
			name = "BeltDeck",
			size = Vector3.new(26, 1.0, 9),
			cf = CFrame.new(pos + Vector3.new(0, 2.5, 0)),
			color = beltColor,
			material = Enum.Material.Rubber,
			collide = true,
			query = true,
			transparency = 1,
		}, model)
		Build.glow(model, CFrame.new(pos + Vector3.new(-13.6, 9.6, 0)), Vector3.new(1.3, 1.3, 1.3), GOLD)
	else
		Build.box(model, CFrame.new(pos + Vector3.new(0, 1.3, 0)), Vector3.new(30, 2, 12), Color3.fromRGB(54, 58, 70), Enum.Material.Metal)
		-- Collidable belt deck: its top face sits flush with the moving slats so a
		-- runner actually stands ON the belt (top surface = pos.Y + 3.0).
		deck = Build.part({
			name = "BeltDeck",
			size = Vector3.new(26, 1.0, 9),
			cf = CFrame.new(pos + Vector3.new(0, 2.5, 0)),
			color = beltColor,
			material = Enum.Material.Rubber,
			collide = true,
			query = true,
		}, model)
		-- Non-blocking decorative side rails and console so players can walk or jump off freely.
		for s = -1, 1, 2 do
			Build.box(model, CFrame.new(pos + Vector3.new(0, 4, s * 4.9)), Vector3.new(28, 1.2, 0.6), trimColor, Enum.Material.Metal)
		end
		Build.cyl(model, CFrame.new(pos + Vector3.new(-15, 6, 0)), 10, 1.2, Color3.fromRGB(54, 58, 70), Enum.Material.Metal)
		Build.box(model, CFrame.new(pos + Vector3.new(-15, 11.4, 0)) * CFrame.Angles(0, 0, math.rad(-12)), Vector3.new(6, 3.4, 5), INK, Enum.Material.Metal)
		Build.glow(model, CFrame.new(pos + Vector3.new(-14, 11.4, 2.4)), Vector3.new(1.2, 1.2, 0.4), GOLD)
		-- moving belt slats
		for i = -6, 6 do
			Build.box(model, CFrame.new(pos + Vector3.new(i * 1.9, 2.9, 0)), Vector3.new(1.7, 0.2, 8.6), (i % 2 == 0) and beltColor:Lerp(Color3.new(1, 1, 1), 0.06) or beltColor, Enum.Material.Rubber)
		end
	end
	-- Conveyor physics: anchored belt pushes runners backward (+X) while facing -X.
	deck.AssemblyLinearVelocity = Vector3.new(1.0, 0, 0)
	-- Client-animated scrolling tread surface overlaid on top of BeltDeck.
	local beltSurface = Build.part({
		name = "BeltSurface",
		size = Vector3.new(24.4, 0.14, 7.6),
		cf = CFrame.new(pos + Vector3.new(0, 3.02, 0)),
		color = beltColor,
		material = Enum.Material.Rubber,
		collide = false,
		query = false,
		transparency = 0.08,
	}, model)
	beltSurface:SetAttribute("BeltSpeed", 1.0)
	beltSurface:SetAttribute("TrimHex", up.trim)
	CollectionService:AddTag(beltSurface, "DK_TreadmillBelt")
	Build.banner(model, pos + Vector3.new(-19, 0, -6), Color3.fromHex(up.trim), GOLD, 13)
	-- Clean Speed Shop station offset clear of the treadmill belt.
	local shopPed = solid(Build.cyl(model, CFrame.new(pos + Vector3.new(-15.5, 1.8, 12.5)), 3.6, 4.2, STONE_DARK, Enum.Material.Marble))
	shopPed.Name = "SpeedShopStation"
	Build.cyl(model, CFrame.new(pos + Vector3.new(-15.5, 3.8, 12.5)), 0.5, 4.8, Color3.fromHex(up.trim), Enum.Material.Metal)
	local shopPrompt = Instance.new("ProximityPrompt")
	shopPrompt.Name = "SpeedShopPrompt"
	shopPrompt.ActionText = "Speed Shop"
	shopPrompt.ObjectText = "Upgrade Treadmill"
	shopPrompt.HoldDuration = 0
	shopPrompt.MaxActivationDistance = 11
	shopPrompt.RequiresLineOfSight = false
	shopPrompt.Parent = shopPed
	shopPrompt.Triggered:Connect(function(player)
		Net.send(player, Net.EV.KINGDOM, { openSpeedShop = true })
	end)
	return model
end

local function castle(parent: Instance, center: Vector3, tier: number, tint: Color3)
	local keep = center + Vector3.new(0, 0, -46)
	local boost = 1 + tier * 0.12
	local h = 20 + tier * 7
	local tierList = tier >= 3 and { "Castle_Tier3", "Castle_Tier2" }
		or tier == 2 and { "Castle_Tier2", "Castle_Tier3" }
		or { "Castle_Tier1", "Castle_Tier2", "Castle_Tier3" }
	for _, assetName in tierList do
		local placed = Models.placeBlender(assetName, parent, keep, h + 12, 0, nil)
		if placed then
			if placed:IsA("Model") then
				Models.snapToGround(placed, keep.Y, 0)
			end
			Models.applyStructureColors(placed, "castle", {
				primary = Color3.fromRGB(238, 224, 198),
				accent = Color3.fromRGB(204, 68, 86):Lerp(tint, 0.38),
				trim = GOLD,
			})
			return
		end
	end
	local W, D = 34 * boost, 28 * boost
	local topY = h + 3
	local WALL = Color3.fromRGB(250, 236, 208)
	local WALL_DARK = Color3.fromRGB(198, 176, 142)
	local WOOD_DARK = Color3.fromRGB(88, 58, 40)
	local ROOF = Color3.fromRGB(214, 72, 90):Lerp(tint, 0.3)
	local ROOF_ALT = Color3.fromRGB(116, 70, 196):Lerp(tint, 0.22)
	local WARM = Color3.fromRGB(255, 210, 110)

	-- Stone plinth and the main warm-stone keep.
	solid(Build.box(parent, CFrame.new(keep + Vector3.new(0, 1.3, 0)), Vector3.new(W + 4.4, 2.6, D + 4.4), WALL_DARK, Enum.Material.Limestone))
	solid(Build.box(parent, CFrame.new(keep + Vector3.new(0, topY * 0.5, 0)), Vector3.new(W, topY, D), WALL, Enum.Material.Limestone))
	-- Coloured corner quoins brand the keep with the owner's colour.
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Build.box(parent, CFrame.new(keep + Vector3.new(sx * (W * 0.5 - 0.8), topY * 0.5, sz * (D * 0.5 - 0.8))), Vector3.new(2.2, topY, 2.2), tint:Lerp(Color3.new(1, 1, 1), 0.38), Enum.Material.SmoothPlastic)
		end
	end
	-- Gold belt course.
	Build.box(parent, CFrame.new(keep + Vector3.new(0, topY * 0.62, 0)), Vector3.new(W + 1.6, 1.4, D + 1.6), GOLD, Enum.Material.Metal)
	-- Cornice slab and battlement crenellations.
	Build.box(parent, CFrame.new(keep + Vector3.new(0, topY + 0.9, 0)), Vector3.new(W + 3.4, 1.8, D + 3.4), WALL_DARK, Enum.Material.Limestone)
	local nx = math.max(4, math.floor(W / 4.6))
	for i = 0, nx do
		local x = -W * 0.5 + 1.4 + (W - 2.8) * (i / nx)
		for _, sz in { -1, 1 } do
			Build.box(parent, CFrame.new(keep + Vector3.new(x, topY + 3.0, sz * (D * 0.5 + 0.9))), Vector3.new(2.2, 2.4, 1.4), WALL, Enum.Material.Limestone)
		end
	end
	local nz = math.max(4, math.floor(D / 4.6))
	for i = 0, nz do
		local z = -D * 0.5 + 1.4 + (D - 2.8) * (i / nz)
		for _, sx in { -1, 1 } do
			Build.box(parent, CFrame.new(keep + Vector3.new(sx * (W * 0.5 + 0.9), topY + 3.0, z)), Vector3.new(1.4, 2.4, 2.2), WALL, Enum.Material.Limestone)
		end
	end
	-- Stepped mansard roof with a gold ridge and glowing corner finials.
	Build.box(parent, CFrame.new(keep + Vector3.new(0, topY + 3.2, 0)), Vector3.new(W - 4, 2.8, D - 4), ROOF, Enum.Material.Slate)
	Build.box(parent, CFrame.new(keep + Vector3.new(0, topY + 6.3, 0)), Vector3.new(W - 10, 2.8, D - 10), ROOF:Lerp(ROOF_ALT, 0.5), Enum.Material.Slate)
	Build.box(parent, CFrame.new(keep + Vector3.new(0, topY + 8.4, 0)), Vector3.new(W - 17, 1.5, 3.4), GOLD, Enum.Material.Metal)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Build.glow(parent, CFrame.new(keep + Vector3.new(sx * (W * 0.5 - 3.2), topY + 5.2, sz * (D * 0.5 - 3.2))), Vector3.new(1.2, 1.5, 1.2), WARM)
		end
	end

	-- Front gate in front of the plinth: wood doors, gold arch, gems and torches.
	local fz = D * 0.5
	Build.box(parent, CFrame.new(keep + Vector3.new(0, 2.4 + 5.4, fz + 2.15)), Vector3.new(11.2, 10.8, 0.7), WOOD_DARK, Enum.Material.WoodPlanks)
	for _, sx in { -1, 1 } do
		Build.box(parent, CFrame.new(keep + Vector3.new(sx * 6.6, 2.4 + 12.4 * 0.5, fz + 2.3)), Vector3.new(1.7, 12.4, 2.2), GOLD, Enum.Material.Metal)
		Build.ball(parent, CFrame.new(keep + Vector3.new(sx * 2.0, 7.6, fz + 2.6)), Vector3.new(1.1, 1.1, 0.5), GOLD, Enum.Material.Metal)
		Build.glow(parent, CFrame.new(keep + Vector3.new(sx * 9.6, 8.6, fz + 2.9)), Vector3.new(1.3, 1.6, 1.3), Color3.fromRGB(255, 172, 74))
	end
	Build.box(parent, CFrame.new(keep + Vector3.new(0, 15.6, fz + 2.4)), Vector3.new(15.6, 1.8, 2.4), GOLD, Enum.Material.Metal)
	Build.ball(parent, CFrame.new(keep + Vector3.new(0, 15.7, fz + 3.7)), Vector3.new(2.0, 2.0, 0.9), tint, Enum.Material.Neon)
	Build.box(parent, CFrame.new(keep + Vector3.new(0, 13.4, fz + 2.55)), Vector3.new(12.4, 0.7, 0.9), GOLD, Enum.Material.Metal)

	-- Tall glass windows on the front and side walls (second row from tier 2).
	local rows = tier >= 2 and { topY * 0.52, topY * 0.8 } or { topY * 0.6 }
	local GLASS_BLUE = Color3.fromRGB(86, 166, 226)
	local MULLION = Color3.fromRGB(86, 62, 46)
	for _, wy in rows do
		for _, sx in { -1, 1 } do
			local wx = sx * 11.4
			Build.box(parent, CFrame.new(keep + Vector3.new(wx, wy, fz + 0.12)), Vector3.new(3.2, 5.0, 0.4), WALL_DARK, Enum.Material.Limestone)
			Build.box(parent, CFrame.new(keep + Vector3.new(wx, wy, fz + 0.3)), Vector3.new(2.4, 4.2, 0.3), GLASS_BLUE, Enum.Material.SmoothPlastic)
			Build.box(parent, CFrame.new(keep + Vector3.new(wx, wy, fz + 0.46)), Vector3.new(0.3, 4.2, 0.18), MULLION, Enum.Material.WoodPlanks)
			Build.box(parent, CFrame.new(keep + Vector3.new(wx, wy, fz + 0.46)), Vector3.new(2.4, 0.3, 0.18), MULLION, Enum.Material.WoodPlanks)
			Build.box(parent, CFrame.new(keep + Vector3.new(wx, wy - 2.7, fz + 0.4)), Vector3.new(3.6, 0.5, 0.7), GOLD, Enum.Material.Metal)
		end
		-- One tall window on each side wall, centred on the keep.
		for _, sx in { -1, 1 } do
			local sxFace = sx * (W * 0.5)
			Build.box(parent, CFrame.new(keep + Vector3.new(sxFace + sx * 0.12, wy, 0)), Vector3.new(0.4, 5.0, 3.2), WALL_DARK, Enum.Material.Limestone)
			Build.box(parent, CFrame.new(keep + Vector3.new(sxFace + sx * 0.3, wy, 0)), Vector3.new(0.3, 4.2, 2.4), GLASS_BLUE, Enum.Material.SmoothPlastic)
			Build.box(parent, CFrame.new(keep + Vector3.new(sxFace + sx * 0.46, wy, 0)), Vector3.new(0.18, 4.2, 0.3), MULLION, Enum.Material.WoodPlanks)
			Build.box(parent, CFrame.new(keep + Vector3.new(sxFace + sx * 0.4, wy - 2.7, 0)), Vector3.new(0.7, 0.5, 3.6), GOLD, Enum.Material.Metal)
		end
	end

	-- Owner-colour banners on the front wall.
	for _, sx in { -1, 1 } do
		local bx = sx * (W * 0.5 - 3.4)
		Build.box(parent, CFrame.new(keep + Vector3.new(bx, topY * 0.7, fz + 0.62)), Vector3.new(3.2, 8.6, 0.35), tint, Enum.Material.Fabric)
		Build.box(parent, CFrame.new(keep + Vector3.new(bx, topY * 0.7 + 4.6, fz + 0.7)), Vector3.new(4.0, 0.9, 0.6), GOLD, Enum.Material.Metal)
		Build.ball(parent, CFrame.new(keep + Vector3.new(bx, topY * 0.7 - 1.2, fz + 0.9)), Vector3.new(1.3, 1.5, 0.35), GOLD, Enum.Material.Neon)
	end

	-- Broad front steps climbing from the lawn to the gate.
	for i = 0, 3 do
		local sh = 2.4 - i * 0.6
		local zc = fz + 3.3 + i * 2.6
		Build.box(parent, CFrame.new(keep + Vector3.new(0, sh * 0.5, zc)), Vector3.new(19 + i * 1.4, sh, 2.6), WALL, Enum.Material.Limestone)
	end

	-- Corner towers sitting on the keep corners (grow out with the tier).
	local cornerX, cornerZ = W * 0.5 - 1.2, D * 0.5 - 1.2
	local count = tier >= 4 and 4 or (tier >= 2 and 3 or 2)
	local order = {
		Vector3.new(-cornerX, 0, -cornerZ), Vector3.new(cornerX, 0, -cornerZ),
		Vector3.new(-cornerX, 0, cornerZ), Vector3.new(cornerX, 0, cornerZ),
	}
	for i = 1, count do
		local c = order[i]
		local th = (18 + tier * 5) * (i == 1 and 1.12 or 1)
		tower(parent, keep + c, th, 6.4, (i % 2 == 0) and ROOF or ROOF_ALT, tier)
	end
	-- Central royal spire from tier 3.
	if tier >= 3 then
		tower(parent, keep + Vector3.new(0, topY + 3.8, 0), 12 + tier * 2, 7.2, ROOF, tier)
	end

	-- Golden treasury beside the gate: coin hoard, golden egg, orbiting gems.
	local treasury = keep + Vector3.new(-(W * 0.5 + 8.4), 0, fz + 2.4)
	solid(Build.cyl(parent, CFrame.new(treasury + Vector3.new(0, 1.5, 0)), 3.0, 9.6, WALL_DARK, Enum.Material.Marble))
	Build.ball(parent, CFrame.new(treasury + Vector3.new(0, 3.5, 0)), Vector3.new(7.4, 2.6, 7.4), Color3.fromRGB(255, 204, 72), Enum.Material.Metal)
	local goldenEgg = Build.ball(parent, CFrame.new(treasury + Vector3.new(0, 5.7, 0)), Vector3.new(2.3, 3.0, 2.3), Color3.fromRGB(255, 216, 104), Enum.Material.SmoothPlastic)
	goldenEgg.CastShadow = false
	for i = 1, math.min(tier * 2, 8) do
		local a = i / math.max(1, tier * 2) * math.pi * 2
		Build.cyl(parent, CFrame.new(treasury + Vector3.new(math.cos(a) * 7.2, 2.0, math.sin(a) * 7.2)), 1.6, 1.4, WALL_DARK, Enum.Material.Marble)
		Build.ball(parent, CFrame.new(treasury + Vector3.new(math.cos(a) * 7.2, 4.4, math.sin(a) * 7.2)), Vector3.new(1.5, 1.9, 1.5), (i % 2 == 0) and GOLD or tint, Enum.Material.Neon)
	end
end

function Kingdoms.rebuild(plotId: number)
	local plot = Kingdoms.plots[plotId]
	if not plot then return end
	local folder = ensurePlotFolder(plotId)
	plot.court = folder
	local center = plot.center
	local tier = plot.tier
	local tint = plot.ownerUserId and (function()
		return Kingdoms.ownerTint(plot.ownerUserId)
	end)() or Color3.fromRGB(120, 116, 110)
	local side = towardRoadOf(plotId) -- toward road

	castle(folder, center, tier, tint)
	-- Long dragon roost strip on the road-facing edge, flanking the gate
	-- approach (three roosts north of the gate walk, two south of it) so the
	-- entrance, name stone and planters stay clear.
	local HABITAT_Z = { -110, -78, -46, 64, 96 }
	for i = 1, math.max(1, Upgrades.kingdom(tier).habitats) do
		local hz = HABITAT_Z[math.min(i, #HABITAT_Z)]
		habitat(folder, center + Vector3.new(side * 88, 0, hz), i, tier, tint)
	end
	-- Hatchery (real eggs are mirrored by the server after hatching updates)
	local profile = plot.ownerUserId and Runtime.profile(plot.ownerUserId)
	local eggSpecies = {}
	if profile then
		for _, egg in profile.eggs do
			if egg.placed == true and egg.incubating and not egg.hatched then table.insert(eggSpecies, egg.speciesId) end
		end
	end
	hatchery(folder, center + Vector3.new(0, 0, 82), tier, Upgrades.kingdom(tier).hatchery, eggSpecies)
	-- Treadmill
	if plot.treadmill then plot.treadmill:Destroy() end
	local treadmillPos = center + Vector3.new(-side * 44, 0, 34)
	plot.treadmillPos = treadmillPos
	plot.treadmill = treadmillStation(folder, treadmillPos, plot.treadmillTier, plotId)
	plot.treadmillBelt = plot.treadmill:FindFirstChild("BeltSurface") :: BasePart?
	plot.treadmillDeck = plot.treadmill:FindFirstChild("BeltDeck") :: BasePart?
	plot.belt = {}
	plot.beltOrigin = treadmillPos + Vector3.new(0, 2.9, 0)
	for _, part in plot.treadmill:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "BeltSurface" and part.Material == Enum.Material.Rubber and part.Size.Y < 0.4 then
			table.insert(plot.belt, part)
		end
	end
	-- Dragon display avenue: two long rows of pedestals running the length
	-- of the back lawn behind the keep, from the far hedge to the road-side
	-- roosts. Columns grow outward with the tier's display cap (up to 16 per
	-- row / 32 dragons), stretching the dragon quarter instead of crowding it.
	plot.displayMarkers = {}
	local display = profile and profile.displayed or {}
	local owner = plot.ownerUserId and Runtime.player(plot.ownerUserId) or nil
	local displayCount = Upgrades.kingdom(tier).display + Products.extraDragonSlots(owner)
	local perRow = math.max(1, math.ceil(displayCount / 2))
	local spacing = 11
	local span = (perRow - 1) * spacing
	local centerU = -11
	for i = 1, displayCount do
		local row = math.floor((i - 1) / perRow)
		local col = (i - 1) % perRow
		local u = centerU - span * 0.5 + col * spacing
		local p = center + Vector3.new(side * u, 0, row == 0 and -84 or -108)
		solid(Build.cyl(folder, CFrame.new(p + Vector3.new(0, 1.6, 0)), 3.2, 7, STONE_DARK, Enum.Material.Marble))
		solid(Build.cyl(folder, CFrame.new(p + Vector3.new(0, 3.3, 0)), 0.4, 7.8, STONE, Enum.Material.Marble))
		local marker = Build.part({ name = "DisplayMarker", size = Vector3.new(2, 2, 2), cf = CFrame.new(p + Vector3.new(0, 5, 0)), color = Color3.new(1, 1, 1), transparency = 1 }, folder)
		marker:SetAttribute("Slot", i)
		CollectionService:AddTag(marker, "DK_DragonRig")
		plot.displayMarkers[i] = marker
		local uid = display[i]
		if uid and profile then
			for _, d in profile.dragons do
				if d.uid == uid then
					local sp = Species.get(d.speciesId)
					local inc = math.floor(sp.incomePerMinute * Eggs.mutationMultiplier(d.mutation))
					marker:SetAttribute("SpeciesId", d.speciesId)
					marker:SetAttribute("DragonName", d.name or sp.name)
					marker:SetAttribute("IncomePerMinute", inc)
					if d.mutation then
						marker:SetAttribute("Mutation", d.mutation)
					end
					local bb = Instance.new("BillboardGui")
					bb.Name = "HabitatIncomeTag"
					bb.Size = UDim2.fromOffset(140, 38)
					bb.StudsOffset = Vector3.new(0, 5.2, 0)
					bb.MaxDistance = 85
					bb.AlwaysOnTop = false
					bb.Adornee = marker
					local pill = Instance.new("Frame")
					pill.Size = UDim2.fromScale(1, 1)
					pill.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
					pill.BackgroundTransparency = 0.22
					pill.Parent = bb
					local c = Instance.new("UICorner")
					c.CornerRadius = UDim.new(0, 10)
					c.Parent = pill
					local st = Instance.new("UIStroke")
					st.Color = GOLD
					st.Thickness = 1.5
					st.Parent = pill
					local lbl = Instance.new("TextLabel")
					lbl.Size = UDim2.fromScale(1, 1)
					lbl.BackgroundTransparency = 1
					lbl.Font = Enum.Font.GothamBold
					lbl.Text = (d.name or sp.name) .. "\n+" .. Util.formatNumber(inc) .. " Gold/m"
					lbl.TextColor3 = Color3.fromRGB(255, 232, 148)
					lbl.TextScaled = true
					lbl.Parent = pill
					bb.Parent = marker
				end
			end
		end
	end
	-- Golden gateposts marking the middle of the display avenue.
	for _, eu in { -97.5, 75.5 } do
		local ep = center + Vector3.new(side * eu, 0, -96)
		solid(Build.cyl(folder, CFrame.new(ep + Vector3.new(0, 4.5, 0)), 9, 1.6, STONE_DARK, Enum.Material.Limestone))
		Build.glow(folder, CFrame.new(ep + Vector3.new(0, 9.8, 0)), Vector3.new(1.8, 1.8, 1.8), GOLD)
	end
	-- Lantern posts down the middle of the display avenue.
	for _, eu in { -78, -52, -26, 0, 26, 52 } do
		local ep = center + Vector3.new(side * eu, 0, -96)
		solid(Build.cyl(folder, CFrame.new(ep + Vector3.new(0, 2.2, 0)), 4.4, 1.5, STONE_DARK, Enum.Material.Limestone))
		Build.glow(folder, CFrame.new(ep + Vector3.new(0, 5.1, 0)), Vector3.new(1.5, 1.8, 1.5), Color3.fromRGB(255, 208, 112))
	end
	-- Candy-flower tufts scattered over the open lawn, kept clear of every
	-- structure, walkway and pen so the grass never reads as bare.
	local flowerPalette = {
		Color3.fromRGB(255, 120, 172), Color3.fromRGB(255, 222, 92), Color3.fromRGB(120, 232, 255),
		Color3.fromRGB(255, 142, 88), Color3.fromRGB(190, 150, 255), Color3.fromRGB(255, 252, 238),
	}
	local castleW = 34 * (1 + tier * 0.12)
	local function blocked(u: number, z: number): boolean
		if z < -118 or z > 118 or math.abs(u) > 98 then return true end
		if u >= -(castleW * 0.5 + 19) and u <= castleW * 0.5 + 19 and z >= -78 and z <= 10 then return true end -- keep, steps, treasury
		if z >= -9 and z <= 9 and u >= 18 then return true end -- entrance path
		if u >= -98 and u <= -42 and z >= 60 and z <= 108 then return true end -- egg pen
		if u >= -67 and u <= -21 and z >= 19 and z <= 49 then return true end -- treadmill
		if u >= -17 and u <= 17 and z >= 63 and z <= 101 then return true end -- hatchery
		if u >= 44 and u <= 79 and z >= -17 and z <= 45 then return true end -- mosaic, claim pedestal, keeper
		if z >= -121 and z <= -73 and u >= -103 and u <= 81 then return true end -- display avenue
		if u >= 73 and u <= 103 then return true end -- habitat roosts, gate, name stone
		return false
	end
	local frng = Util.rng("plot_flowers_" .. plotId)
	local placedTufts = 0
	for _ = 1, 160 do
		if placedTufts >= 20 then break end
		local u = -96 + frng() * 192
		local z = -114 + frng() * 228
		if not blocked(u, z) then
			placedTufts += 1
			local base = center + Vector3.new(side * u, 0.8, z)
			local count = 2 + math.floor(frng() * 2)
			local head = flowerPalette[1 + math.floor(frng() * #flowerPalette)]
			for k = 1, count do
				local off = Vector3.new((frng() - 0.5) * 3.4, 0, (frng() - 0.5) * 3.4)
				local sh = 1.1 + frng() * 0.9
				Build.cyl(folder, CFrame.new(base + off + Vector3.new(0, sh * 0.5, 0)), sh, 0.22, Color3.fromRGB(64, 162, 74), Enum.Material.Grass)
				local hs = 1.0 + frng() * 0.7
				local col = (k == 2) and head or flowerPalette[1 + math.floor(frng() * #flowerPalette)]
				Build.ball(folder, CFrame.new(base + off + Vector3.new(0, sh + hs * 0.35, 0)), Vector3.new(hs, hs * 0.8, hs), col, Enum.Material.SmoothPlastic)
				Build.neon(folder, CFrame.new(base + off + Vector3.new(0, sh + hs * 0.85, 0)), Vector3.new(0.4, 0.4, 0.4), col)
			end
		end
	end
	-- Egg pen interior: placed eggs sit in straw nests around the pen. Each
	-- placed egg gets a Hatch prompt; the pen frame, gate, sign and the
	-- "Place Egg Here" prompt are static plot furniture built by Hub.
	local placed = placedEggList(plotId)
	for i, egg in placed do
		local slot = ((i - 1) % math.max(1, penSlots(plot))) + 1
		local pos = Kingdoms.penSlotPosition(plotId, slot)
		if pos then
			Build.cyl(folder, CFrame.new(pos + Vector3.new(0, 0.2, 0)), 0.5, 8.4, Color3.fromRGB(206, 168, 96), Enum.Material.WoodPlanks)
			Build.cyl(folder, CFrame.new(pos + Vector3.new(0, 0.5, 0)), 0.3, 6.4, Color3.fromRGB(172, 134, 72), Enum.Material.WoodPlanks)
			local design = Eggs.design(egg.speciesId)
			local mutInfo = Eggs.mutationInfo(egg.mutation)
			local shellColor = mutInfo and design.shellColor:Lerp(Color3.fromHex(mutInfo.colorHex), 0.4) or design.shellColor
			local eggH = math.clamp(design.height, 0.9, 4.6)
			local eggW = eggH * 0.74
			local shell = Build.ball(folder, CFrame.new(pos + Vector3.new(0, 0.65 + eggH * 0.5, 0)), Vector3.new(eggW, eggH, eggW), shellColor, Enum.Material.SmoothPlastic)
			shell.Name = "PlacedEgg"
			shell:SetAttribute("EggUid", egg.uid)
			shell:SetAttribute("ReadyAt", egg.readyAt or 0)
			shell:SetAttribute("LuckBonus", tonumber(egg.luckBonus) or 0)
			if mutInfo then
				shell:SetAttribute("Mutation", egg.mutation)
				local hl = Instance.new("Highlight")
				hl.Name = "MutationHighlight"
				hl.FillColor = Color3.fromHex(mutInfo.colorHex)
				hl.FillTransparency = 0.72
				hl.OutlineColor = Color3.fromHex(mutInfo.outlineHex)
				hl.OutlineTransparency = 0.15
				hl.DepthMode = Enum.HighlightDepthMode.Occluded
				hl.Parent = shell
			end
			-- Clean non-glowing shell spots (no blinding yellow PointLight/Neon blob).
			for k = 1, 4 do
				local a = k * 1.5
				local spotSize = math.max(0.24, eggW * 0.18)
				Build.ball(folder, CFrame.new(pos + Vector3.new(math.cos(a) * eggW * 0.44, 0.65 + eggH * 0.52 + math.sin(k * 2.1) * eggH * 0.16, math.sin(a) * eggW * 0.44)), Vector3.new(spotSize, spotSize, spotSize), mutInfo and Color3.fromHex(mutInfo.outlineHex) or design.accentColor, Enum.Material.SmoothPlastic)
			end
			Build.cyl(folder, CFrame.new(pos + Vector3.new(0, 0.6, 0)), 0.3, math.max(1.4, eggW * 1.15), design.bandColor, Enum.Material.SmoothPlastic)
			-- Clean countdown billboard above each incubating egg.
			local bb = Instance.new("BillboardGui")
			bb.Name = "EggTimer"
			bb.Size = UDim2.fromOffset(148, 34)
			bb.StudsOffset = Vector3.new(0, eggH * 0.5 + 1.5, 0)
			bb.MaxDistance = 75
			bb.AlwaysOnTop = false
			bb.Adornee = shell
			local pill = Instance.new("Frame")
			pill.Size = UDim2.fromScale(1, 1)
			pill.BackgroundColor3 = Color3.fromRGB(18, 22, 32)
			pill.BackgroundTransparency = 0.2
			pill.Parent = bb
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0, 10)
			c.Parent = pill
			local st = Instance.new("UIStroke")
			st.Color = Color3.fromRGB(235, 200, 110)
			st.Thickness = 1.5
			st.Parent = pill
			local tLbl = Instance.new("TextLabel")
			tLbl.Name = "TimerLabel"
			tLbl.Size = UDim2.fromScale(1, 1)
			tLbl.BackgroundTransparency = 1
			tLbl.Font = Enum.Font.GothamBold
			tLbl.TextColor3 = Color3.fromRGB(255, 244, 214)
			tLbl.TextScaled = true
			local rem = egg.incubating and math.max(0, (egg.readyAt or 0) - os.time()) or -1
			local luckPct = math.floor((tonumber(egg.luckBonus) or 0) * 100 + 0.5)
			local baseText = rem > 0 and (Util.formatTime(rem) .. " left") or (rem == 0 and "Hatching!" or "Queued")
			tLbl.Text = luckPct > 0 and (baseText .. " · +" .. luckPct .. "% Luck") or baseText
			tLbl.Parent = pill
			bb.Parent = shell
			local eggUid = egg.uid
			if not egg.incubating then
				local prompt = Instance.new("ProximityPrompt")
				prompt.ActionText = "Hatch Egg"
				prompt.ObjectText = Eggs.label(egg)
				prompt.HoldDuration = 0.25
				prompt.MaxActivationDistance = 15
				prompt.RequiresLineOfSight = false
				prompt.Parent = shell
				prompt.Triggered:Connect(function(player)
					if Kingdoms.hatchHook then Kingdoms.hatchHook(player, eggUid) end
				end)
			else
				local warmPrompt = Instance.new("ProximityPrompt")
				warmPrompt.Name = "WarmEggPrompt"
				warmPrompt.ActionText = "Warm Egg"
				warmPrompt.ObjectText = Eggs.label(egg) .. " (-2s & +Luck)"
				warmPrompt.HoldDuration = 0
				warmPrompt.MaxActivationDistance = 12
				warmPrompt.RequiresLineOfSight = false
				warmPrompt.Parent = shell
				warmPrompt.Triggered:Connect(function(player)
					if Kingdoms.warmHook then Kingdoms.warmHook(player, eggUid) end
				end)
			end
		end
	end
	-- Gate lintel name board and tier plaque (bright, readable from the road:
	-- the board's Front face is its local -Z, so it must look toward the road).
	local rot = -side * math.pi / 2
	local boardName = plot.ownerUserId and string.upper(plot.name) or "UNCLAIMED COMPOUND"
	Build.sign(folder, CFrame.new(center + Vector3.new(side * 116, 15.8, 0)) * CFrame.Angles(0, rot, 0), Vector2.new(42, 3.6), "PLOT " .. plot.id .. "  ·  " .. boardName, GOLD, INK)
	Build.sign(folder, CFrame.new(center + Vector3.new(side * 119.6, 7.2, 32)) * CFrame.Angles(0, rot, 0), Vector2.new(12, 2.4), "TIER " .. Util.roman(tier), Color3.fromRGB(255, 246, 222), INK)
	-- Performance pass: strip broadphase touch/query from non-collidable decor
	-- (keeping ProximityPrompt hosts intact) and disable shadows on small props, belt & placed eggs.
	for _, inst in folder:GetDescendants() do
		if inst:IsA("BasePart") then
			if not inst.CanCollide and not inst:FindFirstChildWhichIsA("ProximityPrompt") then
				inst.CanTouch = false
				inst.CanQuery = false
			end
			local sz = inst.Size
			if inst.Name == "PlacedEgg" or inst.Name == "BeltSurface" or inst.Material == Enum.Material.Neon or (not inst.CanCollide and sz.X <= 4.5 and sz.Y <= 4.5 and sz.Z <= 4.5) then
				inst.CastShadow = false
			end
		end
	end
end

function Kingdoms.ownerTint(userId: number): Color3
	local palette = {
		Color3.fromRGB(255, 113, 56), Color3.fromRGB(56, 239, 210), Color3.fromRGB(139, 224, 122),
		Color3.fromRGB(87, 168, 255), Color3.fromRGB(245, 164, 66), Color3.fromRGB(177, 140, 255),
	}
	return palette[(userId % #palette) + 1]
end

function Kingdoms.init()
	for i = 1, 6 do
		Kingdoms.plots[i] = {
			id = i,
			center = plotCenter(i),
			ownerUserId = nil,
			name = "Unclaimed",
			tier = 0,
			treadmillTier = 1,
			folder = nil,
			court = nil,
			treadmill = nil,
			treadmillPos = nil,
			treadmillBelt = nil,
			treadmillDeck = nil,
			belt = {},
			beltOffset = 0,
			trainers = {},
			suppressed = {},
			hatchery = {},
		}
		-- Claim pedestal in front of the ruin.
		local hub = Workspace:FindFirstChild("DK_Hub_Structures")
		local kingdoms = hub and hub:FindFirstChild("Kingdoms")
		local plot = kingdoms and kingdoms:FindFirstChild("Plot" .. i)
		if plot then
			local cfg = Config.KINGDOM_PLOTS[i]
			local towardRoad = cfg.side == "West" and 1 or -1
			local pedPos = Vector3.new(cfg.center.X + towardRoad * 60, GROUND, cfg.center.Z + 26)
			local ped = solid(Build.cyl(plot, CFrame.new(pedPos + Vector3.new(0, 1.4, 0)), 2.8, 7, Color3.fromRGB(206, 198, 180), Enum.Material.Marble))
			Build.glow(plot, CFrame.new(pedPos + Vector3.new(0, 4, 0)), Vector3.new(1.4, 1.4, 1.4), Color3.fromRGB(245, 196, 81))
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Claim Kingdom"
			prompt.ObjectText = Config.KINGDOM_CLAIM_COST > 0
				and ("Kingdom Charter  ·  " .. Util.formatNumber(Config.KINGDOM_CLAIM_COST) .. " gold")
				or "Starter Compound  ·  Free"
			prompt.HoldDuration = 0.8
			prompt.MaxActivationDistance = 16
			prompt.RequiresLineOfSight = false
			prompt.Parent = ped
			prompt.Triggered:Connect(function(player)
				Kingdoms.claim(player, i)
			end)
			-- Crafted stone-and-timber Kingdom Upgrades pedestal with floating rune crystal
			-- and framed crest board (replaces the tiny raw wood box).
			local upPos = pedPos + Vector3.new(towardRoad * 7.5, 0, -6)
			local upBase = solid(Build.cyl(plot, CFrame.new(upPos + Vector3.new(0, 0.55, 0)), 1.1, 6.4, Color3.fromRGB(116, 122, 108), Enum.Material.Slate))
			upBase.CastShadow = false
			local upTier = solid(Build.cyl(plot, CFrame.new(upPos + Vector3.new(0, 1.35, 0)), 0.9, 4.8, Color3.fromRGB(222, 212, 192), Enum.Material.Limestone))
			upTier.CastShadow = false
			local upTrim = Build.cyl(plot, CFrame.new(upPos + Vector3.new(0, 1.88, 0)), 0.24, 5.2, GOLD, Enum.Material.Metal)
			upTrim.CastShadow = false; upTrim.CanCollide = false; upTrim.CanTouch = false; upTrim.CanQuery = false
			for _, sx in { -1.9, 1.9 } do
				local post = Build.box(plot, CFrame.new(upPos + Vector3.new(0, 4.3, sx)), Vector3.new(0.7, 5.0, 0.7), Color3.fromRGB(142, 96, 54), Enum.Material.WoodPlanks)
				post.CastShadow = false; post.CanCollide = false; post.CanTouch = false; post.CanQuery = false
			end
			local lintel = Build.box(plot, CFrame.new(upPos + Vector3.new(0, 6.9, 0)), Vector3.new(1.1, 0.6, 4.8), GOLD, Enum.Material.Metal)
			lintel.CastShadow = false; lintel.CanCollide = false; lintel.CanTouch = false; lintel.CanQuery = false
			local crystal = Build.neon(plot, CFrame.new(upPos + Vector3.new(0, 3.85, 0)) * CFrame.Angles(math.rad(45), math.rad(35), math.rad(45)), Vector3.new(1.35, 1.35, 1.35), Color3.fromRGB(255, 206, 92))
			crystal.CastShadow = false; crystal.CanCollide = false; crystal.CanTouch = false; crystal.CanQuery = false
			local halo = Build.cyl(plot, CFrame.new(upPos + Vector3.new(0, 2.25, 0)), 0.16, 2.8, GOLD, Enum.Material.Metal)
			halo.CastShadow = false; halo.CanCollide = false; halo.CanTouch = false; halo.CanQuery = false
			local crestRot = -towardRoad * math.pi * 0.5
			local crestSign = Build.sign(plot, CFrame.new(upPos + Vector3.new(towardRoad * 0.65, 6.2, 0)) * CFrame.Angles(0, crestRot, 0), Vector2.new(6.2, 1.5), "KINGDOM UPGRADES", GOLD, INK)
			crestSign.CastShadow = false; crestSign.CanCollide = false; crestSign.CanTouch = false; crestSign.CanQuery = false
			local upgradePrompt = Instance.new("ProximityPrompt")
			upgradePrompt.ActionText = "Upgrade"
			upgradePrompt.ObjectText = "Kingdom Upgrades"
			upgradePrompt.HoldDuration = 0.6
			upgradePrompt.MaxActivationDistance = 16
			upgradePrompt.RequiresLineOfSight = false
			upgradePrompt.Parent = upTier
			upgradePrompt.Triggered:Connect(function(player)
				Kingdoms.upgrade(player)
				Net.request(player, Net.REQ.UPGRADE_KINGDOM, {})
			end)
		end
	end
end

-- Re-attach a returning owner's persisted kingdom to its plot on this server.
-- Without this a rejoining ruler's plot shows as unclaimed and could be taken
-- by another player.
local function syncPlotOwnerAttr(plotId: number, ownerUserId: number?)
	local hub = Workspace:FindFirstChild("DK_Hub_Structures")
	local kingdoms = hub and hub:FindFirstChild("Kingdoms")
	local plotFolder = kingdoms and kingdoms:FindFirstChild("Plot" .. plotId)
	if plotFolder then
		plotFolder:SetAttribute("OwnerUserId", ownerUserId or 0)
	end
end

function Kingdoms.restore(player: Player)
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then return end
	local plot = Kingdoms.plots[profile.kingdom.plotId]
	if not plot then return end
	if plot.ownerUserId and plot.ownerUserId ~= player.UserId then
		warn("[Kingdoms] plot " .. plot.id .. " is held by " .. tostring(plot.ownerUserId) .. "; cannot restore for " .. player.UserId)
		return
	end
	plot.ownerUserId = player.UserId
	plot.name = profile.kingdom.name
	plot.tier = profile.kingdom.tier
	plot.treadmillTier = profile.kingdom.treadmillTier
	syncPlotOwnerAttr(plot.id, player.UserId)
	local ok, err = pcall(Kingdoms.rebuild, plot.id)
	if not ok then warn("[Kingdoms] restore rebuild failed: " .. tostring(err)) end
	Kingdoms.broadcastPlot(plot.id)
end

-- Return a CFrame directly in front of the player's claimed Kingdom Quick-Gate,
-- facing cleanly toward their Treadmill/Egg Pen & Sanctuary_Gate (~60 studs to gate).
function Kingdoms.spawnCFrameFor(player: Player): CFrame?
	local profile = Runtime.profile(player.UserId)
	local plotId = profile and profile.kingdom and profile.kingdom.plotId
	if not plotId then return nil end
	local cfg = Config.KINGDOM_PLOTS[plotId]
	if not cfg then return nil end
	local towardRoad = cfg.side == "West" and 1 or -1
	local entX = cfg.center.X + towardRoad * 122
	local entZ = cfg.center.Z + 100
	local spawnPos = Vector3.new(entX, GROUND + 4, entZ)
	-- Face north-inward toward Sanctuary_Gate (0, Y, 2) so both the Kingdom yard and Gate are immediately readable.
	return CFrame.lookAt(spawnPos, Vector3.new(0, spawnPos.Y, 2))
end

-- Automatically assign and claim the first available Kingdom plot on join so
-- players never hit a "Claim a kingdom first" dead-end.
function Kingdoms.autoClaim(player: Player): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	if profile.kingdom then
		local existing = Kingdoms.plots[profile.kingdom.plotId]
		if existing and existing.ownerUserId == player.UserId then
			syncPlotOwnerAttr(existing.id, player.UserId)
			return true
		end
		if existing and not existing.ownerUserId then
			Kingdoms.restore(player)
			return true
		end
	end
	for i = 1, 6 do
		local plot = Kingdoms.plots[i]
		if plot and not plot.ownerUserId then
			plot.ownerUserId = player.UserId
			plot.name = player.Name .. "'s Compound"
			plot.tier = 1
			plot.treadmillTier = 1
			profile.kingdom = {
				plotId = i,
				name = plot.name,
				tier = 1,
				treadmillTier = 1,
				purchased = {},
			}
			Profiles.markDirty(player.UserId)
			syncPlotOwnerAttr(i, player.UserId)
			local ok, err = pcall(Kingdoms.rebuild, i)
			if not ok then warn("[Kingdoms] autoClaim rebuild failed: " .. tostring(err)) end
			Kingdoms.broadcastPlot(i)
			Net.send(player, Net.EV.KINGDOM, { kingdom = profile.kingdom, tier = 1 })
			return true
		end
	end
	return false
end

function Kingdoms.claim(player: Player, plotId: number): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	if profile.kingdom then
		Net.send(player, Net.EV.TOAST, { text = "You already hold a kingdom.", kind = "bad" })
		return false
	end
	local plot = Kingdoms.plots[plotId]
	if not plot or plot.ownerUserId then
		Net.send(player, Net.EV.TOAST, { text = "This plot is already claimed.", kind = "bad" })
		return false
	end
	if Config.KINGDOM_CLAIM_COST > 0 and not Runtime.spend(player.UserId, Config.KINGDOM_CLAIM_COST) then
		Net.send(player, Net.EV.TOAST, { text = "You need " .. Config.KINGDOM_CLAIM_COST .. " gold to claim a kingdom.", kind = "bad" })
		return false
	end
	plot.ownerUserId = player.UserId
	plot.name = player.Name .. "'s Compound"
	plot.tier = 1
	profile.kingdom = {
		plotId = plotId,
		name = plot.name,
		tier = 1,
		treadmillTier = 1,
		purchased = {},
	}
	Profiles.markDirty(player.UserId)
	syncPlotOwnerAttr(plotId, player.UserId)
	Kingdoms.rebuild(plotId)
	Kingdoms.broadcastPlot(plotId)
	Net.send(player, Net.EV.TOAST, { text = "Starter compound claimed! " .. plot.name .. " is yours - the gate carries your name.", kind = "good" })
	Net.send(player, Net.EV.KINGDOM, { kingdom = profile.kingdom, tier = 1 })
	return true
end

function Kingdoms.broadcastPlot(plotId: number)
	local plot = Kingdoms.plots[plotId]
	if not plot then return end
	local owner = plot.ownerUserId and Players:GetPlayerByUserId(plot.ownerUserId)
	local ownerName = owner and owner.DisplayName or nil
	if not ownerName and plot.ownerUserId then
		local plotProfile = Runtime.profile(plot.ownerUserId)
		ownerName = plotProfile and plotProfile.name or nil
	end
	Net.broadcast(Net.EV.PLOT, {
		plotId = plotId,
		owner = ownerName,
		tier = plot.tier,
		name = plot.name,
	})
end

function Kingdoms.upgrade(player: Player): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then return false end
	local plot = Kingdoms.plots[profile.kingdom.plotId]
	if not plot or plot.ownerUserId ~= player.UserId then return false end
	local nextTier = Upgrades.kingdomNext(plot.tier)
	if not nextTier then
		Net.send(player, Net.EV.TOAST, { text = "Your kingdom is already eternal.", kind = "bad" })
		return false
	end
	if not Runtime.spend(player.UserId, nextTier.cost) then
		Net.send(player, Net.EV.TOAST, { text = "Need " .. Util.formatNumber(nextTier.cost) .. " gold for " .. nextTier.name, kind = "bad" })
		return false
	end
	plot.tier += 1
	plot.name = profile.kingdom.name
	profile.kingdom.tier = plot.tier
	Profiles.markDirty(player.UserId)
	Kingdoms.rebuild(plot.id)
	Kingdoms.broadcastPlot(plot.id)
	Net.send(player, Net.EV.KINGDOM, { kingdom = profile.kingdom, tier = plot.tier })
	Net.send(player, Net.EV.TOAST, { text = "Kingdom upgraded to " .. nextTier.name .. "!", kind = "good" })
	if Kingdoms.onUpgrade then pcall(Kingdoms.onUpgrade, player) end
	return true
end

function Kingdoms.buyTreadmill(player: Player): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then return false end
	local plot = Kingdoms.plots[profile.kingdom.plotId]
	if not plot or plot.ownerUserId ~= player.UserId then return false end
	local next = Upgrades.treadmill(plot.treadmillTier + 1)
	if not next then return false end
	if not Runtime.spend(player.UserId, next.cost - (Upgrades.treadmill(plot.treadmillTier).cost or 0)) then
		Net.send(player, Net.EV.TOAST, { text = "Need more gold for " .. next.name, kind = "bad" })
		return false
	end
	plot.treadmillTier += 1
	profile.kingdom.treadmillTier = plot.treadmillTier
	Profiles.markDirty(player.UserId)
	Kingdoms.rebuild(plot.id)
	Net.send(player, Net.EV.KINGDOM, { kingdom = profile.kingdom, tier = plot.tier })
	Net.send(player, Net.EV.TOAST, { text = "Treadmill upgraded: " .. next.name, kind = "good" })
	if Kingdoms.onUpgrade then pcall(Kingdoms.onUpgrade, player) end
	return true
end

local function characterParts(player: Player): (Model?, BasePart?, Humanoid?)
	local char = player.Character
	if not char then return nil, nil, nil end
	local root = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	return char, (root and root:IsA("BasePart")) and root or nil, hum
end

local function isAirborne(hum: Humanoid): boolean
	local state = hum:GetState()
	return state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall
end

-- Put the character on the belt facing the console and hold them there while
-- they run in place (the Session speed loop keeps WalkSpeed at 0 while
-- training; air control is restored mid-jump so jumping hops off the belt).
local function holdOnBelt(player: Player, plot: PlotState)
	local _, root, hum = characterParts(player)
	if not root then return end
	local cf = treadmillStandCFrame(plot)
	root.CFrame = cf
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	if hum then
		hum.AutoRotate = false
		hum.WalkSpeed = 0
	end
	player:SetAttribute("TreadmillSpeed", Kingdoms.treadmillRunSpeed(plot.treadmillTier))
end

function Kingdoms.toggleTraining(player: Player)
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then
		Net.send(player, Net.EV.TOAST, { text = "Claim a kingdom first to use a treadmill.", kind = "bad" })
		return
	end
	local plot = Kingdoms.plots[profile.kingdom.plotId]
	if not plot or plot.ownerUserId ~= player.UserId then return end
	if plot.trainers[player.UserId] then
		Kingdoms.pauseTraining(player)
		Net.send(player, Net.EV.TOAST, { text = "Training paused. Step off and back on to train again.", kind = "info" })
		return
	end
	local _, root = characterParts(player)
	if not root or not plot.treadmillPos then return end
	if not Kingdoms.isOnTreadmill(plot.id, root.Position) then
		-- The prompt sits beside the belt: hop the runner up onto it.
		if (root.Position - plot.treadmillPos).Magnitude > 40 then
			Net.send(player, Net.EV.TOAST, { text = "Step onto the treadmill belt to train.", kind = "info" })
			return
		end
		root.CFrame = treadmillStandCFrame(plot)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	plot.suppressed[player.UserId] = nil
	if Kingdoms.startTraining(player) then
		local up = Upgrades.treadmill(plot.treadmillTier)
		Net.send(player, Net.EV.TOAST, { text = "Training on the " .. up.name .. "! Press E or jump to hop off.", kind = "good" })
	else
		Net.send(player, Net.EV.TOAST, { text = "Step onto the treadmill belt to train.", kind = "info" })
	end
end

-- Starts training only if the runner is actually standing on their own
-- treadmill belt. Returns false (and starts nothing) anywhere else.
function Kingdoms.startTraining(player: Player): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then return false end
	local plot = Kingdoms.plots[profile.kingdom.plotId]
	if not plot or plot.ownerUserId ~= player.UserId then return false end
	local _, root = characterParts(player)
	if not root or not plot.treadmillPos then return false end
	if not Kingdoms.isOnTreadmill(plot.id, root.Position) then return false end
	if plot.trainers[player.UserId] then
		player:SetAttribute("TreadmillSpeed", Kingdoms.treadmillRunSpeed(plot.treadmillTier))
		return true
	end
	plot.trainers[player.UserId] = os.clock()
	holdOnBelt(player, plot)
	return true
end

function Kingdoms.stopTraining(player: Player, withCooldown: boolean?)
	statsSentAt[player.UserId] = nil
	if withCooldown then
		exitCooldown[player.UserId] = os.clock() + EXIT_COOLDOWN
	end
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then return end
	local plot = Kingdoms.plots[profile.kingdom.plotId]
	if not plot then return end
	if plot.trainers[player.UserId] then
		plot.trainers[player.UserId] = nil
		Profiles.markDirty(player.UserId)
	end
	player:SetAttribute("TreadmillSpeed", 0)
	local _, _, hum = characterParts(player)
	if hum then
		hum.WalkSpeed = Runtime.speed(profile)
		hum.AutoRotate = true
	end
end

local function releaseFromBelt(player: Player, stepOff: boolean)
	Kingdoms.stopTraining(player, true)
	if not stepOff then return end
	local _, root, hum = characterParts(player)
	if not root then return end
	local pushDir = (hum and hum.MoveDirection.Magnitude > 0.15) and hum.MoveDirection.Unit or Vector3.new(0, 0, 1)
	local flatDir = Vector3.new(pushDir.X, 0, pushDir.Z)
	if flatDir.Magnitude < 0.1 then flatDir = Vector3.new(0, 0, 1) else flatDir = flatDir.Unit end
	root.AssemblyLinearVelocity = flatDir * 22 + Vector3.new(0, math.max(root.AssemblyLinearVelocity.Y, 22), 0)
end

-- Explicit pause while standing on the belt: stay paused until the player
-- steps off and back on (or presses Train again).
function Kingdoms.pauseTraining(player: Player)
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then return end
	local plot = Kingdoms.plots[profile.kingdom.plotId]
	if not plot then return end
	plot.suppressed[player.UserId] = true
	Kingdoms.stopTraining(player)
end

function Kingdoms.displayPosition(plotId: number, slot: number): Vector3?
	local plot = Kingdoms.plots[plotId]
	local marker = plot and plot.displayMarkers and plot.displayMarkers[slot]
	if marker and marker.Parent then return marker.Position end
	return nil
end

-- World position of the hatchery on a plot; fallback hatch anchor.
function Kingdoms.hatchPosition(plotId: number, uid: string?): Vector3?
	local plot = Kingdoms.plots[plotId]
	if not plot then return nil end
	if uid then
		local placedPos = Kingdoms.placedEggPosition(plotId, uid)
		if placedPos then return placedPos end
	end
	local pen = penCenter(plot)
	return Vector3.new(pen.X, GROUND + 1.05, pen.Z)
end

function Kingdoms.refreshEggTimer(plotId: number, uid: string, readyAt: number, luckBonus: number?)
	local plot = Kingdoms.plots[plotId]
	if not plot or not plot.court then return end
	local nowSec = os.time()
	for _, desc in plot.court:GetDescendants() do
		if desc:IsA("BasePart") and desc.Name == "PlacedEgg" and desc:GetAttribute("EggUid") == uid then
			desc:SetAttribute("ReadyAt", readyAt)
			if luckBonus ~= nil then
				desc:SetAttribute("LuckBonus", luckBonus)
			end
			local bb = desc:FindFirstChild("EggTimer")
			local lbl = bb and bb:FindFirstChild("TimerLabel", true)
			if lbl and lbl:IsA("TextLabel") then
				local rem = math.max(0, readyAt - nowSec)
				local baseText = rem > 0 and (Util.formatTime(rem) .. " left") or "Hatching!"
				local luckPct = math.floor((tonumber(desc:GetAttribute("LuckBonus")) or 0) * 100 + 0.5)
				lbl.Text = luckPct > 0 and (baseText .. " · +" .. luckPct .. "% Luck") or baseText
			end
			break
		end
	end
end

local eggTimerAcc = 0

function Kingdoms.trainTick(dt: number)
	eggTimerAcc += dt
	local updateTimers = eggTimerAcc >= 1.0
	if updateTimers then eggTimerAcc = 0 end
	local nowSec = updateTimers and os.time() or 0
	for _, plot in Kingdoms.plots do
		if updateTimers and plot.court then
			for _, desc in plot.court:GetDescendants() do
				if desc:IsA("BasePart") and desc.Name == "PlacedEgg" then
					local readyAt = desc:GetAttribute("ReadyAt")
					local bb = desc:FindFirstChild("EggTimer")
					local lbl = bb and bb:FindFirstChild("TimerLabel", true)
					if typeof(readyAt) == "number" and readyAt > 0 and lbl and lbl:IsA("TextLabel") then
						local rem = math.max(0, readyAt - nowSec)
						local baseText = rem > 0 and (Util.formatTime(rem) .. " left") or "Hatching!"
						local luckPct = math.floor((tonumber(desc:GetAttribute("LuckBonus")) or 0) * 100 + 0.5)
						lbl.Text = luckPct > 0 and (baseText .. " · +" .. luckPct .. "% Luck") or baseText
					end
				end
			end
		end
		local runSpeed = Kingdoms.treadmillRunSpeed(plot.treadmillTier)
		local active = next(plot.trainers) ~= nil
		local beltSpeed = active and runSpeed or 1.0
		if plot.treadmillBelt and plot.treadmillBelt.Parent then
			plot.treadmillBelt:SetAttribute("BeltSpeed", beltSpeed)
		end
		if plot.treadmillDeck and plot.treadmillDeck.Parent then
			plot.treadmillDeck.AssemblyLinearVelocity = Vector3.new(beltSpeed, 0, 0)
		end
		-- Belt animation: slats scroll and wrap along the belt, faster with
		-- every treadmill upgrade and faster still while someone runs on it.
		if plot.belt and #plot.belt > 0 and plot.beltOrigin then
			local speed = active and runSpeed or 0.6
			plot.beltOffset = (plot.beltOffset + dt * speed) % 2.4
			for i, slat in plot.belt do
				if slat.Parent then
					local x = ((i - 1) * 1.9 - plot.beltOffset) % 24.7 - 12.35
					slat.CFrame = CFrame.new(plot.beltOrigin + Vector3.new(x, 0, 0))
				end
			end
		end
		-- Only runners still standing on the belt keep training.
		for userId in pairs(plot.trainers) do
			local player = Players:GetPlayerByUserId(userId)
			local profile = Runtime.profile(userId)
			local _, root, hum = nil, nil, nil
			if player then _, root, hum = characterParts(player) end
			if not player or not profile or not root then
				plot.trainers[userId] = nil
				if player then player:SetAttribute("TreadmillSpeed", 0) end
			else
				local rel = root.Position - (plot.treadmillPos or plot.center)
				local offBelt = math.abs(rel.X) > BELT_HALF_X or math.abs(rel.Z) > BELT_HALF_Z or rel.Y < BELT_MIN_Y
				local wantsJumpOff = hum ~= nil and (hum.Jump or isAirborne(hum))
				local wantsWalkOff = hum ~= nil and hum.MoveDirection.Magnitude > 0.25 and hum.MoveDirection:Dot(BELT_FACING) < 0.35
				if offBelt then
					Kingdoms.stopTraining(player, true)
				elseif wantsJumpOff then
					releaseFromBelt(player, true)
				elseif wantsWalkOff then
					releaseFromBelt(player, false)
				else
					player:SetAttribute("TreadmillSpeed", runSpeed)
					local standCf = treadmillStandCFrame(plot)
					local curPos = root.Position
					local targetPos = Vector3.new(standCf.Position.X, curPos.Y, standCf.Position.Z)
					local nextPos = curPos:Lerp(targetPos, math.clamp(dt * 12, 0, 1))
					root.CFrame = CFrame.lookAt(nextPos, nextPos + BELT_FACING)
					root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
					local rate = Upgrades.trainRate(plot.treadmillTier)
					local gain = rate * dt
					profile.speedPoints += gain
					profile.strengthPoints += gain * 0.7
					local need = Config.TRAIN_POINTS_PER_LEVEL
					local leveled = false
					while profile.speedPoints >= need and profile.speedLevel < Config.MAX_STAT_LEVEL do
						profile.speedPoints -= need
						profile.speedLevel += 1
						leveled = true
					end
					while profile.strengthPoints >= need and profile.strengthLevel < Config.MAX_STAT_LEVEL do
						profile.strengthPoints -= need
						profile.strengthLevel += 1
						leveled = true
					end
					if leveled then Profiles.markDirty(userId) end
					-- Progress is broadcast at 5 Hz instead of every Heartbeat.
					local clock = os.clock()
					if clock - (statsSentAt[userId] or 0) >= 0.2 then
						statsSentAt[userId] = clock
						Net.send(player, Net.EV.STATS, {
							speedLevel = profile.speedLevel,
							strengthLevel = profile.strengthLevel,
							speedPoints = math.floor(profile.speedPoints),
							strengthPoints = math.floor(profile.strengthPoints),
							need = need,
						})
					end
				end
			end
		end
		-- Stepping onto your own belt starts training automatically; stepping
		-- off clears an explicit pause so the next step-on trains again.
		if plot.ownerUserId then
			local nowClock = os.clock()
			for _, player in Players:GetPlayers() do
				if player.UserId == plot.ownerUserId and not plot.trainers[player.UserId] then
					local _, root, _ = characterParts(player)
					local onBelt = root ~= nil and plot.treadmillPos ~= nil and Kingdoms.isOnTreadmill(plot.id, root.Position)
					local cooling = nowClock < (exitCooldown[player.UserId] or 0)
					if onBelt and not plot.suppressed[player.UserId] and not cooling then
						if Kingdoms.startTraining(player) then
							local up = Upgrades.treadmill(plot.treadmillTier)
							Net.send(player, Net.EV.TOAST, { text = "Training on the " .. up.name .. "! Walk or jump off anytime.", kind = "good" })
						end
					elseif not onBelt then
						plot.suppressed[player.UserId] = nil
					end
				end
			end
		end
	end
end

-- Income ----------------------------------------------------------------------

function Kingdoms.incomeTick()
	for userId, profile in Runtime.all() do
		if profile.kingdom then
			local total = 0
			for _, d in profile.dragons do
				local sp = Species.get(d.speciesId)
				total += sp.incomePerMinute * Eggs.mutationMultiplier(d.mutation)
			end
			local collectionBonus = math.min(Config.COLLECTION_INCOME_CAP, (function()
				local n = 0
				for _ in profile.collection do n += 1 end
				return n * Config.COLLECTION_INCOME_BONUS
			end)())
			local kingdomBonus = Upgrades.kingdomIncomeMultiplier(profile.kingdom.tier)
			local treadmillBonus = 1 + (profile.kingdom.treadmillTier - 1) * Config.TREADMILL_INCOME_BONUS
			local player = Runtime.player(userId)
			local vipBonus = Products.incomeMultiplier(player)
			local friendBonus = Retention.friendIncomeMultiplier(userId)
			local rebirthBonus = Retention.rebirthIncomeMultiplier(profile)
			local exact = total * (Config.INCOME_TICK / 60) * (1 + collectionBonus) * kingdomBonus * treadmillBonus * vipBonus * friendBonus * rebirthBonus
			local carry = (profile.incomeCarry or 0) + exact
			local amount = math.floor(carry)
			profile.incomeCarry = carry - amount
			if amount > 0 then
				Runtime.addCoins(userId, amount)
				if player and Products.hasAutoCollect(player) then
					Net.send(player, Net.EV.FX, { kind = "coin_magnet", userId = userId, amount = amount })
				end
			end
		end
	end
end

return Kingdoms
