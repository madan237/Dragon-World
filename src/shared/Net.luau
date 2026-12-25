--!strict
-- Wire protocol between server and client. One RemoteEvent carries every
-- request; the server validates the sender, distance and rate before acting.
-- Server -> client messages use `kind` + payload tables.

local RunService = game:GetService("RunService")
local Remotes = require(script.Parent.Remotes)

local Net = {}

Net.REQUEST = "req"
Net.EVENT = "ev"

-- Client -> server request kinds
Net.REQ = {
	STEAL = "steal",
	PLACE_EGG = "placeEgg",
	HATCH = "hatch",
	WARM_EGG = "warmEgg",
	HATCH_SPEED = "hatchSpeed",
	SELL_EGG = "sellEgg",
	SELL_DRAGON = "sellDragon",
	EQUIP_TEAM = "equipTeam",
	DISPLAY_DRAGON = "displayDragon",
	TRAIN_START = "trainStart",
	TRAIN_STOP = "trainStop",
	BUY_TREADMILL = "buyTreadmill",
	CLAIM_KINGDOM = "claimKingdom",
	UPGRADE_KINGDOM = "upgradeKingdom",
	SHOP_BUY = "shopBuy",
	ENTER_ARENA = "enterArena",
	LEAVE_ARENA = "leaveArena",
	BATTLE_ABILITY = "battleAbility",
	CONQUEST_CHALLENGE = "conquestChallenge",
	CONQUEST_RESPOND = "conquestRespond",
	POWER_USE = "powerUse",
	ENTER_DIVINE = "enterDivine",
	RETURN_HUB = "returnHub",
	RENAME_KINGDOM = "renameKingdom",
	DISPLAY_TOGGLE = "displayToggle",
	SPRINT = "sprint",
	DROP_CARRIED = "dropCarried",
	PLACE_TRAP = "placeTrap",
	USE_INSTANT_HATCH_TOKEN = "useInstantHatchToken",
	SHOP_OPENED = "shopOpened",
	CHECK_GAMEPASSES = "checkGamepasses",
	CLAIM_PLAYTIME = "claimPlaytime",
	CLAIM_STREAK = "claimStreak",
	REBIRTH = "rebirth",
	SYNC_RETENTION = "syncRetention",
	SLOW_MODE = "slowMode",
	TELEPORT_REGION = "teleportRegion",
	TOGGLE_MOUNT = "toggleMount",
	DRAGON_STRIKE = "dragonStrike",
	ENTER_EGG_DUEL = "enterEggDuel",
}

-- Server -> client event kinds
Net.EV = {
	SNAPSHOT = "snap",
	TOAST = "toast",
	REWARD = "reward",
	EGG = "egg",
	DRAGON = "dragon",
	COINS = "coins",
	STATS = "stats",
	GUARDIAN = "guardian",
	CARGO = "cargo",
	WORLD_EGG = "worldEgg",
	KINGDOM = "kingdom",
	PLOT = "plot",
	BATTLE = "battle",
	BATTLE_END = "battleEnd",
	POWER = "power",
	DIVINE = "divine",
	CONQUEST = "conquest",
	HINT = "hint",
	FX = "fx",
	SERVER_LUCK = "serverLuck",
	GAMEPASSES = "gamepasses",
	MONETIZATION = "monetization",
	SERVER_EVENT = "serverEvent",
	RETENTION = "retention",
}

function Net.event(): RemoteEvent
	return Remotes.server()
end

function Net.clientEvent(): RemoteEvent
	return Remotes.client()
end

function Net.send(player: Player, kind: string, payload: any?)
	local ev = Net.event()
	ev:FireClient(player, kind, payload)
end

function Net.broadcast(kind: string, payload: any?)
	local ev = Net.event()
	ev:FireAllClients(kind, payload)
end

function Net.request(player: Player, kind: string, payload: any?)
	local body = { kind = kind, data = payload }
	if RunService:IsClient() then
		-- Client -> server: FireServer is the only legal direction here.
		Net.event():FireServer(Net.REQUEST, body)
	else
		Net.send(player, Net.REQUEST, body)
	end
end

return Net
