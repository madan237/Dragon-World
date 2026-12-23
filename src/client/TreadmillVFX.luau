--!strict
-- Client treadmill visuals, driven by the server-published "TreadmillSpeed"
-- player attribute (never hardcoded): on-screen speed lines, dust + fire
-- trails at the feet, and a faster run-animation pace while training.
-- Everything is created on demand and torn down when speed drops to 0 or the
-- character respawns.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Sfx = require(script.Parent.Sfx)

local localPlayer = Players.LocalPlayer
local VFX = Config.VFX

local DUST_TEX = "rbxasset://textures/particles/smoke_main.dds"
local FIRE_TEX = "rbxasset://textures/particles/fire_main.dds"

local TreadmillVFX = {}

local speed = 0
local strideAcc = 0
local strideCount = 0
local linesGui: ScreenGui? = nil
local lines: { Frame } = {}
local lineConn: RBXScriptConnection? = nil
local paceConn: RBXScriptConnection? = nil
local connectPace: () -> ()
local trails: { Trail } = {}
local footAtts: { Attachment } = {}
local footConns: { RBXScriptConnection } = {}

local function spawnSpdPopup(char: Model, gainLabel: string)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end
	local bb = Instance.new("BillboardGui")
	bb.Name = "DK_SpdPop"
	bb.Size = UDim2.fromOffset(92, 30)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 70
	bb.StudsOffsetWorldSpace = Vector3.new((math.random() - 0.5) * 3.0, 2.2 + math.random() * 0.8, (math.random() - 0.5) * 2.0)
	bb.Adornee = root
	bb.Parent = root
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = gainLabel
	lbl.TextColor3 = Color3.fromRGB(110, 245, 255)
	lbl.TextStrokeColor3 = Color3.fromRGB(18, 28, 42)
	lbl.TextStrokeTransparency = 0.15
	lbl.TextScaled = true
	lbl.Parent = bb
	local targetOffset = bb.StudsOffsetWorldSpace + Vector3.new(0, 3.2, 0)
	TweenService:Create(bb, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffsetWorldSpace = targetOffset }):Play()
	TweenService:Create(lbl, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(0.68, function()
		if bb.Parent then bb:Destroy() end
	end)
end

-- Speed lines --------------------------------------------------------------

local function stopLines()
	if lineConn then lineConn:Disconnect(); lineConn = nil end
	for _, f in lines do f:Destroy() end
	lines = {}
	if linesGui then linesGui:Destroy(); linesGui = nil end
end

local function startLines()
	if linesGui then return end
	local gui = Instance.new("ScreenGui")
	gui.Name = "DK_SpeedLines"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	linesGui = gui

	local w = gui.AbsoluteSize.X > 0 and gui.AbsoluteSize.X or 1200
	for _ = 1, VFX.TREADMILL_LINES do
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0, 0.5)
		f.Size = UDim2.fromOffset(60 + math.random() * 90, 2)
		-- Seed the offset X (the driver moves Position.X.Offset); a scale-based
		-- seed reads back as Offset 0 and collapses every line to the left edge.
		local yScale = 0.18 + math.random() * 0.64
		f.Position = UDim2.new(0, math.random() * w, yScale, 0)
		f.BackgroundColor3 = Color3.fromRGB(210, 245, 255)
		f.BackgroundTransparency = 0.35 + math.random() * 0.3
		f.BorderSizePixel = 0
		f:SetAttribute("yScale", yScale)
		f.Parent = gui
		table.insert(lines, f)
	end

	lineConn = RunService.Heartbeat:Connect(function(dt: number)
		local guiSize = linesGui and linesGui.AbsoluteSize
		if not guiSize or guiSize.X <= 0 then return end
		local pace = VFX.TREADMILL_LINE_SPEED * (speed / 6)
		for _, f in lines do
			local x = f.Position.X.Offset + pace * dt * (0.6 + f.Size.X.Offset / 150)
			local yScale = f:GetAttribute("yScale") or 0.5
			if x > guiSize.X + 40 then
				x = -f.Size.X.Offset - math.random() * 80
				yScale = 0.18 + math.random() * 0.64
				f:SetAttribute("yScale", yScale)
				f.BackgroundTransparency = 0.35 + math.random() * 0.3
			end
			f.Position = UDim2.new(0, x, yScale, 0)
		end
	end)
end

-- Foot trails --------------------------------------------------------------

local function clearTrails()
	for _, c in footConns do c:Disconnect() end
	footConns = {}
	for _, t in trails do
		if t.Parent then t:Destroy() end
	end
	trails = {}
	for _, a in footAtts do
		if a.Parent then a:Destroy() end
	end
	footAtts = {}
end

local function makeTrail(foot: BasePart, color: ColorSequence, lightEmission: number, tex: string)
	local up = Instance.new("Attachment")
	up.Position = Vector3.new(0, 0.7, 0)
	up.Parent = foot
	local down = Instance.new("Attachment")
	down.Position = Vector3.new(0, -0.6, 0.3)
	down.Parent = foot
	table.insert(footAtts, up)
	table.insert(footAtts, down)

	local trail = Instance.new("Trail")
	trail.Attachment0 = up
	trail.Attachment1 = down
	trail.Color = color
	trail.Lifetime = 0.4
	trail.LightEmission = lightEmission
	trail.Texture = tex
	trail.Enabled = speed > 0
	trail.Parent = foot
	table.insert(trails, trail)
end

local RUN_ANIM_R15 = "rbxassetid://507767714"
local RUN_ANIM_R6 = "rbxassetid://180426354"
local runAnim: Animation? = nil
local runTrack: AnimationTrack? = nil

-- Run in place on the belt: the server holds WalkSpeed at 0 while training, so
-- the default animate script never plays its run loop. This Movement-priority
-- track overrides the idle pose and speeds up with the treadmill tier.
local function stopRunTrack()
	if runTrack then
		local t = runTrack
		runTrack = nil
		pcall(function() t:Stop(0.15) end)
	end
	if runAnim then runAnim:Destroy(); runAnim = nil end
end

local function startRunTrack(char: Model)
	stopRunTrack()
	local hum = char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not hum or not animator then return end
	local anim = Instance.new("Animation")
	anim.AnimationId = (hum.RigType == Enum.HumanoidRigType.R15) and RUN_ANIM_R15 or RUN_ANIM_R6
	local ok, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	if not ok or not track then
		anim:Destroy()
		return
	end
	runAnim = anim
	runTrack = track
	track.Looped = true
	track.Priority = Enum.AnimationPriority.Movement
	track:Play(0.12)
end

local function applyCharacter(char: Model)
	clearTrails()
	local humanoid = char:WaitForChild("Humanoid", 8)
	if not humanoid then return end
	-- R15 limb parts can arrive slightly after the Humanoid, so wait for them.
	for _, name in { "LeftFoot", "RightFoot" } do
		local foot = char:FindFirstChild(name) or char:WaitForChild(name, 4)
		if foot and foot:IsA("BasePart") then
			makeTrail(foot, ColorSequence.new(Color3.fromRGB(150, 130, 100), Color3.fromRGB(90, 80, 70)), 0, DUST_TEX)
			makeTrail(foot, ColorSequence.new(Color3.fromRGB(255, 170, 60), Color3.fromRGB(255, 90, 20)), 0.8, FIRE_TEX)
		else
			warn("[TreadmillVFX] foot part missing on " .. char:GetFullName() .. ": " .. name)
		end
	end
	for _, t in trails do t.Enabled = speed > 0 end
	if speed > 0 then
		startRunTrack(char)
		connectPace()
	end
end

-- Attribute wiring ---------------------------------------------------------

-- Run-animation pace scales with the treadmill speed attribute. Connected
-- whenever training is active (re-connected after every pause, not just on
-- character spawn) and disconnected when speed drops to 0.
function connectPace()
	if paceConn then return end
	strideAcc = 0
	strideCount = 0
	paceConn = RunService.Heartbeat:Connect(function(dt: number)
		if speed <= 0 then return end
		local char = localPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hum then return end
		local scale = math.clamp(1 + speed / 16, 1, 2.2)
		if not runTrack or not runTrack.IsPlaying then
			startRunTrack(char)
		end
		if runTrack then runTrack:AdjustSpeed(scale) end
		for _, track in hum:GetPlayingAnimationTracks() do
			local n = string.lower(track.Animation.Name)
			if string.find(n, "run") or string.find(n, "walk") or string.find(n, "sprint") then
				track:AdjustSpeed(scale)
			end
		end
		-- Burst crisp +SPD popups off the player every stride with escalating audio ticks.
		local strideInterval = math.clamp(0.46 - speed * 0.013, 0.18, 0.42)
		strideAcc += dt
		if strideAcc >= strideInterval then
			strideAcc -= strideInterval
			strideCount += 1
			local tierBonus = math.max(1, math.floor(speed / 3))
			spawnSpdPopup(char, "+" .. tostring(tierBonus) .. " SPD")
			local pitch = math.min(1.65, 0.92 + (strideCount % 12) * 0.06)
			Sfx.play("ui_click", 0.24, pitch)
		end
	end)
end

local function resetPace()
	local char = localPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	-- paceConn is disconnected when the treadmill stops, so undo its playback speed
	-- boost here or the run/walk tracks stay sped up forever.
	for _, track in hum:GetPlayingAnimationTracks() do
		local n = string.lower(track.Animation.Name)
		if string.find(n, "run") or string.find(n, "walk") or string.find(n, "sprint") then
			track:AdjustSpeed(1)
		end
	end
end

local function update()
	local on = speed > 0
	if on then
		startLines()
		connectPace()
		local char = localPlayer.Character
		if char then startRunTrack(char) end
	else
		stopLines()
		stopRunTrack()
	end
	for _, t in trails do t.Enabled = on end
	if not on and paceConn then
		paceConn:Disconnect()
		paceConn = nil
		resetPace()
	end
end

local BELT_CULL_OFF_SQ = 260 * 260
local BELT_CULL_ON_SQ = 240 * 240

type BeltAnim = {
	part: BasePart,
	bars: { BasePart },
	emitters: { ParticleEmitter },
	lights: { PointLight },
	billboards: { BillboardGui },
	culled: boolean,
	offset: number,
	span: number,
}

local belts: { [BasePart]: BeltAnim } = {}
local beltFolder: Folder? = nil
local beltConn: RBXScriptConnection? = nil
local BAR_COUNT = 10

local function ensureBeltFolder(): Folder
	if beltFolder and beltFolder.Parent then return beltFolder end
	local f = Instance.new("Folder")
	f.Name = "DK_TreadmillBeltFX"
	f.Parent = workspace
	beltFolder = f
	return f
end

local function detachBelt(part: BasePart)
	local anim = belts[part]
	if not anim then return end
	belts[part] = nil
	for _, bar in anim.bars do
		if bar.Parent then bar:Destroy() end
	end
end

local function attachBelt(inst: Instance)
	if not inst:IsA("BasePart") then return end
	if belts[inst] then return end
	local trimHex = inst:GetAttribute("TrimHex")
	local trimColor = Color3.fromRGB(245, 196, 81)
	if type(trimHex) == "string" then
		local ok, parsed = pcall(Color3.fromHex, trimHex)
		if ok and parsed then trimColor = parsed end
	end
	local f = ensureBeltFolder()
	local bars: { BasePart } = {}
	local span = math.max(4, inst.Size.X - 0.8)
	for i = 1, BAR_COUNT do
		local bar = Instance.new("Part")
		bar.Name = "TreadBar"
		bar.Anchored = true
		bar.CanCollide = false
		bar.CanTouch = false
		bar.CanQuery = false
		bar.CastShadow = false
		bar.TopSurface = Enum.SurfaceType.Smooth
		bar.BottomSurface = Enum.SurfaceType.Smooth
		bar.Size = Vector3.new(0.45, 0.08, math.max(1, inst.Size.Z - 0.6))
		if i % 5 == 0 then
			bar.Color = trimColor
			bar.Material = Enum.Material.Neon
		else
			bar.Color = Color3.fromRGB(76, 76, 88)
			bar.Material = Enum.Material.SmoothPlastic
		end
		bar.Parent = f
		table.insert(bars, bar)
	end
	local emitters: { ParticleEmitter } = {}
	local lights: { PointLight } = {}
	local billboards: { BillboardGui } = {}
	local scanRoot = inst.Parent or inst
	for _, d in scanRoot:GetDescendants() do
		if d:IsA("ParticleEmitter") then
			table.insert(emitters, d)
		elseif d:IsA("PointLight") then
			table.insert(lights, d)
		elseif d:IsA("BillboardGui") then
			table.insert(billboards, d)
		end
	end
	belts[inst] = {
		part = inst,
		bars = bars,
		emitters = emitters,
		lights = lights,
		billboards = billboards,
		culled = false,
		offset = 0,
		span = span,
	}
end

local function startBeltLoop()
	if beltConn then return end
	for _, inst in CollectionService:GetTagged("DK_TreadmillBelt") do
		attachBelt(inst)
	end
	CollectionService:GetInstanceAddedSignal("DK_TreadmillBelt"):Connect(attachBelt)
	CollectionService:GetInstanceRemovedSignal("DK_TreadmillBelt"):Connect(function(inst)
		if inst:IsA("BasePart") then detachBelt(inst) end
	end)
	beltConn = RunService.RenderStepped:Connect(function(dt: number)
		local cam = workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position or Vector3.zero
		for part, anim in pairs(belts) do
			if not part.Parent then
				detachBelt(part)
			else
				local diff = part.Position - camPos
				local distSq = diff.X * diff.X + diff.Y * diff.Y + diff.Z * diff.Z
				if not anim.culled and distSq > BELT_CULL_OFF_SQ then
					anim.culled = true
					for _, em in anim.emitters do
						if em.Parent then em.Enabled = false end
					end
					for _, l in anim.lights do
						if l.Parent then l.Enabled = false end
					end
					for _, bb in anim.billboards do
						if bb.Parent then bb.Enabled = false end
					end
				elseif anim.culled and distSq <= BELT_CULL_ON_SQ then
					anim.culled = false
					for _, em in anim.emitters do
						if em.Parent then em.Enabled = true end
					end
					for _, l in anim.lights do
						if l.Parent then l.Enabled = true end
					end
					for _, bb in anim.billboards do
						if bb.Parent then bb.Enabled = true end
					end
				end
				if not anim.culled then
					local v = part:GetAttribute("BeltSpeed")
					local spd = (typeof(v) == "number") and v or 1.0
					local span = anim.span
					anim.offset = (anim.offset + dt * spd) % span
					local half = span * 0.5
					local yOff = part.Size.Y * 0.5 + 0.05
					local cf = part.CFrame
					for i, bar in anim.bars do
						local x = ((i - 1) * (span / BAR_COUNT) + anim.offset) % span - half
						bar.CFrame = cf * CFrame.new(x, yOff, 0)
					end
				end
			end
		end
	end)
end

local started = false

function TreadmillVFX.start()
	if started then return end
	started = true
	startBeltLoop()
	local function read()
		local v = localPlayer:GetAttribute("TreadmillSpeed")
		local nextSpeed = (typeof(v) == "number") and v or 0
		if nextSpeed ~= speed then
			speed = nextSpeed
			update()
		end
	end
	localPlayer:GetAttributeChangedSignal("TreadmillSpeed"):Connect(read)
	read()
	localPlayer.CharacterAdded:Connect(function(char)
		task.defer(function() applyCharacter(char) end)
	end)
	if localPlayer.Character then applyCharacter(localPlayer.Character) end
end

return TreadmillVFX
