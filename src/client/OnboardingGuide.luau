--!strict
-- First-60-Seconds Onboarding Guide:
-- Renders a sleek low ground trail Beam + small glowing ground target ring
-- (<= 1.5 studs) locked onto the nearest actual spawned starter nest egg until
-- StoleFirstEgg is completed, and permanently clears all onboarding visuals
-- once HatchedFirstDragon is completed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)

local OnboardingGuide = {}

local stoleFirstEgg = false
local hatchedFirstDragon = false
local clearedPermanently = false
local started = false

local conn: RBXScriptConnection? = nil
local startAttachment: Attachment? = nil
local endAttachment: Attachment? = nil
local beam: Beam? = nil
local targetRing: Part? = nil
local currentTarget: BasePart? = nil
local lastScan = 0

local function destroyVisuals()
	if beam then
		beam:Destroy()
		beam = nil
	end
	if startAttachment then
		startAttachment:Destroy()
		startAttachment = nil
	end
	if endAttachment then
		endAttachment:Destroy()
		endAttachment = nil
	end
	if targetRing then
		targetRing:Destroy()
		targetRing = nil
	end
	currentTarget = nil
end

function OnboardingGuide.clearPermanently()
	if clearedPermanently then return end
	clearedPermanently = true
	hatchedFirstDragon = true
	stoleFirstEgg = true
	destroyVisuals()
	if conn then
		conn:Disconnect()
		conn = nil
	end
end

local function findNearestStarterEgg(origin: Vector3): BasePart?
	local wilderness = workspace:FindFirstChild("DK_Wilderness")
	if not wilderness then return nil end
	local bestPart: BasePart? = nil
	local bestDist = math.huge
	for _, region in wilderness:GetChildren() do
		if string.sub(region.Name, 1, 9) == "Region_1_" then
			for _, child in region:GetChildren() do
				if string.sub(child.Name, 1, 8) == "Nest_n1_" then
					local eggsFolder = child:FindFirstChild("Eggs")
					local candidate: BasePart? = nil
					if eggsFolder then
						for _, eggModel in eggsFolder:GetChildren() do
							if eggModel:IsA("Model") and eggModel:GetAttribute("Carried") ~= true then
								local shell = eggModel:FindFirstChild("Shell")
								if shell and shell:IsA("BasePart") then
									candidate = shell
									break
								end
							end
						end
					end
					if candidate then
						local d = (candidate.Position - origin).Magnitude
						if d < bestDist then
							bestDist = d
							bestPart = candidate
						end
					end
				end
			end
		end
	end
	return bestPart
end

local function ensureVisuals(root: BasePart, target: BasePart)
	if startAttachment and startAttachment.Parent ~= root then
		startAttachment:Destroy()
		startAttachment = nil
	end
	if not startAttachment then
		local a0 = Instance.new("Attachment")
		a0.Name = "DK_OnboardingStart"
		a0.Position = Vector3.new(0, -2.2, 0)
		a0.Parent = root
		startAttachment = a0
	end

	if endAttachment and endAttachment.Parent ~= target then
		endAttachment:Destroy()
		endAttachment = nil
	end
	if not endAttachment then
		local a1 = Instance.new("Attachment")
		a1.Name = "DK_OnboardingEnd"
		a1.Position = Vector3.new(0, -0.6, 0)
		a1.Parent = target
		endAttachment = a1
	end

	if not beam or not beam.Parent then
		local b = Instance.new("Beam")
		b.Name = "DK_OnboardingBeam"
		b.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 112)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(255, 188, 72)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(112, 232, 184)),
		})
		b.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.28),
			NumberSequenceKeypoint.new(0.85, 0.22),
			NumberSequenceKeypoint.new(1, 0.4),
		})
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Width0 = 0.32
		b.Width1 = 0.45
		b.TextureSpeed = 2.0
		b.TextureLength = 3.5
		b.FaceCamera = true
		b.CurveSize0 = 0.4
		b.CurveSize1 = 0.4
		b.Parent = root
		beam = b
	end
	if beam then
		beam.Attachment0 = startAttachment
		beam.Attachment1 = endAttachment
		beam.Enabled = true
	end

	if not targetRing or not targetRing.Parent then
		local ring = Instance.new("Part")
		ring.Name = "DK_OnboardingRing"
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.08, 1.45, 1.45)
		ring.Color = Color3.fromRGB(255, 214, 92)
		ring.Material = Enum.Material.Neon
		ring.Transparency = 0.35
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.CastShadow = false
		ring.Parent = workspace
		targetRing = ring
	end
end

local function updateStateFromOnboarding(onboarding: any)
	if type(onboarding) ~= "table" then return end
	if onboarding.HatchedFirstDragon == true then
		OnboardingGuide.clearPermanently()
		return
	end
	if onboarding.StoleFirstEgg == true then
		stoleFirstEgg = true
		if beam then beam.Enabled = false end
		if targetRing then targetRing.Transparency = 1 end
	end
end

function OnboardingGuide.onEvent(kind: string, payload: any)
	if clearedPermanently then return end
	if kind == Net.EV.SNAPSHOT and type(payload) == "table" and type(payload.profile) == "table" then
		updateStateFromOnboarding(payload.profile.onboarding)
	elseif kind == Net.EV.RETENTION and type(payload) == "table" then
		updateStateFromOnboarding(payload.onboarding)
	elseif kind == Net.EV.DRAGON and type(payload) == "table" and payload.hatched and payload.firstHatch == true then
		OnboardingGuide.clearPermanently()
	end
end

function OnboardingGuide.start()
	if started or clearedPermanently then return end
	started = true
	conn = RunService.RenderStepped:Connect(function()
		if clearedPermanently then
			destroyVisuals()
			return
		end
		if stoleFirstEgg or hatchedFirstDragon then
			if beam then beam.Enabled = false end
			if targetRing then targetRing.Transparency = 1 end
			return
		end
		local player = Players.LocalPlayer
		local char = player and player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			if beam then beam.Enabled = false end
			return
		end
		local now = os.clock()
		if not currentTarget or not currentTarget.Parent or now - lastScan >= 0.5 then
			lastScan = now
			currentTarget = findNearestStarterEgg(root.Position)
		end
		if currentTarget then
			ensureVisuals(root, currentTarget)
			if targetRing then
				local pulse = 1.25 + math.sin(now * 4.5) * 0.18
				targetRing.Size = Vector3.new(0.08, pulse, pulse)
				targetRing.Transparency = 0.28 + math.sin(now * 4.5) * 0.12
				local basePos = currentTarget.Position - Vector3.new(0, currentTarget.Size.Y * 0.48, 0)
				targetRing.CFrame = CFrame.new(basePos) * CFrame.Angles(0, 0, math.pi / 2)
			end
		else
			if beam then beam.Enabled = false end
			if targetRing then targetRing.Transparency = 1 end
		end
	end)
end

return OnboardingGuide
