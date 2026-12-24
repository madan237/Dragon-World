--!strict
-- Global tuning. All server-authoritative values live here so balance changes
-- never require client edits.

local Config = {}

Config.PROJECT = "Dragon Kingdom"
Config.VERSION = "1.0.0"
Config.SAVE_VERSION = 1
Config.MAX_PLAYERS = 6
Config.SERVER_TICK = 0.1

-- World scale ---------------------------------------------------------------
Config.REGION_LENGTH = 2048
Config.REGION_WIDTH = 840
Config.REGION_COUNT = 15
Config.ROUTE_LENGTH = Config.REGION_LENGTH * Config.REGION_COUNT -- 30,750
Config.HUB_Z = 0                 -- wilderness gate
Config.HUB_LENGTH = 1200          -- hub extends from z=0 to z=-1200
Config.HUB_WIDTH = 760
Config.SAFE_LINE_OFFSET = 42      -- safe line sits this far inside each region; crossing it banks stolen eggs
-- Hub ground height is 12.0 (Terrain.generateHub + Hub GROUND); the spawn pad
-- top sits at 13.5, so teleporting a character to SPAWN + 4 studs (root 16,
-- feet 13) lands cleanly on the pad instead of inside the plaza slab.
Config.SPAWN = Vector3.new(0, 12, -48)      -- front boulevard between Plot 1, Plot 4, and Sanctuary_Gate
Config.SPAWN_LOOK = Vector3.new(0, 12, 2)
Config.WILDERNESS_GATE = Vector3.new(0, 8, 4)

-- Movement -----------------------------------------------------------------
Config.WALK_SPEED = 16
Config.SPRINT_SPEED = 27
Config.SPRINT_STAMINA_DRAIN = 12
Config.SPRINT_STAMINA_REGEN = 9
Config.DASH_DURATION = 1.5
Config.DASH_COOLDOWN = 6.0
Config.SPEED_PER_LEVEL = 0.11
Config.MAX_STAT_LEVEL = 100
Config.STAMINA_MAX = 100
Config.STAMINA_DRAIN = 9
Config.STAMINA_REGEN = 16
Config.STAMINA_SPRINT_MIN = 6
Config.JUMP_POWER = 50
Config.GALE_JUMP_POWER = 96

-- Egg carrying -------------------------------------------------------------
Config.CARRY_SPEED_FLOOR = 11
Config.CARRY_PENALTY_MIN = 0.08
Config.CARRY_PENALTY_MAX = 0.62
Config.CARRY_PENALTY_SIZE = 26 -- egg height that reaches the cap at 0 strength
Config.STRENGTH_PENALTY_RELIEF = 0.006 -- per strength level
-- Stealing stacks: each grab adds one more egg to the carried pile, and every
-- extra egg slows the runner a little more (rarity/size weight still applies).
Config.STOLEN_EGG_STACK_MAX = 3
Config.CARRY_STACK_SLOW = 0.07 -- extra slowdown per egg beyond the first

-- Bear traps (hotbar x3) ----------------------------------------------------
Config.BEAR_TRAP_COUNT = 3
Config.BEAR_TRAP_RADIUS = 10
Config.BEAR_TRAP_STUN = 4.5
Config.BEAR_TRAP_LIFETIME = 45
Config.BEAR_TRAP_ARM_SECONDS = 0.35
Config.BEAR_TRAP_COOLDOWN = 6
Config.BEAR_TRAP_RESTOCK = 20

-- Guardian pursuit ---------------------------------------------------------
Config.GUARDIAN_WAKE_DELAY = 1.35
Config.GUARDIAN_CHASE_DELAY = 0.35
Config.GUARDIAN_CATCH_RADIUS = 7
Config.GUARDIAN_TERRITORY = 250
Config.GUARDIAN_MAX_CHASE = 460
Config.GUARDIAN_BASE_SPEED = 15.5
Config.GUARDIAN_SPEED_JITTER = 4
Config.GUARDIAN_TICK = 0.1
Config.GUARDIAN_ACTIVE_RADIUS = 900
Config.GUARDIAN_VISUAL_RADIUS = 340

-- Nests / eggs -------------------------------------------------------------
Config.NEST_EGG_SLOTS = 3
Config.NEST_RESTOCK_SECONDS = 24
Config.EGG_MAX_INVENTORY = 16
Config.EGG_MAX_OFFLINE = 8 * 3600
Config.DROPPED_EGG_LIFETIME = 30
Config.DROPPED_EGG_PICKUP_RADIUS = 11
Config.STEAL_RADIUS = 14
Config.HATCH_BASE_SLOTS = 2
Config.HATCH_BOOST_COST_PER_SECOND = 0.6
Config.HATCH_BOOST_MIN = 8

-- Economy ------------------------------------------------------------------
Config.START_COINS = 250
Config.MAX_DRAGONS = 140
Config.INCOME_TICK = 10
Config.OFFLINE_INCOME_CAP = 8 * 3600
Config.KINGDOM_CLAIM_COST = 0 -- starter compound is free; expansions cost gold
Config.SELL_EGG_MULTIPLIER = 8
Config.SELL_DRAGON_MULTIPLIER = 30

-- Optional Robux monetization suite (transparent, never required for ordinary
-- progression). Every ID stays 0 (hidden in client UI) until a real asset is
-- created in a published experience; receipt handlers validate and grant by id.
Config.ROBUX_PRODUCTS = {
	treadmill = 0,
	starterPack = 0,
	instantHatch = 0,
	serverLuckBoost = 0,
}
Config.ROBUX_GAMEPASSES = {
	extraSlots = 0,
	vip = 0,
	autoCollect = 0,
}
Config.STARTER_PACK_WINDOW_SECONDS = 900 -- 15-minute new-player popup countdown
Config.STARTER_PACK_SPEED_DURATION = 900 -- 15-minute 2x speed boost
Config.STARTER_PACK_SPEED_MULTIPLIER = 2
Config.SERVER_LUCK_DURATION = 900 -- 15-minute global 2x Rare/Mythic egg luck
Config.SERVER_LUCK_MULTIPLIER = 2
Config.EXTRA_SLOTS_BONUS = 2 -- +2 dragon equip/pen/display slots
Config.VIP_INCOME_MULTIPLIER = 2 -- 2x passive coin income
Config.AUTO_COLLECT_MAGNET_RADIUS = 38 -- studs for dropped-egg magnet pickup
Config.COLLECTION_INCOME_BONUS = 0.006 -- per unique species, capped at 60%
Config.COLLECTION_INCOME_CAP = 0.6
Config.KINGDOM_INCOME_BONUS = 0.09   -- per kingdom tier
Config.MUTATION_CHANCE = 0.055
Config.MUTATION_MULTIPLIER = 2.1
Config.MUTATION_NAMES = { "Gilded", "Prismatic", "Ember-Kissed", "Moonlit", "Ancient", "Storm-Touched" }

-- Automated 15-minute server mutation events (3-minute rotating events) -----
Config.MUTATION_EVENT_INTERVAL = 900 -- 15 minutes between events
Config.MUTATION_EVENT_DURATION = 180 -- 3 minutes active duration
Config.MUTATION_EVENT_CHANCE = 0.45 -- boosted mutation chance for eggs spawned during an event
Config.MUTATION_TIERS = {
	Volcanic = {
		name = "Volcanic",
		multiplier = 2,
		colorHex = "#FF5A1F",
		outlineHex = "#FFAE42",
		particleHex = "#FF7A2E",
		label = "VOLCANIC 2x",
	},
	Frost = {
		name = "Frost",
		multiplier = 3,
		colorHex = "#5CE6FF",
		outlineHex = "#D8F8FF",
		particleHex = "#8CF0FF",
		label = "FROST 3x",
	},
	Void = {
		name = "Void",
		multiplier = 5,
		colorHex = "#9B4DFF",
		outlineHex = "#E4B8FF",
		particleHex = "#C17FFF",
		label = "VOID 5x",
	},
}
Config.MUTATION_EVENTS = {
	{
		id = "dragon_storm",
		name = "Dragon Storm",
		primaryMutation = "Volcanic",
		accentHex = "#FF6A2A",
		bannerText = "DRAGON STORM — Volcanic (2x), Frost (3x) & Void (5x) eggs surging!",
		lighting = {
			clock = 18.4,
			brightness = 1.65,
			ambient = "#8A4634",
			outdoor = "#B85C3A",
			fogColor = "#6E2E22",
			fogStart = 420,
			fogEnd = 2600,
			haze = 2.1,
			density = 0.34,
			bloom = 0.95,
			tint = "#FFD2B0",
		},
	},
	{
		id = "blood_moon",
		name = "Blood Moon",
		primaryMutation = "Void",
		accentHex = "#E03A5A",
		bannerText = "BLOOD MOON — Void (5x), Volcanic (2x) & Frost (3x) eggs rising!",
		lighting = {
			clock = 23.2,
			brightness = 1.25,
			ambient = "#5C1B2A",
			outdoor = "#7A2236",
			fogColor = "#3B0D18",
			fogStart = 360,
			fogEnd = 2200,
			haze = 2.3,
			density = 0.38,
			bloom = 1.05,
			tint = "#FFB3C1",
		},
	},
	{
		id = "frost_rift",
		name = "Frost Rift",
		primaryMutation = "Frost",
		accentHex = "#5CE6FF",
		bannerText = "FROST RIFT — Frost (3x), Volcanic (2x) & Void (5x) eggs crystallizing!",
		lighting = {
			clock = 6.3,
			brightness = 1.75,
			ambient = "#4A7FA8",
			outdoor = "#78B8E0",
			fogColor = "#9BD8F5",
			fogStart = 450,
			fogEnd = 2800,
			haze = 1.85,
			density = 0.3,
			bloom = 0.9,
			tint = "#D6F4FF",
		},
	},
}

-- First-60s onboarding & Retention / Progression (Sprint 3) ----------------
Config.FIRST_HATCH_SECONDS = 5
Config.PLAYTIME_REWARDS = {
	{ id = "pt_5m", minutes = 5, seconds = 300, label = "5 Min", rewardText = "+400 Gold", coins = 400 },
	{ id = "pt_15m", minutes = 15, seconds = 900, label = "15 Min", rewardText = "+1,200 Gold · 2x Speed (5m)", coins = 1200, speedBoostSeconds = 300 },
	{ id = "pt_30m", minutes = 30, seconds = 1800, label = "30 Min", rewardText = "+3,000 Gold · 2x Speed (10m)", coins = 3000, speedBoostSeconds = 600 },
	{ id = "pt_60m", minutes = 60, seconds = 3600, label = "60 Min", rewardText = "+6,500 Gold · 1 Instant Hatch Token", coins = 6500, instantHatchTokens = 1 },
}
Config.STREAK_REWARDS = {
	{ day = 1, label = "Day 1", rewardText = "+350 Gold", coins = 350 },
	{ day = 2, label = "Day 2", rewardText = "+750 Gold", coins = 750 },
	{ day = 3, label = "Day 3", rewardText = "+1,500 Gold · 2x Speed (5m)", coins = 1500, speedBoostSeconds = 300 },
	{ day = 4, label = "Day 4", rewardText = "+2,500 Gold", coins = 2500 },
	{ day = 5, label = "Day 5", rewardText = "+4,000 Gold · 1 Hatch Token", coins = 4000, instantHatchTokens = 1 },
	{ day = 6, label = "Day 6", rewardText = "+6,000 Gold · 2x Speed (10m)", coins = 6000, speedBoostSeconds = 600 },
	{ day = 7, label = "Day 7", rewardText = "Rare Dragon + 8,000 Gold", coins = 8000, guaranteedRareDragon = true },
}
Config.FRIEND_INCOME_BONUS = 0.10 -- +10% passive income per Roblox friend in server
Config.FRIEND_INCOME_CAP = 0.50
Config.INDEX_SPEED_PER_SET = 0.10 -- +10% walkspeed per completed speed family set
Config.INDEX_SPEED_CAP = 0.50
Config.INDEX_LUCK_PER_SET = 0.15 -- +15% egg luck per completed luck family set
Config.INDEX_LUCK_CAP = 0.75
Config.REBIRTH_BASE_COINS = 25000
Config.REBIRTH_COST_SCALE = 2.2
Config.REBIRTH_MIN_KINGDOM_TIER = 2
Config.REBIRTH_INCOME_PER_COUNT = 0.50 -- +50% permanent stacking income per rebirth
Config.REBIRTH_RANKS = {
	{ min = 1, title = "Dragon Lord", colorHex = "#6CE5FF" },
	{ min = 3, title = "Sky Sovereign", colorHex = "#C285FF" },
	{ min = 5, title = "Mythic Emperor", colorHex = "#FF9E44" },
	{ min = 10, title = "Eternal Ascendant", colorHex = "#FFE159" },
}

-- Training -----------------------------------------------------------------
Config.TRAIN_POINTS_PER_LEVEL = 45
Config.TRAIN_BASE_RATE = 9.0
Config.TRAIN_RATE_PER_TIER = 4.5
Config.TRAIN_INTERACT_RADIUS = 18
Config.TREADMILL_TIERS = 8
Config.TREADMILL_COSTS = { 0, 300, 750, 1800, 4200, 9500, 21000, 46000 }
Config.TREADMILL_INCOME_BONUS = 0.02

-- Kingdoms -----------------------------------------------------------------
Config.KINGDOM_TIERS = 5
Config.KINGDOM_COSTS = { 0, 1600, 4200, 9800, 23000, 52000 }
Config.KINGDOM_BONUSES = { 0, 0.1, 0.22, 0.36, 0.55, 0.8 }
Config.KINGDOM_PLOTS = {
	{ id = 1, side = "West", center = Vector3.new(-160, 0, -144), facing = Vector3.new(1, 0, 0) },
	{ id = 2, side = "West", center = Vector3.new(-310, 0, -460), facing = Vector3.new(1, 0, 0) },
	{ id = 3, side = "West", center = Vector3.new(-310, 0, -750), facing = Vector3.new(1, 0, 0) },
	{ id = 4, side = "East", center = Vector3.new(160, 0, -144), facing = Vector3.new(-1, 0, 0) },
	{ id = 5, side = "East", center = Vector3.new(310, 0, -460), facing = Vector3.new(-1, 0, 0) },
	{ id = 6, side = "East", center = Vector3.new(310, 0, -750), facing = Vector3.new(-1, 0, 0) },
}
Config.PLOT_SIZE = Vector3.new(250, 8, 270)
-- Every kingdom plot (claimed or not) has a fenced wooden egg pen in its
-- front corner. x is measured toward the road (multiplied by the plot's
-- toward-road sign), z is the plot's forward/south offset; halfX/halfZ are
-- the interior bounds used to validate placing and hatching.
Config.EGG_PEN = { x = -70, z = 84, halfX = 22, halfZ = 17, slots = 8 }

-- Combat -------------------------------------------------------------------
Config.TEAM_SIZE = 3
Config.BATTLE_TICK = 0.85
Config.BATTLE_MAX_SECONDS = 75
Config.PRACTICE_REWARD = 180
Config.PVP_REWARD = 420
Config.COLOSSEUM_PORTAL = Vector3.new(128, 0, -300)
Config.ARENA_CENTER = Vector3.new(-1750, 24, -620)
Config.ARENA_RETURN = Vector3.new(0, 6, -220)
Config.CONQUEST_REWARD_WIN = 600
Config.CONQUEST_REWARD_LOSS = 180
Config.CONQUEST_TROPHY_WIN = 34
Config.CONQUEST_TROPHY_LOSS = 9
Config.CONQUEST_TIMEOUT = 30
Config.CONQUEST_COOLDOWN = 90

-- Powers -------------------------------------------------------------------
Config.POWER_COOLDOWN_DEFAULT = 35
Config.POWER_UNLOCK_DRAGONS = 3

-- Divine realm (rare secret event window; never shown during ordinary play) -
Config.DIVINE_INTERVAL = 2400
Config.DIVINE_FIRST_DELAY = 1800
Config.DIVINE_DURATION = 300
Config.DIVINE_EGG_COUNT = 3
Config.DIVINE_REALM_CENTER = Vector3.new(0, 900, 36000)
Config.DIVINE_GUARDIAN_SPEED = 27
Config.DIVINE_GUARDIAN_TERRITORY = 190
Config.DIVINE_MIN_DRAGONS = 6
Config.DIVINE_HINT_RADIUS = 240

-- Persistence --------------------------------------------------------------
Config.DATASTORE_NAME = "DragonKingdom_Profiles_v1"
Config.SESSION_LOCK_SECONDS = 90
Config.AUTOSAVE_SECONDS = 75

-- UI -----------------------------------------------------------------------
Config.UI_MAX_SCALE = 1.0
Config.INTERACT_ICON = "✦"
Config.SHOW_DEV_BADGES = false

-- Original UI icons uploaded to Roblox (assets/icons).
Config.ICONS = {
	castle = "rbxassetid://86926402095538",
	check = "rbxassetid://77110680565693",
	close = "rbxassetid://78529468686736",
	coin = "rbxassetid://76954738115939",
	colosseum = "rbxassetid://106021295352402",
	cosmos = "rbxassetid://89737444068243",
	crown = "rbxassetid://71970124861308",
	crystal = "rbxassetid://76907563246030",
	dragon = "rbxassetid://126388943615922",
	egg = "rbxassetid://81066789021186",
	essence = "rbxassetid://82838619862099",
	fire = "rbxassetid://84808549611084",
	habitat = "rbxassetid://112042484198603",
	hatchery = "rbxassetid://89928331478146",
	ice = "rbxassetid://94128439117534",
	light = "rbxassetid://120259566325387",
	lock = "rbxassetid://116751254962601",
	map = "rbxassetid://121479575361309",
	music = "rbxassetid://83898051154030",
	nature = "rbxassetid://122854787294055",
	settings = "rbxassetid://132533333123301",
	shadow = "rbxassetid://135182036026457",
	shard = "rbxassetid://82355633376783",
	shield = "rbxassetid://140651053616265",
	shop = "rbxassetid://80310090957802",
	sound = "rbxassetid://88390675897714",
	speed = "rbxassetid://73108702574624",
	star = "rbxassetid://124091674118872",
	storm = "rbxassetid://122826603922824",
	strength = "rbxassetid://110735668944537",
	sword = "rbxassetid://96444262293345",
	treadmill = "rbxassetid://91954997292161",
	trophy = "rbxassetid://123933800443996",
	venom = "rbxassetid://80002109362814",
	water = "rbxassetid://109541670172969",
}

-- Sound is data, not config: every role and its Studio-verified takes live in
-- ReplicatedStorage.Shared.SoundBank / SoundMix (generated by the roblox-sfx
-- skill from free Creator Store audio). Play by role through src/client/Sfx.
-- No victory jingle plays when an egg hatches; the hatch cinematic uses
-- egg_wobble / egg_crack / power / egg_shatter / egg_hatch / dragon_chirp.

-- Client VFX timings --------------------------------------------------------
-- Tunable values for the egg-hatch cinematic and treadmill visuals. The
-- server never runs these; they only shape what each player sees.
Config.VFX = {
	HATCH_SHAKE_SECONDS = 2.0,   -- phase 1: egg rattles in place
	HATCH_LIFT_SECONDS = 1.5,    -- phase 2: lift + spin + scale
	HATCH_CHARGE_SECONDS = 1.0,  -- phase 3: neon flash + particles
	HATCH_LIFT_STUDS = 5,        -- how high the egg floats
	HATCH_FLASH_STUDS = 8,       -- charge sphere max diameter
	HATCH_CAMERA_SHAKE = 1.5,    -- seconds of camera shake at shatter
	HATCH_GLOW_SECONDS = 3.0,    -- bloom/saturation restore delay
	HATCH_REVEAL_SECONDS = 6.0,  -- newborn dragon stays highlighted this long
	HATCH_PILLARS = 6,           -- energy pillars at shatter
	HATCH_RINGS = 3,             -- shockwave rings at shatter
	HATCH_BEAMS = 3,             -- lightning beams at shatter
	FX_CULL_DISTANCE = 420,      -- broadcast world FX beyond this distance are skipped
	FX_SLASH_SEGMENTS = 10,      -- parts per crescent slash arc
	FX_SPEEDLINE_COUNT = 20,     -- radial manga speed lines per burst
	FX_SPEEDLINE_SECONDS = 0.5,  -- speed-line burst duration
	FX_ARENA_BIG_EVERY = 4,      -- every Nth Colosseum exchange is a finisher beat
	FX_ARENA_LUNGE_STUDS = 9,     -- how far the attacker dragon lunges
	TREADMILL_LINES = 14,        -- speed-line frames on screen
	TREADMILL_LINE_SPEED = 900,  -- px/sec at base treadmill speed
}

return Config
