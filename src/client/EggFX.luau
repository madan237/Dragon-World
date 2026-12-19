--!strict
-- Animates celestial nest eggs: a gentle float, a pulsing 4-point star flare,
-- a breathing halo and light. Purely local and cosmetic: the server owns every
-- egg position, and a carried (or grounded/dropped) egg is never moved here.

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
	flares: { BasePart },
	halo: BasePart?,
	light: PointLight?,
	lightBase: number,
}

local entries: { [Model]: Entry } = {}

local function add(model: Model)
	if entries[model] then return end
	local flares: { BasePart } = {}
	local halo: BasePart? = nil
	local light: PointLight? = nil
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Name == "StarFlare" then
				table.insert(flares, d)
			elseif d.Name == "Halo" then
				halo = d
			end
		elseif d:IsA("PointLight") then
			light = d
		end
	end
	entries[model] = {
		base = model:GetPivot(),
		phase = math.random() * math.pi * 2,
		t = 0,
		carried = model:GetAttribute("Carried") == true or model:GetAttribute("Grounded") == true,
		flares = flares,
		halo = halo,
		light = light,
		lightBase = light and light.Brightness or 0,
	}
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
					-- The server owns a held egg's CFrame; when it is set down
					-- again we restart from wherever it landed.
					e.carried = true
				else
					if e.carried then
						e.base = model:GetPivot()
						e.carried = false
					end
					e.t += dt
					if (e.base.Position - camPos).Magnitude < CULL then
						local pulse = 0.5 + 0.5 * math.sin(e.t * 3.2 + e.phase)
						model:PivotTo(e.base * CFrame.new(0, math.sin(e.t * 1.8 + e.phase) * 0.12, 0))
						for _, f in e.flares do
							f.Transparency = 0.55 - pulse * 0.45
						end
						if e.halo then
							e.halo.Transparency = 0.55 + pulse * 0.2
						end
						if e.light then
							e.light.Brightness = e.lightBase * (0.8 + pulse * 0.4)
						end
					end
				end
			end
		end
	end)
end

return EggFX
