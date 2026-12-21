--!strict
-- Server-authoritative Retention & Progression systems:
--   1. Playtime Rewards (5m, 15m, 30m, 60m per session)
--   2. 7-Day Login Streak (UTC day tracking + guaranteed Rare dragon on Day 7)
--   3. Friend Boost (+10% passive income per Roblox friend in the same server)
--   4. Dragon Index (discovered species + Volcanic/Frost/Void mutations + family set perks)
--   5. Rebirth System (coin & treadmill reset for permanent stacking income + overhead rank)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Species = require(Shared.Species)
local Families = require(Shared.Families)
local Util = require(Shared.Util)

local Profiles = require(script.Parent.Parent.Data.Profiles)
local Runtime = require(script.Parent.Runtime)
local Products = require(script.Parent.Products)

local Retention = {}

Retention.sessionStart = {} :: { [number]: number }
Retention.sessionClaimed = {} :: { [number]: { [string]: boolean } }
Retention.friendCounts = {} :: { [number]: number }
-- Deterministic test seam for Acceptance.luau (userId -> simulated friend count).
Retention._testFriends = {} :: { [number]: number }

-- Hooks wired by Session.start() to avoid circular requires with Kingdoms/Inventory.
Retention.onRebirth = nil :: ((Player) -> ())?
Retention.onGrantDragon = nil :: ((Player) -> ())?

local VALID_MUTATIONS: { [string]: boolean } = {
	Volcanic = true,
	Frost = true,
	Void = true,
}

local function ensureIndex(profile: any)
	if type(profile.dragonIndex) ~= "table" then
		profile.dragonIndex = { species = {}, mutations = {} }
	end
	if type(profile.dragonIndex.species) ~= "table" then
		profile.dragonIndex.species = {}
	end
	if type(profile.dragonIndex.mutations) ~= "table" then
		profile.dragonIndex.mutations = {}
	end
	return profile.dragonIndex
end

local function ensureStreak(profile: any)
	if type(profile.streak) ~= "table" then
		profile.streak = { count = 0, lastClaimDay = 0 }
	end
	return profile.streak
end

local function grantSpeedBoost(profile: any, seconds: number, nowTime: number)
	if seconds <= 0 then return end
	local base = math.max(nowTime, tonumber(profile.speedBoostUntil) or 0)
	profile.speedBoostUntil = base + seconds
end

local function sendMonetizationUpdate(player: Player, profile: any, nowTime: number)
	Net.send(player, Net.EV.MONETIZATION, {
		starterPackClaimed = profile.starterPackClaimed == true,
		starterPackRemaining = Products.starterPackRemaining(profile, nowTime),
		instantHatchTokens = math.max(0, math.floor(tonumber(profile.instantHatchTokens) or 0)),
		speedBoostUntil = tonumber(profile.speedBoostUntil) or 0,
		speedBoostRemaining = math.max(0, (tonumber(profile.speedBoostUntil) or 0) - nowTime),
	})
end

-- Session lifecycle ---------------------------------------------------------

function Retention.initPlayer(player: Player, nowOverride: number?)
	local userId = player.UserId
	Retention.sessionStart[userId] = nowOverride or os.time()
	Retention.sessionClaimed[userId] = {}
end

function Retention.releasePlayer(userId: number)
	Retention.sessionStart[userId] = nil
	Retention.sessionClaimed[userId] = nil
	Retention.friendCounts[userId] = nil
	Retention._testFriends[userId] = nil
end

function Retention.sessionElapsed(userId: number, nowOverride: number?): number
	local started = Retention.sessionStart[userId]
	if not started then return 0 end
	local now = nowOverride or os.time()
	return math.max(0, now - started)
end

-- 1. Playtime Rewards -------------------------------------------------------

function Retention.claimPlaytime(player: Player, rewardId: string, nowOverride: number?): (boolean, string)
	local userId = player.UserId
	local profile = Runtime.profile(userId)
	if not profile then return false, "no_profile" end
	if type(rewardId) ~= "string" then return false, "invalid_id" end
	local def: any = nil
	for _, entry in Config.PLAYTIME_REWARDS do
		if entry.id == rewardId then
			def = entry
			break
		end
	end
	if not def then return false, "invalid_id" end
	local claimed = Retention.sessionClaimed[userId]
	if not claimed then
		claimed = {}
		Retention.sessionClaimed[userId] = claimed
	end
	if claimed[rewardId] then
		Runtime.toast(player, "You already claimed the " .. def.label .. " reward this session.", "info")
		return false, "already_claimed"
	end
	local now = nowOverride or os.time()
	local elapsed = Retention.sessionElapsed(userId, now)
	if elapsed < def.seconds then
		local left = Util.formatTime(def.seconds - elapsed)
		Runtime.toast(player, def.label .. " reward unlocks in " .. left .. ".", "bad")
		return false, "not_ready"
	end
	claimed[rewardId] = true
	if def.coins and def.coins > 0 then
		Runtime.addCoins(userId, def.coins)
	end
	if def.speedBoostSeconds and def.speedBoostSeconds > 0 then
		grantSpeedBoost(profile, def.speedBoostSeconds, now)
	end
	if def.instantHatchTokens and def.instantHatchTokens > 0 then
		profile.instantHatchTokens = math.max(0, math.floor(tonumber(profile.instantHatchTokens) or 0)) + def.instantHatchTokens
	end
	Profiles.markDirty(userId)
	sendMonetizationUpdate(player, profile, now)
	Retention.sync(player, now)
	Net.send(player, Net.EV.REWARD, { coins = def.coins or 0, text = def.label .. " Playtime Reward" })
	Runtime.toast(player, "Claimed " .. def.label .. " reward: " .. def.rewardText .. "!", "good")
	return true, "claimed"
end

-- 2. 7-Day Login Streak (UTC) -----------------------------------------------

function Retention.utcDay(nowOverride: number?): number
	return math.floor((nowOverride or os.time()) / 86400)
end

function Retention.streakStatus(profile: any, nowOverride: number?): { currentCount: number, nextDay: number, canClaim: boolean, today: number, lastClaimDay: number }
	local streak = ensureStreak(profile)
	local today = Retention.utcDay(nowOverride)
	local lastDay = math.max(0, math.floor(tonumber(streak.lastClaimDay) or 0))
	local count = math.clamp(math.floor(tonumber(streak.count) or 0), 0, 7)
	if lastDay == today then
		return {
			currentCount = count,
			nextDay = count,
			canClaim = false,
			today = today,
			lastClaimDay = lastDay,
		}
	end
	local nextDay = 1
	if lastDay == today - 1 and count >= 1 then
		nextDay = (count % 7) + 1
	end
	return {
		currentCount = (lastDay == today - 1) and count or 0,
		nextDay = nextDay,
		canClaim = true,
		today = today,
		lastClaimDay = lastDay,
	}
end

local function pickGuaranteedRare(userId: number, today: number): any
	local rares = Species.ByRarity["Rare"]
	if not rares or #rares == 0 then
		return Species.List[1]
	end
	local idx = ((userId + today) % #rares) + 1
	return rares[idx]
end

function Retention.claimStreak(player: Player, nowOverride: number?): (boolean, string, any?)
	local userId = player.UserId
	local profile = Runtime.profile(userId)
	if not profile then return false, "no_profile", nil end
	local now = nowOverride or os.time()
	local status = Retention.streakStatus(profile, now)
	if not status.canClaim then
		Runtime.toast(player, "Today's login streak reward is already claimed. Come back tomorrow!", "info")
		return false, "already_claimed", nil
	end
	local day = status.nextDay
	local def: any = Config.STREAK_REWARDS[day]
	if not def then return false, "invalid_day", nil end
	local streak = ensureStreak(profile)
	streak.count = day
	streak.lastClaimDay = status.today
	if def.coins and def.coins > 0 then
		Runtime.addCoins(userId, def.coins)
	end
	if def.speedBoostSeconds and def.speedBoostSeconds > 0 then
		grantSpeedBoost(profile, def.speedBoostSeconds, now)
	end
	if def.instantHatchTokens and def.instantHatchTokens > 0 then
		profile.instantHatchTokens = math.max(0, math.floor(tonumber(profile.instantHatchTokens) or 0)) + def.instantHatchTokens
	end
	local grantedDragon: any = nil
	if def.guaranteedRareDragon and #profile.dragons < Config.MAX_DRAGONS then
		local sp = pickGuaranteedRare(userId, status.today)
		grantedDragon = {
			uid = Util.uid("dragon"),
			speciesId = sp.id,
			name = sp.name,
			element = sp.element,
			rarity = sp.rarity,
			sizeClass = sp.sizeClass,
			obtainedAt = now,
		}
		table.insert(profile.dragons, grantedDragon)
		Profiles.addCollection(profile, sp.id)
		Retention.recordDiscovery(profile, sp.id, nil)
		local teamLimit = Config.TEAM_SIZE + Products.extraDragonSlots(player)
		if #profile.team < teamLimit then
			table.insert(profile.team, grantedDragon.uid)
		end
	end
	Profiles.markDirty(userId)
	sendMonetizationUpdate(player, profile, now)
	if grantedDragon and Retention.onGrantDragon then
		pcall(Retention.onGrantDragon, player)
	end
	Retention.sync(player, now)
	Net.send(player, Net.EV.REWARD, { coins = def.coins or 0, text = "Day " .. tostring(day) .. " Streak Reward" })
	Runtime.toast(player, "Day " .. tostring(day) .. " Streak claimed: " .. def.rewardText .. "!", "good")
	return true, "claimed", grantedDragon
end

-- 3. Friend Boost -----------------------------------------------------------

function Retention.friendCount(userId: number): number
	local override = Retention._testFriends[userId]
	if type(override) == "number" then
		return math.max(0, math.floor(override))
	end
	return Retention.friendCounts[userId] or 0
end

function Retention.friendIncomeMultiplier(userId: number): number
	local count = Retention.friendCount(userId)
	if count <= 0 then return 1 end
	local bonus = math.min(Config.FRIEND_INCOME_CAP or 0.5, count * (Config.FRIEND_INCOME_BONUS or 0.1))
	return 1 + bonus
end

function Retention.refreshFriends()
	local list = Players:GetPlayers()
	local counts: { [number]: number } = {}
	for _, p in list do
		counts[p.UserId] = 0
	end
	for i = 1, #list do
		local a = list[i]
		for j = i + 1, #list do
			local b = list[j]
			local ok, areFriends = pcall(function()
				return a:IsFriendsWith(b.UserId)
			end)
			if ok and areFriends == true then
				counts[a.UserId] = (counts[a.UserId] or 0) + 1
				counts[b.UserId] = (counts[b.UserId] or 0) + 1
			end
		end
	end
	for _, p in list do
		local prev = Retention.friendCounts[p.UserId] or 0
		local nextCount = counts[p.UserId] or 0
		Retention.friendCounts[p.UserId] = nextCount
		if prev ~= nextCount then
			Retention.sync(p)
		end
	end
end

-- 4. Dragon Index & Family Set Perks ----------------------------------------

-- Odd-indexed families grant +10% Walkspeed (capped at +50%).
-- Even-indexed families grant +15% Egg Luck (capped at +75%).
function Retention.familyPerk(familyIndex: number): (string, number, string)
	if familyIndex % 2 == 1 then
		local v = Config.INDEX_SPEED_PER_SET or 0.10
		return "speed", v, string.format("+%d%% Walkspeed", math.floor(v * 100))
	end
	local v = Config.INDEX_LUCK_PER_SET or 0.15
	return "luck", v, string.format("+%d%% Egg Luck", math.floor(v * 100))
end

function Retention.indexStats(profile: any): {
	discoveredCount: number,
	totalSpecies: number,
	completedFamilies: { string },
	speedBonus: number,
	luckBonus: number,
	mutationCounts: { Volcanic: number, Frost: number, Void: number },
}
	local idx = ensureIndex(profile)
	local discoveredCount = 0
	for _ in idx.species do
		discoveredCount += 1
	end
	local mutCounts = { Volcanic = 0, Frost = 0, Void = 0 }
	for _, mutMap in idx.mutations do
		if type(mutMap) == "table" then
			if mutMap.Volcanic then mutCounts.Volcanic += 1 end
			if mutMap.Frost then mutCounts.Frost += 1 end
			if mutMap.Void then mutCounts.Void += 1 end
		end
	end
	local completed: { string } = {}
	local speedBonus = 0
	local luckBonus = 0
	for i, family in Families.List do
		local members = Species.forFamily(family.id)
		local complete = #members > 0
		for _, sp in members do
			if not idx.species[sp.id] then
				complete = false
				break
			end
		end
		if complete then
			table.insert(completed, family.id)
			local kind, amount = Retention.familyPerk(i)
			if kind == "speed" then
				speedBonus += amount
			else
				luckBonus += amount
			end
		end
	end
	speedBonus = math.min(Config.INDEX_SPEED_CAP or 0.50, speedBonus)
	luckBonus = math.min(Config.INDEX_LUCK_CAP or 0.75, luckBonus)
	return {
		discoveredCount = discoveredCount,
		totalSpecies = #Species.List,
		completedFamilies = completed,
		speedBonus = speedBonus,
		luckBonus = luckBonus,
		mutationCounts = mutCounts,
	}
end

function Retention.walkspeedMultiplier(profile: any): number
	if not profile then return 1 end
	local stats = Retention.indexStats(profile)
	return 1 + stats.speedBonus
end

function Retention.luckMultiplier(profile: any): number
	if not profile then return 1 end
	local stats = Retention.indexStats(profile)
	return 1 + stats.luckBonus
end

function Retention.serverLuckMultiplier(): number
	local best = 1
	for _, profile in Runtime.all() do
		local m = Retention.luckMultiplier(profile)
		if m > best then best = m end
	end
	return best
end

function Retention.recordDiscovery(profile: any, speciesId: string, mutation: string?): (boolean, boolean, string?)
	local idx = ensureIndex(profile)
	local sp = Species.ById[speciesId]
	if not sp then return false, false, nil end
	local isNewSpecies = idx.species[speciesId] ~= true
	idx.species[speciesId] = true
	local isNewMutation = false
	if type(mutation) == "string" and VALID_MUTATIONS[mutation] then
		local mutMap = idx.mutations[speciesId]
		if not mutMap then
			mutMap = {}
			idx.mutations[speciesId] = mutMap
		end
		if mutMap[mutation] ~= true then
			mutMap[mutation] = true
			isNewMutation = true
		end
	end
	local newlyCompletedFamily: string? = nil
	if isNewSpecies and not sp.divine then
		local members = Species.forFamily(sp.familyId)
		local complete = #members > 0
		for _, member in members do
			if not idx.species[member.id] then
				complete = false
				break
			end
		end
		if complete then
			newlyCompletedFamily = sp.familyName
		end
	end
	return isNewSpecies, isNewMutation, newlyCompletedFamily
end

-- 5. Rebirth System ---------------------------------------------------------

function Retention.rebirthCost(rebirths: number): number
	local count = math.max(0, math.floor(tonumber(rebirths) or 0))
	local base = Config.REBIRTH_BASE_COINS or 25000
	local scale = Config.REBIRTH_COST_SCALE or 2.2
	return math.floor(base * (scale ^ count))
end

function Retention.rebirthIncomeMultiplier(profile: any): number
	if not profile then return 1 end
	local count = math.max(0, math.floor(tonumber(profile.rebirths) or 0))
	return 1 + count * (Config.REBIRTH_INCOME_PER_COUNT or 0.50)
end

function Retention.rebirthRank(rebirths: number): { title: string, colorHex: string }?
	local count = math.max(0, math.floor(tonumber(rebirths) or 0))
	if count <= 0 then return nil end
	local chosen: { title: string, colorHex: string }? = nil
	for _, entry in Config.REBIRTH_RANKS do
		if count >= entry.min then
			chosen = { title = entry.title, colorHex = entry.colorHex }
		end
	end
	return chosen
end

function Retention.canRebirth(profile: any): (boolean, string, number)
	local rebirths = math.max(0, math.floor(tonumber(profile.rebirths) or 0))
	local cost = Retention.rebirthCost(rebirths)
	local minTier = Config.REBIRTH_MIN_KINGDOM_TIER or 2
	if not profile.kingdom or (profile.kingdom.tier or 0) < minTier then
		return false, "need_kingdom_tier", cost
	end
	if (profile.coins or 0) < cost then
		return false, "need_coins", cost
	end
	return true, "ready", cost
end

function Retention.performRebirth(player: Player): (boolean, string)
	local userId = player.UserId
	local profile = Runtime.profile(userId)
	if not profile then return false, "no_profile" end
	local ok, reason, cost = Retention.canRebirth(profile)
	if not ok then
		if reason == "need_kingdom_tier" then
			Runtime.toast(player, "Upgrade your kingdom to Tier " .. tostring(Config.REBIRTH_MIN_KINGDOM_TIER) .. " to Rebirth.", "bad")
		else
			Runtime.toast(player, "Need " .. Util.formatNumber(cost) .. " gold to Rebirth.", "bad")
		end
		return false, reason
	end
	-- Reset coins and treadmill tier in exchange for permanent stacking multiplier + rank.
	profile.coins = Config.START_COINS
	if profile.kingdom then
		profile.kingdom.treadmillTier = 1
	end
	profile.rebirths = math.max(0, math.floor(tonumber(profile.rebirths) or 0)) + 1
	Profiles.markDirty(userId)
	Net.send(player, Net.EV.COINS, { coins = profile.coins, delta = 0 })
	if Retention.onRebirth then
		pcall(Retention.onRebirth, player)
	end
	Retention.sync(player)
	local rank = Retention.rebirthRank(profile.rebirths)
	local mult = Retention.rebirthIncomeMultiplier(profile)
	local titleStr = rank and (" · Rank: " .. rank.title) or ""
	Net.send(player, Net.EV.REWARD, { coins = 0, text = string.format("REBIRTH #%d  (%.1fx Income)%s", profile.rebirths, mult, titleStr) })
	Runtime.toast(player, string.format("Rebirth #%d complete! Permanent %.1fx income multiplier%s.", profile.rebirths, mult, titleStr), "good")
	return true, "rebirthed"
end

-- Payload & Sync ------------------------------------------------------------

function Retention.payload(player: Player, nowOverride: number?): any
	local userId = player.UserId
	local profile = Runtime.profile(userId)
	if not profile then return nil end
	local now = nowOverride or os.time()
	local elapsed = Retention.sessionElapsed(userId, now)
	local claimed = Retention.sessionClaimed[userId] or {}
	local streak = Retention.streakStatus(profile, now)
	local idx = ensureIndex(profile)
	local stats = Retention.indexStats(profile)
	local rebirths = math.max(0, math.floor(tonumber(profile.rebirths) or 0))
	local canReb, rebReason, rebCost = Retention.canRebirth(profile)
	local rank = Retention.rebirthRank(rebirths)
	local fCount = Retention.friendCount(userId)
	return {
		playtime = {
			elapsed = elapsed,
			claimed = claimed,
		},
		streak = {
			count = streak.currentCount,
			nextDay = streak.nextDay,
			canClaim = streak.canClaim,
		},
		friends = {
			count = fCount,
			multiplier = Retention.friendIncomeMultiplier(userId),
			bonusPercent = math.floor((Retention.friendIncomeMultiplier(userId) - 1) * 100 + 0.5),
		},
		dragonIndex = {
			species = idx.species,
			mutations = idx.mutations,
			discoveredCount = stats.discoveredCount,
			totalSpecies = stats.totalSpecies,
			completedFamilies = stats.completedFamilies,
			speedBonus = stats.speedBonus,
			luckBonus = stats.luckBonus,
			mutationCounts = stats.mutationCounts,
		},
		rebirth = {
			count = rebirths,
			multiplier = Retention.rebirthIncomeMultiplier(profile),
			nextMultiplier = 1 + (rebirths + 1) * (Config.REBIRTH_INCOME_PER_COUNT or 0.50),
			cost = rebCost,
			minTier = Config.REBIRTH_MIN_KINGDOM_TIER or 2,
			canRebirth = canReb,
			reason = rebReason,
			rankTitle = rank and rank.title or nil,
			rankColorHex = rank and rank.colorHex or nil,
		},
		onboarding = profile.onboarding or {},
	}
end

function Retention.sync(player: Player, nowOverride: number?)
	local data = Retention.payload(player, nowOverride)
	if data then
		Net.send(player, Net.EV.RETENTION, data)
	end
end

return Retention
