--!strict
-- Steal-run feel: two-hand physical egg carry stance, species-tinted runner
-- trail and carry sparkles, sleek low ground return beam straight to the
-- player's own Kingdom pen, strict PlaceEggPrompt gating on own pen only,
-- sprint FOV, bright species-tinted escape rim vignette, Juice impacts,
-- AudioSpatial 3D cues + chase tension, and world-space guard timer.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Eggs = require(Shared.Eggs)
local Net = require(Shared.Net)
local Sfx = require(script.Parent.Sfx)
local AudioSpatial = require(script.Parent.AudioSpatial)
local Juice = require(script.Parent.Juice)
local HatchVFX = require(script.Parent.HatchVFX)
local Vfx = require(script.Parent.Vfx)

local StealFeel = {}

local localPlayer = Players.LocalPlayer

local carrying = 0
local safeCleared = false
local chasing = false
local hasUnplacedEggs = false
local carryColor = Color3.fromRGB(255, 210, 96)
local CHASE_RED = Color3.fromRGB(255, 58, 52)
local guardPos: Vector3? = nil
local guardStun = 0
local lastAlarm = 0
local nextHeartbeat = 0
local trail: Trail? = nil
local blaze: Folder? = nil
local returnBeam: Beam? = nil
local returnStart: Attachment? = nil
local returnEnd: Attachment? = nil
local escapeGui: ScreenGui? = nil
local escapeStrokes: { UIStroke } = {}
local stealStreak = 0
local heatGui: BillboardGui? = nil
local heatLabel: TextLabel? = nil
local heatStroke: UIStroke? = nil
local fov = 70
local fovPunch = 0
local guardGuis: { [string]: BillboardGui } = {}

local function punchFov(deg: number)
	fovPunch = math.clamp(fovPunch + deg, 0, 6)
end

local function spawnWorldPopup(pos: Vector3, text: string, color: Color3)
	local host = Instance.new("Part")
	host.Name = "DK_WorldPopup"
	host.Anchored = true
	host.CanCollide = false
	host.CanQuery = false
	host.CanTouch = false
	host.Transparency = 1
	host.Size = Vector3.new(0.2, 0.2, 0.2)
	host.CFrame = CFrame.new(pos + Vector3.new(0, 3.2, 0))
	host.Parent = workspace

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(230, 36)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 95
	bb.Adornee = host
	bb.Parent = host

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.BorderSizePixel = 0
	lbl.Font = Enum.Font.GothamBlack
	lbl.TextSize = 16
	lbl.TextColor3 = color
	lbl.TextStrokeTransparency = 0.15
	lbl.TextStrokeColor3 = Color3.fromRGB(16, 14, 24)
	lbl.Text = text
	lbl.Parent = bb

	TweenService:Create(host, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = CFrame.new(pos + Vector3.new(0, 6.8, 0)),
	}):Play()
	TweenService:Create(lbl, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(host, 1.25)
end
local guardModels: { [string]: Model? } = {}
local lastPromptCheck = 0

local function character(): Model?
	return localPlayer.Character
end

local function rootPart(): BasePart?
	local char = character()
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return root and (root :: BasePart) or nil
end

local function findOwnPenPart(): BasePart?
	local hub = workspace:FindFirstChild("DK_Hub_Structures")
	if not hub then return nil end
	local plots = hub:FindFirstChild("Kingdoms")
	if not plots then return nil end
	for _, plotModel in plots:GetChildren() do
		if plotModel:GetAttribute("OwnerUserId") == localPlayer.UserId then
			local post = plotModel:FindFirstChild("EggPenPost")
			if post and post:IsA("BasePart") then
				return post
			end
		end
	end
	return nil
end

local function syncPenPrompts()
	local hub = workspace:FindFirstChild("DK_Hub_Structures")
	if not hub then return end
	local plots = hub:FindFirstChild("Kingdoms")
	if not plots then return end
	local canPlace = carrying > 0 or hasUnplacedEggs
	for _, plotModel in plots:GetChildren() do
		local isMine = plotModel:GetAttribute("OwnerUserId") == localPlayer.UserId
		local post = plotModel:FindFirstChild("EggPenPost")
		if post then
			local prompt = post:FindFirstChild("PlaceEggPrompt")
			if prompt and prompt:IsA("ProximityPrompt") then
				prompt.Enabled = isMine and canPlace
			end
		end
	end
end

-- Bright species-matched rim vignette (never dims the screen) ----------------

local function ensureEscapeRim()
	if escapeGui and escapeGui.Parent then return end
	local pg = localPlayer:FindFirstChild("PlayerGui")
	if not pg then return end
	local gui = Instance.new("ScreenGui")
	gui.Name = "DK_EscapeRim"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4
	gui.Enabled = false
	gui.Parent = pg

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 14
	stroke.Transparency = 0.72
	stroke.Color = carryColor
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	escapeGui = gui
	escapeStrokes = { stroke }
end

-- Runner trail + carried-egg blaze + return beam -----------------------------

local function destroyReturnBeam()
	if returnBeam then
		returnBeam:Destroy()
		returnBeam = nil
	end
	if returnStart then
		returnStart:Destroy()
		returnStart = nil
	end
	if returnEnd then
		returnEnd:Destroy()
		returnEnd = nil
	end
end

local function ensureReturnBeam()
	local hrp = rootPart()
	local pen = findOwnPenPart()
	if not hrp or not pen then
		if returnBeam then returnBeam.Enabled = false end
		return
	end
	if returnStart and returnStart.Parent ~= hrp then
		returnStart:Destroy()
		returnStart = nil
	end
	if not returnStart then
		local a0 = Instance.new("Attachment")
		a0.Name = "DK_ReturnStart"
		a0.Position = Vector3.new(0, -2.2, 0)
		a0.Parent = hrp
		returnStart = a0
	end
	if returnEnd and returnEnd.Parent ~= pen then
		returnEnd:Destroy()
		returnEnd = nil
	end
	if not returnEnd then
		local a1 = Instance.new("Attachment")
		a1.Name = "DK_ReturnEnd"
		a1.Position = Vector3.new(0, 0.4, 0)
		a1.Parent = pen
		returnEnd = a1
	end
	if not returnBeam or not returnBeam.Parent then
		local b = Instance.new("Beam")
		b.Name = "DK_ReturnPenBeam"
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Width0 = 0.34
		b.Width1 = 0.52
		b.TextureSpeed = 2.4
		b.TextureLength = 4
		b.FaceCamera = true
		b.CurveSize0 = 0.5
		b.CurveSize1 = 0.5
		b.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.85, 0.2),
			NumberSequenceKeypoint.new(1, 0.45),
		})
		b.Parent = hrp
		returnBeam = b
	end
	if returnBeam then
		returnBeam.Color = ColorSequence.new(carryColor, Color3.fromRGB(112, 236, 176))
		returnBeam.Attachment0 = returnStart
		returnBeam.Attachment1 = returnEnd
		returnBeam.Enabled = true
	end
end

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
		tr.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.12),
			NumberSequenceKeypoint.new(1, 1),
		})
		tr.Lifetime = 0.42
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
	if trail then
		trail.Color = ColorSequence.new(carryColor:Lerp(Color3.new(1, 1, 1), 0.25), carryColor)
	end
	if not blaze or not blaze.Parent then
		local folder = Instance.new("Folder")
		folder.Name = "DK_CarryBlaze"
		folder.Parent = hrp
		local light = Instance.new("PointLight")
		light.Name = "CarryLight"
		light.Color = carryColor
		light.Brightness = 2.2
		light.Range = 16
		light.Shadows = false
		light.Parent = folder
		local att = Instance.new("Attachment")
		att.Name = "CarrySpark"
		att.Position = Vector3.new(0, 0.35, -2.05)
		att.Parent = folder
		local em = Instance.new("ParticleEmitter")
		em.Name = "CarrySparkles"
		em.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		em.Color = ColorSequence.new(Color3.new(1, 1, 1):Lerp(carryColor, 0.35), carryColor)
		em.LightEmission = 1
		em.Rate = 22
		em.Lifetime = NumberRange.new(0.4, 0.85)
		em.Speed = NumberRange.new(1, 3.2)
		em.SpreadAngle = Vector2.new(160, 160)
		em.Acceleration = Vector3.new(0, 2.2, 0)
		em.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.75),
			NumberSequenceKeypoint.new(0.45, 0.45),
			NumberSequenceKeypoint.new(1, 0),
		})
		em.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.08),
			NumberSequenceKeypoint.new(1, 1),
		})
		em.ZOffset = 1
		em.Parent = att
		blaze = folder
	else
		local light = blaze:FindFirstChild("CarryLight") :: PointLight?
		if light then light.Color = carryColor end
		local att = blaze:FindFirstChild("CarrySpark")
		local em = att and att:FindFirstChild("CarrySparkles") :: ParticleEmitter?
		if em then
			em.Color = ColorSequence.new(Color3.new(1, 1, 1):Lerp(carryColor, 0.35), carryColor)
		end
	end
end

local function updateHeatCue()
	if carrying <= 0 then
		if heatGui then heatGui.Enabled = false end
		return
	end
	local char = character()
	local anchor = (char and char:FindFirstChild("Head") :: BasePart?) or rootPart()
	if not anchor then return end
	if not heatGui or heatGui.Parent ~= anchor then
		if heatGui then heatGui:Destroy() end
		local bb = Instance.new("BillboardGui")
		bb.Name = "DK_HeatCue"
		bb.Size = UDim2.fromOffset(148, 28)
		bb.StudsOffset = Vector3.new(0, 2.8, 0)
		bb.AlwaysOnTop = false
		bb.MaxDistance = 70
		bb.Adornee = anchor
		bb.Parent = anchor
		local pill = Instance.new("Frame")
		pill.Size = UDim2.fromScale(1, 1)
		pill.BackgroundColor3 = Color3.fromRGB(18, 16, 26)
		pill.BackgroundTransparency = 0.18
		pill.BorderSizePixel = 0
		pill.Parent = bb
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 14)
		corner.Parent = pill
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = Color3.fromRGB(255, 208, 92)
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = pill
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.BorderSizePixel = 0
		lbl.Font = Enum.Font.GothamBlack
		lbl.TextSize = 12
		lbl.TextColor3 = Color3.fromRGB(255, 238, 178)
		lbl.Text = ""
		lbl.Parent = pill
		heatGui = bb
		heatLabel = lbl
		heatStroke = stroke
	end
	if heatGui and heatLabel and heatStroke then
		local accent: Color3
		local text: string
		if safeCleared then
			accent = Color3.fromRGB(112, 244, 178)
			text = stealStreak > 0 and ("SAFE · STREAK x" .. stealStreak) or "SAFE · RUN TO PEN"
		elseif carrying >= 2 then
			accent = Color3.fromRGB(255, 118, 96)
			text = stealStreak > 0 and ("HIGH HEAT x" .. stealStreak .. " · " .. carrying .. " EGGS") or ("HIGH HEAT · " .. carrying .. " EGGS")
		else
			accent = Color3.fromRGB(255, 208, 92)
			text = stealStreak > 0 and ("HOT STREAK x" .. stealStreak) or "HOT RUN · ESCAPE!"
		end
		heatLabel.Text = text
		heatLabel.TextColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.25)
		heatStroke.Color = accent
		-- The HUD's RUN!! card owns the chase; show this pill only once safe.
		heatGui.Enabled = safeCleared
	end
end

local function clearChaseState()
	chasing = false
	guardPos = nil
	guardStun = 0
	if escapeGui then escapeGui.Enabled = false end
	AudioSpatial.setChaseTension(0)
end

function StealFeel.setCarry(count: number, speciesColor: Color3?, isSafe: boolean?)
	carrying = math.max(0, math.floor(count))
	safeCleared = isSafe == true
	if speciesColor then
		carryColor = speciesColor
	end
	syncPenPrompts()
	updateHeatCue()
	if carrying > 0 then
		ensureRunnerFx()
		ensureReturnBeam()
		ensureEscapeRim()
		if trail then trail.Enabled = true end
		if safeCleared then
			clearChaseState()
		elseif escapeGui then
			escapeGui.Enabled = true
			for _, st in escapeStrokes do
				st.Color = chasing and CHASE_RED or carryColor
				st.Thickness = chasing and 16 or 12
			end
		end
	else
		if trail then trail.Enabled = false end
		if blaze then
			blaze:Destroy()
			blaze = nil
		end
		destroyReturnBeam()
		clearChaseState()
	end
end

localPlayer.CharacterAdded:Connect(function()
	trail = nil
	blaze = nil
	heatGui = nil
	heatLabel = nil
	heatStroke = nil
	destroyReturnBeam()
	clearChaseState()
	fov = 70
	fovPunch = 0
	if carrying > 0 then
		task.defer(function()
			ensureRunnerFx()
			ensureReturnBeam()
			updateHeatCue()
		end)
	end
end)

-- Two-hand egg carry stance (R15 & R6 compatible) ----------------------------
RunService.Stepped:Connect(function()
	if carrying <= 0 then return end
	local char = character()
	if not char then return end
	local rightUpper = char:FindFirstChild("RightUpperArm")
	local leftUpper = char:FindFirstChild("LeftUpperArm")
	local rShoulder = rightUpper and rightUpper:FindFirstChild("RightShoulder")
	local lShoulder = leftUpper and leftUpper:FindFirstChild("LeftShoulder")
	if rShoulder and rShoulder:IsA("Motor6D") then
		rShoulder.Transform = CFrame.Angles(math.rad(68), math.rad(-18), math.rad(-12))
	end
	if lShoulder and lShoulder:IsA("Motor6D") then
		lShoulder.Transform = CFrame.Angles(math.rad(68), math.rad(18), math.rad(12))
	end
	local torso = char:FindFirstChild("Torso")
	if torso then
		local rs = torso:FindFirstChild("Right Shoulder")
		local ls = torso:FindFirstChild("Left Shoulder")
		if rs and rs:IsA("Motor6D") then
			rs.Transform = CFrame.Angles(0, 0, math.rad(68))
		end
		if ls and ls:IsA("Motor6D") then
			ls.Transform = CFrame.Angles(0, 0, math.rad(-68))
		end
	end
end)

-- Auto-hide nearby world billboards whenever any ProximityPrompt is shown so
-- world labels never overlap prompts or top HUD pills, and gate wild/dropped
-- egg prompts clearly when carrying is at max capacity.
local hiddenBillboards: { [BillboardGui]: boolean } = {}
local activePrompts = 0

-- Keep default ProximityPrompt cards right of the left icon rail and above the
-- bottom carry controls. Only prompts currently shown are tracked.
local shownPrompts: { [ProximityPrompt]: Vector2 } = {}
local PROMPT_MIN_X = 186
local PROMPT_HALF_H = 40

local function promptWorldPos(prompt: ProximityPrompt): Vector3?
	local anchor = prompt.Parent
	if not anchor then return nil end
	if anchor:IsA("BasePart") then
		return anchor.Position
	elseif anchor:IsA("Attachment") then
		return anchor.WorldPosition
	elseif anchor:IsA("Model") then
		return anchor:GetPivot().Position
	end
	return nil
end

local function placePrompts()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local bottomReserve = carrying > 0 and 170 or 80
	local lowestY = cam.ViewportSize.Y - bottomReserve - PROMPT_HALF_H
	for prompt, base in shownPrompts do
		local pos = promptWorldPos(prompt)
		if not pos then continue end
		local screen = cam:WorldToViewportPoint(pos)
		if screen.Z <= 0 then continue end
		-- UIOffset: +X moves the card right, +Y moves it up.
		local push = math.max(0, PROMPT_MIN_X - (screen.X + base.X))
		local lift = math.max(0, (screen.Y - base.Y) - lowestY)
		local wanted = base + Vector2.new(math.round(push), math.round(lift))
		if prompt.UIOffset ~= wanted then
			prompt.UIOffset = wanted
		end
	end
end

local function restorePromptBillboards()
	for bb in pairs(hiddenBillboards) do
		if bb and bb.Parent then
			bb.Enabled = true
		end
	end
	table.clear(hiddenBillboards)
end

ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt)
	activePrompts += 1
	shownPrompts[prompt] = shownPrompts[prompt] or prompt.UIOffset
	if carrying >= Config.STOLEN_EGG_STACK_MAX and (prompt.Name == "StealPrompt" or prompt.Name == "PickupPrompt" or prompt.ActionText == "Steal Egg" or prompt.ActionText == "Grab Egg") then
		if not prompt:GetAttribute("OrigActionText") then
			prompt:SetAttribute("OrigActionText", prompt.ActionText)
		end
		prompt.ActionText = "BAG FULL"
	else
		local orig = prompt:GetAttribute("OrigActionText")
		if type(orig) == "string" and prompt.ActionText == "BAG FULL" then
			prompt.ActionText = orig
		end
	end
	local anchor = prompt.Parent
	local pos: Vector3? = nil
	if anchor and anchor:IsA("BasePart") then
		pos = anchor.Position
	elseif anchor and anchor:IsA("Attachment") then
		pos = anchor.WorldPosition
	end
	if not pos then return end
	local hrp = rootPart()
	local checkPos = hrp and hrp.Position or pos
	local pg = localPlayer:FindFirstChildOfClass("PlayerGui")
	local roots: { Instance } = { workspace }
	if pg then table.insert(roots, pg) end
	for _, container in roots do
		for _, child in container:GetChildren() do
			if child:IsA("BillboardGui") and child.Enabled and not hiddenBillboards[child] then
				local ad = child.Adornee
				local bPos = (ad and ad:IsA("BasePart") and ad.Position) or nil
				if not bPos or (bPos - checkPos).Magnitude <= 55 then
					child.Enabled = false
					hiddenBillboards[child] = true
				end
			end
		end
	end
	local searchModel = anchor and anchor.Parent
	if searchModel then
		for _, d in searchModel:GetDescendants() do
			if d:IsA("BillboardGui") and d.Enabled and not hiddenBillboards[d] then
				d.Enabled = false
				hiddenBillboards[d] = true
			end
		end
	end
end)

ProximityPromptService.PromptHidden:Connect(function(prompt: ProximityPrompt)
	local orig = prompt:GetAttribute("OrigActionText")
	if type(orig) == "string" and carrying < Config.STOLEN_EGG_STACK_MAX then
		prompt.ActionText = orig
	end
	local baseOffset = shownPrompts[prompt]
	if baseOffset then
		prompt.UIOffset = baseOffset
		shownPrompts[prompt] = nil
	end
	activePrompts = math.max(0, activePrompts - 1)
	if activePrompts == 0 then
		restorePromptBillboards()
	end
end)

-- Sprint FOV + return beam refresh + prompt gating ---------------------------
RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	if now - lastPromptCheck >= 0.4 then
		lastPromptCheck = now
		syncPenPrompts()
		if carrying > 0 then
			ensureReturnBeam()
		end
	end
	if escapeGui and escapeGui.Enabled then
		local pulse = if chasing
			then (0.42 + math.sin(now * 9.5) * 0.22)
			else (0.64 + math.sin(now * 5.5) * 0.14)
		for _, st in escapeStrokes do
			st.Color = chasing and CHASE_RED or carryColor
			st.Thickness = chasing and 16 or 12
			st.Transparency = pulse
		end
	end
	placePrompts()
	if HatchVFX.isActive() then return end
	local cam = workspace.CurrentCamera
	local char = character()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local target = 70
	local dashActive = localPlayer:GetAttribute("DashActive") == true
	if hum and hum.MoveDirection.Magnitude > 0.05 then
		local fast = math.clamp((hum.WalkSpeed - Config.WALK_SPEED) / math.max(1, Config.SPRINT_SPEED - Config.WALK_SPEED), 0, 1)
		local carryBonus = carrying > 0 and math.clamp(carrying * 0.8, 0, 2) or 0
		target = math.clamp(70 + fast * 8 + carryBonus, 70, 80)
	end
	if dashActive then
		target = math.max(target, 78) + 2
	end
	fov += (target - fov) * (1 - math.exp(-dt * (dashActive and 12 or 8)))
	if fovPunch > 0.02 then
		fovPunch *= math.exp(-dt * 11)
	else
		fovPunch = 0
	end
	if cam then cam.FieldOfView = math.clamp(fov + fovPunch, 70, 88) end
end)

-- Chase audio: alarm stinger on pursuit, heartbeat accelerating with proximity.
local function chaseAlarm()
	local t = os.clock()
	if t - lastAlarm < 3 then return end
	lastAlarm = t
	Sfx.play("chase_alarm", 0.58)
end

task.spawn(function()
	while true do
		task.wait(0.2)
		local t = os.clock()
		if carrying > 0 and not safeCleared and t >= nextHeartbeat then
			local near = 400
			local rp = rootPart()
			if guardPos and rp then near = (guardPos - rp.Position).Magnitude end
			local urgency = guardStun > 0 and 0.1 or math.clamp(1 - near / 160, 0, 1)
			AudioSpatial.setChaseTension(urgency * 0.85)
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
	local targetName = "Nest_" .. nestId
	for _, child in wild:GetChildren() do
		local nest = (child:IsA("Model") and child.Name == targetName) and child or child:FindFirstChild(targetName)
		if nest and nest:IsA("Model") then
			guardModels[nestId] = nest
			local root = nest:FindFirstChild("GuardianRoot")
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
	lbl.BorderSizePixel = 0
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
	if kind == Net.EV.SNAPSHOT and type(payload) == "table" and type(payload.profile) == "table" then
		local eggs = payload.profile.eggs or {}
		local unplaced = false
		for _, egg in eggs do
			if not egg.placed then
				unplaced = true
				break
			end
		end
		hasUnplacedEggs = unplaced
		syncPenPrompts()
	elseif kind == Net.EV.CARGO then
		if type(payload) == "table" then
			if type(payload.streak) == "number" then
				stealStreak = math.max(0, math.floor(payload.streak))
			end
			local count = tonumber(payload.count) or (payload.eggs and #payload.eggs) or (payload.egg and 1) or 0
			local color: Color3? = nil
			if type(payload.eggs) == "table" and #payload.eggs > 0 then
				local lastEgg = payload.eggs[#payload.eggs]
				if type(lastEgg) == "table" and type(lastEgg.speciesId) == "string" then
					color = Eggs.design(lastEgg.speciesId).accentColor
				end
			end
			StealFeel.setCarry(count, color, payload.safe == true)
		end
	elseif kind == Net.EV.GUARDIAN then
		if type(payload) == "table" and typeof(payload.position) == "Vector3" then
			guardPos = payload.position
			guardStun = tonumber(payload.stun) or 0
			local st = tostring(payload.state)
			updateGuardTimer(tostring(payload.nestId), guardStun, st)
			local targetingMe = payload.target == localPlayer.UserId
			if (st == "wake" or st == "pursue") and targetingMe and guardStun <= 0 and not safeCleared then
				local wasChasing = chasing
				chasing = true
				ensureEscapeRim()
				if escapeGui then escapeGui.Enabled = true end
				chaseAlarm()
				if st == "wake" and not wasChasing then
					Juice.shake(0.32, 2.2)
					Vfx.flash(CHASE_RED, 0.84, 0.28)
				end
			elseif (st == "return" or st == "sleep") and (targetingMe or payload.target == nil) then
				chasing = false
			end
		end
	elseif kind == Net.EV.FX and type(payload) == "table" then
		local fxKind = payload.kind
		local pos = typeof(payload.position) == "Vector3" and payload.position or nil
		if fxKind == "egg_grab" then
			Juice.shake(0.36, 2.5)
			Juice.hitstop(0.055)
			Juice.chromaticFlash(0.42, 0.15)
			Juice.rumble(0.45, 0.18)
			punchFov(4.6)
			local hrp = rootPart()
			local popPos = pos or (hrp and hrp.Position) or nil
			if popPos then
				local grabCount = math.max(1, math.floor(tonumber(payload.count) or carrying or 1))
				local grabLabel = grabCount >= 2 and ("STOLEN! x" .. tostring(grabCount) .. " EGGS · RUN!") or "STOLEN! RUN!"
				spawnWorldPopup(popPos + Vector3.new(0, 1.2, 0), grabLabel, Color3.fromRGB(255, 224, 96))
				Vfx.ring(popPos + Vector3.new(0, 0.35, 0), carryColor, 3.4, { duration = 0.45, grow = 2.8, thickness = 0.28 })
				Vfx.ring(popPos + Vector3.new(0, 1.15, 0), Color3.fromRGB(255, 236, 150), 2.4, { duration = 0.52, grow = 3.6, thickness = 0.22 })
				Vfx.burst(popPos + Vector3.new(0, 1.0, 0), carryColor, {
					count = 22,
					speedMin = 6,
					speedMax = 16,
					size = 0.82,
					lifetime = 0.52,
					drag = 1.5,
				})
			end
			if pos then
				AudioSpatial.playAt("steal_whoosh", pos, { volume = 0.85, attenuationCurve = "NearField" })
			else
				Sfx.play("steal_whoosh", 0.85)
			end
		elseif fxKind == "guardian_roar" and pos then
			AudioSpatial.playAt("dragon_roar", pos, { volume = 0.95, attenuationCurve = "BossRoar" })
			local hrp = rootPart()
			if hrp and (hrp.Position - pos).Magnitude < 120 then
				Juice.shake(0.45, 2.0)
				Juice.rumble(0.5, 0.22)
				if carrying > 0 and not safeCleared then
					chasing = true
					ensureEscapeRim()
					if escapeGui then escapeGui.Enabled = true end
					Vfx.flash(CHASE_RED, 0.84, 0.28)
				end
			end
		elseif fxKind == "guardian_stomp" and pos then
			local hrp = rootPart()
			if hrp then
				local d = (hrp.Position - pos).Magnitude
				if d < 90 then
					Juice.shake(math.clamp(1 - d / 90, 0.1, 0.5), 3.0)
					if d < 32 then
						Juice.spawnFractureBurst(CFrame.new(pos), carryColor)
					end
				end
			end
		elseif fxKind == "safe_relief" and payload.userId == localPlayer.UserId then
			safeCleared = true
			clearChaseState()
			updateHeatCue()
			Vfx.flash(Color3.fromRGB(112, 248, 186), 0.72, 0.38)
			local hrp = rootPart()
			local popPos = pos or (hrp and hrp.Position) or nil
			if popPos then
				spawnWorldPopup(popPos, "ESCAPED!", Color3.fromRGB(118, 250, 188))
				AudioSpatial.playAt("reward", popPos, { volume = 0.85, attenuationCurve = "NearField" })
			else
				Sfx.play("reward", 0.85)
			end
		elseif fxKind == "egg_drop" then
			if payload.userId == nil or payload.userId == localPlayer.UserId then
				clearChaseState()
				if payload.reason == "caught" then
					stealStreak = 0
				end
				updateHeatCue()
			end
		elseif fxKind == "egg_placed" and pos then
			local isMe = payload.userId == nil or payload.userId == localPlayer.UserId
			if isMe then
				if type(payload.streak) == "number" then
					stealStreak = math.max(0, math.floor(payload.streak))
				else
					stealStreak += 1
				end
				updateHeatCue()
				local streakMult = tonumber(payload.streakMult) or 1
				if streakMult > 1.01 then
					local pct = math.floor((streakMult - 1) * 100 + 0.5)
					local bonusGold = math.floor(tonumber(payload.bonusGold) or 0)
					local label = bonusGold > 0
						and string.format("+%d%% STREAK BONUS · +%d GOLD", pct, bonusGold)
						or string.format("+%d%% STREAK BONUS", pct)
					spawnWorldPopup(pos, label, Color3.fromRGB(255, 224, 96))
				end
			end
			Juice.shake(0.22, 3.0)
			Juice.rumble(0.28, 0.14)
			punchFov(3.5)
			Vfx.ring(pos + Vector3.new(0, 0.35, 0), Color3.fromRGB(120, 245, 178), 3.6, { duration = 0.55, grow = 2.8, thickness = 0.28 })
			Vfx.burst(pos + Vector3.new(0, 1.2, 0), Color3.fromRGB(255, 226, 128), {
				count = 16,
				speedMin = 4,
				speedMax = 12,
				size = 0.7,
				lifetime = 0.55,
				drag = 1.8,
			})
			AudioSpatial.playAt("reward", pos, { volume = 0.9, attenuationCurve = "NearField" })
		elseif fxKind == "egg_warm" and pos then
			local isMe = payload.userId == nil or payload.userId == localPlayer.UserId
			if isMe then
				Juice.shake(0.14, 2.6)
				punchFov(2.0)
				local shaved = math.floor(tonumber(payload.shaved) or 2)
				local luckPct = math.floor((tonumber(payload.luckBonus) or 0) * 100 + 0.5)
				spawnWorldPopup(pos, string.format("-%ds · +%d%% LUCK", shaved, luckPct), Color3.fromRGB(255, 206, 98))
			end
			Vfx.ring(pos + Vector3.new(0, 0.4, 0), Color3.fromRGB(255, 184, 72), 2.6, { duration = 0.45, grow = 2.4, thickness = 0.22 })
			Vfx.burst(pos + Vector3.new(0, 1.1, 0), Color3.fromRGB(255, 204, 96), {
				count = 12,
				speedMin = 3,
				speedMax = 9,
				size = 0.65,
				lifetime = 0.48,
				drag = 2.0,
			})
			AudioSpatial.playAt("reward", pos, { volume = 0.65, attenuationCurve = "NearField" })
		end
	end
end

return StealFeel
