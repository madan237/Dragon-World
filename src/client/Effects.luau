--!strict
-- Routes server FX events (Net.EV.FX and guardian state changes) into the
-- Vfx kit. Broadcast world events far from the local camera are skipped so
-- phones never pay for effects they cannot see.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Sfx = require(script.Parent.Sfx)
local Vfx = require(script.Parent.Vfx)

local Effects = {}

local localPlayer = Players.LocalPlayer
local CULL = Config.VFX.FX_CULL_DISTANCE

-- Colosseum FX (arena_clash, battle_power, arena_finish) are sent only to the
-- two fighters, who are already in the stands; everything else is broadcast
-- and gets culled by distance.
local function onFx(payload: any)
	local pos = payload.position
	local fx = payload.kind
	if fx == "power" then
		if typeof(pos) ~= "Vector3" then return end
		local localUse = payload.userId == localPlayer.UserId
		if not localUse and not Vfx.near(pos, CULL) then return end
		Vfx.power(payload.powerId, pos, { isLocal = localUse })
		Sfx.play("reward", localUse and 0.5 or 0.2)
	elseif fx == "arena_clash" then
		Vfx.arenaClash(payload)
	elseif fx == "battle_power" then
		if typeof(pos) == "Vector3" then Vfx.power(payload.powerId, pos, { isLocal = true }) end
	elseif fx == "arena_finish" then
		Vfx.arenaFinish(payload)
	elseif typeof(pos) ~= "Vector3" then
		return
	elseif not Vfx.near(pos, CULL) then
		return
	elseif fx == "guardian_roar" then
		Vfx.roar(pos)
		Sfx.play("click", 0.25)
	elseif fx == "egg_drop" then
		if payload.reason == "caught" then
			Vfx.clawImpact(pos)
			Sfx.play("wobble", 0.5)
		else
			Vfx.eggDrop(pos)
			Sfx.play("wobble")
		end
	elseif fx == "egg_secured" or fx == "egg_placed" then
		Vfx.secured(pos)
		Sfx.play("wobble", 0.6)
	elseif fx == "dragon_display" then
		Vfx.dragonDisplay(pos, payload.speciesId)
	elseif fx == "hatch_pulse" then
		Vfx.hatchPulse(pos, payload.element, payload.rarity)
	end
end

function Effects.onEvent(kind: string, payload: any)
	if kind == Net.EV.FX then
		if type(payload) == "table" then onFx(payload) end
	elseif kind == Net.EV.GUARDIAN then
		if type(payload) == "table" and payload.state == "wake" and typeof(payload.position) == "Vector3" then
			if Vfx.near(payload.position, CULL) then Vfx.wake(payload.position) end
		end
	end
end

return Effects
