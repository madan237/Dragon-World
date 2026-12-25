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
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Regions = require(Shared:WaitForChild("Regions"))

local BiomeGrade = {}

type ZonePreset = {
	grade: { [string]: any },
	atmosphere: { [string]: any },
	bloom: { [string]: any },
	sunRays: { [string]: any }?,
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
		sunRays = { Intensity = 0.10, Spread = 0.72 },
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
	swamp = {
		grade = {
			Brightness = 0.01,
			Contrast = 0.10,
			Saturation = 0.12,
			TintColor = Color3.fromRGB(236, 255, 242),
		},
		atmosphere = {
			Density = 0.32,
			Offset = 0.14,
			Color = Color3.fromRGB(172, 214, 190),
			Decay = Color3.fromRGB(96, 134, 114),
			Glare = 0.24,
			Haze = 2.4,
		},
		bloom = {
			Threshold = 1.25,
			Intensity = 0.30,
			Size = 20,
		},
		sunRays = { Intensity = 0.06, Spread = 0.65 },
	},
	desert = {
		grade = {
			Brightness = 0.03,
			Contrast = 0.10,
			Saturation = 0.16,
			TintColor = Color3.fromRGB(255, 244, 224),
		},
		atmosphere = {
			Density = 0.22,
			Offset = 0.18,
			Color = Color3.fromRGB(246, 224, 192),
			Decay = Color3.fromRGB(196, 158, 112),
			Glare = 0.42,
			Haze = 1.7,
		},
		bloom = {
			Threshold = 1.25,
			Intensity = 0.28,
			Size = 20,
		},
		sunRays = { Intensity = 0.14, Spread = 0.78 },
	},
	volcano = {
		grade = {
			Brightness = 0.01,
			Contrast = 0.13,
			Saturation = 0.18,
			TintColor = Color3.fromRGB(255, 234, 218),
		},
		atmosphere = {
			Density = 0.34,
			Offset = 0.12,
			Color = Color3.fromRGB(214, 154, 126),
			Decay = Color3.fromRGB(132, 74, 58),
			Glare = 0.36,
			Haze = 2.6,
		},
		bloom = {
			Threshold = 1.2,
			Intensity = 0.36,
			Size = 22,
		},
		sunRays = { Intensity = 0.11, Spread = 0.7 },
	},
	crystal = {
		grade = {
			Brightness = 0.02,
			Contrast = 0.11,
			Saturation = 0.20,
			TintColor = Color3.fromRGB(248, 236, 255),
		},
		atmosphere = {
			Density = 0.26,
			Offset = 0.14,
			Color = Color3.fromRGB(214, 198, 245),
			Decay = Color3.fromRGB(132, 114, 178),
			Glare = 0.38,
			Haze = 1.9,
		},
		bloom = {
			Threshold = 1.2,
			Intensity = 0.38,
			Size = 22,
		},
		sunRays = { Intensity = 0.12, Spread = 0.72 },
	},
	shadow = {
		grade = {
			Brightness = -0.02,
			Contrast = 0.14,
			Saturation = 0.12,
			TintColor = Color3.fromRGB(232, 222, 255),
		},
		atmosphere = {
			Density = 0.38,
			Offset = 0.08,
			Color = Color3.fromRGB(142, 126, 178),
			Decay = Color3.fromRGB(72, 58, 108),
			Glare = 0.2,
			Haze = 2.8,
		},
		bloom = {
			Threshold = 1.2,
			Intensity = 0.36,
			Size = 22,
		},
		sunRays = { Intensity = 0.04, Spread = 0.5 },
	},
	celestial = {
		grade = {
			Brightness = 0.04,
			Contrast = 0.10,
			Saturation = 0.18,
			TintColor = Color3.fromRGB(255, 250, 232),
		},
		atmosphere = {
			Density = 0.22,
			Offset = 0.12,
			Color = Color3.fromRGB(224, 232, 255),
			Decay = Color3.fromRGB(156, 170, 214),
			Glare = 0.44,
			Haze = 1.6,
		},
		bloom = {
			Threshold = 1.2,
			Intensity = 0.38,
			Size = 24,
		},
		sunRays = { Intensity = 0.16, Spread = 0.82 },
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
		sunRays = { Intensity = 0.16, Spread = 0.8 },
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
	swamp = {
		color = ColorSequence.new(Color3.fromRGB(182, 248, 118), Color3.fromRGB(112, 240, 210)),
		size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.5, 0.34), NumberSequenceKeypoint.new(1, 0.08) }),
		transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.2), NumberSequenceKeypoint.new(0.8, 0.25), NumberSequenceKeypoint.new(1, 1) }),
		rate = 11,
		speed = NumberRange.new(1.0, 2.4),
		lifetime = NumberRange.new(4.0, 6.5),
		acceleration = Vector3.new(0.4, 0.8, 0.4),
		spreadAngle = Vector2.new(120, 120),
		rotSpeed = NumberRange.new(-40, 40),
		lightEmission = 0.9,
		drag = 0.8,
	},
	desert = {
		color = ColorSequence.new(Color3.fromRGB(255, 224, 162), Color3.fromRGB(242, 198, 126)),
		size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.5, 0.38), NumberSequenceKeypoint.new(1, 0.12) }),
		transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.42), NumberSequenceKeypoint.new(0.8, 0.48), NumberSequenceKeypoint.new(1, 1) }),
		rate = 12,
		speed = NumberRange.new(3.5, 6.5),
		lifetime = NumberRange.new(3.2, 5.0),
		acceleration = Vector3.new(3.2, -0.8, 0.8),
		spreadAngle = Vector2.new(55, 55),
		rotSpeed = NumberRange.new(-45, 45),
		lightEmission = 0.35,
		drag = 0.4,
	},
	volcano = {
		color = ColorSequence.new(Color3.fromRGB(255, 164, 72), Color3.fromRGB(255, 78, 38)),
		size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(0.5, 0.36), NumberSequenceKeypoint.new(1, 0.08) }),
		transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.18, 0.15), NumberSequenceKeypoint.new(0.82, 0.25), NumberSequenceKeypoint.new(1, 1) }),
		rate = 15,
		speed = NumberRange.new(2.2, 4.8),
		lifetime = NumberRange.new(3.2, 5.4),
		acceleration = Vector3.new(0.8, 3.0, 0.5),
		spreadAngle = Vector2.new(95, 95),
		rotSpeed = NumberRange.new(-90, 90),
		lightEmission = 1.0,
		drag = 0.5,
	},
	crystal = {
		color = ColorSequence.new(Color3.fromRGB(255, 168, 232), Color3.fromRGB(142, 244, 255)),
		size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.14), NumberSequenceKeypoint.new(0.5, 0.38), NumberSequenceKeypoint.new(1, 0.08) }),
		transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.18), NumberSequenceKeypoint.new(0.8, 0.25), NumberSequenceKeypoint.new(1, 1) }),
		rate = 13,
		speed = NumberRange.new(1.4, 3.2),
		lifetime = NumberRange.new(3.8, 6.0),
		acceleration = Vector3.new(0.3, 1.4, 0.3),
		spreadAngle = Vector2.new(110, 110),
		rotSpeed = NumberRange.new(-80, 80),
		lightEmission = 0.95,
		drag = 0.6,
	},
	shadow = {
		color = ColorSequence.new(Color3.fromRGB(178, 138, 255), Color3.fromRGB(78, 238, 214)),
		size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.16), NumberSequenceKeypoint.new(0.5, 0.4), NumberSequenceKeypoint.new(1, 0.1) }),
		transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.22, 0.25), NumberSequenceKeypoint.new(0.82, 0.32), NumberSequenceKeypoint.new(1, 1) }),
		rate = 12,
		speed = NumberRange.new(1.5, 3.0),
		lifetime = NumberRange.new(4.0, 6.2),
		acceleration = Vector3.new(0.2, 1.8, 0.2),
		spreadAngle = Vector2.new(100, 100),
		rotSpeed = NumberRange.new(-70, 70),
		lightEmission = 0.85,
		drag = 0.7,
	},
	celestial = {
		color = ColorSequence.new(Color3.fromRGB(255, 242, 172), Color3.fromRGB(176, 152, 255)),
		size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.16), NumberSequenceKeypoint.new(0.5, 0.42), NumberSequenceKeypoint.new(1, 0.08) }),
		transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.16), NumberSequenceKeypoint.new(0.8, 0.24), NumberSequenceKeypoint.new(1, 1) }),
		rate = 14,
		speed = NumberRange.new(1.8, 3.8),
		lifetime = NumberRange.new(3.8, 6.2),
		acceleration = Vector3.new(0.4, 2.0, 0.4),
		spreadAngle = Vector2.new(100, 100),
		rotSpeed = NumberRange.new(-90, 90),
		lightEmission = 0.95,
		drag = 0.5,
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
local MAX_ACTIVE_DECOR_LIGHTS = UserInputService.TouchEnabled and 28 or 42
local POND_CENTER = Vector3.new(46, 2.2, -22)
local POND_LIFE_CULL_SQ = 160 * 160

local started = false
local activeZone: string? = nil
local activeTweens: { Tween } = {}
local atmospherePart: BasePart? = nil
local atmosphereEmitter: ParticleEmitter? = nil

local BIOME_ZONE_MAP: { [string]: string } = {
	snow = "snow",
	titan = "snow",
	swamp = "swamp",
	desert = "desert",
	volcano = "volcano",
	crystal = "crystal",
	thunder = "shadow",
	shadow = "shadow",
	celestial = "celestial",
	empire = "desert",
}

local function detectZone(pos: Vector3): string
	local d = pos - Config.DIVINE_REALM_CENTER
	if (d.X * d.X + d.Z * d.Z) <= DIVINE_RADIUS_SQ and pos.Y >= 860 then
		return "divine"
	end
	if pos.Z > 0 then
		local region = Regions.atZ(pos.Z)
		if region then
			local mapped = BIOME_ZONE_MAP[region.biome]
			if mapped then return mapped end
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
	local rising = (zone == "divine" or zone == "volcano" or zone == "shadow" or zone == "celestial" or zone == "swamp")
	emitter.EmissionDirection = rising and Enum.NormalId.Top or Enum.NormalId.Bottom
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
	local sunRays = Lighting:FindFirstChild("DK_SunRays")

	if grade and grade:IsA("ColorCorrectionEffect") then
		tweenTarget(grade, preset.grade)
	end
	if atm and atm:IsA("Atmosphere") then
		tweenTarget(atm, preset.atmosphere)
	end
	if bloom and bloom:IsA("BloomEffect") then
		tweenTarget(bloom, preset.bloom)
	end
	if sunRays and sunRays:IsA("SunRaysEffect") and preset.sunRays then
		tweenTarget(sunRays, preset.sunRays)
	end
	applyEmitterPreset(zone)
end

local function cullDecorLights(origin: Vector3)
	local tagged = CollectionService:GetTagged(DECOR_LIGHT_TAG)
	local candidates: { { light: Light, dSq: number } } = {}
	for _, inst in tagged do
		if not inst:IsA("Light") then continue end
		local parent = inst.Parent
		local pos: Vector3? = nil
		if parent and parent:IsA("BasePart") then
			pos = parent.Position
		elseif parent and parent:IsA("Attachment") then
			pos = parent.WorldPosition
		end
		if not pos then
			if inst.Enabled then inst.Enabled = false end
			continue
		end
		local dx = pos.X - origin.X
		local dy = pos.Y - origin.Y
		local dz = pos.Z - origin.Z
		local dSq = dx * dx + dy * dy + dz * dz
		if dSq <= DECOR_LIGHT_CULL_DIST_SQ then
			table.insert(candidates, { light = inst, dSq = dSq })
		else
			if inst.Enabled then inst.Enabled = false end
		end
	end
	table.sort(candidates, function(a, b)
		return a.dSq < b.dSq
	end)
	for i, entry in candidates do
		local shouldEnable = i <= MAX_ACTIVE_DECOR_LIGHTS
		if entry.light.Enabled ~= shouldEnable then
			entry.light.Enabled = shouldEnable
		end
	end
end

-- Lightweight client-only Sanctuary Pond ambient life (3 koi + 2 golden fireflies,
-- single-part CFrame orbits, zero physics/lights, culled >160 studs).
local function startPondAmbientLife()
	local existing = workspace:FindFirstChild("DK_PondAmbientLife")
	if existing then existing:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "DK_PondAmbientLife"
	folder.Parent = workspace

	type PondCritter = { part: Part, radius: number, speed: number, phase: number, yBase: number, bobAmp: number, isKoi: boolean }
	local critters: { PondCritter } = {}
	local specs = {
		{ isKoi = true, radius = 4.6, speed = 0.55, phase = 0.0, yBase = POND_CENTER.Y - 0.55, bobAmp = 0.08, color = Color3.fromRGB(255, 134, 62), size = Vector3.new(0.45, 0.35, 1.35) },
		{ isKoi = true, radius = 6.8, speed = -0.42, phase = 2.1, yBase = POND_CENTER.Y - 0.65, bobAmp = 0.06, color = Color3.fromRGB(255, 232, 168), size = Vector3.new(0.4, 0.32, 1.2) },
		{ isKoi = true, radius = 3.2, speed = 0.72, phase = 4.2, yBase = POND_CENTER.Y - 0.50, bobAmp = 0.07, color = Color3.fromRGB(244, 88, 72), size = Vector3.new(0.38, 0.3, 1.1) },
		{ isKoi = false, radius = 7.4, speed = 0.62, phase = 1.1, yBase = POND_CENTER.Y + 2.4, bobAmp = 0.75, color = Color3.fromRGB(255, 224, 124), size = Vector3.new(0.34, 0.34, 0.34) },
		{ isKoi = false, radius = 5.4, speed = -0.78, phase = 3.6, yBase = POND_CENTER.Y + 3.1, bobAmp = 0.85, color = Color3.fromRGB(178, 255, 212), size = Vector3.new(0.3, 0.3, 0.3) },
	}
	for idx, s in specs do
		local p = Instance.new("Part")
		p.Name = (s.isKoi and "PondKoi_" or "PondFirefly_") .. tostring(idx)
		p.Shape = s.isKoi and Enum.PartType.Block or Enum.PartType.Ball
		p.Size = s.size
		p.Color = s.color
		p.Material = s.isKoi and Enum.Material.SmoothPlastic or Enum.Material.Neon
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.CFrame = CFrame.new(POND_CENTER.X + s.radius, s.yBase, POND_CENTER.Z)
		p.Parent = folder
		table.insert(critters, { part = p, radius = s.radius, speed = s.speed, phase = s.phase, yBase = s.yBase, bobAmp = s.bobAmp, isKoi = s.isKoi })
	end

	RunService.Heartbeat:Connect(function()
		local cam = workspace.CurrentCamera
		if not cam then return end
		local d = cam.CFrame.Position - POND_CENTER
		if (d.X * d.X + d.Y * d.Y + d.Z * d.Z) > POND_LIFE_CULL_SQ then return end
		local t = os.clock()
		for _, c in critters do
			local a = t * c.speed + c.phase
			local nx = POND_CENTER.X + math.cos(a) * c.radius
			local nz = POND_CENTER.Z + math.sin(a) * c.radius
			local ny = c.yBase + math.sin(t * (c.isKoi and 2.4 or 1.8) + c.phase) * c.bobAmp
			if c.isKoi then
				local dir = c.speed >= 0 and 1 or -1
				local tx = nx - math.sin(a) * dir
				local tz = nz + math.cos(a) * dir
				c.part.CFrame = CFrame.lookAt(Vector3.new(nx, ny, nz), Vector3.new(tx, ny, tz))
			else
				c.part.CFrame = CFrame.new(nx, ny, nz)
			end
		end
	end)
end

function BiomeGrade.start()
	if started then return end
	started = true

	startPondAmbientLife()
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
				local rising = (zone == "divine" or zone == "volcano" or zone == "shadow" or zone == "celestial" or zone == "swamp")
				local yOffset = rising and -3 or 14
				atmPart.CFrame = CFrame.new(pos.X, pos.Y + yOffset, pos.Z)
				cullDecorLights(pos)
			end
		end
	end)
end

return BiomeGrade
