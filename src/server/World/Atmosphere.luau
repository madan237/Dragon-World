--!strict
-- Global + per-region lighting. Uses Atmosphere, Bloom, SunRays and ColorCorrection
-- so every biome has its own air, not just its own palette. Runs on the server
-- once; Lighting replicates to every client.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Regions = require(ReplicatedStorage.Shared.Regions)

local AtmosphereService = {}

local function hex(s: string): Color3
	return Color3.fromHex(s)
end

local function ensure(className: string, name: string): Instance
	local existing = Lighting:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	if existing then existing:Destroy() end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = Lighting
	return inst
end

function AtmosphereService.init()
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.35
	Lighting.EnvironmentDiffuseScale = 0.42
	Lighting.EnvironmentSpecularScale = 0.5
	Lighting.ExposureCompensation = 0.12
	Lighting.Brightness = 2.3
	Lighting.Ambient = hex("#8B93A8")
	Lighting.OutdoorAmbient = hex("#B9C6DA")
	Lighting.ClockTime = 15.4
	Lighting.GeographicLatitude = 12

	local atm = ensure("Atmosphere", "DK_Atmosphere") :: Atmosphere
	atm.Density = 0.32
	atm.Offset = 0.28
	atm.Color = hex("#CBD8E8")
	atm.Decay = hex("#8FA0C0")
	atm.Glare = 0.12
	atm.Haze = 1.7

	local bloom = ensure("BloomEffect", "DK_Bloom") :: BloomEffect
	bloom.Intensity = 0.55
	bloom.Size = 28
	bloom.Threshold = 1.05

	local rays = ensure("SunRaysEffect", "DK_SunRays") :: SunRaysEffect
	rays.Intensity = 0.035
	rays.Spread = 0.85

	local cc = ensure("ColorCorrectionEffect", "DK_Grade") :: ColorCorrectionEffect
	cc.Brightness = 0.015
	cc.Contrast = 0.06
	cc.Saturation = 0.14
	cc.TintColor = hex("#FFF7EA")

	local blur = ensure("DepthOfFieldEffect", "DK_Depth") :: DepthOfFieldEffect
	blur.FarIntensity = 0.06
	blur.FocusDistance = 90
	blur.InFocusRadius = 40
	blur.NearIntensity = 0
end

function AtmosphereService.applyHub()
	AtmosphereService.init()
	Lighting.ClockTime = 15.4
	Lighting.Brightness = 2.3
	Lighting.Ambient = hex("#8B93A8")
	Lighting.OutdoorAmbient = hex("#B9C6DA")
	Lighting.FogColor = hex("#CFE3F2")
	Lighting.FogStart = 420
	Lighting.FogEnd = 2600
	local atm = Lighting:FindFirstChild("DK_Atmosphere") :: Atmosphere
	if atm then
		atm.Color = hex("#CBD8E8")
		atm.Decay = hex("#8FA0C0")
		atm.Haze = 1.7
		atm.Density = 0.32
	end
end

function AtmosphereService.applyRegion(regionId: number)
	AtmosphereService.init()
	local region = Regions.get(regionId)
	local l = region.lighting
	Lighting.ClockTime = l.clock
	Lighting.Brightness = l.brightness
	Lighting.Ambient = hex(l.ambient)
	Lighting.OutdoorAmbient = hex(l.outdoor)
	Lighting.FogColor = hex(l.fogColor)
	Lighting.FogStart = l.fogStart
	Lighting.FogEnd = l.fogEnd
	local atm = Lighting:FindFirstChild("DK_Atmosphere") :: Atmosphere
	if atm then
		atm.Haze = l.haze
		atm.Density = l.density
		atm.Color = hex(l.fogColor)
		atm.Decay = hex(l.tint):Lerp(hex(l.fogColor), 0.4)
	end
	local bloom = Lighting:FindFirstChild("DK_Bloom") :: BloomEffect
	if bloom then
		bloom.Intensity = l.bloom
	end
	local cc = Lighting:FindFirstChild("DK_Grade") :: ColorCorrectionEffect
	if cc then
		cc.TintColor = hex(l.tint)
	end
end

return AtmosphereService
