--!strict
-- Server bootstrap. Builds the persistent world once, then starts gameplay
-- systems and their periodic loops.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Regions = require(Shared.Regions)
local Eggs = require(Shared.Eggs)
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
local Audit = require(script.Parent.Audit)

local Main = {}

function Main.start()
	Net.event()
	AtmosphereService.applyHub()
	TerrainService.generateHub()

	Hub.promptHook = Session.hubInteract
	Hub.build()
	Kingdoms.init()
	Arena.build()
	local divineOk, divineErr = xpcall(Divine.build, debug.traceback)
	if not divineOk then
		Divine.built = false
		warn("[Main] Divine.build() failed (isolated from core startup):\n" .. tostring(divineErr))
	end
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

	-- Live 1-line scene self-audit: workspace:SetAttribute("DKAudit", true)
	local function triggerAudit()
		if workspace:GetAttribute("DKAudit") == true then
			task.spawn(function()
				local ok, err = pcall(Audit.run)
				if not ok then warn("[AUDIT] server error: " .. tostring(err)) end
				task.delay(0.6, function()
					if workspace:GetAttribute("DKAudit") == true then
						workspace:SetAttribute("DKAudit", false)
					end
				end)
			end)
		end
	end
	workspace:GetAttributeChangedSignal("DKAudit"):Connect(triggerAudit)
	if workspace:GetAttribute("DKAudit") == true then triggerAudit() end

	-- Treadmill, belt animation, training gains, and Sovereign's Nest gaze/catch-pad loop.
	RunService.Heartbeat:Connect(function(dt)
		Kingdoms.trainTick(dt)
		Divine.step(dt)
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
	local lastAtmosphereKey = "hub"
	task.spawn(function()
		while true do
			task.wait(1)
			local ok, err = pcall(function()
				Divine.tick()
				Events.tick()
				-- Lazy region streaming + psychology-driven atmosphere every second.
				local atmosphereRegion = nil
				local inWilderness = false
				local inChase = false
				local chaseSpeciesId: string? = nil
				for _, player in Players:GetPlayers() do
					local stack = World.carried[player.UserId]
					if stack and #stack > 0 then
						for _, egg in stack do
							if not egg.safeCleared then
								inChase = true
								chaseSpeciesId = egg.speciesId
								break
							end
						end
					end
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
				if not inChase then
					for _, nest in World.nests do
						if nest.guardian and nest.guardian.state == "pursue" then
							inChase = true
							break
						end
					end
				end
				local eventLighting = Events.currentLighting()
				if eventLighting then
					if lastAtmosphereKey ~= "event" then
						lastAtmosphereKey = "event"
						AtmosphereService.applyEvent(eventLighting)
					end
				elseif inChase then
					local chaseKey = "chase_" .. (chaseSpeciesId or "default")
					if lastAtmosphereKey ~= chaseKey then
						lastAtmosphereKey = chaseKey
						if chaseSpeciesId then
							AtmosphereService.applyEscapeTint(Eggs.design(chaseSpeciesId).accentColor, 0.55)
						else
							AtmosphereService.applyPreset("ChaseAdrenaline", 0.65)
						end
					end
				elseif inWilderness and atmosphereRegion then
					local regionKey = "region_" .. tostring(atmosphereRegion)
					if lastAtmosphereKey ~= regionKey then
						lastAtmosphereKey = regionKey
						AtmosphereService.applyRegion(atmosphereRegion, 0.75)
					end
				else
					if lastAtmosphereKey ~= "hub" then
						lastAtmosphereKey = "hub"
						AtmosphereService.applyHub(0.85)
					end
				end
			end)
			if not ok then warn("[WorldTick] " .. tostring(err)) end
		end
	end)
	print("[DragonKingdom] world online: " .. Config.PROJECT .. " v" .. Config.VERSION)
end

return Main
