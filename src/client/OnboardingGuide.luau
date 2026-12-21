--!strict
-- First-60-Seconds Onboarding Guide:
-- Renders a glowing client guide Beam + floating arrow from the player to the
-- nearest Region 1 starter nest until StoleFirstEgg is completed, and
-- permanently clears all onboarding guide instances once HatchedFirstDragon
-- is completed.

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
local arrowGui: BillboardGui? = nil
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
	if arrowGui then
		arrowGui:Destroy()
		arrowGui = nil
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

local function findNearestStarterNest(origin: Vector3): BasePart?
	local wilderness = workspace:FindFirstChild("DK_Wilderness")
	if not wilderness then return nil end
	local bestPart: BasePart? = nil
	local bestDist = math.huge
	for _, region in wilderness:GetChildren() do
		if string.sub(region.Name, 1, 9) == "Region_1_" then
			for _, child in region:GetChildren() do
				if string.sub(child.Name, 1, 8) == "Nest_n1_" then
					local anchor = child:FindFirstChild("StealAnchor")
					if anchor and anchor:IsA("BasePart") then
						local d = (anchor.Position - origin).Magnitude
						if d < bestDist then
							bestDist = d
							bestPart = anchor
						end
					elseif child:IsA("Model") and child.PrimaryPart then
						local d = (child.PrimaryPart.Position - origin).Magnitude
						if d < bestDist then
							bestDist = d
							bestPart = child.PrimaryPart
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
		a0.Position = Vector3.new(0, 0.4, 0)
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
		a1.Position = Vector3.new(0, 2.2, 0)
		a1.Parent = target
		endAttachment = a1
	end

	if not beam or not beam.Parent then
		local b = Instance.new("Beam")
		b.Name = "DK_OnboardingBeam"
		b.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 112)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 178, 56)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(112, 232, 184)),
		})
		b.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.12),
			NumberSequenceKeypoint.new(0.85, 0.18),
			NumberSequenceKeypoint.new(1, 0.35),
		})
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Width0 = 0.75
		b.Width1 = 1.25
		b.TextureSpeed = 2.4
		b.TextureLength = 4
		b.FaceCamera = true
		b.CurveSize0 = 2.5
		b.CurveSize1 = 2.5
		b.Parent = root
		beam = b
	end
	if beam then
		beam.Attachment0 = startAttachment
		beam.Attachment1 = endAttachment
		beam.Enabled = true
	end

	if arrowGui and arrowGui.Adornee ~= target then
		arrowGui:Destroy()
		arrowGui = nil
	end
	if not arrowGui then
		local bb = Instance.new("BillboardGui")
		bb.Name = "DK_OnboardingArrow"
		bb.Size = UDim2.fromOffset(186, 46)
		bb.StudsOffset = Vector3.new(0, 5.5, 0)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 420
		bb.Adornee = target

		local pill = Instance.new("Frame")
		pill.Size = UDim2.fromScale(1, 1)
		pill.BackgroundColor3 = Color3.fromRGB(24, 18, 38)
		pill.BackgroundTransparency = 0.12
		pill.Parent = bb
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 12)
		corner.Parent = pill
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(255, 214, 92)
		stroke.Thickness = 2
		stroke.Parent = pill

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -12, 1, 0)
		lbl.Position = UDim2.fromOffset(6, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBlack
		lbl.Text = "⬇ STEAL FIRST EGG"
		lbl.TextColor3 = Color3.fromRGB(255, 224, 112)
		lbl.TextScaled = true
		lbl.Parent = pill

		bb.Parent = target
		arrowGui = bb
	end
	if arrowGui then
		arrowGui.Enabled = true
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
		if arrowGui then arrowGui.Enabled = false end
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
			if arrowGui then arrowGui.Enabled = false end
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
			currentTarget = findNearestStarterNest(root.Position)
		end
		if currentTarget then
			ensureVisuals(root, currentTarget)
			if arrowGui then
				local bob = math.sin(now * 4.5) * 0.65
				arrowGui.StudsOffset = Vector3.new(0, 5.5 + bob, 0)
			end
		elseif beam then
			beam.Enabled = false
		end
	end)
end

return OnboardingGuide
