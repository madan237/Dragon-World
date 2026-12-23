--!strict
-- Global + per-region lighting with psychology-driven color grading presets.
-- Uses Atmosphere, Bloom, SunRays, ColorCorrection and DepthOfField so every
-- zone and gameplay state has distinct visual mood, tweened smoothly while
-- staying compatible with Sprint 2 `applyEvent` overrides.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Regions = require(ReplicatedStorage.Shared.Regions)

local AtmosphereService = {}

type PresetSpec = {
	clock: number?,
	brightness: number?,
	ambient: string?,
	outdoor: string?,
	fogColor: string?,
	fogStart: number?,
	fogEnd: number?,
	atmDensity: number?,
	atmOffset: number?,
	atmHaze: number?,
	atmGlare: number?,
	atmColor: string?,
	atmDecay: string?,
	bloomIntensity: number?,
	bloomSize: number?,
	bloomThreshold: number?,
	raysIntensity: number?,
	raysSpread: number?,
	saturation: number?,
	contrast: number?,
	ccBrightness: number?,
	tint: string?,
	dofFar: number?,
	dofNear: number?,
	dofFocus: number?,
	dofRadius: number?,
}

-- Psychology-driven grading presets tuned for zone/state transitions.
AtmosphereService.PRESETS = {
	-- Warm golden hour, mild saturation (+0.12), gentle contrast (+0.04) for
	-- relaxation and shop/hub retention.
	HubSafe = {
		clock = 15.2,
		brightness = 2.6,
		ambient = "#4C5E7E",
		outdoor = "#607698",
		fogColor = "#C4E0FF",
		fogStart = 1600,
		fogEnd = 7000,
		atmDensity = 0.24,
		atmOffset = 0.15,
		atmHaze = 1.6,
		atmGlare = 0.28,
		atmColor = "#C4E0FF",
		atmDecay = "#82A5D7",
		bloomIntensity = 0.28,
		bloomSize = 20,
		bloomThreshold = 1.25,
		raysIntensity = 0.07,
		raysSpread = 0.65,
		saturation = 0.14,
		contrast = 0.09,
		ccBrightness = 0.02,
		tint = "#FFFAF2",
		dofFar = 0,
		dofNear = 0,
		dofFocus = 300,
		dofRadius = 200,
	},
	-- Cooler shadow shift, higher contrast (+0.12), tighter Atmosphere density
	-- for heightened alertness in the wilderness.
	WildTension = {
		clock = 15.2,
		brightness = 2.35,
		ambient = "#4C5E7E",
		outdoor = "#607698",
		fogColor = "#B4D2F4",
		fogStart = 1100,
		fogEnd = 4800,
		atmDensity = 0.28,
		atmOffset = 0.16,
		atmHaze = 1.7,
		atmGlare = 0.24,
		atmColor = "#B4D2F4",
		atmDecay = "#7496C8",
		bloomIntensity = 0.30,
		bloomSize = 20,
		bloomThreshold = 1.25,
		raysIntensity = 0.06,
		raysSpread = 0.65,
		saturation = 0.12,
		contrast = 0.12,
		ccBrightness = 0.01,
		tint = "#F4F8FF",
		dofFar = 0.02,
		dofNear = 0,
		dofFocus = 260,
		dofRadius = 170,
	},
	-- Bright, readable high-energy escape grading: keeps terrain clear and
	-- legible while adding crisp contrast and rim bloom (no heavy dimming).
	ChaseAdrenaline = {
		clock = 16.0,
		brightness = 2.05,
		ambient = "#B6A69E",
		outdoor = "#DECBB8",
		fogColor = "#FFE2D2",
		fogStart = 1400,
		fogEnd = 5600,
		atmDensity = 0.18,
		atmOffset = 0.14,
		atmHaze = 0.75,
		atmGlare = 0.38,
		atmColor = "#FFDCC8",
		atmDecay = "#D4A48A",
		bloomIntensity = 0.72,
		bloomSize = 26,
		bloomThreshold = 1.22,
		raysIntensity = 0.12,
		raysSpread = 0.9,
		saturation = 0.14,
		contrast = 0.08,
		ccBrightness = 0.02,
		tint = "#FFF0E6",
		dofFar = 0,
		dofNear = 0,
		dofFocus = 260,
		dofRadius = 180,
	},
	-- Brief golden Bloom + DepthOfField focus burst for egg hatch payoff.
	HatchDopamine = {
		bloomIntensity = 1.25,
		bloomSize = 36,
		bloomThreshold = 0.95,
		raysIntensity = 0.22,
		raysSpread = 1.0,
		saturation = 0.22,
		contrast = 0.1,
		ccBrightness = 0.06,
		tint = "#FFF0C2",
		dofFar = 0.35,
		dofNear = 0.08,
		dofFocus = 28,
		dofRadius = 24,
	},
} :: { [string]: PresetSpec }

local initialized = false
local eventOverrideActive = false
local activeEventSpec: any = nil
local activePresetName = "HubSafe"
local activeTweens: { Tween } = {}
local pulseToken = 0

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

local function cancelTweens()
	for _, tw in activeTweens do
		tw:Cancel()
	end
	table.clear(activeTweens)
end

local function applyProps(target: Instance, props: { [string]: any }, duration: number)
	if next(props) == nil then return end
	if duration <= 0 then
		for k, v in props do
			(target :: any)[k] = v
		end
		return
	end
	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local tw = TweenService:Create(target, info, props)
	table.insert(activeTweens, tw)
	tw:Play()
end

local OWNED_EFFECTS: { [string]: boolean } = {
	DK_Atmosphere = true,
	DK_Bloom = true,
	DK_SunRays = true,
	DK_Grade = true,
	DK_Depth = true,
	DK_Sky = true,
}

local function ensureEffects()
	-- Idempotent cleanup: remove stray duplicate post-FX so effects never stack.
	for _, child in Lighting:GetChildren() do
		if not OWNED_EFFECTS[child.Name] and (
			child:IsA("Atmosphere")
			or child:IsA("BloomEffect")
			or child:IsA("SunRaysEffect")
			or child:IsA("ColorCorrectionEffect")
		) then
			child:Destroy()
		end
	end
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

	ensure("Atmosphere", "DK_Atmosphere")
	ensure("BloomEffect", "DK_Bloom")
	ensure("SunRaysEffect", "DK_SunRays")
	ensure("ColorCorrectionEffect", "DK_Grade")
	ensure("DepthOfFieldEffect", "DK_Depth")
end

local function applySpec(spec: PresetSpec, duration: number, preserveWorldLighting: boolean)
	ensureEffects()
	local lightingProps: { [string]: any } = {}
	if not preserveWorldLighting then
		if spec.clock ~= nil then lightingProps.ClockTime = spec.clock end
		if spec.brightness ~= nil then lightingProps.Brightness = spec.brightness end
		if spec.ambient ~= nil then lightingProps.Ambient = hex(spec.ambient) end
		if spec.outdoor ~= nil then lightingProps.OutdoorAmbient = hex(spec.outdoor) end
		if spec.fogColor ~= nil then lightingProps.FogColor = hex(spec.fogColor) end
		if spec.fogStart ~= nil then lightingProps.FogStart = spec.fogStart end
		if spec.fogEnd ~= nil then lightingProps.FogEnd = spec.fogEnd end
	end
	applyProps(Lighting, lightingProps, duration)

	local atm = Lighting:FindFirstChild("DK_Atmosphere") :: Atmosphere?
	if atm and not preserveWorldLighting then
		local atmProps: { [string]: any } = {}
		if spec.atmDensity ~= nil then atmProps.Density = spec.atmDensity end
		if spec.atmOffset ~= nil then atmProps.Offset = spec.atmOffset end
		if spec.atmHaze ~= nil then atmProps.Haze = spec.atmHaze end
		if spec.atmGlare ~= nil then atmProps.Glare = spec.atmGlare end
		if spec.atmColor ~= nil then atmProps.Color = hex(spec.atmColor) end
		if spec.atmDecay ~= nil then atmProps.Decay = hex(spec.atmDecay) end
		applyProps(atm, atmProps, duration)
	end

	local bloom = Lighting:FindFirstChild("DK_Bloom") :: BloomEffect?
	if bloom then
		local bloomProps: { [string]: any } = {}
		if spec.bloomIntensity ~= nil then bloomProps.Intensity = spec.bloomIntensity end
		if spec.bloomSize ~= nil then bloomProps.Size = spec.bloomSize end
		if spec.bloomThreshold ~= nil then bloomProps.Threshold = spec.bloomThreshold end
		applyProps(bloom, bloomProps, duration)
	end

	local rays = Lighting:FindFirstChild("DK_SunRays") :: SunRaysEffect?
	if rays then
		local rayProps: { [string]: any } = {}
		if spec.raysIntensity ~= nil then rayProps.Intensity = spec.raysIntensity end
		if spec.raysSpread ~= nil then rayProps.Spread = spec.raysSpread end
		applyProps(rays, rayProps, duration)
	end

	local cc = Lighting:FindFirstChild("DK_Grade") :: ColorCorrectionEffect?
	if cc then
		local ccProps: { [string]: any } = {}
		if spec.saturation ~= nil then ccProps.Saturation = spec.saturation end
		if spec.contrast ~= nil then ccProps.Contrast = spec.contrast end
		if spec.ccBrightness ~= nil then ccProps.Brightness = spec.ccBrightness end
		if spec.tint ~= nil then ccProps.TintColor = hex(spec.tint) end
		applyProps(cc, ccProps, duration)
	end

	local dof = Lighting:FindFirstChild("DK_Depth") :: DepthOfFieldEffect?
	if dof then
		local dofProps: { [string]: any } = {}
		if spec.dofFar ~= nil then dofProps.FarIntensity = spec.dofFar end
		if spec.dofNear ~= nil then dofProps.NearIntensity = spec.dofNear end
		if spec.dofFocus ~= nil then dofProps.FocusDistance = spec.dofFocus end
		if spec.dofRadius ~= nil then dofProps.InFocusRadius = spec.dofRadius end
		applyProps(dof, dofProps, duration)
	end
end

function AtmosphereService.init()
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.25
	Lighting.Brightness = 2.6
	Lighting.ClockTime = 15.2
	Lighting.Ambient = Color3.fromRGB(76, 94, 126)
	Lighting.OutdoorAmbient = Color3.fromRGB(96, 118, 152)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 240, 214)
	Lighting.ColorShift_Bottom = Color3.fromRGB(48, 62, 88)
	Lighting.EnvironmentDiffuseScale = 0.65
	Lighting.EnvironmentSpecularScale = 0.45
	Lighting.ExposureCompensation = 0
	Lighting.GeographicLatitude = 12
	ensureEffects()
	if not initialized then
		initialized = true
		applySpec(AtmosphereService.PRESETS.HubSafe, 0, false)
	end
end

-- Smoothly transition to a psychology-driven grading preset. Respects active
-- Sprint 2 event lighting overrides unless `forceOverride` is true.
function AtmosphereService.applyPreset(presetName: string, duration: number?, forceOverride: boolean?): boolean
	local spec = AtmosphereService.PRESETS[presetName]
	if not spec then return false end
	if not initialized then AtmosphereService.init() end
	if eventOverrideActive and not forceOverride then
		activePresetName = presetName
		return false
	end
	cancelTweens()
	activePresetName = presetName
	local tweenTime = if duration ~= nil then math.max(0, duration) else 0.85
	applySpec(spec, tweenTime, false)
	return true
end

-- Bright species-matched escape tint: keeps terrain bright while subtly
-- tinting bloom/atmosphere/grade toward the stolen egg's species palette.
function AtmosphereService.applyEscapeTint(speciesColor: Color3, duration: number?): boolean
	if not initialized then AtmosphereService.init() end
	if eventOverrideActive then return false end
	local tweenTime = if duration ~= nil then math.max(0, duration) else 0.55
	local brightTint = Color3.new(1, 1, 1):Lerp(speciesColor, 0.24)
	local atmTint = Color3.new(1, 1, 1):Lerp(speciesColor, 0.35)
	local cc = Lighting:FindFirstChild("DK_Grade") :: ColorCorrectionEffect?
	if cc then
		applyProps(cc, { TintColor = brightTint, Saturation = 0.16, Contrast = 0.08, Brightness = 0.03 }, tweenTime)
	end
	local atm = Lighting:FindFirstChild("DK_Atmosphere") :: Atmosphere?
	if atm then
		applyProps(atm, { Color = atmTint, Decay = speciesColor:Lerp(Color3.new(1, 1, 1), 0.45), Density = 0.18 }, tweenTime)
	end
	return true
end

-- Triggers the brief golden Bloom + DepthOfField HatchDopamine burst, then
-- smoothly restores the previous preset or active Sprint 2 event lighting.
function AtmosphereService.pulseHatchDopamine(holdSeconds: number?, inSeconds: number?, outSeconds: number?)
	if not initialized then AtmosphereService.init() end
	pulseToken += 1
	local myToken = pulseToken
	local fadeIn = if inSeconds ~= nil then math.max(0.05, inSeconds) else 0.25
	local hold = if holdSeconds ~= nil then math.max(0.1, holdSeconds) else 0.9
	local fadeOut = if outSeconds ~= nil then math.max(0.1, outSeconds) else 0.75

	cancelTweens()
	-- Only touch grading/bloom/DoF so active Sprint 2 event sky/clock stay intact.
	applySpec(AtmosphereService.PRESETS.HatchDopamine, fadeIn, true)

	task.delay(fadeIn + hold, function()
		if pulseToken ~= myToken then return end
		cancelTweens()
		if eventOverrideActive and activeEventSpec then
			AtmosphereService.applyEvent(activeEventSpec)
		else
			local restoreSpec = AtmosphereService.PRESETS[activePresetName] or AtmosphereService.PRESETS.HubSafe
			applySpec(restoreSpec, fadeOut, false)
		end
	end)
end

function AtmosphereService.applyHub(duration: number?)
	if not initialized then AtmosphereService.init() end
	eventOverrideActive = false
	activeEventSpec = nil
	activePresetName = "HubSafe"
	cancelTweens()
	local tweenTime = if duration ~= nil then math.max(0, duration) else 0
	applySpec(AtmosphereService.PRESETS.HubSafe, tweenTime, false)
end

function AtmosphereService.applyRegion(regionId: number, duration: number?)
	if not initialized then AtmosphereService.init() end
	if eventOverrideActive then return end
	local region = Regions.get(regionId)
	local l = region.lighting
	local wild = AtmosphereService.PRESETS.WildTension
	cancelTweens()
	activePresetName = "WildTension"
	local tweenTime = if duration ~= nil then math.max(0, duration) else 0.75

	-- Blend region biome lighting with WildTension's cooler shadow contrast
	-- and tighter Atmosphere density.
	local blended: PresetSpec = {
		clock = l.clock,
		brightness = l.brightness,
		ambient = l.ambient,
		outdoor = l.outdoor,
		fogColor = l.fogColor,
		fogStart = l.fogStart,
		fogEnd = l.fogEnd,
		atmDensity = math.max(l.density or 0.24, wild.atmDensity or 0.32),
		atmHaze = l.haze,
		atmColor = l.fogColor,
		atmDecay = l.fogColor,
		bloomIntensity = l.bloom,
		bloomSize = wild.bloomSize,
		bloomThreshold = wild.bloomThreshold,
		saturation = wild.saturation,
		contrast = wild.contrast,
		ccBrightness = wild.ccBrightness,
		tint = l.tint,
		dofFar = wild.dofFar,
		dofNear = wild.dofNear,
		dofFocus = wild.dofFocus,
		dofRadius = wild.dofRadius,
	}
	applySpec(blended, tweenTime, false)
	local atm = Lighting:FindFirstChild("DK_Atmosphere") :: Atmosphere?
	if atm and l.tint and l.fogColor then
		applyProps(atm, { Decay = hex(l.tint):Lerp(hex(l.fogColor), 0.4) }, tweenTime)
	end
end

-- Sprint 2 global mutation event lighting override. Applies immediately so
-- server-authoritative event transitions and acceptance checks stay exact.
function AtmosphereService.applyEvent(lightingSpec: any)
	if type(lightingSpec) ~= "table" then return end
	if not initialized then AtmosphereService.init() end
	cancelTweens()
	eventOverrideActive = true
	activeEventSpec = lightingSpec

	Lighting.ClockTime = lightingSpec.clock or Lighting.ClockTime
	Lighting.Brightness = lightingSpec.brightness or Lighting.Brightness
	if lightingSpec.ambient then Lighting.Ambient = hex(lightingSpec.ambient) end
	if lightingSpec.outdoor then Lighting.OutdoorAmbient = hex(lightingSpec.outdoor) end
	if lightingSpec.fogColor then Lighting.FogColor = hex(lightingSpec.fogColor) end
	if lightingSpec.fogStart then Lighting.FogStart = lightingSpec.fogStart end
	if lightingSpec.fogEnd then Lighting.FogEnd = lightingSpec.fogEnd end
	local atm = Lighting:FindFirstChild("DK_Atmosphere") :: Atmosphere?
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
	local bloom = Lighting:FindFirstChild("DK_Bloom") :: BloomEffect?
	if bloom and lightingSpec.bloom then
		bloom.Intensity = lightingSpec.bloom
	end
	local cc = Lighting:FindFirstChild("DK_Grade") :: ColorCorrectionEffect?
	if cc then
		if lightingSpec.tint then cc.TintColor = hex(lightingSpec.tint) end
		cc.Saturation = 0.32
		cc.Contrast = 0.14
	end
	local dof = Lighting:FindFirstChild("DK_Depth") :: DepthOfFieldEffect?
	if dof then
		dof.FarIntensity = 0
		dof.NearIntensity = 0
	end
end

function AtmosphereService.clearEvent(duration: number?)
	eventOverrideActive = false
	activeEventSpec = nil
	local targetPreset = AtmosphereService.PRESETS[activePresetName] and activePresetName or "HubSafe"
	AtmosphereService.applyPreset(targetPreset, duration or 0.75, true)
end

function AtmosphereService.getState(): { activePreset: string, eventOverrideActive: boolean }
	return {
		activePreset = activePresetName,
		eventOverrideActive = eventOverrideActive,
	}
end

return AtmosphereService
