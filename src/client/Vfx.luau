--!strict
-- Anime-style client VFX kit, built entirely from Roblox built-in parts,
-- beams and particle textures (no uploads required). Provides the primitives
-- used for egg hatching, dragon summoning/powers and Colosseum fights:
--
--   slash         camera-facing crescent blade that sweeps and fades
--   ring          expanding neon shockwave ring
--   burst         particle burst (sparks / fire / smoke)
--   coreFlash     white-hot impact sphere + point light
--   pillar        rising neon energy pillar
--   lightning     jagged multi-segment bolt from sky to ground
--   shards        flying crystal fragments
--   speedLines    radial manga speed-line overlay (local player only)
--   flash         full-screen colour flash (local player only)
--   shake/shakeAt camera shake with distance falloff
--   attachAura    looping elemental particles around a dragon rig
--
-- Every temporary instance is Debris-cleaned or explicitly destroyed, and
-- broadcast world effects are skipped by the Effects dispatcher when far away
-- from the local camera so phones never pay for off-screen effects.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Elements = require(Shared.Elements)
local Powers = require(Shared.Powers)
local Rarities = require(Shared.Rarities)
local Species = require(Shared.Species)

local VFX = Config.VFX
local localPlayer = Players.LocalPlayer

local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local WHITE = Color3.fromRGB(255, 255, 255)

local Vfx = {}

-- Helpers --------------------------------------------------------------------

local function effectFolder(name: string, ttl: number): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = Workspace
	Debris:AddItem(f, ttl)
	return f
end

local function makePart(parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

-- Direction perpendicular to the camera view, projected to the horizontal
-- plane. Gives camera-facing slashes a sensible default sweep direction.
local function viewFacingDir(): Vector3
	local cam = Workspace.CurrentCamera
	if cam then
		local flat = cam.CFrame.LookVector
		flat = Vector3.new(flat.X, 0, flat.Z)
		if flat.Magnitude > 0.05 then return -flat.Unit end
	end
	return Vector3.new(0, 0, -1)
end

function Vfx.near(position: Vector3, radius: number?): boolean
	local cam = Workspace.CurrentCamera
	if not cam then return true end
	return (cam.CFrame.Position - position).Magnitude <= (radius or VFX.FX_CULL_DISTANCE)
end

function Vfx.elementColor(elementId: string?): Color3
	local e = elementId and Elements.ById[elementId]
	return e and e.primary or Color3.fromRGB(255, 196, 81)
end

-- Primitives -----------------------------------------------------------------

function Vfx.ring(position: Vector3, color: Color3, radius: number, opts: { [string]: any }?): Part
	local o = opts or {}
	local dur = o.duration or 0.9
	local grow = o.grow or 5
	local thickness = o.thickness or 0.4
	local diameter = radius * 2
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(thickness, diameter, diameter)
	part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = o.transparency or 0.15
	part.Parent = Workspace
	Debris:AddItem(part, dur + 0.1)
	TweenService:Create(part, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(thickness, diameter * grow, diameter * grow),
		Transparency = 1,
	}):Play()
	return part
end

function Vfx.burst(position: Vector3, color: Color3, opts: { [string]: any }?)
	local o = opts or {}
	local count = o.count or 24
	local life = o.lifetime or 0.55
	local size = o.size or 1.1
	local anchor = makePart(Workspace, Vector3.new(1, 1, 1), CFrame.new(position), color, Enum.Material.SmoothPlastic)
	anchor.Transparency = 1
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = o.texture or SPARK
	emitter.Color = ColorSequence.new(color, color:Lerp(WHITE, 0.6))
	emitter.Lifetime = NumberRange.new(life, life * 1.8)
	emitter.Speed = NumberRange.new(o.speedMin or 8, o.speedMax or 24)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.Drag = o.drag or 2
	emitter.LightEmission = o.emission == nil and 0.85 or o.emission
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Parent = anchor
	emitter:Emit(count)
	Debris:AddItem(anchor, life * 1.8 + 0.4)
end

function Vfx.coreFlash(position: Vector3, color: Color3, size: number?, duration: number?)
	local s = size or 6
	local dur = duration or 0.28
	local ball = makePart(Workspace, Vector3.new(1, 1, 1), CFrame.new(position), WHITE:Lerp(color, 0.35), Enum.Material.Neon, Enum.PartType.Ball)
	ball.Transparency = 0.05
	local glow = makePart(Workspace, Vector3.new(1.3, 1.3, 1.3), CFrame.new(position), color, Enum.Material.Neon, Enum.PartType.Ball)
	glow.Transparency = 0.45
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = 6
	light.Range = math.min(18, s * 4)
	light.Shadows = false
	light.Parent = ball
	Debris:AddItem(ball, dur + 0.1)
	Debris:AddItem(glow, dur + 0.1)
	TweenService:Create(ball, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(s * 2.2, s * 2.2, s * 2.2),
		Transparency = 1,
	}):Play()
	TweenService:Create(glow, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(s * 3.0, s * 3.0, s * 3.0),
		Transparency = 1,
	}):Play()
	TweenService:Create(light, TweenInfo.new(dur), { Brightness = 0 }):Play()
end

function Vfx.pillar(position: Vector3, color: Color3, height: number?, width: number?, duration: number?)
	local h = height or 48
	local w = width or 4.5
	local dur = duration or 0.85
	local folder = effectFolder("DK_VfxPillar", dur + 0.8)
	local cy = position + Vector3.new(0, h * 0.5, 0)
	local outer = makePart(folder, Vector3.new(w * 3.2, h * 0.2, w * 3.2), CFrame.new(cy), color, Enum.Material.Neon)
	outer.Transparency = 0.55
	local mid = makePart(folder, Vector3.new(w, h * 0.15, w), CFrame.new(cy), color, Enum.Material.Neon)
	mid.Transparency = 0.12
	local core = makePart(folder, Vector3.new(w * 0.35, h * 0.1, w * 0.35), CFrame.new(cy), WHITE, Enum.Material.Neon)
	core.Transparency = 0
	TweenService:Create(outer, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = Vector3.new(w * 3.2, h, w * 3.2) }):Play()
	TweenService:Create(mid, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(w, h, w) }):Play()
	TweenService:Create(core, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(w * 0.35, h * 1.15, w * 0.35) }):Play()
	task.delay(0.28, function()
		for _, p in { outer, mid, core } do
			if p.Parent then
				TweenService:Create(p, TweenInfo.new(dur * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Size = Vector3.new(w * 1.3, h * 1.15, w * 1.3),
					Transparency = 1,
				}):Play()
			end
		end
	end)
end

function Vfx.lightning(position: Vector3, color: Color3, opts: { [string]: any }?)
	local o = opts or {}
	local a = 0.4 + math.random() * math.pi * 2
	local dist = o.dist or (5 + math.random() * 8)
	local ground = position + Vector3.new(math.cos(a) * dist, 1, math.sin(a) * dist)
	local height = o.height or 64
	local folder = effectFolder("DK_VfxBolt", 0.8)
	local points: { Vector3 } = {}
	local top = ground + Vector3.new(math.random(-8, 8), height, math.random(-8, 8))
	for i = 0, 4 do
		local t = i / 4
		local p = top:Lerp(ground, t)
		if i > 0 and i < 4 then
			local jitter = 6 - i
			p += Vector3.new((math.random() - 0.5) * 2 * jitter, 0, (math.random() - 0.5) * 2 * jitter)
		end
		points[i + 1] = p
	end
	local anchors: { Part } = {}
	local atts: { Attachment } = {}
	for i, p in points do
		local anchor = makePart(folder, Vector3.new(1, 1, 1), CFrame.new(p), color, Enum.Material.Neon)
		anchor.Transparency = 1
		local att = Instance.new("Attachment")
		att.Parent = anchor
		anchors[i] = anchor
		atts[i] = att
	end
	for i = 1, #points - 1 do
		for _, layer in { { w0 = 1.1, w1 = 0.35, t = 0.6, col = color }, { w0 = 0.4, w1 = 0.12, t = 0.05, col = WHITE } } do
			local beam = Instance.new("Beam")
			beam.Attachment0 = atts[i]
			beam.Attachment1 = atts[i + 1]
			beam.Texture = SPARK
			beam.TextureSpeed = 4
			beam.TextureLength = 5
			beam.Width0 = layer.w0
			beam.Width1 = layer.w1
			beam.Color = ColorSequence.new(layer.col, layer.col:Lerp(WHITE, 0.4))
			beam.LightEmission = 1
			beam.LightInfluence = 0
			beam.Transparency = NumberSequence.new(layer.t)
			beam.FaceCamera = true
			beam.Parent = anchors[i]
		end
	end
	-- Beams cannot tween their number-sequence transparency; shrink the
	-- stroke width to zero instead, then remove the bolt.
	task.delay(0.22, function()
		for _, anchor in anchors do
			if anchor.Parent then
				for _, b in anchor:GetChildren() do
					if b:IsA("Beam") then
						TweenService:Create(b, TweenInfo.new(0.2), { Width0 = 0, Width1 = 0 }):Play()
					end
				end
			end
		end
		task.delay(0.22, function()
			if folder.Parent then folder:Destroy() end
		end)
	end)
	Vfx.coreFlash(ground + Vector3.new(0, 1, 0), color, 3.2, 0.22)
	Vfx.burst(ground + Vector3.new(0, 1, 0), color, { count = 16, speedMin = 10, speedMax = 26, size = 0.9 })
end

function Vfx.shards(position: Vector3, color: Color3, count: number?)
	local n = count or 12
	local folder = effectFolder("DK_VfxShards", 1.2)
	for i = 1, n do
		local a = (i / n) * math.pi * 2 + math.random() * 0.5
		local dir = Vector3.new(math.cos(a), 0.25 + math.random() * 0.7, math.sin(a)).Unit
		local dist = 6 + math.random() * 9
		local size = 0.4 + math.random() * 0.5
		local from = CFrame.new(position + dir * 1.5) * CFrame.Angles(math.random() * 3, math.random() * 6, math.random() * 3)
		local p = makePart(folder, Vector3.new(size * 0.5, size * 2.4, size * 0.5), from, color, Enum.Material.Neon)
		p.Transparency = 0.1
		TweenService:Create(p, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(position + dir * (1.5 + dist)) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			Transparency = 1,
		}):Play()
	end
end

-- Crescent slash: an arc of neon segments in the camera-facing plane, swept
-- around its centre and faded out. `dir` is the attack direction (projected
-- onto the screen plane), `roll` tilts the crescent, `sweep` is the arc's
-- rotation over its life, `drift` slides it along the attack direction.
function Vfx.slash(position: Vector3, dir: Vector3, color: Color3, opts: { [string]: any }?)
	local o = opts or {}
	local radius = o.radius or 9
	local span = o.span or math.rad(150)
	local thickness = o.width or 3.4
	local n = o.segments or VFX.FX_SLASH_SEGMENTS
	local dur = o.duration or 0.34
	local roll0 = o.roll or ((math.random() - 0.5) * 0.5)
	local sweep = o.sweep or 1.1
	local drift = o.drift or 2.5

	local attack = Vector3.new(dir.X, 0, dir.Z)
	if attack.Magnitude < 0.01 then attack = Vector3.new(0, 0, -1) end
	attack = attack.Unit

	local cam = Workspace.CurrentCamera
	local view = Vector3.new(0, 0, 1)
	if cam then
		local v = cam.CFrame.Position - position
		if v.Magnitude > 0.01 then view = v.Unit end
	end
	local xAxis = attack - view * attack:Dot(view)
	if xAxis.Magnitude < 0.05 then
		if cam then
			local r = cam.CFrame.RightVector
			xAxis = r - view * r:Dot(view)
		end
		if xAxis.Magnitude < 0.05 then xAxis = Vector3.xAxis end
	end
	xAxis = xAxis.Unit
	local yAxis = view:Cross(xAxis)

	local model = Instance.new("Model")
	model.Name = "DK_VfxSlash"
	model.Parent = Workspace
	Debris:AddItem(model, dur + 0.5)

	local parts: { Part } = {}
	local baseTrans: { number } = {}
	local chord = 2 * radius * math.sin(span / (2 * n)) * 1.3
	for i = 1, n do
		local t = (i - 0.5) / n
		local a = -span * 0.5 + span * t
		local taper = math.sin(math.pi * t)
		local w = thickness * (0.22 + 0.78 * taper)
		local radial = xAxis * math.cos(a) + yAxis * math.sin(a)
		local tangent = -xAxis * math.sin(a) + yAxis * math.cos(a)
		local p = position + radial * radius
		local cf = CFrame.fromMatrix(p, tangent, radial, tangent:Cross(radial))
		local outer = makePart(model, Vector3.new(chord, w * 1.7, 0.3), cf, color, Enum.Material.Neon)
		outer.Transparency = 0.25
		local core = makePart(model, Vector3.new(chord * 0.94, w * 0.55, 0.55), cf, WHITE:Lerp(color, 0.15), Enum.Material.Neon)
		core.Transparency = 0
		parts[#parts + 1] = outer
		baseTrans[#baseTrans + 1] = 0.25
		parts[#parts + 1] = core
		baseTrans[#baseTrans + 1] = 0
	end
	model.WorldPivot = CFrame.new(position)
	local t0 = os.clock()
	task.spawn(function()
		while true do
			local p = (os.clock() - t0) / dur
			if p >= 1 then break end
			local ease = 1 - (1 - p) * (1 - p)
			local roll = roll0 + sweep * (ease - 0.5)
			model:PivotTo(CFrame.new(position + attack * (drift * (ease - 0.5))) * CFrame.fromAxisAngle(view, roll))
			local fade = math.clamp((p - 0.3) / 0.7, 0, 1)
			for idx, part in parts do
				part.Transparency = baseTrans[idx] + (1 - baseTrans[idx]) * fade
			end
			RunService.Heartbeat:Wait()
		end
		if model.Parent then model:Destroy() end
	end)
	return model
end

-- Screen overlays (local player only) ----------------------------------------

local speedGui: ScreenGui? = nil
local speedGen = 0

local function playerGui(): PlayerGui?
	if not localPlayer then return nil end
	return localPlayer:FindFirstChildOfClass("PlayerGui") or localPlayer:WaitForChild("PlayerGui", 3) :: PlayerGui?
end

-- Short burst of radial manga speed lines flying outward from the centre of
-- the screen. Replaces any burst already running.
function Vfx.speedLines(color: Color3?, duration: number?)
	local pg = playerGui()
	if not pg then return end
	local dur = duration or VFX.FX_SPEEDLINE_SECONDS
	local col = color or WHITE
	if speedGui then speedGui:Destroy() end
	local gui = Instance.new("ScreenGui")
	gui.Name = "DK_VfxSpeedLines"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 40
	gui.Parent = pg
	speedGui = gui
	speedGen += 1
	local gen = speedGen
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local center = vp * 0.5
	local maxR = math.max(vp.X, vp.Y)
	local count = VFX.FX_SPEEDLINE_COUNT
	local lines = {}
	for i = 1, count do
		local ang = (i - 1) / count * math.pi * 2 + (math.random() - 0.5) * 0.25
		local len = maxR * (0.18 + math.random() * 0.3)
		local thick = 2 + math.random() * 4
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = col
		f.BackgroundTransparency = 0.1
		f.Size = UDim2.fromOffset(len, thick)
		f.Rotation = math.deg(ang)
		f.Parent = gui
		lines[i] = {
			frame = f,
			dir = Vector2.new(math.cos(ang), math.sin(ang)),
			r0 = maxR * (0.2 + math.random() * 0.16),
			len = len,
		}
	end
	local t0 = os.clock()
	task.spawn(function()
		while gen == speedGen and gui.Parent do
			local p = (os.clock() - t0) / dur
			if p >= 1 then break end
			local ease = p * p
			for _, l in lines do
				local r = l.r0 + maxR * 0.5 * ease + l.len * ease * 0.5
				local px = center.X + l.dir.X * r
				local py = center.Y + l.dir.Y * r
				l.frame.Position = UDim2.fromOffset(px, py)
				l.frame.BackgroundTransparency = 0.1 + 0.85 * p
			end
			RunService.Heartbeat:Wait()
		end
		if gen == speedGen and gui.Parent then
			gui:Destroy()
			if speedGui == gui then speedGui = nil end
		end
	end)
end

function Vfx.flash(color: Color3?, alpha: number?, duration: number?)
	local pg = playerGui()
	if not pg then return end
	for _, old in pg:GetChildren() do
		if old.Name == "DK_VfxFlash" then old:Destroy() end
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "DK_VfxFlash"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 45
	gui.Parent = pg
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = color or WHITE
	f.BackgroundTransparency = alpha or 0.35
	f.BorderSizePixel = 0
	f.Parent = gui
	local dur = duration or 0.35
	TweenService:Create(f, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
	Debris:AddItem(gui, dur + 0.1)
end

-- Camera shake ---------------------------------------------------------------

local shakeAmp = 0
local shakeT0 = 0
local shakeDur = 0
local shakeBound = false
local lastShakeAt = 0

local function unbindShake()
	if shakeBound then
		shakeBound = false
		RunService:UnbindFromRenderStep("DK_VfxShake")
	end
end

local function shakeStep(_dt: number)
	if shakeDur <= 0 then
		unbindShake()
		return
	end
	local t = (os.clock() - shakeT0) / shakeDur
	if t >= 1 then
		shakeDur = 0
		unbindShake()
		return
	end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local decay = (1 - t) * (1 - t)
	cam.CFrame = cam.CFrame * CFrame.new(
		(math.random() - 0.5) * 2 * shakeAmp * decay,
		(math.random() - 0.5) * 2 * shakeAmp * decay,
		0
	)
end

function Vfx.shake(intensity: number, duration: number?)
	if not localPlayer then return end
	if RunService:IsServer() then return end
	local dur = duration or 0.3
	local now = os.clock()
	-- Do not restart the shake for a second hit within the same few ms.
	if now - lastShakeAt < 0.06 and shakeDur > 0 then
		shakeAmp = math.max(shakeAmp, intensity)
		return
	end
	lastShakeAt = now
	if now < shakeT0 + shakeDur and shakeDur > 0 then
		local remaining = 1 - (now - shakeT0) / shakeDur
		shakeAmp = math.max(shakeAmp * remaining, intensity)
	else
		shakeAmp = intensity
	end
	shakeT0 = now
	shakeDur = dur
	if not shakeBound then
		shakeBound = true
		RunService:BindToRenderStep("DK_VfxShake", Enum.RenderPriority.Camera.Value + 2, shakeStep)
	end
end

function Vfx.shakeAt(position: Vector3, intensity: number, radius: number?, duration: number?)
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local r = radius or 140
	local dist = (cam.CFrame.Position - position).Magnitude
	if dist > r then return end
	Vfx.shake(intensity * (1 - dist / r), duration)
end

-- Dragon auras ----------------------------------------------------------------

-- Attach looping elemental sparkles, mythical star-glint flares (Rare+), and
-- soft rising flame/mist wisps (Epic+) to a dragon rig's root part. Zero
-- PointLights or extra BaseParts; everything is destroyed with the rig.
function Vfx.attachAura(root: BasePart, speciesId: string, opts: { [string]: any }?)
	if root:FindFirstChild("DK_Aura") then return end
	local sp = Species.ById[speciesId]
	if not sp then return end
	local e = Elements.ById[sp.element]
	local color = e and e.primary or Color3.fromRGB(255, 196, 81)
	local accent = (e and e.secondary) or Color3.fromRGB(255, 240, 185)
	local rarity = Rarities.ById[sp.rarity]
	local tier = rarity and rarity.tier or 1
	local o = opts or {}
	local baseSize = o.size or 0.9
	local att = Instance.new("Attachment")
	att.Name = "DK_Aura"
	att.Position = Vector3.new(0, o.height or 2, 0)
	att.Parent = root

	local em = Instance.new("ParticleEmitter")
	em.Name = "DK_AuraEmitter"
	em.Texture = SPARK
	em.Color = ColorSequence.new(color, color:Lerp(WHITE, 0.55))
	em.LightEmission = 0.95
	em.LightInfluence = 0
	em.Rate = o.rate or (6 + math.min(tier, 5))
	em.Lifetime = NumberRange.new(0.7, 1.4)
	em.Speed = NumberRange.new(1.2, 3.2)
	em.SpreadAngle = Vector2.new(140, 140)
	em.Acceleration = Vector3.new(0, 3.5, 0)
	em.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, baseSize),
		NumberSequenceKeypoint.new(0.4, baseSize * 0.65),
		NumberSequenceKeypoint.new(1, 0),
	})
	em.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.7, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	em.ZOffset = 1
	em.Parent = att

	-- Rare+ star-glint shimmer: crisp white-hot star flares along the body.
	if tier >= 3 then
		local glint = Instance.new("ParticleEmitter")
		glint.Name = "DK_AuraGlint"
		glint.Texture = SPARK
		glint.Color = ColorSequence.new(WHITE, accent:Lerp(WHITE, 0.35))
		glint.LightEmission = 1
		glint.LightInfluence = 0
		glint.Rate = math.clamp(2 + tier, 3, 8)
		glint.Lifetime = NumberRange.new(0.35, 0.65)
		glint.Speed = NumberRange.new(0.4, 1.4)
		glint.SpreadAngle = Vector2.new(180, 180)
		glint.RotSpeed = NumberRange.new(-90, 90)
		glint.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.35, baseSize * (1.25 + (tier - 3) * 0.18)),
			NumberSequenceKeypoint.new(1, 0),
		})
		glint.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.45, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		glint.ZOffset = 2
		glint.Parent = att
	end

	-- Epic+ rising elemental flame/mist wisp trail (zero lights).
	if tier >= 4 then
		local wisp = Instance.new("ParticleEmitter")
		wisp.Name = "DK_AuraWisp"
		wisp.Texture = FIRE
		wisp.Color = ColorSequence.new(accent, color)
		wisp.LightEmission = 0.85
		wisp.LightInfluence = 0
		wisp.Rate = math.clamp(3 + (tier - 3) * 2, 4, 9)
		wisp.Lifetime = NumberRange.new(0.65, 1.15)
		wisp.Speed = NumberRange.new(0.8, 2.2)
		wisp.SpreadAngle = Vector2.new(95, 95)
		wisp.Acceleration = Vector3.new(0, 2.8, 0)
		wisp.Drag = 1.5
		wisp.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, baseSize * 0.7),
			NumberSequenceKeypoint.new(0.5, baseSize * 1.15),
			NumberSequenceKeypoint.new(1, 0),
		})
		wisp.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.72),
			NumberSequenceKeypoint.new(0.35, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		})
		wisp.ZOffset = 0.5
		wisp.Parent = att
	end
end

-- Simple world one-shots -----------------------------------------------------

function Vfx.eggDrop(position: Vector3)
	Vfx.ring(position + Vector3.new(0, 0.6, 0), Color3.fromRGB(245, 196, 81), 3, { duration = 0.5, grow = 4 })
	Vfx.burst(position + Vector3.new(0, 2, 0), Color3.fromRGB(245, 196, 81), { count = 16, speedMin = 6, speedMax = 16 })
	Vfx.burst(position + Vector3.new(0, 1, 0), Color3.fromRGB(200, 185, 165), { count = 10, texture = SMOKE, size = 2.4, lifetime = 0.6, emission = 0, speedMin = 4, speedMax = 9 })
end

function Vfx.secured(position: Vector3)
	local gold = Color3.fromRGB(245, 196, 81)
	Vfx.ring(position + Vector3.new(0, 1, 0), gold, 5, { duration = 0.7, grow = 5 })
	Vfx.ring(position + Vector3.new(0, 2.5, 0), Color3.fromRGB(255, 240, 190), 3, { duration = 0.9, grow = 4 })
	Vfx.burst(position + Vector3.new(0, 3, 0), gold, { count = 26, speedMin = 8, speedMax = 22 })
	Vfx.coreFlash(position + Vector3.new(0, 3, 0), gold, 3.4, 0.26)
end

-- Red wake-up alert burst when a sleeping guardian snaps awake.
function Vfx.wake(position: Vector3)
	local red = Color3.fromRGB(255, 72, 58)
	Vfx.ring(position + Vector3.new(0, 1.5, 0), red, 6, { duration = 0.6, grow = 4 })
	Vfx.ring(position + Vector3.new(0, 2.5, 0), Color3.fromRGB(255, 170, 90), 4, { duration = 0.8, grow = 5 })
	Vfx.burst(position + Vector3.new(0, 3, 0), red, { count = 18, speedMin = 6, speedMax = 18, size = 0.9 })
	Vfx.coreFlash(position + Vector3.new(0, 3, 0), red, 3, 0.22)
end

function Vfx.dragonDisplay(position: Vector3, speciesId: string?)
	local sp = speciesId and Species.ById[speciesId]
	local color = sp and sp.colors.accent or Color3.fromRGB(245, 196, 81)
	Vfx.ring(position + Vector3.new(0, 0.5, 0), color, 4, { duration = 0.7, grow = 5 })
	Vfx.pillar(position, color, 22, 2.6, 0.6)
	Vfx.coreFlash(position + Vector3.new(0, 2, 0), color, 3.2, 0.28)
	Vfx.burst(position + Vector3.new(0, 2, 0), color, { count = 24, speedMin = 6, speedMax = 18 })
	Vfx.shards(position + Vector3.new(0, 1.5, 0), color, 8)
end

function Vfx.hatchPulse(position: Vector3, element: string?, rarity: string?)
	local color = Vfx.elementColor(element)
	local ringColor = rarity == "Divine" and Color3.fromRGB(255, 242, 168) or color
	Vfx.ring(position + Vector3.new(0, 1, 0), ringColor, 6, { duration = 0.9, grow = 5 })
	Vfx.ring(position + Vector3.new(0, 2, 0), color, 4, { duration = 1.1, grow = 4 })
	Vfx.pillar(position, color, 38, 3.6, 0.8)
	Vfx.burst(position + Vector3.new(0, 4, 0), color, { count = 30, speedMin = 10, speedMax = 26 })
	Vfx.coreFlash(position + Vector3.new(0, 3, 0), color, 5, 0.3)
end

-- Guardian attacks -----------------------------------------------------------

function Vfx.roar(position: Vector3, color: Color3?)
	local c = color or Color3.fromRGB(255, 113, 56)
	Vfx.coreFlash(position + Vector3.new(0, 6, 0), c, 7, 0.3)
	Vfx.ring(position + Vector3.new(0, 1.5, 0), c, 11, { duration = 0.85, grow = 5 })
	Vfx.ring(position + Vector3.new(0, 2, 0), Color3.fromRGB(255, 196, 81), 8, { duration = 1.0, grow = 6 })
	Vfx.ring(position + Vector3.new(0, 2.5, 0), Color3.fromRGB(255, 230, 190), 5, { duration = 0.7, grow = 4 })
	Vfx.burst(position + Vector3.new(0, 8, 0), Color3.fromRGB(255, 180, 90), { count = 30, speedMin = 12, speedMax = 30 })
	Vfx.burst(position + Vector3.new(0, 2, 0), Color3.fromRGB(210, 190, 170), { count = 14, texture = SMOKE, size = 3.0, lifetime = 0.8, speedMin = 5, speedMax = 11, emission = 0 })
	Vfx.pillar(position, c, 34, 3.2, 0.8)
	Vfx.shakeAt(position, 0.45, 130, 0.35)
end

function Vfx.clawImpact(position: Vector3)
	local hot = Color3.fromRGB(255, 92, 48)
	local dir = viewFacingDir()
	for i = -1, 1 do
		Vfx.slash(position + Vector3.new(0, 4 + i * 1.5, 0), dir, hot, {
			radius = 8.5 + (i == 0 and 1.2 or 0),
			width = 2.2,
			span = math.rad(120),
			roll = i * 0.35,
			duration = 0.32,
			sweep = 1.3,
		})
	end
	Vfx.coreFlash(position + Vector3.new(0, 4, 0), hot, 6, 0.25)
	Vfx.burst(position + Vector3.new(0, 4, 0), Color3.fromRGB(255, 170, 90), { count = 30, speedMin = 12, speedMax = 30 })
	Vfx.ring(position + Vector3.new(0, 1, 0), hot, 7, { duration = 0.7, grow = 5 })
	Vfx.burst(position + Vector3.new(0, 1, 0), Color3.fromRGB(200, 180, 160), { count = 16, texture = SMOKE, size = 3.2, lifetime = 0.8, emission = 0, speedMin = 6, speedMax = 12 })
	Vfx.shakeAt(position, 0.8, 120, 0.4)
	if Vfx.near(position, 90) then Vfx.speedLines(hot, 0.4) end
end

-- Steal-run effects -----------------------------------------------------------

local GOLD = Color3.fromRGB(255, 214, 110)

-- Golden star pop when an egg is snatched (sent only to the thief).
function Vfx.eggGrab(position: Vector3, rarity: string?)
	local r = rarity and Rarities.ById[rarity]
	local color = r and r.glow or Color3.fromRGB(255, 236, 170)
	Vfx.burst(position + Vector3.new(0, 3, 0), color, { count = 22, speedMin = 8, speedMax = 20, size = 1.0 })
	Vfx.ring(position + Vector3.new(0, 0.6, 0), color, 3.5, { duration = 0.45, grow = 4 })
	Vfx.coreFlash(position + Vector3.new(0, 3, 0), color, 2.6, 0.2)
	Vfx.shake(0.22, 0.18)
end

-- Heavy guardian footfall: ground ring + dust, camera shake with distance.
function Vfx.guardStomp(position: Vector3)
	Vfx.ring(position + Vector3.new(0, 0.4, 0), Color3.fromRGB(210, 190, 170), 5, { duration = 0.5, grow = 3 })
	Vfx.burst(position + Vector3.new(0, 0.6, 0), Color3.fromRGB(190, 175, 155), { count = 8, texture = SMOKE, size = 2.6, lifetime = 0.7, emission = 0, speedMin = 3, speedMax = 8 })
	Vfx.shakeAt(position, 0.35, 120, 0.2)
end

-- Bear trap slamming shut: iron sparks + shock ring.
function Vfx.trapSnap(position: Vector3)
	Vfx.burst(position + Vector3.new(0, 1, 0), Color3.fromRGB(255, 220, 140), { count = 26, speedMin = 10, speedMax = 26, size = 0.7 })
	Vfx.burst(position + Vector3.new(0, 1, 0), Color3.fromRGB(200, 200, 210), { count = 10, texture = SMOKE, size = 1.8, lifetime = 0.5, emission = 0, speedMin = 4, speedMax = 9 })
	Vfx.ring(position + Vector3.new(0, 0.5, 0), Color3.fromRGB(255, 196, 81), 4, { duration = 0.5, grow = 4 })
	Vfx.coreFlash(position + Vector3.new(0, 1, 0), Color3.fromRGB(255, 240, 200), 2.2, 0.18)
	Vfx.shakeAt(position, 0.6, 90, 0.25)
end

-- Frosty lock ring while a guardian is pinned in a trap.
function Vfx.stunLock(position: Vector3)
	Vfx.ring(position + Vector3.new(0, 6, 0), Color3.fromRGB(140, 220, 255), 7, { duration = 0.8, grow = 3 })
	Vfx.burst(position + Vector3.new(0, 7, 0), Color3.fromRGB(180, 230, 255), { count = 18, speedMin = 3, speedMax = 10, size = 0.8 })
end

-- Golden extraction flash when the safe line banks the pile.
function Vfx.safeBank(position: Vector3)
	Vfx.ring(position + Vector3.new(0, 1, 0), GOLD, 6, { duration = 0.8, grow = 6 })
	Vfx.ring(position + Vector3.new(0, 3, 0), Color3.fromRGB(255, 246, 214), 4, { duration = 1.0, grow = 5 })
	Vfx.burst(position + Vector3.new(0, 4, 0), GOLD, { count = 34, speedMin = 10, speedMax = 26 })
	Vfx.coreFlash(position + Vector3.new(0, 4, 0), GOLD, 4.5, 0.3)
	Vfx.pillar(position, GOLD, 30, 3.0, 0.7)
end

function Vfx.trapPlaced(position: Vector3)
	Vfx.ring(position + Vector3.new(0, 0.4, 0), Color3.fromRGB(255, 196, 81), 2.5, { duration = 0.4, grow = 3 })
	Vfx.burst(position + Vector3.new(0, 0.6, 0), Color3.fromRGB(255, 210, 130), { count = 10, speedMin = 2, speedMax = 7, size = 0.6 })
end

-- Frost Snap ice attack: charge, spikes, grow, fan out, crack, big finish,
-- shatter, frost. All parts are unshadowed, non-colliding and Debris-cleaned.
local ICE = Color3.fromRGB(190, 235, 255)
local ICE_DEEP = Color3.fromRGB(110, 190, 245)

local function iceSpike(parent: Instance, base: CFrame, height: number, width: number, color: Color3)
	for _, side in { -1, 1 } do
		local wedge = Instance.new("WedgePart")
		wedge.Anchored = true
		wedge.CanCollide = false
		wedge.CanQuery = false
		wedge.CanTouch = false
		wedge.CastShadow = false
		wedge.Material = Enum.Material.Neon
		wedge.Color = color
		wedge.Transparency = 0.25
		local flip = side > 0 and CFrame.Angles(0, math.pi, 0) or CFrame.identity
		wedge.Size = Vector3.new(width * 0.6, 0.1, width * 0.5)
		wedge.CFrame = base * CFrame.new(0, 0, side * width * 0.25) * flip
		wedge.Parent = parent
		TweenService:Create(wedge, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = Vector3.new(width * 0.6, height, width * 0.5),
			CFrame = base * CFrame.new(0, height * 0.5, side * width * 0.25) * flip,
		}):Play()
	end
end

function Vfx.iceSpikes(position: Vector3, forward: Vector3)
	local flat = Vector3.new(forward.X, 0, forward.Z)
	local dir = flat.Magnitude > 0.05 and flat.Unit or Vector3.new(0, 0, -1)
	local right = dir:Cross(Vector3.yAxis)
	local folder = effectFolder("DK_VfxIce", 2)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then table.insert(ignore, player.Character) end
	end
	params.FilterDescendantsInstances = ignore
	local function ground(p: Vector3): Vector3
		local hit = Workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), params)
		return hit and hit.Position or Vector3.new(p.X, position.Y - 3, p.Z)
	end

	-- 1. Charge at the caster.
	Vfx.coreFlash(position + dir * 2, ICE, 2.4, 0.16)

	-- 2-4. A line of spikes that grows along the ground and fans out.
	for i = 1, 9 do
		task.delay(0.12 + i * 0.028, function()
			if not folder.Parent then return end
			local spot = ground(position + dir * (2 + i * 2.1))
			local facing = CFrame.lookAt(spot, spot + dir)
			iceSpike(folder, facing * CFrame.Angles(math.rad(-14), 0, 0), 1.6 + i * 0.5, 1 + i * 0.14, ICE)
			if i % 2 == 0 then
				for _, side in { -1, 1 } do
					local offset = ground(spot + right * side * (1 + i * 0.22))
					local tilted = CFrame.lookAt(offset, offset + dir) * CFrame.Angles(0, 0, math.rad(-side * 28))
					iceSpike(folder, tilted, 0.8 + i * 0.28, 0.7 + i * 0.08, ICE_DEEP)
				end
			end
		end)
	end

	-- 5-6. Floor cracks and one big cluster at the end of the line.
	task.delay(0.42, function()
		if not folder.Parent then return end
		local tip = ground(position + dir * 23)
		for i = 1, 7 do
			local angle = i / 7 * math.pi * 2
			local length = 4 + (i % 3) * 2
			local cf = CFrame.new(tip + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -length * 0.5)
			makePart(folder, Vector3.new(0.3, 0.12, length), cf, ICE_DEEP, Enum.Material.Neon)
		end
		for i = 1, 5 do
			local angle = i / 5 * math.pi * 2
			local lean = CFrame.new(tip) * CFrame.Angles(0, angle, 0) * CFrame.Angles(math.rad(-24), 0, 0)
			iceSpike(folder, lean, 5 + (i % 2) * 2, 2, ICE_DEEP)
		end
		iceSpike(folder, CFrame.new(tip), 10, 3, ICE)
		Vfx.coreFlash(tip + Vector3.new(0, 4, 0), ICE, 6, 0.3)
		Vfx.ring(tip + Vector3.new(0, 0.5, 0), ICE, 6, { duration = 0.6, grow = 3 })
		Vfx.shakeAt(tip, 0.45, 110, 0.25)
	end)

	-- 7-8. Shatter into shards and leave frost mist.
	task.delay(1.15, function()
		if not folder.Parent then return end
		folder:ClearAllChildren()
		for _, along in { 8, 15, 23 } do
			local spot = ground(position + dir * along)
			Vfx.shards(spot + Vector3.new(0, 1.5, 0), ICE, 8)
			Vfx.burst(spot + Vector3.new(0, 1, 0), Color3.fromRGB(225, 246, 255), { count = 10, texture = SMOKE, size = 2.6, lifetime = 0.7, emission = 0.3, speedMin = 3, speedMax = 8 })
		end
	end)
end

-- Dragon powers ---------------------------------------------------------------

local function baseCast(position: Vector3, color: Color3)
	Vfx.coreFlash(position + Vector3.new(0, 4, 0), color, 5, 0.3)
	Vfx.ring(position + Vector3.new(0, 1, 0), color, 6, { duration = 0.85, grow = 5 })
	Vfx.burst(position + Vector3.new(0, 3, 0), color, { count = 26, speedMin = 10, speedMax = 26 })
end

-- Brief PixelFX-style wind-up telegraph: inward-contracting flash ring before
-- the main impact fires, giving every power a crisp anticipate -> release beat.
function Vfx.windupCharge(position: Vector3, color: Color3, radius: number?)
	local r = radius or 4.5
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(0.28, r * 2.2, r * 2.2)
	part.CFrame = CFrame.new(position + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, 0, math.rad(90))
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color:Lerp(WHITE, 0.45)
	part.Transparency = 0.25
	part.Parent = Workspace
	Debris:AddItem(part, 0.2)
	TweenService:Create(part, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = Vector3.new(0.28, 0.6, 0.6),
		Transparency = 1,
	}):Play()
end

-- Radial glowing ground fissures + kicked-up debris chunks around an impact
-- point (8-step VFX juice pattern; all parts unshadowed and Debris-cleaned).
function Vfx.groundCracks(position: Vector3, color: Color3, count: number?, radius: number?)
	local n = count or 6
	local rad = radius or 7
	local folder = effectFolder("DK_VfxCracks", 1.35)
	local baseY = position.Y + 0.14
	for i = 1, n do
		local angle = (i / n) * math.pi * 2 + (math.random() - 0.5) * 0.35
		local length = rad * (0.65 + (i % 3) * 0.22)
		local cf = CFrame.new(position.X, baseY, position.Z) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -length * 0.5)
		local crack = makePart(folder, Vector3.new(0.28, 0.12, 0.4), cf, color, Enum.Material.Neon)
		crack.Transparency = 0.1
		TweenService:Create(crack, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.28, 0.12, length),
		}):Play()
		task.delay(0.55, function()
			if crack.Parent then
				TweenService:Create(crack, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Transparency = 1,
				}):Play()
			end
		end)
	end
	-- Small kicked-up debris chunks.
	for i = 1, math.min(n, 6) do
		local a = (i / n) * math.pi * 2 + 0.2
		local s = 0.45 + math.random() * 0.45
		local startPos = Vector3.new(position.X + math.cos(a) * 1.4, baseY + 0.4, position.Z + math.sin(a) * 1.4)
		local endPos = Vector3.new(position.X + math.cos(a) * (rad * 0.75), baseY + 2.6 + math.random() * 2.2, position.Z + math.sin(a) * (rad * 0.75))
		local chunk = makePart(folder, Vector3.new(s, s * 0.75, s), CFrame.new(startPos), color:Lerp(Color3.fromRGB(92, 86, 82), 0.55), Enum.Material.Slate)
		TweenService:Create(chunk, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(endPos) * CFrame.Angles(math.random() * 5, math.random() * 5, math.random() * 5),
			Transparency = 1,
		}):Play()
	end
end

-- Celebratory golden star-glint & multi-color confetti fountain for rare
-- hatches, milestones, and Colosseum victories.
function Vfx.celebrationBurst(position: Vector3, accentColor: Color3?)
	local accent = accentColor or GOLD
	local palette = { GOLD, WHITE, accent, Color3.fromRGB(80, 232, 255) }
	for i, col in palette do
		task.delay((i - 1) * 0.05, function()
			Vfx.burst(position + Vector3.new(0, 3.2 + (i - 1) * 0.5, 0), col, {
				count = 16,
				speedMin = 10,
				speedMax = 28,
				size = 1.05,
				lifetime = 0.95,
				drag = 1.6,
			})
		end)
	end
	Vfx.ring(position + Vector3.new(0, 0.8, 0), GOLD, 4.5, { duration = 0.85, grow = 5 })
end

-- The juice ladder (docs/VFX_REFERENCES.md): after the main shape, fan smaller
-- copies around the impact and leave ambient particles in the air, so an
-- effect keeps living for a second instead of vanishing in one frame.

-- Smaller bursts fanned around the epicentre.
function Vfx.fan(position: Vector3, color: Color3, count: number?)
	local n = count or 4
	for i = 1, n do
		local a = (i / n) * math.pi * 2
		local off = Vector3.new(math.cos(a) * (2.5 + i * 0.6), 0.6 + (i % 2) * 1.2, math.sin(a) * (2.5 + i * 0.6))
		task.delay((i - 1) * 0.035, function()
			Vfx.burst(position + off, color, { count = 5, speedMin = 3, speedMax = 10, size = 0.7, lifetime = 0.4 })
		end)
	end
end

local AMBIENCE: { [string]: any } = {
	snow = { texture = SPARK, rate = 14, speedMin = 0.5, speedMax = 2.0, accel = Vector3.new(0, -3.2, 0), size = 0.6, emission = 0.4 },
	ember = { texture = FIRE, rate = 10, speedMin = 1.5, speedMax = 4.5, accel = Vector3.new(0, 3.5, 0), size = 0.8, emission = 1 },
	arcane = { texture = SPARK, rate = 12, speedMin = 0.8, speedMax = 3.2, accel = Vector3.new(0, 1.8, 0), size = 0.8, emission = 1 },
	wind = { texture = SPARK, rate = 16, speedMin = 8, speedMax = 16, accel = Vector3.new(0, 0, 0), size = 0.5, emission = 0.7 },
	motes = { texture = SPARK, rate = 10, speedMin = 0.4, speedMax = 1.6, accel = Vector3.new(0, 1.2, 0), size = 0.6, emission = 1 },
	dust = { texture = SMOKE, rate = 8, speedMin = 0.6, speedMax = 2.4, accel = Vector3.new(0, 0.8, 0), size = 1.4, emission = 0 },
}

-- Lingering ambience: snow drifting down, embers rising, arcane motes,
-- sideways wind streaks or a low dust veil. Stops emitting after ~1 s and
-- lets the live particles finish.
function Vfx.ambience(position: Vector3, color: Color3, style: string?)
	local spec = AMBIENCE[style or "motes"] or AMBIENCE.motes
	local cf = CFrame.new(position + Vector3.new(0, 6, 0))
	if style == "wind" then cf = cf * CFrame.Angles(0, math.rad(90), 0) end
	local anchor = makePart(Workspace, Vector3.new(1, 1, 1), cf, color, Enum.Material.SmoothPlastic)
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	local em = Instance.new("ParticleEmitter")
	em.Texture = spec.texture
	em.Color = ColorSequence.new(color, color:Lerp(WHITE, 0.7))
	em.LightEmission = spec.emission
	em.LightInfluence = 0
	em.Lifetime = NumberRange.new(1.2, 2.6)
	em.Speed = NumberRange.new(spec.speedMin, spec.speedMax)
	local spread = style == "wind" and 20 or 180
	em.SpreadAngle = Vector2.new(spread, spread)
	em.Acceleration = spec.accel
	em.Rate = spec.rate
	em.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, spec.size),
		NumberSequenceKeypoint.new(0.6, spec.size * 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	em.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	em.ZOffset = 1
	em.Parent = anchor
	task.delay(1.1, function()
		if em.Parent then em.Rate = 0 end
	end)
	Debris:AddItem(anchor, 4.2)
end

local AMBIENCE_STYLE: { [string]: string } = {
	Ember = "ember",
	Frost = "snow",
	Tide = "snow",
	Gale = "wind",
	Shadow = "arcane",
	Cosmos = "arcane",
	Radiance = "motes",
	Storm = "motes",
	Crystal = "motes",
	Verdant = "motes",
	Venom = "motes",
	Stone = "dust",
}

-- Element-flavoured ability cast, used by world escape powers and by
-- Colosseum battle abilities. `opts.isLocal` adds the heavier screen effects
-- (flash, shake, speed lines) only for the caster's own client.
function Vfx.power(powerId: string, position: Vector3, opts: { isLocal: boolean? }?)
	local power = Powers.ById[powerId]
	local e = power and Elements.ById[power.element]
	local color = e and e.primary or Color3.fromRGB(56, 239, 210)
	local second = e and e.secondary or WHITE
	local isLocal = opts ~= nil and opts.isLocal == true
	local dir = viewFacingDir()
	local top = position + Vector3.new(0, 4, 0)

	-- Crisp wind-up telegraph ring before the signature burst.
	Vfx.windupCharge(position, color, 4.6)

	if powerId == "ember_dash" then
		Vfx.groundCracks(position, Color3.fromRGB(255, 113, 56), 6, 7.5)
		Vfx.slash(top, dir, Color3.fromRGB(255, 113, 56), { radius = 11, width = 4, span = math.rad(170), sweep = 1.8, drift = 4 })
		Vfx.slash(top, dir, Color3.fromRGB(255, 196, 81), { radius = 8, width = 3, span = math.rad(140), roll = 0.5, sweep = -1.6, drift = 4 })
		Vfx.pillar(position, Color3.fromRGB(255, 120, 50), 34, 3.4, 0.7)
		Vfx.burst(position + Vector3.new(0, 2, 0), Color3.fromRGB(255, 150, 40), { count = 36, texture = FIRE, speedMin = 8, speedMax = 24, size = 2.0, lifetime = 0.6, emission = 0.8 })
		baseCast(position, color)
		if isLocal then Vfx.speedLines(Color3.fromRGB(255, 170, 80), 0.45) end
	elseif powerId == "frost_snap" then
		Vfx.ring(position + Vector3.new(0, 1, 0), Color3.fromRGB(169, 231, 255), 7, { duration = 0.95, grow = 4 })
		Vfx.burst(top, Color3.fromRGB(210, 245, 255), { count = 24, speedMin = 6, speedMax = 18, size = 0.9 })
		-- `dir` points back at the camera, so the spikes travel away from it.
		Vfx.iceSpikes(position, -dir)
	elseif powerId == "shadow_step" then
		local violet = Color3.fromRGB(150, 100, 255)
		Vfx.slash(top, dir, Color3.fromRGB(100, 60, 190), { radius = 10, width = 4.4, span = math.rad(180), sweep = 2.2 })
		Vfx.pillar(position, Color3.fromRGB(70, 40, 130), 32, 5.0, 0.8)
		Vfx.burst(position + Vector3.new(0, 2, 0), Color3.fromRGB(70, 50, 110), { count = 30, texture = SMOKE, size = 4.0, lifetime = 0.9, emission = 0, speedMin = 4, speedMax = 12 })
		Vfx.burst(top, violet, { count = 26, speedMin = 8, speedMax = 22 })
		Vfx.coreFlash(top, violet, 5, 0.3)
		Vfx.ring(position + Vector3.new(0, 1, 0), violet, 6, { duration = 0.8, grow = 5 })
	elseif powerId == "gale_leap" then
		for i = 0, 2 do
			Vfx.slash(top, dir, Color3.fromRGB(190, 235, 255), { radius = 8 + i * 2, width = 2.4, span = math.rad(170), roll = i * 0.9, sweep = 2.4, duration = 0.42, drift = 3 })
		end
		Vfx.pillar(position, Color3.fromRGB(200, 240, 255), 42, 3.6, 0.75)
		Vfx.ring(position + Vector3.new(0, 1, 0), Color3.fromRGB(155, 216, 255), 7, { duration = 0.8, grow = 5 })
		Vfx.ring(position + Vector3.new(0, 8, 0), Color3.fromRGB(230, 247, 255), 5, { duration = 0.9, grow = 4 })
		Vfx.burst(top, Color3.fromRGB(220, 245, 255), { count = 30, speedMin = 10, speedMax = 28 })
		Vfx.coreFlash(top, Color3.fromRGB(155, 216, 255), 5, 0.3)
		if isLocal then Vfx.speedLines(Color3.fromRGB(220, 245, 255), 0.5) end
	elseif powerId == "radiance_flash" then
		local gold = Color3.fromRGB(255, 226, 130)
		Vfx.pillar(position, gold, 50, 5.2, 0.9)
		Vfx.ring(top, gold, 8, { duration = 0.9, grow = 6 })
		Vfx.ring(top + Vector3.new(0, 3, 0), WHITE, 5, { duration = 1.0, grow = 5 })
		Vfx.burst(top, gold, { count = 40, speedMin = 10, speedMax = 30 })
		Vfx.coreFlash(top, gold, 8, 0.36)
		if isLocal then
			Vfx.flash(Color3.fromRGB(255, 244, 200), 0.25, 0.45)
			Vfx.speedLines(gold, 0.45)
		end
	elseif powerId == "verdant_bloom" then
		local green = Color3.fromRGB(120, 225, 120)
		Vfx.pillar(position, green, 28, 3.2, 0.8)
		Vfx.ring(position + Vector3.new(0, 1, 0), green, 7, { duration = 1.0, grow = 5 })
		Vfx.ring(position + Vector3.new(0, 2, 0), Color3.fromRGB(200, 240, 110), 5, { duration = 1.1, grow = 4 })
		Vfx.burst(top, Color3.fromRGB(170, 240, 120), { count = 34, speedMin = 5, speedMax = 16, size = 1.2 })
		Vfx.coreFlash(top, green, 5, 0.3)
	elseif powerId == "tide_shield" then
		local aqua = Color3.fromRGB(80, 210, 230)
		local dome = makePart(Workspace, Vector3.new(2, 2, 2), CFrame.new(position + Vector3.new(0, 4, 0)), aqua, Enum.Material.Neon, Enum.PartType.Ball)
		dome.Transparency = 0.55
		Debris:AddItem(dome, 1.0)
		TweenService:Create(dome, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(18, 18, 18),
			Transparency = 1,
		}):Play()
		Vfx.ring(position + Vector3.new(0, 1, 0), aqua, 8, { duration = 0.9, grow = 5 })
		Vfx.ring(position + Vector3.new(0, 2, 0), Color3.fromRGB(150, 240, 235), 6, { duration = 1.0, grow = 5 })
		Vfx.burst(top, Color3.fromRGB(150, 240, 235), { count = 30, speedMin = 5, speedMax = 16 })
		Vfx.coreFlash(top, aqua, 4, 0.28)
	elseif powerId == "stone_skin" then
		local amber = Color3.fromRGB(217, 162, 92)
		Vfx.groundCracks(position, amber, 7, 8.5)
		Vfx.ring(position + Vector3.new(0, 0.8, 0), amber, 8, { duration = 0.9, grow = 5 })
		Vfx.ring(position + Vector3.new(0, 1.2, 0), Color3.fromRGB(140, 103, 67), 5, { duration = 1.05, grow = 4 })
		Vfx.shards(position + Vector3.new(0, 1.5, 0), Color3.fromRGB(160, 125, 90), 14)
		Vfx.burst(position + Vector3.new(0, 1, 0), Color3.fromRGB(190, 165, 135), { count = 24, texture = SMOKE, size = 3.4, lifetime = 0.8, emission = 0, speedMin = 5, speedMax = 12 })
		Vfx.pillar(position, amber, 24, 3.0, 0.7)
		Vfx.coreFlash(top, amber, 4.4, 0.28)
	elseif powerId == "storm_call" then
		Vfx.groundCracks(position, Color3.fromRGB(244, 228, 85), 6, 8)
		for i = 1, 5 do
			local delay = (i - 1) * 0.06
			local boltColor = i % 2 == 0 and Color3.fromRGB(244, 228, 85) or Color3.fromRGB(139, 123, 255)
			local boltDist = 4 + i * 2.2
			local boltHeight = 58 + i * 3
			if delay == 0 then
				Vfx.lightning(position, boltColor, { dist = boltDist, height = boltHeight })
			else
				task.delay(delay, function()
					Vfx.lightning(position, boltColor, { dist = boltDist, height = boltHeight })
				end)
			end
		end
		Vfx.ring(position + Vector3.new(0, 1, 0), Color3.fromRGB(139, 123, 255), 9, { duration = 0.9, grow = 5 })
		Vfx.ring(position + Vector3.new(0, 2, 0), Color3.fromRGB(244, 228, 85), 6, { duration = 1.0, grow = 4 })
		Vfx.coreFlash(top, Color3.fromRGB(244, 228, 85), 6, 0.3)
		if isLocal then Vfx.flash(Color3.fromRGB(230, 225, 255), 0.5, 0.3) end
	elseif powerId == "crystal_ward" then
		Vfx.groundCracks(position, Color3.fromRGB(140, 244, 255), 6, 7.5)
		Vfx.slash(top, dir, Color3.fromRGB(255, 134, 216), { radius = 10, width = 3.6, span = math.rad(160), sweep = 2.0 })
		Vfx.slash(top, dir, Color3.fromRGB(140, 244, 255), { radius = 10, width = 3.6, span = math.rad(160), roll = 1.2, sweep = -2.0 })
		Vfx.shards(position + Vector3.new(0, 2, 0), Color3.fromRGB(255, 160, 230), 10)
		Vfx.shards(position + Vector3.new(0, 2, 0), Color3.fromRGB(150, 240, 255), 10)
		Vfx.ring(position + Vector3.new(0, 1, 0), Color3.fromRGB(255, 134, 216), 7, { duration = 0.9, grow = 5 })
		Vfx.coreFlash(top, Color3.fromRGB(200, 190, 255), 5, 0.3)
		Vfx.burst(top, Color3.fromRGB(255, 190, 240), { count = 30, speedMin = 8, speedMax = 22 })
	elseif powerId == "venom_lash" then
		local lime = Color3.fromRGB(182, 240, 74)
		Vfx.slash(top, dir, lime, { radius = 11, width = 3.8, span = math.rad(170), sweep = 2.2, drift = 4 })
		Vfx.slash(top + Vector3.new(0, -1.5, 0), dir, Color3.fromRGB(74, 124, 43), { radius = 8.5, width = 3.0, span = math.rad(140), roll = -0.6, sweep = 1.7 })
		Vfx.pillar(position, lime, 26, 3.0, 0.7)
		Vfx.burst(top, lime, { count = 34, speedMin = 6, speedMax = 18, size = 1.4 })
		Vfx.ring(position + Vector3.new(0, 1, 0), lime, 6, { duration = 0.85, grow = 5 })
		Vfx.coreFlash(top, lime, 4.6, 0.28)
	elseif powerId == "cosmos_warp" then
		local violet = Color3.fromRGB(169, 139, 255)
		local pink = Color3.fromRGB(255, 158, 232)
		Vfx.pillar(position, violet, 46, 4.4, 0.9)
		for i = 1, 3 do
			task.delay((i - 1) * 0.08, function()
				Vfx.ring(position + Vector3.new(0, 1.5 + i * 0.5, 0), i % 2 == 0 and pink or violet, 6 + i * 2, { duration = 0.95, grow = 5 })
			end)
		end
		Vfx.shards(position + Vector3.new(0, 3, 0), pink, 18)
		Vfx.burst(top, violet, { count = 40, speedMin = 8, speedMax = 26, size = 1.3 })
		Vfx.coreFlash(top, pink, 6, 0.32)
		Vfx.lightning(position, violet, { dist = 5 })
		-- Warping space itself: the brief tear is the signature of this power.
		Vfx.realityTear(position, violet)
		if isLocal then Vfx.speedLines(violet, 0.5) end
	else
		Vfx.slash(top, dir, color, { radius = 9.5, width = 3.4, span = math.rad(150), sweep = 1.6 })
		Vfx.ring(position + Vector3.new(0, 1, 0), second, 5, { duration = 0.8, grow = 4 })
		baseCast(position, color)
	end

	-- Last rung of the juice ladder: side fan + lingering ambience.
	Vfx.fan(position, color, 4)
	Vfx.ambience(position, color, power and AMBIENCE_STYLE[power.element] or "motes")

	if isLocal then
		Vfx.shakeAt(position, 0.32, 60, 0.26)
	end
end

-- Arrival show for the Secret Divine Realm: a reality tear opens, gold light
-- floods the landing point, and a slow ambience settles behind the player.
function Vfx.divineReveal(position: Vector3)
	local gold = Color3.fromRGB(255, 226, 130)
	local white = Color3.fromRGB(255, 250, 235)
	Vfx.realityTear(position + Vector3.new(0, 2, 0), Color3.fromRGB(200, 170, 255))
	Vfx.pillar(position, gold, 90, 7, 1.6)
	Vfx.ring(position + Vector3.new(0, 1, 0), gold, 10, { duration = 1.3, grow = 6, thickness = 0.7 })
	Vfx.ring(position + Vector3.new(0, 3, 0), white, 6, { duration = 1.5, grow = 5 })
	Vfx.burst(position + Vector3.new(0, 4, 0), gold, { count = 60, speedMin = 12, speedMax = 34, size = 1.4 })
	Vfx.burst(position + Vector3.new(0, 2, 0), white, { count = 30, speedMin = 6, speedMax = 18, size = 1.0 })
	Vfx.coreFlash(position + Vector3.new(0, 4, 0), gold, 9, 0.5)
	Vfx.ambience(position, gold, "motes")
	Vfx.flash(white, 0.6, 0.5)
	Vfx.speedLines(gold, 0.7)
end

-- Sovereign's Gaze telegraph pulse: golden-red sky flash + shockwave ring + tremor.
function Vfx.divineTap(position: Vector3)
	local warnCol = Color3.fromRGB(255, 92, 46)
	Vfx.ring(position, warnCol, 18, { duration = 1.2, grow = 4.5, thickness = 0.9 })
	Vfx.flash(Color3.fromRGB(255, 96, 52), 0.78, 0.35)
	Vfx.shake(0.32, 0.35)
end

-- Sovereign's Gaze punishment shockwave when caught moving during inspection.
function Vfx.divineShockwave(position: Vector3)
	local red = Color3.fromRGB(255, 48, 48)
	Vfx.ring(position + Vector3.new(0, 1.5, 0), red, 8, { duration = 0.75, grow = 5.5, thickness = 0.6 })
	Vfx.coreFlash(position + Vector3.new(0, 3, 0), red, 6.5, 0.3)
	Vfx.burst(position + Vector3.new(0, 2.5, 0), Color3.fromRGB(255, 130, 72), { count = 36, speedMin = 12, speedMax = 30, size = 1.2 })
	Vfx.flash(red, 0.62, 0.32)
	Vfx.shake(0.75, 0.42)
end

-- Sovereign's Nest Summit climax: towering golden pillar of light + triple rings.
function Vfx.divineSummitClaim(position: Vector3)
	local gold = Color3.fromRGB(255, 226, 120)
	local white = Color3.fromRGB(255, 252, 236)
	Vfx.pillar(position, gold, 140, 10, 2.2)
	Vfx.ring(position + Vector3.new(0, 2, 0), gold, 14, { duration = 1.5, grow = 6, thickness = 0.9 })
	Vfx.ring(position + Vector3.new(0, 6, 0), white, 9, { duration = 1.7, grow = 5, thickness = 0.7 })
	Vfx.burst(position + Vector3.new(0, 6, 0), gold, { count = 72, speedMin = 14, speedMax = 40, size = 1.6 })
	Vfx.coreFlash(position + Vector3.new(0, 6, 0), gold, 11, 0.55)
	Vfx.ambience(position, gold, "motes")
	Vfx.flash(gold, 0.55, 0.55)
	Vfx.speedLines(gold, 0.75)
	Vfx.shake(0.55, 0.45)
end

-- Colosseum -------------------------------------------------------------------

-- Reality tear: the glitch reference (docs/VFX_REFERENCES.md #1) cut down to
-- its essence - a handful of angular neon slabs that flicker in and jump
-- sideways around the subject, then a white snap-back flash. Deliberately
-- few parts: this is punctuation, not a screen full of noise.
function Vfx.realityTear(position: Vector3, color: Color3)
	local center = position + Vector3.new(0, 5, 0)
	for i = 1, 8 do
		local w = 1.5 + math.random() * 5
		local h = 0.18 + math.random() * 0.35
		local off = Vector3.new((math.random() - 0.5) * 12, (math.random() - 0.5) * 12, (math.random() - 0.5) * 12)
		local cf = CFrame.new(center + off) * CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)
		local slab = makePart(Workspace, Vector3.new(w, h, 0.18), cf, i % 3 == 0 and WHITE or color, Enum.Material.Neon)
		slab.Transparency = math.random() * 0.3
		slab.CanCollide = false
		slab.CanQuery = false
		local life = 0.08 + math.random() * 0.18
		Debris:AddItem(slab, life + 0.35)
		task.delay(life, function()
			if not slab.Parent then return end
			-- Jump sideways, then vanish: the classic displaced-frame read.
			slab.CFrame += Vector3.new((math.random() - 0.5) * 6, 0, (math.random() - 0.5) * 2)
			TweenService:Create(slab, TweenInfo.new(0.12), { Transparency = 1 }):Play()
		end)
	end
	task.delay(0.22, function()
		Vfx.coreFlash(center, WHITE, 7, 0.22)
		Vfx.ring(position + Vector3.new(0, 1, 0), color, 7, { duration = 0.6, grow = 4 })
	end)
end

function Vfx.arenaClash(p: any)
	local impact = p.position
	if typeof(impact) ~= "Vector3" then return end
	local from = typeof(p.from) == "Vector3" and p.from or impact
	local dir = Vector3.new(impact.X - from.X, 0, impact.Z - from.Z)
	if dir.Magnitude < 0.5 then dir = Vector3.new(0, 0, -1) end
	dir = dir.Unit
	local color = Vfx.elementColor(p.element)
	local big = p.big == true
	local top = impact + Vector3.new(0, 4.5, 0)
	local sign = p.side == 2 and -1 or 1

	Vfx.slash(top, dir, color, {
		radius = big and 13 or 9.5,
		width = big and 4.6 or 3.2,
		span = math.rad(big and 180 or 140),
		sweep = sign * (big and 2.2 or 1.5),
		drift = 3,
		duration = big and 0.42 or 0.3,
	})
	Vfx.coreFlash(top, color, big and 8 or 5, big and 0.34 or 0.24)
	Vfx.burst(top, color, { count = big and 44 or 24, speedMin = 10, speedMax = big and 34 or 24 })
	Vfx.ring(impact + Vector3.new(0, 1.0, 0), color, big and 10 or 6, { duration = big and 0.85 or 0.6, grow = big and 5 or 4 })
	if big then
		Vfx.groundCracks(impact, color, 6, 8.5)
		Vfx.shards(top, color, 10)
		Vfx.slash(top, dir, WHITE, {
			radius = 10.5,
			width = 4.5,
			span = math.rad(210),
			roll = 0.7,
			sweep = -sign * 2.4,
			duration = 0.42,
		})
		Vfx.lightning(impact, color, { dist = 6 })
		Vfx.burst(impact + Vector3.new(0, 1.5, 0), Color3.fromRGB(210, 195, 175), { count = 16, texture = SMOKE, size = 3, lifetime = 0.8, emission = 0, speedMin = 8, speedMax = 16 })
		if Vfx.near(impact, 190) then
			Vfx.speedLines(color, 0.45)
			Vfx.flash(color, 0.8, 0.28)
			Vfx.shakeAt(impact, 0.7, 190, 0.35)
		end
	else
		Vfx.shakeAt(impact, 0.3, 140, 0.22)
	end
end

function Vfx.arenaFinish(p: any)
	local position = p.position
	if typeof(position) ~= "Vector3" then return end
	local color = Vfx.elementColor(p.element)
	local dir = viewFacingDir()
	Vfx.pillar(position, color, 56, 6, 1.0)
	Vfx.coreFlash(position + Vector3.new(0, 5, 0), color, 11, 0.4)
	Vfx.slash(position + Vector3.new(0, 5, 0), dir, color, { radius = 15, width = 5.5, span = math.rad(190), sweep = 2.6, duration = 0.5 })
	Vfx.slash(position + Vector3.new(0, 5, 0), dir, WHITE, { radius = 12, width = 5, span = math.rad(160), roll = 0.8, sweep = -2.2, duration = 0.5 })
	for i = 1, 3 do
		Vfx.ring(position + Vector3.new(0, 1 + i * 0.5, 0), i == 2 and WHITE or color, 8 + i * 2, { duration = 0.95, grow = 5 })
	end
	Vfx.burst(position + Vector3.new(0, 5, 0), color, { count = 60, speedMin = 14, speedMax = 40, size = 1.5 })
	Vfx.lightning(position, color)
	Vfx.lightning(position, color)
	Vfx.groundCracks(position, color, 8, 10)
	Vfx.celebrationBurst(position, color)
	Vfx.fan(position, color, 6)
	Vfx.ambience(position, color, "motes")
	if Vfx.near(position, 200) then
		Vfx.speedLines(color, 0.7)
		Vfx.flash(color, 0.65, 0.4)
		Vfx.shakeAt(position, 0.9, 220, 0.5)
	end
end

return Vfx
