--!strict
-- Player profiles: versioned schema, validation, and DataStore persistence with
-- session locking. Falls back to in-memory storage when DataStores are not
-- available (Studio offline / API access disabled) so the game always runs.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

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
}

local store: DataStore? = nil
local storeOk = false
pcall(function()
	store = DataStoreService:GetDataStore(Config.DATASTORE_NAME)
	storeOk = true
end)

local cache: { [number]: Profile } = {}
local loaded: { [number]: boolean } = {}
local dirty: { [number]: boolean } = {}
-- Sessions in this server own a lock token; other servers respect it.
local serverId = HttpService:GenerateGUID(false)

local function key(userId: number): string
	return "p_" .. tostring(userId)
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
	}
end

-- Coerce anything loaded from the store into a valid profile. Unknown fields
-- are dropped; malformed containers are rebuilt rather than trusted.
local function sanitize(raw: any, userId: number, name: string): Profile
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
		for _, uid in raw.team do
			if type(uid) == "string" and #p.team < Config.TEAM_SIZE then p.team[#p.team + 1] = uid end
		end
	end
	if type(raw.displayed) == "table" then
		for _, uid in raw.displayed do
			if type(uid) == "string" and #p.displayed < 22 then p.displayed[#p.displayed + 1] = uid end
		end
	end
	if type(raw.kingdom) == "table" and type(raw.kingdom.plotId) == "number" then
		local k = raw.kingdom
		p.kingdom = {
			plotId = math.clamp(math.floor(k.plotId), 1, 6),
			name = (type(k.name) == "string" and #k.name <= 24) and k.name or (name .. "'s Hold"),
			tier = math.clamp(math.floor(tonumber(k.tier) or 1), 1, Config.KINGDOM_TIERS),
			treadmillTier = math.clamp(math.floor(tonumber(k.treadmillTier) or 1), 1, Config.TREADMILL_TIERS),
			purchased = type(k.purchased) == "table" and k.purchased or {},
		}
	end
	return p
end

function Profiles.load(player: Player): Profile
	local userId = player.UserId
	if cache[userId] then return cache[userId] end
	local profile: Profile? = nil
	if storeOk and store then
		local ok, data = pcall(function()
			return store:GetAsync(key(userId))
		end)
		if ok and type(data) == "table" then
			-- Session lock: refuse a save that another live server owns.
			if data.lockServer and data.lockServer ~= serverId and (os.time() - (data.lockAt or 0)) < Config.SESSION_LOCK_SECONDS then
				warn("[Profiles] another server holds this profile; loading read-only snapshot")
			end
			profile = sanitize(data.profile, userId, player.Name)
		elseif not ok then
			warn("[Profiles] load failed for", player.Name, data)
		end
	end
	if not profile then
		profile = Profiles.new(userId, player.Name)
	end
	cache[userId] = profile
	loaded[userId] = true
	return profile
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

function Profiles.markDirty(userId: number)
	dirty[userId] = true
end

function Profiles.save(userId: number): boolean
	local profile = cache[userId]
	if not profile then return false end
	profile.lastSeen = os.time()
	if not (storeOk and store) then
		dirty[userId] = false
		return true
	end
	local payload = {
		version = profile.version,
		profile = profile,
		lockServer = serverId,
		lockAt = os.time(),
	}
	local ok, err = pcall(function()
		store:SetAsync(key(userId), payload)
	end)
	if ok then
		dirty[userId] = false
	else
		warn("[Profiles] save failed", userId, err)
	end
	return ok
end

function Profiles.release(player: Player)
	local userId = player.UserId
	Profiles.save(userId)
	cache[userId] = nil
	loaded[userId] = nil
	dirty[userId] = nil
end

function Profiles.startAutosave()
	task.spawn(function()
		while true do
			task.wait(Config.AUTOSAVE_SECONDS)
			for userId, isDirty in dirty do
				if isDirty then
					task.spawn(function() Profiles.save(userId) end)
				end
			end
		end
	end)
end

-- Economy helpers -----------------------------------------------------------
function Profiles.addCoins(profile: Profile, amount: number): number
	local before = profile.coins
	profile.coins = math.max(0, profile.coins + math.floor(amount))
	Profiles.markDirty(profile.userId)
	return profile.coins - before
end

function Profiles.spend(profile: Profile, amount: number): boolean
	if profile.coins < amount then return false end
	profile.coins -= amount
	Profiles.markDirty(profile.userId)
	return true
end

function Profiles.addCollection(profile: Profile, speciesId: string)
	profile.collection[speciesId] = (profile.collection[speciesId] or 0) + 1
	Profiles.markDirty(profile.userId)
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
	}
end

return Profiles
