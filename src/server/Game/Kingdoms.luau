--!strict
-- Personal kingdoms: claiming a plot, visible tier upgrades, the treadmill,
-- hatchery, habitats, dragon display, and income. Every structure is rebuilt
-- from the owner's tier so upgrades are physically visible.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Upgrades = require(Shared.Upgrades)
local Species = require(Shared.Species)
local Eggs = require(Shared.Eggs)
local Sizes = require(Shared.Sizes)
local Util = require(Shared.Util)
local Net = require(Shared.Net)

local Build = require(script.Parent.Parent.World.Build)
local Runtime = require(script.Parent.Runtime)
local Profiles = require(script.Parent.Parent.Data.Profiles)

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
	belt: { BasePart },
	beltOffset: number,
	trainers: { [number]: number },
	hatchery: { [number]: string },
}

Kingdoms.plots = {} :: { [number]: PlotState }
Kingdoms.profileProvider = nil :: any
Kingdoms.onHatch = nil :: any

local GROUND = 12.4 -- center terrace top
-- Per-player timestamp of the last treadmill stats broadcast (throttled).
local statsSentAt: { [number]: number } = {}

local function plotCenter(id: number): Vector3
	local cfg = Config.KINGDOM_PLOTS[id]
	return Vector3.new(cfg.center.X, GROUND, cfg.center.Z)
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

local function tower(parent: Instance, pos: Vector3, height: number, radius: number, roofColor: Color3, tier: number)
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, height * 0.5, 0)), height, radius, STONE, Enum.Material.Limestone)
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

local function habitat(parent: Instance, pos: Vector3, index: number, tier: number, color: Color3)
	local height = 4 + tier
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, height * 0.5, 0)), height, 14, STONE_DARK, Enum.Material.Limestone)
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, height + 0.2, 0)), 0.8, 15.4, GOLD, Enum.Material.Metal)
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, height + 0.4, 0)), 0.4, 12.4, Color3.fromRGB(54, 160, 178), Enum.Material.Glass)
	-- little resident silhouette
	local h = 5 + tier * 0.7
	Build.ball(parent, CFrame.new(pos + Vector3.new(0, height + h * 0.4, 0)), Vector3.new(3.4, 2.6, 3.4), color:Lerp(STONE, 0.2), Enum.Material.SmoothPlastic)
	Build.ball(parent, CFrame.new(pos + Vector3.new(1.4, height + h * 0.75, 0)), Vector3.new(1.7, 1.4, 1.7), color, Enum.Material.SmoothPlastic)
	for s = -1, 1, 2 do
		Build.wedge(parent, CFrame.new(pos + Vector3.new(-0.6, height + h * 0.6, s * 1.4)) * CFrame.Angles(0, s > 0 and 0 or math.pi, math.rad(20)), Vector3.new(4, 3.4, 0.3), color, Enum.Material.SmoothPlastic)
	end
end

local function hatchery(parent: Instance, pos: Vector3, tier: number, slots: number, eggs: { string })
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 0.7, 0)), 1.4, 24, STONE, Enum.Material.Marble)
	Build.cyl(parent, CFrame.new(pos + Vector3.new(0, 9, 0)) * CFrame.Angles(0, 0, 0), 0.8, 26, GOLD, Enum.Material.Metal)
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		Build.cyl(parent, CFrame.new(pos + Vector3.new(math.cos(a) * 11, 5, math.sin(a) * 11)), 10, 0.8, STONE, Enum.Material.Marble)
	end
	Build.ball(parent, CFrame.new(pos + Vector3.new(0, 11.4, 0)), Vector3.new(26, 6, 26), Color3.fromRGB(120, 88, 60), Enum.Material.Slate)
	for i = 1, math.min(slots, 8) do
		local a = (i - 1) / math.max(1, math.min(slots, 8)) * math.pi * 2
		local p = pos + Vector3.new(math.cos(a) * 7, 2.2, math.sin(a) * 7)
		Build.cyl(parent, CFrame.new(p + Vector3.new(0, 0.6, 0)), 1.2, 4.6, STONE_DARK, Enum.Material.Limestone)
		if eggs[i] then
			local design = Eggs.design(eggs[i])
			Build.ball(parent, CFrame.new(p + Vector3.new(0, 2.2, 0)), Vector3.new(2.6, 3.4, 2.6), design.shellColor, Enum.Material.Marble)
			Build.glow(parent, CFrame.new(p + Vector3.new(0, 4.2, 0)), Vector3.new(0.7, 0.7, 0.7), design.accentColor)
		end
	end
end

local function treadmillStation(parent: Instance, pos: Vector3, tier: number, plotId: number): Model
	local model = Instance.new("Model")
	model.Name = "Treadmill"
	model.Parent = parent
	local up = Upgrades.treadmill(tier)
	local beltColor = Color3.fromRGB(58, 54, 58)
	Build.box(model, CFrame.new(pos + Vector3.new(0, 1.3, 0)), Vector3.new(30, 2, 12), STONE_DARK, Enum.Material.Metal)
	Build.box(model, CFrame.new(pos + Vector3.new(0, 2.6, 0)), Vector3.new(26, 0.5, 9), beltColor, Enum.Material.Rubber)
	for s = -1, 1, 2 do
		Build.box(model, CFrame.new(pos + Vector3.new(0, 4, s * 4.9)), Vector3.new(28, 1.2, 0.6), Color3.fromHex(up.trim), Enum.Material.Metal)
	end
	-- console and banner
	Build.cyl(model, CFrame.new(pos + Vector3.new(-15, 6, 0)), 10, 1.2, STONE_DARK, Enum.Material.Metal)
	Build.box(model, CFrame.new(pos + Vector3.new(-15, 11.4, 0)) * CFrame.Angles(0, 0, math.rad(-12)), Vector3.new(6, 3.4, 5), INK, Enum.Material.Metal)
	Build.glow(model, CFrame.new(pos + Vector3.new(-14, 11.4, 2.4)), Vector3.new(1.2, 1.2, 0.4), GOLD)
	Build.banner(model, pos + Vector3.new(-19, 0, -6), Color3.fromHex(up.trim), GOLD, 13)
	Build.sign(model, CFrame.new(pos + Vector3.new(0, 9.4, -6.4)) * CFrame.Angles(0, math.pi, 0), Vector2.new(20, 3), string.upper(up.name) .. "  ·  SPEED +" .. tostring(math.floor(up.rate * 10) / 10), INK, GOLD)
	-- moving belt slats
	local belt = {}
	for i = -6, 6 do
		local slat = Build.box(model, CFrame.new(pos + Vector3.new(i * 1.9, 2.9, 0)), Vector3.new(1.7, 0.2, 8.6), (i % 2 == 0) and beltColor:Lerp(Color3.new(1, 1, 1), 0.06) or beltColor, Enum.Material.Rubber)
		table.insert(belt, slat)
	end
	-- training prompt (server-side prompt triggers training)
	local promptPart = Build.box(model, CFrame.new(pos + Vector3.new(0, 4.4, 7.4)), Vector3.new(6, 3, 0.6), Color3.fromHex(up.trim), Enum.Material.Metal)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Train"
	prompt.ObjectText = "Dragon Treadmill"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Config.TRAIN_INTERACT_RADIUS
	prompt.RequiresLineOfSight = false
	prompt.Parent = promptPart
	prompt.Triggered:Connect(function(player)
		Kingdoms.toggleTraining(player)
	end)
	return model
end

local function castle(parent: Instance, center: Vector3, tier: number, tint: Color3)
	local keep = center + Vector3.new(0, 0, -46)
	local sizeBoost = 1 + tier * 0.12
	-- main keep
	local h = 20 + tier * 7
	Build.box(parent, CFrame.new(keep + Vector3.new(0, h * 0.5, 0)), Vector3.new(34 * sizeBoost, h, 28 * sizeBoost), STONE, Enum.Material.Limestone)
	Build.box(parent, CFrame.new(keep + Vector3.new(0, h + 1, 0)), Vector3.new(37 * sizeBoost, 2, 31 * sizeBoost), STONE_DARK, Enum.Material.Limestone)
	-- gate
	Build.box(parent, CFrame.new(keep + Vector3.new(0, 6, 14.2 * sizeBoost)), Vector3.new(12, 12, 1.2), Color3.fromRGB(66, 50, 38), Enum.Material.WoodPlanks)
	Build.wedge(parent, CFrame.new(keep + Vector3.new(0, 12.6, 14.2 * sizeBoost)) * CFrame.Angles(0, math.pi, 0), Vector3.new(13, 3, 2), STONE_DARK, Enum.Material.Limestone)
	-- corner towers
	local corners = { Vector3.new(-18, 0, -12), Vector3.new(18, 0, -12), Vector3.new(-18, 0, 11), Vector3.new(18, 0, 11) }
	local count = tier >= 4 and 4 or (tier >= 2 and 3 or 2)
	for i = 1, count do
		local c = corners[i]
		tower(parent, keep + c * 1.05, (16 + tier * 5) * (i == 1 and 1.12 or 1), 6.6, (i % 2 == 0) and tint or Color3.fromRGB(92, 78, 96), tier)
	end
	-- central spire at high tier
	if tier >= 3 then
		tower(parent, keep, h, 9, tint, tier)
	end
	-- walls
	for s = -1, 1, 2 do
		Build.box(parent, CFrame.new(keep + Vector3.new(s * 22 * sizeBoost, 5, 2)), Vector3.new(1.6, 10, 36 * sizeBoost), STONE_DARK, Enum.Material.Limestone)
	end
	-- steps
	for i = 0, 4 do
		Build.box(parent, CFrame.new(keep + Vector3.new(0, 0.4 + i * 0.5, 20 + i * 3)), Vector3.new(18, 0.5 + i, 3), STONE, Enum.Material.Limestone)
	end
	-- treasure and trophies
	local treasury = keep + Vector3.new(0, 0, 30)
	Build.cyl(parent, CFrame.new(treasury + Vector3.new(0, 1.4, 0)), 2.8, 9, GOLD, Enum.Material.Metal)
	Build.ball(parent, CFrame.new(treasury + Vector3.new(0, 4, 0)), Vector3.new(6, 4, 6), GOLD, Enum.Material.Neon)
	for i = 1, math.min(tier * 2, 8) do
		local a = i / math.max(1, tier * 2) * math.pi * 2
		Build.cyl(parent, CFrame.new(treasury + Vector3.new(math.cos(a) * 10, 2.2, math.sin(a) * 10)), 4, 1.4, STONE, Enum.Material.Marble)
		Build.ball(parent, CFrame.new(treasury + Vector3.new(math.cos(a) * 10, 5, math.sin(a) * 10)), Vector3.new(1.6, 2, 1.6), (i % 2 == 0) and GOLD or tint, Enum.Material.Neon)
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
	local side = (plotId <= 3) and 1 or -1 -- toward road

	castle(folder, center, tier, tint)
	-- habitats row
	for i = 1, math.max(1, Upgrades.kingdom(tier).habitats) do
		habitat(folder, center + Vector3.new(side * (24 + (i - 1) * 22), 0, 78 - ((i - 1) % 2) * 24), i, tier, tint)
	end
	-- hatchery (real eggs are mirrored by the server after hatching updates)
	local profile = plot.ownerUserId and Runtime.profile(plot.ownerUserId)
	local eggSpecies = {}
	if profile then
		for _, egg in profile.eggs do
			if egg.incubating and not egg.hatched then table.insert(eggSpecies, egg.speciesId) end
		end
	end
	hatchery(folder, center + Vector3.new(0, 0, 82), tier, Upgrades.kingdom(tier).hatchery, eggSpecies)
	-- treadmill
	if plot.treadmill then plot.treadmill:Destroy() end
	plot.treadmill = treadmillStation(folder, center + Vector3.new(-side * 52, 0, 40), plot.treadmillTier, plotId)
	plot.belt = {}
	plot.beltOrigin = center + Vector3.new(-side * 52, 2.9, 40)
	for _, part in plot.treadmill:GetDescendants() do
		if part:IsA("BasePart") and part.Material == Enum.Material.Rubber and part.Size.Y < 0.4 then
			table.insert(plot.belt, part)
		end
	end
	-- display dragons: pedestals
	plot.displayMarkers = {}
	local display = profile and profile.displayed or {}
	for i = 1, Upgrades.kingdom(tier).display do
		local a = (i - 1) / math.max(1, Upgrades.kingdom(tier).display) * math.pi
		local p = center + Vector3.new(math.cos(a) * 64, 0, 34 + math.sin(a) * 20)
		Build.cyl(folder, CFrame.new(p + Vector3.new(0, 1.6, 0)), 3.2, 7, STONE_DARK, Enum.Material.Marble)
		local marker = Build.part({ name = "DisplayMarker", size = Vector3.new(2, 2, 2), cf = CFrame.new(p + Vector3.new(0, 5, 0)), color = Color3.new(1, 1, 1), transparency = 1 }, folder)
		marker:SetAttribute("Slot", i)
		plot.displayMarkers[i] = marker
		local uid = display[i]
		if uid and profile then
			for _, d in profile.dragons do
				if d.uid == uid then
					marker:SetAttribute("SpeciesId", d.speciesId)
					marker:SetAttribute("DragonName", d.name or Species.get(d.speciesId).name)
				end
			end
		end
	end
	-- name banner
	local nameText = plot.name
	Build.sign(folder, CFrame.new(center + Vector3.new(side * 74, 8.4, 30)) * CFrame.Angles(0, side > 0 and -math.pi / 2 or math.pi / 2, 0), Vector2.new(26, 4.4), nameText, INK, GOLD)
	-- kingdom tier plaque
	Build.sign(folder, CFrame.new(center + Vector3.new(side * 70, 4.6, 46)) * CFrame.Angles(0, side > 0 and -math.pi / 2 or math.pi / 2, 0), Vector2.new(16, 2.6), "TIER " .. Util.roman(tier), INK, tint)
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
			belt = {},
			beltOffset = 0,
			trainers = {},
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
			local ped = Build.cyl(plot, CFrame.new(pedPos + Vector3.new(0, 1.4, 0)), 2.8, 7, Color3.fromRGB(206, 198, 180), Enum.Material.Marble)
			Build.glow(plot, CFrame.new(pedPos + Vector3.new(0, 4, 0)), Vector3.new(1.4, 1.4, 1.4), Color3.fromRGB(245, 196, 81))
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Claim Kingdom"
			prompt.ObjectText = "Kingdom Charter  ·  1,000 gold"
			prompt.HoldDuration = 0.8
			prompt.MaxActivationDistance = 16
			prompt.RequiresLineOfSight = false
			prompt.Parent = ped
			prompt.Triggered:Connect(function(player)
				Kingdoms.claim(player, i)
			end)
			local upgradePrompt = Instance.new("ProximityPrompt")
			upgradePrompt.ActionText = "Upgrade"
			upgradePrompt.ObjectText = "Kingdom Upgrades"
			upgradePrompt.HoldDuration = 0.6
			upgradePrompt.MaxActivationDistance = 16
			upgradePrompt.RequiresLineOfSight = false
			upgradePrompt.Parent = Build.box(plot, CFrame.new(pedPos + Vector3.new(towardRoad * 6, 2, -6)), Vector3.new(3, 4, 3), Color3.fromRGB(120, 96, 70), Enum.Material.WoodPlanks)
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
	local ok, err = pcall(Kingdoms.rebuild, plot.id)
	if not ok then warn("[Kingdoms] restore rebuild failed: " .. tostring(err)) end
	Kingdoms.broadcastPlot(plot.id)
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
	if not Runtime.spend(player.UserId, Config.KINGDOM_CLAIM_COST) then
		Net.send(player, Net.EV.TOAST, { text = "You need " .. Config.KINGDOM_CLAIM_COST .. " gold to claim a kingdom.", kind = "bad" })
		return false
	end
	plot.ownerUserId = player.UserId
	plot.name = player.DisplayName .. "'s Hold"
	plot.tier = 1
	profile.kingdom = {
		plotId = plotId,
		name = plot.name,
		tier = 1,
		treadmillTier = 1,
		purchased = {},
	}
	Profiles.markDirty(player.UserId)
	Kingdoms.rebuild(plotId)
	Kingdoms.broadcastPlot(plotId)
	Net.send(player, Net.EV.TOAST, { text = "Kingdom claimed! Your court rises.", kind = "good" })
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
	return true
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
		plot.trainers[player.UserId] = nil
		player:SetAttribute("TreadmillSpeed", 0)
		Profiles.markDirty(player.UserId)
		Net.send(player, Net.EV.TOAST, { text = "Training paused.", kind = "info" })
	else
		plot.trainers[player.UserId] = os.clock()
		player:SetAttribute("TreadmillSpeed", 6)
		Net.send(player, Net.EV.TOAST, { text = "Training! Keep near the treadmill.", kind = "good" })
	end
end

function Kingdoms.startTraining(player: Player): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then return false end
	local plot = Kingdoms.plots[profile.kingdom.plotId]
	if not plot or plot.ownerUserId ~= player.UserId then return false end
	if plot.trainers[player.UserId] then return true end
	plot.trainers[player.UserId] = os.clock()
	player:SetAttribute("TreadmillSpeed", 6)
	return true
end

function Kingdoms.stopTraining(player: Player)
	statsSentAt[player.UserId] = nil
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then return end
	local plot = Kingdoms.plots[profile.kingdom.plotId]
	if not plot then return end
	plot.trainers[player.UserId] = nil
	player:SetAttribute("TreadmillSpeed", 0)
end

function Kingdoms.displayPosition(plotId: number, slot: number): Vector3?
	local plot = Kingdoms.plots[plotId]
	local marker = plot and plot.displayMarkers and plot.displayMarkers[slot]
	if marker and marker.Parent then return marker.Position end
	return nil
end

-- World position of the hatchery on a plot; used as the egg-hatch cinematic
-- anchor sent to the hatching client.
function Kingdoms.hatchPosition(plotId: number): Vector3?
	local plot = Kingdoms.plots[plotId]
	if not plot then return nil end
	return plot.center + Vector3.new(0, 3, 82)
end

function Kingdoms.trainTick(dt: number)
	for plotId, plot in Kingdoms.plots do
		-- Belt animation: slats scroll and wrap along the belt.
		if plot.belt and #plot.belt > 0 and plot.beltOrigin then
			local speed = (#plot.trainers > 0) and 6 or 0.6
			plot.beltOffset = (plot.beltOffset + dt * speed) % 2.4
			for i, slat in plot.belt do
				if slat.Parent then
					local x = ((i - 1) * 1.9 - plot.beltOffset) % 24.7 - 12.35
					slat.CFrame = CFrame.new(plot.beltOrigin + Vector3.new(x, 0, 0))
				end
			end
		end
		for userId, started in pairs(plot.trainers) do
			local player = Players:GetPlayerByUserId(userId)
			local profile = Runtime.profile(userId)
			local char = player and player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not player or not profile or not root then
				plot.trainers[userId] = nil
				if player then player:SetAttribute("TreadmillSpeed", 0) end
			elseif (root.Position - plot.center).Magnitude > 150 then
				plot.trainers[userId] = nil
				player:SetAttribute("TreadmillSpeed", 0)
				Net.send(player, Net.EV.TOAST, { text = "You left the treadmill.", kind = "info" })
			else
				player:SetAttribute("TreadmillSpeed", 6)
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
				local humanoid = char and char:FindFirstChildOfClass("Humanoid")
				if humanoid then
					humanoid.WalkSpeed = Config.WALK_SPEED + profile.speedLevel * Config.SPEED_PER_LEVEL
				end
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
end

-- Income ----------------------------------------------------------------------

function Kingdoms.incomeTick()
	for userId, profile in Runtime.all() do
		if profile.kingdom then
			local total = 0
			for _, d in profile.dragons do
				local sp = Species.get(d.speciesId)
				total += sp.incomePerMinute
			end
			local collectionBonus = math.min(Config.COLLECTION_INCOME_CAP, (function()
				local n = 0
				for _ in profile.collection do n += 1 end
				return n * Config.COLLECTION_INCOME_BONUS
			end)())
			local kingdomBonus = Upgrades.kingdomIncomeMultiplier(profile.kingdom.tier)
			local treadmillBonus = 1 + (profile.kingdom.treadmillTier - 1) * Config.TREADMILL_INCOME_BONUS
			local exact = total * (Config.INCOME_TICK / 60) * (1 + collectionBonus) * kingdomBonus * treadmillBonus
			local carry = (profile.incomeCarry or 0) + exact
			local amount = math.floor(carry)
			profile.incomeCarry = carry - amount
			if amount > 0 then
				Runtime.addCoins(userId, amount)
			end
		end
	end
end

return Kingdoms
