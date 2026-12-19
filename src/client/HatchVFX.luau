--!strict
-- Egg-hatch cinematic (client only). The server decides when a hatch happens
-- and sends the hatchery position with the "hatched" event; this module plays
-- the timed sequence:
--
--   0.0-2.0s  egg rattles in place, intensity ramps every 0.25s
--   2.0-3.5s  lift 5 studs, faster spin, scale-up
--   3.5-4.5s  neon charge sphere + point light + fire/smoke particles
--   4.5s      shatter: egg gone, newborn dragon revealed with an orange
--             Highlight, energy pillars, shockwave rings, lightning beams,
--             1.5s camera shake, brief bloom/saturation boost
--   cleanup   every temporary part, light, particle, tween-driven effect and
--             connection is torn down; nothing outlives HATCH_GLOW_SECONDS
--
-- Particle textures are Roblox built-ins (rbxasset://...) so no asset upload
-- is required. Sounds are optional: Config.SOUNDS ids that are still empty
-- silently no-op.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Elements = require(Shared.Elements)
local Net = require(Shared.Net)
local Species = require(Shared.Species)
local Sfx = require(script.Parent.Sfx)
local Render = require(script.Parent.Render)
local Vfx = require(script.Parent.Vfx)

local VFX = Config.VFX

local FIRE_TEX = "rbxasset://textures/particles/fire_main.dds"
local SMOKE_TEX = "rbxasset://textures/particles/smoke_main.dds"

local FLAME = Color3.fromRGB(255, 150, 40)
local EMBER = Color3.fromRGB(255, 220, 120)

local HatchVFX = {}

type Run = {
	connName: string,
	t0: number,
	egg: BasePart,
	baseCFrame: CFrame,
	sphere: BasePart?,
	liftDone: boolean,
	chargeDone: boolean,
	shatterDone: boolean,
	done: boolean,
}

local active: Run? = nil

local function tempPart(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): BasePart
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
local function energyPillar(position: Vector3, angle: number)
	local p = position + Vector3.new(math.cos(angle) * 4.5, 1, math.sin(angle) * 4.5)
	local pillar = tempPart(
		Vector3.new(1.6, 1.6, 1.6),
		CFrame.new(p) * CFrame.Angles(0, 0, math.rad(90)),
		FLAME,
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

-- Temporary bloom + saturation boost, restored after HATCH_GLOW_SECONDS.
local function glowFlash()
	-- A second hatch inside the glow window must not stack a second bloom /
	-- colour-correction pair on Lighting; the old fade-out chains tolerate the
	-- early destroy because every step checks .Parent first.
	for _, old in Lighting:GetChildren() do
		if old.Name == "DK_HatchBloom" or old.Name == "DK_HatchColor" then old:Destroy() end
	end
	local bloom = Instance.new("BloomEffect")
	bloom.Name = "DK_HatchBloom"
	bloom.Intensity = 0
	bloom.Size = 36
	bloom.Threshold = 1
	bloom.Parent = Lighting
	TweenService:Create(bloom, TweenInfo.new(0.25), { Intensity = 1.1 }):Play()

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "DK_HatchColor"
	cc.Saturation = 0
	cc.Parent = Lighting
	TweenService:Create(cc, TweenInfo.new(0.25), { Saturation = 0.55 }):Play()

	task.delay(VFX.HATCH_GLOW_SECONDS, function()
		if bloom.Parent then
			TweenService:Create(bloom, TweenInfo.new(0.8), { Intensity = 0 }):Play()
		end
		if cc.Parent then
			TweenService:Create(cc, TweenInfo.new(0.8), { Saturation = 0 }):Play()
		end
		task.delay(0.9, function()
			bloom:Destroy()
			cc:Destroy()
		end)
	end)
end

-- Spawn the newborn dragon at the burst point: a temporary procedural rig
-- (the same rigs Render builds for guardians/display) highlighted in orange,
-- removed after HATCH_REVEAL_SECONDS.
local function revealDragon(position: Vector3, speciesId: string)
	local root = Instance.new("Part")
	root.Name = "HatchRevealRoot"
	root.Size = Vector3.new(1, 1, 1)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CFrame = CFrame.new(position + Vector3.new(0, 3, 0))
	root.Parent = workspace

	local rig = Render.buildRig(root, speciesId, 1.2, false)
	if not rig then
		root:Destroy()
		return
	end

	local hl = Instance.new("Highlight")
	hl.FillColor = FLAME
	hl.OutlineColor = Color3.new(1, 1, 1)
	hl.FillTransparency = 0.35
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = rig.model

	task.delay(VFX.HATCH_REVEAL_SECONDS, function()
		if hl.Parent then
			TweenService:Create(
				hl,
				TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ FillTransparency = 1, OutlineTransparency = 1 }
			):Play()
		end
		task.delay(1.1, function()
			Render.remove(root)
			if root.Parent then root:Destroy() end
		end)
	end)
end

-- Full teardown: disconnect the driver and destroy anything still alive.
local function finish(run: Run)
	run.done = true
	RunService:UnbindFromRenderStep(run.connName)
	if run.egg and run.egg.Parent then run.egg:Destroy() end
	if run.sphere and run.sphere.Parent then run.sphere:Destroy() end
	if active == run then active = nil end
end

-- Start the cinematic at the hatchery position for the given species.
function HatchVFX.play(position: Vector3, speciesId: string)
	if active then finish(active) end

	local sp = Species.ById[speciesId]
	local shellColor = sp and sp.colors.primary or Color3.fromRGB(90, 210, 190)
	local el = sp and Elements.ById[sp.element]
	local energy = el and el.primary or FLAME
	local energy2 = el and el.secondary or EMBER

	local baseCF = CFrame.new(position + Vector3.new(0, 2, 0))
	local egg = tempPart(Vector3.new(4, 4.6, 4), baseCF, shellColor, Enum.Material.Granite)
	egg.Shape = Enum.PartType.Ball
	egg.Name = "DK_HatchEgg"
	egg.Parent = workspace

	local eggHL = Instance.new("Highlight")
	eggHL.FillColor = shellColor
	eggHL.OutlineColor = Color3.new(1, 1, 1)
	eggHL.FillTransparency = 0.55
	eggHL.Parent = egg

	local run: Run = {
		connName = "DK_HatchVFX_" .. tostring(math.floor(os.clock() * 1000)),
		t0 = os.clock(),
		egg = egg,
		baseCFrame = baseCF,
		liftDone = false,
		chargeDone = false,
		shatterDone = false,
		done = false,
	}

	Sfx.play("wobble", 0.35)
	active = run

	RunService:BindToRenderStep(run.connName, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		if run.done then return end
		local t = os.clock() - run.t0

		if t < VFX.HATCH_SHAKE_SECONDS then
			-- Phase 1: rattle. A new step every 0.25s raises the intensity.
			local step = math.floor(t / 0.25)
			local intensity = 0.04 + step * 0.05
			egg.CFrame = run.baseCFrame
				* CFrame.new(
					math.sin(t * 41) * intensity,
					math.abs(math.cos(t * 33)) * intensity * 0.6,
					math.cos(t * 27) * intensity
				)
				* CFrame.Angles(math.sin(t * 37) * intensity * 0.5, math.sin(t * 23) * intensity * 0.6, 0)

		elseif t < VFX.HATCH_SHAKE_SECONDS + VFX.HATCH_LIFT_SECONDS then
			-- Phase 2: lift, spin faster, scale up.
			local lt = t - VFX.HATCH_SHAKE_SECONDS
			local p = lt / VFX.HATCH_LIFT_SECONDS
			if not run.liftDone then
				run.liftDone = true
				TweenService:Create(
					egg,
					TweenInfo.new(VFX.HATCH_LIFT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Size = Vector3.new(5.2, 6, 5.2) }
				):Play()
			end
			local lift = (1 - (1 - p) * (1 - p)) * VFX.HATCH_LIFT_STUDS
			local spin = lt * (6 + p * 14)
			egg.CFrame = CFrame.new(run.baseCFrame.Position + Vector3.new(0, lift, 0))
				* CFrame.Angles(math.sin(lt * 3) * 0.12, spin, math.sin(lt * 2.2) * 0.1)

		elseif t < VFX.HATCH_SHAKE_SECONDS + VFX.HATCH_LIFT_SECONDS + VFX.HATCH_CHARGE_SECONDS then
			-- Phase 3: charge-up flash with fire and smoke.
			local ct = t - VFX.HATCH_SHAKE_SECONDS - VFX.HATCH_LIFT_SECONDS
			local p = ct / VFX.HATCH_CHARGE_SECONDS
			if not run.chargeDone then
				run.chargeDone = true
				local sphere = tempPart(
					Vector3.new(1, 1, 1),
					egg.CFrame,
					Color3.new(1, 1, 1),
					Enum.Material.Neon
				)
				sphere.Transparency = 0
				sphere.Shape = Enum.PartType.Ball
				sphere.Parent = workspace
				run.sphere = sphere

				local light = Instance.new("PointLight")
				light.Color = EMBER
				light.Brightness = 0
				light.Range = 26
				light.Parent = sphere
				TweenService:Create(sphere, TweenInfo.new(VFX.HATCH_CHARGE_SECONDS), {
					Size = Vector3.new(VFX.HATCH_FLASH_STUDS, VFX.HATCH_FLASH_STUDS, VFX.HATCH_FLASH_STUDS),
					Transparency = 1,
				}):Play()
				TweenService:Create(light, TweenInfo.new(0.5), { Brightness = 14 }):Play()
				task.delay(0.5, function()
					if light.Parent then
						TweenService:Create(light, TweenInfo.new(0.5), { Brightness = 0 }):Play()
					end
					task.delay(0.6, function()
						if light.Parent then light:Destroy() end
					end)
				end)

				-- Swirling elemental arcs gather into the egg while it charges.
				for i = 0, 1 do
					Vfx.slash(egg.CFrame.Position, Vector3.new(0, 0, i == 0 and -1 or 1), i == 0 and energy or energy2, {
						radius = 7.5 - i * 1.5,
						width = 1.8,
						span = math.rad(150),
						roll = i * math.pi,
						sweep = 3.4,
						drift = 0,
						duration = VFX.HATCH_CHARGE_SECONDS,
					})
				end

				-- Fire + smoke emitters at the egg (built-in textures).
				local emitterAnchor = tempPart(Vector3.new(1, 1, 1), egg.CFrame, FLAME, Enum.Material.Neon)
				emitterAnchor.Transparency = 1
				emitterAnchor.Parent = workspace
				local fire = Instance.new("ParticleEmitter")
				fire.Texture = FIRE_TEX
				fire.Color = ColorSequence.new(FLAME, EMBER)
				fire.LightEmission = 0.8
				fire.Rate = 90
				fire.Lifetime = NumberRange.new(0.5, 0.9)
				fire.Speed = NumberRange.new(5, 9)
				fire.SpreadAngle = Vector2.new(25, 25)
				fire.Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1.6),
					NumberSequenceKeypoint.new(1, 0.2),
				})
				fire.Parent = emitterAnchor
				local smoke = Instance.new("ParticleEmitter")
				smoke.Texture = SMOKE_TEX
				smoke.Color = ColorSequence.new(Color3.fromRGB(120, 120, 130))
				smoke.Rate = 40
				smoke.Lifetime = NumberRange.new(0.8, 1.4)
				smoke.Speed = NumberRange.new(3, 6)
				smoke.SpreadAngle = Vector2.new(40, 40)
				smoke.Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 2.2),
					NumberSequenceKeypoint.new(1, 4.5),
				})
				smoke.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.4),
					NumberSequenceKeypoint.new(1, 1),
				})
				smoke.Parent = emitterAnchor
				Debris:AddItem(emitterAnchor, 2.5)
			end
			-- Keep the flash centred on the floating egg.
			if run.sphere and run.sphere.Parent then
				run.sphere.CFrame = egg.CFrame
			end

		elseif not run.shatterDone then
			-- Phase 4: shatter + reveal (one-shot).
			run.shatterDone = true
			egg:Destroy()
			if run.sphere and run.sphere.Parent then run.sphere:Destroy() end
			Sfx.play("shatter", 0.6)

			local pos = run.baseCFrame.Position
			-- Anime-style shatter: elemental pillar, crossing slashes, core
			-- flash, crystal shards, stacked shockwave rings and lightning.
			Vfx.pillar(pos, energy, 62, 5.6, 1.0)
			Vfx.coreFlash(pos + Vector3.new(0, 4, 0), energy, 10, 0.42)
			Vfx.slash(pos + Vector3.new(0, 4, 0), Vector3.new(0, 0, -1), energy, {
				radius = 14,
				width = 5.5,
				span = math.rad(200),
				sweep = 2.4,
				duration = 0.5,
			})
			Vfx.slash(pos + Vector3.new(0, 4, 0), Vector3.new(0, 0, 1), Color3.new(1, 1, 1), {
				radius = 11,
				width = 4.6,
				span = math.rad(165),
				roll = 0.8,
				sweep = -2.2,
				duration = 0.5,
			})
			Vfx.shards(pos + Vector3.new(0, 3, 0), energy, 16)
			Vfx.burst(pos + Vector3.new(0, 4, 0), energy, { count = 64, speedMin = 12, speedMax = 38, size = 1.3 })
			Vfx.burst(pos + Vector3.new(0, 1, 0), Color3.fromRGB(210, 195, 175), {
				count = 18,
				texture = SMOKE_TEX,
				size = 3.4,
				lifetime = 0.9,
				emission = 0,
				speedMin = 8,
				speedMax = 18,
			})

			revealDragon(pos, speciesId)

			for i = 1, VFX.HATCH_PILLARS do
				energyPillar(pos, (i - 1) / VFX.HATCH_PILLARS * math.pi * 2)
			end
			for i = 1, VFX.HATCH_RINGS do
				Vfx.ring(pos + Vector3.new(0, 1 + (i - 1) * 0.5, 0), energy2, 8 + i * 2, {
					duration = 1.0,
					grow = 5,
				})
			end
			for _ = 1, VFX.HATCH_BEAMS do
				Vfx.lightning(pos, energy)
			end
			glowFlash()
			-- Screen effects are local-only: flash, speed lines and a camera
			-- shake across the shatter window.
			Vfx.flash(energy:Lerp(Color3.new(1, 1, 1), 0.6), 0.3, 0.45)
			if Vfx.near(pos, 260) then Vfx.speedLines(energy, 0.8) end
			Vfx.shake(VFX.HATCH_CAMERA_SHAKE * 0.55, VFX.HATCH_CAMERA_SHAKE)
			-- Keep the driver alive briefly, then tear down the egg driver.
			task.delay(0.4, function()
				finish(run)
			end)
		end
	end)
end

-- Feed network events in (wired from init.client.luau).
function HatchVFX.onEvent(kind: string, payload: any)
	if kind == Net.EV.DRAGON and payload and payload.action == "hatched" then
		if typeof(payload.position) == "Vector3" and payload.dragon then
			HatchVFX.play(payload.position, payload.dragon.speciesId)
		end
	end
end

return HatchVFX
