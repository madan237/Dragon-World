--!strict
-- BiomeGrade.luau — Lightweight 0.5s client biome color-grading controller.
-- Smoothly tweens DK_Grade, DK_Atmosphere, and DK_Bloom on zone transitions
-- (Hub/Emerald default, Region 6 Snow alpine grade, DK_DivineRealm mythic grade).

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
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

local TWEEN_INFO = TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
local DIVINE_RADIUS_SQ = 280 * 280

local started = false
local activeZone: string? = nil
local activeTweens: { Tween } = {}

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
end

function BiomeGrade.start()
	if started then return end
	started = true

	local localPlayer = Players.LocalPlayer
	task.spawn(function()
		while true do
			task.wait(0.5)
			local char = localPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local zone = detectZone(root.Position)
				if zone ~= activeZone then
					activeZone = zone
					applyZone(zone)
				end
			end
		end
	end)
end

return BiomeGrade
