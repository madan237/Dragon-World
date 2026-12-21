--!strict
-- Server bootstrap. Builds the persistent world once, then starts gameplay
-- systems and their periodic loops.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Regions = require(Shared.Regions)
local Net = require(Shared.Net)

local Profiles = require(script.Parent.Data.Profiles)
local TerrainService = require(script.Parent.World.Terrain)
local Hub = require(script.Parent.World.Hub)
local AtmosphereService = require(script.Parent.World.Atmosphere)
local World = require(script.Parent.Game.World)
local Kingdoms = require(script.Parent.Game.Kingdoms)
local Inventory = require(script.Parent.Game.Inventory)
local Arena = require(script.Parent.Game.Arena)
local Divine = require(script.Parent.Game.Divine)
local Events = require(script.Parent.Game.Events)
local Session = require(script.Parent.Game.Session)

local Main = {}

function Main.start()
	Net.event()
	AtmosphereService.applyHub()
	TerrainService.generateHub()

	Hub.promptHook = Session.hubInteract
	Hub.build()
	Kingdoms.init()
	Arena.build()
	Divine.build()
	Divine.schedule()
	Events.start()
	World.start()
	Session.start()
	Profiles.startAutosave()
	-- Development acceptance harness (inert unless Workspace.DKAutoTest is set).
	if workspace:GetAttribute("DKAutoTest") == true then
		task.spawn(function()
			local Acceptance = require(script.Parent.Acceptance)
			local ok, err = pcall(Acceptance.run)
			if not ok then print("[ACCEPT] harness error: " .. tostring(err)) end
		end)
	end

	-- Treadmill, belt animation and training gains.
	RunService.Heartbeat:Connect(function(dt)
		Kingdoms.trainTick(dt)
	end)

	-- Periodic systems. Each tick is guarded so one bad profile cannot kill
	-- the loop for every player.
	task.spawn(function()
		while true do
			task.wait(Config.INCOME_TICK)
			local ok, err = pcall(Kingdoms.incomeTick)
			if not ok then warn("[Income] " .. tostring(err)) end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(2)
			local ok, err = pcall(function()
				Inventory.tick()
				Arena.tick()
			end)
			if not ok then warn("[Tick] " .. tostring(err)) end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			local ok, err = pcall(function()
				Divine.tick()
				Events.tick()
				-- Lazy region streaming + atmosphere every second.
				local atmosphereRegion = nil
				local inWilderness = false
				for _, player in Players:GetPlayers() do
					local char = player.Character
					local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
					if root then
						World.ensureAround(root.Position)
						if root.Position.Z > 0 then
							inWilderness = true
							local region = Regions.atZ(root.Position.Z)
							if not atmosphereRegion or region.id > atmosphereRegion then
								atmosphereRegion = region.id
							end
						end
					end
				end
				local eventLighting = Events.currentLighting()
				if eventLighting then
					AtmosphereService.applyEvent(eventLighting)
				elseif inWilderness and atmosphereRegion then
					AtmosphereService.applyRegion(atmosphereRegion)
				else
					AtmosphereService.applyHub()
				end
			end)
			if not ok then warn("[WorldTick] " .. tostring(err)) end
		end
	end)
	print("[DragonKingdom] world online: " .. Config.PROJECT .. " v" .. Config.VERSION)
end

return Main
