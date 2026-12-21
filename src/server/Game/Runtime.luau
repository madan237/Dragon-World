--!strict
-- Thin runtime layer shared by gameplay modules: resolves a userId to a loaded
-- profile or a live player, and centralises coin changes and notifications so
-- every module mutates the same authoritative state.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Profiles = require(script.Parent.Parent.Data.Profiles)
local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)

local Runtime = {}
Runtime.speedMultiplierHook = nil :: ((any) -> number)?

function Runtime.player(userId: number): Player?
	return Players:GetPlayerByUserId(userId)
end

function Runtime.profile(userId: number)
	local player = Players:GetPlayerByUserId(userId)
	if player then
		return Profiles.get(player)
	end
	return Profiles.byUserId(userId)
end

function Runtime.all()
	return Profiles.all()
end

function Runtime.spend(userId: number, amount: number): boolean
	local profile = Runtime.profile(userId)
	if not profile then return false end
	if not Profiles.spend(profile, amount) then return false end
	local player = Runtime.player(userId)
	if player then Net.send(player, Net.EV.COINS, { coins = profile.coins, delta = -amount }) end
	return true
end

function Runtime.addCoins(userId: number, amount: number)
	local profile = Runtime.profile(userId)
	if not profile then return end
	local gained = Profiles.addCoins(profile, amount)
	local player = Runtime.player(userId)
	if player and gained > 0 then Net.send(player, Net.EV.COINS, { coins = profile.coins, delta = gained }) end
end

function Runtime.toast(player: Player, text: string, kind: string?)
	Net.send(player, Net.EV.TOAST, { text = text, kind = kind or "info" })
end

function Runtime.reward(player: Player, coins: number, text: string)
	Runtime.addCoins(player.UserId, coins)
	Net.send(player, Net.EV.REWARD, { coins = coins, text = text })
end

function Runtime.speed(profile): number
	local base = Config.WALK_SPEED + (profile.speedLevel or 0) * Config.SPEED_PER_LEVEL
	if Runtime.speedMultiplierHook then
		local ok, mult = pcall(Runtime.speedMultiplierHook, profile)
		if ok and type(mult) == "number" and mult > 0 then
			base *= mult
		end
	end
	if (tonumber(profile.speedBoostUntil) or 0) > os.time() then
		base *= (Config.STARTER_PACK_SPEED_MULTIPLIER or 2)
	end
	return base
end

return Runtime
