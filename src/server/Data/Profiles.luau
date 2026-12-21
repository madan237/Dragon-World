--!strict
-- Player profiles: versioned schema, validation and DataStore persistence.
--
-- Persistence is provided by MAD STUDIO's ProfileStore (Apache-2.0, installed
-- through Wally into ServerPackages/):
--   * session locking across servers (prevents duping / concurrent saves)
--   * retries and backoff on DataStore errors, periodic auto-save
--   * automatic in-memory Mock mode when Roblox API access is unavailable
--     (local unpublished Studio place), so the game still runs offline.
--
-- Whatever ProfileStore returns is normalised through `sanitize` before the
-- rest of the server ever sees it. Every mutation still goes through the same
-- `Profile` table API used by the gameplay modules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Config = require(ReplicatedStorage.Shared.Config)

local Profiles = {}

export type Kingdom = {
	plotId: number,
	name: string,
	tier: number,
	treadmillTier: number,
	purchased: { [string]: boolean },
}

export type Profile = {
	version: number,
	userId: number,
	name: string,
	coins: number,
	speedLevel: number,
	strengthLevel: number,
	speedPoints: number,
	strengthPoints: number,
	eggs: { any },
	dragons: { any },
	collection: { [string]: number },
	team: { string },
	displayed: { string },
	kingdom: Kingdom?,
	trophies: number,
	conquestWins: number,
	conquestLosses: number,
	divineHatches: number,
	stats: { steals: number, hatches: number, escapes: number, catches: number },
	lastSeen: number,
	createdAt: number,
	playtime: number,
	incomeCarry: number?,
	processedReceipts: { [string]: boolean },
	starterPackClaimed: boolean,
	instantHatchTokens: number,
	speedBoostUntil: number,
	onboarding: { [string]: boolean },
	streak: { count: number, lastClaimDay: number },
	dragonIndex: { species: { [string]: boolean }, mutations: { [string]: { [string]: boolean } } },
	rebirths: number,
}

local cache: { [number]: Profile } = {}
-- ProfileStore session objects (Profile) keyed by userId. Absent in the
-- pure-Lua fallback when ProfileStore itself could not be loaded.
local sessions: { [number]: any } = {}

local function key(userId: number): string
	return tostring(userId)
end

function Profiles.new(userId: number, name: string): Profile
	return {
		version = Config.SAVE_VERSION,
		userId = userId,
		name = name,
		coins = Config.START_COINS,
		speedLevel = 0,
		strengthLevel = 0,
		speedPoints = 0,
		strengthPoints = 0,
		eggs = {},
		dragons = {},
		collection = {},
		team = {},
		displayed = {},
		kingdom = nil,
		trophies = 0,
		conquestWins = 0,
		conquestLosses = 0,
		divineHatches = 0,
		stats = { steals = 0, hatches = 0, escapes = 0, catches = 0 },
		lastSeen = os.time(),
		createdAt = os.time(),
		playtime = 0,
		incomeCarry = 0,
		processedReceipts = {},
		starterPackClaimed = false,
		instantHatchTokens = 0,
		speedBoostUntil = 0,
		onboarding = {},
		streak = { count = 0, lastClaimDay = 0 },
		dragonIndex = { species = {}, mutations = {} },
		rebirths = 0,
	}
end

-- Coerce anything loaded from the store into a valid profile. Unknown fields
-- are dropped; malformed containers are rebuilt rather than trusted. Exported
-- so Studio audits can exercise migration/hardening without real DataStores.
function Profiles.sanitize(raw: any, userId: number, name: string): Profile
	local p = Profiles.new(userId, name)
	if type(raw) ~= "table" then return p end
	p.version = Config.SAVE_VERSION
	p.coins = math.max(0, math.floor(tonumber(raw.coins) or p.coins))
	p.speedLevel = math.clamp(math.floor(tonumber(raw.speedLevel) or 0), 0, Config.MAX_STAT_LEVEL)
	p.strengthLevel = math.clamp(math.floor(tonumber(raw.strengthLevel) or 0), 0, Config.MAX_STAT_LEVEL)
	p.speedPoints = math.max(0, tonumber(raw.speedPoints) or 0)
	p.strengthPoints = math.max(0, tonumber(raw.strengthPoints) or 0)
	p.trophies = math.max(0, math.floor(tonumber(raw.trophies) or 0))
	p.conquestWins = math.max(0, math.floor(tonumber(raw.conquestWins) or 0))
	p.conquestLosses = math.max(0, math.floor(tonumber(raw.conquestLosses) or 0))
	p.divineHatches = math.max(0, math.floor(tonumber(raw.divineHatches) or 0))
	p.lastSeen = tonumber(raw.lastSeen) or os.time()
	p.createdAt = tonumber(raw.createdAt) or os.time()
	p.playtime = math.max(0, tonumber(raw.playtime) or 0)
	if type(raw.stats) == "table" then
		for k, v in raw.stats do
			if type(p.stats[k]) == "number" then p.stats[k] = math.max(0, math.floor(tonumber(v) or 0)) end
		end
	end
	-- Eggs and dragons are validated structurally; species ids are checked by
	-- the inventory module at load time. Duplicate uids are dropped so a uid
	-- always identifies exactly one item.
	if type(raw.eggs) == "table" then
		local seen = {}
		for _, egg in raw.eggs do
			if type(egg) == "table" and type(egg.uid) == "string" and type(egg.speciesId) == "string" and not seen[egg.uid] then
				if #p.eggs < Config.EGG_MAX_INVENTORY * 3 then
					seen[egg.uid] = true
					p.eggs[#p.eggs + 1] = egg
				end
			end
		end
	end
	if type(raw.dragons) == "table" then
		local seen = {}
		for _, d in raw.dragons do
			if type(d) == "table" and type(d.uid) == "string" and type(d.speciesId) == "string" and not seen[d.uid] then
				if #p.dragons < Config.MAX_DRAGONS then
					seen[d.uid] = true
					p.dragons[#p.dragons + 1] = d
				end
			end
		end
	end
	if type(raw.collection) == "table" then
		for k, v in raw.collection do
			if type(k) == "string" and type(v) == "number" then p.collection[k] = math.max(1, math.floor(v)) end
		end
	end
	if type(raw.team) == "table" then
		local maxTeam = Config.TEAM_SIZE + (Config.EXTRA_SLOTS_BONUS or 0)
		for _, uid in raw.team do
			if type(uid) == "string" and #p.team < maxTeam then p.team[#p.team + 1] = uid end
		end
	end
	if type(raw.displayed) == "table" then
		for _, uid in raw.displayed do
			if type(uid) == "string" and #p.displayed < 34 then p.displayed[#p.displayed + 1] = uid end
		end
	end
	if type(raw.kingdom) == "table" and type(raw.kingdom.plotId) == "number" then
		local k = raw.kingdom
		local bought = {}
		if type(k.purchased) == "table" then
			for itemId, owned in k.purchased do
				if type(itemId) == "string" and owned == true then bought[itemId] = true end
			end
		end
		p.kingdom = {
			plotId = math.clamp(math.floor(k.plotId), 1, 6),
			name = (type(k.name) == "string" and #k.name <= 24 and #k.name > 0) and k.name or (name .. "'s Hold"),
			tier = math.clamp(math.floor(tonumber(k.tier) or 1), 1, Config.KINGDOM_TIERS),
			treadmillTier = math.clamp(math.floor(tonumber(k.treadmillTier) or 1), 1, Config.TREADMILL_TIERS),
			purchased = bought,
		}
	end
	if type(raw.processedReceipts) == "table" then
		local n = 0
		for id, done in raw.processedReceipts do
			if type(id) == "string" and #id > 0 and #id <= 128 and done == true and n < 500 then
				p.processedReceipts[id] = true
				n += 1
			end
		end
	end
	p.starterPackClaimed = raw.starterPackClaimed == true
	p.instantHatchTokens = math.max(0, math.floor(tonumber(raw.instantHatchTokens) or 0))
	p.speedBoostUntil = math.max(0, tonumber(raw.speedBoostUntil) or 0)
	if type(raw.onboarding) == "table" then
		for stepName, done in raw.onboarding do
			if type(stepName) == "string" and #stepName <= 48 and done == true then
				p.onboarding[stepName] = true
			end
		end
	end
	if type(raw.streak) == "table" then
		p.streak.count = math.clamp(math.floor(tonumber(raw.streak.count) or 0), 0, 7)
		p.streak.lastClaimDay = math.max(0, math.floor(tonumber(raw.streak.lastClaimDay) or 0))
	end
	if type(raw.dragonIndex) == "table" then
		if type(raw.dragonIndex.species) == "table" then
			for spId, discovered in raw.dragonIndex.species do
				if type(spId) == "string" and #spId <= 64 and discovered == true then
					p.dragonIndex.species[spId] = true
				end
			end
		end
		if type(raw.dragonIndex.mutations) == "table" then
			for spId, mutMap in raw.dragonIndex.mutations do
				if type(spId) == "string" and #spId <= 64 and type(mutMap) == "table" then
					local cleanMap: { [string]: boolean } = {}
					local hasAny = false
					for mutName, owned in mutMap do
						if (mutName == "Volcanic" or mutName == "Frost" or mutName == "Void") and owned == true then
							cleanMap[mutName] = true
							hasAny = true
						end
					end
					if hasAny then
						p.dragonIndex.mutations[spId] = cleanMap
					end
				end
			end
		end
	end
	-- Backfill Dragon Index from existing collection and owned dragons.
	for spId in p.collection do
		p.dragonIndex.species[spId] = true
	end
	for _, d in p.dragons do
		if type(d.speciesId) == "string" then
			p.dragonIndex.species[d.speciesId] = true
			if d.mutation == "Volcanic" or d.mutation == "Frost" or d.mutation == "Void" then
				local m = p.dragonIndex.mutations[d.speciesId]
				if not m then
					m = {}
					p.dragonIndex.mutations[d.speciesId] = m
				end
				m[d.mutation] = true
			end
		end
	end
	p.rebirths = math.max(0, math.floor(tonumber(raw.rebirths) or 0))
	return p
end

-- Load ProfileStore from the Wally server packages. If the package is missing
-- the module still works with a pure in-memory store.
local ProfileStoreModule: any = nil
do
	local ok, mod = pcall(function()
		return require(ServerScriptService.ServerPackages.ProfileStore)
	end)
	if ok and type(mod) == "table" then
		ProfileStoreModule = mod
		ProfileStoreModule.OnError:Connect(function(message: string, storeName: string, profileKey: string)
			warn("[Profiles] ProfileStore error", storeName, profileKey, message)
		end)
		ProfileStoreModule.OnOverwrite:Connect(function(storeName: string, profileKey: string)
			warn("[Profiles] ProfileStore overwrite", storeName, profileKey)
		end)
	else
		warn("[Profiles] ProfileStore not available; running in-memory only", mod)
	end
end

local store: any = nil
if ProfileStoreModule then
	local ok, created = pcall(function()
		return ProfileStoreModule.New(Config.DATASTORE_NAME, Profiles.new(0, "Player"))
	end)
	if ok then
		store = created
	else
		warn("[Profiles] ProfileStore.New failed; running in-memory only", created)
	end
end

function Profiles.load(player: Player): Profile
	local userId = player.UserId
	local existing = cache[userId]
	if existing then return existing end

	local profile: Profile? = nil
	if store then
		local ok, session = pcall(function()
			return store:StartSessionAsync(key(userId), {
				Cancel = function()
					return player.Parent == nil or not player:IsDescendantOf(Players)
				end,
			})
		end)
		if ok and session ~= nil then
			pcall(function()
				session:AddUserId(userId)
			end)
			-- Normalise what came back from the store and make that cleaned
			-- table the live Profile.Data reference so every mutation made by
			-- gameplay code is what ProfileStore auto-saves.
			local cleaned = Profiles.sanitize(session.Data, userId, player.Name)
			session.Data = cleaned
			sessions[userId] = session
			cache[userId] = cleaned
			profile = cleaned
		elseif not ok then
			warn("[Profiles] session start failed for", player.Name, session)
		elseif player.Parent ~= nil and player:IsDescendantOf(Players) then
			-- StartSessionAsync returned nil while the player is still here:
			-- the session is held by another server or the store is down.
			warn("[Profiles] could not start a save session for", player.Name)
			pcall(function()
				player:Kick("Your save is busy on another server. Please rejoin in a moment.")
			end)
		end
	end

	if not profile then
		-- Fallback (package missing, or the player left while loading): an
		-- uncached profile is returned so callers still get a valid table.
		profile = Profiles.new(userId, player.Name)
		if player.Parent ~= nil then
			cache[userId] = profile
		end
	end
	return profile :: Profile
end

function Profiles.get(player: Player): Profile?
	return cache[player.UserId]
end

function Profiles.byUserId(userId: number): Profile?
	return cache[userId]
end

function Profiles.all(): () -> (number?, Profile?)
	return next, cache, nil
end

-- Kept for existing call sites. ProfileStore tracks changes to Profile.Data
-- automatically and saves on its own schedule and on session end.
function Profiles.markDirty(_userId: number) end

function Profiles.save(userId: number): boolean
	local profile = cache[userId]
	if not profile then return false end
	profile.lastSeen = os.time()
	local session = sessions[userId]
	if not session then return true end
	local ok, err = pcall(function()
		if session:IsActive() then
			session:Save()
		end
	end)
	if not ok then
		warn("[Profiles] save failed", userId, err)
	end
	return ok
end

function Profiles.release(player: Player)
	local userId = player.UserId
	local profile = cache[userId]
	if profile then profile.lastSeen = os.time() end
	local session = sessions[userId]
	sessions[userId] = nil
	cache[userId] = nil
	if session then
		local ok, err = pcall(function()
			session:EndSession()
		end)
		if not ok then
			warn("[Profiles] release failed", userId, err)
		end
	end
end

function Profiles.startAutosave()
	-- ProfileStore runs its own auto-save loop and registers BindToClose to
	-- flush every active profile on shutdown; nothing to start here.
	if ProfileStoreModule then
		local state = tostring(ProfileStoreModule.DataStoreState)
		if state == "Access" then
			print("[Profiles] ProfileStore active (DataStore access enabled)")
		elseif state == "NotReady" then
			print("[Profiles] ProfileStore starting (will report DataStore state)")
		else
			print("[Profiles] ProfileStore in mock mode (" .. state .. "): saves are in-memory only")
		end
	end
end

-- Economy helpers -----------------------------------------------------------
function Profiles.addCoins(profile: Profile, amount: number): number
	local before = profile.coins
	profile.coins = math.max(0, profile.coins + math.floor(amount))
	return profile.coins - before
end

function Profiles.spend(profile: Profile, amount: number): boolean
	if profile.coins < amount then return false end
	profile.coins -= amount
	return true
end

function Profiles.addCollection(profile: Profile, speciesId: string)
	profile.collection[speciesId] = (profile.collection[speciesId] or 0) + 1
end

function Profiles.collectionCount(profile: Profile): number
	local n = 0
	for _ in profile.collection do n += 1 end
	return n
end

function Profiles.summary(profile: Profile)
	return {
		userId = profile.userId,
		name = profile.name,
		coins = profile.coins,
		speedLevel = profile.speedLevel,
		strengthLevel = profile.strengthLevel,
		speedPoints = profile.speedPoints,
		strengthPoints = profile.strengthPoints,
		trophies = profile.trophies,
		conquestWins = profile.conquestWins,
		conquestLosses = profile.conquestLosses,
		eggCount = #profile.eggs,
		dragonCount = #profile.dragons,
		collection = Profiles.collectionCount(profile),
		team = profile.team,
		displayed = profile.displayed,
		kingdom = profile.kingdom,
		divineHatches = profile.divineHatches,
		stats = profile.stats,
		createdAt = profile.createdAt,
		starterPackClaimed = profile.starterPackClaimed == true,
		starterPackRemaining = math.max(0, (tonumber(profile.createdAt) or os.time()) + (Config.STARTER_PACK_WINDOW_SECONDS or 900) - os.time()),
		instantHatchTokens = math.max(0, math.floor(tonumber(profile.instantHatchTokens) or 0)),
		speedBoostUntil = tonumber(profile.speedBoostUntil) or 0,
		speedBoostRemaining = math.max(0, (tonumber(profile.speedBoostUntil) or 0) - os.time()),
		rebirths = math.max(0, math.floor(tonumber(profile.rebirths) or 0)),
		onboarding = profile.onboarding or {},
	}
end

return Profiles
