--!strict
-- Eggs, hatching and the dragon collection. Every egg uid is single-owner:
-- it moves from the world to the profile exactly once.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Eggs = require(Shared.Eggs)
local Species = require(Shared.Species)
local Upgrades = require(Shared.Upgrades)
local Util = require(Shared.Util)
local Net = require(Shared.Net)
local Powers = require(Shared.Powers)
local Runtime = require(script.Parent.Runtime)
local Profiles = require(script.Parent.Parent.Data.Profiles)
local Kingdoms = require(script.Parent.Kingdoms)
local Products = require(script.Parent.Products)
local Retention = require(script.Parent.Retention)
local AtmosphereService = require(script.Parent.Parent.World.Atmosphere)

local Inventory = {}
-- Hook set by Session for AnalyticsService onboarding funnel events.
Inventory.onHatch = nil :: ((Player) -> ())?
local lastWarmAt: { [number]: number } = {}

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
				placed = egg.placed == true,
				readyAt = egg.readyAt,
				hatchSeconds = Eggs.hatchSeconds(egg),
				mutation = egg.mutation,
				luckBonus = egg.luckBonus,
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
			mutation = d.mutation,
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
	if eggInfo.mutation ~= nil then
		egg.mutation = eggInfo.mutation
	elseif not eggInfo.mutationRolled then
		egg.mutation = Eggs.rollMutation(function() return math.random() end)
	end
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

local function eggSummary(egg: any): any
	return {
		uid = egg.uid,
		speciesId = egg.speciesId,
		rarity = egg.rarity,
		sizeClass = egg.sizeClass,
		mutation = egg.mutation,
		placed = egg.placed == true,
		incubating = egg.incubating == true,
		readyAt = egg.readyAt,
		luckBonus = egg.luckBonus,
	}
end

local function tryAutoIncubate(player: Player, profile: any, egg: any): boolean
	if egg.hatched or egg.incubating then return false end
	local slots = Eggs.incubatorSlots(profile.kingdom and profile.kingdom.tier or 0)
	if Eggs.incubatingCount(profile.eggs) >= slots then return false end
	local isFirstHatch = (profile.stats.hatches or 0) == 0 and (not profile.onboarding or profile.onboarding.HatchedFirstDragon ~= true)
	local overrideSeconds = isFirstHatch and (Config.FIRST_HATCH_SECONDS or 5) or nil
	Eggs.startIncubation(egg, os.time(), overrideSeconds)
	Net.send(player, Net.EV.EGG, { action = "incubating", egg = { uid = egg.uid, readyAt = egg.readyAt, isFirstHatch = isFirstHatch } })
	return true
end

-- Park a wilderness egg physically in the owner's kingdom pen. Called by
-- World.placeEgg once the carrier is standing inside their own pen bounds.
function Inventory.placeEgg(player: Player, eggInfo: any, source: string): any?
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then return nil end
	if #profile.eggs >= Config.EGG_MAX_INVENTORY + 12 then
		Runtime.toast(player, "Egg storage is full. Hatch or sell an egg first.", "bad")
		return nil
	end
	local egg = Eggs.new(eggInfo.speciesId, source)
	if eggInfo.uid then egg.uid = eggInfo.uid end
	egg.rarity = eggInfo.rarity or egg.rarity
	egg.sizeClass = eggInfo.sizeClass or egg.sizeClass
	if eggInfo.mutation ~= nil then
		egg.mutation = eggInfo.mutation
	elseif not eggInfo.mutationRolled then
		egg.mutation = Eggs.rollMutation(function() return math.random() end)
	end
	egg.placed = true
	table.insert(profile.eggs, egg)
	tryAutoIncubate(player, profile, egg)
	Profiles.markDirty(player.UserId)
	Net.send(player, Net.EV.EGG, { action = "placed", egg = eggSummary(egg) })
	return egg
end

-- Move an already-owned inventory egg (e.g. a Divine egg) into the pen. The
-- player must be physically inside their own kingdom pen.
function Inventory.placeFromInventory(player: Player, uid: string?): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then
		Runtime.toast(player, "Claim a kingdom first: only its pen can hold eggs.", "bad")
		return false
	end
	local plotId = profile.kingdom.plotId
	local plot = Kingdoms.plots[plotId]
	if not plot or plot.ownerUserId ~= player.UserId then
		Runtime.toast(player, "This pen is not yours.", "bad")
		return false
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not Kingdoms.inPenZone(plotId, root.Position) then
		Runtime.toast(player, "Stand inside your kingdom's wooden egg pen to place an egg.", "bad")
		return false
	end
	local egg = nil
	if uid then
		for _, e in profile.eggs do
			if e.uid == uid then egg = e break end
		end
	else
		for _, e in profile.eggs do
			if not e.placed and not e.incubating and not e.hatched then egg = e break end
		end
	end
	if not egg or egg.hatched then
		Runtime.toast(player, "No egg to place.", "bad")
		return false
	end
	if egg.placed then
		Runtime.toast(player, "That egg is already in your pen.", "info")
		return false
	end
	if egg.incubating then
		Runtime.toast(player, "Finish or cancel that hatch first.", "bad")
		return false
	end
	egg.placed = true
	tryAutoIncubate(player, profile, egg)
	Profiles.markDirty(player.UserId)
	Kingdoms.rebuild(plotId)
	Net.send(player, Net.EV.EGG, { action = "placed", egg = eggSummary(egg) })
	local eggPos = Kingdoms.placedEggPosition(plotId, egg.uid) or Kingdoms.penPosition(plotId)
	if eggPos then
		Net.broadcast(Net.EV.FX, { kind = "egg_placed", position = eggPos })
	end
	Net.send(player, Net.EV.TOAST, { text = "Egg placed in your pen! Incubating now...", kind = "good" })
	return true
end

local function inOwnPen(player: Player, profile: any): boolean
	if not profile.kingdom then return false end
	local plot = Kingdoms.plots[profile.kingdom.plotId]
	if not plot or plot.ownerUserId ~= player.UserId then return false end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and Kingdoms.inPenZone(profile.kingdom.plotId, root.Position)
end

function Inventory.startHatch(player: Player, uid: string): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	local egg = findEgg(profile, uid)
	if not egg or egg.hatched or egg.incubating then return false end
	if egg.placed ~= true then
		Runtime.toast(player, "Carry the egg into your kingdom's egg pen and place it first.", "bad")
		return false
	end
	if not inOwnPen(player, profile) then
		Runtime.toast(player, "Stand in your kingdom's egg pen to hatch this egg.", "bad")
		return false
	end
	local slots = Eggs.incubatorSlots(profile.kingdom and profile.kingdom.tier or 0)
	if Eggs.incubatingCount(profile.eggs) >= slots then
		Runtime.toast(player, "All hatchery slots are busy.", "bad")
		return false
	end
	local isFirstHatch = (profile.stats.hatches or 0) == 0 and (not profile.onboarding or profile.onboarding.HatchedFirstDragon ~= true)
	local overrideSeconds = isFirstHatch and (Config.FIRST_HATCH_SECONDS or 5) or nil
	Eggs.startIncubation(egg, os.time(), overrideSeconds)
	Profiles.markDirty(player.UserId)
	Net.send(player, Net.EV.EGG, { action = "incubating", egg = { uid = egg.uid, readyAt = egg.readyAt, isFirstHatch = isFirstHatch } })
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

function Inventory.warmEgg(player: Player, uid: string): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then return false end
	local egg = findEgg(profile, uid)
	if not egg or egg.placed ~= true or not egg.incubating or egg.hatched then return false end
	if not inOwnPen(player, profile) then
		Runtime.toast(player, "Stand inside your kingdom's egg pen to warm this egg.", "bad")
		return false
	end
	local nowClock = os.clock()
	if nowClock - (lastWarmAt[player.UserId] or 0) < 2.5 then
		return false
	end
	lastWarmAt[player.UserId] = nowClock
	local nowSec = os.time()
	egg.readyAt = math.max(nowSec, (egg.readyAt or nowSec) - 2)
	egg.luckBonus = math.min(0.35, (tonumber(egg.luckBonus) or 0) + 0.03)
	Profiles.markDirty(player.UserId)
	local plotId = profile.kingdom.plotId
	Kingdoms.refreshEggTimer(plotId, egg.uid, egg.readyAt, egg.luckBonus)
	Net.send(player, Net.EV.EGG, {
		action = "incubating",
		egg = { uid = egg.uid, readyAt = egg.readyAt, luckBonus = egg.luckBonus },
	})
	local eggPos = Kingdoms.placedEggPosition(plotId, egg.uid) or Kingdoms.penPosition(plotId)
	if eggPos then
		Net.broadcast(Net.EV.FX, {
			kind = "egg_warm",
			userId = player.UserId,
			position = eggPos,
			shaved = 2,
			luckBonus = egg.luckBonus,
		})
	end
	return true
end

local function completeHatch(player: Player, profile: any, egg: any, index: number): boolean
	local sp = Species.get(egg.speciesId)
	if #profile.dragons >= Config.MAX_DRAGONS then
		Runtime.toast(player, "Dragon roost is full.", "bad")
		return false
	end
	local uid = egg.uid
	local plotId = profile.kingdom and profile.kingdom.plotId
	local hatchPos = plotId and (Kingdoms.placedEggPosition(plotId, uid) or Kingdoms.hatchPosition(plotId, uid)) or nil
	if egg.mutation == nil and (tonumber(egg.luckBonus) or 0) > 0 then
		local bonusChance = math.min(0.65, Config.MUTATION_CHANCE + (tonumber(egg.luckBonus) or 0))
		egg.mutation = Eggs.rollMutation(function() return math.random() end, { chance = bonusChance })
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
		mutation = egg.mutation,
		obtainedAt = os.time(),
	}
	table.insert(profile.dragons, dragon)
	local isFirstHatch = (profile.stats.hatches or 0) == 0 and (not profile.onboarding or profile.onboarding.HatchedFirstDragon ~= true)
	Profiles.addCollection(profile, sp.id)
	local _, _, completedFamily = Retention.recordDiscovery(profile, sp.id, egg.mutation)
	local teamLimit = Config.TEAM_SIZE + Products.extraDragonSlots(player)
	if #profile.team < teamLimit then table.insert(profile.team, dragon.uid) end
	-- Automatically spawn newly hatched dragons in the player's Kingdom habitat so they animate and earn income visibly.
	if profile.kingdom then
		local displayLimit = math.max(1, Upgrades.kingdom(profile.kingdom.tier or 0).display) + Products.extraDragonSlots(player)
		if #profile.displayed < displayLimit and not table.find(profile.displayed, dragon.uid) then
			table.insert(profile.displayed, dragon.uid)
		end
	end
	if sp.divine then profile.divineHatches += 1 end
	profile.stats.hatches += 1
	Profiles.markDirty(player.UserId)
	Net.send(player, Net.EV.DRAGON, {
		action = "hatched",
		dragon = { uid = dragon.uid, speciesId = dragon.speciesId, name = dragon.name, rarity = dragon.rarity, sizeClass = dragon.sizeClass, element = dragon.element, mutation = dragon.mutation },
		mutation = egg.mutation,
		firstHatch = isFirstHatch,
		-- Placed-egg anchor for the client-side hatch cinematic.
		position = hatchPos,
	})
	Net.send(player, Net.EV.EGG, { action = "removed", uid = uid })
	if hatchPos then
		Net.broadcast(Net.EV.FX, { kind = "hatch_pulse", position = hatchPos, element = sp.element, rarity = sp.rarity })
	end
	AtmosphereService.pulseHatchDopamine()
	Net.send(player, Net.EV.POWER, { unlocked = Powers.unlockedFor(profile.dragons) })
	if plotId then
		Kingdoms.rebuild(plotId)
	end
	if completedFamily then
		Runtime.toast(player, "Dragon Index set complete: " .. completedFamily .. "! Permanent perk unlocked!", "good")
	end
	if Inventory.onHatch then
		pcall(Inventory.onHatch, player)
	end
	-- Push authoritative snapshot immediately so DRAGONS tab, Goal Bar, team & displayed sync cleanly.
	Inventory.send(profile)
	Retention.sync(player)
	return true
end

function Inventory.finishHatch(player: Player, uid: string): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	local egg, index = findEgg(profile, uid)
	if not egg or not egg.incubating or egg.hatched then return false end
	if egg.placed ~= true then return false end
	if not inOwnPen(player, profile) then
		Runtime.toast(player, "Return to your kingdom's egg pen to hatch this egg.", "bad")
		return false
	end
	if os.time() < egg.readyAt then
		Runtime.toast(player, "Not ready yet: " .. Util.formatTime(egg.readyAt - os.time()), "bad")
		return false
	end
	return completeHatch(player, profile, egg, index :: number)
end

-- Immediately finish an incubating egg from anywhere (used by the Instant Hatch
-- developer product and Instant Hatch tokens granted by the Starter Pack).
function Inventory.instantFinishHatch(player: Player, uid: string?): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	local egg: any = nil
	local index: number? = nil
	if type(uid) == "string" and #uid > 0 then
		egg, index = findEgg(profile, uid)
		if egg and (not egg.incubating or egg.hatched) then
			egg, index = nil, nil
		end
	end
	if not egg then
		for i, e in profile.eggs do
			if e.incubating and not e.hatched then
				egg, index = e, i
				break
			end
		end
	end
	if not egg or not index then return false end
	egg.readyAt = os.time()
	egg.notified = true
	return completeHatch(player, profile, egg, index)
end

-- Spend one server-authoritative Instant Hatch token on an active incubating egg.
function Inventory.useInstantHatchToken(player: Player, uid: string?): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	local tokens = math.max(0, math.floor(tonumber(profile.instantHatchTokens) or 0))
	if tokens <= 0 then
		Runtime.toast(player, "You have no Instant Hatch tokens.", "bad")
		return false
	end
	local target: any = nil
	if type(uid) == "string" and #uid > 0 then
		local e = findEgg(profile, uid)
		if e and e.incubating and not e.hatched then target = e end
	end
	if not target then
		for _, e in profile.eggs do
			if e.incubating and not e.hatched then target = e break end
		end
	end
	if not target then
		Runtime.toast(player, "Start hatching an egg first to use a token.", "bad")
		return false
	end
	if #profile.dragons >= Config.MAX_DRAGONS then
		Runtime.toast(player, "Dragon roost is full.", "bad")
		return false
	end
	profile.instantHatchTokens = tokens - 1
	local ok = Inventory.instantFinishHatch(player, target.uid)
	if not ok then
		profile.instantHatchTokens = tokens
		return false
	end
	Profiles.markDirty(player.UserId)
	Net.send(player, Net.EV.MONETIZATION, {
		starterPackClaimed = profile.starterPackClaimed == true,
		instantHatchTokens = profile.instantHatchTokens,
		speedBoostUntil = tonumber(profile.speedBoostUntil) or 0,
		speedBoostRemaining = math.max(0, (tonumber(profile.speedBoostUntil) or 0) - os.time()),
	})
	Runtime.toast(player, "Instant Hatch token used!", "good")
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
	local wasPlaced = egg.placed == true
	table.remove(profile.eggs, index)
	Runtime.addCoins(player.UserId, value)
	Profiles.markDirty(player.UserId)
	Net.send(player, Net.EV.EGG, { action = "removed", uid = uid })
	if wasPlaced and profile.kingdom then Kingdoms.rebuild(profile.kingdom.plotId) end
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
	local teamLimit = Config.TEAM_SIZE + Products.extraDragonSlots(player)
	local team = {}
	for i = 1, math.min(#uids, 32) do
		local uid = uids[i]
		if #team >= teamLimit then break end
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
	local max = math.max(1, Upgrades.kingdom(profile.kingdom.tier or 0).display) + Products.extraDragonSlots(player)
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
	local nowSec = os.time()
	for _, profile in Runtime.all() do
		local player = Runtime.player(profile.userId)
		if player then
			for i = #profile.eggs, 1, -1 do
				local egg = profile.eggs[i]
				if egg and egg.incubating and not egg.hatched and nowSec >= (egg.readyAt or 0) then
					-- Auto-complete hatching when the timer finishes so placed eggs crack, shatter, and spawn live dragons.
					completeHatch(player, profile, egg, i)
				end
			end
		end
	end
end

return Inventory
