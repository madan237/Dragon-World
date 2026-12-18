--!strict
-- Eggs, hatching and the dragon collection. Every egg uid is single-owner:
-- it moves from the world to the profile exactly once.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Eggs = require(Shared.Eggs)
local Species = require(Shared.Species)
local Sizes = require(Shared.Sizes)
local Util = require(Shared.Util)
local Net = require(Shared.Net)
local Powers = require(Shared.Powers)
local Runtime = require(script.Parent.Runtime)
local Profiles = require(script.Parent.Parent.Data.Profiles)
local Kingdoms = require(script.Parent.Kingdoms)

local Inventory = {}

function Inventory.summary(profile)
	local eggs = {}
	for _, egg in profile.eggs do
		if not egg.hatched then
			table.insert(eggs, {
				uid = egg.uid,
				speciesId = egg.speciesId,
				rarity = egg.rarity,
				sizeClass = egg.sizeClass,
				incubating = egg.incubating,
				readyAt = egg.readyAt,
				hatchSeconds = Eggs.hatchSeconds(egg),
				mutation = egg.mutation,
			})
		end
	end
	local dragons = {}
	for _, d in profile.dragons do
		table.insert(dragons, {
			uid = d.uid,
			speciesId = d.speciesId,
			name = d.name,
			rarity = d.rarity,
			sizeClass = d.sizeClass,
			element = d.element,
		})
	end
	return { eggs = eggs, dragons = dragons, team = profile.team, displayed = profile.displayed }
end

function Inventory.send(profile)
	local player = Runtime.player(profile.userId)
	if not player then return end
	Net.send(player, Net.EV.SNAPSHOT, {
		profile = Profiles.summary(profile),
		inventory = Inventory.summary(profile),
		powers = Powers.unlockedFor(profile.dragons),
	})
end

function Inventory.addEgg(userId: number, eggInfo: any, source: string): any?
	local profile = Runtime.profile(userId)
	if not profile then return nil end
	if #profile.eggs >= Config.EGG_MAX_INVENTORY + 12 then
		local player = Runtime.player(userId)
		if player then Runtime.toast(player, "Egg storage is full. Hatch or sell an egg.", "bad") end
		return nil
	end
	local egg = Eggs.new(eggInfo.speciesId, source)
	if eggInfo.uid then egg.uid = eggInfo.uid end
	egg.rarity = eggInfo.rarity or egg.rarity
	egg.sizeClass = eggInfo.sizeClass or egg.sizeClass
	egg.mutation = Eggs.rollMutation(function() return math.random() end)
	table.insert(profile.eggs, egg)
	Profiles.markDirty(userId)
	local player = Runtime.player(userId)
	if player then
		Net.send(player, Net.EV.EGG, { action = "added", egg = { uid = egg.uid, speciesId = egg.speciesId, rarity = egg.rarity, sizeClass = egg.sizeClass, mutation = egg.mutation } })
	end
	return egg
end

local function findEgg(profile, uid: string)
	for i, egg in profile.eggs do
		if egg.uid == uid then return egg, i end
	end
	return nil
end

local function findDragon(profile, uid: string)
	for i, d in profile.dragons do
		if d.uid == uid then return d, i end
	end
	return nil
end

function Inventory.startHatch(player: Player, uid: string): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	local egg = findEgg(profile, uid)
	if not egg or egg.hatched or egg.incubating then return false end
	local slots = Eggs.incubatorSlots(profile.kingdom and profile.kingdom.tier or 0)
	if Eggs.incubatingCount(profile.eggs) >= slots then
		Runtime.toast(player, "All hatchery slots are busy.", "bad")
		return false
	end
	Eggs.startIncubation(egg, os.time())
	Profiles.markDirty(player.UserId)
	Net.send(player, Net.EV.EGG, { action = "incubating", egg = { uid = egg.uid, readyAt = egg.readyAt } })
	return true
end

function Inventory.speedUp(player: Player, uid: string): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	local egg = findEgg(profile, uid)
	if not egg or not egg.incubating or egg.hatched then return false end
	local cost = Eggs.speedUpCost(egg, os.time())
	if cost <= 0 then return false end
	if not Runtime.spend(player.UserId, cost) then
		Runtime.toast(player, "Need " .. cost .. " gold to speed this hatch.", "bad")
		return false
	end
	egg.readyAt = os.time()
	Profiles.markDirty(player.UserId)
	Net.send(player, Net.EV.EGG, { action = "incubating", egg = { uid = egg.uid, readyAt = egg.readyAt } })
	return true
end

function Inventory.finishHatch(player: Player, uid: string): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	local egg, index = findEgg(profile, uid)
	if not egg or not egg.incubating or egg.hatched then return false end
	if os.time() < egg.readyAt then
		Runtime.toast(player, "Not ready yet: " .. Util.formatTime(egg.readyAt - os.time()), "bad")
		return false
	end
	local sp = Species.get(egg.speciesId)
	if #profile.dragons >= Config.MAX_DRAGONS then
		Runtime.toast(player, "Dragon roost is full.", "bad")
		return false
	end
	egg.hatched = true
	table.remove(profile.eggs, index)
	local dragon = {
		uid = Util.uid("dragon"),
		speciesId = sp.id,
		name = sp.name,
		element = sp.element,
		rarity = sp.rarity,
		sizeClass = sp.sizeClass,
		obtainedAt = os.time(),
	}
	table.insert(profile.dragons, dragon)
	Profiles.addCollection(profile, sp.id)
	if #profile.team < Config.TEAM_SIZE then table.insert(profile.team, dragon.uid) end
	if sp.divine then profile.divineHatches += 1 end
	profile.stats.hatches += 1
	Profiles.markDirty(player.UserId)
	Net.send(player, Net.EV.DRAGON, {
		action = "hatched",
		dragon = { uid = dragon.uid, speciesId = dragon.speciesId, name = dragon.name, rarity = dragon.rarity, sizeClass = dragon.sizeClass, element = dragon.element },
		mutation = egg.mutation,
		-- Hatchery anchor for the client-side hatch cinematic.
		position = profile.kingdom and Kingdoms.hatchPosition(profile.kingdom.plotId) or nil,
	})
	if profile.kingdom then
		local hatchPos = Kingdoms.hatchPosition(profile.kingdom.plotId)
		if hatchPos then
			Net.broadcast(Net.EV.FX, { kind = "hatch_pulse", position = hatchPos, element = sp.element, rarity = sp.rarity })
		end
	end
	Net.send(player, Net.EV.POWER, { unlocked = Powers.unlockedFor(profile.dragons) })
	if profile.kingdom then
		Kingdoms.rebuild(profile.kingdom.plotId)
	end
	return true
end

function Inventory.sellEgg(player: Player, uid: string): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	local egg, index = findEgg(profile, uid)
	if not egg then return false end
	if egg.incubating then
		Runtime.toast(player, "Finish or cancel the hatch before selling.", "bad")
		return false
	end
	local value = Eggs.value(egg)
	table.remove(profile.eggs, index)
	Runtime.addCoins(player.UserId, value)
	Profiles.markDirty(player.UserId)
	Net.send(player, Net.EV.EGG, { action = "removed", uid = uid })
	Net.send(player, Net.EV.TOAST, { text = "Sold " .. Eggs.label(egg) .. " for " .. value .. " gold.", kind = "good" })
	return true
end

function Inventory.sellDragon(player: Player, uid: string): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	local dragon, index = findDragon(profile, uid)
	if not dragon then return false end
	local sp = Species.get(dragon.speciesId)
	if sp.divine then
		Runtime.toast(player, "Divine dragons cannot be sold.", "bad")
		return false
	end
	table.remove(profile.dragons, index)
	local teamIndex = table.find(profile.team, uid)
	if teamIndex then table.remove(profile.team, teamIndex) end
	local displayIndex = table.find(profile.displayed, uid)
	if displayIndex then table.remove(profile.displayed, displayIndex) end
	Runtime.addCoins(player.UserId, sp.sellValue)
	Profiles.markDirty(player.UserId)
	Net.send(player, Net.EV.DRAGON, { action = "removed", uid = uid })
	if profile.kingdom then Kingdoms.rebuild(profile.kingdom.plotId) end
	return true
end

function Inventory.equipTeam(player: Player, uids: { string }): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	if type(uids) ~= "table" then return false end
	local team = {}
	for i = 1, math.min(#uids, 32) do
		local uid = uids[i]
		if #team >= Config.TEAM_SIZE then break end
		local d = type(uid) == "string" and findDragon(profile, uid) or nil
		if d and not table.find(team, uid) then table.insert(team, uid) end
	end
	profile.team = team
	Profiles.markDirty(player.UserId)
	Net.send(player, Net.EV.SNAPSHOT, { profile = Profiles.summary(profile), inventory = Inventory.summary(profile) })
	return true
end

function Inventory.displayDragon(player: Player, uid: string): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then return false end
	local d = findDragon(profile, uid)
	if not d then return false end
	local max = 22
	local exists = table.find(profile.displayed, uid)
	local added = false
	if exists then
		table.remove(profile.displayed, exists)
	else
		if #profile.displayed >= max then table.remove(profile.displayed, 1) end
		table.insert(profile.displayed, uid)
		added = true
	end
	Profiles.markDirty(player.UserId)
	Kingdoms.rebuild(profile.kingdom.plotId)
	if added then
		local slot = table.find(profile.displayed, uid)
		local pos = slot and Kingdoms.displayPosition(profile.kingdom.plotId, slot)
		if pos then
			Net.broadcast(Net.EV.FX, { kind = "dragon_display", position = pos, speciesId = d.speciesId })
		end
	end
	return true
end

function Inventory.tick()
	for _, profile in Runtime.all() do
		local player = Runtime.player(profile.userId)
		if player then
			for _, egg in profile.eggs do
				if egg.incubating and not egg.hatched and not egg.notified and os.time() >= egg.readyAt then
					egg.notified = true
					Net.send(player, Net.EV.EGG, { action = "ready", egg = { uid = egg.uid, speciesId = egg.speciesId } })
					Net.send(player, Net.EV.TOAST, { text = Species.get(egg.speciesId).name .. " egg is ready to hatch!", kind = "good" })
				end
			end
		end
	end
end

return Inventory
