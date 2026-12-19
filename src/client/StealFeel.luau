--!strict
-- Steal-run feel: the runner trail, the carried-egg blaze, sprint FOV, the
-- chase alarm + heartbeat and the world-space guard timer. The RUN!! banner,
-- Drop and Bear Trap buttons are HUD; this module owns what happens in the
-- world, on the camera and in the mix.
--
-- Everything is local and fail-inert: no sound or effect can break a run.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Sfx = require(script.Parent.Sfx)
local HatchVFX = require(script.Parent.HatchVFX)

local StealFeel = {}

local localPlayer = Players.LocalPlayer

local carrying = 0
local guardPos: Vector3? = nil
local guardStun = 0
local lastAlarm = 0
local nextHeartbeat = 0
local trail: Trail? = nil
local blaze: Folder? = nil
local fov = 70
local guardGuis: { [string]: BillboardGui } = {}
local guardModels: { [string]: Model? } = {}

local function character(): Model?
	return localPlayer.Character
end

local function rootPart(): BasePart?
	local char = character()
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return root and (root :: BasePart) or nil
end

-- Runner trail + carried-egg blaze -------------------------------------------

local function ensureRunnerFx()
	local hrp = rootPart()
	if not hrp then return end
	if not trail or not trail.Parent then
		local a0 = Instance.new("Attachment")
		a0.Name = "DK_Trail0"
		a0.Position = Vector3.new(0, 1.3, 0.6)
		a0.Parent = hrp
		local a1 = Instance.new("Attachment")
		a1.Name = "DK_Trail1"
		a1.Position = Vector3.new(0, -1.1, 0.6)
		a1.Parent = hrp
		local tr = Instance.new("Trail")
		tr.Name = "DK_RunnerTrail"
		tr.Attachment0 = a0
		tr.Attachment1 = a1
		tr.Color = ColorSequence.new(Color3.fromRGB(150, 232, 255), Color3.fromRGB(64, 148, 255))
		tr.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		tr.Lifetime = 0.4
		tr.MinLength = 0
		tr.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0.2),
		})
		tr.FaceCamera = true
		tr.Enabled = false
		tr.Parent = hrp
		trail = tr
	end
	if not blaze or not blaze.Parent then
		local folder = Instance.new("Folder")
		folder.Name = "DK_CarryBlaze"
		folder.Parent = hrp
		local light = Instance.new("PointLight")
		light.Name = "CarryLight"
		light.Color = Color3.fromRGB(255, 226, 150)
		light.Brightness = 2.6
		light.Range = 17
		light.Shadows = false
		light.Parent = folder
		local att = Instance.new("Attachment")
		att.Name = "CarrySpark"
		att.Position = Vector3.new(0, 3.1, -2.6)
		att.Parent = folder
		local em = Instance.new("ParticleEmitter")
		em.Name = "CarrySparkles"
		em.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		em.Color = ColorSequence.new(Color3.fromRGB(255, 246, 210), Color3.fromRGB(255, 196, 81))
		em.LightEmission = 1
		em.Rate = 26
		em.Lifetime = NumberRange.new(0.4, 0.9)
		em.Speed = NumberRange.new(1, 3.5)
		em.SpreadAngle = Vector2.new(180, 180)
		em.Acceleration = Vector3.new(0, 2.6, 0)
		em.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9),
			NumberSequenceKeypoint.new(0.45, 0.55),
			NumberSequenceKeypoint.new(1, 0),
		})
		em.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(1, 1),
		})
		em.ZOffset = 1
		em.Parent = att
		blaze = folder
	end
end

function StealFeel.setCarry(count: number)
	carrying = math.max(0, math.floor(count))
	if carrying > 0 then
		ensureRunnerFx()
		if trail then trail.Enabled = true end
	else
		if trail then trail.Enabled = false end
		if blaze then
			blaze:Destroy()
			blaze = nil
		end
	end
end

localPlayer.CharacterAdded:Connect(function()
	trail = nil
	blaze = nil
	fov = 70
	if carrying > 0 then
		task.defer(ensureRunnerFx)
	end
end)

-- Sprint FOV: widens with the pile while you sprint, stands down during the
-- hatch cinematic (which owns the camera).
RunService.RenderStepped:Connect(function(dt)
	if HatchVFX.isActive() then return end
	local cam = workspace.CurrentCamera
	local char = character()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local target = 70
	if carrying > 0 and hum then
		local fast = math.clamp((hum.WalkSpeed - Config.WALK_SPEED) / math.max(1, Config.SPRINT_SPEED - Config.WALK_SPEED), 0, 1)
		target = 70 + fast * 6 + math.clamp(carrying * 1.2, 0, 3)
	end
	fov += (target - fov) * math.min(1, dt * 6)
	if cam then cam.FieldOfView = fov end
end)

-- Chase audio: alarm stinger on pursuit, heartbeat accelerating with proximity.
local function chaseAlarm()
	local t = os.clock()
	if t - lastAlarm < 3 then return end
	lastAlarm = t
	Sfx.play("chase_alarm", 0.55)
end

task.spawn(function()
	while true do
		task.wait(0.2)
		local t = os.clock()
		if carrying > 0 and t >= nextHeartbeat then
			local near = 400
			local rp = rootPart()
			if guardPos and rp then near = (guardPos - rp.Position).Magnitude end
			-- A trapped guard is not a threat: the pulse calms right down.
			local urgency = guardStun > 0 and 0.1 or math.clamp(1 - near / 160, 0, 1)
			nextHeartbeat = t + (0.95 - urgency * 0.4)
			Sfx.play("heartbeat", 0.35 + urgency * 0.35)
		end
	end
end)

-- World-space guard timer ----------------------------------------------------

local function findGuardianRoot(nestId: string): BasePart?
	local wild = workspace:FindFirstChild("DK_Wilderness")
	if not wild then return nil end
	local cached = guardModels[nestId]
	if cached and cached.Parent then
		local root = cached:FindFirstChild("GuardianRoot")
		return root and (root :: BasePart) or nil
	end
	for _, d in wild:GetDescendants() do
		if d:IsA("Model") and d.Name == "Nest_" .. nestId then
			guardModels[nestId] = d
			local root = d:FindFirstChild("GuardianRoot")
			return root and (root :: BasePart) or nil
		end
	end
	return nil
end

local function guardGui(nestId: string): BillboardGui?
	local existing = guardGuis[nestId]
	if existing and existing.Parent then return existing end
	local root = findGuardianRoot(nestId)
	if not root then return nil end
	local gui = Instance.new("BillboardGui")
	gui.Name = "DK_GuardTimer"
	gui.Size = UDim2.fromOffset(130, 46)
	gui.StudsOffset = Vector3.new(0, 9, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 320
	gui.Enabled = false
	gui.Adornee = root
	gui.Parent = root
	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.TextScaled = true
	lbl.TextStrokeTransparency = 0.15
	lbl.TextColor3 = Color3.fromRGB(255, 236, 170)
	lbl.Text = ""
	lbl.Parent = gui
	guardGuis[nestId] = gui
	return gui
end

local function updateGuardTimer(nestId: string, stun: number, state: string)
	local gui = guardGui(nestId)
	if not gui then return end
	local lbl = gui:FindFirstChild("Label") :: TextLabel?
	if not lbl then return end
	if stun > 0 then
		lbl.Text = "TRAPPED " .. math.ceil(stun) .. "s"
		lbl.TextColor3 = Color3.fromRGB(150, 225, 255)
		gui.Enabled = true
	elseif state == "pursue" then
		lbl.Text = "!"
		lbl.TextColor3 = Color3.fromRGB(255, 96, 96)
		gui.Enabled = true
	else
		gui.Enabled = false
	end
end

function StealFeel.onEvent(kind: string, payload: any)
	if kind == Net.EV.CARGO then
		if type(payload) == "table" then
			local count = tonumber(payload.count) or (payload.eggs and #payload.eggs) or (payload.egg and 1) or 0
			StealFeel.setCarry(count)
		end
	elseif kind == Net.EV.GUARDIAN then
		if type(payload) == "table" and typeof(payload.position) == "Vector3" then
			guardPos = payload.position
			guardStun = tonumber(payload.stun) or 0
			updateGuardTimer(tostring(payload.nestId), guardStun, tostring(payload.state))
			if payload.state == "pursue" and payload.target == localPlayer.UserId and guardStun <= 0 then
				chaseAlarm()
			end
		end
	end
end

return StealFeel
