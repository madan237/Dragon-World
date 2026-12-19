--!strict
-- Dragon Kingdom client entry: HUD, procedural dragon rendering, effects and
-- the network listener.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local Render = require(script.Render)
local HUD = require(script.HUD)
local Effects = require(script.Effects)
local Sfx = require(script.Sfx)
local HatchVFX = require(script.HatchVFX)
local StealFeel = require(script.StealFeel)
local EggFX = require(script.EggFX)
local TreadmillVFX = require(script.TreadmillVFX)

local localPlayer = Players.LocalPlayer

HUD.build()
Render.start()
Sfx.preload()
EggFX.start()
TreadmillVFX.start()

local event = Net.clientEvent()
event.OnClientEvent:Connect(function(kind, payload)
	local ok, err = pcall(function()
		HUD.onEvent(kind, payload)
		Effects.onEvent(kind, payload)
		HatchVFX.onEvent(kind, payload)
		StealFeel.onEvent(kind, payload)
	end)
	if not ok then
		warn("[Client] event " .. tostring(kind) .. " failed: " .. tostring(err))
	end
end)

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
