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
	Lighting.ShadowSoftness = 0.25
	Lighting.EnvironmentDiffuseScale = 0.55
	Lighting.EnvironmentSpecularScale = 0.6
	Lighting.ExposureCompensation = -0.12
	Lighting.Brightness = 2.0
	Lighting.Ambient = hex("#A0AECE")
	Lighting.OutdoorAmbient = hex("#C8D6EC")
	Lighting.ClockTime = 14.2
	Lighting.GeographicLatitude = 12
	Lighting.FogStart = 1600
	Lighting.FogEnd = 7000
	Lighting.FogColor = hex("#D8ECFF")

	-- Skybox: the classic six-face sky gives the horizon real clouds and a
	-- gradient instead of a flat cyan void, and makes the sun rays read.
	local sky = ensure("Sky", "DK_Sky") :: Sky
	sky.SkyboxBk = "rbxasset://textures/sky/sky512_bk.tex"
	sky.SkyboxDn = "rbxasset://textures/sky/sky512_dn.tex"
	sky.SkyboxFt = "rbxasset://textures/sky/sky512_ft.tex"
	sky.SkyboxLf = "rbxasset://textures/sky/sky512_lf.tex"
	sky.SkyboxRt = "rbxasset://textures/sky/sky512_rt.tex"
	sky.SkyboxUp = "rbxasset://textures/sky/sky512_up.tex"
	sky.SunAngularSize = 14
	sky.MoonAngularSize = 10
	sky.StarCount = 0
	sky.CelestialBodiesShown = true

	-- Clear candy-blue sky: thin atmosphere, almost no haze so colours stay
	-- saturated at distance the way the reference build does.
	local atm = ensure("Atmosphere", "DK_Atmosphere") :: Atmosphere
	atm.Density = 0.16
	atm.Offset = 0.12
	atm.Color = hex("#C9E4FF")
	atm.Decay = hex("#9FC6F2")
	atm.Glare = 0.3
	atm.Haze = 0.55

	-- Balanced bloom: high enough threshold that white dragon bodies stay
	-- crisp, low enough that gold trim, runes and star flares glow cleanly.
	local bloom = ensure("BloomEffect", "DK_Bloom") :: BloomEffect
	bloom.Intensity = 0.55
	bloom.Size = 22
	bloom.Threshold = 1.4

	local rays = ensure("SunRaysEffect", "DK_SunRays") :: SunRaysEffect
	rays.Intensity = 0.08
	rays.Spread = 0.9

	local cc = ensure("ColorCorrectionEffect", "DK_Grade") :: ColorCorrectionEffect
	cc.Brightness = 0
	cc.Contrast = 0.18
	cc.Saturation = 0.18
	cc.TintColor = hex("#FFF9F0")

	local blur = ensure("DepthOfFieldEffect", "DK_Depth") :: DepthOfFieldEffect
	blur.FarIntensity = 0
	blur.FocusDistance = 300
	blur.InFocusRadius = 200
	blur.NearIntensity = 0
end

function AtmosphereService.applyHub()
	AtmosphereService.init()
	Lighting.ClockTime = 14.2
	Lighting.Brightness = 2.0
	Lighting.Ambient = hex("#A0AECE")
	Lighting.OutdoorAmbient = hex("#C8D6EC")
	Lighting.FogColor = hex("#D8ECFF")
	Lighting.FogStart = 1600
	Lighting.FogEnd = 7000
	local atm = Lighting:FindFirstChild("DK_Atmosphere") :: Atmosphere
	if atm then
		atm.Color = hex("#C9E4FF")
		atm.Decay = hex("#9FC6F2")
		atm.Haze = 0.45
		atm.Density = 0.14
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
		cc.Saturation = 0.3
		cc.Contrast = 0.09
	end
end

function AtmosphereService.applyEvent(lightingSpec: any)
	if type(lightingSpec) ~= "table" then return end
	AtmosphereService.init()
	Lighting.ClockTime = lightingSpec.clock or Lighting.ClockTime
	Lighting.Brightness = lightingSpec.brightness or Lighting.Brightness
	if lightingSpec.ambient then Lighting.Ambient = hex(lightingSpec.ambient) end
	if lightingSpec.outdoor then Lighting.OutdoorAmbient = hex(lightingSpec.outdoor) end
	if lightingSpec.fogColor then Lighting.FogColor = hex(lightingSpec.fogColor) end
	if lightingSpec.fogStart then Lighting.FogStart = lightingSpec.fogStart end
	if lightingSpec.fogEnd then Lighting.FogEnd = lightingSpec.fogEnd end
	local atm = Lighting:FindFirstChild("DK_Atmosphere") :: Atmosphere
	if atm then
		if lightingSpec.haze then atm.Haze = lightingSpec.haze end
		if lightingSpec.density then atm.Density = lightingSpec.density end
		if lightingSpec.fogColor then
			atm.Color = hex(lightingSpec.fogColor)
			if lightingSpec.tint then
				atm.Decay = hex(lightingSpec.tint):Lerp(hex(lightingSpec.fogColor), 0.4)
			end
		end
	end
	local bloom = Lighting:FindFirstChild("DK_Bloom") :: BloomEffect
	if bloom and lightingSpec.bloom then
		bloom.Intensity = lightingSpec.bloom
	end
	local cc = Lighting:FindFirstChild("DK_Grade") :: ColorCorrectionEffect
	if cc then
		if lightingSpec.tint then cc.TintColor = hex(lightingSpec.tint) end
		cc.Saturation = 0.32
		cc.Contrast = 0.14
	end
end

return AtmosphereService
