--!strict
-- Automated 15-minute server mutation events.
-- Runs a server-authoritative countdown timer synced to all clients and
-- triggers a 3-minute rotating event (Dragon Storm -> Blood Moon -> Frost Rift)
-- with a global announcement banner, atmosphere/lighting shift, and boosted
-- visual mutation odds (Volcanic 2x, Frost 3x, Void 5x) on newly spawned eggs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Eggs = require(Shared.Eggs)
local Net = require(Shared.Net)

local AtmosphereService = require(script.Parent.Parent.World.Atmosphere)

local Events = {}

export type EventDef = {
	id: string,
	name: string,
	primaryMutation: string,
	accentHex: string,
	bannerText: string,
	lighting: { [string]: any },
}

export type EventPayload = {
	active: boolean,
	eventId: string?,
	eventName: string?,
	primaryMutation: string?,
	accentHex: string?,
	bannerText: string?,
	remaining: number,
	nextEventIn: number,
	nextEventName: string,
	announced: boolean,
}

Events.active = false
Events.currentEvent = nil :: EventDef?
Events.rotationIndex = 0
Events.nextEventAt = 0
Events.endsAt = 0
Events.lastBroadcastAt = 0

local RESYNC_INTERVAL = 30

local function eventList(): { EventDef }
	return Config.MUTATION_EVENTS :: { EventDef }
end

local function nextRotationIndex(): number
	local list = eventList()
	if #list == 0 then return 1 end
	return (Events.rotationIndex % #list) + 1
end

local function nextEventDef(): EventDef?
	local list = eventList()
	if #list == 0 then return nil end
	return list[nextRotationIndex()]
end

function Events.isActive(nowTime: number?): boolean
	local now = nowTime or os.time()
	return Events.active and Events.currentEvent ~= nil and now < Events.endsAt
end

function Events.currentLighting(nowTime: number?): any?
	if not Events.isActive(nowTime) then return nil end
	local ev = Events.currentEvent
	return ev and ev.lighting or nil
end

function Events.payload(nowTime: number?, announced: boolean?): EventPayload
	local now = nowTime or os.time()
	local upcoming = nextEventDef()
	local upcomingName = upcoming and upcoming.name or "Dragon Storm"
	if Events.isActive(now) and Events.currentEvent then
		local ev = Events.currentEvent
		local remaining = math.max(0, Events.endsAt - now)
		return {
			active = true,
			eventId = ev.id,
			eventName = ev.name,
			primaryMutation = ev.primaryMutation,
			accentHex = ev.accentHex,
			bannerText = ev.bannerText,
			remaining = remaining,
			nextEventIn = remaining + (Config.MUTATION_EVENT_INTERVAL or 900),
			nextEventName = upcomingName,
			announced = announced == true,
		}
	end
	local waitLeft = math.max(0, Events.nextEventAt - now)
	return {
		active = false,
		eventId = nil,
		eventName = nil,
		primaryMutation = nil,
		accentHex = upcoming and upcoming.accentHex or "#5CE6FF",
		bannerText = nil,
		remaining = 0,
		nextEventIn = waitLeft,
		nextEventName = upcomingName,
		announced = false,
	}
end

function Events.syncPlayer(player: Player, nowTime: number?)
	Net.send(player, Net.EV.SERVER_EVENT, Events.payload(nowTime, false))
end

function Events.broadcast(nowTime: number?, announced: boolean?)
	local now = nowTime or os.time()
	Events.lastBroadcastAt = now
	Net.broadcast(Net.EV.SERVER_EVENT, Events.payload(now, announced))
end

function Events.rollEggMutation(rand: (() -> number)?, nowTime: number?): string?
	local rng = rand or function()
		return math.random()
	end
	if Events.isActive(nowTime) and Events.currentEvent then
		return Eggs.rollMutation(rng, {
			chance = Config.MUTATION_EVENT_CHANCE or 0.45,
			primaryMutation = Events.currentEvent.primaryMutation,
		})
	end
	return Eggs.rollMutation(rng, nil)
end

function Events.trigger(explicitIndex: number?, nowTime: number?): EventDef?
	local list = eventList()
	if #list == 0 then return nil end
	local now = nowTime or os.time()
	local idx = explicitIndex
	if type(idx) ~= "number" or idx < 1 or idx > #list then
		idx = nextRotationIndex()
	end
	Events.rotationIndex = idx :: number
	local ev = list[idx :: number]
	local duration = Config.MUTATION_EVENT_DURATION or 180
	local interval = Config.MUTATION_EVENT_INTERVAL or 900
	Events.active = true
	Events.currentEvent = ev
	Events.endsAt = now + duration
	Events.nextEventAt = Events.endsAt + interval
	AtmosphereService.applyEvent(ev.lighting)
	Events.broadcast(now, true)
	Net.broadcast(Net.EV.TOAST, {
		text = ev.bannerText,
		kind = "good",
	})
	return ev
end

function Events.endEvent(nowTime: number?)
	local now = nowTime or os.time()
	local wasName = Events.currentEvent and Events.currentEvent.name or nil
	Events.active = false
	Events.currentEvent = nil
	Events.endsAt = 0
	Events.nextEventAt = now + (Config.MUTATION_EVENT_INTERVAL or 900)
	AtmosphereService.applyHub()
	Events.broadcast(now, false)
	if wasName then
		Net.broadcast(Net.EV.TOAST, {
			text = wasName .. " has ended. Next event in " .. math.floor((Config.MUTATION_EVENT_INTERVAL or 900) / 60) .. " minutes.",
			kind = "info",
		})
	end
end

function Events.start(nowTime: number?)
	local now = nowTime or os.time()
	Events.active = false
	Events.currentEvent = nil
	Events.endsAt = 0
	Events.nextEventAt = now + (Config.MUTATION_EVENT_INTERVAL or 900)
	Events.lastBroadcastAt = now
	Events.broadcast(now, false)
end

function Events.reset(nowTime: number?)
	Events.rotationIndex = 0
	Events.start(nowTime)
end

function Events.tick(nowTime: number?)
	local now = nowTime or os.time()
	if Events.active then
		if now >= Events.endsAt then
			Events.endEvent(now)
			return
		end
	elseif Events.nextEventAt > 0 and now >= Events.nextEventAt then
		Events.trigger(nil, now)
		return
	end
	if now - Events.lastBroadcastAt >= RESYNC_INTERVAL then
		Events.broadcast(now, false)
	end
end

return Events
