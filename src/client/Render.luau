--!strict
-- Client-side procedural dragon rigs. The server only owns invisible root
-- markers; every visible dragon is assembled here from original part geometry
-- driven by the species registry, so the same data produces 300 distinct
-- silhouettes without uploaded meshes.
--
-- Everything is animated here from the root marker's real motion:
--   * velocity -> flight energy -> wing beat rate/amplitude, hover bob, stride
--   * forward dash -> body stretch, swept wings, streaming tail (Colosseum lunge)
--   * yaw rate -> bank into turns; vertical speed -> pitch
--   * linked chains: shoulder -> wrist -> feather tips on each wing, and three
--     hinged tail segments + tail tip, with phase lag so motion travels down
--     the limb instead of swinging as one rigid piece.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Rarities = require(Shared.Rarities)
local Species = require(Shared.Species)
local Models = require(Shared.Models)
local Vfx = require(script.Parent.Vfx)

local GOLD = Color3.fromRGB(255, 214, 120)
local WHITE_GOLD = Color3.fromRGB(255, 244, 214)
local SPARKLE_TEX = "rbxasset://textures/particles/sparkles_main.dds"

-- A soft star-sparkle emitter parented to a rig part. It moves with the part,
-- so no per-frame bookkeeping is needed.
local function attachSpark(parent: BasePart, color: Color3, rate: number, size: number)
	local att = Instance.new("Attachment")
	att.Position = Vector3.zero
	att.Parent = parent
	local em = Instance.new("ParticleEmitter")
	em.Name = "DK_CelestialSpark"
	em.Texture = SPARKLE_TEX
	em.Color = ColorSequence.new(color, color:Lerp(WHITE_GOLD, 0.6))
	em.LightEmission = 1
	em.LightInfluence = 0
	em.Rate = rate
	em.Lifetime = NumberRange.new(0.5, 1.1)
	em.Speed = NumberRange.new(0.4, 1.6)
	em.SpreadAngle = Vector2.new(180, 180)
	em.Acceleration = Vector3.new(0, 0.8, 0)
	em.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(0.5, size * 0.6),
		NumberSequenceKeypoint.new(1, 0),
	})
	em.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	em.ZOffset = 1
	em.Parent = att
	return em
end

local Render = {}

type Plan = {
	torso: number,
	neck: number,
	wing: number,
	tail: number,
	legs: number,
	head: number,
	extras: { string },
}

type MeshRig = {
	setName: string,
	scale: number,
	spec: Models.DragonSpec,
	body: MeshPart,
	head: MeshPart,
	wingL: MeshPart?,
	wingR: MeshPart?,
	tail: MeshPart,
}

type Rig = {
	root: BasePart,
	model: Model,
	speciesId: string,
	scale: number,
	plan: Plan,
	parts: { [string]: BasePart },
	mesh: MeshRig?,
	wings: { BasePart },
	tail: { BasePart },
	legs: { BasePart },
	heads: { BasePart },
	phase: number,
	pursuing: boolean,
	lastPos: Vector3,
	velocity: Vector3,
	baseEnergy: number,
	energy: number,
	flapPhase: number,
	bank: number,
	pitch: number,
	squash: number,
	yawRate: number,
	lastFwd: Vector3,
	displaySlot: number?,
	lastGuardianState: string?,
	zzzEmitter: ParticleEmitter?,
	alertHighlight: Highlight?,
	alertUntil: number,
	lodAccum: number?,
	lodCulled: boolean?,
}

Render.rigs = {} :: { [BasePart]: Rig }
Render.connection = nil

local function part(parent: Instance, name: string, size: Vector3, color: Color3, material: Enum.Material?, shape: Enum.PartType?): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

-- Body plans adjust proportions and extra anatomy.
local PLAN: { [string]: Plan } = {
	drake = { torso = 1.0, neck = 0.8, wing = 0.7, tail = 1.0, legs = 4, head = 1.0, extras = {} },
	wyvern = { torso = 0.85, neck = 1.1, wing = 1.35, tail = 1.2, legs = 2, head = 0.9, extras = { "tailblade" } },
	serpent = { torso = 0.6, neck = 1.6, wing = 0.4, tail = 1.6, legs = 0, head = 0.9, extras = { "hood" } },
	leviathan = { torso = 0.9, neck = 1.2, wing = 0.5, tail = 1.5, legs = 0, head = 1.0, extras = { "fins" } },
	gryphon = { torso = 0.9, neck = 0.9, wing = 1.2, tail = 0.8, legs = 4, head = 0.8, extras = { "beak" } },
	stag = { torso = 0.9, neck = 1.0, wing = 0.6, tail = 0.8, legs = 4, head = 0.8, extras = { "antlers" } },
	tortoise = { torso = 1.2, neck = 0.7, wing = 0.3, tail = 0.6, legs = 4, head = 0.8, extras = { "shell" } },
	beetle = { torso = 0.9, neck = 0.6, wing = 0.8, tail = 0.7, legs = 6, head = 0.7, extras = { "carapace" } },
	wolf = { torso = 1.0, neck = 0.9, wing = 0.5, tail = 1.0, legs = 4, head = 0.9, extras = { "mane" } },
	hydra = { torso = 1.0, neck = 1.3, wing = 0.8, tail = 1.1, legs = 4, head = 0.8, extras = { "multihead" } },
	golem = { torso = 1.1, neck = 0.5, wing = 0.4, tail = 0.7, legs = 4, head = 0.9, extras = { "floating" } },
	angel = { torso = 0.9, neck = 1.0, wing = 1.5, tail = 0.8, legs = 2, head = 0.9, extras = { "halo" } },
}

local function hasExtra(plan: Plan, name: string): boolean
	return table.find(plan.extras, name) ~= nil
end

local function put(rig: Rig, key: string, target: CFrame)
	local p = rig.parts[key]
	if p then p.CFrame = target end
end

-- Body plans that use the sculpted Studio-generated dragon meshes. The mesh is
-- split into body / head / wings / tail, so it animates with the same wing-beat
-- clock, tail wave and head look as the procedural rigs.
local MESH_BODIES: { [string]: boolean } = {
	drake = true,
	wyvern = true,
	gryphon = true,
	serpent = true,
	leviathan = true,
	hydra = true,
	golem = true,
	wolf = true,
	tortoise = true,
	stag = true,
	beetle = true,
	angel = true,
}

local poseRig: (Rig, number, number) -> ()

local BLENDER_POOL = { "Mossmaw", "Pyraxis", "Cinderpeak", "Nyxara", "Astraea", "Verdanthea", "Aetherion" }

local function pickBlenderDragon(sp: any, setName: string): string
	local ident = string.lower(
		tostring(sp.id or "") .. " " .. tostring(sp.name or "") .. " " .. tostring(sp.family or "")
	)
	if ident:find("moss", 1, true) or ident:find("fern", 1, true) or ident:find("grove", 1, true) or ident:find("antler", 1, true) then
		return "Mossmaw"
	elseif ident:find("verdant", 1, true) or ident:find("leaf", 1, true) or ident:find("flora", 1, true) or ident:find("bloom", 1, true) or ident:find("briar", 1, true) then
		return "Verdanthea"
	elseif ident:find("pyrax", 1, true) or ident:find("ember", 1, true) or ident:find("flame", 1, true) or ident:find("blaze", 1, true) or ident:find("inferno", 1, true) or ident:find("volcan", 1, true) or ident:find("scorch", 1, true) then
		return "Pyraxis"
	elseif ident:find("cinder", 1, true) or ident:find("magma", 1, true) or ident:find("obsidian", 1, true) or ident:find("geode", 1, true) or ident:find("stone", 1, true) or ident:find("iron", 1, true) or ident:find("crag", 1, true) then
		return "Cinderpeak"
	elseif ident:find("nyx", 1, true) or ident:find("shadow", 1, true) or ident:find("void", 1, true) or ident:find("abyss", 1, true) or ident:find("lunar", 1, true) or ident:find("frost", 1, true) or ident:find("tide", 1, true) or ident:find("glacier", 1, true) then
		return "Nyxara"
	elseif ident:find("aether", 1, true) or ident:find("aurel", 1, true) or ident:find("regal", 1, true) or ident:find("eclips", 1, true) then
		return "Aetherion"
	elseif ident:find("astra", 1, true) or ident:find("celest", 1, true) or ident:find("star", 1, true) or ident:find("solar", 1, true) or ident:find("prism", 1, true) or ident:find("crystal", 1, true) or ident:find("divine", 1, true) then
		return "Astraea"
	end
	local meta = string.lower(tostring(sp.body or "") .. " " .. tostring(sp.element or ""))
	if meta:find("stag", 1, true) then return "Mossmaw" end
	if meta:find("beetle", 1, true) or meta:find("fire", 1, true) or meta:find("flame", 1, true) or meta:find("volcan", 1, true) then return "Pyraxis" end
	if meta:find("golem", 1, true) or meta:find("wolf", 1, true) or meta:find("tortoise", 1, true) or meta:find("earth", 1, true) or meta:find("stone", 1, true) then return "Cinderpeak" end
	if meta:find("serpent", 1, true) or meta:find("leviathan", 1, true) or meta:find("hydra", 1, true) or meta:find("shadow", 1, true) or meta:find("void", 1, true) or meta:find("water", 1, true) or meta:find("ice", 1, true) then return "Nyxara" end
	if meta:find("angel", 1, true) or meta:find("light", 1, true) or meta:find("celest", 1, true) or meta:find("cosmic", 1, true) or meta:find("storm", 1, true) or meta:find("wind", 1, true) then return "Astraea" end
	if meta:find("verdant", 1, true) or meta:find("nature", 1, true) then return "Verdanthea" end
	local mapped = Models.BLENDER_KEY_MAP[setName]
	if mapped and Models.resolveBlender(mapped) then
		return mapped
	end
	local idx = tonumber(sp.globalIndex) or 1
	return BLENDER_POOL[((idx - 1) % #BLENDER_POOL) + 1]
end

local function buildMeshRig(rig: Rig, model: Model, sp: any, tier: number, s: number, celColor: Color3): boolean
	local setName = "dragon_e"
	if sp.body == "serpent" or sp.body == "leviathan" or sp.body == "hydra" then
		setName = "dragon_serpent"
	elseif sp.body == "golem" or sp.body == "wolf" or sp.body == "tortoise" then
		setName = "dragon_golem"
	elseif sp.body == "stag" then
		setName = "dragon_stag"
	elseif sp.body == "beetle" then
		setName = "dragon_beetle"
	elseif sp.body == "angel" then
		setName = "dragon_angel"
	elseif tier >= 5 or (sp.globalIndex % 4 == 0) then
		setName = "dragon_c"
	end
	local spec = Models.DRAGONS[setName]
	if not spec then return false end
	local ms = spec.scale * s
	local tint = Models.tintFor(sp.colors.primary, 0.42)
	local blenderName = pickBlenderDragon(sp, setName)
	local bCopy = Models.cloneBlender(blenderName, nil)
	if bCopy then
		Models.applyDragonColors(bCopy, sp.colors)
		local bModel: Model
		if bCopy:IsA("Model") then
			bModel = bCopy
		else
			bModel = Instance.new("Model")
			bCopy.Parent = bModel
		end
		bModel.Name = "Blender_" .. blenderName
		local _, bboxSize = bModel:GetBoundingBox()
		local targetH = 6.5 * s
		if bboxSize.Y > 0.001 then
			bModel:ScaleTo(math.max(0.01, targetH / bboxSize.Y))
		end
		local curPivot = bModel:GetPivot()
		local bboxCF, scaledSize = bModel:GetBoundingBox()
		local bottomOffset = curPivot.Position.Y - (bboxCF.Position.Y - scaledSize.Y * 0.5)
		local mainPart = bModel.PrimaryPart or bModel:FindFirstChildWhichIsA("BasePart", true)
		if mainPart then
			bModel.Parent = model
			-- Cache local offsets of Blender sub-parts so wings, tail, head, and legs
			-- animate smoothly instead of moving as a stiff statue.
			local basePivot = bModel:GetPivot()
			local animParts = {
				wingL = {} :: { { p: BasePart, rel: CFrame } },
				wingR = {} :: { { p: BasePart, rel: CFrame } },
				tail = {} :: { { p: BasePart, rel: CFrame } },
				head = {} :: { { p: BasePart, rel: CFrame } },
				legL = {} :: { { p: BasePart, rel: CFrame } },
				legR = {} :: { { p: BasePart, rel: CFrame } },
			}
			for _, d in bModel:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					local nl = string.lower(d.Name)
					local rel = basePivot:ToObjectSpace(d.CFrame)
					if string.find(nl, "wing") then
						if string.find(nl, "_l") or string.find(nl, "left") or rel.Position.X < -0.15 then
							table.insert(animParts.wingL, { p = d, rel = rel })
						else
							table.insert(animParts.wingR, { p = d, rel = rel })
						end
					elseif string.find(nl, "tail") then
						table.insert(animParts.tail, { p = d, rel = rel })
					elseif string.find(nl, "head") or string.find(nl, "jaw") or string.find(nl, "horn") or string.find(nl, "crest") or string.find(nl, "eye") or string.find(nl, "neck") then
						table.insert(animParts.head, { p = d, rel = rel })
					elseif string.find(nl, "leg") or string.find(nl, "paw") or string.find(nl, "claw") or string.find(nl, "foot") then
						if string.find(nl, "_l") or string.find(nl, "left") or rel.Position.X < 0 then
							table.insert(animParts.legL, { p = d, rel = rel })
						else
							table.insert(animParts.legR, { p = d, rel = rel })
						end
					end
				end
			end
			rig.mesh = ({
				setName = setName,
				scale = ms,
				spec = spec,
				body = mainPart,
				head = mainPart,
				tail = mainPart,
				blender = bModel,
				bottomOffset = bottomOffset,
				height = scaledSize.Y,
				animParts = animParts,
			} :: any)
			local corePart = part(model, "core", Vector3.new(0.4, 0.4, 0.4) * s, sp.colors.accent, Enum.Material.Neon, Enum.PartType.Ball)
			corePart.Transparency = 1
			rig.parts.core = corePart
			attachSpark(mainPart, celColor, 1.4 + tier * 0.7, 0.75 + tier * 0.07)
			-- Wing-tip star glints for Rare+ Blender dragons so they shimmer in flight.
			if tier >= 3 then
				for side = -1, 1, 2 do
					local wAtt = Instance.new("Attachment")
					wAtt.Name = side < 0 and "DK_WingSparkL" or "DK_WingSparkR"
					wAtt.Position = Vector3.new(side * scaledSize.X * 0.42, scaledSize.Y * 0.15, 0)
					wAtt.Parent = mainPart
					local wEm = Instance.new("ParticleEmitter")
					wEm.Name = "DK_WingGlint"
					wEm.Texture = SPARKLE_TEX
					wEm.Color = ColorSequence.new(WHITE_GOLD, sp.colors.accent)
					wEm.LightEmission = 1
					wEm.LightInfluence = 0
					wEm.Rate = 1.2 + tier * 0.35
					wEm.Lifetime = NumberRange.new(0.45, 0.95)
					wEm.Speed = NumberRange.new(0.3, 1.2)
					wEm.SpreadAngle = Vector2.new(180, 180)
					wEm.Size = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.65 + tier * 0.04),
						NumberSequenceKeypoint.new(1, 0),
					})
					wEm.Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.18),
						NumberSequenceKeypoint.new(1, 1),
					})
					wEm.ZOffset = 1
					wEm.Parent = wAtt
				end
			end
			-- Flowing gold/accent tail wisp trail on Blender dragon rigs.
			local tipZ = scaledSize.Z * 0.42
			local a0 = Instance.new("Attachment")
			a0.Position = Vector3.new(0, 0, tipZ)
			a0.Parent = mainPart
			local a1 = Instance.new("Attachment")
			a1.Position = Vector3.new(0, 0, tipZ + 0.9 * s)
			a1.Parent = mainPart
			local tr = Instance.new("Trail")
			tr.Name = "DK_TailWisp"
			tr.Attachment0 = a0
			tr.Attachment1 = a1
			tr.Color = ColorSequence.new(GOLD, sp.colors.accent)
			tr.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.22),
				NumberSequenceKeypoint.new(1, 1),
			})
			tr.Lifetime = 0.34
			tr.MinLength = 0
			tr.WidthScale = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(1, 0.1),
			})
			tr.Parent = mainPart
			if tier >= 5 then
				local light = Instance.new("PointLight")
				light.Name = "DK_CelestialLight"
				light.Color = GOLD
				light.Brightness = 0.45 + tier * 0.16
				light.Range = 7 + tier
				light.Shadows = false
				light.Parent = mainPart
			end
			return true
		end
		bModel:Destroy()
	end
	local body = Models.create(spec.body.key)
	local head = Models.create(spec.head.key)
	local tail = Models.create(spec.tail.key)
	local wingL = spec.wingL and Models.create(spec.wingL.key) or nil
	local wingR = spec.wingR and Models.create(spec.wingR.key) or nil
	if not body or not head or not tail then
		if body then body:Destroy() end
		if head then head:Destroy() end
		if tail then tail:Destroy() end
		if wingL then wingL:Destroy() end
		if wingR then wingR:Destroy() end
		return false
	end
	local function setup(p: MeshPart, partSpec: Models.DragonPartSpec, name: string)
		p.Name = name
		p.Size = partSpec.size * ms
		p.Color = tint
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = model
	end
	setup(body, spec.body, "meshBody")
	setup(head, spec.head, "meshHead")
	setup(tail, spec.tail, "meshTail")
	if wingL and spec.wingL then setup(wingL, spec.wingL, "meshWingL") end
	if wingR and spec.wingR then setup(wingR, spec.wingR, "meshWingR") end
	rig.mesh = {
		setName = setName,
		scale = ms,
		spec = spec,
		body = body,
		head = head,
		wingL = wingL,
		wingR = wingR,
		tail = tail,
	}
	-- Celestial trim rides on the sculpted parts: sparks on chest, tail and
	-- wing tips, a warm gold core on the chest and a light for high rarities.
	rig.parts.core = part(model, "core", Vector3.new(0.55, 0.55, 0.55) * s, sp.colors.accent, Enum.Material.Neon, Enum.PartType.Ball)
	attachSpark(body, celColor, 1 + tier * 0.6, 0.7 + tier * 0.06)
	attachSpark(tail, celColor, 0.8 + tier * 0.4, 0.55 + tier * 0.05)
	if tier >= 3 then
		if wingL then attachSpark(wingL, WHITE_GOLD, 1 + tier * 0.3, 0.6) end
		if wingR then attachSpark(wingR, WHITE_GOLD, 1 + tier * 0.3, 0.6) end
	end
	if tier >= 4 then
		attachSpark(head, GOLD, 0.8 + tier * 0.25, 0.5)
	end
	if tier >= 5 then
		local light = Instance.new("PointLight")
		light.Name = "DK_CelestialLight"
		light.Color = GOLD
		light.Brightness = 0.45 + tier * 0.16
		light.Range = 7 + tier
		light.Shadows = false
		light.Parent = body
	end
	-- Gold energy wisp trail from the tail tip.
	local tipZ = spec.tail.size.Z * 0.42 * ms
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0, tipZ)
	a0.Parent = tail
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, 0, tipZ + 0.9 * s)
	a1.Parent = tail
	local tr = Instance.new("Trail")
	tr.Name = "DK_TailWisp"
	tr.Attachment0 = a0
	tr.Attachment1 = a1
	tr.Color = ColorSequence.new(GOLD, sp.colors.accent)
	tr.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	tr.Lifetime = 0.3
	tr.MinLength = 0
	tr.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	tr.Parent = tail
	return true
end

local function poseMeshRig(rig: Rig, cf: CFrame, pitch: number, bank: number, t: number, fp: number, e: number, squash: number, bob: number, s: number, gState: string?)
	local m = rig.mesh
	if not m then return end
	local ms = m.scale
	local spec = m.spec
	local isSleep = gState == "sleep"
	local isWake = gState == "wake"
	local yDrop = isSleep and (-1.15 * s) or (isWake and (0.45 * s) or 0)
	local meshBase = cf * CFrame.Angles(pitch + (isSleep and -0.14 or 0), 0, bank * 0.85) * CFrame.new(0, 0.25 * s + bob + yDrop, 0)
	local bModel = (m :: any).blender
	if bModel then
		local breathe = math.sin(t * (isSleep and 0.9 or 1.6) + rig.phase)
		local strideFreq = 3.2 + e * 5.2
		local strideBob = isSleep and 0 or (math.abs(math.sin(t * strideFreq + rig.phase)) * (0.14 + 0.42 * e) * s)
		local sway = math.sin(t * (isSleep and 0.6 or (2.0 + e * 2.8)) + rig.phase) * (isSleep and 0.02 or (0.04 + 0.06 * e))
		local flapPitch = isSleep and 0 or (math.sin(fp) * (0.06 + 0.09 * e) - e * 0.08)
		local roll = breathe * (isSleep and 0.03 or 0.04) + bank * 0.55
		local targetPivot = meshBase * CFrame.new(0, ((m :: any).bottomOffset or 0) + strideBob, 0) * CFrame.Angles(flapPitch, sway, roll)
		if bModel and bModel.Parent then
			bModel:PivotTo(targetPivot)
			local ap = (m :: any).animParts
			if ap then
				local bh = (m :: any).height or (6.5 * s)
				local wingFlap = isSleep and -0.25 or (math.sin(fp) * (0.28 + 0.52 * e))
				local wingSweep = isSleep and 0.2 or (0.08 + 0.18 * e * (0.5 + 0.5 * math.sin(fp - 0.35)))
				local shL = CFrame.new(-bh * 0.16, bh * 0.42, 0)
				local shR = CFrame.new(bh * 0.16, bh * 0.42, 0)
				for _, item in ap.wingL do
					if item.p.Parent then
						item.p.CFrame = targetPivot * shL * CFrame.Angles(0, wingSweep, -wingFlap) * shL:Inverse() * item.rel
					end
				end
				for _, item in ap.wingR do
					if item.p.Parent then
						item.p.CFrame = targetPivot * shR * CFrame.Angles(0, -wingSweep, wingFlap) * shR:Inverse() * item.rel
					end
				end
				local tailWag = math.sin(t * (2.2 + e * 3.8) + rig.phase) * (isSleep and 0.04 or (0.18 + 0.22 * e)) + bank * 0.35
				local tailBase = CFrame.new(0, bh * 0.32, bh * 0.35)
				for _, item in ap.tail do
					if item.p.Parent then
						item.p.CFrame = targetPivot * tailBase * CFrame.Angles(breathe * 0.06, tailWag, 0) * tailBase:Inverse() * item.rel
					end
				end
				local headNod = isSleep and -0.22 or (math.sin(fp - 0.6) * 0.07 * (0.4 + e) + breathe * 0.05)
				local headYaw = isSleep and 0 or (math.sin(t * 1.1 + rig.phase) * 0.12 * (1 - 0.5 * e) + bank * 0.35)
				local neckBase = CFrame.new(0, bh * 0.48, -bh * 0.28)
				for _, item in ap.head do
					if item.p.Parent then
						item.p.CFrame = targetPivot * neckBase * CFrame.Angles(headNod, headYaw, -bank * 0.2) * neckBase:Inverse() * item.rel
					end
				end
				if e > 0.08 and not isSleep then
					local stride = math.sin(t * strideFreq + rig.phase) * (0.32 * e)
					local hipL = CFrame.new(-bh * 0.14, bh * 0.28, 0)
					local hipR = CFrame.new(bh * 0.14, bh * 0.28, 0)
					for _, item in ap.legL do
						if item.p.Parent then
							item.p.CFrame = targetPivot * hipL * CFrame.Angles(stride, 0, 0) * hipL:Inverse() * item.rel
						end
					end
					for _, item in ap.legR do
						if item.p.Parent then
							item.p.CFrame = targetPivot * hipR * CFrame.Angles(-stride, 0, 0) * hipR:Inverse() * item.rel
						end
					end
				end
			end
		end
		local bh = (m :: any).height or (6.5 * s)
		put(rig, "core", meshBase * CFrame.new(0, bh * 0.45, -bh * 0.22))
		return
	end
	local function around(pivotLocal: Vector3, rot: CFrame, offset: Vector3): CFrame
		local p = pivotLocal * ms
		return meshBase * CFrame.new(p) * rot * CFrame.new(offset * ms - p)
	end
	local breathe = math.sin(t * (isSleep and 0.9 or 1.35) + rig.phase)
	m.body.CFrame = meshBase * CFrame.new(spec.body.offset * ms) * CFrame.Angles(0, 0, breathe * (isSleep and 0.035 or 0.02))
	local idle = 1 - 0.55 * e
	local nod = isSleep and (-0.28 + breathe * 0.04) or (isWake and 0.26 or (math.sin(fp - 0.7) * 0.05 * (0.35 + e) + math.sin(t * 2.1 + rig.phase) * 0.03))
	local lookYaw = isSleep and (math.sin(t * 0.4 + rig.phase) * 0.04) or (math.sin(t * 0.85 + rig.phase * 1.7) * 0.14 * idle + bank * 0.3)
	m.head.CFrame = around(spec.headPivot, CFrame.Angles(nod * 0.8 + pitch * 0.25, lookYaw, -bank * 0.22), spec.head.offset)
	local up = math.sin(fp)
	local upStroke = 0.5 + 0.5 * math.sin(fp - 0.35)
	local flapAmp = isSleep and 0.03 or (isWake and 0.62 or (0.16 + e * 0.55 + squash * 0.12))
	local flap = isSleep and (-0.32 + breathe * 0.03) or (isWake and 0.58 or (0.08 + up * flapAmp * (1 - 0.35 * squash)))
	local sweep = isSleep and 0.35 or (isWake and -0.28 or (0.05 + 0.15 * e * upStroke + squash * 0.32))
	if m.wingL and spec.wingL then
		m.wingL.CFrame = around(Vector3.new(-spec.wingPivot.X, spec.wingPivot.Y, spec.wingPivot.Z), CFrame.Angles(0, sweep, -flap), spec.wingL.offset)
	end
	if m.wingR and spec.wingR then
		m.wingR.CFrame = around(spec.wingPivot, CFrame.Angles(0, -sweep, flap), spec.wingR.offset)
	end
	local swim = t * (isSleep and 0.6 or (1.9 + e * 3.2)) + rig.phase
	local tailYaw = math.sin(swim) * (isSleep and 0.04 or (0.14 + 0.16 * e)) + bank * 0.35
	local tailLift = isSleep and -0.14 or ((-0.04 - 0.1 * e) + math.sin(swim * 0.85 + 1.1) * (0.06 + 0.06 * e) + pitch * 0.3)
	m.tail.CFrame = around(spec.tailPivot, CFrame.Angles(tailLift, tailYaw, 0), spec.tail.offset)
	put(
		rig,
		"core",
		meshBase
			* CFrame.new(
				0,
				spec.body.offset.Y * ms,
				(spec.body.offset.Z - spec.body.size.Z * 0.5 - 0.05) * ms
			)
	)
end

function Render.buildRig(root: BasePart, speciesId: string, scale: number, pursuing: boolean?): Rig?
	local sp = Species.ById[speciesId]
	if not sp then return nil end
	local plan: Plan = PLAN[sp.body] or PLAN.drake
	local model = Instance.new("Model")
	model.Name = "Rig_" .. sp.name
	model.Parent = root
	local s = scale
	local c = sp.colors
	local phase = (sp.globalIndex % 17) / 17 * math.pi * 2
	local baseEnergy = 0
	if root.Name == "HatchRevealRoot" then
		baseEnergy = 0.42
	elseif root.Name == "ArenaFighter" then
		baseEnergy = 0.24
	elseif root.Name == "MountRoot" then
		baseEnergy = 0.78
	end
	local rig: Rig = {
		root = root,
		model = model,
		speciesId = speciesId,
		scale = s,
		plan = plan,
		parts = {},
		mesh = nil,
		wings = {},
		tail = {},
		legs = {},
		heads = {},
		phase = phase,
		pursuing = pursuing or false,
		lastPos = root.Position,
		velocity = Vector3.new(),
		baseEnergy = baseEnergy,
		energy = baseEnergy,
		flapPhase = phase,
		bank = 0,
		pitch = 0,
		squash = 0,
		yawRate = 0,
		lastFwd = Vector3.new(0, 0, -1),
		lastGuardianState = nil,
		zzzEmitter = nil,
		alertHighlight = nil,
		alertUntil = 0,
	}
	local tier = Rarities.get(sp.rarity).tier
	local celColor = GOLD:Lerp(c.accent, 0.35)
	local usedMesh = false
	if MESH_BODIES[sp.body] then
		usedMesh = buildMeshRig(rig, model, sp, tier, s, celColor)
	end
	if not usedMesh then
	local function soften(col: Color3, maxSat: number, floorVal: number, ceilVal: number): Color3
		local h, sat, val = col:ToHSV()
		return Color3.fromHSV(h, math.min(sat, maxSat), math.clamp(val, floorVal, ceilVal))
	end
	local scaleCol = soften(c.primary, 0.56, 0.24, 0.80)
	local bellyCol = soften(c.secondary, 0.34, 0.58, 0.88)
	local hornCol = soften(c.deep, 0.36, 0.16, 0.42)
	local wingMemCol = soften(c.secondary, 0.48, 0.34, 0.72)
	local trimCol = soften(c.accent, 0.65, 0.48, 0.88)
	local eyeCol = c.accent
	local M_SCALE = Enum.Material.Pebble
	local M_SOFT = Enum.Material.SmoothPlastic
	local M_HORN = Enum.Material.Slate
	local M_TRIM = Enum.Material.Metal
	-- torso & belly
	local torso = part(model, "torso", Vector3.new(3.2, 2.6, 5.2) * s * plan.torso, scaleCol, M_SCALE)
	rig.parts.torso = torso
	local belly = part(model, "belly", Vector3.new(2.4, 1.4, 4.4) * s * plan.torso, bellyCol, M_SOFT)
	rig.parts.belly = belly
	-- neck + head
	local neckLen = 2.6 * s * plan.neck
	local neck = part(model, "neck", Vector3.new(1.5, 1.5, neckLen) * s * 0.9, scaleCol, M_SCALE)
	rig.parts.neck = neck
	local headCount = hasExtra(plan, "multihead") and 3 or 1
	for i = 1, headCount do
		local head = part(model, "head" .. i, Vector3.new(1.9, 1.7, 2.2) * s * plan.head, scaleCol, M_SCALE)
		local snout = part(model, "snout" .. i, Vector3.new(1.2, 0.8, 1.4) * s * plan.head, bellyCol, M_SOFT)
		local eyeL = part(model, "eyeL" .. i, Vector3.new(0.28, 0.28, 0.28) * s, eyeCol, Enum.Material.Neon)
		local eyeR = part(model, "eyeR" .. i, Vector3.new(0.28, 0.28, 0.28) * s, eyeCol, Enum.Material.Neon)
		rig.parts["head" .. i] = head
		rig.parts["snout" .. i] = snout
		rig.parts["eyeL" .. i] = eyeL
		rig.parts["eyeR" .. i] = eyeR
		table.insert(rig.heads, head)
		-- horns
		local horn = part(model, "horn" .. i, Vector3.new(0.4, 1.6, 0.4) * s * plan.head, hornCol, M_HORN)
		rig.parts["horn" .. i] = horn
		if hasExtra(plan, "antlers") then
			local a1 = part(model, "antler" .. i, Vector3.new(0.3, 2.2, 0.3) * s, hornCol, M_HORN)
			local a2 = part(model, "antlerB" .. i, Vector3.new(0.3, 1.6, 0.3) * s, hornCol, M_HORN)
			rig.parts["antler" .. i] = a1
			rig.parts["antlerB" .. i] = a2
		end
		if hasExtra(plan, "beak") then
			local beak = part(model, "beak" .. i, Vector3.new(0.7, 0.7, 1.2) * s, hornCol, M_HORN)
			rig.parts["beak" .. i] = beak
		end
	end
	-- wings: inner sail + outer sail + two trailing feather tips per side,
	-- plus a metallic rib trim on the outer face of the outer sail.
	local tipScale = math.max(0.5, plan.wing)
	for side = -1, 1, 2 do
		local w1 = part(model, "wing1_" .. side, Vector3.new(0.26, 2.4, 3.4) * s * plan.wing, wingMemCol, M_SOFT)
		local w2 = part(model, "wing2_" .. side, Vector3.new(0.2, 1.6, 3.0) * s * plan.wing, hornCol, M_HORN)
		table.insert(rig.wings, w1)
		table.insert(rig.wings, w2)
		rig.parts["wing1_" .. side] = w1
		rig.parts["wing2_" .. side] = w2
		rig.parts["wingtip1_" .. side] = part(model, "wingtip1_" .. side, Vector3.new(0.16, 0.5, 2.2) * s * tipScale, trimCol, M_TRIM)
		rig.parts["wingtip2_" .. side] = part(model, "wingtip2_" .. side, Vector3.new(0.14, 0.4, 1.7) * s * tipScale, wingMemCol, M_SOFT)
		-- metallic wing rib accent (replaces neon plastic bar)
		local stripe = part(model, "wingstripe_" .. side, Vector3.new(0.12, 0.42, 2.6) * s * plan.wing, trimCol, M_TRIM)
		rig.parts["wingstripe_" .. side] = stripe
	end
	-- tail: three hinged segments + glowing tip
	local tailScale = math.max(0.6, plan.tail)
	for i = 1, 3 do
		local t = part(model, "tail" .. i, Vector3.new(1.1 - i * 0.2, 1.0 - i * 0.2, 1.8) * s * plan.tail, scaleCol, M_SCALE)
		table.insert(rig.tail, t)
		rig.parts["tail" .. i] = t
	end
	rig.parts.tailtip = part(model, "tailtip", Vector3.new(0.55, 0.34, 1.15) * s * tailScale, eyeCol, Enum.Material.Neon)
	if hasExtra(plan, "tailblade") then
		rig.parts.tailblade = part(model, "tailblade", Vector3.new(0.3, 1.2, 1.6) * s, trimCol, M_TRIM)
	end
	-- legs
	local legCount = math.max(2, plan.legs)
	for i = 1, legCount do
		local leg = part(model, "leg" .. i, Vector3.new(0.7, 2.2, 0.7) * s, hornCol, M_HORN)
		table.insert(rig.legs, leg)
		rig.parts["leg" .. i] = leg
	end
	-- back spikes
	for i = 1, 3 do
		rig.parts["spike" .. i] = part(model, "spike" .. i, Vector3.new(0.3, 0.9 - i * 0.15, 0.6) * s, hornCol, M_HORN)
	end
	if hasExtra(plan, "shell") then
		rig.parts.shell = part(model, "shell", Vector3.new(3.6, 1.6, 4.4) * s, hornCol, Enum.Material.Rock, Enum.PartType.Ball)
	end
	if hasExtra(plan, "carapace") then
		rig.parts.carapace = part(model, "carapace", Vector3.new(3.4, 1.2, 4.6) * s, hornCol, Enum.Material.Slate, Enum.PartType.Ball)
	end
	if hasExtra(plan, "halo") then
		-- Cylinder axis is local X; sizing height 0.22 and diameter 1.8 lets the
		-- 90-degree Z pose lay it flat as a horizontal glowing halo disc.
		rig.parts.halo = part(model, "halo", Vector3.new(0.22, 1.8, 1.8) * s, eyeCol, Enum.Material.Neon, Enum.PartType.Cylinder)
	end
	if hasExtra(plan, "hood") then
		rig.parts.hood = part(model, "hood", Vector3.new(2.6, 1.6, 1.6) * s, bellyCol, M_SOFT)
	end
	if hasExtra(plan, "fins") then
		for i = 1, 2 do
			rig.parts["fin" .. i] = part(model, "fin" .. i, Vector3.new(0.2, 1.0, 2.2) * s, trimCol, M_SOFT)
		end
	end
	if hasExtra(plan, "mane") then
		for i = 1, 3 do
			rig.parts["mane" .. i] = part(model, "mane" .. i, Vector3.new(0.4, 1.2 - i * 0.2, 0.8) * s, bellyCol, M_SOFT)
		end
	end
	if hasExtra(plan, "floating") then
		for i = 1, 2 do
			rig.parts["stone" .. i] = part(model, "stone" .. i, Vector3.new(1.1, 1.1, 1.1) * s, hornCol, Enum.Material.Rock)
		end
	end
	-- Celestial trim: star sparkles on chest, paw and wing tips, a warm gold
	-- core, a flowing tail wisp and (high rarity) a soft light. Rarity sets
	-- the intensity, so a Common glints and a Divine burns.
	rig.parts.core = part(model, "core", Vector3.new(0.55, 0.55, 0.55) * s, c.accent, Enum.Material.Neon, Enum.PartType.Ball)
	attachSpark(torso, celColor, 1 + tier * 0.6, 0.7 + tier * 0.06)
	attachSpark(rig.parts.tailtip, celColor, 0.8 + tier * 0.4, 0.55 + tier * 0.05)
	if tier >= 3 then
		for side = -1, 1, 2 do
			local tip = rig.parts["wingtip1_" .. side]
			if tip then attachSpark(tip, WHITE_GOLD, 1 + tier * 0.3, 0.6) end
		end
	end
	if tier >= 4 then
		for i = 1, math.min(2, #rig.legs) do
			attachSpark(rig.legs[i], GOLD, 0.8 + tier * 0.25, 0.5)
		end
	end
	if tier >= 5 then
		local light = Instance.new("PointLight")
		light.Name = "DK_CelestialLight"
		light.Color = GOLD
		light.Brightness = 0.45 + tier * 0.16
		light.Range = 7 + tier
		light.Shadows = false
		light.Parent = torso
	end
	-- Gold energy wisp trail from the tail tip.
	if rig.parts.tailtip then
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.1, 0)
		a0.Parent = rig.parts.tailtip
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, 0.1, 0.9 * s)
		a1.Parent = rig.parts.tailtip
		local tr = Instance.new("Trail")
		tr.Name = "DK_TailWisp"
		tr.Attachment0 = a0
		tr.Attachment1 = a1
		tr.Color = ColorSequence.new(GOLD, c.accent)
		tr.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		tr.Lifetime = 0.3
		tr.MinLength = 0
		tr.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0.1),
		})
		tr.Parent = rig.parts.tailtip
	end
	end -- procedural rigs
	if root.Name == "GuardianRoot" then
		local zAtt = Instance.new("Attachment")
		zAtt.Name = "DK_SleepZzzAtt"
		zAtt.Position = Vector3.new(0, 2.6 * s, -2.0 * s)
		zAtt.Parent = root
		local zEm = Instance.new("ParticleEmitter")
		zEm.Name = "DK_SleepZzz"
		zEm.Texture = SPARKLE_TEX
		zEm.Color = ColorSequence.new(Color3.fromRGB(205, 232, 255), Color3.fromRGB(140, 190, 255))
		zEm.LightEmission = 0.8
		zEm.Rate = 2.2
		zEm.Lifetime = NumberRange.new(1.2, 1.8)
		zEm.Speed = NumberRange.new(1.2, 2.0)
		zEm.SpreadAngle = Vector2.new(16, 16)
		zEm.Acceleration = Vector3.new(0, 1.5, 0)
		zEm.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.6, 0.65),
			NumberSequenceKeypoint.new(1, 0),
		})
		zEm.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		zEm.Enabled = root:GetAttribute("GuardianState") == "sleep"
		zEm.Parent = zAtt
		rig.zzzEmitter = zEm
	end
	Render.rigs[root] = rig
	-- Elemental aura particles around every dragon rig (destroyed with the
	-- root). Arena fighters and the hatch reveal burn brightest.
	local rate = 5
	if root.Name == "ArenaFighter" then
		rate = 13
	elseif root.Name == "DisplayMarker" then
		rate = 7
	elseif root.Name == "HatchRevealRoot" then
		rate = 12
	elseif root.Name == "MountRoot" then
		rate = 14
		-- Dual species-colored wingtip flight ribbons while riding.
		for side = -1, 1, 2 do
			local f0 = Instance.new("Attachment")
			f0.Position = Vector3.new(side * 3.2 * s, 0.8 * s, 0.4 * s)
			f0.Parent = root
			local f1 = Instance.new("Attachment")
			f1.Position = Vector3.new(side * 2.5 * s, 0.5 * s, 0.4 * s)
			f1.Parent = root
			local ribbon = Instance.new("Trail")
			ribbon.Name = side < 0 and "DK_FlightRibbonL" or "DK_FlightRibbonR"
			ribbon.Attachment0 = f0
			ribbon.Attachment1 = f1
			ribbon.Color = ColorSequence.new(c.accent, WHITE_GOLD)
			ribbon.LightEmission = 1
			ribbon.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.15),
				NumberSequenceKeypoint.new(1, 1),
			})
			ribbon.Lifetime = 0.45
			ribbon.MinLength = 0
			ribbon.Parent = root
		end
	end
	Vfx.attachAura(root, speciesId, { rate = rate, height = 2.2 * s, size = 0.9 * math.max(1, s) })
	-- Parts are created at CFrame.identity (world origin); place the rig once
	-- right now so it never flashes as a clump at (0,0,0) for a frame.
	if root.Parent then poseRig(rig, os.clock(), 0) end
	return rig
end

function Render.remove(root: BasePart)
	local rig = Render.rigs[root]
	if rig then
		if rig.model then rig.model:Destroy() end
		Render.rigs[root] = nil
	end
end

poseRig = function(rig: Rig, t: number, dt: number)
	local root = rig.root
	if not root or not root.Parent then
		Render.remove(root)
		return
	end
	local cf = root.CFrame
	local s = rig.scale
	local plan = rig.plan
	local step = math.clamp(dt, 0, 0.1)

	-- 1. Read the root marker's real motion ---------------------------------
	local vel = rig.velocity
	local rawSpeed = 0
	if step > 0.0001 then
		local raw = (cf.Position - rig.lastPos) / step
		rawSpeed = raw.Magnitude
		if rawSpeed < 140 then
			vel = vel:Lerp(raw, 1 - math.exp(-step * 14))
		else
			-- Tween-driven teleports and freshly staged markers: drop the spike.
			vel = Vector3.new()
		end
	end
	rig.velocity = vel
	rig.lastPos = cf.Position

	local look = cf.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, -1)
	else
		flatLook = flatLook.Unit
	end

	local vSpeed = vel.Y
	local targetEnergy = math.clamp(vel.Magnitude / 15, 0, 1)
	if targetEnergy < rig.baseEnergy then targetEnergy = rig.baseEnergy end
	if step > 0 then
		local energyRate = targetEnergy > rig.energy and 9 or 2.6
		rig.energy += (targetEnergy - rig.energy) * (1 - math.exp(-step * energyRate))
	end
	local e = rig.energy

	-- Forward speed drives the dash stretch (Colosseum lunge / diving attack).
	local forwardSpeed = vel:Dot(flatLook)
	local dashTarget = math.clamp((forwardSpeed - 15) / 42, 0, 1)
	if step > 0 then
		local dashRate = dashTarget > rig.squash and 22 or 7
		rig.squash += (dashTarget - rig.squash) * (1 - math.exp(-step * dashRate))
	end
	local squash = rig.squash

	-- Yaw rate -> bank into turns; vertical speed -> pitch.
	if step > 0.0001 and rawSpeed < 120 then
		local dot = math.clamp(rig.lastFwd.X * flatLook.X + rig.lastFwd.Z * flatLook.Z, -1, 1)
		local yaw = math.atan2(rig.lastFwd.Z * flatLook.X - rig.lastFwd.X * flatLook.Z, dot)
		if math.abs(yaw) < 1.4 then
			local yawRate = yaw / step
			rig.yawRate += (yawRate - rig.yawRate) * (1 - math.exp(-step * 9))
		end
	end
	local bankTarget = math.clamp(rig.yawRate * 0.22, -0.6, 0.6)
	local pitchTarget = math.clamp(vSpeed * 0.022, -0.32, 0.38) - squash * 0.16
	if step > 0 then
		rig.bank += (bankTarget - rig.bank) * (1 - math.exp(-step * 7))
		rig.pitch += (pitchTarget - rig.pitch) * (1 - math.exp(-step * 8))
	end
	local bank = rig.bank
	local pitch = rig.pitch
	rig.lastFwd = flatLook

	-- Guardian living state (sleep / patrol / wake / pursue) -----------------
	local gState = root:GetAttribute("GuardianState") :: string?
	if gState ~= rig.lastGuardianState then
		rig.lastGuardianState = gState
		if rig.zzzEmitter then
			rig.zzzEmitter.Enabled = (gState == "sleep")
		end
		if gState == "wake" then
			rig.alertUntil = t + 0.75
			if not rig.alertHighlight or not rig.alertHighlight.Parent then
				local hl = Instance.new("Highlight")
				hl.Name = "DK_AlertFlash"
				hl.FillColor = Color3.fromRGB(255, 92, 64)
				hl.OutlineColor = Color3.fromRGB(255, 224, 110)
				hl.FillTransparency = 0.45
				hl.OutlineTransparency = 0.05
				hl.Parent = rig.model
				rig.alertHighlight = hl
			end
		end
	end
	if rig.alertHighlight and t >= rig.alertUntil then
		rig.alertHighlight:Destroy()
		rig.alertHighlight = nil
	end
	local isSleep = gState == "sleep"
	local isWake = gState == "wake"

	-- 2. Wing beat clock -----------------------------------------------------
	local flapRate = isSleep and 0.9 or (isWake and 9.5 or (2.1 + e * 7.4 + squash * 3.0))
	rig.flapPhase = (rig.flapPhase + step * flapRate) % (math.pi * 2)
	local fp = rig.flapPhase
	local up = math.sin(fp)
	local upStroke = 0.5 + 0.5 * math.sin(fp - 0.35)
	local lag = math.sin(fp - 0.62)
	local tipLag = math.sin(fp - 1.3)
	local breathe = math.sin(t * (isSleep and 0.9 or 1.35) + rig.phase)
	local bob = isSleep and (breathe * 0.08 * s) or ((math.sin(fp - 1.15) * (0.16 + 0.45 * e) + breathe * 0.10 * (1 - 0.4 * e)) * s)
	local yDrop = isSleep and (-1.35 * s) or (isWake and (0.5 * s) or 0)

	local base = cf * CFrame.Angles(pitch + (isSleep and -0.14 or 0), 0, bank * 0.85) * CFrame.new(0, 1.2 * s + bob + yDrop, 0)

	-- Sculpted mesh rigs animate their body / head / wings / tail directly.
	if rig.mesh then
		poseMeshRig(rig, cf, pitch, bank, t, fp, e, squash, bob, s, gState)
		return
	end

	-- 3. Torso, belly, spikes ------------------------------------------------
	put(rig, "torso", base)
	put(rig, "belly", base * CFrame.new(0, -1.0 * s, 0.2 * s))
	put(rig, "core", base * CFrame.new(0, 0.55 * s, -1.55 * s))
	for i = 1, 3 do
		local wave = math.sin(fp * 0.5 - i * 0.6 + rig.phase) * 0.06 * (0.4 + e)
		put(rig, "spike" .. i, base * CFrame.new(0, 1.28 * s, (-1 + i * 1.1) * s) * CFrame.Angles(math.rad(-20) + wave + pitch * 0.25, 0, bank * 0.25))
	end

	-- 4. Neck + heads (gaze eases as speed rises, nods with the wing beat) ---
	local idle = 1 - 0.55 * e
	local sway = math.sin(t * 1.6 + rig.phase) * 0.16 * idle
	local lookYaw = math.sin(t * 0.85 + rig.phase * 1.7) * 0.15 * idle + bank * 0.3
	local nod = math.sin(fp - 0.7) * 0.05 * (0.35 + e) + math.sin(t * 2.1 + rig.phase) * 0.025
	put(rig, "neck", base * CFrame.new(0, 1.3 * s, -2.4 * s) * CFrame.Angles(math.rad(-38) + sway * 0.45 + pitch * 0.45 + squash * 0.15, sway * 0.8, sway * 0.22 - bank * 0.3))
	for i = 1, #rig.heads do
		local spread = (i - (#rig.heads + 1) / 2) * 1.4
		local headBob = math.sin(t * 2.0 + i * 1.3 + rig.phase) * 0.05 * idle
		local headCF = base
			* CFrame.new(spread * s, 2.5 * s + (headBob + nod * 0.25) * s, -3.9 * s + sway * 0.25 * s)
			* CFrame.Angles(math.rad(10) + nod + headBob + pitch * 0.3, sway * 0.32 + lookYaw + spread * 0.05, spread * 0.08 + sway * 0.12 - bank * 0.3)
		put(rig, "head" .. i, headCF)
		put(rig, "snout" .. i, headCF * CFrame.new(0, -0.3 * s, -1.6 * s))
		local eyeL = rig.parts["eyeL" .. i]
		local eyeR = rig.parts["eyeR" .. i]
		if eyeL then eyeL.Transparency = isSleep and 0.92 or 0 end
		if eyeR then eyeR.Transparency = isSleep and 0.92 or 0 end
		put(rig, "eyeL" .. i, headCF * CFrame.new(-0.62 * s, 0.35 * s, -0.8 * s))
		put(rig, "eyeR" .. i, headCF * CFrame.new(0.62 * s, 0.35 * s, -0.8 * s))
		put(rig, "horn" .. i, headCF * CFrame.new(0, 0.9 * s, 0.4 * s) * CFrame.Angles(math.rad(-24), 0, 0))
		put(rig, "antler" .. i, headCF * CFrame.new(-0.5 * s, 1.2 * s, 0.2 * s) * CFrame.Angles(0, 0, math.rad(-26)))
		put(rig, "antlerB" .. i, headCF * CFrame.new(0.5 * s, 1.2 * s, 0.2 * s) * CFrame.Angles(0, 0, math.rad(26)))
		put(rig, "beak" .. i, headCF * CFrame.new(0, -0.2 * s, -1.5 * s))
	end

	-- 5. Wing chains: shoulder -> wrist -> trailing feather tips --------------
	local ws = 0.85 + 0.2 * math.min(plan.wing, 1.5)
	local ampIn = 0.16 + e * 0.6
	local ampOut = 0.10 + e * 0.48
	for side = -1, 1, 2 do
		local w1 = rig.parts["wing1_" .. side]
		local w2 = rig.parts["wing2_" .. side]
		if w1 and w2 then
			local shoulder = base * CFrame.new(side * 1.15 * s, 0.72 * s, -0.65 * s)
			local a1 = 0.12 + up * ampIn * (1 - 0.4 * squash) - squash * 0.18
			local sweepIn = 0.05 + 0.14 * e * upStroke + squash * 0.5
			local inner = shoulder * CFrame.Angles(0, -side * sweepIn, side * a1)
			w1.CFrame = inner * CFrame.new(side * 1.35 * s * ws, 0.1 * s, 0) * CFrame.Angles(0, 0, side * 0.08)

			local wrist = inner * CFrame.new(side * 2.6 * s * ws, 0.06 * s, 0)
			local a2 = 0.2 + lag * ampOut * (1 - 0.3 * squash) - squash * 0.3
			local sweepOut = 0.07 + 0.24 * e * upStroke + squash * 0.85
			local outer = wrist * CFrame.Angles(0, -side * sweepOut, side * a2)
			local w2CF = outer * CFrame.new(side * 1.3 * s * ws, 0, 0)
			w2.CFrame = w2CF
			put(rig, "wingstripe_" .. side, w2CF * CFrame.new(side * 0.14 * s * ws, 0, 0.15 * s * ws))

			local tipBase = outer * CFrame.new(side * 1.3 * s * ws, 0.12 * s, 0.15 * s * ws)
			local flutter = math.sin(fp * 2 + side * 0.6) * 0.05 * e
			put(
				rig,
				"wingtip1_" .. side,
				tipBase
					* CFrame.Angles(math.rad(-10) + tipLag * 0.2 + flutter, -side * (0.3 + sweepOut * 0.5), side * (0.08 + tipLag * 0.32))
					* CFrame.new(0, 0, 0.5 * s * ws)
			)
			put(
				rig,
				"wingtip2_" .. side,
				tipBase
					* CFrame.Angles(math.rad(-16) + tipLag * 0.26 - flutter, -side * (0.55 + sweepOut * 0.6), side * (0.02 + tipLag * 0.42))
					* CFrame.new(0, -0.06 * s, 0.85 * s * ws)
			)
		end
	end

	-- 6. Tail chain: travelling wave down three hinged segments + tip ---------
	local tailN = #rig.tail
	if tailN > 0 then
		local tailScale = math.max(0.6, plan.tail)
		local swim = t * (1.9 + e * 3.2) + rig.phase
		local stream = 1 - 0.55 * squash
		local tailChain = base * CFrame.new(0, 0.12 * s, 2.3 * s)
		for i = 1, tailN do
			local frac = i / tailN
			local yaw = math.sin(swim - i * 0.85) * (0.11 + 0.17 * frac + 0.14 * e * frac) * stream + bank * (0.22 + 0.26 * frac)
			local lift = (-0.04 - 0.1 * e) * (1 - 0.5 * squash)
				+ math.sin(swim * 0.85 - i * 0.7 + 1.1) * (0.05 + 0.07 * frac) * stream
				+ pitch * 0.35
			tailChain = tailChain * CFrame.Angles(lift, yaw, 0) * CFrame.new(0, 0, 1.4 * s * tailScale)
			rig.tail[i].CFrame = tailChain
		end
		put(rig, "tailtip", tailChain * CFrame.new(0, 0.02 * s, 1.05 * s * tailScale) * CFrame.Angles(math.rad(-14), 0, 0))
		put(rig, "tailblade", tailChain * CFrame.new(0, 0.28 * s, 1.3 * s * tailScale) * CFrame.Angles(math.rad(-22), 0, 0))
	end

	-- 7. Legs: diagonal gait on the ground, tucked flight pose at speed -------
	local legCount = #rig.legs
	if legCount > 0 then
		local pairs = math.ceil(legCount / 2)
		local gait = t * (2.2 + e * 9.5) + rig.phase
		local strideAmp = (0.06 + 0.55 * e) * (1 - 0.35 * squash)
		local tuck = math.clamp((e - 0.35) / 0.5, 0, 1)
		for i = 1, legCount do
			local side = (i % 2 == 0) and 1 or -1
			local pair = math.ceil(i / 2)
			local front = pair == 1
			local samePhase = (side == -1) == (pair % 2 == 1)
			local legGait = gait + (samePhase and 0 or math.pi)
			local swing = math.sin(legGait) * strideAmp
			local lift = math.max(0, math.cos(legGait)) * 0.22 * e * (1 - tuck)
			local tuckPitch = -tuck * (front and 0.72 or 0.5) + math.sin(fp - 0.8 + i * 0.4) * 0.1 * e
			local legPitch = swing * (1 - tuck * 0.75) + tuckPitch - squash * (front and 0.35 or 0.2)
			local zBase = (pair - (pairs + 1) / 2) * 2.4 * s
			put(rig, "leg" .. i, base * CFrame.new(side * 1.2 * s, -1.4 * s + lift * s, zBase) * CFrame.Angles(legPitch, 0, side * 0.06))
		end
	end

	-- 8. Extras ---------------------------------------------------------------
	put(rig, "shell", base * CFrame.new(0, 0.6 * s, 0.4 * s))
	put(rig, "carapace", base * CFrame.new(0, 0.8 * s, 0.2 * s))
	put(rig, "halo", base * CFrame.new(0, 3.45 * s + math.sin(t * 2.1 + rig.phase) * 0.16 * s + sway * 0.3 * s, -3.0 * s) * CFrame.Angles(0, 0, math.rad(90)))
	put(rig, "hood", base * CFrame.new(0, 1.9 * s, -2.9 * s) * CFrame.Angles(math.rad(-20) + sway * 0.5, 0, sway * 0.2))
	for i = 1, 2 do
		put(
			rig,
			"fin" .. i,
			base
				* CFrame.new(0, 0.4 * s, (i * 2.2 - 3) * s)
				* CFrame.Angles(0, math.rad(i == 1 and 18 or -18) + math.sin(t * (2 + e * 4) + i) * 0.14, math.rad(70))
		)
		put(
			rig,
			"stone" .. i,
			base * CFrame.new((i == 1 and -2.4 or 2.4) * s, 1.2 * s + math.sin(t * 1.4 + i + rig.phase) * 0.5 * (1 + e), 0.3 * s * math.sin(t * 1.1 + i))
		)
	end
	for i = 1, 3 do
		local maneSway = math.sin(t * (2.2 + e * 2.5) + i * 0.8 + rig.phase) * 0.08 * (0.4 + e)
		put(
			rig,
			"mane" .. i,
			base
				* CFrame.new(0, (1.6 - i * 0.4) * s, (-2.4 - i * 0.4) * s)
				* CFrame.Angles(math.rad(-30) + maneSway + sway * 0.3, maneSway * 0.8, 0)
		)
	end
end

local function tryAttachRig(d: Instance)
	if not d:IsA("BasePart") or Render.rigs[d] then return end
	local name = d.Name
	if name == "GuardianRoot" then
		local speciesId = d:GetAttribute("SpeciesId")
		if not speciesId and d.Parent then
			local guardianFolder = d.Parent:FindFirstChild("GuardianData")
			speciesId = guardianFolder and guardianFolder:GetAttribute("SpeciesId")
		end
		if type(speciesId) == "string" then
			Render.buildRig(d, speciesId, 1.6, true)
		else
			d:GetAttributeChangedSignal("SpeciesId"):Once(function()
				if d.Parent then tryAttachRig(d) end
			end)
		end
	elseif name == "DisplayMarker" then
		local speciesId = d:GetAttribute("SpeciesId")
		if type(speciesId) == "string" then
			Render.buildRig(d, speciesId, 0.9, false)
		else
			d:GetAttributeChangedSignal("SpeciesId"):Once(function()
				if d.Parent then tryAttachRig(d) end
			end)
		end
	elseif name == "ArenaFighter" then
		local speciesId = d:GetAttribute("SpeciesId")
		if type(speciesId) == "string" then
			Render.buildRig(d, speciesId, 1.2, true)
		else
			d:GetAttributeChangedSignal("SpeciesId"):Once(function()
				if d.Parent then tryAttachRig(d) end
			end)
		end
	elseif name == "SovereignMotherRoot" then
		local speciesId = d:GetAttribute("SpeciesId")
		local customScale = tonumber(d:GetAttribute("RigScale")) or 3.4
		if type(speciesId) == "string" and #speciesId > 0 then
			Render.buildRig(d, speciesId, customScale, true)
		else
			d:GetAttributeChangedSignal("SpeciesId"):Once(function()
				if d.Parent then tryAttachRig(d) end
			end)
		end
	elseif name == "MountRoot" then
		local speciesId = d:GetAttribute("SpeciesId")
		local customScale = tonumber(d:GetAttribute("RigScale")) or 1.45
		if type(speciesId) == "string" and #speciesId > 0 then
			Render.buildRig(d, speciesId, customScale, true)
		else
			d:GetAttributeChangedSignal("SpeciesId"):Once(function()
				if d.Parent then tryAttachRig(d) end
			end)
		end
	end
end

local DRAGON_RIG_TAG = "DK_DragonRig"

function Render.start()
	if Render.connection then return end
	-- Tag-driven discovery via CollectionService (zero full-workspace scans on join).
	for _, d in CollectionService:GetTagged(DRAGON_RIG_TAG) do
		tryAttachRig(d)
	end
	Render.descConn = CollectionService:GetInstanceAddedSignal(DRAGON_RIG_TAG):Connect(tryAttachRig)
	local LOD_FULL_SQ = 160 * 160
	local LOD_OFF_SQ = 300 * 300
	local LOD_ON_SQ = 280 * 280
	local LOD_MID_STEP = 0.066 -- ~15Hz between 160 and 300 studs

	Render.connection = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		local cam = workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position or Vector3.zero
		for root, rig in Render.rigs do
			if not root or not root.Parent then
				Render.remove(root)
			else
				local gState = root:GetAttribute("GuardianState")
				local isActiveChase = (gState == "wake" or gState == "pursue" or root.Name == "SovereignMotherRoot" or root.Name == "MountRoot")
				local diff = root.Position - camPos
				local distSq = diff.X * diff.X + diff.Y * diff.Y + diff.Z * diff.Z
				if isActiveChase then
					if rig.lodCulled then
						rig.lodCulled = false
						rig.lodAccum = 0
						rig.lastPos = root.Position
					end
					poseRig(rig, t, dt)
				elseif not rig.lodCulled and distSq > LOD_OFF_SQ then
					rig.lodCulled = true
					rig.lodAccum = 0
				elseif rig.lodCulled and distSq <= LOD_ON_SQ then
					rig.lodCulled = false
					rig.lodAccum = 0
					rig.lastPos = root.Position
					poseRig(rig, t, dt)
				elseif not rig.lodCulled then
					if distSq <= LOD_FULL_SQ then
						poseRig(rig, t, dt)
					else
						local acc = (rig.lodAccum or 0) + dt
						if acc >= LOD_MID_STEP then
							rig.lodAccum = 0
							poseRig(rig, t, acc)
						else
							rig.lodAccum = acc
						end
					end
				end
			end
		end
	end)
end

return Render
