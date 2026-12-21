--!strict
-- Server-authoritative Robux monetization suite:
--   Developer Products (Config.ROBUX_PRODUCTS, fulfilled only via ProcessReceipt):
--     * starterPack      one-time per player (15-min new-player window):
--                        1 Rare dragon + 2x Speed boost (15m) + 1 Instant Hatch token
--     * instantHatch     immediately finishes an active incubating egg hatch
--     * serverLuckBoost  2x Rare/Mythical egg spawn luck for the entire server (15m)
--     * treadmill        direct +1 treadmill tier (existing)
--
--   Gamepasses (Config.ROBUX_GAMEPASSES, verified server-side):
--     * extraSlots       +2 dragon equip / pen / display slots
--     * vip              2x passive coin income + overhead VIP tag
--     * autoCollect      auto-collects passive dragon coins + magnet pickup
--
-- Ordinary play never needs Robux and every ID stays 0 (hidden) until real
-- assets are created in a published experience. Receipt application is
-- idempotent via profile.processedReceipts[purchaseId] inside ProfileStore.

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)
local Species = require(ReplicatedStorage.Shared.Species)
local Util = require(ReplicatedStorage.Shared.Util)

local Products = {}

export type ResultStatus =
	"granted"
	| "duplicate"
	| "needs_kingdom"
	| "maxed"
	| "already_claimed"
	| "no_active_egg"
	| "unconfigured"
	| "invalid_product"
	| "invalid_receipt"

export type Result = {
	status: ResultStatus,
	productKey: string?,
	tier: number?,
	name: string?,
	dragon: any?,
	eggUid: string?,
	speedBoostUntil: number?,
	tokens: number?,
	luckEndsAt: number?,
}

export type ReceiptOptions = {
	now: number?,
	buyerName: string?,
	rng: (() -> number)?,
	targetEggUid: string?,
	extraTeamSlots: number?,
}

export type GamepassState = {
	extraSlots: boolean,
	vip: boolean,
	autoCollect: boolean,
}

-- Server-wide Rare/Mythical luck boost state (managed on the server).
Products.serverLuckEndsAt = 0
Products.serverLuckBy = ""

-- Short-TTL runtime gamepass caches (cleared on PlayerRemoving).
-- `accessCache` stores UserOwnsGamePassAsync (owners + active free trials) for
-- point-of-use runtime perks and is NEVER persisted to ProfileStore.
-- `ownedCache` stores GetPassOwnershipAsync().Owned (paid ownership only) for
-- shop "OWNED" labels.
local PASS_CACHE_TTL = 30
local accessCache: { [number]: { [string]: { value: boolean, expiresAt: number } } } = {}
local ownedCache: { [number]: { [string]: { value: boolean, expiresAt: number } } } = {}

-- Test-only override map (userId -> { [passKey] = boolean }), used strictly by
-- server-side acceptance harnesses when gamepass IDs are still 0.
Products._testPasses = {} :: { [number]: { [string]: boolean } }

local PRODUCT_KEYS = { "treadmill", "starterPack", "instantHatch", "serverLuckBoost" }
local GAMEPASS_KEYS = { "extraSlots", "vip", "autoCollect" }

function Products.configuredProductId(key: string?): number
	local lookup = key or "treadmill"
	local id = Config.ROBUX_PRODUCTS and Config.ROBUX_PRODUCTS[lookup]
	if type(id) == "number" and id > 0 then
		return id
	end
	return 0
end

function Products.productKeyForId(productId: number): string?
	if type(productId) ~= "number" or productId <= 0 then return nil end
	for _, key in PRODUCT_KEYS do
		if Products.configuredProductId(key) == productId then
			return key
		end
	end
	return nil
end

function Products.configuredGamepassId(key: string): number
	local id = Config.ROBUX_GAMEPASSES and Config.ROBUX_GAMEPASSES[key]
	if type(id) == "number" and id > 0 then
		return id
	end
	return 0
end

function Products.hasAnyConfiguredProduct(): boolean
	for _, key in PRODUCT_KEYS do
		if Products.configuredProductId(key) > 0 then return true end
	end
	return false
end

function Products.hasAnyConfiguredGamepass(): boolean
	for _, key in GAMEPASS_KEYS do
		if Products.configuredGamepassId(key) > 0 then return true end
	end
	return false
end

-- Starter pack window / speed boost helpers ---------------------------------

function Products.starterPackRemaining(profile: any, nowTime: number?): number
	if type(profile) ~= "table" or profile.starterPackClaimed == true then return 0 end
	local now = nowTime or os.time()
	local createdAt = tonumber(profile.createdAt) or now
	local window = Config.STARTER_PACK_WINDOW_SECONDS or 900
	return math.max(0, createdAt + window - now)
end

function Products.speedBoostActive(profile: any, nowTime: number?): boolean
	if type(profile) ~= "table" then return false end
	local now = nowTime or os.time()
	return (tonumber(profile.speedBoostUntil) or 0) > now
end

-- Server luck boost state ---------------------------------------------------

function Products.serverLuckActive(nowTime: number?): boolean
	local now = nowTime or os.time()
	return Products.serverLuckEndsAt > now
end

function Products.serverLuckMultiplier(nowTime: number?): number
	if Products.serverLuckActive(nowTime) then
		return Config.SERVER_LUCK_MULTIPLIER or 2
	end
	return 1
end

function Products.serverLuckPayload(nowTime: number?)
	local now = nowTime or os.time()
	local remaining = math.max(0, Products.serverLuckEndsAt - now)
	return {
		active = remaining > 0,
		multiplier = remaining > 0 and (Config.SERVER_LUCK_MULTIPLIER or 2) or 1,
		endsAt = Products.serverLuckEndsAt,
		remaining = remaining,
		by = Products.serverLuckBy,
	}
end

function Products.activateServerLuck(buyerName: string, nowTime: number?): number
	local now = nowTime or os.time()
	local duration = Config.SERVER_LUCK_DURATION or 900
	Products.serverLuckEndsAt = math.max(Products.serverLuckEndsAt, now) + duration
	Products.serverLuckBy = (type(buyerName) == "string" and #buyerName > 0) and buyerName or "A Ruler"
	return Products.serverLuckEndsAt
end

function Products.resetServerLuck()
	Products.serverLuckEndsAt = 0
	Products.serverLuckBy = ""
end

-- Pick a Rare species deterministically when granting Starter Pack (transparent,
-- no hidden RNG inside a paid bundle). Falls back to first Rare entry.
local function pickStarterRareSpecies()
	local list = Species.ByRarity and Species.ByRarity["Rare"]
	if list and #list > 0 then
		return list[1]
	end
	return Species.List[1]
end

local function findActiveEgg(profile: any, now: number, targetUid: string?): any?
	local eggs = profile.eggs
	if type(eggs) ~= "table" then return nil end
	if type(targetUid) == "string" and #targetUid > 0 then
		for _, egg in eggs do
			if egg.uid == targetUid and egg.incubating == true and not egg.hatched then
				return egg
			end
		end
	end
	local best: any = nil
	local bestReadyAt = -1
	for _, egg in eggs do
		if egg.incubating == true and not egg.hatched then
			local readyAt = tonumber(egg.readyAt) or 0
			if readyAt > now and readyAt > bestReadyAt then
				best = egg
				bestReadyAt = readyAt
			end
		end
	end
	if best then return best end
	for _, egg in eggs do
		if egg.incubating == true and not egg.hatched then
			return egg
		end
	end
	return nil
end

-- Apply a developer-product receipt to a loaded profile. Pure with respect to
-- Roblox services: the caller persists the profile, updates world/UI state, and
-- activates global server effects (serverLuckBoost) when status == "granted".
-- Replaying the same PurchaseId never grants twice.
function Products.applyReceipt(profile: any, productId: number, purchaseId: string, opts: ReceiptOptions?): Result
	if not Products.hasAnyConfiguredProduct() then
		return { status = "unconfigured" }
	end
	local productKey = Products.productKeyForId(productId)
	if not productKey then
		return { status = "invalid_product" }
	end
	if type(purchaseId) ~= "string" or #purchaseId == 0 or #purchaseId > 128 then
		return { status = "invalid_receipt", productKey = productKey }
	end
	if type(profile.processedReceipts) ~= "table" then profile.processedReceipts = {} end
	if profile.processedReceipts[purchaseId] == true then
		local tier = profile.kingdom and profile.kingdom.treadmillTier
		return { status = "duplicate", productKey = productKey, tier = tier }
	end

	local now = (opts and opts.now) or os.time()

	if productKey == "treadmill" then
		local kingdom = profile.kingdom
		if type(kingdom) ~= "table" then return { status = "needs_kingdom", productKey = productKey } end
		local current = math.clamp(math.floor(tonumber(kingdom.treadmillTier) or 1), 1, #Upgrades.Treadmill)
		if current >= #Upgrades.Treadmill then
			return { status = "maxed", productKey = productKey, tier = current, name = Upgrades.treadmill(current).name }
		end
		local nextTier = current + 1
		kingdom.treadmillTier = nextTier
		profile.processedReceipts[purchaseId] = true
		return { status = "granted", productKey = productKey, tier = nextTier, name = Upgrades.treadmill(nextTier).name }
	elseif productKey == "starterPack" then
		if profile.starterPackClaimed == true then
			return { status = "already_claimed", productKey = productKey }
		end
		local sp = pickStarterRareSpecies()
		local dragon = {
			uid = Util.uid("dragon"),
			speciesId = sp.id,
			name = sp.name,
			element = sp.element,
			rarity = sp.rarity,
			sizeClass = sp.sizeClass,
			obtainedAt = now,
		}
		if type(profile.dragons) ~= "table" then profile.dragons = {} end
		table.insert(profile.dragons, dragon)
		if type(profile.collection) ~= "table" then profile.collection = {} end
		profile.collection[sp.id] = (profile.collection[sp.id] or 0) + 1
		local teamLimit = Config.TEAM_SIZE + ((opts and opts.extraTeamSlots) or 0)
		if type(profile.team) ~= "table" then profile.team = {} end
		if #profile.team < teamLimit then
			table.insert(profile.team, dragon.uid)
		end
		local speedDuration = Config.STARTER_PACK_SPEED_DURATION or 900
		local prevSpeed = tonumber(profile.speedBoostUntil) or 0
		profile.speedBoostUntil = math.max(prevSpeed, now) + speedDuration
		profile.instantHatchTokens = math.max(0, math.floor(tonumber(profile.instantHatchTokens) or 0)) + 1
		profile.starterPackClaimed = true
		profile.processedReceipts[purchaseId] = true
		return {
			status = "granted",
			productKey = productKey,
			name = "Starter Pack",
			dragon = dragon,
			speedBoostUntil = profile.speedBoostUntil,
			tokens = profile.instantHatchTokens,
		}
	elseif productKey == "instantHatch" then
		local egg = findActiveEgg(profile, now, opts and opts.targetEggUid or nil)
		if not egg then
			return { status = "no_active_egg", productKey = productKey }
		end
		egg.readyAt = now
		egg.notified = true
		profile.processedReceipts[purchaseId] = true
		return {
			status = "granted",
			productKey = productKey,
			name = "Instant Hatch",
			eggUid = egg.uid,
		}
	elseif productKey == "serverLuckBoost" then
		local duration = Config.SERVER_LUCK_DURATION or 900
		local luckEndsAt = math.max(Products.serverLuckEndsAt, now) + duration
		profile.processedReceipts[purchaseId] = true
		return {
			status = "granted",
			productKey = productKey,
			name = "2x Server Luck Boost",
			luckEndsAt = luckEndsAt,
		}
	end

	return { status = "invalid_product" }
end

-- Gamepass verification (server-only) ---------------------------------------

local function getCached(store: { [number]: { [string]: { value: boolean, expiresAt: number } } }, userId: number, key: string): boolean?
	local perUser = store[userId]
	local entry = perUser and perUser[key]
	if entry and os.clock() < entry.expiresAt then
		return entry.value
	end
	return nil
end

local function setCached(store: { [number]: { [string]: { value: boolean, expiresAt: number } } }, userId: number, key: string, value: boolean)
	local perUser = store[userId]
	if not perUser then
		perUser = {}
		store[userId] = perUser
	end
	perUser[key] = { value = value, expiresAt = os.clock() + PASS_CACHE_TTL }
end

-- Runtime access check (owners AND active free trials). Uses short TTL cache
-- so frequent ticks (income, magnet) stay light without persisting trial perks.
function Products.hasPassAccess(player: Player?, key: string, forceRefresh: boolean?): boolean
	if not player then return false end
	local userId = player.UserId
	local testMap = Products._testPasses[userId]
	if testMap and testMap[key] ~= nil then
		return testMap[key] == true
	end
	local passId = Products.configuredGamepassId(key)
	if passId <= 0 then return false end
	if not forceRefresh then
		local cached = getCached(accessCache, userId, key)
		if cached ~= nil then return cached end
	end
	local ok, owns = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(userId, passId)
	end)
	local result = ok and owns == true
	setCached(accessCache, userId, key, result)
	return result
end

-- Paid ownership check (`GetPassOwnershipAsync().Owned`) for shop "OWNED"
-- labels so players on a free trial can still buy the pass.
function Products.hasPaidPass(player: Player?, key: string, forceRefresh: boolean?): boolean
	if not player then return false end
	local userId = player.UserId
	local testMap = Products._testPasses[userId]
	if testMap and testMap[key] ~= nil then
		return testMap[key] == true
	end
	local passId = Products.configuredGamepassId(key)
	if passId <= 0 then return false end
	if not forceRefresh then
		local cached = getCached(ownedCache, userId, key)
		if cached ~= nil then return cached end
	end
	local ok, resp = pcall(function()
		return (MarketplaceService :: any):GetPassOwnershipAsync(player, passId)
	end)
	local result = false
	if ok and type(resp) == "table" and type(resp.Owned) == "boolean" then
		result = resp.Owned
	elseif not ok then
		-- Fallback when GetPassOwnershipAsync is unavailable in older runtimes.
		result = Products.hasPassAccess(player, key, false)
	end
	setCached(ownedCache, userId, key, result)
	return result
end

function Products.refreshPasses(player: Player): (GamepassState, GamepassState)
	local access: GamepassState = {
		extraSlots = Products.hasPassAccess(player, "extraSlots", true),
		vip = Products.hasPassAccess(player, "vip", true),
		autoCollect = Products.hasPassAccess(player, "autoCollect", true),
	}
	local paid: GamepassState = {
		extraSlots = Products.hasPaidPass(player, "extraSlots", true),
		vip = Products.hasPaidPass(player, "vip", true),
		autoCollect = Products.hasPaidPass(player, "autoCollect", true),
	}
	return access, paid
end

function Products.releasePlayer(userId: number)
	accessCache[userId] = nil
	ownedCache[userId] = nil
	Products._testPasses[userId] = nil
end

-- Gameplay benefit helpers --------------------------------------------------

function Products.extraDragonSlots(player: Player?): number
	if Products.hasPassAccess(player, "extraSlots") then
		return Config.EXTRA_SLOTS_BONUS or 2
	end
	return 0
end

function Products.isVip(player: Player?): boolean
	return Products.hasPassAccess(player, "vip")
end

function Products.incomeMultiplier(player: Player?): number
	if Products.hasPassAccess(player, "vip") then
		return Config.VIP_INCOME_MULTIPLIER or 2
	end
	return 1
end

function Products.hasAutoCollect(player: Player?): boolean
	return Products.hasPassAccess(player, "autoCollect")
end

return Products
