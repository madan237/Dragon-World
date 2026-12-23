--!strict
-- Dragon Kingdom client entry: HUD, procedural dragon rendering, effects and
-- the network listener.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local Render = require(script.Render)
local HUD = require(script.HUD)
local Effects = require(script.Effects)
local Sfx = require(script.Sfx)
local AudioSpatial = require(script.AudioSpatial)
local HatchVFX = require(script.HatchVFX)
local StealFeel = require(script.StealFeel)
local EggFX = require(script.EggFX)
local TreadmillVFX = require(script.TreadmillVFX)
local OnboardingGuide = require(script.OnboardingGuide)
local BiomeGrade = require(script.BiomeGrade)
local AuditClient = require(script.AuditClient)

HUD.build()
Render.start()
Sfx.preload()
AudioSpatial.init()
EggFX.start()
TreadmillVFX.start()
OnboardingGuide.start()
BiomeGrade.start()

-- Initial spawn camera framing: place Sanctuary_Gate dead center on the first
-- frame without locking camera control away from the player.
local function frameSpawnCamera(char: Model)
	task.spawn(function()
		local root = char:WaitForChild("HumanoidRootPart", 5)
		if not root or not root:IsA("BasePart") then return end
		RunService.RenderStepped:Wait()
		RunService.RenderStepped:Wait()
		local cam = workspace.CurrentCamera
		if not cam or not root.Parent then return end
		if (root.Position - Config.SPAWN).Magnitude <= 36 then
			local camPos = root.Position + Vector3.new(0, 7.5, -16)
			local lookTarget = Vector3.new(0, 24, 2)
			cam.CFrame = CFrame.lookAt(camPos, lookTarget)
		end
	end)
end

local localPlayer = Players.LocalPlayer
if localPlayer then
	if localPlayer.Character then
		frameSpawnCamera(localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(frameSpawnCamera)
end

local event = Net.clientEvent()
event.OnClientEvent:Connect(function(kind, payload)
	local ok, err = pcall(function()
		HUD.onEvent(kind, payload)
		Effects.onEvent(kind, payload)
		HatchVFX.onEvent(kind, payload)
		StealFeel.onEvent(kind, payload)
		OnboardingGuide.onEvent(kind, payload)
	end)
	if not ok then
		warn("[Client] event " .. tostring(kind) .. " failed: " .. tostring(err))
	end
end)

-- Live 1-line client HUD & audio self-audit: workspace:SetAttribute("DKAudit", true)
local function triggerClientAudit()
	if workspace:GetAttribute("DKAudit") == true then
		task.spawn(function()
			local ok, err = pcall(AuditClient.run)
			if not ok then warn("[AUDIT] client error: " .. tostring(err)) end
		end)
	end
end
workspace:GetAttributeChangedSignal("DKAudit"):Connect(triggerClientAudit)
if workspace:GetAttribute("DKAudit") == true then triggerClientAudit() end

-- Countdown refresh for the Divine banner.
task.spawn(function()
	while true do
		task.wait(1)
		if HUD.tick then HUD.tick() end
	end
end)

-- Contextual guidance: first-run pointers fade after a few seconds.
HUD.hint("Steal an egg from a sleeping guardian, carry it home to your kingdom pen and place it there.")
task.delay(8, function()
	HUD.hint("The Wilderness Gate is north of the plaza. Train at your kingdom treadmill to run faster.")
end)

print("[DragonKingdom] client ready (touch=" .. tostring(UserInputService.TouchEnabled) .. ") with " .. tostring(#Render.rigs) .. " rigs")

-- DK_FOLIAGE_OPT
task.defer(function()
	local function tunePart(inst: Instance)
		if inst:IsA("BasePart") then
			local n = inst.Name
			if n:find("Tree_", 1, true) or n:find("Cluster_", 1, true) then
				inst.CanTouch = false
				inst.CanQuery = false
				if not n:find("Trunk", 1, true) then
					inst.CastShadow = false
				end
			end
		end
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		tunePart(d)
	end
	workspace.DescendantAdded:Connect(tunePart)
end)
