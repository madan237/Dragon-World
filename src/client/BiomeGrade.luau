--!strict
-- BiomeGrade.luau — Lightweight 0.5s client biome color-grading controller.
-- Smoothly tweens DK_Grade, DK_Atmosphere, and DK_Bloom on zone transitions
-- (Hub/Emerald default, Region 6 Snow alpine grade, DK_DivineRealm mythic grade),
-- drives a single-emitter local biome atmosphere (DK_LocalBiomeAtmosphere),
-- and distance-culls tagged DK_DecorLight PointLights beyond 220 studs.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Regions = require(Shared:WaitForChild("Regions"))

local BiomeGrade = {}

type ZonePreset = {
	grade: { [string]: any },
	atmosphere: { [string]: any },
	bloom: { [string]: any },
}

type EmitterPreset = {
	color: ColorSequence,
	size: NumberSequence,
	transparency: NumberSequence,
	rate: number,
	speed: NumberRange,
	lifetime: NumberRange,
	acceleration: Vector3,
	spreadAngle: Vector2,
	rotSpeed: NumberRange,
	lightEmission: number,
	drag: number,
}

local PRESETS: { [string]: ZonePreset } = {
	emerald = {
		grade = {
			Brightness = 0.02,
			Contrast = 0.09,
			Saturation = 0.14,
			TintColor = Color3.fromRGB(255, 250, 242),
		},
		atmosphere = {
			Density = 0.24,
			Offset = 0.15,
			Color = Color3.fromRGB(196, 224, 255),
			Decay = Color3.fromRGB(130, 165, 215),
			Glare = 0.28,
			Haze = 1.6,
		},
		bloom = {
			Threshold = 1.25,
			Intensity = 0.28,
			Size = 20,
		},
	},
	snow = {
		grade = {
			Brightness = 0.03,
			Contrast = 0.08,
			Saturation = 0.08,
			TintColor = Color3.fromHex("#EBF5FF"),
		},
		atmosphere = {
			Density = 0.26,
			Offset = 0.12,
			Color = Color3.fromRGB(186, 226, 255),
			Decay = Color3.fromRGB(120, 168, 218),
			Glare = 0.34,
			Haze = 2.1,
		},
		bloom = {
			Threshold = 1.25,
			Intensity = 0.26,
			Size = 20,
		},
	},
	divine = {
		grade = {
			Brightness = 0.03,
			Contrast = 0.11,
			Saturation = 0.18,
			TintColor = Color3.fromRGB(255, 242, 224),
		},
		atmosphere = {
			Density = 0.30,
			Offset = 0.10,
			Color = Color3.fromRGB(224, 198, 255),
			Decay = Color3.fromRGB(142, 112, 185),
			Glare = 0.42,
			Haze = 2.0,
		},
		bloom = {
			Threshold = 1.25,
			Intensity = 0.38,
			Size = 22,
		},
	},
}

local EMITTER_PRESETS: { [string]: EmitterPreset } = {
	emerald = {
		color = ColorSequence.new(Color3.fromRGB(180, 255, 190), Color3.fromRGB(255, 242, 160)),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.18),
			NumberSequenceKeypoint.new(0.5, 0.32),
			NumberSequenceKeypoint.new(1, 0.1),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.35),
			NumberSequenceKeypoint.new(0.8, 0.4),
			NumberSequenceKeypoint.new(1, 1),
		}),
		rate = 10,
		speed = NumberRange.new(1.5, 3.2),
		lifetime = NumberRange.new(4.5, 7.0),
		acceleration = Vector3.new(0.6, -0.45, 0.4),
		spreadAngle = Vector2.new(85, 85),
		rotSpeed = NumberRange.new(-35, 35),
		lightEmission = 0.5,
		drag = 0.6,
	},
	snow = {
		color = ColorSequence.new(Color3.fromRGB(240, 248, 255), Color3.fromRGB(195, 228, 255)),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.5, 0.42),
			NumberSequenceKeypoint.new(1, 0.18),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 0.18),
			NumberSequenceKeypoint.new(0.85, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		}),
		rate = 18,
		speed = NumberRange.new(3.0, 5.5),
		lifetime = NumberRange.new(3.5, 5.5),
		acceleration = Vector3.new(1.8, -4.5, 0.6),
		spreadAngle = Vector2.new(65, 65),
		rotSpeed = NumberRange.new(-60, 60),
		lightEmission = 0.25,
		drag = 0.3,
	},
	divine = {
		color = ColorSequence.new(Color3.fromRGB(255, 232, 148), Color3.fromRGB(238, 196, 255)),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.14),
			NumberSequenceKeypoint.new(0.5, 0.44),
			NumberSequenceKeypoint.new(1, 0.08),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.2),
			NumberSequenceKeypoint.new(0.8, 0.28),
			NumberSequenceKeypoint.new(1, 1),
		}),
		rate = 14,
		speed = NumberRange.new(2.0, 4.2),
		lifetime = NumberRange.new(3.8, 6.2),
		acceleration = Vector3.new(0.4, 2.2, 0.4),
		spreadAngle = Vector2.new(90, 90),
		rotSpeed = NumberRange.new(-90, 90),
		lightEmission = 0.85,
		drag = 0.5,
	},
}

local TWEEN_INFO = TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
local DIVINE_RADIUS_SQ = 280 * 280
local DECOR_LIGHT_TAG = "DK_DecorLight"
local DECOR_LIGHT_CULL_DIST_SQ = 220 * 220
local MAX_ACTIVE_DECOR_LIGHTS = 42

local started = false
local activeZone: string? = nil
local activeTweens: { Tween } = {}
local atmospherePart: BasePart? = nil
local atmosphereEmitter: ParticleEmitter? = nil

local function detectZone(pos: Vector3): string
	local d = pos - Config.DIVINE_REALM_CENTER
	if (d.X * d.X + d.Z * d.Z) <= DIVINE_RADIUS_SQ and pos.Y >= 860 then
		return "divine"
	end
	if pos.Z > 0 then
		local region = Regions.atZ(pos.Z)
		if region and region.biome == "snow" then
			return "snow"
		end
	end
	return "emerald"
end

local function tweenTarget(inst: Instance?, props: { [string]: any })
	if not inst then return end
	local tw = TweenService:Create(inst, TWEEN_INFO, props)
	table.insert(activeTweens, tw)
	tw:Play()
end

local function ensureAtmosphere(): (BasePart, ParticleEmitter)
	if atmospherePart and atmospherePart.Parent and atmosphereEmitter and atmosphereEmitter.Parent then
		return atmospherePart, atmosphereEmitter
	end
	local existing = workspace:FindFirstChild("DK_LocalBiomeAtmosphere")
	if existing then
		existing:Destroy()
	end
	local part = Instance.new("Part")
	part.Name = "DK_LocalBiomeAtmosphere"
	part.Size = Vector3.new(54, 1, 54)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = workspace

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "DK_BiomeMotes"
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Enabled = true
	emitter.Rate = 10
	emitter.Parent = part

	atmospherePart = part
	atmosphereEmitter = emitter
	return part, emitter
end

local function applyEmitterPreset(zone: string)
	local cfg = EMITTER_PRESETS[zone]
	if not cfg then return end
	local _, emitter = ensureAtmosphere()
	emitter.Color = cfg.color
	emitter.Size = cfg.size
	emitter.Transparency = cfg.transparency
	emitter.Rate = cfg.rate
	emitter.Speed = cfg.speed
	emitter.Lifetime = cfg.lifetime
	emitter.Acceleration = cfg.acceleration
	emitter.SpreadAngle = cfg.spreadAngle
	emitter.RotSpeed = cfg.rotSpeed
	emitter.LightEmission = cfg.lightEmission
	emitter.Drag = cfg.drag
	emitter.EmissionDirection = (zone == "divine") and Enum.NormalId.Top or Enum.NormalId.Bottom
end

local function applyZone(zone: string)
	local preset = PRESETS[zone]
	if not preset then return end
	for _, tw in activeTweens do
		tw:Cancel()
	end
	table.clear(activeTweens)

	local grade = Lighting:FindFirstChild("DK_Grade")
	local atm = Lighting:FindFirstChild("DK_Atmosphere")
	local bloom = Lighting:FindFirstChild("DK_Bloom")

	if grade and grade:IsA("ColorCorrectionEffect") then
		tweenTarget(grade, preset.grade)
	end
	if atm and atm:IsA("Atmosphere") then
		tweenTarget(atm, preset.atmosphere)
	end
	if bloom and bloom:IsA("BloomEffect") then
		tweenTarget(bloom, preset.bloom)
	end
	applyEmitterPreset(zone)
end

local function cullDecorLights(origin: Vector3)
	local tagged = CollectionService:GetTagged(DECOR_LIGHT_TAG)
	local activeCount = 0
	for _, inst in tagged do
		if not inst:IsA("Light") then continue end
		local parent = inst.Parent
		local pos: Vector3? = nil
		if parent and parent:IsA("BasePart") then
			pos = parent.Position
		elseif parent and parent:IsA("Attachment") then
			pos = parent.WorldPosition
		end
		if not pos then continue end
		local dx = pos.X - origin.X
		local dy = pos.Y - origin.Y
		local dz = pos.Z - origin.Z
		local dSq = dx * dx + dy * dy + dz * dz
		if dSq <= DECOR_LIGHT_CULL_DIST_SQ and activeCount < MAX_ACTIVE_DECOR_LIGHTS then
			if not inst.Enabled then inst.Enabled = true end
			activeCount += 1
		else
			if inst.Enabled then inst.Enabled = false end
		end
	end
end

function BiomeGrade.start()
	if started then return end
	started = true

	local localPlayer = Players.LocalPlayer
	localPlayer.CharacterRemoving:Connect(function()
		if atmospherePart then
			atmospherePart:Destroy()
			atmospherePart = nil
			atmosphereEmitter = nil
		end
		activeZone = nil
	end)

	task.spawn(function()
		while true do
			task.wait(0.5)
			local char = localPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local pos = root.Position
				local zone = detectZone(pos)
				if zone ~= activeZone then
					activeZone = zone
					applyZone(zone)
				end
				local atmPart = ensureAtmosphere()
				local yOffset = (zone == "divine") and -3 or 14
				atmPart.CFrame = CFrame.new(pos.X, pos.Y + yOffset, pos.Z)
				cullDecorLights(pos)
			end
		end
	end)
end

return BiomeGrade
