--!strict
-- Routes server FX events (Net.EV.FX and guardian state changes) into the
-- Vfx kit. Broadcast world events far from the local camera are skipped so
-- phones never pay for effects they cannot see.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Elements = require(Shared.Elements)
local Powers = require(Shared.Powers)
local Net = require(Shared.Net)
local Sfx = require(script.Parent.Sfx)
local AudioSpatial = require(script.Parent.AudioSpatial)
local Juice = require(script.Parent.Juice)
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
		Sfx.play("power", localUse and 0.5 or 0.2)
		-- Each element has its own cast voice on top of the shared power hit.
		local power = Powers.ById[payload.powerId]
		local element = power and Elements.ById[power.element]
		if element then
			Sfx.play("cast_" .. string.lower(element.id), localUse and 0.6 or 0.28)
		end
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
		AudioSpatial.playAt("dragon_roar", pos, 0.55)
	elseif fx == "egg_drop" then
		if payload.reason == "caught" then
			Vfx.clawImpact(pos)
			Juice.shake(0.65, 2.0)
			Juice.hitstop(0.075)
			Juice.chromaticFlash(0.75, 0.25)
			Juice.rumble(0.85, 0.18)
			Juice.spawnFractureBurst(CFrame.new(pos), Color3.fromRGB(255, 225, 165))
			AudioSpatial.playAt("egg_crack", pos, 0.7)
			Sfx.play("egg_thud", 0.7)
			Sfx.play("egg_wobble", 0.4)
		else
			Vfx.eggDrop(pos)
			AudioSpatial.playAt("egg_thud", pos, 0.8)
		end
	elseif fx == "egg_secured" or fx == "egg_placed" then
		Vfx.secured(pos)
		AudioSpatial.playAt("egg_wobble", pos, 0.6)
	elseif fx == "egg_grab" then
		-- Sent only to the thief. Each egg in the pile raises the pop's pitch.
		Vfx.eggGrab(pos, payload.rarity)
		Juice.shake(0.28, 2.4)
		Juice.rumble(0.45, 0.1)
		Sfx.play("steal_whoosh", 0.6)
		local stack = math.max(1, tonumber(payload.count) or 1)
		Sfx.play("coin", 0.4, 1 + (stack - 1) * 0.09)
	elseif fx == "guardian_stomp" then
		Vfx.guardStomp(pos)
		-- Heavy steps get louder as the guard closes in.
		local cam = workspace.CurrentCamera
		local dist = cam and (cam.CFrame.Position - pos).Magnitude or 400
		AudioSpatial.playAt("stomp", pos, math.clamp(1 - dist / 160, 0.2, 0.95))
		if dist < 80 then
			Juice.shake(math.clamp(1 - dist / 80, 0.12, 0.45), 2.4)
			Juice.spawnFractureBurst(CFrame.new(pos), Color3.fromRGB(165, 150, 130))
		end
	elseif fx == "trap_placed" then
		Vfx.trapPlaced(pos)
		Sfx.play("trap_snap", 0.28)
	elseif fx == "trap_snap" then
		Vfx.trapSnap(pos)
		Vfx.stunLock(pos)
		Sfx.play("trap_snap", 0.7)
		task.delay(0.18, function()
			Sfx.play("trap_stun", 0.5)
		end)
	elseif fx == "safe_bank" then
		Vfx.safeBank(pos)
		if payload.userId == localPlayer.UserId then
			Sfx.play("reward", 0.7)
		end
	elseif fx == "divine_reveal" then
		Vfx.divineReveal(pos)
		Sfx.play("power", 0.7)
		Sfx.play("reward", 0.55)
	elseif fx == "divine_tap" then
		Vfx.divineTap(pos)
		Sfx.play("stomp", 0.95, 0.78)
		Sfx.play("chase_alarm", 0.55, 0.85)
		Juice.shake(0.28, 1.8)
	elseif fx == "divine_shockwave" then
		Vfx.divineShockwave(pos)
		Juice.shake(0.75, 2.2)
		Juice.chromaticFlash(0.8, 0.25)
		Juice.rumble(0.9, 0.22)
		Sfx.play("egg_thud", 0.95, 0.75)
		Sfx.play("dragon_roar", 0.5, 0.9)
	elseif fx == "divine_summit_claim" then
		Vfx.divineSummitClaim(pos)
		Juice.shake(0.5, 2.0)
		Sfx.play("power", 0.85)
		Sfx.play("reward", 0.95)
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
