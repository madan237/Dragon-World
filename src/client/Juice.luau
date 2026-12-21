--!strict
-- Client-side game-feel ("juice") module: Perlin camera shake, impact hitstop,
-- simulated chromatic aberration + FOV kick, safe haptic rumble, and pooled
-- fracture debris bursts.

local HapticService = game:GetService("HapticService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local Juice = {}

-- Configurable 4x4 flipbook textures (assets/textures/flipbook_*_4x4.png).
-- Empty strings safely fall back to Roblox's built-in sparkle texture.
Juice.FLIPBOOK_ASSETS = {
	fire = "",
	void = "",
	frost = "",
}

-- Configurable chromatic aberration edge overlays (assets/textures/ca_*.png).
-- Empty strings safely fall back to UIGradient R/G/B edge vignette frames.
Juice.CA_OVERLAY_ASSETS = {
	red = "",
	cyan = "",
}

local SHAKE_BIND_NAME = "DK_JuiceCameraShake"
local MOBILE_SCALE = 0.6
local MAX_ROT_DEG = 4.2
local MAX_OFFSET_STUDS = 0.85
local NOISE_FREQ = 19

local shakeTrauma = 0
local shakeDecay = 1.8
local shakeSeed = 13.37
local shakeBound = false

local baseFov: number? = nil
local fovKickOffset = 0
local fovKickToken = 0

local chromaticGui: ScreenGui? = nil
local chromaticLayers: { Frame } = {}
local chromaticImages: { ImageLabel } = {}
local chromaticToken = 0

local hitstopTrackOriginals: { [AnimationTrack]: { speed: number, refs: number } } = {}
local hitstopEmitterOriginals: { [ParticleEmitter]: { timeScale: number, refs: number } } = {}

type ActiveShard = {
	part: BasePart,
	velocity: Vector3,
	rotVel: Vector3,
	age: number,
	lifetime: number,
	baseSize: Vector3,
	pooled: boolean,
}

local SHARD_POOL_SIZE = 36
local shardFolder: Folder? = nil
local shardPool: { BasePart } = {}
local activeShards: { ActiveShard } = {}
local shardStepper: RBXScriptConnection? = nil

local function isTouchMobile(): boolean
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

local function motionScale(): number
	return if isTouchMobile() then MOBILE_SCALE else 1
end

local function ensureShakeBinding()
	if shakeBound then return end
	shakeBound = true
	RunService:BindToRenderStep(SHAKE_BIND_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local cam = Workspace.CurrentCamera
		if not cam then return end

		if shakeTrauma > 0 then
			shakeSeed += dt * NOISE_FREQ
			local amp = (shakeTrauma * shakeTrauma) * motionScale()
			local nx = math.noise(shakeSeed, 1.13, 0.5)
			local ny = math.noise(shakeSeed, 4.71, 0.5)
			local nz = math.noise(shakeSeed, 9.29, 0.5)
			local rx = math.noise(shakeSeed, 14.8, 0.5)
			local ry = math.noise(shakeSeed, 21.3, 0.5)
			local rz = math.noise(shakeSeed, 29.7, 0.5)

			local offset = Vector3.new(nx, ny, nz) * (MAX_OFFSET_STUDS * amp)
			local rotRad = math.rad(MAX_ROT_DEG * amp)
			cam.CFrame = cam.CFrame * CFrame.new(offset) * CFrame.Angles(rx * rotRad, ry * rotRad, rz * rotRad)
			shakeTrauma = math.max(0, shakeTrauma - shakeDecay * dt)
		end

		if shakeTrauma <= 0 and math.abs(fovKickOffset) < 0.01 then
			shakeBound = false
			RunService:UnbindFromRenderStep(SHAKE_BIND_NAME)
		end
	end)
end

-- Perlin-noise rotational + translational camera shake via BindToRenderStep.
-- Auto-scaled 60% on touch/mobile devices to prevent motion sickness.
function Juice.shake(trauma: number, decay: number?)
	local add = math.clamp(trauma, 0, 1)
	if add <= 0 then return end
	shakeTrauma = math.clamp(shakeTrauma + add, 0, 1)
	if decay ~= nil and decay > 0 then
		shakeDecay = decay
	else
		shakeDecay = 1.8
	end
	ensureShakeBinding()
end

-- 50-90ms impact freeze slowing relevant AnimationTracks to 0.02 and
-- ParticleEmitters to 0.05, then cleanly restoring original speeds.
function Juice.hitstop(duration: number?, targets: { Instance }?)
	local freezeTime = math.clamp(duration or 0.07, 0.05, 0.09)
	local roots: { Instance } = {}
	if targets and #targets > 0 then
		for _, inst in targets do
			table.insert(roots, inst)
		end
	else
		local localPlayer = Players.LocalPlayer
		if localPlayer and localPlayer.Character then
			table.insert(roots, localPlayer.Character)
		end
	end
	if #roots == 0 then return end

	local touchedTracks: { AnimationTrack } = {}
	local touchedEmitters: { ParticleEmitter } = {}
	local seenTrack: { [AnimationTrack]: boolean } = {}
	local seenEmitter: { [ParticleEmitter]: boolean } = {}

	local function collectFrom(root: Instance)
		local list = root:GetDescendants()
		table.insert(list, root)
		for _, inst in list do
			if inst:IsA("Animator") then
				for _, track in inst:GetPlayingAnimationTracks() do
					if not seenTrack[track] then
						seenTrack[track] = true
						table.insert(touchedTracks, track)
					end
				end
			elseif inst:IsA("ParticleEmitter") then
				if not seenEmitter[inst] then
					seenEmitter[inst] = true
					table.insert(touchedEmitters, inst)
				end
			end
		end
	end

	for _, r in roots do
		collectFrom(r)
	end

	for _, track in touchedTracks do
		local entry = hitstopTrackOriginals[track]
		if not entry then
			hitstopTrackOriginals[track] = { speed = track.Speed, refs = 1 }
		else
			entry.refs += 1
		end
		pcall(function()
			track:AdjustSpeed(0.02)
		end)
	end

	for _, emitter in touchedEmitters do
		local entry = hitstopEmitterOriginals[emitter]
		if not entry then
			hitstopEmitterOriginals[emitter] = { timeScale = emitter.TimeScale, refs = 1 }
		else
			entry.refs += 1
		end
		emitter.TimeScale = 0.05
	end

	task.delay(freezeTime, function()
		for _, track in touchedTracks do
			local entry = hitstopTrackOriginals[track]
			if entry then
				entry.refs -= 1
				if entry.refs <= 0 then
					hitstopTrackOriginals[track] = nil
					pcall(function()
						track:AdjustSpeed(entry.speed)
					end)
				end
			end
		end

		for _, emitter in touchedEmitters do
			local entry = hitstopEmitterOriginals[emitter]
			if entry then
				entry.refs -= 1
				if entry.refs <= 0 then
					hitstopEmitterOriginals[emitter] = nil
					if emitter.Parent then
						emitter.TimeScale = entry.timeScale
					end
				end
			end
		end
	end)
end

local function ensureChromaticGui(): { Frame }
	if chromaticGui and chromaticGui.Parent then
		return chromaticLayers
	end
	local localPlayer = Players.LocalPlayer
	if not localPlayer then return {} end
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then return {} end

	local gui = Instance.new("ScreenGui")
	gui.Name = "DK_JuiceChromatic"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 95
	gui.Parent = playerGui
	chromaticGui = gui
	table.clear(chromaticLayers)

	-- Three channel-tinted edge vignette frames (R shifted left, G centered,
	-- B shifted right) using UIGradient to keep the center crystal clear.
	local specs = {
		{ name = "RedEdge", color = Color3.fromRGB(255, 48, 76), offsetX = -10, rot = 0 },
		{ name = "GreenEdge", color = Color3.fromRGB(56, 255, 140), offsetX = 0, rot = 90 },
		{ name = "BlueEdge", color = Color3.fromRGB(54, 120, 255), offsetX = 10, rot = 180 },
	}
	for _, spec in specs do
		local frame = Instance.new("Frame")
		frame.Name = spec.name
		frame.BackgroundColor3 = spec.color
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.Position = UDim2.fromOffset(spec.offsetX, 0)
		frame.Size = UDim2.fromScale(1, 1)
		frame.Active = false
		frame.Parent = gui

		local grad = Instance.new("UIGradient")
		grad.Rotation = spec.rot
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.18, 0.92),
			NumberSequenceKeypoint.new(0.5, 1),
			NumberSequenceKeypoint.new(0.82, 0.92),
			NumberSequenceKeypoint.new(1, 0.35),
		})
		grad.Parent = frame
		table.insert(chromaticLayers, frame)
	end

	table.clear(chromaticImages)
	local imgSpecs = {
		{ name = "CARedOverlay", key = "red" },
		{ name = "CACyanOverlay", key = "cyan" },
	}
	for _, spec in imgSpecs do
		local img = Instance.new("ImageLabel")
		img.Name = spec.name
		img.BackgroundTransparency = 1
		img.BorderSizePixel = 0
		img.Image = ""
		img.ImageTransparency = 1
		img.ScaleType = Enum.ScaleType.Stretch
		img.Size = UDim2.fromScale(1, 1)
		img.Active = false
		img.Parent = gui
		table.insert(chromaticImages, img)
	end

	return chromaticLayers
end

-- Simulated chromatic aberration via brief offset R/G/B edge vignette overlays
-- (or uploaded CA_OVERLAY_ASSETS red/cyan PNGs when configured) plus a camera
-- FOV kick that smoothly returns to baseline.
function Juice.chromaticFlash(intensity: number?, duration: number?)
	local amp = math.clamp(intensity or 0.7, 0.05, 1)
	local dur = math.clamp(duration or 0.22, 0.08, 1.5)
	local layers = ensureChromaticGui()

	chromaticToken += 1
	local myChromatic = chromaticToken
	local spreadPx = math.floor(14 * amp * motionScale())
	local targetAlpha = math.clamp(1 - (0.38 * amp), 0.55, 0.94)

	local hasCustomCA = type(Juice.CA_OVERLAY_ASSETS.red) == "string"
		and #Juice.CA_OVERLAY_ASSETS.red > 0
		and type(Juice.CA_OVERLAY_ASSETS.cyan) == "string"
		and #Juice.CA_OVERLAY_ASSETS.cyan > 0

	if hasCustomCA and #chromaticImages >= 2 then
		local ids = { Juice.CA_OVERLAY_ASSETS.red, Juice.CA_OVERLAY_ASSETS.cyan }
		for i = 1, 2 do
			local img = chromaticImages[i]
			local dir = if i == 1 then -1 else 1
			img.Image = ids[i]
			img.Position = UDim2.fromOffset(dir * spreadPx, 0)
			img.ImageTransparency = targetAlpha
			TweenService:Create(
				img,
				TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					ImageTransparency = 1,
					Position = UDim2.fromOffset(0, 0),
				}
			):Play()
		end
	else
		for i, frame in layers do
			local dir = if i == 1 then -1 elseif i == 3 then 1 else 0
			frame.Position = UDim2.fromOffset(dir * spreadPx, 0)
			frame.BackgroundTransparency = targetAlpha
			TweenService:Create(
				frame,
				TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(0, 0),
				}
			):Play()
		end
	end

	local cam = Workspace.CurrentCamera
	if cam then
		if baseFov == nil then
			baseFov = cam.FieldOfView
		end
		local restFov = baseFov :: number
		local kick = 7.5 * amp * motionScale()
		fovKickToken += 1
		local myFovToken = fovKickToken
		fovKickOffset = kick
		cam.FieldOfView = math.clamp(restFov + kick, 40, 110)

		local tw = TweenService:Create(
			cam,
			TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ FieldOfView = restFov }
		)
		tw:Play()
		task.delay(dur + 0.02, function()
			if fovKickToken == myFovToken then
				fovKickOffset = 0
				baseFov = nil
			end
		end)
	end

	task.delay(dur + 0.05, function()
		if chromaticToken == myChromatic then
			for _, frame in layers do
				frame.BackgroundTransparency = 1
			end
		end
	end)
end

-- Native HapticService + HapticEffect rumble wrapped in pcall so desktop and
-- unsupported devices silently no-op.
function Juice.rumble(intensity: number?, duration: number?)
	local amp = math.clamp(intensity or 0.6, 0.05, 1)
	local dur = math.clamp(duration or 0.14, 0.04, 1.0)

	pcall(function()
		if HapticService:IsVibrationSupported(Enum.UserInputType.Gamepad1) then
			if HapticService:IsMotorSupported(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Large) then
				HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Large, amp)
			end
			if HapticService:IsMotorSupported(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Small) then
				HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Small, amp * 0.7)
			end
			task.delay(dur, function()
				pcall(function()
					HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Large, 0)
					HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Small, 0)
				end)
			end)
		end
	end)

	pcall(function()
		local effect = Instance.new("HapticEffect")
		effect.Type = Enum.HapticEffectType.GameplayExplosion
		effect.Looped = false
		effect.Parent = Workspace
		effect:Play()
		task.delay(dur + 0.05, function()
			pcall(function()
				effect:Stop()
				effect:Destroy()
			end)
		end)
	end)
end

local function ensureShardFolder(): Folder
	if shardFolder and shardFolder.Parent then
		return shardFolder
	end
	local existing = Workspace:FindFirstChild("DK_JuiceDebris")
	if existing and existing:IsA("Folder") then
		shardFolder = existing
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "DK_JuiceDebris"
	folder.Parent = Workspace
	shardFolder = folder
	return folder
end

local function makePooledWedge(): BasePart
	local part = Instance.new("WedgePart")
	part.Name = "DK_FractureShard"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Size = Vector3.new(0.45, 0.65, 0.9)
	part.Transparency = 1
	part.CFrame = CFrame.new(0, -1000, 0)
	part.Parent = ensureShardFolder()
	return part
end

local function acquirePooledShard(): BasePart
	local n = #shardPool
	if n > 0 then
		local p = shardPool[n]
		shardPool[n] = nil
		if p and p.Parent then
			return p
		end
	end
	return makePooledWedge()
end

local function releaseShard(entry: ActiveShard)
	if entry.pooled and #shardPool < SHARD_POOL_SIZE and entry.part.Parent then
		entry.part.Transparency = 1
		entry.part.CFrame = CFrame.new(0, -1000, 0)
		table.insert(shardPool, entry.part)
	elseif entry.part.Parent then
		entry.part:Destroy()
	end
end

local function cloneTemplatePart(template: Instance): BasePart?
	if template:IsA("BasePart") then
		local clone = template:Clone()
		clone.Anchored = true
		clone.CanCollide = false
		clone.CanQuery = false
		clone.CanTouch = false
		clone.CastShadow = false
		clone.Parent = ensureShardFolder()
		return clone
	end
	local firstPart = template:FindFirstChildWhichIsA("BasePart", true)
	if firstPart then
		local clone = firstPart:Clone()
		clone.Anchored = true
		clone.CanCollide = false
		clone.CanQuery = false
		clone.CanTouch = false
		clone.CastShadow = false
		clone.Parent = ensureShardFolder()
		return clone
	end
	return nil
end

local function resolveFractureTemplates(shardTemplate: Instance?): { Instance }
	if shardTemplate then
		if shardTemplate:IsA("Folder") then
			return shardTemplate:GetChildren()
		end
		return { shardTemplate }
	end
	local blenderAssets = ReplicatedStorage:FindFirstChild("BlenderAssets")
	local fractures = blenderAssets and blenderAssets:FindFirstChild("Fractures")
	if fractures then
		local children = fractures:GetChildren()
		if #children > 0 then
			return children
		end
	end
	return {}
end

local function ensureShardStepper()
	if shardStepper then return end
	shardStepper = RunService.Heartbeat:Connect(function(dt: number)
		local gravity = Vector3.new(0, -48, 0)
		local i = #activeShards
		while i >= 1 do
			local s = activeShards[i]
			s.age += dt
			if s.age >= s.lifetime or not s.part.Parent then
				releaseShard(s)
				activeShards[i] = activeShards[#activeShards]
				activeShards[#activeShards] = nil
			else
				s.velocity += gravity * dt
				local pos = s.part.Position + s.velocity * dt
				local rot = CFrame.Angles(s.rotVel.X * dt, s.rotVel.Y * dt, s.rotVel.Z * dt)
				s.part.CFrame = CFrame.new(pos) * (s.part.CFrame - s.part.CFrame.Position) * rot

				local t = s.age / s.lifetime
				if t > 0.55 then
					local fade = (t - 0.55) / 0.45
					s.part.Transparency = math.clamp(fade, 0, 1)
					s.part.Size = s.baseSize * math.max(0.15, 1 - fade * 0.65)
				end
			end
			i -= 1
		end
		if #activeShards == 0 and shardStepper then
			shardStepper:Disconnect()
			shardStepper = nil
		end
	end)
end

-- Client-side pooled debris shatter. Uses imported Blender fracture shards if
-- present in ReplicatedStorage/BlenderAssets/Fractures (or shardTemplate),
-- otherwise falls back to pooled angular wedge shards with outward velocity.
function Juice.spawnFractureBurst(originCFrame: CFrame, color: Color3?, shardTemplate: Instance?)
	local templates = resolveFractureTemplates(shardTemplate)
	local tint = color or Color3.fromRGB(255, 224, 150)
	local count = if isTouchMobile() then 8 else 12
	local origin = originCFrame.Position

	for i = 1, count do
		local part: BasePart? = nil
		local pooled = false
		if #templates > 0 then
			local picked = templates[((i - 1) % #templates) + 1]
			part = cloneTemplatePart(picked)
		end
		if not part then
			part = acquirePooledShard()
			pooled = true
		end

		local shard = part :: BasePart
		local scale = 0.65 + math.random() * 0.75
		local baseSize = if pooled
			then Vector3.new(0.38 * scale, 0.55 * scale, 0.85 * scale)
			else shard.Size
		shard.Size = baseSize
		shard.Color = tint
		shard.Transparency = 0

		local angle = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.45
		local speed = 14 + math.random() * 18
		local up = 12 + math.random() * 14
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local spawnOffset = dir * (0.4 + math.random() * 0.6) + Vector3.new(0, math.random() * 0.8, 0)
		shard.CFrame = CFrame.new(origin + spawnOffset)
			* CFrame.Angles(math.random() * math.pi * 2, math.random() * math.pi * 2, math.random() * math.pi * 2)

		table.insert(activeShards, {
			part = shard,
			velocity = dir * speed + Vector3.new(0, up, 0),
			rotVel = Vector3.new(
				(math.random() - 0.5) * 14,
				(math.random() - 0.5) * 14,
				(math.random() - 0.5) * 14
			),
			age = 0,
			lifetime = 0.55 + math.random() * 0.35,
			baseSize = baseSize,
			pooled = pooled,
		})
	end

	ensureShardStepper()
end

-- Emits a 4x4 flipbook particle burst using Juice.FLIPBOOK_ASSETS (fire, void,
-- frost) when configured, falling back cleanly to Roblox's sparkle texture.
function Juice.spawnFlipbookBurst(originCFrame: CFrame, kind: string?, color: Color3?)
	local key = string.lower(kind or "fire")
	local tex = Juice.FLIPBOOK_ASSETS[key]
	local hasFlipbook = type(tex) == "string" and #tex > 0

	local att = Instance.new("Attachment")
	att.Name = "DK_FlipbookBurst"
	att.WorldCFrame = originCFrame
	att.Parent = Workspace.Terrain

	local em = Instance.new("ParticleEmitter")
	em.Texture = if hasFlipbook then tex else "rbxasset://textures/particles/sparkles_main.dds"
	if hasFlipbook then
		em.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		em.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	end
	em.Color = ColorSequence.new(color or Color3.fromRGB(255, 190, 90), Color3.fromRGB(255, 255, 255))
	em.LightEmission = 1
	em.LightInfluence = 0
	em.Lifetime = NumberRange.new(0.45, 0.75)
	em.Speed = NumberRange.new(4, 14)
	em.SpreadAngle = Vector2.new(180, 180)
	em.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.8),
		NumberSequenceKeypoint.new(0.6, 2.8),
		NumberSequenceKeypoint.new(1, 0.4),
	})
	em.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	em.Rate = 0
	em.Parent = att
	em:Emit(if isTouchMobile() then 10 else 18)
	Debris:AddItem(att, 1.1)
end

return Juice
