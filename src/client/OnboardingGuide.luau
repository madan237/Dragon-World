--!strict
-- First-60-Seconds Onboarding Guide:
-- Renders a sleek low ground trail Beam, small glowing ground target ring, and
-- compact objective badge locked onto the nearest dropped egg or starter nest
-- egg whenever the player is not carrying an egg (and hasn't hatched their
-- first dragon yet), switches to "▼ PLACE & HATCH" only while actually carrying
-- or holding an unplaced egg, hides the badge within 18 studs so it never
-- overlaps ProximityPrompts, and permanently clears once HatchedFirstDragon
-- is completed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)

local OnboardingGuide = {}

local BEACON_HIDE_RADIUS = 18

local hatchedFirstDragon = false
local clearedPermanently = false
local carryingCount = 0
local hasUnplacedEgg = false
local started = false

local conn: RBXScriptConnection? = nil
local startAttachment: Attachment? = nil
local endAttachment: Attachment? = nil
local beam: Beam? = nil
local targetRing: Part? = nil
local beaconPart: Part? = nil
local beaconGui: BillboardGui? = nil
local beaconLabel: TextLabel? = nil
local beaconStroke: UIStroke? = nil
local currentTarget: BasePart? = nil
local currentTargetIsDropped = false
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
	if beaconPart then
		beaconPart:Destroy()
		beaconPart = nil
		beaconGui = nil
		beaconLabel = nil
		beaconStroke = nil
	end
	currentTarget = nil
	currentTargetIsDropped = false
end

function OnboardingGuide.clearPermanently()
	if clearedPermanently then return end
	clearedPermanently = true
	hatchedFirstDragon = true
	destroyVisuals()
	if conn then
		conn:Disconnect()
		conn = nil
	end
end

local function eggShellPart(eggModel: Model): BasePart?
	local primary = eggModel.PrimaryPart
	if primary and primary:IsA("BasePart") then
		return primary
	end
	local found = eggModel:FindFirstChild("Shell", true)
	if found and found:IsA("BasePart") then
		return found
	end
	return eggModel:FindFirstChildWhichIsA("BasePart", true)
end

-- Prioritize any dropped/grounded egg first (e.g. right after a guardian catch),
-- otherwise fall back to the nearest uncarried starter nest egg in Region 1.
local function findNearestTargetEgg(origin: Vector3): (BasePart?, boolean)
	local wilderness = workspace:FindFirstChild("DK_Wilderness")
	if not wilderness then return nil, false end
	local bestDropped: BasePart? = nil
	local bestDroppedDist = math.huge
	local bestStarter: BasePart? = nil
	local bestStarterDist = math.huge
	for _, region in wilderness:GetChildren() do
		local isRegion1 = string.sub(region.Name, 1, 9) == "Region_1_"
		for _, child in region:GetChildren() do
			if string.sub(child.Name, 1, 5) == "Nest_" then
				local eggsFolder = child:FindFirstChild("Eggs")
				if eggsFolder then
					for _, eggModel in eggsFolder:GetChildren() do
						if eggModel:IsA("Model") and eggModel:GetAttribute("Carried") ~= true then
							local shell = eggShellPart(eggModel)
							if shell then
								local d = (shell.Position - origin).Magnitude
								if eggModel:GetAttribute("Grounded") == true then
									if d < bestDroppedDist then
										bestDroppedDist = d
										bestDropped = shell
									end
								elseif isRegion1 and string.sub(child.Name, 1, 8) == "Nest_n1_" then
									if d < bestStarterDist then
										bestStarterDist = d
										bestStarter = shell
									end
								end
							end
						end
					end
				end
			end
		end
	end
	if bestDropped then
		return bestDropped, true
	end
	return bestStarter, false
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

local function findOwnPenAnchor(): BasePart?
	local player = Players.LocalPlayer
	if not player then return nil end
	local hub = workspace:FindFirstChild("DK_Hub_Structures")
	local kingdoms = hub and hub:FindFirstChild("Kingdoms")
	if not kingdoms then return nil end
	for _, plot in kingdoms:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			local post = plot:FindFirstChild("EggPenPost")
			if post and post:IsA("BasePart") then return post end
		end
	end
	return nil
end

local function updateBeacon(pos: Vector3?, text: string, accent: Color3, now: number, hiddenByProximity: boolean)
	if not pos then
		if beaconPart then
			beaconPart:Destroy()
			beaconPart = nil
			beaconGui = nil
			beaconLabel = nil
			beaconStroke = nil
		end
		return
	end
	if not beaconPart or not beaconPart.Parent then
		local p = Instance.new("Part")
		p.Name = "DK_ObjectiveBeacon"
		p.Size = Vector3.new(1, 1, 1)
		p.Transparency = 1
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = workspace

		local bb = Instance.new("BillboardGui")
		bb.Name = "ObjectiveTag"
		bb.Size = UDim2.fromOffset(124, 26)
		bb.StudsOffset = Vector3.new(0, 4.5, 0)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 900
		bb.Adornee = p
		bb.Parent = p
		beaconGui = bb

		local pill = Instance.new("Frame")
		pill.Size = UDim2.fromScale(1, 1)
		pill.BackgroundColor3 = Color3.fromRGB(18, 16, 30)
		pill.BackgroundTransparency = 0.18
		pill.Parent = bb

		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 10)
		c.Parent = pill

		local st = Instance.new("UIStroke")
		st.Color = accent
		st.Thickness = 1.5
		st.Parent = pill
		beaconStroke = st

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -10, 1, -4)
		lbl.Position = UDim2.fromOffset(5, 2)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBlack
		lbl.TextColor3 = accent
		lbl.TextScaled = true
		lbl.Text = text
		lbl.Parent = pill
		beaconLabel = lbl
		beaconPart = p
	end
	local bob = math.sin(now * 3.2) * 0.55
	if beaconPart then
		beaconPart.CFrame = CFrame.new(pos + Vector3.new(0, bob, 0))
	end
	if beaconGui then
		beaconGui.Enabled = not hiddenByProximity
	end
	if beaconLabel then
		beaconLabel.Text = text
		beaconLabel.TextColor3 = accent
	end
	if beaconStroke then
		beaconStroke.Color = accent
	end
end

local function updateStateFromOnboarding(onboarding: any)
	if type(onboarding) ~= "table" then return end
	if onboarding.HatchedFirstDragon == true then
		OnboardingGuide.clearPermanently()
	end
end

function OnboardingGuide.onEvent(kind: string, payload: any)
	if clearedPermanently then return end
	if kind == Net.EV.SNAPSHOT and type(payload) == "table" and type(payload.profile) == "table" then
		updateStateFromOnboarding(payload.profile.onboarding)
		local unplaced = false
		local eggs = payload.profile.eggs
		if type(eggs) == "table" then
			for _, egg in eggs do
				if type(egg) == "table" and not egg.placed and not egg.hatched then
					unplaced = true
					break
				end
			end
		end
		hasUnplacedEgg = unplaced
	elseif kind == Net.EV.CARGO and type(payload) == "table" then
		local count = tonumber(payload.count)
		if count == nil and type(payload.eggs) == "table" then
			count = #payload.eggs
		end
		carryingCount = math.max(0, math.floor(count or 0))
		if carryingCount == 0 then
			lastScan = 0
		end
	elseif kind == Net.EV.RETENTION and type(payload) == "table" then
		updateStateFromOnboarding(payload.onboarding)
	elseif kind == Net.EV.DRAGON and type(payload) == "table" and payload.action == "hatched" and payload.firstHatch == true then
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
		local player = Players.LocalPlayer
		local char = player and player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			if beam then beam.Enabled = false end
			return
		end
		local now = os.clock()
		if hatchedFirstDragon then
			destroyVisuals()
			return
		end
		-- Only guide to the Kingdom pen while actually carrying or holding an
		-- unplaced egg; if caught/dropped, immediately fall through to target
		-- the dropped egg or nearest wild nest egg.
		if carryingCount > 0 or hasUnplacedEgg then
			if beam then beam.Enabled = false end
			if targetRing then targetRing.Transparency = 1 end
			local penAnchor = findOwnPenAnchor()
			if penAnchor then
				local hide = (root.Position - penAnchor.Position).Magnitude <= BEACON_HIDE_RADIUS
				updateBeacon(penAnchor.Position + Vector3.new(0, 12, 0), "▼ PLACE & HATCH", Color3.fromRGB(86, 239, 206), now, hide)
			else
				updateBeacon(nil, "", Color3.new(1, 1, 1), now, true)
			end
			return
		end
		if not currentTarget or not currentTarget.Parent or now - lastScan >= 0.45 then
			lastScan = now
			currentTarget, currentTargetIsDropped = findNearestTargetEgg(root.Position)
		end
		if root.Position.Z < 0 and not currentTargetIsDropped then
			local gatePos = Vector3.new(0, 28, 2)
			local hide = (root.Position - gatePos).Magnitude <= BEACON_HIDE_RADIUS
			updateBeacon(gatePos, "▼ STEAL FIRST EGG", Color3.fromRGB(255, 224, 112), now, hide)
		elseif currentTarget then
			local targetPos = currentTarget.Position
			local hide = (root.Position - targetPos).Magnitude <= BEACON_HIDE_RADIUS
			local lift = math.max(5.5, currentTarget.Size.Y * 0.5 + 4.5)
			local label = currentTargetIsDropped and "▼ GRAB EGG" or "▼ STEAL EGG"
			local accent = currentTargetIsDropped and Color3.fromRGB(255, 168, 86) or Color3.fromRGB(255, 224, 112)
			updateBeacon(targetPos + Vector3.new(0, lift, 0), label, accent, now, hide)
		else
			updateBeacon(nil, "", Color3.new(1, 1, 1), now, true)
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
