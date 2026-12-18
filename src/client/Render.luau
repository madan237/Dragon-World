--!strict
-- Client-side procedural dragon rigs. The server only owns invisible root
-- markers; every visible dragon is assembled here from original part geometry
-- driven by the species registry, so the same data produces 300 distinct
-- silhouettes without uploaded meshes.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Species = require(Shared.Species)
local Util = require(Shared.Util)
local Vfx = require(script.Parent.Vfx)

local Render = {}

type Rig = {
	root: BasePart,
	model: Model,
	speciesId: string,
	scale: number,
	parts: { [string]: BasePart },
	wings: { BasePart },
	tail: { BasePart },
	legs: { BasePart },
	heads: { BasePart },
	phase: number,
	pursuing: boolean,
	lastPos: Vector3,
	velocity: Vector3,
	displaySlot: number?,
}

Render.rigs = {} :: { [BasePart]: Rig }
Render.connection = nil

local function part(model: Instance, parent: Instance, size: Vector3, color: Color3, material: Enum.Material?, shape: Enum.PartType?): BasePart
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = true
	p.Parent = parent
	return p
end

-- Body plans adjust proportions and extra anatomy.
local PLAN = {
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

local function hasExtra(plan, name: string): boolean
	return table.find(plan.extras, name) ~= nil
end

local poseRig: (Rig, number, number) -> ()

function Render.buildRig(root: BasePart, speciesId: string, scale: number, pursuing: boolean?): Rig?
	local sp = Species.ById[speciesId]
	if not sp then return nil end
	local plan = PLAN[sp.body] or PLAN.drake
	local model = Instance.new("Model")
	model.Name = "Rig_" .. sp.name
	model.Parent = root
	local s = scale
	local c = sp.colors
	local dark = c.deep
	local rig: Rig = {
		root = root,
		model = model,
		speciesId = speciesId,
		scale = s,
		parts = {},
		wings = {},
		tail = {},
		legs = {},
		heads = {},
		phase = math.random() * math.pi * 2,
		pursuing = pursuing or false,
		lastPos = root.Position,
		velocity = Vector3.new(),
	}
	local M = Enum.Material.SmoothPlastic
	-- torso
	local torso = part(model, root, Vector3.new(3.2, 2.6, 5.2) * s * plan.torso, c.primary, M)
	rig.parts.torso = torso
	local belly = part(model, root, Vector3.new(2.4, 1.4, 4.4) * s * plan.torso, c.secondary, M)
	rig.parts.belly = belly
	-- neck + head
	local neckLen = 2.6 * s * plan.neck
	local neck = part(model, root, Vector3.new(1.5, 1.5, neckLen) * s * 0.9, c.primary, M)
	rig.parts.neck = neck
	local headCount = hasExtra(plan, "multihead") and 3 or 1
	for i = 1, headCount do
		local head = part(model, root, Vector3.new(1.9, 1.7, 2.2) * s * plan.head, c.primary, M)
		local snout = part(model, root, Vector3.new(1.2, 0.8, 1.4) * s * plan.head, c.secondary, M)
		local eyeL = part(model, root, Vector3.new(0.28, 0.28, 0.28) * s, c.accent, Enum.Material.Neon)
		local eyeR = part(model, root, Vector3.new(0.28, 0.28, 0.28) * s, c.accent, Enum.Material.Neon)
		rig.parts["head" .. i] = head
		rig.parts["snout" .. i] = snout
		rig.parts["eyeL" .. i] = eyeL
		rig.parts["eyeR" .. i] = eyeR
		table.insert(rig.heads, head)
		-- horns
		local horn = part(model, root, Vector3.new(0.4, 1.6, 0.4) * s * plan.head, c.accent, Enum.Material.SmoothPlastic)
		rig.parts["horn" .. i] = horn
		if hasExtra(plan, "antlers") then
			local a1 = part(model, root, Vector3.new(0.3, 2.2, 0.3) * s, c.accent)
			local a2 = part(model, root, Vector3.new(0.3, 1.6, 0.3) * s, c.accent)
			rig.parts["antler" .. i] = a1
			rig.parts["antlerB" .. i] = a2
		end
		if hasExtra(plan, "beak") then
			local beak = part(model, root, Vector3.new(0.7, 0.7, 1.2) * s, c.accent, Enum.Material.SmoothPlastic)
			rig.parts["beak" .. i] = beak
		end
	end
	-- wings: two segments per side
	for side = -1, 1, 2 do
		local w1 = part(model, root, Vector3.new(0.25, 2.4, 3.4) * s * plan.wing, c.secondary, M)
		local w2 = part(model, root, Vector3.new(0.2, 1.6, 3.0) * s * plan.wing, c.deep, M)
		table.insert(rig.wings, w1)
		table.insert(rig.wings, w2)
		rig.parts["wing1_" .. side] = w1
		rig.parts["wing2_" .. side] = w2
		-- membrane glow stripe
		local stripe = part(model, root, Vector3.new(0.1, 0.4, 2.6) * s * plan.wing, c.accent, Enum.Material.Neon)
		rig.parts["wingstripe_" .. side] = stripe
	end
	-- tail
	for i = 1, 3 do
		local t = part(model, root, Vector3.new(1.1 - i * 0.2, 1.0 - i * 0.2, 1.8) * s * plan.tail, c.primary, M)
		table.insert(rig.tail, t)
		rig.parts["tail" .. i] = t
	end
	if hasExtra(plan, "tailblade") then
		rig.parts.tailblade = part(model, root, Vector3.new(0.3, 1.2, 1.6) * s, c.accent, Enum.Material.Neon)
	end
	-- legs
	for i = 1, math.max(2, plan.legs) do
		local leg = part(model, root, Vector3.new(0.7, 2.2, 0.7) * s, dark, M)
		table.insert(rig.legs, leg)
		rig.parts["leg" .. i] = leg
	end
	-- back spikes
	for i = 1, 3 do
		rig.parts["spike" .. i] = part(model, root, Vector3.new(0.3, 0.9 - i * 0.15, 0.6) * s, c.accent, Enum.Material.SmoothPlastic)
	end
	if hasExtra(plan, "shell") then
		rig.parts.shell = part(model, root, Vector3.new(3.6, 1.6, 4.4) * s, c.deep, Enum.Material.Rock, Enum.PartType.Ball)
	end
	if hasExtra(plan, "carapace") then
		rig.parts.carapace = part(model, root, Vector3.new(3.4, 1.2, 4.6) * s, c.deep, Enum.Material.Glass, Enum.PartType.Ball)
	end
	if hasExtra(plan, "halo") then
		rig.parts.halo = part(model, root, Vector3.new(1.8, 0.22, 1.8) * s, c.accent, Enum.Material.Neon, Enum.PartType.Cylinder)
	end
	if hasExtra(plan, "hood") then
		rig.parts.hood = part(model, root, Vector3.new(2.6, 1.6, 1.6) * s, c.secondary, M)
	end
	if hasExtra(plan, "fins") then
		for i = 1, 2 do
			rig.parts["fin" .. i] = part(model, root, Vector3.new(0.2, 1.0, 2.2) * s, c.accent, Enum.Material.Neon)
		end
	end
	if hasExtra(plan, "mane") then
		for i = 1, 3 do
			rig.parts["mane" .. i] = part(model, root, Vector3.new(0.4, 1.2 - i * 0.2, 0.8) * s, c.secondary, M)
		end
	end
	if hasExtra(plan, "floating") then
		for i = 1, 2 do
			rig.parts["stone" .. i] = part(model, root, Vector3.new(1.1, 1.1, 1.1) * s, c.deep, Enum.Material.Rock)
		end
	end
	rig.phase = (sp.globalIndex % 17) / 17 * math.pi * 2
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
	local flapSpeed = rig.pursuing and 9 or 2.2
	local flap = math.sin(t * flapSpeed + rig.phase) * (rig.pursuing and 0.85 or 0.35)
	local bob = math.sin(t * (rig.pursuing and 4 or 1.3) + rig.phase) * 0.6 * s
	local sway = math.sin(t * 1.8 + rig.phase) * 0.15
	local base = cf * CFrame.new(0, 1.2 * s + bob, 0)

	local torso = rig.parts.torso
	if torso then torso.CFrame = base end
	local belly = rig.parts.belly
	if belly then belly.CFrame = base * CFrame.new(0, -1.0 * s, 0.2 * s) end
	local neck = rig.parts.neck
	if neck then
		neck.CFrame = base * CFrame.new(0, 1.3 * s, -2.4 * s) * CFrame.Angles(math.rad(-38) + sway * 0.2, 0, sway * 0.1)
	end
	for i, head in rig.heads do
		local offset = (i - (#rig.heads + 1) / 2) * 1.4
		local headCF = base * CFrame.new(offset * s, 2.5 * s, -3.9 * s) * CFrame.Angles(math.rad(10) + math.sin(t * 2 + i) * 0.08, sway * 0.3, offset * 0.08)
		head.CFrame = headCF
		local snout = rig.parts["snout" .. i]
		if snout then snout.CFrame = headCF * CFrame.new(0, -0.3 * s, -1.6 * s) end
		local eyeL = rig.parts["eyeL" .. i]
		if eyeL then eyeL.CFrame = headCF * CFrame.new(-0.62 * s, 0.35 * s, -0.8 * s) end
		local eyeR = rig.parts["eyeR" .. i]
		if eyeR then eyeR.CFrame = headCF * CFrame.new(0.62 * s, 0.35 * s, -0.8 * s) end
		local horn = rig.parts["horn" .. i]
		if horn then horn.CFrame = headCF * CFrame.new(0, 0.9 * s, 0.4 * s) * CFrame.Angles(math.rad(-24), 0, 0) end
		local antler = rig.parts["antler" .. i]
		if antler then antler.CFrame = headCF * CFrame.new(-0.5 * s, 1.2 * s, 0.2 * s) * CFrame.Angles(0, 0, math.rad(-26)) end
		local antlerB = rig.parts["antlerB" .. i]
		if antlerB then antlerB.CFrame = headCF * CFrame.new(0.5 * s, 1.2 * s, 0.2 * s) * CFrame.Angles(0, 0, math.rad(26)) end
		local beak = rig.parts["beak" .. i]
		if beak then beak.CFrame = headCF * CFrame.new(0, -0.2 * s, -1.5 * s) end
	end
	for side = -1, 1, 2 do
		local w1 = rig.parts["wing1_" .. side]
		local w2 = rig.parts["wing2_" .. side]
		local stripe = rig.parts["wingstripe_" .. side]
		if w1 and w2 then
			local shoulder = base * CFrame.new(side * 1.5 * s, 0.7 * s, -0.4 * s) * CFrame.Angles(0, 0, side * (math.rad(8) + flap * 0.5))
			w1.CFrame = shoulder * CFrame.new(side * 1.4 * s, 0.4 * s, 0) * CFrame.Angles(0, 0, side * flap * 0.8)
			w2.CFrame = shoulder * CFrame.new(side * 3.4 * s, 0.9 * s, 0.4 * s) * CFrame.Angles(0, side * 0.3, side * (flap * 1.1 + 0.25))
			if stripe then stripe.CFrame = w2.CFrame * CFrame.new(0, 0, 0) end
		end
	end
	for i, tailPart in rig.tail do
		local t2 = i / #rig.tail
		tailPart.CFrame = base * CFrame.new(0, -0.2 * s + t2 * 0.9 * s, (2.4 + i * 1.3) * s) * CFrame.Angles(0, math.sin(t * 2.4 - i * 0.7 + rig.phase) * (0.16 + t2 * 0.2), 0)
	end
	if rig.parts.tailblade then
		rig.parts.tailblade.CFrame = base * CFrame.new(0, 0.8 * s, 7.0 * s) * CFrame.Angles(math.rad(-20), 0, math.rad(180))
	end
	for i, leg in rig.legs do
		local side = (i % 2 == 0) and 1 or -1
		local front = i <= 2
		local swing = math.sin(t * (rig.pursuing and 7 or 1.5) + i) * (rig.pursuing and 0.5 or 0.12)
		leg.CFrame = base * CFrame.new(side * 1.2 * s, -1.4 * s, (front and -1.2 or 1.2) * s) * CFrame.Angles(swing, 0, 0)
	end
	for i = 1, 3 do
		local spike = rig.parts["spike" .. i]
		if spike then spike.CFrame = base * CFrame.new(0, 1.3 * s, (-1 + i * 1.1) * s) * CFrame.Angles(math.rad(-20), 0, 0) end
	end
	if rig.parts.shell then rig.parts.shell.CFrame = base * CFrame.new(0, 0.6 * s, 0.4 * s) end
	if rig.parts.carapace then rig.parts.carapace.CFrame = base * CFrame.new(0, 0.8 * s, 0.2 * s) end
	if rig.parts.halo then rig.parts.halo.CFrame = base * CFrame.new(0, 3.4 * s, -3.0 * s) * CFrame.Angles(0, 0, math.rad(90)) end
	if rig.parts.hood then rig.parts.hood.CFrame = base * CFrame.new(0, 1.9 * s, -2.9 * s) * CFrame.Angles(math.rad(-20), 0, 0) end
	for i = 1, 2 do
		local fin = rig.parts["fin" .. i]
		if fin then fin.CFrame = base * CFrame.new(0, 0.4 * s, (i * 2.2 - 3) * s) * CFrame.Angles(0, math.rad(i == 1 and 18 or -18), math.rad(70)) end
		local stone = rig.parts["stone" .. i]
		if stone then stone.CFrame = base * CFrame.new((i == 1 and -2.4 or 2.4) * s, 1.2 * s + math.sin(t * 1.4 + i) * 0.5, 0) end
	end
	for i = 1, 3 do
		local mane = rig.parts["mane" .. i]
		if mane then mane.CFrame = base * CFrame.new(0, (1.6 - i * 0.4) * s, (-2.4 - i * 0.4) * s) * CFrame.Angles(math.rad(-30), 0, 0) end
	end
end

function Render.start()
	if Render.connection then return end
	local acc = 0
	Render.connection = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		for _, rig in Render.rigs do
			poseRig(rig, t, dt)
		end
		-- Discover new guardian roots and display markers.
		acc += dt
		if acc < 0.5 then return end
		acc = 0
		for _, d in workspace:GetDescendants() do
			if d:IsA("BasePart") then
				if d.Name == "GuardianRoot" and not Render.rigs[d] then
					local nest = d.Parent
					local speciesId = d:GetAttribute("SpeciesId")
					if not speciesId and nest then
						local guardianFolder = nest:FindFirstChild("GuardianData")
						speciesId = guardianFolder and guardianFolder:GetAttribute("SpeciesId")
					end
					if speciesId then
						Render.buildRig(d, speciesId, 1.6, true)
					end
				elseif d.Name == "DisplayMarker" and not Render.rigs[d] then
					local speciesId = d:GetAttribute("SpeciesId")
					if speciesId then Render.buildRig(d, speciesId, 0.9, false) end
				elseif d.Name == "ArenaFighter" and not Render.rigs[d] then
					local speciesId = d:GetAttribute("SpeciesId")
					if speciesId then Render.buildRig(d, speciesId, 1.2, true) end
				end
			end
		end
	end)
end

return Render
