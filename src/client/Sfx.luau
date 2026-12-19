--!strict
-- Sound effects, played by ROLE (SoundBank). Every role has Studio-verified
-- takes from the free Creator Store; Sfx.play rotates takes with no immediate
-- repeat and adds a small pitch/level wobble so repeated actions never sound
-- like a single pasted clip. Assets are played by id (no uploads).
--
-- Sound can never break gameplay: every entry point is pcall-isolated and
-- fails inert. `level` scales the role's configured volume (1 = full role
-- volume, 0.5 = half) so call sites stay simple: Sfx.play("ui_click").

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local SoundBank = require(ReplicatedStorage.Shared.SoundBank)
local SoundMix = require(ReplicatedStorage.Shared.SoundMix)

local Sfx = {}

local TEMPLATES = "DK_Sfx"
local MIX_ROOT = "Master"
local TAIL = 0.5 -- grace after TimeLength before a playing clone is destroyed
local GROUPS = { "Music", "SFX", "UI", "Ambience", "Voice" }

local levels: { [string]: number } = {
	Master = 1,
	Music = 0.8,
	SFX = 1,
	UI = 0.9,
	Ambience = 0.8,
	Voice = 1,
}
local duckDb, duckAttack, duckRelease = -12, 0.08, 0.4

if type(SoundMix) == "table" then
	if type(SoundMix.levels) == "table" then
		for k, v in SoundMix.levels do
			if type(k) == "string" and type(v) == "number" then
				levels[k] = v
			end
		end
	end
	if type(SoundMix.duck) == "table" then
		duckDb = tonumber(SoundMix.duck.db) or duckDb
		duckAttack = tonumber(SoundMix.duck.attack) or duckAttack
		duckRelease = tonumber(SoundMix.duck.release) or duckRelease
	end
end

local lastTake: { [string]: number } = {}
local warned: { [string]: boolean } = {}
local duckCount = 0
local duckFactor = 1

local function gain(name: string): number
	local master = math.clamp(levels.Master or 1, 0, 1)
	local v = math.clamp(levels[name] or 1, 0, 1)
	return master * master * v * v
end

local function mixRoot(): Instance
	local root = SoundService:FindFirstChild(MIX_ROOT)
	if not root then
		local g = Instance.new("SoundGroup")
		g.Name = MIX_ROOT
		g.Volume = 1
		g.Parent = SoundService
		root = g
	end
	return root :: Instance
end

local function group(name: string): SoundGroup?
	local root = mixRoot()
	local g = root:FindFirstChild(name)
	if g and g:IsA("SoundGroup") then
		return g
	end
	local made = Instance.new("SoundGroup")
	made.Name = name
	made.Volume = gain(name) * (if name == "Music" then duckFactor else 1)
	made.Parent = root
	return made
end

local function templates(): Folder
	local folder = SoundService:FindFirstChild(TEMPLATES)
	if not folder or not folder:IsA("Folder") then
		if folder then folder:Destroy() end
		folder = Instance.new("Folder")
		folder.Name = TEMPLATES
		folder.Parent = SoundService
	end
	return folder :: Folder
end

local function takesOf(entry: SoundBank.Entry): { SoundBank.Take }
	if entry.takes and #entry.takes > 0 then
		return entry.takes
	end
	return { { id = entry.id, length = entry.length } }
end

local function templateName(role: string, index: number): string
	return if index == 1 then role else `{role}@{index}`
end

local function template(role: string, index: number): Sound?
	local entry = SoundBank[role]
	if not entry then
		return nil
	end
	local take = takesOf(entry)[index]
	if not take then
		return nil
	end
	local folder = templates()
	local name = templateName(role, index)
	local existing = folder:FindFirstChild(name)
	local sound: Sound
	if existing and existing:IsA("Sound") then
		sound = existing
	else
		if existing then existing:Destroy() end
		sound = Instance.new("Sound")
		sound.Name = name
		sound.SoundId = `rbxassetid://{take.id}`
		sound.Volume = entry.volume
		sound.Looped = entry.looped
		sound.PlaybackSpeed = entry.pitch or 1
		sound.Parent = folder
	end
	if not sound.SoundGroup then
		sound.SoundGroup = group(entry.group or "SFX")
	end
	return sound
end

-- Rotate takes with no immediate repeat.
local function nextTake(role: string, count: number): number
	if count <= 1 then
		return 1
	end
	local last = lastTake[role]
	local pick = math.random(1, if last then count - 1 else count)
	if last and pick >= last then
		pick += 1
	end
	lastTake[role] = pick
	return pick
end

local function applyMusic(seconds: number)
	local g = group("Music")
	if not g then
		return
	end
	local target = gain("Music") * duckFactor
	if seconds <= 0 then
		g.Volume = target
		return
	end
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(g, info, { Volume = target }):Play()
end

-- Dip Music for `seconds`, then release. Overlapping ducks hold the dip until
-- the last one ends.
function Sfx.duck(seconds: number)
	pcall(function()
		duckCount += 1
		if duckCount == 1 then
			duckFactor = 10 ^ (duckDb / 20)
			applyMusic(duckAttack)
		end
		task.delay(math.max(seconds, 0), function()
			duckCount = math.max(duckCount - 1, 0)
			if duckCount == 0 then
				duckFactor = 1
				pcall(applyMusic, duckRelease)
			end
		end)
	end)
end

-- Set a group's slider (0..1; gain is v*v). "Master" scales every group.
function Sfx.setVolume(name: string, value: number)
	pcall(function()
		levels[name] = math.clamp(value, 0, 1)
		for _, n in GROUPS do
			if name == "Master" or n == name then
				local g = group(n)
				if g then
					g.Volume = gain(n) * (if n == "Music" then duckFactor else 1)
				end
			end
		end
	end)
end

function Sfx.getVolume(name: string): number
	return levels[name] or 1
end

-- Warm every asset (every take). Templates are built immediately and the
-- network preload runs in the background so startup never blocks on audio.
function Sfx.preload()
	local list: { Instance } = {}
	for role, entry in SoundBank do
		for i = 1, #takesOf(entry) do
			local t = template(role, i)
			if t then
				table.insert(list, t)
			end
		end
	end
	if #list > 0 then
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync(list)
			end)
		end)
	end
end

-- Play `role`. `level` scales the role's configured volume (nil = 1) and
-- `pitch` multiplies the playback speed on top of the rotation wobble (used to
-- pitch-stack repeated steals). Returns the playing Sound, or nil.
function Sfx.play(role: string, level: number?, pitch: number?): Sound?
	local ok, result = pcall(function(): Sound?
		local entry = SoundBank[role]
		if not entry then
			if not warned[role] then
				warned[role] = true
				warn(`[Sfx] no such role: {role}`)
			end
			return nil
		end
		local takes = takesOf(entry)
		local index = nextTake(role, #takes)
		local source = template(role, index)
		if not source then
			return nil
		end
		local clone = source:Clone()
		local volume = entry.volume * (level or 1)
		if entry.vary > 0 then
			clone.PlaybackSpeed = (entry.pitch or 1) * (1 + (math.random() * 2 - 1) * entry.vary)
			-- +-1.5 dB level wobble rides with the pitch wobble.
			volume *= 10 ^ ((math.random() * 3 - 1.5) / 20)
		end
		if pitch then
			clone.PlaybackSpeed *= pitch
		end
		clone.Volume = volume
		clone.Parent = SoundService
		clone:Play()
		-- PlaybackSpeed stretches real time, so scale the lifetime by it.
		local seconds = takes[index].length / math.max(clone.PlaybackSpeed, 0.01)
		if entry.ducks or entry.group == "Voice" then
			Sfx.duck(if entry.looped then 0 else seconds)
		end
		if not entry.looped then
			Debris:AddItem(clone, seconds + TAIL)
		end
		return clone
	end)
	if not ok then
		warn(`[Sfx] {role} failed inert: {result}`)
		return nil
	end
	return result
end

-- Stop a looping sound started with Sfx.play.
function Sfx.stop(sound: Sound?)
	if sound then
		pcall(function()
			sound:Stop()
			sound:Destroy()
		end)
	end
end

-- Build the groups at their levels now, so volume controls can read them.
pcall(function()
	for _, n in GROUPS do
		group(n)
	end
end)

return Sfx
