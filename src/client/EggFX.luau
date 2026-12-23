--!strict
-- Animates celestial nest eggs: a gentle idle heartbeat/wiggle every few
-- seconds, a breathing rarity-colored shimmer ring around the nest bowl, and a
-- synced light/flare pulse (stronger on rarer or mutated eggs). Purely local
-- and cosmetic: the server owns every egg position, and carried or grounded
-- eggs are never moved here.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local EggFX = {}

local TAG = "DK_CelestialEgg"
local CULL = 240

type Entry = {
	base: CFrame,
	phase: number,
	t: number,
	carried: boolean,
	tier: number,
	mutated: boolean,
	beatPeriod: number,
	flares: { BasePart },
	light: PointLight?,
	lightBase: number,
	nestRing: BasePart?,
	ringBaseTrans: number,
}

local entries: { [Model]: Entry } = {}

local function findNestRing(model: Model): BasePart?
	local holder = model.Parent
	local nest = holder and holder.Parent
	if nest then
		local ring = nest:FindFirstChild("NestGlowRing")
		if ring and ring:IsA("BasePart") then
			return ring
		end
	end
	return nil
end

local function add(model: Model)
	if entries[model] then return end
	local flares: { BasePart } = {}
	local light: PointLight? = nil
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Name == "StarFlare" then
				table.insert(flares, d)
			end
		elseif d:IsA("PointLight") then
			light = d
		end
	end
	local tier = tonumber(model:GetAttribute("RarityTier")) or 1
	local mutated = model:GetAttribute("Mutation") ~= nil
	local nestRing = findNestRing(model)
	entries[model] = {
		base = model:GetPivot(),
		phase = math.random() * math.pi * 2,
		t = math.random() * 2.5,
		carried = model:GetAttribute("Carried") == true or model:GetAttribute("Grounded") == true,
		tier = tier,
		mutated = mutated,
		beatPeriod = mutated and 2.3 or math.clamp(3.3 - tier * 0.14, 2.2, 3.3),
		flares = flares,
		light = light,
		lightBase = light and light.Brightness or 0,
		nestRing = nestRing,
		ringBaseTrans = nestRing and nestRing.Transparency or 0.55,
	}
end

-- Double-pulse heartbeat envelope (lub-dub wiggle every `period` seconds).
local function heartbeatPulse(t: number, period: number): (number, number)
	local u = t % period
	-- Beat 1 (0.00..0.34s): primary wiggle + tiny lift
	if u < 0.34 then
		local p = u / 0.34
		local env = math.sin(p * math.pi)
		return env * math.sin(p * math.pi * 2), env
	end
	-- Beat 2 (0.42..0.72s): lighter echo beat
	if u >= 0.42 and u < 0.72 then
		local p = (u - 0.42) / 0.30
		local env = math.sin(p * math.pi) * 0.58
		return -env * math.sin(p * math.pi * 2), env
	end
	return 0, 0
end

function EggFX.start()
	for _, inst in CollectionService:GetTagged(TAG) do
		if inst:IsA("Model") then add(inst) end
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(inst)
		if inst:IsA("Model") then add(inst) end
	end)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(inst)
		entries[inst :: Model] = nil
	end)
	RunService.RenderStepped:Connect(function(dt)
		local cam = Workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position or Vector3.zero
		for model, e in entries do
			if not model.Parent then
				entries[model] = nil
			else
				local held = model:GetAttribute("Carried") == true or model:GetAttribute("Grounded") == true
				if held then
					-- The server owns a held or dropped egg's CFrame.
					e.carried = true
				else
					local curPivot = model:GetPivot()
					if e.carried or e.base.Position.Magnitude < 1 or (curPivot.Position - e.base.Position).Magnitude > 1.5 then
						-- Re-anchor to the server's upright grounded nest placement.
						e.base = curPivot
						e.carried = false
						if not e.nestRing or not e.nestRing.Parent then
							e.nestRing = findNestRing(model)
							if e.nestRing then
								e.ringBaseTrans = math.min(e.nestRing.Transparency, 0.75)
							end
						end
					end
					e.t += dt
					if (e.base.Position - camPos).Magnitude < CULL then
						local intensity = (e.mutated and 1.45 or 1.0) * (0.85 + math.min(e.tier, 8) * 0.08)
						local wiggle, lift = heartbeatPulse(e.t, e.beatPeriod)
						if wiggle ~= 0 or lift ~= 0 then
							local tiltRad = math.rad(3.2 * intensity) * wiggle
							local rollRad = math.rad(2.2 * intensity) * wiggle
							local dy = 0.075 * intensity * lift
							model:PivotTo(e.base * CFrame.new(0, dy, 0) * CFrame.Angles(tiltRad, 0, rollRad))
						elseif (curPivot.Position - e.base.Position).Magnitude > 0.002 then
							model:PivotTo(e.base)
						end

						local breath = 0.5 + 0.5 * math.sin(e.t * 2.8 + e.phase)
						local glowBoost = math.clamp(breath * 0.65 + lift * 0.55, 0, 1)
						for _, f in e.flares do
							f.Transparency = 0.55 - glowBoost * 0.45
						end
						if e.light then
							e.light.Brightness = e.lightBase * (0.85 + glowBoost * 0.35)
						end
						if e.nestRing and e.nestRing.Parent and e.nestRing.Transparency < 0.99 then
							local targetTrans = math.clamp(e.ringBaseTrans - glowBoost * (e.mutated and 0.24 or 0.18), 0.12, 0.82)
							e.nestRing.Transparency = targetTrans
						end
					end
				end
			end
		end
	end)
end

return EggFX
