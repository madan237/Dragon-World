--!strict
-- Spatial 3D audio, zone-based live reverb (HubOpen, NestCavern, ArenaHall)
-- and chase-tension filtering. Built on Roblox's New Audio API --
-- AudioPlayer, AudioEmitter, AudioListener, AudioReverb, AudioFilter --
-- connected with Wire instances (also spelled "AudioWire" on some builds;
-- newWire() tries both). If any of those classes is unavailable or a call
-- fails, every entry point falls back to a plain positional Sound (and
-- SoundService.AmbientReverb for reverb) and never breaks gameplay:
-- all entry points are pcall-isolated and fail inert.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local SoundBank = require(ReplicatedStorage.Shared.SoundBank)

local AudioSpatial = {}

-- Optional uploaded asset IDs for the loudness-normalized clips in
-- assets/audio/processed/ (see assets/audio/_build/process_audio.sh).
-- Leave "" until uploaded in Roblox Studio; resolution then falls back
-- to the verified SoundBank takes for the same role.
AudioSpatial.PROCESSED_ASSETS = {
	coin = "",
	egg_crack = "",
	egg_wobble = "",
	reward_chime = "",
	ui_click = "",
	ui_close = "",
	ui_open = "",
	ir_cavern = "",
}

export type ReverbPreset = {
	decayTime: number,
	decayRatio: number,
	earlyDelayTime: number,
	lateDelayTime: number,
	highCutFrequency: number,
	density: number,
	diffusion: number,
	wetLevel: number,
	dryLevel: number,
	ambientFallback: Enum.ReverbType,
}

AudioSpatial.REVERB_PRESETS = {
	HubOpen = {
		decayTime = 0.65,
		decayRatio = 0.9,
		earlyDelayTime = 0.008,
		lateDelayTime = 0.035,
		highCutFrequency = 12000,
		density = 0.45,
		diffusion = 0.65,
		wetLevel = -20,
		dryLevel = 0,
		ambientFallback = Enum.ReverbType.Plain,
	},
	NestCavern = {
		decayTime = 2.1,
		decayRatio = 1.4,
		earlyDelayTime = 0.018,
		lateDelayTime = 0.09,
		highCutFrequency = 4200,
		density = 0.85,
		diffusion = 0.8,
		wetLevel = -8,
		dryLevel = -1,
		ambientFallback = Enum.ReverbType.Cave,
	},
	ArenaHall = {
		decayTime = 1.65,
		decayRatio = 1.15,
		earlyDelayTime = 0.012,
		lateDelayTime = 0.06,
		highCutFrequency = 7500,
		density = 0.72,
		diffusion = 0.88,
		wetLevel = -11,
		dryLevel = 0,
		ambientFallback = Enum.ReverbType.Arena,
	},
} :: { [string]: ReverbPreset }

export type AttenuationCurve = {
	mode: string,
	minDistance: number,
	maxDistance: number,
}

-- Named distance-attenuation curves for AudioEmitter (modern path) and
-- Sound.RollOffMode/RollOffMin/MaxDistance (fallback path). Pick one per
-- playAt call via opts.attenuationCurve, or override distances directly.
AudioSpatial.ATTENUATION_CURVES = {
	Standard = { mode = "InverseTapered", minDistance = 14, maxDistance = 240 },
	Massive = { mode = "InverseTapered", minDistance = 10, maxDistance = 340 },
	HeavyImpact = { mode = "InverseTapered", minDistance = 10, maxDistance = 340 },
	BossRoar = { mode = "Inverse", minDistance = 20, maxDistance = 520 },
	FarCarry = { mode = "Inverse", minDistance = 20, maxDistance = 520 },
	NearField = { mode = "LinearSquared", minDistance = 6, maxDistance = 90 },
	Linear = { mode = "Linear", minDistance = 10, maxDistance = 200 },
} :: { [string]: AttenuationCurve }

export type PlayAtOpts = {
	volume: number?,
	level: number?,
	pitch: number?,
	playbackSpeed: number?,
	looped: boolean?,
	length: number?,
	rollOffMinDistance: number?,
	rollOffMaxDistance: number?,
	minDistance: number?,
	maxDistance: number?,
	attenuationCurve: string?,
	vary: number?,
}

local initialized = false
local modernAudio = false
local currentPreset = "HubOpen"
local currentTension = 0
local lastTake: { [string]: number } = {}

local reverbNode: Instance? = nil
local chaseFilterNode: Instance? = nil
local masterFaderNode: Instance? = nil
local listenerNode: Instance? = nil
local outputNode: Instance? = nil

local function trySet(inst: Instance?, prop: string, value: any): boolean
	if not inst then
		return false
	end
	local ok = pcall(function()
		(inst :: any)[prop] = value
	end)
	return ok
end

local function classAvailable(className: string): boolean
	local ok, inst = pcall(Instance.new, className)
	if not ok or not inst then
		return false
	end
	pcall(function()
		(inst :: Instance):Destroy()
	end)
	return true
end

-- The New Audio API connects nodes with Wire instances; some builds/spec
-- docs call the class "AudioWire". Try AudioWire first, then Wire.
local function newWire(): Instance?
	local okWire, audioWire = pcall(Instance.new, "AudioWire")
	if okWire and audioWire then
		return audioWire :: Instance
	end
	local okPlain, plainWire = pcall(Instance.new, "Wire")
	if okPlain and plainWire then
		return plainWire :: Instance
	end
	return nil
end

local function wire(parent: Instance, src: Instance, srcName: string, dst: Instance, dstName: string)
	local w = newWire()
	if not w then
		return
	end
	trySet(w, "SourceInstance", src)
	trySet(w, "SourceName", srcName)
	trySet(w, "TargetInstance", dst)
	trySet(w, "TargetName", dstName)
	w.Parent = parent
end

-- Resolve a playAt soundId: a SoundBank role ("egg_crack", "dragon_roar"),
-- a processed-asset key, a bare numeric id, or a full "rbxassetid://..."
-- string. Returns (assetId, lengthSeconds, baseVolume, basePitch).
local function resolveAssetId(soundId: string, lengthOverride: number?): (string?, number, number, number)
	local length = lengthOverride or 1.2
	local volume = 0.6
	local pitch = 1

	if string.find(soundId, "://", 1, true) then
		return soundId, length, volume, pitch
	end
	if string.match(soundId, "^%d+$") then
		return `rbxassetid://{soundId}`, length, volume, pitch
	end

	local processedKey = if soundId == "reward" then "reward_chime" else soundId
	local customId = AudioSpatial.PROCESSED_ASSETS[processedKey]
	local entry = SoundBank[soundId]

	if entry then
		volume = entry.volume
		pitch = entry.pitch or 1
		local takes = entry.takes
		if takes and #takes > 0 then
			local last = lastTake[soundId]
			local idx = if #takes == 1 then 1 else math.random(1, if last then #takes - 1 else #takes)
			if last and idx >= last and #takes > 1 then
				idx += 1
			end
			lastTake[soundId] = idx
			if not lengthOverride then
				length = takes[idx].length
			end
			if type(customId) == "string" and #customId > 0 then
				return customId, length, volume, pitch
			end
			return `rbxassetid://{takes[idx].id}`, length, volume, pitch
		end
		if not lengthOverride then
			length = entry.length
		end
		if type(customId) == "string" and #customId > 0 then
			return customId, length, volume, pitch
		end
		return `rbxassetid://{entry.id}`, length, volume, pitch
	end

	if type(customId) == "string" and #customId > 0 then
		return customId, length, volume, pitch
	end
	return nil, length, volume, pitch
end

local function resolveCurve(opts: PlayAtOpts): (string, number, number)
	local curveName = opts.attenuationCurve
	local curve: AttenuationCurve? = if curveName then AudioSpatial.ATTENUATION_CURVES[curveName] else nil
	local mode = if curve then curve.mode else "InverseTapered"
	local minDist = if curve then curve.minDistance else 14
	local maxDist = if curve then curve.maxDistance else 240
	minDist = opts.rollOffMinDistance or opts.minDistance or minDist
	maxDist = opts.rollOffMaxDistance or opts.maxDistance or maxDist
	if maxDist <= minDist then
		maxDist = minDist + 1
	end
	return mode, math.max(minDist, 0), maxDist
end

local function attachListenerToCamera()
	local cam = Workspace.CurrentCamera
	if not cam or not listenerNode then
		return
	end
	pcall(function()
		(listenerNode :: Instance).Parent = cam
	end)
end

local function setupAudioGraph()
	local folder = SoundService:FindFirstChild("DK_AudioSpatial")
	if not folder or not folder:IsA("Folder") then
		if folder then
			folder:Destroy()
		end
		local created = Instance.new("Folder")
		created.Name = "DK_AudioSpatial"
		created.Parent = SoundService
		folder = created
	end

	-- One AudioListener, parented to the local camera so the listener
	-- position/orientation tracks the view.
	pcall(function()
		local cam = Workspace.CurrentCamera
		if cam then
			local existing = cam:FindFirstChild("DK_AudioListener")
			if existing then
				existing:Destroy()
			end
		end
		local listener = Instance.new("AudioListener")
		listener.Name = "DK_AudioListener"
		listener.Parent = cam or folder
		listenerNode = listener
	end)

	-- Shared live chain: listener -> zone reverb -> chase filter -> fader
	-- -> device output. Each node is created independently so a missing
	-- class only drops that stage instead of the whole graph.
	pcall(function()
		local reverb = Instance.new("AudioReverb")
		reverb.Name = "DK_ZoneReverb"
		reverb.Parent = folder
		reverbNode = reverb
	end)
	pcall(function()
		local filter = Instance.new("AudioFilter")
		filter.Name = "DK_ChaseFilter"
		filter.FilterType = Enum.AudioFilterType.Lowpass24dB
		filter.Frequency = 18000
		filter.Q = 0.75
		filter.Parent = folder
		chaseFilterNode = filter
	end)
	pcall(function()
		local fader = Instance.new("AudioFader")
		fader.Name = "DK_SpatialMaster"
		fader.Volume = 1
		fader.Parent = folder
		masterFaderNode = fader
	end)
	local outNode: Instance? = nil
	pcall(function()
		local out = Instance.new("AudioDeviceOutput")
		out.Name = "DK_SpatialOut"
		out.Parent = folder
		outNode = out
		outputNode = out
	end)

	local chain: { Instance } = {}
	if listenerNode then
		table.insert(chain, listenerNode :: Instance)
	end
	if reverbNode then
		table.insert(chain, reverbNode :: Instance)
	end
	if chaseFilterNode then
		table.insert(chain, chaseFilterNode :: Instance)
	end
	if masterFaderNode then
		table.insert(chain, masterFaderNode :: Instance)
	end
	if outNode then
		table.insert(chain, outNode :: Instance)
	end
	for i = 1, #chain - 1 do
		wire(folder :: Instance, chain[i], "Output", chain[i + 1], "Input")
	end

	attachListenerToCamera()
	pcall(function()
		Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(attachListenerToCamera)
	end)
end

local function detectZone(pos: Vector3): string
	if (pos - Config.ARENA_CENTER).Magnitude < 320 then
		return "ArenaHall"
	end
	if pos.Z > 0 then
		return "NestCavern"
	end
	return "HubOpen"
end

-- Zone at a world position: "ArenaHall" near the colosseum, "NestCavern"
-- in the wilderness/nest road (z > 0), otherwise the open "HubOpen" plaza.
function AudioSpatial.zoneAt(pos: Vector3): string
	return detectZone(pos)
end

-- Switch the live zone reverb. tweens the AudioReverb node when present
-- and always sets SoundService.AmbientReverb, which is the fallback
-- reverb heard by legacy Sound playback.
function AudioSpatial.setReverbPreset(presetName: string)
	local preset = AudioSpatial.REVERB_PRESETS[presetName]
	if not preset then
		return
	end
	if currentPreset == presetName and initialized then
		return
	end
	currentPreset = presetName

	pcall(function()
		if reverbNode and reverbNode.Parent then
			TweenService:Create(
				reverbNode,
				TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					DecayTime = preset.decayTime,
					DecayRatio = preset.decayRatio,
					EarlyDelayTime = preset.earlyDelayTime,
					LateDelayTime = preset.lateDelayTime,
					HighCutFrequency = preset.highCutFrequency,
					Density = preset.density,
					Diffusion = preset.diffusion,
					WetLevel = preset.wetLevel,
					DryLevel = preset.dryLevel,
				}
			):Play()
		end
	end)

	pcall(function()
		SoundService.AmbientReverb = preset.ambientFallback
	end)
end

-- Drive chase tension in [0..1] (e.g. guardian proximity): tightens the
-- low-pass AudioFilter from an open 18 kHz down to a focused 3.2 kHz and
-- raises the master presence slightly. Inert without the modern graph;
-- the value is remembered and applied when init() builds it.
function AudioSpatial.setChaseTension(tension: number)
	local clamped = math.clamp(tension, 0, 1)
	if math.abs(clamped - currentTension) < 0.02 then
		return
	end
	currentTension = clamped

	pcall(function()
		if chaseFilterNode and chaseFilterNode.Parent then
			local freq = 18000 - clamped * 14800
			local qVal = 0.75 + clamped * 1.4
			TweenService:Create(
				chaseFilterNode,
				TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Frequency = freq, Q = qVal }
			):Play()
		end
		trySet(masterFaderNode, "Volume", 1 + clamped * 0.12)
	end)
end

function AudioSpatial.getChaseTension(): number
	return currentTension
end

-- Plays a positional sound at `position` in world space.
-- `soundId` is a SoundBank role, a bare numeric asset id, or a full
-- "rbxassetid://..." string (see resolveAssetId). `opts` is a PlayAtOpts
-- table ({volume/level, pitch/playbackSpeed, looped, length,
-- attenuationCurve, rollOffMinDistance, rollOffMaxDistance/min/maxDistance,
-- vary}); a bare number is accepted as `level` for legacy callers such as
-- AudioSpatial.playAt("egg_crack", pos, 0.7), with an optional 4th numeric
-- pitch argument. Routes AudioPlayer -> AudioEmitter -> AudioListener
-- when the New Audio API is active, otherwise a 3D Sound on a temporary
-- Terrain Attachment. Returns the temporary Attachment (nil on failure)
-- so looped callers can destroy it to stop playback.
function AudioSpatial.playAt(
	soundId: string,
	position: Vector3,
	opts: PlayAtOpts | number?,
	pitchArg: number?
): Instance?
	if not initialized then
		AudioSpatial.init()
	end

	local o: PlayAtOpts = {}
	if type(opts) == "table" then
		o = opts :: PlayAtOpts
	elseif type(opts) == "number" then
		o.level = opts :: number
	end
	if pitchArg then
		o.pitch = pitchArg
	end

	local assetId, length, baseVol, basePitch = resolveAssetId(soundId, o.length)
	if not assetId then
		return nil
	end
	local level = o.level or o.volume or 1
	local vol = math.clamp(baseVol * level, 0, 2)
	local wantPitch = o.pitch or o.playbackSpeed or basePitch
	local vary = o.vary or 0.04
	local spd = math.clamp(wantPitch * (1 + (math.random() * 2 - 1) * vary), 0.5, 2)
	local looped = o.looped or false

	local mode, minDist, maxDist = resolveCurve(o)

	local att = Instance.new("Attachment")
	att.Name = "DK_Spatial_" .. soundId
	att.WorldPosition = position
	att.Parent = Workspace.Terrain

	local playedModern = false
	if modernAudio and listenerNode and listenerNode.Parent and outputNode and outputNode.Parent then
		attachListenerToCamera()
		playedModern = pcall(function()
			local player = Instance.new("AudioPlayer")
			if not trySet(player, "Asset", assetId) then
				trySet(player, "AssetId", assetId)
			end
			trySet(player, "Volume", vol)
			trySet(player, "PlaybackSpeed", spd)
			trySet(player, "Looping", looped)
			player.Parent = att

			local emitter = Instance.new("AudioEmitter")
			emitter.Parent = att
			trySet(emitter, "ReverbEnabled", true)
			pcall(function()
				(emitter :: any):SetDistanceAttenuation({ [minDist] = 1, [maxDist] = 0 })
			end)

			wire(att, player, "Output", emitter, "Input")
			player:Play()
		end)
	end

	if not playedModern then
		local okFallback = pcall(function()
			local snd = Instance.new("Sound")
			snd.SoundId = assetId
			snd.Volume = vol
			snd.PlaybackSpeed = spd
			snd.Looped = looped
			local legacyMode = if mode == "LinearSquared" then "LinearSquare" else mode
			local okMode, modeEnum = pcall(function()
				return Enum.RollOffMode:FromName(legacyMode)
			end)
			if okMode and modeEnum then
				snd.RollOffMode = modeEnum
			end
			snd.RollOffMinDistance = minDist
			snd.RollOffMaxDistance = maxDist
			snd.Parent = att
			snd:Play()
		end)
		if not okFallback then
			att:Destroy()
			return nil
		end
	end

	if not looped then
		local life = (length / math.max(spd, 0.1)) + 0.6
		Debris:AddItem(att, life)
	end
	return att
end

function AudioSpatial.getPreset(): string
	return currentPreset
end

function AudioSpatial.isModernAudioAvailable(): boolean
	return modernAudio
end

function AudioSpatial.isListenerActive(): boolean
	attachListenerToCamera()
	if not modernAudio then
		return true
	end
	return listenerNode ~= nil and listenerNode.Parent == Workspace.CurrentCamera and outputNode ~= nil and outputNode.Parent ~= nil
end

function AudioSpatial.init()
	if initialized then
		return
	end
	initialized = true

	modernAudio = classAvailable("AudioPlayer")
		and classAvailable("AudioEmitter")
		and classAvailable("AudioListener")
		and classAvailable("AudioReverb")
		and classAvailable("AudioFilter")
		and (classAvailable("AudioWire") or classAvailable("Wire"))
	if modernAudio then
		setupAudioGraph()
	end

	AudioSpatial.setReverbPreset("HubOpen")

	-- Re-apply any tension requested before the graph existed.
	local pendingTension = currentTension
	currentTension = -1
	if pendingTension > 0 then
		AudioSpatial.setChaseTension(pendingTension)
	else
		currentTension = 0
	end

	-- Lightweight 0.5s zone watcher switching HubOpen / NestCavern / ArenaHall.
	task.spawn(function()
		local localPlayer = Players.LocalPlayer
		while true do
			task.wait(0.5)
			local char = localPlayer and localPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local zone = detectZone(root.Position)
				if zone ~= currentPreset then
					AudioSpatial.setReverbPreset(zone)
				end
			end
		end
	end)
end

return AudioSpatial
