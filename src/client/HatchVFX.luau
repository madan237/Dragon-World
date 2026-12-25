--!strict
-- Egg-hatch cinematic (client only). The server decides when a hatch happens
-- and sends the hatchery position with the "hatched" event; this module plays
-- the timed sequence:
--
--   0.0-2.0s  charge: egg rattles harder every 0.25s, inward elemental motes,
--             contracting ground rings, crackling arcs, camera FOV squeezes
--   2.0-3.5s  lift: egg rises 5 studs, spins, glows; charge orb grows behind
--             it, more arcs/motes, rumble shake builds
--   3.5-4.5s  overload: white-hot sphere + light flicker, dense motes/arcs,
--             fast contracting rings, growing camera rumble
--   4.5s      shatter: anime impact frame (brief desaturated high-contrast
--             flash -> colours flood back), white/coloured screen flash, FOV
--             punch, desat/bloom grade, staggered shockwave rings, scorch,
--             double elemental pillar, crossing slashes, crystal shards,
--             radial arcs + sky lightning, newborn dragon with Highlight,
--             orbiting energy rings and aura
--   cleanup   every temporary part, light, particle, tween-driven effect and
--             connection is torn down; FOV is restored; nothing outlives
--             HATCH_GLOW_SECONDS / HATCH_REVEAL_SECONDS
--
-- Particle textures are Roblox built-ins (rbxasset://...) so no asset upload
-- is required. Sound roles come from Shared.SoundBank (Studio-verified, free
-- Creator Store audio played by id): rattle, accelerating cracks, power charge,
-- shell burst + hatch sound, then a newborn dragon chirp.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Eggs = require(Shared.Eggs)
local Elements = require(Shared.Elements)
local Models = require(Shared.Models)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local Species = require(Shared.Species)
local Sfx = require(script.Parent.Sfx)
local AudioSpatial = require(script.Parent.AudioSpatial)
local Juice = require(script.Parent.Juice)
local Render = require(script.Parent.Render)
local Vfx = require(script.Parent.Vfx)

local VFX = Config.VFX

local SPARK_TEX = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEX = "rbxasset://textures/particles/smoke_main.dds"

local WHITE = Color3.fromRGB(255, 255, 255)
local FLAME = Color3.fromRGB(255, 150, 40)
local EMBER = Color3.fromRGB(255, 220, 120)
local DUST = Color3.fromRGB(212, 198, 176)

local HatchVFX = {}

local SIZE_WEIGHT: { [string]: number } = {
	Tiny = 0.0,
	Small = 0.08,
	Medium = 0.2,
	Large = 0.42,
	Titan = 0.7,
	Colossal = 0.95,
}

type Run = {
	connName: string,
	t0: number,
	speciesId: string,
	baseCFrame: CFrame,
	baseFov: number,
	energy: Color3,
	energy2: Color3,
	rarityColor: Color3,
	tier: number,
	weight: number,
	pulseScale: number,
	q: number,
	folder: Folder,
	anchor: BasePart,
	eggModel: Model,
	eggHL: Highlight,
	glow: BasePart,
	sphere: BasePart,
	sphereLight: PointLight,
	moteVol: BasePart,
	motes: ParticleEmitter,
	liftDone: boolean,
	chargeDone: boolean,
	shatterDone: boolean,
	done: boolean,
	nextRing: number,
	nextArc: number,
	nextDust: number,
	nextRumble: number,
	nextCrack: number,
}

local active: Run? = nil

local function rand(a: number, b: number): number
	return a + math.random() * (b - a)
end

local function colorSeq(a: Color3, b: Color3): ColorSequence
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, a),
		ColorSequenceKeypoint.new(1, b),
	})
end

local function tempPart(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

-- Rising neon energy pillar around the burst.
local function energyPillar(position: Vector3, angle: number, color: Color3)
	local p = position + Vector3.new(math.cos(angle) * 4.5, 1, math.sin(angle) * 4.5)
	local pillar = tempPart(
		Vector3.new(1.6, 1.6, 1.6),
		CFrame.new(p) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		Enum.Material.Neon
	)
	pillar.Transparency = 0.1
	pillar.Parent = workspace
	TweenService:Create(
		pillar,
		TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(16, 0.7, 0.7),
			Transparency = 1,
			CFrame = CFrame.new(p + Vector3.new(0, 7, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		}
	):Play()
	Debris:AddItem(pillar, 1.3)
end

-- Contracting charge ring: a ring of thin neon segments that closes in on the
-- egg while brightening, then fades. Parented to the run folder so finish()
-- always tears it down.
local function contractRing(folder: Folder, position: Vector3, color: Color3, fromD: number, toD: number, life: number, thickness: number, q: number)
	local n = (q < 1) and 12 or 16
	local segs: { BasePart } = {}
	local angles: { number } = {}
	for i = 1, n do
		local a = (i - 1) / n * math.pi * 2
		local seg = tempPart(Vector3.new(thickness, thickness * 0.55, 0.4), CFrame.new(position), color, Enum.Material.Neon)
		seg.Transparency = 0.1
		seg.Parent = folder
		segs[i] = seg
		angles[i] = a
	end
	local t0 = os.clock()
	task.spawn(function()
		while true do
			local p = (os.clock() - t0) / life
			if p >= 1 or not folder.Parent then break end
			local eased = 1 - (1 - p) * (1 - p)
			local radius = (fromD + (toD - fromD) * eased) * 0.5
			local chord = math.max(0.15, 2 * radius * math.sin(math.pi / n) * 1.12)
			local fade = math.clamp((p - 0.6) / 0.4, 0, 1)
			local trans = 0.08 + fade * 0.92
			for i = 1, n do
				local a = angles[i]
				local pos = position + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
				local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
				local seg = segs[i]
				seg.Size = Vector3.new(thickness, thickness * 0.55, chord)
				seg.CFrame = CFrame.lookAt(pos, pos + tangent)
				seg.Transparency = trans
			end
			RunService.Heartbeat:Wait()
		end
		for _, seg in segs do
			if seg.Parent then seg:Destroy() end
		end
	end)
end

-- Jagged Beam arc between two world points, faded by shrinking Width0/Width1
-- (Beam.Transparency is a NumberSequence and cannot be tweened directly).
local function spawnArc(anchor: BasePart, from: Vector3, to: Vector3, color: Color3, width: number, life: number)
	local a0 = Instance.new("Attachment")
	a0.Parent = anchor
	a0.WorldPosition = from
	local a1 = Instance.new("Attachment")
	a1.Parent = anchor
	a1.WorldPosition = to
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = colorSeq(WHITE:Lerp(color, 0.25), color:Lerp(WHITE, 0.55))
	beam.Texture = SPARK_TEX
	beam.TextureSpeed = 5
	beam.TextureLength = 2.5
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Segments = 12
	beam.Width0 = width
	beam.Width1 = width * 0.45
	beam.CurveSize0 = rand(-2.5, 2.5)
	beam.CurveSize1 = rand(-2.5, 2.5)
	beam.Parent = anchor
	TweenService:Create(beam, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Width0 = 0,
		Width1 = 0,
	}):Play()
	Debris:AddItem(beam, life + 0.05)
	Debris:AddItem(a0, life + 0.05)
	Debris:AddItem(a1, life + 0.05)
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < life * 0.8 and a1.Parent and beam.Parent do
			a1.WorldPosition = to + Vector3.new(rand(-0.7, 0.7), rand(-0.7, 0.7), rand(-0.7, 0.7))
			beam.CurveSize0 = rand(-4, 4)
			beam.CurveSize1 = rand(-4, 4)
			task.wait(0.045)
		end
	end)
end

-- Sculpted Blender Egg_* model routed via Models.egg (aligned with Ticket #1
-- size-tier thresholds), falling back cleanly to a layered 3-sphere shell if
-- no Blender/sculpted mesh is available.
local function buildEgg(folder: Folder, cf: CFrame, shell: Color3, accent: Color3, eggHeight: number): (Model, Highlight)
	local model = Instance.new("Model")
	model.Name = "DK_HatchEgg"
	local routedHeight = (eggHeight > 8.05) and math.min(eggHeight, 8.5) or math.max(1.0, eggHeight)
	local bottomCenter = cf.Position - Vector3.new(0, routedHeight * 0.5, 0)
	local sculpted = Models.egg(model, bottomCenter, routedHeight, shell, false)
	if not sculpted then
		local s = math.clamp(routedHeight / 3.8, 0.45, 1.8)
		local function orb(offset: Vector3, d: number, color: Color3, material: Enum.Material)
			local p = tempPart(Vector3.new(d * s, d * s, d * s), cf * CFrame.new(offset * s), color, material)
			p.Shape = Enum.PartType.Ball
			p.Parent = model
			return p
		end
		orb(Vector3.new(0, -0.35, 0), 4.2, shell, Enum.Material.Granite)
		orb(Vector3.new(0, 1.05, 0), 3.1, shell, Enum.Material.Granite)
		orb(Vector3.new(0, 2.0, 0), 1.9, shell:Lerp(accent, 0.25), Enum.Material.Granite)
		local spots = {
			Vector3.new(1.72, 0.15, 0.85),
			Vector3.new(-1.72, 0.45, 0.8),
			Vector3.new(0.95, -1.1, 1.65),
			Vector3.new(-1.0, -0.75, 1.65),
			Vector3.new(0.9, 0.9, 1.55),
			Vector3.new(-0.8, 1.2, 1.4),
			Vector3.new(0.0, 1.85, 1.4),
		}
		for i, pos in spots do
			local d = 0.52 - (i % 3) * 0.07
			local spot = orb(pos, d, accent, Enum.Material.Neon)
			spot.Transparency = 0.15
		end
	end
	model.WorldPivot = cf
	model.Parent = folder
	local hl = Instance.new("Highlight")
	hl.FillColor = shell
	hl.OutlineColor = WHITE
	hl.FillTransparency = 0.55
	hl.OutlineTransparency = 0.15
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = model
	return model, hl
end

-- Anime impact grade at shatter: a brief desaturated, high-contrast, bright
-- "hit frame" snaps into a saturated elemental colour grade + bloom, then
-- eases back over HATCH_GLOW_SECONDS.
local function glowFlash(color: Color3, tier: number)
	for _, old in Lighting:GetChildren() do
		if old.Name == "DK_HatchBloom" or old.Name == "DK_HatchColor" or old.Name == "DK_HatchImpact" then
			old:Destroy()
		end
	end
	local bloom = Instance.new("BloomEffect")
	bloom.Name = "DK_HatchBloom"
	bloom.Intensity = 0
	bloom.Size = 44
	bloom.Threshold = 0.85
	bloom.Parent = Lighting
	TweenService:Create(bloom, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Intensity = 0.85 + tier * 0.04,
	}):Play()
	task.delay(0.22, function()
		if bloom.Parent then
			TweenService:Create(bloom, TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Intensity = 0.24,
			}):Play()
		end
	end)

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "DK_HatchColor"
	cc.Saturation = 0.1
	cc.Contrast = 0.05
	cc.Brightness = 0.02
	cc.Parent = Lighting
	TweenService:Create(cc, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Saturation = 0.24 + tier * 0.03,
		Contrast = 0.05,
		Brightness = 0.0,
		TintColor = color:Lerp(WHITE, 0.86),
	}):Play()

	local impact = Instance.new("ColorCorrectionEffect")
	impact.Name = "DK_HatchImpact"
	impact.Saturation = -1
	impact.Contrast = 0.6
	impact.Brightness = 0.12
	impact.TintColor = color:Lerp(WHITE, 0.75)
	impact.Parent = Lighting
	task.delay(0.07, function()
		if not impact.Parent then return end
		TweenService:Create(impact, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Saturation = 0,
			Contrast = 0,
			Brightness = 0,
		}):Play()
		task.delay(0.25, function()
			impact:Destroy()
		end)
	end)

	task.delay(VFX.HATCH_GLOW_SECONDS, function()
		if bloom.Parent then
			TweenService:Create(bloom, TweenInfo.new(0.8), { Intensity = 0 }):Play()
		end
		if cc.Parent then
			TweenService:Create(cc, TweenInfo.new(0.8), {
				Saturation = 0,
				Contrast = 0,
				Brightness = 0,
				TintColor = WHITE,
			}):Play()
		end
		task.delay(0.9, function()
			bloom:Destroy()
			cc:Destroy()
		end)
	end)
end

-- Two tilted glowing rings built from neon segments (not solid discs) that
-- orbit the newborn dragon, then fade. Debris-cleaned as a backup.
local function orbitRings(position: Vector3, colorA: Color3, colorB: Color3, seconds: number)
	local folder = Instance.new("Folder")
	folder.Name = "DK_HatchOrbit"
	folder.Parent = Workspace
	Debris:AddItem(folder, seconds + 0.5)

	local function ringModel(diameter: number, thickness: number, color: Color3, transparency: number): (Model, { BasePart })
		local m = Instance.new("Model")
		m.Name = "OrbitRing"
		local radius = diameter * 0.5
		local n = 16
		local segs: { BasePart } = {}
		for i = 1, n do
			local a = (i - 1) / n * math.pi * 2
			local pos = Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			local cf = CFrame.lookAt(pos, pos + tangent)
			local seg = tempPart(
				Vector3.new(thickness, thickness * 0.55, 2 * radius * math.sin(math.pi / n) * 1.05),
				cf,
				color,
				Enum.Material.Neon
			)
			seg.Transparency = transparency
			seg.Parent = m
			segs[i] = seg
		end
		m.WorldPivot = CFrame.new()
		m.Parent = folder
		return m, segs
	end
	local ringA, segsA = ringModel(9.4, 0.34, colorA, 0.12)
	local ringB, segsB = ringModel(7.4, 0.28, colorB, 0.14)
	task.spawn(function()
		local t0 = os.clock()
		while true do
			local t = os.clock() - t0
			if t >= seconds or not folder.Parent then break end
			local c = position + Vector3.new(0, math.sin(t * 2.2) * 0.35, 0)
			local fade = math.clamp((t - (seconds - 0.55)) / 0.55, 0, 1)
			ringA:PivotTo(CFrame.new(c) * CFrame.Angles(0.55, t * 2.4, 0.15))
			ringB:PivotTo(CFrame.new(c) * CFrame.Angles(-0.5, -t * 3.3, -0.25))
			for _, seg in segsA do seg.Transparency = 0.12 + fade * 0.88 end
			for _, seg in segsB do seg.Transparency = 0.2 + fade * 0.8 end
			RunService.Heartbeat:Wait()
		end
		if folder.Parent then folder:Destroy() end
	end)
end

-- Spawn the newborn dragon at the burst point: a temporary procedural rig
-- (the same rigs Render builds for guardians/display) highlighted in the
-- element colour, with orbiting rings, a reveal pulse and extra aura, removed
-- after HATCH_REVEAL_SECONDS.
local function revealDragon(position: Vector3, speciesId: string, energy: Color3, energy2: Color3, deepColor: Color3, rarityColor: Color3, tier: number, weight: number, q: number)
	local root = tempPart(Vector3.new(1, 1, 1), CFrame.new(position + Vector3.new(0, 3, 0)), WHITE, Enum.Material.SmoothPlastic)
	root.Name = "HatchRevealRoot"
	root.Transparency = 1
	root.Parent = workspace

	local rig = Render.buildRig(root, speciesId, 1.2, false)
	if not rig then
		root:Destroy()
		return
	end

	-- Crisp rim-highlight pop so the newborn dragon stands out cleanly against
	-- Hub stone/grass lighting, settling into a rarity-scaled rim glow and then
	-- fading out completely after HATCH_REVEAL_SECONDS (zero permanent clutter).
	local hl = Instance.new("Highlight")
	hl.FillColor = WHITE:Lerp(rarityColor, 0.35)
	hl.OutlineColor = WHITE
	hl.FillTransparency = 0.22
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = rig.model
	TweenService:Create(
		hl,
		TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			FillColor = energy,
			OutlineColor = rarityColor:Lerp(WHITE, 0.25),
			FillTransparency = math.clamp(0.76 - weight * 0.12, 0.52, 0.76),
			OutlineTransparency = 0.06,
		}
	):Play()

	local rimLight = Instance.new("PointLight")
	rimLight.Color = rarityColor:Lerp(WHITE, 0.4)
	rimLight.Brightness = math.clamp(1.6 + weight * 1.1, 1.6, 3.6)
	rimLight.Range = math.clamp(14 + weight * 6, 14, 18)
	rimLight.Shadows = false
	rimLight.Parent = root

	local c = root.CFrame.Position
	orbitRings(c + Vector3.new(0, 1.8, 0), rarityColor:Lerp(WHITE, 0.18), deepColor, 3.4)
	Vfx.ring(c + Vector3.new(0, 0.2, 0), rarityColor, 4.2 + weight * 0.8, { duration = 0.95, grow = 4.4 })
	Vfx.burst(c + Vector3.new(0, 3.4, 0), rarityColor:Lerp(energy2, 0.4), {
		count = math.floor((22 + tier * 2 + weight * 10) * q),
		speedMin = 4,
		speedMax = 14 + weight * 3,
		size = 0.9 + weight * 0.18,
		lifetime = 0.9,
		drag = 1.4,
	})

	task.delay(VFX.HATCH_REVEAL_SECONDS, function()
		if hl.Parent then
			TweenService:Create(
				hl,
				TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ FillTransparency = 1, OutlineTransparency = 1 }
			):Play()
		end
		if rimLight.Parent then
			TweenService:Create(
				rimLight,
				TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Brightness = 0 }
			):Play()
		end
		task.delay(1.0, function()
			Render.remove(root)
			if root.Parent then root:Destroy() end
		end)
	end)
end

-- Full teardown: disconnect the driver, restore FOV, destroy the run folder
-- (egg, charge orb, glow, motes, rings, arcs, anchor).
local function finish(run: Run)
	if run.done then return end
	run.done = true
	RunService:UnbindFromRenderStep(run.connName)
	local cam = Workspace.CurrentCamera
	if cam and (active == run or active == nil) then
		cam.FieldOfView = run.baseFov
	end
	if run.folder.Parent then run.folder:Destroy() end
	if active == run then active = nil end
end

-- Start the cinematic at the hatchery position for the given species.
-- True while the hatch cinematic owns the camera FOV, so other camera effects
-- (sprint FOV in StealFeel) can stand down.
function HatchVFX.isActive(): boolean
	return active ~= nil
end

function HatchVFX.play(position: Vector3, speciesId: string, sizeClass: string?)
	if active then finish(active) end

	local sp = Species.ById[speciesId]
	local shellColor = sp and sp.colors.primary or Color3.fromRGB(90, 210, 190)
	local el = sp and Elements.ById[sp.element]
	local energy = el and el.primary or FLAME
	local energy2 = el and el.secondary or EMBER
	local deepColor = el and el.deep or Color3.fromRGB(70, 40, 110)
	local rarity = sp and Rarities.ById[sp.rarity]
	local tier = rarity and rarity.tier or 3
	local rarityColor = (rarity and rarity.color) or energy
	local resolvedSize = sizeClass or (sp and sp.sizeClass) or "Medium"
	local weight = math.clamp(0.72 + (tier - 1) * 0.1 + (SIZE_WEIGHT[resolvedSize] or 0.2), 0.72, 1.95)
	local eggHeight = sp and Eggs.design(speciesId).height or 2.6
	local q = UserInputService.TouchEnabled and 0.62 or 1

	local cam = Workspace.CurrentCamera
	local baseFov = cam and cam.FieldOfView or 70
	local baseCF = CFrame.new(position + Vector3.new(0, math.max(1.5, math.min(eggHeight, 8.5) * 0.55), 0))

	local folder = Instance.new("Folder")
	folder.Name = "DK_HatchRun"
	folder.Parent = workspace

	local anchor = tempPart(Vector3.new(1, 1, 1), baseCF, energy, Enum.Material.SmoothPlastic)
	anchor.Name = "HatchArcAnchor"
	anchor.Transparency = 1
	anchor.Parent = folder

	local eggModel, eggHL = buildEgg(folder, baseCF, shellColor, energy2, eggHeight)

	local glow = tempPart(Vector3.new(1, 1, 1), baseCF, energy, Enum.Material.Neon)
	glow.Shape = Enum.PartType.Ball
	glow.Transparency = 0.6
	glow.Parent = folder

	local sphere = tempPart(Vector3.new(1, 1, 1), baseCF, energy, Enum.Material.Neon)
	sphere.Shape = Enum.PartType.Ball
	sphere.Transparency = 1
	sphere.Parent = folder
	local sphereLight = Instance.new("PointLight")
	sphereLight.Color = energy2
	sphereLight.Brightness = 0
	sphereLight.Range = 18
	sphereLight.Shadows = false
	sphereLight.Parent = sphere

	local moteVol = tempPart(Vector3.new(12, 12, 12), baseCF, energy, Enum.Material.SmoothPlastic)
	moteVol.Transparency = 1
	moteVol.Parent = folder
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = SPARK_TEX
	motes.Color = colorSeq(energy:Lerp(WHITE, 0.35), energy2:Lerp(WHITE, 0.2))
	motes.LightEmission = 1
	motes.LightInfluence = 0
	motes.Lifetime = NumberRange.new(0.8, 1.2)
	motes.Speed = NumberRange.new(7, 11)
	motes.Rate = 0
	motes.Enabled = false
	motes.Shape = Enum.ParticleEmitterShape.Sphere
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	motes.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	motes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.25),
		NumberSequenceKeypoint.new(0.7, 0.75),
		NumberSequenceKeypoint.new(1, 0),
	})
	motes.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.7, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	motes.Rotation = NumberRange.new(0, 360)
	motes.RotSpeed = NumberRange.new(-140, 140)
	motes.ZOffset = 1
	motes.Parent = moteVol

	local run: Run = {
		connName = "DK_HatchVFX_" .. tostring(math.floor(os.clock() * 1000)),
		t0 = os.clock(),
		speciesId = speciesId,
		baseCFrame = baseCF,
		baseFov = baseFov,
		energy = energy,
		energy2 = energy2,
		rarityColor = rarityColor,
		tier = tier,
		weight = weight,
		pulseScale = 0,
		q = q,
		folder = folder,
		anchor = anchor,
		eggModel = eggModel,
		eggHL = eggHL,
		glow = glow,
		sphere = sphere,
		sphereLight = sphereLight,
		moteVol = moteVol,
		motes = motes,
		liftDone = false,
		chargeDone = false,
		shatterDone = false,
		done = false,
		nextRing = 0.3,
		nextArc = 0.45,
		nextDust = 0.5,
		nextRumble = 0.7,
		nextCrack = 0.55,
	}

	Sfx.play("egg_wobble", 0.45)
	active = run

	local shakeEnd = VFX.HATCH_SHAKE_SECONDS
	local liftEnd = shakeEnd + VFX.HATCH_LIFT_SECONDS
	local chargeEnd = liftEnd + VFX.HATCH_CHARGE_SECONDS
	local groundY = baseCF.Position.Y - 1.85

	local function poseEgg(t: number, lift: number, spin: number, amp: number, speed: number): Vector3
		local wob = CFrame.new(
			math.sin(t * speed) * amp,
			math.abs(math.cos(t * speed * 0.8)) * amp * 0.7,
			math.cos(t * speed * 0.63) * amp
		) * CFrame.Angles(
			math.sin(t * speed * 0.9) * amp * 0.35,
			spin,
			math.cos(t * speed * 0.74) * amp * 0.3
		)
		local pivot = baseCF * CFrame.new(0, lift, 0) * wob
		run.eggModel:PivotTo(pivot)
		return pivot.Position
	end

	local function chargeSteps(t: number, center: Vector3, p: number, ringFrom: number, arcWidth: number)
		if t >= run.nextRing then
			local col = (math.random() < 0.35) and WHITE or energy:Lerp(WHITE, 0.15)
			contractRing(folder, Vector3.new(center.X, groundY, center.Z), col, ringFrom + rand(-2, 2), 2.2, 0.62, 0.36, q)
			run.nextRing = t + math.max(0.16, (0.5 - p * 0.28) / q)
		end
		if t >= run.nextArc then
			for _ = 1, (p > 0.4 and 2 or 1) do
				local dir = Vector3.new(rand(-1, 1), rand(-0.4, 1), rand(-1, 1))
				if dir.Magnitude < 0.05 then dir = Vector3.new(1, 0, 0) end
				local from = center + dir.Unit * rand(4.5, 8.5)
				local to = center + Vector3.new(rand(-1, 1), rand(-1, 1), rand(-1, 1)).Unit * rand(0.4, 1.3)
				local col = (math.random() < 0.5) and WHITE or energy:Lerp(WHITE, 0.35)
				spawnArc(run.anchor, from, to, col, arcWidth + rand(0.1, 0.35), 0.28)
			end
			run.nextArc = t + math.max(0.06, (0.2 - p * 0.1) / q)
		end
		if t >= run.nextDust and t < liftEnd then
			Vfx.burst(Vector3.new(center.X, groundY + 0.4, center.Z), DUST, {
				count = math.max(3, math.floor(5 * q)),
				texture = SMOKE_TEX,
				size = 1.8,
				lifetime = 0.55,
				emission = 0,
				speedMin = 2.5,
				speedMax = 7,
				drag = 2.4,
			})
			run.nextDust = t + 0.55
		end
		if t >= run.nextCrack and t < chargeEnd - 0.4 then
			Sfx.play("egg_crack", math.clamp(0.36 + p * 0.22 + (weight - 1) * 0.1, 0.3, 0.85), math.clamp(1.12 - weight * 0.16 + p * 0.12, 0.78, 1.25))
			run.pulseScale = math.clamp(0.06 + p * 0.06 + (weight - 0.8) * 0.04, 0.05, 0.18)
			Juice.shake(math.clamp(0.08 + p * 0.12 * weight, 0.08, 0.28), 3.6)
			Vfx.burst(center, rarityColor, {
				count = math.max(4, math.floor((5 + p * 6 * weight) * q)),
				speedMin = 4,
				speedMax = 11,
				size = 0.65,
				lifetime = 0.35,
				drag = 2.0,
			})
			Vfx.shards(center, shellColor, math.max(3, math.floor(4 * q)))
			run.nextCrack = t + math.max(0.35, 0.82 - p * 0.38)
		end
	end

	RunService:BindToRenderStep(run.connName, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		if run.done then return end
		local t = os.clock() - run.t0
		local camera = Workspace.CurrentCamera
		local progress = math.clamp(t / chargeEnd, 0, 1)
		local sway = math.sin(t * 2.4) * 0.08
		if not run.shatterDone and run.pulseScale > 0.002 then
			run.pulseScale *= math.exp(-dt * 12)
			pcall(function()
				run.eggModel:ScaleTo(1 + run.pulseScale)
			end)
		end

		if t < shakeEnd then
			-- Phase 1: rattle in place, motes + inward rings + arcs build.
			local p = math.clamp(t / shakeEnd, 0, 1)
			local amp = 0.045 + p * 0.2
			local center = poseEgg(t, 0, sway, amp, 38 + p * 12)
			run.glow.CFrame = CFrame.new(center)
			run.glow.Size = Vector3.one * (1.9 + p * 1.5)
			run.glow.Transparency = 0.55 - p * 0.18
			run.sphere.Transparency = 1
			run.sphereLight.Brightness = p * 2
			run.eggHL.FillTransparency = 0.55 - p * 0.15
			run.eggHL.OutlineTransparency = 0.15 - p * 0.1
			run.motes.Enabled = true
			run.motes.Rate = (24 + p * 26) * q
			run.moteVol.Size = Vector3.new(11 + p * 2, 11 + p * 2, 11 + p * 2)
			run.moteVol.CFrame = CFrame.new(center)
			chargeSteps(t, center, p, 17 + p * 2, 0.72)
		elseif t < liftEnd then
			-- Phase 2: lift fast, spin up, charge orb grows; shake rises.
			local lt = t - shakeEnd
			local p = math.clamp(lt / VFX.HATCH_LIFT_SECONDS, 0, 1)
			if not run.liftDone then
				run.liftDone = true
				Sfx.play("egg_wobble", 0.5)
				Vfx.ring(Vector3.new(baseCF.Position.X, groundY + 0.1, baseCF.Position.Z), energy2, 3, { duration = 0.7, grow = 4 })
			end
			local lift = (1 - (1 - p) * (1 - p)) * VFX.HATCH_LIFT_STUDS
			local spin = lt * (6 + p * 14)
			local center = poseEgg(t, lift, spin, 0.06 + p * 0.1, 36 + p * 14)
			run.glow.CFrame = CFrame.new(center)
			run.glow.Size = Vector3.one * (3.2 + p * 1.0 + math.sin(t * 28) * 0.12)
			run.glow.Transparency = 0.34 - p * 0.05
			run.sphere.CFrame = CFrame.new(center)
			run.sphere.Size = Vector3.one * (2.0 + p * 2.2)
			run.sphere.Transparency = 0.42 - p * 0.25
			run.sphere.Color = energy:Lerp(WHITE, 0.1 + p * 0.25)
			run.sphereLight.Brightness = 3 + p * 5
			run.eggHL.FillTransparency = 0.4 - p * 0.08
			run.eggHL.OutlineTransparency = 0.05
			run.motes.Rate = (52 + p * 28) * q
			run.moteVol.CFrame = CFrame.new(center)
			chargeSteps(t, center, 0.35 + p * 0.3, 20 + p * 2, 0.9)
		elseif t < chargeEnd then
			-- Phase 3: overload: white-hot pulse, dense arcs/motes, fast rings.
			local ct = t - liftEnd
			local p = math.clamp(ct / VFX.HATCH_CHARGE_SECONDS, 0, 1)
			if not run.chargeDone then
				run.chargeDone = true
				Sfx.play("power", 0.4)
				Vfx.ring(Vector3.new(baseCF.Position.X, groundY + 0.1, baseCF.Position.Z), energy, 4.2, { duration = 0.55, grow = 4.2 })
			end
			local lift = VFX.HATCH_LIFT_STUDS + math.sin(t * 34) * 0.16 * p
			local spin = VFX.HATCH_LIFT_SECONDS * (6 + 14) + ct * (24 + p * 22)
			local center = poseEgg(t, lift, spin, 0.12 + p * 0.22, 44 + p * 18)
			local pulse = 0.5 + 0.5 * math.sin(t * (34 + p * 24))
			run.glow.CFrame = CFrame.new(center)
			run.glow.Size = Vector3.one * (3.4 + p * 0.8 + pulse * 0.2)
			run.glow.Transparency = 0.34 - p * 0.08
			run.sphere.CFrame = CFrame.new(center)
			run.sphere.Size = Vector3.one * (3.0 + p * 2.6 + pulse * 0.35 * p)
			run.sphere.Transparency = 0.42 - p * 0.2
			run.sphere.Color = energy:Lerp(WHITE, 0.2 + p * 0.5)
			run.sphereLight.Brightness = 8 + p * 10 + pulse * 4
			run.sphereLight.Range = 18
			run.eggHL.FillTransparency = 0.32 - p * 0.18
			run.eggHL.OutlineTransparency = 0.05
			run.motes.Rate = (78 + p * 64) * q
			run.moteVol.Size = Vector3.new(14 - p * 3, 14 - p * 3, 14 - p * 3)
			run.moteVol.CFrame = CFrame.new(center)
			chargeSteps(t, center, 0.65 + p * 0.35, 22, 1.1)
			if t >= run.nextRumble then
				Vfx.shake(0.28 + p * 0.62, 0.2)
				run.nextRumble = t + math.max(0.16, 0.26 - p * 0.08)
			end
		elseif not run.shatterDone then
			-- Phase 4: shatter + reveal (one-shot), scaled by rarity & size weight.
			run.shatterDone = true
			local pos = baseCF.Position
			local center = pos + Vector3.new(0, VFX.HATCH_LIFT_STUDS, 0)
			AudioSpatial.playAt("egg_shatter", center, { volume = math.clamp(0.7 + weight * 0.16, 0.7, 1.0), attenuationCurve = "HeavyImpact" })
			AudioSpatial.playAt("egg_hatch", center, { volume = math.clamp(0.68 + weight * 0.15, 0.68, 0.95), attenuationCurve = "Standard" })
			Sfx.play("egg_hatch", math.clamp(0.38 + weight * 0.12, 0.35, 0.65))
			Juice.shake(math.clamp(0.32 + weight * 0.3, 0.32, 0.9), 2.0)
			Juice.rumble(math.clamp(0.35 + weight * 0.32, 0.35, 0.95), math.clamp(0.2 + weight * 0.08, 0.2, 0.36))
			Juice.spawnFractureBurst(CFrame.new(center), rarityColor)
			if tier >= 2 or weight >= 1.0 then
				Juice.hitstop(math.clamp(0.045 + weight * 0.025, 0.045, 0.09))
				Juice.chromaticFlash(math.clamp(0.3 + weight * 0.28, 0.3, 0.85), math.clamp(0.12 + weight * 0.05, 0.12, 0.22))
				Juice.spawnFlipbookBurst(CFrame.new(center), "fire", rarityColor)
			end

			run.eggHL:Destroy()
			run.eggModel:Destroy()
			run.sphere:Destroy()
			run.glow:Destroy()
			run.motes.Enabled = false
			run.moteVol.Transparency = 1

			-- Pillars, core flashes, slashes, shards and particle bursts.
			Vfx.pillar(pos, energy, 62 + tier * 2, 5.6, 1.0)
			Vfx.pillar(pos, WHITE, 74 + tier * 2, 2.2, 0.75)
			Vfx.coreFlash(center, energy, 5.2 + tier * 0.35, 0.4)
			Vfx.coreFlash(center, WHITE, 2.8, 0.22)
			Vfx.slash(center, Vector3.new(0, 0, -1), energy, {
				radius = 14 + tier * 0.35,
				width = 5.5,
				span = math.rad(200),
				sweep = 2.4,
				duration = 0.5,
			})
			Vfx.slash(center, Vector3.new(0, 0, 1), WHITE, {
				radius = 11 + tier * 0.3,
				width = 4.6,
				span = math.rad(165),
				roll = 0.8,
				sweep = -2.2,
				duration = 0.5,
			})
			Vfx.shards(pos + Vector3.new(0, 4.5, 0), energy, math.floor((14 + tier * 2) * q))
			Vfx.shards(pos + Vector3.new(0, 5.0, 0), energy2, math.floor((6 + tier) * q))
			Vfx.burst(center, energy, {
				count = math.floor((64 + tier * 6) * q),
				speedMin = 14,
				speedMax = 42,
				size = 1.4,
				lifetime = 0.7,
			})
			Vfx.burst(center, energy2, {
				count = math.floor((24 + tier * 2) * q),
				speedMin = 8,
				speedMax = 24,
				size = 1.0,
				lifetime = 1.0,
				drag = 1.0,
			})
			Vfx.burst(pos + Vector3.new(0, 1, 0), Color3.fromRGB(210, 195, 175), {
				count = math.floor(24 * q),
				texture = SMOKE_TEX,
				size = 3.6,
				lifetime = 0.95,
				emission = 0,
				speedMin = 9,
				speedMax = 20,
			})

			-- Ground scorch glow + staggered shockwave rings.
			Vfx.ring(pos + Vector3.new(0, 0.15, 0), energy, 3, {
				duration = 2.0,
				grow = 1.6,
				thickness = 0.08,
				transparency = 0.35,
			})
			local ringCount = VFX.HATCH_RINGS + 1
			for i = 1, ringCount do
				task.delay((i - 1) * 0.07, function()
					Vfx.ring(pos + Vector3.new(0, 0.9 + (i - 1) * 0.25, 0), (i % 2 == 0) and energy2 or energy, 5 + i * 1.4, {
						duration = 0.9 + i * 0.07,
						grow = 3.8 + i * 0.25,
						thickness = 0.46 - i * 0.03,
					})
				end)
			end

			for i = 1, VFX.HATCH_PILLARS do
				energyPillar(pos, (i - 1) / VFX.HATCH_PILLARS * math.pi * 2, (i % 2 == 0) and energy2 or energy)
			end
			for _ = 1, VFX.HATCH_BEAMS do
				Vfx.lightning(pos, energy)
			end

			-- Radial lightning from the burst core.
			local radial = math.floor((6 + tier) * q)
			for i = 1, radial do
				local a = (i / radial) * math.pi * 2 + rand(-0.25, 0.25)
				local r = rand(14, 24) + tier
				local to = pos + Vector3.new(math.cos(a) * r, rand(1, 8), math.sin(a) * r)
				local col = (i % 3 == 0) and WHITE or ((i % 2 == 0) and energy2 or energy)
				spawnArc(run.anchor, center, to, col, rand(0.45, 0.85), 0.36)
			end

			-- Anime impact frame + saturated elemental grade + bloom.
			glowFlash(energy, tier)

			-- Screen flash (quick white pop then element flash), speed lines and
			-- a strong camera kick plus FOV punch.
			Vfx.flash(WHITE, 0.06, 0.14)
			task.delay(0.1, function()
				Vfx.flash(energy:Lerp(WHITE, 0.35), 0.4, 0.45)
			end)
			if Vfx.near(pos, 260) then
				Vfx.speedLines(energy, 0.8)
			end
			Vfx.shake(math.clamp(0.85 + weight * 0.45, 0.85, 1.75), VFX.HATCH_CAMERA_SHAKE)
			if camera then
				camera.FieldOfView = run.baseFov + math.clamp(5 + weight * 4.5, 5, 13)
				TweenService:Create(camera, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					FieldOfView = run.baseFov,
				}):Play()
			end

			if tier >= 3 then
				Vfx.celebrationBurst(pos, rarityColor)
			end
			revealDragon(pos, speciesId, energy, energy2, deepColor, rarityColor, tier, weight, q)
			task.delay(0.22, function()
				Sfx.play("dragon_chirp", 0.55)
			end)
			-- Keep the driver alive briefly for the FOV tween, then tear down.
			task.delay(0.9, function()
				finish(run)
			end)
		end

		if not run.shatterDone and camera then
			-- Camera FOV squeezes in as the egg charges, then punches out at shatter.
			local squeeze = math.clamp(5.5 + weight * 3.0, 5.5, 11.5)
			camera.FieldOfView = run.baseFov - (1 - (1 - progress) * (1 - progress)) * squeeze
		end
	end)
end

-- Feed network events in (wired from init.client.luau).
function HatchVFX.onEvent(kind: string, payload: any)
	if kind == Net.EV.DRAGON and payload and payload.action == "hatched" then
		if typeof(payload.position) == "Vector3" and payload.dragon then
			HatchVFX.play(payload.position, payload.dragon.speciesId, payload.dragon.sizeClass)
		end
	end
end

return HatchVFX
