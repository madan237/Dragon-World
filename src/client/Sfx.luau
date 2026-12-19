--!strict
-- Sound effects (Config.SOUNDS). Entries are optional: an empty id is a
-- silent no-op, so the game behaves identically with or without audio.
-- Current ids point at Roblox client-bundled rbxasset:// sounds (no upload
-- needed); assets/audio holds the original WAVs for a future uploaded bank.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")

local Config = require(ReplicatedStorage.Shared.Config)

local Sfx = {}

local folder = Instance.new("Folder")
folder.Name = "DK_Sfx"
folder.Parent = SoundService

local pool: { [string]: Sound } = {}

local function soundFor(name: string): Sound?
	local id = Config.SOUNDS and Config.SOUNDS[name]
	if not id or id == "" then return nil end
	local s = pool[name]
	if not s then
		s = Instance.new("Sound")
		s.Name = name
		s.SoundId = id
		s.Volume = 0.45
		s.Parent = folder
		pool[name] = s
	end
	return s
end

function Sfx.play(name: string, volume: number?)
	local s = soundFor(name)
	if not s then return end
	s.Volume = volume or 0.45
	if s.IsPlaying then s.TimePosition = 0 end
	s:Play()
end

function Sfx.preload()
	local sounds = {}
	for name in (Config.SOUNDS or {}) :: { [string]: string } do
		local s = soundFor(name)
		if s then table.insert(sounds, s) end
	end
	if #sounds > 0 then
		pcall(function() ContentProvider:PreloadAsync(sounds) end)
	end
end

return Sfx
