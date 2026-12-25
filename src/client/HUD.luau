--!strict
-- Mobile-first HUD. One ScreenGui, scale-aware layout, big touch targets, and
-- modal panels for eggs, dragons, shop, kingdom, powers, trophies, divine and
-- battle. Contextual: panels only appear when asked for.

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Regions = require(Shared.Regions)
local Net = require(Shared.Net)
local Species = require(Shared.Species)
local Families = require(Shared.Families)
local Eggs = require(Shared.Eggs)
local Rarities = require(Shared.Rarities)
local Upgrades = require(Shared.Upgrades)
local Powers = require(Shared.Powers)
local Sfx = require(script.Parent.Sfx)
local Util = require(Shared.Util)

local HUD = {}

local localPlayer = Players.LocalPlayer

local INK = Color3.fromRGB(16, 14, 26)
local CARD = Color3.fromRGB(26, 24, 42)
local CARD2 = Color3.fromRGB(38, 34, 60)
local TEXT = Color3.fromRGB(246, 240, 228)
local MUTED = Color3.fromRGB(172, 166, 190)
local GOLD = Color3.fromRGB(245, 196, 81)
local TEAL = Color3.fromRGB(56, 239, 210)
local CORAL = Color3.fromRGB(255, 113, 56)
local GREEN = Color3.fromRGB(67, 214, 160)
local PURPLE = Color3.fromRGB(177, 140, 255)
local RED = Color3.fromRGB(255, 84, 84)

local state = {
	profile = {} :: any,
	inventory = { eggs = {}, dragons = {} } :: any,
	powers = {} :: { string },
	powerReady = {} :: { [string]: number },
	panel = nil :: string?,
	battle = nil :: any,
	divine = nil :: any,
	cargo = nil :: any,
	conquest = nil :: any,
	challenge = nil :: any,
	guardianWarning = 0,
	eggHint = nil :: any,
	serverLuck = { active = false, multiplier = 1, endsAt = 0, by = "" },
	serverEvent = { active = false, eventName = "", primaryMutation = "", accentHex = "#5CE6FF", bannerText = "", endsAt = 0, nextEventAt = 0, nextEventName = "Dragon Storm" },
	gamepasses = { extraSlots = false, vip = false, autoCollect = false } :: { [string]: boolean },
	paidPasses = { extraSlots = false, vip = false, autoCollect = false } :: { [string]: boolean },
	starterPackEndsAtLocal = 0,
	speedBoostEndsAtLocal = 0,
	starterPackDismissed = false,
	priceCache = {} :: { [string]: string },
	rewardsTab = "playtime" :: string,
	indexRegion = 1,
	sessionStartLocal = os.clock(),
	retention = {
		playtime = { elapsed = 0, claimed = {} },
		streak = { count = 0, nextDay = 1, canClaim = false },
		friends = { count = 0, multiplier = 1, bonusPercent = 0 },
		dragonIndex = { species = {}, mutations = {}, discoveredCount = 0, totalSpecies = #Species.List, completedFamilies = {}, speedBonus = 0, luckBonus = 0, mutationCounts = { Volcanic = 0, Frost = 0, Void = 0 } },
		rebirth = { count = 0, multiplier = 1, nextMultiplier = 1.5, cost = Config.REBIRTH_BASE_COINS, minTier = Config.REBIRTH_MIN_KINGDOM_TIER, canRebirth = false, reason = "need_kingdom_tier", rankTitle = nil, rankColorHex = nil },
	} :: any,
}

local gui: ScreenGui
local root: Frame
local topBar: Frame
local topPills: { Frame } = {}
local rail: Frame
local railButtonsList: { TextButton } = {}
local moreDrawer: Frame
local moreOpen = false
local stats: Frame
local coinLabel: TextLabel
local eggLabel: TextLabel
local trophyLabel: TextLabel
local hintLabel: TextLabel
local speedBar: Frame
local strengthBar: Frame
local speedLabel: TextLabel
local strengthLabel: TextLabel
local toastFrame: Frame
local cargoFrame: Frame
local cargoLabel: TextLabel
local rewardLabel: TextLabel
local overlay: Frame
local panelCard: Frame
local panelScale: UIScale
local panelTitle: TextLabel
local panelBody: ScrollingFrame
local goalBar: TextButton
local goalFill: Frame
local goalLabel: TextLabel
local boostStrip: Frame
local boostSpeedPill: Frame
local boostSpeedText: TextLabel
local boostLuckPill: Frame
local boostLuckText: TextLabel
local boostStreakPill: Frame
local boostStreakText: TextLabel
local battleFrame: Frame
local divineBanner: Frame
local divineLabel: TextLabel
local gazeBanner: Frame
local gazeLabel: TextLabel
local gazeStroke: UIStroke
local gazeClearToken = 0
local luckBanner: Frame
local luckLabel: TextLabel
local eventBanner: Frame
local eventLabel: TextLabel
local eventStroke: UIStroke
local eventAnnounce: Frame
local eventAnnounceLabel: TextLabel
local eventAnnounceStroke: UIStroke
local eventAnnounceToken = 0
local starterPopup: Frame
local starterTimerLabel: TextLabel
local starterBuyBtn: TextButton
local friendBadge: Frame
local friendBadgeLabel: TextLabel
local firstHatchPopup: Frame
local firstHatchTitle: TextLabel
local firstHatchDetail: TextLabel
local playtimeButtons: { { id: string, seconds: number, btn: TextButton } } = {}
local challengeFrame: Frame
local challengeLabel: TextLabel
local actionDock: Frame
local sprintButton: TextButton
local rideButton: TextButton
local strikeButton: TextButton
local slowModeButton: TextButton
local actionButton: TextButton
local actionButtonLabel: TextLabel
local guardianVignette: Frame
local runBanner: Frame
local runTimer: TextLabel
local runButtons: Frame
local trapLabel: TextLabel
local runPulse: any = nil
local runVignette: any = nil
local running = false
local lastCarryCount = 0
local stealPopups: { Frame } = {}
local compactUi = false

local TOAST_COLORS = { good = GREEN, bad = RED, info = TEAL }
local toastSeq = 0
local hintToken = 0

local function new(className: string, props: any, parent: Instance?): any
	local inst = Instance.new(className)
	if inst:IsA("GuiObject") then
		(inst :: GuiObject).BorderSizePixel = 0
	end
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	if parent then inst.Parent = parent end
	return inst
end

local function corner(radius: number, parent: Instance)
	new("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end
local function stroke(color: Color3, thickness: number, transparency: number, parent: Instance): UIStroke
	local mode = parent:IsA("TextLabel") and Enum.ApplyStrokeMode.Contextual or Enum.ApplyStrokeMode.Border
	return new("UIStroke", { Color = color, Thickness = thickness, Transparency = transparency, ApplyStrokeMode = mode }, parent)
end
local function pad(px: number, parent: Instance)
	new("UIPadding", { PaddingLeft = UDim.new(0, px), PaddingRight = UDim.new(0, px), PaddingTop = UDim.new(0, px), PaddingBottom = UDim.new(0, px) }, parent)
end

local function request(kind: string, data: any?)
	Net.request(localPlayer, kind, data)
end

local function productId(key: string): number
	local id = Config.ROBUX_PRODUCTS and Config.ROBUX_PRODUCTS[key]
	if type(id) == "number" and id > 0 then return id end
	return 0
end

local function gamepassId(key: string): number
	local id = Config.ROBUX_GAMEPASSES and Config.ROBUX_GAMEPASSES[key]
	if type(id) == "number" and id > 0 then return id end
	return 0
end

local function fetchPrice(id: number, infoType: Enum.InfoType, button: TextButton, prefix: string?)
	if id <= 0 then return end
	local cacheKey = tostring(infoType.Name) .. ":" .. tostring(id)
	local cached = state.priceCache[cacheKey]
	if cached then
		button.Text = (prefix or "") .. cached
		return
	end
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfoAsync(id, infoType)
		end)
		if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
			local label = tostring(info.PriceInRobux) .. " R$"
			state.priceCache[cacheKey] = label
			if button.Parent and button.Active then
				button.Text = (prefix or "") .. label
			end
		end
	end)
end

local function updateStarterPopup()
	if not starterPopup then return end
	local spId = productId("starterPack")
	local remaining = math.max(0, state.starterPackEndsAtLocal - os.clock())
	local show = spId > 0
		and state.profile.starterPackClaimed ~= true
		and not state.starterPackDismissed
		and state.panel == nil
		and not (firstHatchPopup and firstHatchPopup.Visible)
		and remaining > 0
	starterPopup.Visible = show
	if show and starterTimerLabel then
		starterTimerLabel.Text = "New-player offer  ·  " .. Util.formatTime(remaining)
	end
end

local function pill(parent: Instance, accent: Color3, iconId: string?): Frame
	local f = new("Frame", {
		Size = UDim2.fromOffset(132, 44),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.05,
	}, parent)
	corner(16, f)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(64, 50, 114), Color3.fromRGB(26, 22, 52)),
	}, f)
	stroke(accent, 2.2, 0.05, f)
	local plate = new("Frame", {
		Size = UDim2.fromOffset(30, 30),
		Position = UDim2.new(0, 6, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.8,
		ZIndex = 2,
	}, f)
	corner(15, plate)
	stroke(accent, 1.5, 0.3, plate)
	if iconId then
		new("ImageLabel", {
			Size = UDim2.fromOffset(22, 22),
			Position = UDim2.new(0, 10, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundTransparency = 1,
			Image = iconId,
			ZIndex = 3,
		}, f)
	else
		local dot = new("Frame", {
			Size = UDim2.fromOffset(10, 10),
			Position = UDim2.new(0, 16, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundColor3 = accent,
			ZIndex = 3,
		}, f)
		corner(5, dot)
	end
	return f
end

local function textLabel(parent: Instance, props: any): TextLabel
	local defaults = {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextColor3 = TEXT,
		TextScaled = true,
		TextWrapped = false,
	}
	for k, v in props do defaults[k] = v end
	return new("TextLabel", defaults, parent)
end

-- Compact two-line pill text: bold value on top, crisp micro-cap underneath.
local function pillTexts(p: Frame, accent: Color3): (TextLabel, TextLabel)
	local value = textLabel(p, {
		Size = UDim2.new(1, -46, 0, 20),
		Position = UDim2.fromOffset(42, 4),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 251, 240),
		ZIndex = 3,
	})
	stroke(INK, 1.8, 0.3, value)
	local cap = textLabel(p, {
		Size = UDim2.new(1, -46, 0, 12),
		Position = UDim2.new(0, 42, 1, -16),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextScaled = false,
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		TextColor3 = accent,
		ZIndex = 3,
	})
	return value, cap
end


local function clearChildren(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then child:Destroy() end
	end
end

local function rarityColor(rarity: string): Color3
	local r = Rarities.get(rarity)
	return Color3.fromHSV(((r.tier - 1) / 9) % 1, 0.55, 1)
end

-- HUD build -------------------------------------------------------------------

function HUD.build()
	-- CoreUISafeInsets keeps the HUD clear of the Roblox topbar on every device
	-- (GetGuiInset reports 58px on the emulated phone). The 70px bottom offset
	-- and side margins keep controls clear of the notch and home indicator.
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	if playerGui:IsA("PlayerGui") then
		playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
	end
	gui = new("ScreenGui", {
		Name = "DK_HUD",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 10,
	}, playerGui)
	root = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, gui)

	-- Top bar: 3 compact content-fit currency pills (GOLD, EGGS, TROPHY).
	local PILL_H = 44
	topBar = new("Frame", {
		Name = "DK_TopBar",
		Size = UDim2.fromOffset(412, PILL_H),
		Position = UDim2.fromOffset(10, 8),
		BackgroundTransparency = 1,
	}, root)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, topBar)
	topPills = {}
	local coinPill = pill(topBar, GOLD, Config.ICONS.coin)
	coinPill.LayoutOrder = 1
	table.insert(topPills, coinPill)
	local coinCap
	coinLabel, coinCap = pillTexts(coinPill, GOLD)
	coinCap.Text = "GOLD"
	local eggPill = pill(topBar, TEAL, Config.ICONS.egg)
	eggPill.LayoutOrder = 2
	table.insert(topPills, eggPill)
	local eggCap
	eggLabel, eggCap = pillTexts(eggPill, TEAL)
	eggCap.Text = "EGGS"
	local trophyPill = pill(topBar, CORAL, Config.ICONS.trophy)
	trophyPill.LayoutOrder = 3
	table.insert(topPills, trophyPill)
	local trophyCap
	trophyLabel, trophyCap = pillTexts(trophyPill, Color3.fromRGB(255, 170, 130))
	trophyCap.Text = "TROPHY"

	-- Top-center live Goal Progress Bar (non-overlapping milestone tracker).
	goalBar = new("TextButton", {
		Name = "DK_GoalBar",
		Size = UDim2.fromOffset(236, 30),
		Position = UDim2.new(0.5, 0, 0, 10),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.1,
		Text = "",
		AutoButtonColor = true,
		ZIndex = 6,
	}, root)
	corner(15, goalBar)
	stroke(GOLD, 2.0, 0.14, goalBar)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, CARD:Lerp(Color3.new(1, 1, 1), 0.12)),
			ColorSequenceKeypoint.new(1, CARD:Lerp(INK, 0.25)),
		}),
	}, goalBar)
	local goalTrack = new("Frame", {
		Size = UDim2.new(1, -12, 0, 6),
		Position = UDim2.new(0, 6, 1, -9),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.35,
		ZIndex = 7,
	}, goalBar)
	corner(3, goalTrack)
	goalFill = new("Frame", {
		Size = UDim2.fromScale(0.15, 1),
		BackgroundColor3 = GOLD,
		ZIndex = 8,
	}, goalTrack)
	corner(3, goalFill)
	goalLabel = textLabel(goalBar, {
		Text = "NEXT: STEAL YOUR 1ST EGG",
		Size = UDim2.new(1, -14, 0, 16),
		Position = UDim2.fromOffset(7, 2),
		TextColor3 = TEXT,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		ZIndex = 8,
	})
	goalBar.MouseButton1Click:Connect(function()
		Sfx.play("ui_click")
		local p = state.profile
		if p and (p.eggCount or 0) > 0 and #(p.dragons or {}) == 0 then
			HUD.open("eggs")
		elseif p and #(p.dragons or {}) > 0 then
			HUD.open("biomes")
		else
			HUD.hint("Run north through Sanctuary Gate and grab a nest egg!")
		end
	end)

	-- Compact Active Boost Timer Badges below currency bar.
	boostStrip = new("Frame", {
		Name = "DK_BoostStrip",
		Size = UDim2.fromOffset(320, 22),
		Position = UDim2.fromOffset(82, 54),
		BackgroundTransparency = 1,
		ZIndex = 6,
	}, root)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, boostStrip)
	local function makeBoostBadge(name: string, col: Color3, order: number): (Frame, TextLabel)
		local f = new("Frame", {
			Name = name,
			Size = UDim2.fromOffset(96, 20),
			BackgroundColor3 = CARD,
			BackgroundTransparency = 0.08,
			Visible = false,
			LayoutOrder = order,
			ZIndex = 7,
		}, boostStrip)
		corner(10, f)
		stroke(col, 1.5, 0.12, f)
		local l = textLabel(f, {
			Text = "",
			Size = UDim2.new(1, -8, 1, 0),
			Position = UDim2.fromOffset(4, 0),
			TextColor3 = col,
			Font = Enum.Font.GothamBlack,
			TextScaled = true,
			ZIndex = 8,
		})
		return f, l
	end
	boostSpeedPill, boostSpeedText = makeBoostBadge("SpeedBoostBadge", GOLD, 1)
	boostLuckPill, boostLuckText = makeBoostBadge("LuckBoostBadge", TEAL, 2)
	boostStreakPill, boostStreakText = makeBoostBadge("StreakBoostBadge", CORAL, 3)

	-- Contextual hint (dark backing keeps it readable over bright grass; it
	-- stays fully transparent until HUD.hint writes a message).
	hintLabel = textLabel(root, {
		Name = "DK_Hint",
		Text = "",
		Size = UDim2.fromOffset(400, 22),
		Position = UDim2.new(0.5, 0, 0, 58),
		AnchorPoint = Vector2.new(0.5, 0),
		TextColor3 = Color3.fromRGB(255, 252, 240),
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
		BackgroundTransparency = 1,
		BackgroundColor3 = INK,
	})
	corner(11, hintLabel)
	pad(6, hintLabel)

	-- Quick rail: sleek 4-button vertical column (SHOP, DRAGONS, KINGDOM, MORE)
	-- leaving the center viewport completely open.
	rail = new("Frame", {
		Name = "DK_Rail",
		Size = UDim2.fromOffset(64, 216),
		Position = UDim2.fromOffset(10, 60),
		BackgroundTransparency = 1,
	}, root)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, rail)
	railButtonsList = {}
	local function buildTileButton(parent: Instance, labelText: string, accent: Color3, iconId: string, order: number, w: number, h: number, onClick: () -> ()): TextButton
		local b = new("TextButton", {
			Size = UDim2.fromOffset(w, h),
			BackgroundColor3 = accent,
			BackgroundTransparency = 0,
			ClipsDescendants = true,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = order,
			ZIndex = 5,
		}, parent)
		corner(14, b)
		local bScale = new("UIScale", { Scale = 1 }, b)
		new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, accent:Lerp(Color3.new(1, 1, 1), 0.36)),
				ColorSequenceKeypoint.new(0.52, accent),
				ColorSequenceKeypoint.new(1, accent:Lerp(INK, 0.44)),
			}),
		}, b)
		stroke(accent:Lerp(Color3.fromRGB(255, 252, 240), 0.72), 2.2, 0.04, b)
		-- Top glossy sheen strip for a crisp, tactile simulator button finish.
		local sheen = new("Frame", {
			Size = UDim2.new(1, -6, 0.44, 0),
			Position = UDim2.fromOffset(3, 3),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.68,
			ZIndex = 5,
		}, b)
		corner(11, sheen)
		new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.15),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}, sheen)
		-- Bottom bevel lip for subtle 3D depth.
		local lip = new("Frame", {
			Size = UDim2.new(1, 0, 0, 5),
			Position = UDim2.new(0, 0, 1, -5),
			BackgroundColor3 = INK,
			BackgroundTransparency = 0.52,
			ZIndex = 5,
		}, b)
		corner(4, lip)
		-- Subtle dark drop shadow behind the icon so bright icons pop cleanly.
		new("ImageLabel", {
			Size = UDim2.fromOffset(26, 26),
			Position = UDim2.new(0.5, 0, 0, 6),
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundTransparency = 1,
			Image = iconId,
			ImageColor3 = INK,
			ImageTransparency = 0.58,
			ZIndex = 6,
		}, b)
		new("ImageLabel", {
			Size = UDim2.fromOffset(26, 26),
			Position = UDim2.new(0.5, 0, 0, 4),
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundTransparency = 1,
			Image = iconId,
			ZIndex = 7,
		}, b)
		local lbl = textLabel(b, {
			Text = labelText,
			Size = UDim2.new(1, -6, 0, 14),
			Position = UDim2.new(0, 3, 1, -18),
			TextColor3 = Color3.fromRGB(255, 253, 246),
			Font = Enum.Font.GothamBlack,
			TextScaled = true,
			ZIndex = 7,
		})
		stroke(INK, 2.0, 0.06, lbl)
		b.MouseButton1Down:Connect(function()
			TweenService:Create(bScale, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 0.91 }):Play()
		end)
		b.MouseButton1Up:Connect(function()
			TweenService:Create(bScale, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		end)
		b.MouseLeave:Connect(function()
			TweenService:Create(bScale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		end)
		b.MouseButton1Click:Connect(function()
			Sfx.play("ui_click")
			onClick()
		end)
		return b
	end

	local primaryButtons = {
		{ "SHOP", GOLD, function() HUD.open("shop") end, Config.ICONS.shop },
		{ "DRAGONS", PURPLE, function() HUD.open("dragons") end, Config.ICONS.dragon },
		{ "KINGDOM", CORAL, function() HUD.open("kingdom") end, Config.ICONS.castle },
		{ "MORE", TEAL, function()
			moreOpen = not moreOpen
			if moreDrawer then moreDrawer.Visible = moreOpen end
		end, Config.ICONS.egg },
	}
	for i, entry in primaryButtons do
		local btn = buildTileButton(rail, entry[1], entry[2], entry[4], i, 60, 50, entry[3])
		table.insert(railButtonsList, btn)
	end

	-- Compact 2x4 MORE drawer for secondary panels (BIOMES, EGGS, INDEX, REWARDS, REBIRTH, POWERS, TROPHY).
	moreDrawer = new("Frame", {
		Name = "DK_MoreDrawer",
		Size = UDim2.fromOffset(134, 218),
		Position = UDim2.fromOffset(80, 60),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.06,
		Visible = false,
		ZIndex = 7,
	}, root)
	corner(14, moreDrawer)
	stroke(TEAL, 2, 0.2, moreDrawer)
	pad(6, moreDrawer)
	new("UIGridLayout", {
		CellSize = UDim2.fromOffset(58, 48),
		CellPadding = UDim2.fromOffset(4, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		FillDirectionMaxCells = 2,
	}, moreDrawer)
	local secondaryButtons = {
		{ "BIOMES", TEAL, function() HUD.open("biomes") end, Config.ICONS.castle },
		{ "EGGS", TEAL, function() HUD.open("eggs") end, Config.ICONS.egg },
		{ "INDEX", TEAL, function() HUD.open("index") end, Config.ICONS.dragon },
		{ "REWARDS", GREEN, function() HUD.open("rewards") end, Config.ICONS.coin },
		{ "REBIRTH", CORAL, function() HUD.open("rebirth") end, Config.ICONS.trophy },
		{ "POWERS", GREEN, function() HUD.open("powers") end, Config.ICONS.sword },
		{ "TROPHY", GOLD, function() HUD.open("trophies") end, Config.ICONS.trophy },
	}
	for i, entry in secondaryButtons do
		local btn = buildTileButton(moreDrawer, entry[1], entry[2], entry[4], i, 58, 48, entry[3])
		btn.ZIndex = 8
	end

	-- Compact bottom micro-bar for SPEED & STRENGTH (side by side).
	stats = new("Frame", {
		Name = "DK_StatsBar",
		Size = UDim2.fromOffset(220, 40),
		Position = UDim2.new(0.5, 0, 1, -14),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.08,
	}, root)
	corner(14, stats)
	stroke(TEAL, 2.0, 0.18, stats)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, CARD:Lerp(Color3.new(1, 1, 1), 0.1)),
			ColorSequenceKeypoint.new(1, CARD:Lerp(INK, 0.25)),
		}),
	}, stats)
	pad(6, stats)
	new("ImageLabel", { Size = UDim2.fromOffset(14, 14), Position = UDim2.fromOffset(0, 1), BackgroundTransparency = 1, Image = Config.ICONS.speed }, stats)
	speedLabel = textLabel(stats, { Text = "SPD 0", Size = UDim2.fromOffset(82, 14), Position = UDim2.fromOffset(16, 1), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
	local speedTrack = new("Frame", { Size = UDim2.fromOffset(98, 6), Position = UDim2.fromOffset(0, 20), BackgroundColor3 = INK }, stats)
	corner(3, speedTrack)
	speedBar = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = TEAL }, speedTrack)
	corner(3, speedBar)
	new("ImageLabel", { Size = UDim2.fromOffset(14, 14), Position = UDim2.fromOffset(108, 1), BackgroundTransparency = 1, Image = Config.ICONS.strength }, stats)
	strengthLabel = textLabel(stats, { Text = "STR 0", Size = UDim2.fromOffset(82, 14), Position = UDim2.fromOffset(124, 1), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
	local strengthTrack = new("Frame", { Size = UDim2.fromOffset(98, 6), Position = UDim2.fromOffset(108, 20), BackgroundColor3 = INK }, stats)
	corner(3, strengthTrack)
	strengthBar = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = CORAL }, strengthTrack)
	corner(3, strengthBar)

	-- Toast feed: anchored above the stats / cargo area.
	toastFrame = new("Frame", {
		Size = UDim2.new(1, -32, 0, 116),
		Position = UDim2.new(0.5, 0, 1, -100),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundTransparency = 1,
	}, root)
	new("UIListLayout", { Padding = UDim.new(0, 4), VerticalAlignment = Enum.VerticalAlignment.Bottom, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, toastFrame)

	-- Cargo indicator (bottom-anchored cleanly above runButtons so text never overlaps DROP / TRAP)
	cargoFrame = new("Frame", {
		Size = UDim2.fromOffset(420, 36),
		Position = UDim2.new(0.5, 0, 1, -98),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.12,
		Visible = false,
	}, root)
	corner(18, cargoFrame)
	stroke(GOLD, 2.5, 0, cargoFrame)
	cargoLabel = textLabel(cargoFrame, {
		Text = "",
		Size = UDim2.fromScale(1, 1),
		Font = Enum.Font.GothamBold,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	pad(8, cargoLabel)

	-- Reward popup
	rewardLabel = textLabel(root, {
		Text = "",
		Size = UDim2.new(0.92, 0, 0, 48),
		Position = UDim2.fromScale(0.5, 0.32),
		AnchorPoint = Vector2.new(0.5, 0.5),
		TextColor3 = GOLD,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextTransparency = 1,
	})

	-- Guardian warning vignette
	guardianVignette = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = RED,
		BackgroundTransparency = 1,
	}, root)
	guardianVignette.ZIndex = -1
	new("UIGradient", { Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.35, 1),
		NumberSequenceKeypoint.new(1, 1),
	}) }, guardianVignette)

	-- RUN!! banner: pulsing bold red while stolen eggs are in your hands.
	runBanner = new("Frame", {
		Name = "DK_RunBanner",
		Size = UDim2.fromOffset(230, 62),
		Position = UDim2.fromScale(0.5, 0.24),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = RED,
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 4,
	}, root)
	corner(16, runBanner)
	stroke(Color3.fromRGB(255, 240, 232), 2.5, 0.08, runBanner)
	local runLabel = textLabel(runBanner, {
		Text = "RUN!!",
		Size = UDim2.new(1, -16, 0.54, 0),
		Position = UDim2.fromOffset(8, 2),
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 252, 244),
		ZIndex = 5,
	})
	stroke(INK, 2.2, 0.12, runLabel)
	runTimer = textLabel(runBanner, {
		Name = "DK_RunTimer",
		Text = "",
		Size = UDim2.new(1, -16, 0.34, 0),
		Position = UDim2.new(0, 8, 0.60, 0),
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(255, 226, 214),
		ZIndex = 5,
	})

	-- Bottom-centre run controls: they take the stats card's slot while you
	-- carry eggs (Drop = hurl the pile, Trap = bear-trap hotbar x3).
	runButtons = new("Frame", {
		Name = "DK_RunButtons",
		Size = UDim2.fromOffset(236, 74),
		Position = UDim2.new(0.5, 0, 1, -70),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 4,
	}, root)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		VerticalAlignment = Enum.VerticalAlignment.Center,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, runButtons)
	local dropButton = new("TextButton", {
		Name = "DK_DropButton",
		Size = UDim2.fromOffset(112, 64),
		BackgroundColor3 = RED,
		Text = "",
		AutoButtonColor = true,
		ZIndex = 5,
	}, runButtons)
	corner(18, dropButton)
	stroke(Color3.fromRGB(255, 224, 216), 2, 0.12, dropButton)
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
	}, dropButton)
	-- White trash icon drawn from frames (cleanly padded away from borders).
	local trash = new("Frame", { Size = UDim2.fromOffset(20, 22), Position = UDim2.new(0, 4, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 1, ZIndex = 6 }, dropButton)
	new("Frame", { Size = UDim2.fromOffset(16, 3), Position = UDim2.fromOffset(2, 2), BackgroundColor3 = Color3.fromRGB(255, 252, 244), ZIndex = 6 }, trash)
	new("Frame", { Size = UDim2.fromOffset(8, 3), Position = UDim2.fromOffset(6, -1), BackgroundColor3 = Color3.fromRGB(255, 252, 244), ZIndex = 6 }, trash)
	local bin = new("Frame", { Size = UDim2.fromOffset(14, 15), Position = UDim2.fromOffset(3, 6), BackgroundColor3 = Color3.fromRGB(255, 252, 244), ZIndex = 6 }, trash)
	corner(3, bin)
	new("Frame", { Size = UDim2.fromOffset(2, 9), Position = UDim2.fromOffset(4, 3), BackgroundColor3 = RED, ZIndex = 7 }, bin)
	new("Frame", { Size = UDim2.fromOffset(2, 9), Position = UDim2.fromOffset(8, 3), BackgroundColor3 = RED, ZIndex = 7 }, bin)
	local dropLabel = textLabel(dropButton, {
		Text = "DROP",
		Size = UDim2.new(1, -30, 1, 0),
		Position = UDim2.fromOffset(28, 0),
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 252, 244),
		TextScaled = true,
		ZIndex = 6,
	})
	stroke(INK, 2, 0.15, dropLabel)
	dropButton.MouseButton1Click:Connect(function()
		Sfx.play("egg_thud", 0.8)
		request(Net.REQ.DROP_CARRIED, {})
	end)
	local trapButton = new("TextButton", {
		Name = "DK_TrapButton",
		Size = UDim2.fromOffset(112, 64),
		BackgroundColor3 = CARD,
		Text = "",
		AutoButtonColor = true,
		ZIndex = 5,
	}, runButtons)
	corner(18, trapButton)
	stroke(TEAL, 2, 0.15, trapButton)
	local trapIcon = new("Frame", { Size = UDim2.fromOffset(24, 18), Position = UDim2.new(0, 16, 0.5, -6), AnchorPoint = Vector2.new(0, 0.5), BackgroundColor3 = Color3.fromRGB(150, 144, 138), ZIndex = 6 }, trapButton)
	corner(9, trapIcon)
	for i = 1, 3 do
		new("Frame", { Size = UDim2.fromOffset(3, 8), Position = UDim2.fromOffset(i * 5 + 1, -4), BackgroundColor3 = Color3.fromRGB(210, 204, 196), ZIndex = 6 }, trapIcon)
	end
	trapLabel = textLabel(trapButton, {
		Name = "DK_TrapCount",
		Text = "x3",
		Size = UDim2.new(1, -42, 0, 26),
		Position = UDim2.fromOffset(42, 6),
		Font = Enum.Font.GothamBlack,
		TextColor3 = TEAL,
		ZIndex = 6,
	})
	textLabel(trapButton, {
		Text = "TRAP",
		Size = UDim2.new(1, -42, 0, 14),
		Position = UDim2.new(0, 42, 1, -22),
		Font = Enum.Font.GothamBold,
		TextColor3 = MUTED,
		TextScaled = false,
		TextSize = 12,
		ZIndex = 6,
	})
	trapButton.MouseButton1Click:Connect(function()
		Sfx.play("ui_click")
		request(Net.REQ.PLACE_TRAP, {})
	end)

	-- Divine banner
	divineBanner = new("Frame", {
		Size = UDim2.fromOffset(300, 34),
		Position = UDim2.new(0.5, 0, 0, 40),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.1,
		Visible = false,
	}, root)
	corner(17, divineBanner)
	stroke(PURPLE, 1.5, 0.2, divineBanner)
	divineLabel = textLabel(divineBanner, { Text = "", Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold })
	pad(4, divineLabel)

	-- Sovereign's Gaze warning banner (red-light/green-light climb cue)
	gazeBanner = new("Frame", {
		Name = "DK_SovereignGazeBanner",
		Size = UDim2.new(1, -48, 0, 46),
		Position = UDim2.fromScale(0.5, 0.16),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.08,
		Visible = false,
		ZIndex = 11,
	}, root)
	new("UISizeConstraint", { MaxSize = Vector2.new(460, 50), MinSize = Vector2.new(250, 42) }, gazeBanner)
	corner(14, gazeBanner)
	gazeStroke = stroke(CORAL, 2.5, 0.05, gazeBanner)
	gazeLabel = textLabel(gazeBanner, { Text = "", Size = UDim2.fromScale(1, 1), TextColor3 = GOLD, Font = Enum.Font.GothamBlack, ZIndex = 12 })
	pad(8, gazeLabel)

	-- Global server luck boost banner
	luckBanner = new("Frame", {
		Name = "DK_LuckBanner",
		Size = UDim2.fromOffset(320, 32),
		Position = UDim2.new(0.5, 0, 0, 74),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.08,
		Visible = false,
		ZIndex = 4,
	}, root)
	corner(16, luckBanner)
	stroke(GOLD, 2, 0.1, luckBanner)
	luckLabel = textLabel(luckBanner, { Text = "", Size = UDim2.fromScale(1, 1), TextColor3 = GOLD, Font = Enum.Font.GothamBlack, ZIndex = 5 })
	pad(6, luckLabel)

	-- Automated 15-min server mutation event timer pill
	eventBanner = new("Frame", {
		Name = "DK_EventTimer",
		Size = UDim2.fromOffset(320, 30),
		Position = UDim2.new(0.5, 0, 0, 74),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.08,
		Visible = false,
		ZIndex = 4,
	}, root)
	corner(15, eventBanner)
	eventStroke = stroke(TEAL, 2, 0.12, eventBanner)
	eventLabel = textLabel(eventBanner, { Text = "", Size = UDim2.fromScale(1, 1), TextColor3 = TEXT, Font = Enum.Font.GothamBlack, ZIndex = 5 })
	pad(6, eventLabel)

	-- Global announcement banner when a server mutation event starts
	eventAnnounce = new("Frame", {
		Name = "DK_EventAnnouncement",
		Size = UDim2.new(1, -40, 0, 52),
		Position = UDim2.fromScale(0.5, 0.18),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.06,
		Visible = false,
		ZIndex = 11,
	}, root)
	new("UISizeConstraint", { MaxSize = Vector2.new(540, 56), MinSize = Vector2.new(260, 46) }, eventAnnounce)
	corner(16, eventAnnounce)
	eventAnnounceStroke = stroke(GOLD, 2.5, 0.05, eventAnnounce)
	eventAnnounceLabel = textLabel(eventAnnounce, { Text = "", Size = UDim2.fromScale(1, 1), TextColor3 = GOLD, Font = Enum.Font.GothamBlack, TextWrapped = true, ZIndex = 12 })
	pad(8, eventAnnounceLabel)

	-- One-time 15-minute Starter Pack countdown popup (hidden when ID == 0)
	starterPopup = new("Frame", {
		Name = "DK_StarterPackPopup",
		Size = UDim2.new(1, -32, 0, 152),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = CARD,
		Visible = false,
		ZIndex = 12,
	}, root)
	new("UISizeConstraint", { MaxSize = Vector2.new(360, 168), MinSize = Vector2.new(280, 152) }, starterPopup)
	corner(18, starterPopup)
	stroke(GOLD, 2.5, 0.05, starterPopup)
	pad(12, starterPopup)
	textLabel(starterPopup, { Text = "STARTER PACK", Size = UDim2.new(1, -48, 0, 26), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = GOLD, Font = Enum.Font.GothamBlack, ZIndex = 13 })
	local starterClose = new("TextButton", {
		Size = UDim2.fromOffset(44, 44),
		Position = UDim2.new(1, -40, 0, -6),
		BackgroundColor3 = CARD2,
		Text = "X",
		Font = Enum.Font.GothamBlack,
		TextColor3 = TEXT,
		TextScaled = true,
		ZIndex = 13,
	}, starterPopup)
	corner(22, starterClose)
	starterClose.MouseButton1Click:Connect(function()
		Sfx.play("ui_close")
		state.starterPackDismissed = true
		starterPopup.Visible = false
	end)
	textLabel(starterPopup, {
		Text = "1 Rare Dragon  ·  2x Speed (15m)  ·  1 Instant Hatch Token",
		Size = UDim2.new(1, 0, 0, 36),
		Position = UDim2.fromOffset(0, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		TextScaled = false,
		TextSize = 14,
		Font = Enum.Font.GothamBold,
		TextColor3 = TEXT,
		ZIndex = 13,
	})
	starterTimerLabel = textLabel(starterPopup, {
		Text = "New-player offer  ·  15:00",
		Size = UDim2.new(1, 0, 0, 20),
		Position = UDim2.fromOffset(0, 72),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = TEAL,
		Font = Enum.Font.GothamBold,
		ZIndex = 13,
	})
	starterBuyBtn = new("TextButton", {
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.new(0, 0, 1, -44),
		BackgroundColor3 = GOLD,
		Text = "GET STARTER PACK",
		Font = Enum.Font.GothamBlack,
		TextColor3 = INK,
		TextScaled = true,
		ZIndex = 13,
	}, starterPopup)
	corner(12, starterBuyBtn)
	pad(6, starterBuyBtn)
	starterBuyBtn.MouseButton1Click:Connect(function()
		local spId = productId("starterPack")
		if spId > 0 then
			MarketplaceService:PromptProductPurchase(localPlayer, spId)
		end
	end)
	if productId("starterPack") > 0 then
		fetchPrice(productId("starterPack"), Enum.InfoType.Product, starterBuyBtn, "GET PACK  ·  ")
	end

	-- Live Friend Boost badge (+10% passive income per Roblox friend in server)
	friendBadge = new("Frame", {
		Name = "DK_FriendBadge",
		Size = UDim2.fromOffset(176, 30),
		Position = UDim2.new(1, -186, 0, 74),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.08,
		Visible = false,
		ZIndex = 4,
	}, root)
	corner(15, friendBadge)
	stroke(GREEN, 2, 0.1, friendBadge)
	friendBadgeLabel = textLabel(friendBadge, {
		Text = "+10% FRIEND BOOST",
		Size = UDim2.fromScale(1, 1),
		TextColor3 = GREEN,
		Font = Enum.Font.GothamBlack,
		ZIndex = 5,
	})
	pad(6, friendBadgeLabel)

	-- First-hatch celebration popup (shown when the player hatches their very first egg)
	firstHatchPopup = new("Frame", {
		Name = "DK_FirstHatchPopup",
		Size = UDim2.new(1, -32, 0, 174),
		Position = UDim2.fromScale(0.5, 0.48),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = CARD,
		Visible = false,
		ZIndex = 14,
	}, root)
	new("UISizeConstraint", { MaxSize = Vector2.new(380, 186), MinSize = Vector2.new(280, 164) }, firstHatchPopup)
	corner(18, firstHatchPopup)
	stroke(GOLD, 3, 0.05, firstHatchPopup)
	pad(14, firstHatchPopup)
	textLabel(firstHatchPopup, {
		Text = "FIRST DRAGON HATCHED!",
		Size = UDim2.new(1, 0, 0, 26),
		TextColor3 = GOLD,
		Font = Enum.Font.GothamBlack,
		ZIndex = 15,
	})
	firstHatchTitle = textLabel(firstHatchPopup, {
		Text = "",
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 32),
		TextColor3 = TEXT,
		Font = Enum.Font.GothamBlack,
		ZIndex = 15,
	})
	firstHatchDetail = textLabel(firstHatchPopup, {
		Text = "",
		Size = UDim2.new(1, 0, 0, 38),
		Position = UDim2.fromOffset(0, 66),
		TextColor3 = TEAL,
		Font = Enum.Font.GothamBold,
		TextWrapped = true,
		TextScaled = false,
		TextSize = 14,
		ZIndex = 15,
	})
	local firstHatchOk = new("TextButton", {
		Size = UDim2.new(1, 0, 0, 42),
		Position = UDim2.new(0, 0, 1, -42),
		BackgroundColor3 = GOLD,
		Text = "AWESOME!",
		Font = Enum.Font.GothamBlack,
		TextColor3 = INK,
		TextScaled = true,
		ZIndex = 15,
	}, firstHatchPopup)
	corner(12, firstHatchOk)
	pad(6, firstHatchOk)
	firstHatchOk.MouseButton1Click:Connect(function()
		Sfx.play("ui_click")
		firstHatchPopup.Visible = false
		updateStarterPopup()
		HUD.hint("Next: Train Speed on your Kingdom Treadmill (300 G upgrade) or head north to Region 2!")
	end)

	-- Glossy 3D horizontal bottom-right Action Dock (STRIKE [F], RIDE [R], DASH [SHIFT])
	-- Matches the left rail's tactile candy-gradient 3D simulator button language.
	actionDock = new("Frame", {
		Name = "DK_ActionDock",
		Size = UDim2.fromOffset(212, 68),
		Position = UDim2.new(1, -14, 1, -14),
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 4,
	}, root)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
	}, actionDock)

	local function makeActionGrad(accent: Color3): ColorSequence
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0, accent:Lerp(Color3.new(1, 1, 1), 0.36)),
			ColorSequenceKeypoint.new(0.52, accent),
			ColorSequenceKeypoint.new(1, accent:Lerp(INK, 0.44)),
		})
	end

	type PadParts = {
		btn: TextButton,
		grad: UIGradient,
		rim: UIStroke,
		sheen: Frame,
		label: TextLabel,
		icon: ImageLabel,
	}

	local function buildActionPad(name: string, labelText: string, keyText: string, accent: Color3, iconId: string, order: number, onClick: () -> ()): PadParts
		local b = new("TextButton", {
			Name = name,
			Size = UDim2.fromOffset(64, 64),
			BackgroundColor3 = accent,
			BackgroundTransparency = 0,
			ClipsDescendants = true,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = order,
			ZIndex = 5,
		}, actionDock)
		corner(16, b)
		local bScale = new("UIScale", { Scale = 1 }, b)
		local grad = new("UIGradient", {
			Rotation = 90,
			Color = makeActionGrad(accent),
		}, b)
		local rim = stroke(accent:Lerp(Color3.fromRGB(255, 252, 240), 0.72), 2.4, 0.04, b)
		-- Top specular gloss strip
		local sheen = new("Frame", {
			Size = UDim2.new(1, -6, 0.44, 0),
			Position = UDim2.fromOffset(3, 3),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.62,
			ZIndex = 5,
		}, b)
		corner(12, sheen)
		new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.12),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}, sheen)
		-- Bottom 3D bevel lip
		local lip = new("Frame", {
			Size = UDim2.new(1, 0, 0, 6),
			Position = UDim2.new(0, 0, 1, -6),
			BackgroundColor3 = INK,
			BackgroundTransparency = 0.48,
			ZIndex = 5,
		}, b)
		corner(5, lip)
		-- Drop shadow + crisp icon
		new("ImageLabel", {
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.new(0.5, 0, 0, 10),
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundTransparency = 1,
			Image = iconId,
			ImageColor3 = INK,
			ImageTransparency = 0.56,
			ZIndex = 6,
		}, b)
		local icon = new("ImageLabel", {
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.new(0.5, 0, 0, 8),
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundTransparency = 1,
			Image = iconId,
			ZIndex = 7,
		}, b)
		local lbl = textLabel(b, {
			Text = labelText,
			Size = UDim2.new(1, -6, 0, 15),
			Position = UDim2.new(0, 3, 1, -20),
			TextColor3 = Color3.fromRGB(255, 253, 246),
			Font = Enum.Font.GothamBlack,
			TextScaled = true,
			ZIndex = 7,
		})
		stroke(INK, 2.0, 0.06, lbl)
		-- Corner keycap badge (desktop only)
		if not UserInputService.TouchEnabled and keyText ~= "" then
			local capW = (#keyText > 2) and 30 or 18
			local cap = new("Frame", {
				Size = UDim2.fromOffset(capW, 14),
				Position = UDim2.new(1, -4, 0, 4),
				AnchorPoint = Vector2.new(1, 0),
				BackgroundColor3 = INK,
				BackgroundTransparency = 0.22,
				ZIndex = 8,
			}, b)
			corner(5, cap)
			stroke(Color3.fromRGB(255, 250, 235), 1.0, 0.35, cap)
			textLabel(cap, {
				Text = keyText,
				Size = UDim2.fromScale(1, 1),
				TextColor3 = Color3.fromRGB(255, 250, 235),
				Font = Enum.Font.GothamBlack,
				TextScaled = true,
				ZIndex = 9,
			})
		end
		b.MouseButton1Down:Connect(function()
			TweenService:Create(bScale, TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 0.90 }):Play()
		end)
		b.MouseButton1Up:Connect(function()
			TweenService:Create(bScale, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		end)
		b.MouseLeave:Connect(function()
			TweenService:Create(bScale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
		end)
		b.MouseButton1Click:Connect(onClick)
		return { btn = b, grad = grad, rim = rim, sheen = sheen, label = lbl, icon = icon }
	end

	local dashEndAt = 0
	local dashReadyAt = 0
	local strikeReadyAt = 0
	-- Camera FOV is owned solely by StealFeel.luau via DashActive attribute.
	local function triggerDash()
		local treadSpd = tonumber(localPlayer:GetAttribute("TreadmillSpeed")) or 0
		if treadSpd > 0 then return end
		local nowT = os.clock()
		if nowT < dashReadyAt then return end
		local dur = Config.DASH_DURATION or 1.5
		local cd = Config.DASH_COOLDOWN or 6.0
		dashEndAt = nowT + dur
		dashReadyAt = nowT + cd
		Sfx.play("ui_click")
		request(Net.REQ.SPRINT, { dash = true })
	end
	local function triggerStrike()
		local nowT = os.clock()
		if nowT < strikeReadyAt then return end
		strikeReadyAt = nowT + 4.0
		Sfx.play("ui_click")
		request(Net.REQ.DRAGON_STRIKE, {})
	end
	local function triggerMount()
		Sfx.play("ui_click")
		request(Net.REQ.TOGGLE_MOUNT, {})
	end

	local strikePad = buildActionPad("DK_StrikeButton", "STRIKE", "F", CORAL, Config.ICONS.sword, 1, triggerStrike)
	local ridePad = buildActionPad("DK_RideButton", "RIDE", "R", PURPLE, Config.ICONS.dragon, 2, triggerMount)
	local dashPad = buildActionPad("DK_DashButton", "DASH", "SHF", TEAL, Config.ICONS.speed, 3, triggerDash)
	strikeButton = strikePad.btn
	rideButton = ridePad.btn
	sprintButton = dashPad.btn

	if not UserInputService.TouchEnabled then
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed then return end
			if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
				triggerDash()
			elseif input.KeyCode == Enum.KeyCode.R then
				triggerMount()
			elseif input.KeyCode == Enum.KeyCode.F then
				triggerStrike()
			end
		end)
	end
	task.spawn(function()
		while gui and gui.Parent do
			task.wait(0.1)
			local nowT = os.clock()
			local treadSpd = tonumber(localPlayer:GetAttribute("TreadmillSpeed")) or 0
			if treadSpd > 0 then
				sprintButton.BackgroundColor3 = CARD2
				sprintButton.BackgroundTransparency = 0.25
				dashPad.grad.Enabled = false
				dashPad.sheen.Visible = false
				dashPad.label.Text = "BELT"
				dashPad.label.TextColor3 = MUTED
				dashPad.rim.Color = MUTED
			elseif nowT < dashEndAt then
				sprintButton.BackgroundColor3 = GOLD
				sprintButton.BackgroundTransparency = 0
				dashPad.grad.Enabled = true
				dashPad.grad.Color = makeActionGrad(GOLD)
				dashPad.sheen.Visible = true
				dashPad.label.Text = "DASH!"
				dashPad.label.TextColor3 = Color3.fromRGB(255, 255, 248)
				dashPad.rim.Color = Color3.fromRGB(255, 248, 210)
			elseif nowT < dashReadyAt then
				local rem = dashReadyAt - nowT
				sprintButton.BackgroundColor3 = CARD2
				sprintButton.BackgroundTransparency = 0.16
				dashPad.grad.Enabled = false
				dashPad.sheen.Visible = false
				dashPad.label.Text = string.format("%.1fs", rem)
				dashPad.label.TextColor3 = MUTED
				dashPad.rim.Color = MUTED
			else
				sprintButton.BackgroundColor3 = TEAL
				sprintButton.BackgroundTransparency = 0
				dashPad.grad.Enabled = true
				dashPad.grad.Color = makeActionGrad(TEAL)
				dashPad.sheen.Visible = true
				dashPad.label.Text = "DASH"
				dashPad.label.TextColor3 = Color3.fromRGB(255, 255, 252)
				dashPad.rim.Color = Color3.fromRGB(220, 255, 248)
			end
			if strikeButton then
				if nowT < strikeReadyAt then
					local srem = strikeReadyAt - nowT
					strikeButton.BackgroundColor3 = CARD2
					strikeButton.BackgroundTransparency = 0.16
					strikePad.grad.Enabled = false
					strikePad.sheen.Visible = false
					strikePad.label.Text = string.format("%.1fs", srem)
					strikePad.label.TextColor3 = MUTED
					strikePad.rim.Color = MUTED
				else
					strikeButton.BackgroundColor3 = CORAL
					strikeButton.BackgroundTransparency = 0
					strikePad.grad.Enabled = true
					strikePad.grad.Color = makeActionGrad(CORAL)
					strikePad.sheen.Visible = true
					strikePad.label.Text = "STRIKE"
					strikePad.label.TextColor3 = Color3.fromRGB(255, 253, 246)
					strikePad.rim.Color = Color3.fromRGB(255, 224, 168)
				end
			end
			-- Live boost timer countdown badges.
			if boostSpeedPill then
				local spdLeft = math.max(0, state.speedBoostEndsAtLocal - nowT)
				boostSpeedPill.Visible = spdLeft > 0
				if spdLeft > 0 then
					boostSpeedText.Text = "2x SPD " .. Util.formatTime(math.ceil(spdLeft))
				end
			end
			if boostLuckPill then
				local luckLeft = state.serverLuck.active and math.max(0, (state.serverLuck.endsAt or 0) - os.time()) or 0
				boostLuckPill.Visible = luckLeft > 0
				if luckLeft > 0 then
					boostLuckText.Text = string.format("%gx LUCK %s", state.serverLuck.multiplier or 2, Util.formatTime(math.ceil(luckLeft)))
				end
			end
			if boostStreakPill then
				local streak = (state.cargo and tonumber(state.cargo.streak)) or 0
				boostStreakPill.Visible = streak >= 2
				if streak >= 2 then
					boostStreakText.Text = "STREAK x" .. tostring(streak)
				end
			end
			if rideButton then
				local riding = localPlayer:GetAttribute("RidingDragon") == true
				local accent = riding and GOLD or PURPLE
				rideButton.BackgroundColor3 = accent
				ridePad.grad.Color = makeActionGrad(accent)
				ridePad.rim.Color = riding and Color3.fromRGB(255, 248, 200) or Color3.fromRGB(228, 198, 255)
				ridePad.label.Text = riding and "OFF" or "RIDE"
			end
		end
	end)

	-- Subtle Slow-Mode toggle (shown only once speed is high).
	slowModeButton = new("TextButton", {
		Name = "SlowModeButton",
		Size = UDim2.fromOffset(96, 28),
		Position = UDim2.new(1, -14, 1, -88),
		AnchorPoint = Vector2.new(1, 1),
		BackgroundColor3 = CARD,
		Text = "SLOW: OFF",
		Font = Enum.Font.GothamBold,
		TextColor3 = MUTED,
		TextScaled = true,
		Visible = false,
		ZIndex = 5,
	}, root)
	corner(14, slowModeButton)
	stroke(MUTED, 1.4, 0.3, slowModeButton)
	pad(5, slowModeButton)
	local slowModeOn = false
	slowModeButton.MouseButton1Click:Connect(function()
		Sfx.play("ui_click")
		slowModeOn = not slowModeOn
		slowModeButton.BackgroundColor3 = slowModeOn and GOLD or CARD
		slowModeButton.TextColor3 = slowModeOn and INK or MUTED
		slowModeButton.Text = slowModeOn and "SLOW: ON" or "SLOW: OFF"
		request(Net.REQ.SLOW_MODE, { on = slowModeOn })
	end)

	actionButton = new("TextButton", {
		Size = UDim2.fromOffset(152, 40),
		Position = UDim2.new(1, -14, 1, -88),
		AnchorPoint = Vector2.new(1, 1),
		BackgroundColor3 = PURPLE,
		ClipsDescendants = true,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		ZIndex = 5,
	}, root)
	corner(16, actionButton)
	new("UIGradient", { Rotation = 90, Color = makeActionGrad(PURPLE) }, actionButton)
	stroke(GOLD, 2.2, 0.08, actionButton)
	actionButtonLabel = textLabel(actionButton, { Text = "", Size = UDim2.fromScale(1, 1), TextColor3 = Color3.fromRGB(255, 252, 240), Font = Enum.Font.GothamBlack, ZIndex = 6 })
	stroke(INK, 1.8, 0.08, actionButtonLabel)
	pad(6, actionButtonLabel)
	actionButton.MouseButton1Click:Connect(function()
		if state.divine and state.divine.open then
			request(Net.REQ.ENTER_DIVINE, {})
		else
			request(Net.REQ.ENTER_ARENA, {})
		end
	end)

	-- Conquest challenge
	challengeFrame = new("Frame", {
		Size = UDim2.new(1, -32, 0, 110),
		Position = UDim2.fromScale(0.5, 0.45),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = CARD,
		Visible = false,
	}, root)
	new("UISizeConstraint", { MaxSize = Vector2.new(340, 120), MinSize = Vector2.new(280, 110) }, challengeFrame)
	corner(14, challengeFrame)
	stroke(CORAL, 2, 0.1, challengeFrame)
	pad(12, challengeFrame)
	challengeLabel = textLabel(challengeFrame, { Text = "", Size = UDim2.new(1, 0, 0, 40), TextWrapped = true, Font = Enum.Font.GothamBold, TextScaled = true })
	local acceptRow = new("Frame", { Size = UDim2.new(1, 0, 0, 46), Position = UDim2.fromOffset(0, 54), BackgroundTransparency = 1 }, challengeFrame)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center }, acceptRow)
	-- Half-width buttons so the pair always fits the 280px minimum card width.
	local accept = new("TextButton", { Size = UDim2.new(0.5, -4, 0, 46), BackgroundColor3 = GREEN, Text = "ACCEPT", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, acceptRow)
	corner(10, accept)
	local decline = new("TextButton", { Size = UDim2.new(0.5, -4, 0, 46), BackgroundColor3 = CARD2, Text = "DECLINE", Font = Enum.Font.GothamBlack, TextColor3 = TEXT, TextScaled = true }, acceptRow)
	corner(10, decline)
	accept.MouseButton1Click:Connect(function()
		if state.challenge then
			request(Net.REQ.CONQUEST_RESPOND, { id = state.challenge.id, accept = true })
			state.challenge = nil
		end
		challengeFrame.Visible = false
	end)
	decline.MouseButton1Click:Connect(function()
		if state.challenge then
			request(Net.REQ.CONQUEST_RESPOND, { id = state.challenge.id, accept = false })
			state.challenge = nil
		end
		challengeFrame.Visible = false
	end)

	-- Battle frame
	battleFrame = new("Frame", {
		Size = UDim2.new(1, -32, 0, 148),
		Position = UDim2.new(0.5, 0, 1, -150),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.08,
		Visible = false,
	}, root)
	new("UISizeConstraint", { MaxSize = Vector2.new(560, 160), MinSize = Vector2.new(280, 148) }, battleFrame)
	corner(14, battleFrame)
	stroke(PURPLE, 1.5, 0.3, battleFrame)
	pad(10, battleFrame)

	-- Overlay / panel (ZIndex 20+ sits cleanly above rail, MORE drawer, RUN!!, and Sovereign Gaze banner)
	overlay = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Active = true,
		Visible = false,
		ZIndex = 20,
	}, root)
	panelCard = new("Frame", {
		Size = UDim2.fromScale(0.92, 0.86),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = CARD,
		ZIndex = 21,
	}, overlay)
	corner(18, panelCard)
	stroke(GOLD, 2.2, 0.12, panelCard)
	pad(14, panelCard)
	panelScale = new("UIScale", { Name = "DK_ModalScale", Scale = 1 }, panelCard)
	local headerBar = new("Frame", {
		Name = "DK_ModalHeader",
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.fromOffset(0, 0),
		BackgroundColor3 = Color3.fromRGB(58, 44, 108),
		ZIndex = 21,
	}, panelCard)
	corner(12, headerBar)
	new("UIGradient", {
		Rotation = 0,
		Color = ColorSequence.new(Color3.fromRGB(98, 66, 168), Color3.fromRGB(40, 92, 138)),
	}, headerBar)
	stroke(GOLD, 1.4, 0.38, headerBar)
	panelTitle = textLabel(headerBar, { Text = "", Size = UDim2.new(1, -60, 0, 28), Position = UDim2.fromOffset(12, 6), Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(255, 248, 224), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 22 })
	local close = new("TextButton", {
		Size = UDim2.fromOffset(36, 36),
		Position = UDim2.new(1, -38, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = CARD2,
		Text = "X",
		Font = Enum.Font.GothamBlack,
		TextColor3 = TEXT,
		TextScaled = true,
		ZIndex = 23,
	}, headerBar)
	corner(18, close)
	stroke(GOLD, 1.2, 0.45, close)
	close.MouseButton1Click:Connect(function() HUD.close() end)
	panelBody = new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, -50),
		Position = UDim2.fromOffset(0, 50),
		BackgroundTransparency = 1,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = GOLD,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = 22,
	}, panelCard)
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, panelBody)


	-- Responsive, de-cluttered layout: compact top pills, slim 4-button left
	-- column + MORE drawer, single non-stacking top banner, and slim bottom
	-- micro-bar for SPD/STR.
	local function layout()
		if not gui then return end
		local size = root.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			local cam = workspace.CurrentCamera
			size = cam and cam.ViewportSize or Vector2.new(800, 600)
		end
		local w = size.X
		local h = size.Y
		local narrow = w < 600 and h >= w
		local compact = (not narrow) and h < 340
		compactUi = compact or narrow

		-- Content-fit 3 top currency pills in a single slim row.
		local pillW = narrow and math.clamp(math.floor((w - 36) / 3), 94, 124) or 132
		for _, p in topPills do
			p.Size = UDim2.fromOffset(pillW, PILL_H)
		end
		topBar.Size = UDim2.fromOffset(pillW * 3 + 16, PILL_H)
		topBar.Position = UDim2.fromOffset(10, 8)
		local topBottom = 8 + PILL_H

		-- Single non-stacking banner priority: active Event > Divine > Luck > Countdown.
		local hasActiveEvent = state.serverEvent and state.serverEvent.active == true
		local hasDivine = state.divine and state.divine.open == true
		local hasLuck = state.serverLuck and state.serverLuck.active == true
		local hasCountdown = (not hasActiveEvent) and state.serverEvent and (state.serverEvent.nextEventAt or 0) > 0
		local activeBanner: Frame? = nil
		if eventBanner then eventBanner.Visible = false end
		if divineBanner then divineBanner.Visible = false end
		if luckBanner then luckBanner.Visible = false end
		if hasActiveEvent and eventBanner then
			activeBanner = eventBanner
		elseif hasDivine and divineBanner then
			activeBanner = divineBanner
		elseif hasLuck and luckBanner then
			activeBanner = luckBanner
		end
		if not activeBanner and hasCountdown and eventBanner then
			activeBanner = eventBanner
		end
		-- Under 656px the right-hand badge would cover the currency pills: drop it.
		if w < 656 then
			activeBanner = nil
		end
		if activeBanner then activeBanner.Visible = true end
		local bannerH = activeBanner and 26 or 0

		-- Slim 4-button vertical rail + toggleable MORE drawer.
		local btnW = (compact or narrow) and 54 or 60
		local btnH = (compact or narrow) and 44 or 50
		for _, b in railButtonsList do
			b.Size = UDim2.fromOffset(btnW, btnH)
		end
		local railW = btnW + 4
		local railH = btnH * 4 + 12
		rail.Size = UDim2.fromOffset(railW, railH)
		local railY = topBottom + (narrow and (bannerH > 0 and 40 or 38) or 8)
		rail.Position = UDim2.fromOffset(10, railY)
		if moreDrawer then
			moreDrawer.Position = UDim2.fromOffset(10 + railW + 6, railY)
		end

		-- Zero-overlap top row: Currencies (top-left) | ONLY GoalBar (top-center when >=1200px, else row 2) | Event/Divine/Luck badge (top-right).
		local rightBadgeW = (compact or narrow) and 176 or 224
		local rightStackY = 10
		if activeBanner then
			activeBanner.AnchorPoint = Vector2.new(1, 0)
			activeBanner.Size = UDim2.fromOffset(rightBadgeW, 28)
			activeBanner.Position = UDim2.new(1, -10, 0, rightStackY)
			rightStackY += 34
		end
		local friendW = (compact or narrow) and 144 or 164
		if w < 656 then
			rightStackY = topBottom + 44 -- below the row 2 goal bar
		end
		if friendBadge then
			friendBadge.Size = UDim2.fromOffset(friendW, 26)
			friendBadge.Position = UDim2.new(1, -(friendW + 10), 0, rightStackY)
		end

		local topBarRight = 10 + (pillW * 3 + 16)
		local bannerLeft = activeBanner and (w - rightBadgeW - 10) or (w - 10)
		local availMid = bannerLeft - topBarRight - 24
		local goalOnRow1 = (w >= 1200) and (availMid >= 180)

		local leftBound = 10 + railW + 10
		local rightBound = w - (rightBadgeW + 20)
		local bandW = math.max(160, rightBound - leftBound)
		if boostStrip then
			boostStrip.Position = UDim2.fromOffset(narrow and 14 or leftBound, goalOnRow1 and (topBottom + 2) or (topBottom + 38))
		end
		hintLabel.Visible = true
		hintLabel.AnchorPoint = Vector2.new(0.5, 0)
		local hintW = math.clamp(narrow and (w - 28) or math.min(bandW, 440), 200, 440)
		hintLabel.Position = UDim2.new(0.5, 0, 0, goalOnRow1 and (topBottom + 10) or (topBottom + 44))
		hintLabel.Size = UDim2.fromOffset(hintW, 20)

		-- Horizontal glossy 3D action dock anchored bottom-right. Touch lifts above jump.
		local dockY = -14
		if UserInputService.TouchEnabled then
			dockY = (math.min(w, h) <= 500) and -96 or -210
		end
		if narrow then
			dockY = math.min(dockY, -64)
		end
		local padSz = (compact or narrow) and 54 or 64
		if actionDock then
			actionDock.AnchorPoint = Vector2.new(1, 1)
			actionDock.Position = UDim2.new(1, -14, 1, dockY)
			actionDock.Size = UDim2.fromOffset(padSz * 3 + 16, padSz + 4)
		end
		for _, padBtn in { strikeButton, rideButton, sprintButton } do
			if padBtn then
				padBtn.Size = UDim2.fromOffset(padSz, padSz)
			end
		end
		actionButton.AnchorPoint = Vector2.new(1, 1)
		actionButton.Position = UDim2.new(1, -14, 1, dockY - padSz - 10)
		slowModeButton.AnchorPoint = Vector2.new(1, 1)
		slowModeButton.Position = UDim2.new(1, -14, 1, dockY - padSz - (actionButton.Visible and 56 or 10))
		stats.AnchorPoint = Vector2.new(0.5, 1)
		stats.Position = UDim2.new(0.5, 0, 1, -14)
		cargoFrame.AnchorPoint = Vector2.new(0.5, 1)
		cargoFrame.Position = UDim2.new(0.5, 0, 1, -98) -- 8px above DROP / TRAP
		if narrow then
			toastFrame.Position = UDim2.new(0.5, 0, 1, -142)
			toastFrame.Size = UDim2.new(1, -28, 0, 34)
			cargoFrame.Size = UDim2.fromOffset(math.clamp(w - 24, 220, 420), 34)
		elseif compact then
			toastFrame.Position = UDim2.new(0.5, 0, 1, -62)
			toastFrame.Size = UDim2.new(1, -32, 0, 34)
			cargoFrame.Size = UDim2.fromOffset(math.clamp(w - 300, 220, 400), 34)
		else
			toastFrame.Position = UDim2.new(0.5, 0, 1, -62)
			toastFrame.Size = UDim2.new(1, -32, 0, 66)
			cargoFrame.Size = UDim2.fromOffset(math.clamp(w - (leftBound * 2), 220, 440), 36)
		end
		panelCard.Size = narrow and UDim2.fromScale(0.94, 0.9) or UDim2.fromScale(0.92, 0.88)
		if panelScale then
			panelScale.Scale = (h < 420) and math.clamp(h / 420, 0.74, 1.0) or 1.0
		end
		if goalBar then
			goalBar.Visible = w >= 420
			if goalOnRow1 then
				local goalW = math.clamp(availMid, 180, 280)
				local midX = math.floor((topBarRight + bannerLeft) * 0.5)
				goalBar.Size = UDim2.fromOffset(goalW, 30)
				goalBar.Position = UDim2.fromOffset(midX, 10)
			else
				local row2MaxW = math.clamp(w - (narrow and 28 or (leftBound * 2)), 180, 320)
				-- Stay left of the friend badge, which shares this height on short widths.
				if w >= 656 and friendBadge and friendBadge.Visible then
					row2MaxW = math.clamp(w - (friendW * 2) - 36, 180, row2MaxW)
				end
				goalBar.Size = UDim2.fromOffset(row2MaxW, 28)
				goalBar.Position = UDim2.new(0.5, 0, 0, topBottom + 8)
			end
		end
		runButtons.AnchorPoint = Vector2.new(0.5, 1)
		runButtons.Position = UDim2.new(0.5, 0, 1, -16)
		runBanner.Size = narrow and UDim2.fromOffset(180, 54) or (compact and UDim2.fromOffset(190, 54) or UDim2.fromOffset(230, 62))
		runBanner.Position = narrow and UDim2.fromScale(0.5, 0.32) or (compact and UDim2.fromScale(0.5, 0.28) or UDim2.fromScale(0.5, 0.22))
	end
	HUD.layout = layout
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, _passId, _purchased)
		if player == localPlayer then
			request(Net.REQ.CHECK_GAMEPASSES, {})
		end
	end)
	layout()

	HUD.refreshAll()
end

-- Content ---------------------------------------------------------------------

local function row(parent: Instance, height: number): Frame
	local baseZ = (panelBody and panelBody.ZIndex or 22) + 1
	local r = new("Frame", { Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = CARD2, BackgroundTransparency = 0.15, ZIndex = baseZ, Visible = true }, parent)
	corner(12, r)
	return r
end

local function emptyNote(parent: Instance, text: string)
	local baseZ = (panelBody and panelBody.ZIndex or 22) + 1
	textLabel(parent, { Text = text, Size = UDim2.new(1, 0, 0, 60), TextColor3 = MUTED, Font = Enum.Font.GothamMedium, TextWrapped = true, ZIndex = baseZ, Visible = true })
end

local function isCompact(): boolean
	local s = root.AbsoluteSize
	return s.X >= 560 or s.X > s.Y
end

-- Button strip for a row: on landscape phones buttons sit on the right of the
-- row (compact horizontal cards, more rows visible per scroll); on narrow
-- portrait they sit in a full-width row underneath the text.
local function buttonStrip(r: Frame, rowH: number, totalW: number): Frame
	if isCompact() then
		local f = new("Frame", {
			Size = UDim2.fromOffset(totalW, 44),
			Position = UDim2.new(1, -10, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			BackgroundTransparency = 1,
		}, r)
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 8),
			VerticalAlignment = Enum.VerticalAlignment.Center,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, f)
		return f
	end
	local f = new("Frame", { Size = UDim2.new(1, -20, 0, 44), Position = UDim2.fromOffset(10, rowH - 54), BackgroundTransparency = 1 }, r)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, f)
	return f
end

local function iconTile(parent: Instance, accent: Color3, glyph: string, iconId: string?, yPos: number): Frame
	local tile = new("Frame", {
		Size = UDim2.fromOffset(52, 52),
		Position = UDim2.fromOffset(10, yPos),
		BackgroundColor3 = accent,
	}, parent)
	corner(12, tile)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.28), accent:Lerp(INK, 0.42)),
	}, tile)
	stroke(accent:Lerp(Color3.new(1, 1, 1), 0.5), 2, 0.12, tile)
	if iconId and #iconId > 0 then
		new("ImageLabel", {
			Size = UDim2.fromOffset(30, 30),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Image = iconId,
		}, tile)
	else
		local lbl = textLabel(tile, {
			Text = glyph,
			Size = UDim2.new(1, -8, 1, -8),
			Position = UDim2.fromOffset(4, 4),
			Font = Enum.Font.GothamBlack,
			TextColor3 = Color3.fromRGB(255, 252, 244),
		})
		stroke(INK, 1.8, 0.15, lbl)
	end
	return tile
end

local function pillStrip(parent: Instance, xPos: number, yPos: number, widthUDim: UDim): Frame
	local strip = new("Frame", {
		Size = UDim2.new(widthUDim.Scale, widthUDim.Offset, 0, 20),
		Position = UDim2.fromOffset(xPos, yPos),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
	}, parent)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 5),
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, strip)
	return strip
end

local function statPill(parent: Instance, text: string, bgCol: Color3, fgCol: Color3, order: number): Frame
	local f = new("Frame", {
		Size = UDim2.fromOffset(0, 19),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = bgCol,
		BackgroundTransparency = 0.1,
		LayoutOrder = order,
	}, parent)
	corner(8, f)
	stroke(fgCol, 1.2, 0.45, f)
	new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2) }, f)
	textLabel(f, {
		Text = text,
		Size = UDim2.fromOffset(0, 15),
		AutomaticSize = Enum.AutomaticSize.X,
		TextScaled = false,
		TextSize = 11,
		Font = Enum.Font.GothamBlack,
		TextColor3 = fgCol,
	})
	return f
end

local function glossyButton(parent: Instance, text: string, accent: Color3, affordable: boolean, size: UDim2, pos: UDim2?, anchor: Vector2?): TextButton
	local baseCol = affordable and accent or Color3.fromRGB(58, 56, 74)
	local fgCol = affordable and INK or MUTED
	local props: any = {
		Size = size,
		BackgroundColor3 = baseCol,
		Text = text,
		Font = Enum.Font.GothamBlack,
		TextColor3 = fgCol,
		TextScaled = true,
	}
	if pos then props.Position = pos end
	if anchor then props.AnchorPoint = anchor end
	local b = new("TextButton", props, parent)
	corner(11, b)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(baseCol:Lerp(Color3.new(1, 1, 1), affordable and 0.24 or 0.08), baseCol:Lerp(INK, 0.26)),
	}, b)
	stroke(affordable and baseCol:Lerp(Color3.new(1, 1, 1), 0.55) or Color3.fromRGB(94, 90, 114), 1.8, affordable and 0.12 or 0.35, b)
	pad(6, b)
	return b
end

local function renderEggs()
	local eggs = state.inventory.eggs or {}
	if #eggs == 0 then
		emptyNote(panelBody, "No eggs yet. Find a nest in the wilderness and steal one.")
		return
	end
	local compact = isCompact()
	local rowH = compact and 78 or 124
	local tokens = math.max(0, math.floor(tonumber(state.profile.instantHatchTokens) or 0))
	local instantProdId = productId("instantHatch")
	local totalW = (tokens > 0 or instantProdId > 0) and 356 or 280
	for i, egg in eggs do
		local r = row(panelBody, rowH)
		r.LayoutOrder = i
		local sp = Species.get(egg.speciesId)
		local design = Eggs.design(egg.speciesId)
		local rc = rarityColor(egg.rarity)
		stroke(rc, 1.8, 0.22, r)
		new("UIGradient", {
			Rotation = 0,
			Color = ColorSequence.new(CARD2:Lerp(rc, 0.18), CARD2),
		}, r)
		iconTile(r, design.shellColor, "EGG", Config.ICONS.egg, compact and 13 or 12)
		local tw = compact and UDim2.new(1, -(72 + totalW + 20), 0, 22) or UDim2.new(1, -82, 0, 22)
		textLabel(r, { Text = (egg.mutation and (egg.mutation .. " ") or "") .. sp.name, Size = tw, Position = UDim2.fromOffset(72, compact and 12 or 10), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack })
		local strip = pillStrip(r, 72, compact and 40 or 38, UDim.new(tw.X.Scale, tw.X.Offset))
		statPill(strip, string.upper(sp.rarity), rc:Lerp(INK, 0.65), rc, 1)
		statPill(strip, string.upper(egg.sizeClass or "NORMAL"), CARD, TEXT, 2)
		if egg.mutation then
			statPill(strip, string.upper(egg.mutation), PURPLE:Lerp(INK, 0.65), PURPLE, 3)
		end
		local status = egg.incubating and "READY" or (egg.placed and "HATCH" or "PLACE")
		if egg.incubating and egg.readyAt and egg.readyAt > os.time() then
			status = Util.formatTime(egg.readyAt - os.time())
		end
		local actionColor = egg.incubating and GOLD or (egg.placed and GREEN or TEAL)
		local btnRow = buttonStrip(r, rowH, totalW)
		local action = glossyButton(btnRow, status, actionColor, true, UDim2.fromOffset(96, 42))
		local uid = egg.uid
		action.MouseButton1Click:Connect(function()
			if egg.incubating or egg.placed then
				request(Net.REQ.HATCH, { uid = uid })
			else
				request(Net.REQ.PLACE_EGG, { uid = uid })
			end
		end)
		local sell = glossyButton(btnRow, "SELL", CORAL, true, UDim2.fromOffset(88, 42))
		sell.MouseButton1Click:Connect(function()
			Sfx.play("coin", 0.75)
			request(Net.REQ.SELL_EGG, { uid = uid })
		end)
		if egg.incubating then
			local speed = glossyButton(btnRow, "SPEED", TEAL, true, UDim2.fromOffset(72, 42))
			speed.MouseButton1Click:Connect(function()
				request(Net.REQ.HATCH_SPEED, { uid = uid })
			end)
			if egg.readyAt and egg.readyAt > os.time() then
				if tokens > 0 then
					local tokBtn = glossyButton(btnRow, "TOKEN x" .. tokens, GOLD, true, UDim2.fromOffset(74, 42))
					tokBtn.MouseButton1Click:Connect(function()
						request(Net.REQ.USE_INSTANT_HATCH_TOKEN, { uid = uid })
					end)
				elseif instantProdId > 0 then
					local instBtn = glossyButton(btnRow, "INSTANT", PURPLE, true, UDim2.fromOffset(74, 42))
					fetchPrice(instantProdId, Enum.InfoType.Product, instBtn)
					instBtn.MouseButton1Click:Connect(function()
						MarketplaceService:PromptProductPurchase(localPlayer, instantProdId)
					end)
				end
			end
		end
	end
end

local function collectTableEntries(tbl: any): { any }
	local list = {}
	if type(tbl) ~= "table" then return list end
	for _, v in pairs(tbl) do
		if type(v) == "table" then
			table.insert(list, v)
		end
	end
	return list
end

local function renderDragons()
	local dragons = collectTableEntries(state.inventory and state.inventory.dragons)
	if #dragons == 0 then
		emptyNote(panelBody, "No dragons yet. Hatch an egg to meet your first companion.")
		return
	end
	local compact = isCompact()
	local rowH = compact and 78 or 124
	local totalW = 276
	local team = (state.inventory and state.inventory.team) or state.profile.team or {}
	local displayed = (state.inventory and state.inventory.displayed) or state.profile.displayed or {}
	for i, d in ipairs(dragons) do
		local r = row(panelBody, rowH)
		r.LayoutOrder = i
		local sp = Species.get(d.speciesId)
		local mutInfo = Eggs.mutationInfo(d.mutation)
		local rc = rarityColor(sp.rarity)
		stroke(rc, 1.8, 0.2, r)
		new("UIGradient", {
			Rotation = 0,
			Color = ColorSequence.new(CARD2:Lerp(rc, 0.18), CARD2),
		}, r)
		local tileColor = sp.colors.primary
		if mutInfo and mutInfo.colorHex then
			local okHex, parsed = pcall(Color3.fromHex, mutInfo.colorHex)
			if okHex and parsed then tileColor = parsed end
		end
		iconTile(r, tileColor, string.upper(string.sub(sp.name, 1, 2)), Config.ICONS.dragon, compact and 13 or 12)
		local tw = compact and UDim2.new(1, -(72 + totalW + 20), 0, 22) or UDim2.new(1, -82, 0, 22)
		local mutPrefix = d.mutation and (d.mutation .. " ") or ""
		local mutMult = Eggs.mutationMultiplier(d.mutation)
		local gps = math.max(1, math.floor((sp.incomePerMinute * mutMult) / 60 + 0.5))
		textLabel(r, { Text = mutPrefix .. (d.name or sp.name), Size = tw, Position = UDim2.fromOffset(72, compact and 12 or 10), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack })
		local strip = pillStrip(r, 72, compact and 40 or 38, UDim.new(tw.X.Scale, tw.X.Offset))
		statPill(strip, "+" .. Util.formatNumber(gps) .. " G/s", GOLD:Lerp(INK, 0.65), GOLD, 1)
		statPill(strip, string.upper(sp.rarity), rc:Lerp(INK, 0.65), rc, 2)
		statPill(strip, string.upper(sp.element), CARD, TEAL, 3)
		if d.mutation then
			statPill(strip, string.upper(d.mutation) .. " " .. tostring(mutMult) .. "x", PURPLE:Lerp(INK, 0.65), PURPLE, 4)
		end
		local btnRow = buttonStrip(r, rowH, totalW)
		local inTeam = table.find(team, d.uid) ~= nil
		local teamBtn = glossyButton(btnRow, inTeam and "EQUIPPED" or "EQUIP", GOLD, inTeam, UDim2.fromOffset(92, 42))
		if not inTeam then teamBtn.TextColor3 = TEXT end
		teamBtn.MouseButton1Click:Connect(function()
			local newTeam = {}
			for _, uid in team do if uid ~= d.uid then table.insert(newTeam, uid) end end
			if not inTeam then table.insert(newTeam, d.uid) end
			request(Net.REQ.EQUIP_TEAM, { uids = newTeam })
		end)
		local inDisplay = table.find(displayed, d.uid) ~= nil
		local dispBtn = glossyButton(btnRow, inDisplay and "SHOWN" or "SHOW", PURPLE, inDisplay, UDim2.fromOffset(92, 42))
		if not inDisplay then dispBtn.TextColor3 = TEXT end
		dispBtn.MouseButton1Click:Connect(function()
			request(Net.REQ.DISPLAY_DRAGON, { uid = d.uid })
		end)
		local sellBtn = glossyButton(btnRow, "SELL", CORAL, true, UDim2.fromOffset(76, 42))
		sellBtn.MouseButton1Click:Connect(function()
			Sfx.play("coin", 0.75)
			request(Net.REQ.SELL_DRAGON, { uid = d.uid })
		end)
	end
end

local function renderShop()
	local compact = isCompact()
	local rowH = compact and 86 or 112
	local coins = tonumber(state.profile and state.profile.coins) or 0
	local supHeader = textLabel(panelBody, { Text = "SUPPLIES & GEAR", Size = UDim2.new(1, 0, 0, 20), TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack })
	supHeader.LayoutOrder = 1
	local shopAccents = { GOLD, TEAL, CORAL, GREEN, PURPLE }
	local shopIcons = { Config.ICONS.shop, Config.ICONS.speed, Config.ICONS.egg, Config.ICONS.strength, Config.ICONS.sword }
	for i, item in Upgrades.Shop do
		local r = row(panelBody, rowH)
		r.LayoutOrder = 1 + i
		local accent = shopAccents[((i - 1) % #shopAccents) + 1]
		local canAfford = coins >= (item.cost or 0)
		stroke(canAfford and accent or Color3.fromRGB(78, 74, 98), 1.6, canAfford and 0.28 or 0.45, r)
		new("UIGradient", {
			Rotation = 0,
			Color = ColorSequence.new(CARD2:Lerp(accent, 0.14), CARD2),
		}, r)
		iconTile(r, accent, string.upper(string.sub(item.name, 1, 2)), shopIcons[((i - 1) % #shopIcons) + 1], math.floor((rowH - 52) * 0.5))
		textLabel(r, { Text = item.name, Size = UDim2.new(1, -206, 0, 22), Position = UDim2.fromOffset(72, 10), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack })
		textLabel(r, { Text = item.description, Size = UDim2.new(1, -206, 0, 44), Position = UDim2.fromOffset(72, 34), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium, TextWrapped = true, TextScaled = false, TextSize = 13 })
		local buy = glossyButton(r, "BUY · " .. Util.formatNumber(item.cost) .. " G", canAfford and GOLD or CARD, canAfford, UDim2.fromOffset(122, 44), UDim2.new(1, -10, 0.5, 0), Vector2.new(1, 0.5))
		local id = item.id
		buy.MouseButton1Click:Connect(function()
			Sfx.play("coin", 0.85)
			request(Net.REQ.SHOP_BUY, { itemId = id })
		end)
	end

	-- Optional Robux Developer Products (each card stays hidden when its ID is 0).
	local devOffers = {
		{
			key = "starterPack",
			name = "Starter Pack (One-Time)",
			description = "1 Rare Dragon + 2x Speed Boost (15m) + 1 Instant Hatch Token.",
			accent = GOLD,
		},
		{
			key = "instantHatch",
			name = "Instant Hatch",
			description = "Immediately finishes an active incubating egg hatch.",
			accent = PURPLE,
		},
		{
			key = "serverLuckBoost",
			name = "2x Server Luck Boost",
			description = "Grants 2x Rare & Mythical egg spawn luck for the entire server (15m).",
			accent = TEAL,
		},
	}
	local shownDevHeader = false
	local order = 100
	for _, offer in devOffers do
		local pid = productId(offer.key)
		if pid > 0 then
			if not shownDevHeader then
				shownDevHeader = true
				local h = textLabel(panelBody, { Text = "BOOSTS & PACKS (OPTIONAL ROBUX)", Size = UDim2.new(1, 0, 0, 20), TextColor3 = TEAL, TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack })
				h.LayoutOrder = order
			end
			order += 1
			local r = row(panelBody, rowH)
			r.LayoutOrder = order
			stroke(offer.accent, 1.5, 0.45, r)
			local claimedStarter = offer.key == "starterPack" and state.profile.starterPackClaimed == true
			local desc = offer.description
			if offer.key == "starterPack" and not claimedStarter then
				local rem = math.max(0, state.starterPackEndsAtLocal - os.clock())
				if rem > 0 then
					desc = desc .. "  Offer window: " .. Util.formatTime(rem)
				end
			end
			textLabel(r, { Text = offer.name, Size = UDim2.new(1, -140, 0, 20), Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = offer.accent, Font = Enum.Font.GothamBold })
			textLabel(r, { Text = desc, Size = UDim2.new(1, -140, 0, 46), Position = UDim2.fromOffset(10, 30), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium, TextWrapped = true, TextScaled = false, TextSize = 13 })
			local buy = new("TextButton", {
				Size = UDim2.fromOffset(116, 44),
				Position = UDim2.new(1, -10, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				BackgroundColor3 = claimedStarter and CARD or offer.accent,
				Text = claimedStarter and "CLAIMED" or "ROBUX",
				Font = Enum.Font.GothamBlack,
				TextColor3 = claimedStarter and MUTED or INK,
				TextScaled = true,
				Active = not claimedStarter,
				AutoButtonColor = not claimedStarter,
			}, r)
			corner(10, buy)
			pad(6, buy)
			if not claimedStarter then
				fetchPrice(pid, Enum.InfoType.Product, buy)
				buy.MouseButton1Click:Connect(function()
					MarketplaceService:PromptProductPurchase(localPlayer, pid)
				end)
			end
		end
	end

	-- Optional Robux Gamepasses (each card stays hidden when its ID is 0).
	local passOffers = {
		{
			key = "extraSlots",
			name = "Extra Dragon Slots",
			description = "+2 dragon equip, egg pen, and display pedestal slots.",
			accent = CORAL,
		},
		{
			key = "vip",
			name = "VIP Pass",
			description = "2x passive coin income + overhead gold VIP tag.",
			accent = GOLD,
		},
		{
			key = "autoCollect",
			name = "Auto-Collect & Magnet",
			description = "Auto-collects passive dragon coins + magnet pickup for dropped eggs.",
			accent = GREEN,
		},
	}
	local shownPassHeader = false
	order = 200
	for _, offer in passOffers do
		local gid = gamepassId(offer.key)
		if gid > 0 then
			if not shownPassHeader then
				shownPassHeader = true
				local h = textLabel(panelBody, { Text = "GAMEPASSES (OPTIONAL ROBUX)", Size = UDim2.new(1, 0, 0, 20), TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack })
				h.LayoutOrder = order
			end
			order += 1
			local r = row(panelBody, rowH)
			r.LayoutOrder = order
			stroke(offer.accent, 1.5, 0.45, r)
			-- Show OWNED strictly from paid ownership (not free trials).
			local owned = state.paidPasses[offer.key] == true
			textLabel(r, { Text = offer.name, Size = UDim2.new(1, -140, 0, 20), Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = offer.accent, Font = Enum.Font.GothamBold })
			textLabel(r, { Text = offer.description, Size = UDim2.new(1, -140, 0, 46), Position = UDim2.fromOffset(10, 30), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium, TextWrapped = true, TextScaled = false, TextSize = 13 })
			local buy = new("TextButton", {
				Size = UDim2.fromOffset(116, 44),
				Position = UDim2.new(1, -10, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				BackgroundColor3 = owned and CARD or offer.accent,
				Text = owned and "OWNED" or "ROBUX",
				Font = Enum.Font.GothamBlack,
				TextColor3 = owned and GREEN or INK,
				TextScaled = true,
				Active = not owned,
				AutoButtonColor = not owned,
			}, r)
			corner(10, buy)
			pad(6, buy)
			if not owned then
				fetchPrice(gid, Enum.InfoType.GamePass, buy)
				buy.MouseButton1Click:Connect(function()
					MarketplaceService:PromptGamePassPurchase(localPlayer, gid)
				end)
			end
		end
	end
end

local function renderKingdom()
	local profile = state.profile
	local k = profile.kingdom
	if not k then
		textLabel(panelBody, { Text = "You hold no kingdom yet.", Size = UDim2.new(1, 0, 0, 24), Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left })
		emptyNote(panelBody, "Your starter compound is free: walk to a plot beside the central road and use the Claim pedestal - the gate will carry your name. The pen holds 4 eggs at first and grows with every upgrade.")
		return
	end
	local coins = tonumber(profile.coins) or 0
	local tier = Upgrades.kingdom(k.tier)
	local next = Upgrades.kingdomNext(k.tier)
	local r = row(panelBody, 96)
	stroke(GOLD, 1.8, 0.25, r)
	new("UIGradient", {
		Rotation = 0,
		Color = ColorSequence.new(CARD2:Lerp(GOLD, 0.16), CARD2),
	}, r)
	iconTile(r, GOLD, "K" .. tostring(k.tier), Config.ICONS.castle, 22)
	textLabel(r, { Text = k.name .. "  ·  Tier " .. k.tier .. " (" .. tier.name .. ")", Size = UDim2.new(1, -84, 0, 24), Position = UDim2.fromOffset(72, 10), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack, TextColor3 = GOLD })
	local kStrip = pillStrip(r, 72, 40, UDim.new(1, -84))
	statPill(kStrip, "+" .. tostring(math.floor(tier.bonus * 100)) .. "% GOLD", GOLD:Lerp(INK, 0.65), GOLD, 1)
	statPill(kStrip, "PEN " .. tostring(tier.hatchery), TEAL:Lerp(INK, 0.65), TEAL, 2)
	statPill(kStrip, "DISPLAY " .. tostring(tier.display), PURPLE:Lerp(INK, 0.65), PURPLE, 3)
	textLabel(r, { Text = string.format("Habitats: %d  ·  Upgrading expands your castle & passive income multiplier", tier.habitats), Size = UDim2.new(1, -84, 0, 22), Position = UDim2.fromOffset(72, 66), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium, TextScaled = false, TextSize = 12 })
	if next then
		local canUp = coins >= (next.cost or 0)
		local up = glossyButton(panelBody, "UPGRADE TO " .. string.upper(next.name) .. "  ·  " .. Util.formatNumber(next.cost) .. " G", canUp and GREEN or CORAL, canUp, UDim2.new(1, 0, 0, 48))
		up.MouseButton1Click:Connect(function() request(Net.REQ.UPGRADE_KINGDOM, {}) end)
	end
	local compact = isCompact()
	local treadmill = Upgrades.treadmill(k.treadmillTier or 1)
	local nextTread = Upgrades.treadmill((k.treadmillTier or 1) + 1)
	local r2 = row(panelBody, compact and 82 or 116)
	stroke(TEAL, 1.6, 0.3, r2)
	new("UIGradient", {
		Rotation = 0,
		Color = ColorSequence.new(CARD2:Lerp(TEAL, 0.14), CARD2),
	}, r2)
	iconTile(r2, TEAL, "T" .. tostring(k.treadmillTier or 1), Config.ICONS.speed, compact and 15 or 12)
	local tw = compact and UDim2.new(1, -252, 0, 22) or UDim2.new(1, -84, 0, 22)
	textLabel(r2, { Text = "TREADMILL  ·  " .. treadmill.name, Size = tw, Position = UDim2.fromOffset(72, 10), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack })
	local tStrip = pillStrip(r2, 72, 38, UDim.new(tw.X.Scale, tw.X.Offset))
	statPill(tStrip, string.format("%.1f PTS/S", treadmill.rate), TEAL:Lerp(INK, 0.65), TEAL, 1)
	statPill(tStrip, "TIER " .. tostring(k.treadmillTier or 1), CARD, TEXT, 2)
	if nextTread then
		local treadCost = math.max(0, nextTread.cost - treadmill.cost)
		local canTread = coins >= treadCost
		local buy = glossyButton(
			r2,
			"UPGRADE · " .. Util.formatNumber(treadCost) .. " G",
			TEAL,
			canTread,
			UDim2.fromOffset(compact and 164 or 160, 44),
			compact and UDim2.new(1, -10, 0.5, 0) or UDim2.fromOffset(72, 64),
			compact and Vector2.new(1, 0.5) or Vector2.new(0, 0)
		)
		buy.MouseButton1Click:Connect(function() request(Net.REQ.BUY_TREADMILL, {}) end)
	end
	local treadmillProdId = productId("treadmill")
	if nextTread and treadmillProdId > 0 then
		-- Transparent optional convenience, never a random item and never
		-- required: the coin upgrade above always stays available.
		emptyNote(panelBody, "Optional Robux shortcut: +1 treadmill tier. The coin upgrade above always stays available; no random items.")
		local robux = new("TextButton", {
			Size = UDim2.new(1, 0, 0, 44),
			BackgroundColor3 = GOLD,
			Text = "OPTIONAL SPEED-UP  ·  +1 TREADMILL TIER (ROBUX)",
			Font = Enum.Font.GothamBlack,
			TextColor3 = INK,
			TextScaled = true,
		}, panelBody)
		corner(10, robux)
		pad(6, robux)
		robux.MouseButton1Click:Connect(function()
			MarketplaceService:PromptProductPurchase(localPlayer, treadmillProdId)
		end)
	end
	local rename = new("TextBox", { Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = CARD2, Text = k.name, PlaceholderText = "Rename your kingdom", Font = Enum.Font.GothamMedium, TextColor3 = TEXT, ClearTextOnFocus = false, TextSize = 16 }, panelBody)
	corner(10, rename)
	pad(10, rename)
	rename.FocusLost:Connect(function()
		if #rename.Text > 0 then request(Net.REQ.RENAME_KINGDOM, { name = rename.Text }) end
	end)
	local income = 0
	for _, d in state.inventory.dragons or {} do income += Species.get(d.speciesId).incomePerMinute * Eggs.mutationMultiplier(d.mutation) end
	local rebMult = (state.retention and state.retention.rebirth and state.retention.rebirth.multiplier) or 1
	local frMult = (state.retention and state.retention.friends and state.retention.friends.multiplier) or 1
	local bonusNote = ""
	if rebMult > 1 then bonusNote ..= string.format("  ·  Rebirth %.1fx", rebMult) end
	if frMult > 1 then bonusNote ..= string.format("  ·  Friends +%d%%", math.floor((frMult - 1) * 100 + 0.5)) end
	emptyNote(panelBody, "Your roost earns about " .. Util.formatNumber(math.floor(income * rebMult * frMult)) .. " gold/min" .. bonusNote .. " (before Kingdom/VIP bonuses).")
end

local function renderPowers()
	local unlocked = state.powers or {}
	textLabel(panelBody, { Text = "DRAGON POWERS", Size = UDim2.new(1, 0, 0, 20), TextColor3 = GREEN, TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack })
	for i, power in Powers.List do
		local have = table.find(unlocked, power.id) ~= nil
		local r = row(panelBody, isCompact() and 84 or 96)
		r.LayoutOrder = i
		textLabel(r, { Text = power.name .. "  ·  " .. power.element, Size = UDim2.new(1, -110, 0, 22), Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold, TextColor3 = have and TEXT or MUTED })
		textLabel(r, { Text = have and power.description or ("Collect a " .. power.element .. " dragon to awaken this power."), Size = UDim2.new(1, -110, 0, 46), Position = UDim2.fromOffset(10, 30), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = have and MUTED or Color3.fromRGB(126, 120, 144), Font = Enum.Font.GothamMedium, TextWrapped = true, TextScaled = false, TextSize = 13 })
		if have then
			local use = new("TextButton", { Size = UDim2.fromOffset(84, 44), Position = UDim2.new(1, -10, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = GREEN, Text = "USE", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, r)
			corner(10, use)
			pad(6, use)
			use.MouseButton1Click:Connect(function() request(Net.REQ.POWER_USE, { powerId = power.id }) end)
		end
	end
end

local function renderTrophies()
	local p = state.profile
	local r = row(panelBody, 110)
	textLabel(r, { Text = "CONQUEST RECORD", Size = UDim2.new(1, -20, 0, 22), Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack, TextColor3 = GOLD })
	textLabel(r, { Text = "Trophies  " .. (p.trophies or 0), Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 36), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
	textLabel(r, { Text = "Victories  " .. (p.conquestWins or 0) .. "     Defeats  " .. (p.conquestLosses or 0), Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 64), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium })
	emptyNote(panelBody, "Leave your dragons in the Colosseum to battle another player — in an Egg-Stakes Duel, the winner claims the loser's best unhatched stolen egg!")
	local eggDuelBtn = glossyButton(panelBody, "EGG-STAKES DRAGON DUEL · WIN BEST EGG", GOLD, true, UDim2.new(1, 0, 0, 48))
	eggDuelBtn.MouseButton1Click:Connect(function()
		Sfx.play("ui_click")
		request(Net.REQ.ENTER_EGG_DUEL, {})
		HUD.close()
	end)
	local colBtn = glossyButton(panelBody, "ENTER COLOSSEUM (STANDARD / PRACTICE)", PURPLE, true, UDim2.new(1, 0, 0, 44))
	colBtn.TextColor3 = TEXT
	colBtn.MouseButton1Click:Connect(function()
		Sfx.play("ui_click")
		request(Net.REQ.ENTER_ARENA, {})
		HUD.close()
	end)
end

local function renderDivine()
	if state.divine and state.divine.open then
		textLabel(panelBody, { Text = "THE SECRET DIVINE REALM IS OPEN", Size = UDim2.new(1, 0, 0, 24), TextColor3 = PURPLE, TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack, TextWrapped = true })
		emptyNote(panelBody, "A separate world waits beyond the sky. Divine eggs: " .. tostring(state.divine.remaining or 0) .. ". Each dragon thief may enter once per event, and the eggs are strictly limited.")
		local go = new("TextButton", { Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = PURPLE, Text = "ENTER THE DIVINE REALM", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, panelBody)
		corner(10, go)
		pad(8, go)
		go.MouseButton1Click:Connect(function() request(Net.REQ.ENTER_DIVINE, {}) end)
	else
		emptyNote(panelBody, "The Divine Realm is sealed. It opens on a timer for a limited window; the HUD will announce it. Raise at least " .. Config.DIVINE_MIN_DRAGONS .. " dragons to be accepted.")
	end
end

local renderPanel: () -> ()

local function renderRewards()
	local ret = state.retention or {}
	local pt = ret.playtime or { elapsed = 0, claimed = {} }
	local streak = ret.streak or { count = 0, nextDay = 1, canClaim = false }
	local elapsed = math.max(0, math.floor(os.clock() - state.sessionStartLocal))

	-- Tab switcher: Playtime Rewards vs 7-Day Login Streak
	local tabBar = new("Frame", { Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1, LayoutOrder = 1 }, panelBody)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, tabBar)
	local ptTab = new("TextButton", {
		Size = UDim2.new(0.5, -4, 0, 44),
		BackgroundColor3 = state.rewardsTab == "playtime" and GREEN or CARD2,
		Text = "PLAYTIME REWARDS",
		Font = Enum.Font.GothamBlack,
		TextColor3 = state.rewardsTab == "playtime" and INK or TEXT,
		TextScaled = true,
		LayoutOrder = 1,
	}, tabBar)
	corner(10, ptTab)
	pad(6, ptTab)
	ptTab.MouseButton1Click:Connect(function()
		Sfx.play("ui_click")
		state.rewardsTab = "playtime"
		renderPanel()
	end)
	local stTab = new("TextButton", {
		Size = UDim2.new(0.5, -4, 0, 44),
		BackgroundColor3 = state.rewardsTab == "streak" and GOLD or CARD2,
		Text = streak.canClaim and "7-DAY STREAK  ·  READY!" or "7-DAY STREAK",
		Font = Enum.Font.GothamBlack,
		TextColor3 = state.rewardsTab == "streak" and INK or TEXT,
		TextScaled = true,
		LayoutOrder = 2,
	}, tabBar)
	corner(10, stTab)
	pad(6, stTab)
	stTab.MouseButton1Click:Connect(function()
		Sfx.play("ui_click")
		state.rewardsTab = "streak"
		renderPanel()
	end)

	if state.rewardsTab == "playtime" then
		textLabel(panelBody, {
			Text = "SESSION PLAYTIME  ·  " .. Util.formatTime(elapsed) .. "  (resets each session)",
			Size = UDim2.new(1, 0, 0, 22),
			TextColor3 = TEAL,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.GothamBold,
			LayoutOrder = 2,
		})
		local compact = isCompact()
		for i, def in Config.PLAYTIME_REWARDS do
			local r = row(panelBody, compact and 74 or 94)
			r.LayoutOrder = 10 + i
			local claimed = pt.claimed and pt.claimed[def.id] == true
			local ready = (not claimed) and elapsed >= def.seconds
			stroke(claimed and MUTED or (ready and GREEN or CARD2), 1.5, 0.35, r)
			textLabel(r, { Text = def.label .. " Milestone", Size = UDim2.new(1, -138, 0, 22), Position = UDim2.fromOffset(10, 10), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = ready and GREEN or TEXT, Font = Enum.Font.GothamBlack })
			textLabel(r, { Text = def.rewardText, Size = UDim2.new(1, -138, 0, 36), Position = UDim2.fromOffset(10, 34), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium, TextWrapped = true, TextScaled = false, TextSize = 13 })
			local btnText = claimed and "CLAIMED" or (ready and "CLAIM" or Util.formatTime(def.seconds - elapsed))
			local btn = new("TextButton", {
				Size = UDim2.fromOffset(116, 44),
				Position = UDim2.new(1, -10, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				BackgroundColor3 = claimed and CARD or (ready and GREEN or CARD),
				Text = btnText,
				Font = Enum.Font.GothamBlack,
				TextColor3 = claimed and MUTED or (ready and INK or TEAL),
				TextScaled = true,
				Active = ready,
				AutoButtonColor = ready,
			}, r)
			corner(10, btn)
			pad(6, btn)
			if not claimed then
				table.insert(playtimeButtons, { id = def.id, seconds = def.seconds, btn = btn })
				local rewardId = def.id
				btn.MouseButton1Click:Connect(function()
					Sfx.play("ui_click")
					request(Net.REQ.CLAIM_PLAYTIME, { id = rewardId })
				end)
			end
		end
	else
		local summary = row(panelBody, 66)
		summary.LayoutOrder = 2
		stroke(GOLD, 1.5, 0.3, summary)
		textLabel(summary, {
			Text = string.format("CURRENT STREAK: %d / 7 DAYS", streak.count or 0),
			Size = UDim2.new(1, -156, 0, 24),
			Position = UDim2.fromOffset(10, 10),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = GOLD,
			Font = Enum.Font.GothamBlack,
		})
		textLabel(summary, {
			Text = streak.canClaim and ("Day " .. tostring(streak.nextDay) .. " reward is ready to claim!") or "Today's reward claimed. Return tomorrow (UTC) to keep your streak!",
			Size = UDim2.new(1, -156, 0, 24),
			Position = UDim2.fromOffset(10, 36),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = MUTED,
			Font = Enum.Font.GothamMedium,
			TextScaled = false,
			TextSize = 13,
		})
		local claimBtn = new("TextButton", {
			Size = UDim2.fromOffset(132, 44),
			Position = UDim2.new(1, -10, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			BackgroundColor3 = streak.canClaim and GOLD or CARD,
			Text = streak.canClaim and ("CLAIM DAY " .. tostring(streak.nextDay)) or "CLAIMED TODAY",
			Font = Enum.Font.GothamBlack,
			TextColor3 = streak.canClaim and INK or MUTED,
			TextScaled = true,
			Active = streak.canClaim == true,
			AutoButtonColor = streak.canClaim == true,
		}, summary)
		corner(10, claimBtn)
		pad(6, claimBtn)
		if streak.canClaim then
			claimBtn.MouseButton1Click:Connect(function()
				Sfx.play("ui_click")
				request(Net.REQ.CLAIM_STREAK, {})
			end)
		end
		for i, def in Config.STREAK_REWARDS do
			local r = row(panelBody, 62)
			r.LayoutOrder = 10 + i
			local done = (streak.count or 0) >= def.day
			local isNext = streak.canClaim and streak.nextDay == def.day
			local accent = def.guaranteedRareDragon and PURPLE or (isNext and GOLD or (done and GREEN or CARD2))
			stroke(accent, isNext and 2 or 1.5, isNext and 0.1 or 0.4, r)
			textLabel(r, {
				Text = "DAY " .. tostring(def.day) .. (def.guaranteedRareDragon and "  ·  JACKPOT" or ""),
				Size = UDim2.new(1, -120, 0, 22),
				Position = UDim2.fromOffset(10, 8),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = def.guaranteedRareDragon and PURPLE or (isNext and GOLD or TEXT),
				Font = Enum.Font.GothamBlack,
			})
			textLabel(r, {
				Text = def.rewardText,
				Size = UDim2.new(1, -120, 0, 22),
				Position = UDim2.fromOffset(10, 32),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = MUTED,
				Font = Enum.Font.GothamMedium,
			})
			textLabel(r, {
				Text = done and "DONE" or (isNext and "TODAY" or "LOCKED"),
				Size = UDim2.fromOffset(96, 28),
				Position = UDim2.new(1, -10, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				TextColor3 = done and GREEN or (isNext and GOLD or MUTED),
				Font = Enum.Font.GothamBlack,
			})
		end
	end
end

local function renderIndex()
	local ret = state.retention or {}
	local idx = ret.dragonIndex or { species = {}, mutations = {}, discoveredCount = 0, totalSpecies = #Species.List, completedFamilies = {}, speedBonus = 0, luckBonus = 0, mutationCounts = { Volcanic = 0, Frost = 0, Void = 0 } }
	local speciesMap = idx.species or {}
	local mutMap = idx.mutations or {}
	local mutCounts = idx.mutationCounts or { Volcanic = 0, Frost = 0, Void = 0 }

	-- Summary card: total discovered, mutations, and permanent set perks
	local sum = row(panelBody, 84)
	sum.LayoutOrder = 1
	stroke(TEAL, 1.5, 0.25, sum)
	textLabel(sum, {
		Text = string.format("DRAGON INDEX  ·  %d / %d DISCOVERED  ·  %d SETS COMPLETE", idx.discoveredCount or 0, idx.totalSpecies or #Species.List, #(idx.completedFamilies or {})),
		Size = UDim2.new(1, -20, 0, 22),
		Position = UDim2.fromOffset(10, 8),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = TEAL,
		Font = Enum.Font.GothamBlack,
	})
	textLabel(sum, {
		Text = string.format("Active Set Perks:  +%d%% Walkspeed   ·   +%d%% Egg Luck", math.floor((idx.speedBonus or 0) * 100 + 0.5), math.floor((idx.luckBonus or 0) * 100 + 0.5)),
		Size = UDim2.new(1, -20, 0, 20),
		Position = UDim2.fromOffset(10, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = GOLD,
		Font = Enum.Font.GothamBold,
	})
	textLabel(sum, {
		Text = string.format("Mutations Found:  Volcanic %d  ·  Frost %d  ·  Void %d", mutCounts.Volcanic or 0, mutCounts.Frost or 0, mutCounts.Void or 0),
		Size = UDim2.new(1, -20, 0, 18),
		Position = UDim2.fromOffset(10, 56),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = MUTED,
		Font = Enum.Font.GothamMedium,
	})

	-- Region filter strip (Regions 1..15) so all 300 species browse smoothly on mobile & desktop
	local regBar = new("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1, LayoutOrder = 2 }, panelBody)
	new("UIGridLayout", {
		CellSize = UDim2.new(1 / 8, -4, 0, 18),
		CellPadding = UDim2.fromOffset(4, 2),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		FillDirectionMaxCells = 8,
	}, regBar)
	for rId = 1, 15 do
		local active = state.indexRegion == rId
		local rb = new("TextButton", {
			BackgroundColor3 = active and TEAL or CARD2,
			Text = "R" .. tostring(rId),
			Font = Enum.Font.GothamBlack,
			TextColor3 = active and INK or MUTED,
			TextScaled = true,
			LayoutOrder = rId,
		}, regBar)
		corner(6, rb)
		local targetRegion = rId
		rb.MouseButton1Click:Connect(function()
			Sfx.play("ui_click")
			state.indexRegion = targetRegion
			renderPanel()
		end)
	end

	local order = 10
	for famIdx, family in Families.List do
		if family.regionId == state.indexRegion then
			local members = Species.forFamily(family.id)
			local found = 0
			for _, sp in members do
				if speciesMap[sp.id] then found += 1 end
			end
			local complete = #members > 0 and found >= #members
			local perkLabel = (famIdx % 2 == 1) and "+10% Walkspeed" or "+15% Egg Luck"
			order += 1
			local header = row(panelBody, 48)
			header.LayoutOrder = order
			stroke(complete and GREEN or CARD2, 1.5, 0.25, header)
			textLabel(header, {
				Text = string.upper(family.name) .. " SET  (" .. tostring(found) .. "/" .. tostring(#members) .. ")",
				Size = UDim2.new(1, -150, 0, 22),
				Position = UDim2.fromOffset(10, 6),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = complete and GREEN or GOLD,
				Font = Enum.Font.GothamBlack,
			})
			textLabel(header, {
				Text = "Set Perk: " .. perkLabel .. (complete and "  ·  UNLOCKED" or ""),
				Size = UDim2.new(1, -20, 0, 16),
				Position = UDim2.fromOffset(10, 28),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = complete and TEAL or MUTED,
				Font = Enum.Font.GothamMedium,
			})
			for _, sp in members do
				order += 1
				local discovered = speciesMap[sp.id] == true
				local r = row(panelBody, 54)
				r.LayoutOrder = order
				r.BackgroundColor3 = discovered and CARD2 or INK
				local swatch = new("Frame", {
					Size = UDim2.fromOffset(34, 34),
					Position = UDim2.fromOffset(10, 10),
					BackgroundColor3 = discovered and sp.colors.primary or Color3.fromRGB(28, 26, 40),
				}, r)
				corner(17, swatch)
				stroke(discovered and sp.colors.accent or Color3.fromRGB(58, 54, 78), 2, 0.2, swatch)
				if not discovered then
					textLabel(swatch, { Text = "?", Size = UDim2.fromScale(1, 1), TextColor3 = MUTED, Font = Enum.Font.GothamBlack })
				end
				textLabel(r, {
					Text = discovered and sp.name or "???  (Undiscovered)",
					Size = UDim2.new(1, -186, 0, 20),
					Position = UDim2.fromOffset(54, 8),
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = discovered and TEXT or MUTED,
					Font = Enum.Font.GothamBold,
				})
				textLabel(r, {
					Text = discovered and (sp.rarity .. "  ·  " .. sp.element) or (sp.rarity .. "  ·  Hatch to unlock"),
					Size = UDim2.new(1, -186, 0, 16),
					Position = UDim2.fromOffset(54, 30),
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = discovered and rarityColor(sp.rarity) or Color3.fromRGB(108, 102, 126),
					Font = Enum.Font.GothamMedium,
				})
				-- Volcanic / Frost / Void mutation badges
				local spMuts = mutMap[sp.id] or {}
				local badgeRow = new("Frame", {
					Size = UDim2.fromOffset(124, 24),
					Position = UDim2.new(1, -10, 0.5, 0),
					AnchorPoint = Vector2.new(1, 0.5),
					BackgroundTransparency = 1,
				}, r)
				new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center }, badgeRow)
				local mutDefs = {
					{ key = "Volcanic", tag = "VOL", col = CORAL },
					{ key = "Frost", tag = "FRS", col = TEAL },
					{ key = "Void", tag = "VOD", col = PURPLE },
				}
				for _, md in mutDefs do
					local hasMut = spMuts[md.key] == true
					local chip = new("Frame", {
						Size = UDim2.fromOffset(38, 22),
						BackgroundColor3 = hasMut and md.col or CARD,
						BackgroundTransparency = hasMut and 0.1 or 0.4,
					}, badgeRow)
					corner(6, chip)
					textLabel(chip, {
						Text = md.tag,
						Size = UDim2.fromScale(1, 1),
						TextColor3 = hasMut and INK or Color3.fromRGB(92, 86, 110),
						Font = Enum.Font.GothamBlack,
					})
				end
			end
		end
	end
end

local function renderRebirth()
	local ret = state.retention or {}
	local reb = ret.rebirth or { count = 0, multiplier = 1, nextMultiplier = 1.5, cost = Config.REBIRTH_BASE_COINS, minTier = Config.REBIRTH_MIN_KINGDOM_TIER, canRebirth = false, reason = "need_kingdom_tier", rankTitle = nil, rankColorHex = nil }
	local rankColor = GOLD
	if type(reb.rankColorHex) == "string" then
		local okHex, parsed = pcall(Color3.fromHex, reb.rankColorHex)
		if okHex and parsed then rankColor = parsed end
	end

	local card = row(panelBody, 112)
	card.LayoutOrder = 1
	stroke(CORAL, 2, 0.2, card)
	textLabel(card, {
		Text = "REBIRTHS:  " .. tostring(reb.count or 0) .. (reb.rankTitle and ("   ·   " .. string.upper(reb.rankTitle)) or ""),
		Size = UDim2.new(1, -20, 0, 26),
		Position = UDim2.fromOffset(10, 10),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = rankColor,
		Font = Enum.Font.GothamBlack,
	})
	textLabel(card, {
		Text = string.format("Current Permanent Income Multiplier:  %.1fx   →   Next:  %.1fx", reb.multiplier or 1, reb.nextMultiplier or 1.5),
		Size = UDim2.new(1, -20, 0, 22),
		Position = UDim2.fromOffset(10, 42),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = GOLD,
		Font = Enum.Font.GothamBold,
	})
	textLabel(card, {
		Text = string.format("Requirements:  Kingdom Tier %d+   ·   %s Gold", reb.minTier or 2, Util.formatNumber(reb.cost or Config.REBIRTH_BASE_COINS)),
		Size = UDim2.new(1, -20, 0, 22),
		Position = UDim2.fromOffset(10, 72),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = reb.canRebirth and GREEN or MUTED,
		Font = Enum.Font.GothamBold,
	})

	local info = row(panelBody, 76)
	info.LayoutOrder = 2
	textLabel(info, {
		Text = "RESETS: Coins & Treadmill Tier",
		Size = UDim2.new(1, -20, 0, 22),
		Position = UDim2.fromOffset(10, 10),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = CORAL,
		Font = Enum.Font.GothamBold,
	})
	textLabel(info, {
		Text = "KEEPS: Dragons, Kingdom Tier, Dragon Index, Streak, VIP & Gamepasses. Unlocks overhead Rank Title!",
		Size = UDim2.new(1, -20, 0, 34),
		Position = UDim2.fromOffset(10, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = TEXT,
		Font = Enum.Font.GothamMedium,
		TextWrapped = true,
		TextScaled = false,
		TextSize = 13,
	})

	local btn = new("TextButton", {
		Size = UDim2.new(1, 0, 0, 50),
		BackgroundColor3 = reb.canRebirth and CORAL or CARD2,
		Text = reb.canRebirth and string.format("REBIRTH NOW  (%.1fx INCOME)", reb.nextMultiplier or 1.5) or (reb.reason == "need_kingdom_tier" and ("NEED KINGDOM TIER " .. tostring(reb.minTier or 2)) or ("NEED " .. Util.formatNumber(reb.cost or Config.REBIRTH_BASE_COINS) .. " GOLD")),
		Font = Enum.Font.GothamBlack,
		TextColor3 = reb.canRebirth and INK or MUTED,
		TextScaled = true,
		Active = reb.canRebirth == true,
		AutoButtonColor = reb.canRebirth == true,
		LayoutOrder = 3,
	}, panelBody)
	corner(12, btn)
	pad(8, btn)
	if reb.canRebirth then
		btn.MouseButton1Click:Connect(function()
			Sfx.play("ui_click")
			request(Net.REQ.REBIRTH, {})
		end)
	end
end

local function renderSpeedShop()
	local k = state.profile.kingdom
	local coins = tonumber(state.profile and state.profile.coins) or 0
	local currentTier = (k and k.treadmillTier) or 1
	local current = Upgrades.treadmill(currentTier)
	local nextTread = Upgrades.treadmill(currentTier + 1)
	textLabel(panelBody, {
		Text = "SPEED SHOP  ·  TREADMILL UPGRADES",
		Size = UDim2.new(1, 0, 0, 22),
		TextColor3 = TEAL,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBlack,
	})
	emptyNote(panelBody, "Step onto your Kingdom treadmill anytime to auto-train Speed & Strength. Upgrade tiers below for faster run pace and +SPD bursts.")
	local treadmillProdId = productId("treadmill")
	if nextTread and treadmillProdId > 0 then
		local robux = glossyButton(panelBody, "INSTANT HIGHEST-SPEED TREADMILL UNLOCK (ROBUX)", GOLD, true, UDim2.new(1, 0, 0, 44))
		robux.MouseButton1Click:Connect(function()
			MarketplaceService:PromptProductPurchase(localPlayer, treadmillProdId)
		end)
	end
	for tierIdx = 1, Config.TREADMILL_TIERS do
		local up = Upgrades.treadmill(tierIdx)
		local owned = tierIdx <= currentTier
		local isNext = tierIdx == currentTier + 1
		local deltaCost = math.max(0, up.cost - current.cost)
		local canAfford = coins >= deltaCost
		local accent = owned and GREEN or (isNext and TEAL or PURPLE)
		local r = row(panelBody, 74)
		stroke(accent, isNext and 2.0 or 1.4, isNext and 0.15 or 0.42, r)
		new("UIGradient", {
			Rotation = 0,
			Color = ColorSequence.new(CARD2:Lerp(accent, isNext and 0.2 or 0.1), CARD2),
		}, r)
		iconTile(r, accent, "T" .. tostring(tierIdx), Config.ICONS.speed, 11)
		textLabel(r, {
			Text = "Tier " .. tostring(tierIdx) .. "  ·  " .. up.name,
			Size = UDim2.new(1, -238, 0, 22),
			Position = UDim2.fromOffset(72, 10),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = owned and GREEN or TEXT,
			Font = Enum.Font.GothamBlack,
		})
		local strip = pillStrip(r, 72, 38, UDim.new(1, -238))
		statPill(strip, string.format("%.1f SPD/S", up.rate), TEAL:Lerp(INK, 0.65), TEAL, 1)
		statPill(strip, "+" .. tostring(math.floor((tierIdx - 1) * Config.TREADMILL_INCOME_BONUS * 100)) .. "% GOLD", GOLD:Lerp(INK, 0.65), GOLD, 2)
		if isNext then
			local buy = glossyButton(
				r,
				"BUY · " .. Util.formatNumber(deltaCost) .. " G",
				canAfford and GREEN or TEAL,
				canAfford,
				UDim2.fromOffset(150, 42),
				UDim2.new(1, -10, 0.5, 0),
				Vector2.new(1, 0.5)
			)
			buy.MouseButton1Click:Connect(function()
				Sfx.play("ui_click")
				request(Net.REQ.BUY_TREADMILL, {})
			end)
		else
			local badge = new("Frame", {
				Size = UDim2.fromOffset(118, 30),
				Position = UDim2.new(1, -12, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				BackgroundColor3 = owned and GREEN:Lerp(INK, 0.65) or CARD,
			}, r)
			corner(9, badge)
			stroke(owned and GREEN or MUTED, 1.4, 0.35, badge)
			textLabel(badge, {
				Text = owned and "OWNED" or (Util.formatNumber(up.cost) .. " G"),
				Size = UDim2.new(1, -10, 1, -6),
				Position = UDim2.fromOffset(5, 3),
				TextColor3 = owned and GREEN or MUTED,
				Font = Enum.Font.GothamBlack,
			})
		end
	end
end

local function renderBiomes()
	local p = state.profile
	local highest = math.max(1, (p and tonumber(p.highestRegion)) or 1)
	local intro = textLabel(panelBody, {
		Text = "Unlocked Biomes (" .. tostring(highest) .. " / " .. tostring(Config.REGION_COUNT) .. ") · Tap any unlocked biome to fast-travel",
		Size = UDim2.new(1, 0, 0, 22),
		TextColor3 = MUTED,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold,
		TextScaled = true,
	})
	intro.LayoutOrder = 1
	local gridHolder = new("Frame", {
		Name = "DK_BiomeGrid",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		ZIndex = panelBody.ZIndex + 1,
	}, panelBody)
	new("UIGridLayout", {
		CellSize = UDim2.new(0.32, -4, 0, 74),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		FillDirectionMaxCells = 3,
	}, gridHolder)
	for i = 1, Config.REGION_COUNT do
		local reg = Regions.get(i)
		if not reg then continue end
		local unlocked = i <= highest
		local swatch = Color3.fromHex(reg.palette.accent)
		local card = new("TextButton", {
			Name = "Biome_" .. tostring(i),
			BackgroundColor3 = unlocked and CARD2 or INK,
			BackgroundTransparency = unlocked and 0.04 or 0.32,
			Text = "",
			AutoButtonColor = unlocked,
			LayoutOrder = i,
			ZIndex = panelBody.ZIndex + 2,
		}, gridHolder)
		corner(12, card)
		stroke(unlocked and swatch or MUTED, unlocked and 2 or 1.2, unlocked and 0.1 or 0.45, card)
		new("Frame", {
			Size = UDim2.new(1, 0, 0, 6),
			BackgroundColor3 = unlocked and swatch or MUTED,
			ZIndex = panelBody.ZIndex + 3,
		}, card)
		textLabel(card, {
			Text = "R" .. tostring(i) .. " · " .. reg.name,
			Size = UDim2.new(1, -10, 0, 26),
			Position = UDim2.fromOffset(5, 12),
			TextColor3 = unlocked and TEXT or MUTED,
			Font = Enum.Font.GothamBlack,
			TextScaled = true,
			ZIndex = panelBody.ZIndex + 3,
		})
		textLabel(card, {
			Text = unlocked and "TAP TO TELEPORT" or "LOCKED",
			Size = UDim2.new(1, -10, 0, 18),
			Position = UDim2.new(0, 5, 1, -24),
			TextColor3 = unlocked and swatch or MUTED,
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			ZIndex = panelBody.ZIndex + 3,
		})
		card.MouseButton1Click:Connect(function()
			Sfx.play("ui_click")
			if not unlocked then
				HUD.toast("Reach Region " .. tostring(i) .. " on foot first to unlock!", "bad")
				return
			end
			request(Net.REQ.TELEPORT_REGION, { regionId = i })
			HUD.close()
		end)
	end
end

renderPanel = function()
	playtimeButtons = {}
	clearChildren(panelBody)
	local kind = state.panel
	if kind == "eggs" then renderEggs()
	elseif kind == "dragons" then renderDragons()
	elseif kind == "shop" then renderShop()
	elseif kind == "kingdom" then renderKingdom()
	elseif kind == "speedshop" then renderSpeedShop()
	elseif kind == "biomes" then renderBiomes()
	elseif kind == "powers" then renderPowers()
	elseif kind == "trophies" then renderTrophies()
	elseif kind == "divine" then renderDivine()
	elseif kind == "rewards" then renderRewards()
	elseif kind == "index" then renderIndex()
	elseif kind == "rebirth" then renderRebirth()
	end
	-- Guarantee every dynamically generated modal child sits above panelBody and is visible.
	local minZ = panelBody.ZIndex + 1
	for _, desc in panelBody:GetDescendants() do
		if desc:IsA("GuiObject") then
			if desc.ZIndex < minZ then
				desc.ZIndex = minZ
			end
			desc.Visible = true
		end
	end
end

function HUD.open(kind: string)
	Sfx.play("ui_open")
	moreOpen = false
	if moreDrawer then moreDrawer.Visible = false end
	state.panel = kind
	overlay.Visible = true
	panelTitle.Text = (kind == "speedshop") and "SPEED SHOP" or ((kind == "biomes") and "BIOME TELEPORTS" or string.upper(kind))
	panelBody.CanvasPosition = Vector2.zero
	if starterPopup then starterPopup.Visible = false end
	if kind == "shop" then
		request(Net.REQ.SHOP_OPENED, {})
	elseif kind == "rewards" or kind == "index" or kind == "rebirth" then
		request(Net.REQ.SYNC_RETENTION, {})
	end
	renderPanel()
end

function HUD.close()
	Sfx.play("ui_close")
	state.panel = nil
	playtimeButtons = {}
	overlay.Visible = false
	clearChildren(panelBody)
	updateStarterPopup()
end

-- Live updates ----------------------------------------------------------------

function HUD.refreshAll()
	local p = state.profile
	if not p then return end
	coinLabel.Text = Util.formatNumber(p.coins or 0)
	eggLabel.Text = tostring(p.eggCount or 0)
	trophyLabel.Text = tostring(p.trophies or 0)
	local need = Config.TRAIN_POINTS_PER_LEVEL
	local sp = math.clamp((p.speedPoints or 0) / need, 0, 1)
	local st = math.clamp((p.strengthPoints or 0) / need, 0, 1)
	local boostLeft = math.max(0, state.speedBoostEndsAtLocal - os.clock())
	local treadSpd = tonumber(localPlayer:GetAttribute("TreadmillSpeed")) or 0
	local spdText = "SPD " .. tostring(p.speedLevel or 0)
	if treadSpd > 0 then
		spdText ..= string.format(" (%d%%)", math.floor(sp * 100))
	end
	if boostLeft > 0 then
		speedLabel.Text = spdText .. " · 2x"
		speedLabel.TextColor3 = GOLD
	else
		speedLabel.Text = spdText
		speedLabel.TextColor3 = treadSpd > 0 and TEAL or TEXT
	end
	strengthLabel.Text = "STR " .. (p.strengthLevel or 0)
	speedBar.Size = UDim2.fromScale(sp, 1)
	strengthBar.Size = UDim2.fromScale(st, 1)
	if slowModeButton then
		slowModeButton.Visible = (p.speedLevel or 0) >= 10
	end
	-- Update top-center live Goal Progress Bar from authoritative inventory + cargo + stats.
	local invEggs = collectTableEntries(state.inventory and state.inventory.eggs)
	local invDragons = collectTableEntries(state.inventory and state.inventory.dragons)
	eggLabel.Text = tostring(#invEggs)
	if goalLabel and goalFill then
		local carriedCount = (state.cargo and tonumber(state.cargo.count)) or 0
		local placedEggs = 0
		for _, e in ipairs(invEggs) do
			if e.placed == true or e.incubating == true then
				placedEggs += 1
			end
		end
		local dragonCount = #invDragons
		local spdLv = tonumber(p.speedLevel) or 0
		local highest = math.max(1, tonumber(p.highestRegion) or 1)
		local title = ""
		local pct = 0
		if dragonCount == 0 and #invEggs == 0 and carriedCount == 0 then
			title = "1/5 · STEAL YOUR 1ST EGG"
			pct = 0.14
		elseif dragonCount == 0 and carriedCount > 0 then
			title = "2/5 · RETURN EGG TO KINGDOM PEN"
			pct = 0.36
		elseif dragonCount == 0 and (placedEggs > 0 or #invEggs > 0) then
			title = "3/5 · HATCH YOUR 1ST DRAGON"
			pct = 0.60
		elseif spdLv < 1 then
			title = string.format("4/5 · TRAIN SPD ON TREADMILL (%d%%)", math.floor(sp * 100))
			pct = 0.65 + sp * 0.25
		elseif highest < 2 then
			title = "5/5 · UPGRADE KINGDOM / UNLOCK REGION 2"
			pct = 0.90
		elseif highest < Config.REGION_COUNT then
			title = "UNLOCK REGION " .. tostring(highest + 1) .. " (" .. tostring(highest) .. "/" .. tostring(Config.REGION_COUNT) .. ")"
			pct = math.clamp(highest / Config.REGION_COUNT, 0.1, 1)
		else
			title = "CONQUER SOVEREIGN'S NEST"
			pct = 1
		end
		goalLabel.Text = title
		goalFill.Size = UDim2.fromScale(pct, 1)
	end
	-- Panels are NOT rebuilt here: coins/stat events arrive every second while
	-- training, and a rebuild would reset scroll, drop an in-progress tap and
	-- steal focus from the kingdom rename box. Panels refresh from the events
	-- that actually change their data (see HUD.onEvent / HUD.snapshot).
end

function HUD.toast(message: string, kind: string?)
	local w, h = 420, 300
	if root then
		local s = root.AbsoluteSize
		if s.X > 0 and s.Y > 0 then w, h = s.X, s.Y end
	end
	-- Landscape: keep toasts in the clear centre column between the left rail
	-- and the right-hand action buttons. The minimum width keeps that column
	-- clear of the rail even on a 568-wide split view.
	local holderW = (w > h) and math.clamp(w - 460, 180, 340) or math.clamp(w - 40, 180, 340)
	local maxToasts = compactUi and 1 or 2
	local shown = 0
	local oldest: GuiObject? = nil
	for _, child in toastFrame:GetChildren() do
		if child:IsA("GuiObject") then
			shown += 1
			if not oldest or child.LayoutOrder < oldest.LayoutOrder then oldest = child end
		end
	end
	if shown >= maxToasts and oldest then oldest:Destroy() end
	toastSeq += 1
	local holder = new("Frame", { Size = UDim2.fromOffset(holderW, 28), BackgroundColor3 = CARD, BackgroundTransparency = 0.14, LayoutOrder = toastSeq }, toastFrame)
	corner(14, holder)
	local border = stroke(TOAST_COLORS[kind or "info"] or TEAL, 1.6, 0.18, holder)
	local label = textLabel(holder, { Text = message, Size = UDim2.new(1, -18, 1, 0), Position = UDim2.fromOffset(9, 0), Font = Enum.Font.GothamBold, TextScaled = true })
	pad(5, label)
	task.delay(4.2, function()
		if holder.Parent then
			TweenService:Create(holder, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(border, TweenInfo.new(0.4), { Transparency = 1 }):Play()
			TweenService:Create(label, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			task.wait(0.45)
			holder:Destroy()
		end
	end)
end

function HUD.hint(message: string)
	hintToken += 1
	local token = hintToken
	hintLabel.Text = message
	hintLabel.TextTransparency = 0
	hintLabel.BackgroundTransparency = 0.42
	-- Hold long enough to read, then fade. Only the newest hint fades itself.
	task.delay(5, function()
		if token == hintToken then
			TweenService:Create(hintLabel, TweenInfo.new(0.6), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		end
	end)
end

function HUD.reward(coins: number, message: string)
	rewardLabel.Text = "+" .. Util.formatNumber(coins) .. "  " .. message
	rewardLabel.TextTransparency = 0
	rewardLabel.TextColor3 = GOLD
	rewardLabel.Position = UDim2.fromScale(0.5, 0.32)
	local goal = UDim2.fromScale(0.5, 0.24)
	TweenService:Create(rewardLabel, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = goal }):Play()
	task.delay(1.4, function()
		TweenService:Create(rewardLabel, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
	end)
end

-- One stacked "You stole an EGG!" popup, styled like the steal-run popups:
-- bold white text, bright yellow EGG!, black outline.
local function stealPopup(egg: any)
	toastSeq += 1
	local holder = new("Frame", {
		Size = UDim2.fromOffset(300, 32),
		BackgroundTransparency = 1,
		LayoutOrder = toastSeq + 1000,
	}, toastFrame)
	local label = new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		RichText = true,
		Font = Enum.Font.GothamBlack,
		Text = "You stole an <font color=\"#FFE14D\">EGG!</font>",
		TextColor3 = Color3.fromRGB(255, 255, 255),
		TextScaled = true,
	}, holder)
	local outline = new("UIStroke", { Color = INK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, label)
	if egg and egg.speciesId then
		local sp = Species.get(egg.speciesId)
		local mutPrefix = egg.mutation and (egg.mutation .. " ") or ""
		label.Text = "You stole " .. mutPrefix .. sp.name .. " <font color=\"#FFE14D\">EGG!</font>"
	end
	table.insert(stealPopups, holder)
	while #stealPopups > 3 do
		local oldest = table.remove(stealPopups, 1)
		if oldest and oldest.Parent then oldest:Destroy() end
	end
	task.delay(1.7, function()
		local index = table.find(stealPopups, holder)
		if index then table.remove(stealPopups, index) end
		if holder.Parent then
			TweenService:Create(label, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			TweenService:Create(outline, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			task.wait(0.32)
			holder:Destroy()
		end
	end)
end

-- RUN!! state: active chase banner pulse, subtle rim pulse, Drop/Trap controls.
-- Crossing the Safe Zone stops chase tension while keeping the egg physically carried.
function HUD.setRun(count: number, isSafe: boolean?)
	local was = running
	local activeChase = count > 0 and isSafe ~= true
	running = activeChase
	runBanner.Visible = activeChase
	runButtons.Visible = count > 0
	stats.Visible = count <= 0
	if activeChase and not was then
		if runPulse then runPulse:Cancel() end
		runPulse = TweenService:Create(runBanner, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.35 })
		runPulse:Play()
		if runVignette then runVignette:Cancel() end
		guardianVignette.BackgroundTransparency = 0.86
		runVignette = TweenService:Create(guardianVignette, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.93 })
		runVignette:Play()
	elseif not activeChase and was then
		if runPulse then runPulse:Cancel(); runPulse = nil end
		if runVignette then runVignette:Cancel(); runVignette = nil end
		runBanner.BackgroundTransparency = 0.05
		guardianVignette.BackgroundTransparency = 1
		runTimer.Text = ""
	end
end

function HUD.setCargo(cargo: any)
	state.cargo = cargo
	local eggs = (cargo and cargo.eggs) or {}
	local count = (cargo and cargo.count) or #eggs
	if cargo and cargo.egg then count = 1 end
	local isSafe = cargo ~= nil and cargo.safe == true
	if cargo and cargo.traps ~= nil and trapLabel then
		trapLabel.Text = "x" .. tostring(cargo.traps)
	end
	HUD.setRun(count, isSafe)
	if count > lastCarryCount and eggs[1] then
		stealPopup(eggs[1])
	end
	lastCarryCount = count
	if count > 0 then
		local first = eggs[1] or (cargo and cargo.egg)
		local sp = first and Species.get(first.speciesId) or nil
		local mutPrefix = (first and first.mutation and (string.upper(first.mutation) .. " ")) or ""
		local streak = (cargo and tonumber(cargo.streak)) or 0
		local streakTag = streak >= 2 and ("  ·  STREAK x" .. tostring(streak)) or ""
		cargoFrame.Visible = true
		if isSafe then
			cargoLabel.Text = count .. (count == 1 and " EGG" or " EGGS") .. (sp and ("  ·  " .. mutPrefix .. string.upper(sp.name)) or "") .. streakTag .. "  ·  RETURN TO PEN"
			cargoLabel.TextColor3 = GREEN
		else
			cargoLabel.Text = count .. (count == 1 and " EGG" or " EGGS") .. (sp and ("  ·  " .. mutPrefix .. string.upper(sp.name)) or "") .. streakTag .. "  ·  RUN TO SAFE LINE"
			cargoLabel.TextColor3 = GOLD
		end
	else
		cargoFrame.Visible = false
	end
end

function HUD.warnGuardian()
	guardianVignette.BackgroundTransparency = 0.75
	TweenService:Create(guardianVignette, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()
end

function HUD.battle(payload: any)
	state.battle = payload
	battleFrame.Visible = payload ~= nil
	clearChildren(battleFrame)
	if not payload then return end
	local sides = payload.sides or {}
	-- AbsoluteSize can still be 0 on the first battle frame; fall back to the
	-- frame's own size rule (1,-32 inside root, clamped by its UISizeConstraint).
	local frameW = battleFrame.AbsoluteSize.X
	if frameW <= 0 then frameW = math.clamp(root.AbsoluteSize.X - 32, 280, 560) end
	for i, side in sides do
		local team = side.team or {}
		local totalHp, maxHp = 0, 0
		for _, f in team do totalHp += math.max(0, f.hp or 0); maxHp += f.maxHp or 0 end
		local frac = maxHp > 0 and totalHp / maxHp or 0
		local barW = (frameW - 30) / math.max(1, #sides)
		local x = 10 + (i - 1) * (barW + 10)
		local label = textLabel(battleFrame, { Text = (i == 1 and "YOU" or "FOE") .. "  " .. math.floor(totalHp) .. "/" .. math.floor(maxHp), Size = UDim2.fromOffset(barW, 18), Position = UDim2.fromOffset(x, 4), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
		label.TextScaled = true
		local track = new("Frame", { Size = UDim2.fromOffset(barW, 12), Position = UDim2.fromOffset(x, 24), BackgroundColor3 = INK }, battleFrame)
		corner(6, track)
		local fill = new("Frame", { Size = UDim2.fromScale(math.clamp(frac, 0, 1), 1), BackgroundColor3 = i == 1 and GREEN or CORAL }, track)
		corner(6, fill)
		local namesRow = {}
		for _, f in team do table.insert(namesRow, f.name) end
		textLabel(battleFrame, { Text = table.concat(namesRow, " · "), Size = UDim2.fromOffset(barW, 24), Position = UDim2.fromOffset(x, 40), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium, TextWrapped = true, TextScaled = true })
	end
	textLabel(battleFrame, { Text = "ROUND " .. (payload.round or 1) .. "  ·  " .. string.upper(payload.kind or ""), Size = UDim2.new(1, -20, 0, 20), Position = UDim2.fromOffset(10, 66), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = GOLD, Font = Enum.Font.GothamBold })
	local abilityRow = new("Frame", { Size = UDim2.new(1, -20, 0, 44), Position = UDim2.fromOffset(10, 90), BackgroundTransparency = 1 }, battleFrame)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Center }, abilityRow)
	for _, powerId in state.powers do
		local power = Powers.ById[powerId]
		if power and (power.kind == "combat" or power.kind == "both") then
			local b = new("TextButton", { Size = UDim2.fromOffset(78, 44), BackgroundColor3 = CARD2, Text = power.name, Font = Enum.Font.GothamBold, TextColor3 = GREEN, TextScaled = true }, abilityRow)
			corner(10, b)
			pad(5, b)
			b.MouseButton1Click:Connect(function() request(Net.REQ.BATTLE_ABILITY, { powerId = power.id }) end)
		end
	end
end

function HUD.setGaze(phase: string, text: string?)
	if not gazeBanner or not gazeLabel or not gazeStroke then return end
	gazeClearToken += 1
	local token = gazeClearToken
	if phase == "clear" then
		gazeBanner.Visible = false
		return
	end
	gazeBanner.Visible = true
	gazeLabel.Text = text or ""
	if phase == "task" then
		gazeBanner.BackgroundColor3 = Color3.fromRGB(28, 20, 52)
		gazeStroke.Color = GOLD
		gazeLabel.TextColor3 = Color3.fromRGB(255, 244, 196)
	elseif phase == "telegraph" then
		gazeBanner.BackgroundColor3 = Color3.fromRGB(54, 18, 12)
		gazeStroke.Color = Color3.fromRGB(255, 132, 48)
		gazeLabel.TextColor3 = Color3.fromRGB(255, 224, 128)
	elseif phase == "inspect" or phase == "hit" then
		gazeBanner.BackgroundColor3 = Color3.fromRGB(78, 12, 16)
		gazeStroke.Color = RED
		gazeLabel.TextColor3 = Color3.fromRGB(255, 240, 236)
		if phase == "hit" then
			task.delay(1.5, function()
				if token == gazeClearToken and gazeBanner then gazeBanner.Visible = false end
			end)
		end
	elseif phase == "safe" then
		gazeBanner.BackgroundColor3 = Color3.fromRGB(16, 46, 36)
		gazeStroke.Color = GREEN
		gazeLabel.TextColor3 = Color3.fromRGB(190, 255, 224)
		task.delay(1.6, function()
			if token == gazeClearToken and gazeBanner then gazeBanner.Visible = false end
		end)
	end
end

function HUD.divine(payload: any)
	if payload and type(payload.gazePhase) == "string" then
		HUD.setGaze(payload.gazePhase, payload.text)
		if payload.open == nil then return end
	end
	if payload and payload.open == true then
		-- Server clocks are not comparable with the client: anchor the window
		-- locally from the event duration.
		state.divine = { open = true, endsAt = os.clock() + Config.DIVINE_DURATION, remaining = payload.remaining }
	elseif payload and payload.open == false then
		state.divine = { open = false }
	end
	if payload and payload.open ~= nil and payload.remaining ~= nil and state.divine then
		state.divine.remaining = payload.remaining
	end
	if state.divine and state.divine.open then
		divineBanner.Visible = true
		local left = math.max(0, (state.divine.endsAt or 0) - os.clock())
		divineLabel.Text = "DIVINE REALM OPEN  ·  " .. Util.formatTime(left) .. "  ·  EGGS " .. tostring(state.divine.remaining or 0)
		actionButton.Visible = true
		actionButton.BackgroundColor3 = PURPLE
		actionButtonLabel.Text = "DIVINE REALM"
	else
		divineBanner.Visible = false
		actionButton.Visible = false
	end
	if HUD.layout then HUD.layout() end
	if state.panel == "divine" then renderPanel() end
end

function HUD.snapshot(payload: any)
	if payload.profile then
		state.profile = payload.profile
		if type(payload.profile.starterPackRemaining) == "number" then
			state.starterPackEndsAtLocal = os.clock() + math.max(0, payload.profile.starterPackRemaining)
		end
		if type(payload.profile.speedBoostRemaining) == "number" then
			state.speedBoostEndsAtLocal = os.clock() + math.max(0, payload.profile.speedBoostRemaining)
		end
	end
	if payload.inventory then state.inventory = payload.inventory end
	if payload.powers then state.powers = payload.powers end
	HUD.refreshAll()
	updateStarterPopup()
	-- Snapshots carry team/displayed/powers, so an open panel must re-read them.
	if state.panel then renderPanel() end
end

function HUD.onEvent(kind: string, payload: any)
	if kind == Net.EV.SNAPSHOT then
		HUD.snapshot(payload)
	elseif kind == Net.EV.COINS then
		state.profile.coins = payload.coins
		HUD.refreshAll()
	elseif kind == Net.EV.STATS then
		state.profile.speedLevel = payload.speedLevel
		state.profile.strengthLevel = payload.strengthLevel
		state.profile.speedPoints = payload.speedPoints
		state.profile.strengthPoints = payload.strengthPoints
		HUD.refreshAll()
	elseif kind == Net.EV.TOAST then
		HUD.toast(payload.text, payload.kind)
	elseif kind == Net.EV.REWARD then
		Sfx.play("reward")
		HUD.reward(payload.coins, payload.text or "")
	elseif kind == Net.EV.EGG then
		if payload.action == "secured" then
			-- Legacy event kept inert: eggs are no longer auto-secured at the
			-- old safe line; they must be carried into the kingdom pen.
			HUD.setCargo(nil)
		elseif payload.action == "added" or payload.action == "placed" then
			local found = false
			for _, egg in state.inventory.eggs do
				if egg.uid == payload.egg.uid then
					for k, v in payload.egg do egg[k] = v end
					found = true
				end
			end
			if not found then table.insert(state.inventory.eggs, payload.egg) end
			if payload.action == "placed" then
				Sfx.play("egg_wobble", 0.8)
				HUD.hint("Egg placed in your pen! Use the Hatch Egg prompt or EGGS to hatch it.")
			end
		elseif payload.action == "incubating" then
			for _, egg in state.inventory.eggs do
				if egg.uid == payload.egg.uid then egg.incubating = true; egg.readyAt = payload.egg.readyAt end
			end
		elseif payload.action == "ready" then
			HUD.toast("An egg is ready to hatch!", "good")
		elseif payload.action == "removed" then
			for i, egg in state.inventory.eggs do if egg.uid == payload.uid then table.remove(state.inventory.eggs, i) break end end
		end
		-- "incubating"/"ready" payloads are partial patches (uid only or
		-- uid+readyAt); the skipped branch above leaves them alone.
		HUD.refreshAll()
		if state.panel == "eggs" then renderPanel() end
	elseif kind == Net.EV.DRAGON then
		if type(state.inventory.dragons) ~= "table" then
			state.inventory.dragons = {}
		end
		if payload.action == "hatched" and type(payload.dragon) == "table" then
			local exists = false
			for _, d in pairs(state.inventory.dragons) do
				if type(d) == "table" and d.uid == payload.dragon.uid then
					exists = true
					break
				end
			end
			if not exists then
				table.insert(state.inventory.dragons, payload.dragon)
			end
			HUD.toast("Hatched " .. payload.dragon.name .. "!", "good")
			HUD.reward(0, payload.dragon.name .. " joined your roost")
			if payload.firstHatch == true and firstHatchPopup and payload.dragon then
				local sp = Species.get(payload.dragon.speciesId)
				local mutPrefix = payload.dragon.mutation and (payload.dragon.mutation .. " ") or ""
				firstHatchTitle.Text = mutPrefix .. payload.dragon.name
				firstHatchDetail.Text = string.format("%s · %s · +%s G/min!\nNext: Train Speed on your Treadmill, then push north to Region 2.", sp.rarity, sp.element, Util.formatNumber(sp.incomePerMinute * Eggs.mutationMultiplier(payload.dragon.mutation)))
				firstHatchPopup.Visible = true
				Sfx.play("reward")
			end
		elseif payload.action == "removed" then
			for k, d in pairs(state.inventory.dragons) do
				if type(d) == "table" and d.uid == payload.uid then
					if type(k) == "number" then table.remove(state.inventory.dragons, k) else state.inventory.dragons[k] = nil end
					break
				end
			end
		end
		HUD.refreshAll()
		if state.panel == "dragons" then renderPanel() end
	elseif kind == Net.EV.CARGO then
		HUD.setCargo(payload)
		HUD.refreshAll()
	elseif kind == Net.EV.GUARDIAN then
		if typeof(payload.position) == "Vector3" then
			state.guard = { position = payload.position, stun = tonumber(payload.stun) or 0 }
		end
		if payload.state == "pursue" then
			local char = localPlayer.Character
			local charRoot = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local position = payload.position
			-- The RUN pulse owns the vignette while carrying; only warn when idle.
			if not running and charRoot and typeof(position) == "Vector3" and (charRoot.Position - position).Magnitude < 260 then
				HUD.warnGuardian()
			end
		end
	elseif kind == Net.EV.KINGDOM then
		if payload.kingdom then
			state.profile.kingdom = payload.kingdom
		end
		if payload.openSpeedShop then
			HUD.open("speedshop")
		elseif state.panel == "kingdom" or state.panel == "speedshop" then
			renderPanel()
		end
	elseif kind == Net.EV.PLOT then
		HUD.toast((payload.owner or "Someone") .. " rules " .. (payload.name or "a kingdom") .. " (tier " .. tostring(payload.tier) .. ")", "info")
	elseif kind == Net.EV.BATTLE then
		HUD.battle(payload)
	elseif kind == Net.EV.BATTLE_END then
		HUD.battle(nil)
		if payload.reward then HUD.reward(payload.reward, payload.won and "Colosseum victory" or "Bout complete") end
	elseif kind == Net.EV.POWER then
		if payload.unlocked then
			state.powers = payload.unlocked
			if state.panel == "powers" then renderPanel() end
		end
		if payload.powerId and payload.readyAt then state.powerReady[payload.powerId] = payload.readyAt end
		if payload.used then HUD.hint("Power unleashed!") end
	elseif kind == Net.EV.DIVINE then
		HUD.divine(payload)
	elseif kind == Net.EV.CONQUEST then
		if payload.action == "challenge" then
			state.challenge = { id = payload.id }
			challengeLabel.Text = payload.from .. " challenges your kingdom to Conquest!"
			challengeFrame.Visible = true
		elseif payload.action == "settled" then
			HUD.toast(payload.won and "Conquest won! +" .. payload.trophy .. " trophies" or "Conquest lost. " .. payload.trophy .. " trophies", payload.won and "good" or "bad")
			HUD.reward(payload.coins, payload.won and "Conquest tribute" or "Consolation")
		elseif payload.action == "sent" then
			HUD.toast("Challenge sent to " .. payload.to, "info")
		elseif payload.action == "accepted" then
			HUD.toast(payload.by .. " accepted your challenge!", "good")
		elseif payload.action == "declined" then
			HUD.toast("Challenge declined.", "bad")
		elseif payload.action == "expired" then
			HUD.toast("Challenge expired.", "info")
		end
	elseif kind == Net.EV.HINT then
		if payload and payload.panel then HUD.open(payload.panel) end
	elseif kind == Net.EV.SERVER_LUCK then
		if payload and payload.active == true and (tonumber(payload.remaining) or 0) > 0 then
			state.serverLuck = {
				active = true,
				multiplier = tonumber(payload.multiplier) or 2,
				endsAt = os.clock() + (tonumber(payload.remaining) or 0),
				by = tostring(payload.by or ""),
			}
			if luckBanner then
				luckBanner.Visible = true
				luckLabel.Text = string.format("%dx LUCK BOOST  ·  %s%s", state.serverLuck.multiplier, Util.formatTime(payload.remaining), #state.serverLuck.by > 0 and ("  (" .. state.serverLuck.by .. ")") or "")
			end
		else
			state.serverLuck = { active = false, multiplier = 1, endsAt = 0, by = "" }
			if luckBanner then luckBanner.Visible = false end
		end
		if HUD.layout then HUD.layout() end
	elseif kind == Net.EV.GAMEPASSES then
		if payload and type(payload.access) == "table" then
			state.gamepasses = payload.access
		end
		if payload and type(payload.paid) == "table" then
			state.paidPasses = payload.paid
		end
		if state.panel == "shop" then renderPanel() end
	elseif kind == Net.EV.MONETIZATION then
		if payload then
			if payload.starterPackClaimed ~= nil then
				state.profile.starterPackClaimed = payload.starterPackClaimed == true
			end
			if payload.instantHatchTokens ~= nil then
				state.profile.instantHatchTokens = math.max(0, math.floor(tonumber(payload.instantHatchTokens) or 0))
			end
			if type(payload.starterPackRemaining) == "number" then
				state.starterPackEndsAtLocal = os.clock() + math.max(0, payload.starterPackRemaining)
			end
			if type(payload.speedBoostRemaining) == "number" then
				state.speedBoostEndsAtLocal = os.clock() + math.max(0, payload.speedBoostRemaining)
			end
		end
		HUD.refreshAll()
		updateStarterPopup()
		if state.panel == "shop" or state.panel == "eggs" then renderPanel() end
	elseif kind == Net.EV.SERVER_EVENT then
		if payload then
			local active = payload.active == true
			local accentHex = tostring(payload.accentHex or "#5CE6FF")
			local accentColor = TEAL
			local okHex, parsed = pcall(Color3.fromHex, accentHex)
			if okHex and parsed then accentColor = parsed end
			state.serverEvent = {
				active = active,
				eventName = tostring(payload.eventName or ""),
				primaryMutation = tostring(payload.primaryMutation or ""),
				accentHex = accentHex,
				bannerText = tostring(payload.bannerText or ""),
				endsAt = os.clock() + math.max(0, tonumber(payload.remaining) or 0),
				nextEventAt = os.clock() + math.max(0, tonumber(payload.nextEventIn) or 0),
				nextEventName = tostring(payload.nextEventName or "Dragon Storm"),
			}
			if eventBanner then
				eventBanner.Visible = true
				if active then
					eventStroke.Color = accentColor
					eventLabel.TextColor3 = accentColor
					local mult = Eggs.mutationMultiplier(state.serverEvent.primaryMutation)
					eventLabel.Text = string.format("%s  ·  %s %dx  ·  %s", string.upper(state.serverEvent.eventName), string.upper(state.serverEvent.primaryMutation), mult, Util.formatTime(tonumber(payload.remaining) or 0))
				else
					eventStroke.Color = TEAL
					eventLabel.TextColor3 = TEXT
					eventLabel.Text = string.format("NEXT EVENT: %s  ·  %s", string.upper(state.serverEvent.nextEventName), Util.formatTime(tonumber(payload.nextEventIn) or 0))
				end
			end
			if active and payload.announced == true and eventAnnounce and #state.serverEvent.bannerText > 0 then
				eventAnnounceToken += 1
				local token = eventAnnounceToken
				eventAnnounceStroke.Color = accentColor
				eventAnnounceLabel.TextColor3 = accentColor
				eventAnnounceLabel.Text = state.serverEvent.bannerText
				eventAnnounce.Visible = true
				task.delay(5, function()
					if token == eventAnnounceToken and eventAnnounce then
						eventAnnounce.Visible = false
					end
				end)
			end
			if HUD.layout then HUD.layout() end
		end
	elseif kind == Net.EV.RETENTION then
		if payload then
			state.retention = payload
			if payload.playtime and type(payload.playtime.elapsed) == "number" then
				state.sessionStartLocal = os.clock() - math.max(0, payload.playtime.elapsed)
			end
			if friendBadge and payload.friends then
				local count = math.max(0, math.floor(tonumber(payload.friends.count) or 0))
				local pct = math.max(0, math.floor(tonumber(payload.friends.bonusPercent) or 0))
				local wasVis = friendBadge.Visible
				friendBadge.Visible = count > 0
				if count > 0 then
					friendBadgeLabel.Text = string.format("+%d%% FRIENDS (%d)", pct, count)
				end
				if wasVis ~= friendBadge.Visible and HUD.layout then HUD.layout() end
			end
			if state.panel == "rewards" or state.panel == "index" or state.panel == "rebirth" or state.panel == "kingdom" then
				renderPanel()
			end
		end
	end
end

function HUD.tick()
	if state.panel == "rewards" and state.rewardsTab == "playtime" and #playtimeButtons > 0 then
		local elapsed = math.max(0, math.floor(os.clock() - state.sessionStartLocal))
		for _, entry in playtimeButtons do
			if entry.btn and entry.btn.Parent then
				local ready = elapsed >= entry.seconds
				if ready then
					entry.btn.Text = "CLAIM"
					entry.btn.BackgroundColor3 = GREEN
					entry.btn.TextColor3 = INK
					entry.btn.Active = true
					entry.btn.AutoButtonColor = true
				else
					entry.btn.Text = Util.formatTime(entry.seconds - elapsed)
				end
			end
		end
	end
	if state.speedBoostEndsAtLocal > 0 then
		local boostLeft = math.max(0, state.speedBoostEndsAtLocal - os.clock())
		if boostLeft > 0 then
			speedLabel.Text = "SPD " .. (state.profile.speedLevel or 0) .. " · 2x"
			speedLabel.TextColor3 = GOLD
		else
			state.speedBoostEndsAtLocal = 0
			speedLabel.Text = "SPD " .. (state.profile.speedLevel or 0)
			speedLabel.TextColor3 = TEXT
		end
	end
	if starterPopup and starterPopup.Visible then
		updateStarterPopup()
	end
	local bannerChanged = false
	if state.serverLuck and state.serverLuck.active then
		local luckLeft = math.max(0, (state.serverLuck.endsAt or 0) - os.clock())
		if luckLeft <= 0 then
			state.serverLuck.active = false
			bannerChanged = true
		elseif luckBanner then
			luckLabel.Text = string.format("%dx LUCK BOOST  ·  %s%s", state.serverLuck.multiplier or 2, Util.formatTime(luckLeft), #state.serverLuck.by > 0 and ("  (" .. state.serverLuck.by .. ")") or "")
		end
	end
	if state.serverEvent and eventBanner then
		if state.serverEvent.active then
			local evLeft = math.max(0, (state.serverEvent.endsAt or 0) - os.clock())
			if evLeft <= 0 then
				state.serverEvent.active = false
				bannerChanged = true
			else
				local mult = Eggs.mutationMultiplier(state.serverEvent.primaryMutation)
				eventLabel.Text = string.format("%s  ·  %s %dx  ·  %s", string.upper(state.serverEvent.eventName), string.upper(state.serverEvent.primaryMutation), mult, Util.formatTime(evLeft))
			end
		elseif (state.serverEvent.nextEventAt or 0) > 0 then
			local waitLeft = math.max(0, state.serverEvent.nextEventAt - os.clock())
			eventStroke.Color = TEAL
			eventLabel.TextColor3 = TEXT
			eventLabel.Text = string.format("NEXT EVENT: %s  ·  %s", string.upper(state.serverEvent.nextEventName), Util.formatTime(waitLeft))
		end
	end
	if bannerChanged and HUD.layout then HUD.layout() end
	if running then
		local stun = state.guard and state.guard.stun or 0
		if stun > 0 then
			runTimer.Text = "TRAPPED " .. math.ceil(stun) .. "s"
			runTimer.TextColor3 = TEAL
		else
			local char = localPlayer.Character
			local charRoot = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local gp = state.guard and state.guard.position
			if charRoot and typeof(gp) == "Vector3" then
				local eta = math.max(0, (gp - charRoot.Position).Magnitude - Config.GUARDIAN_CATCH_RADIUS) / Config.GUARDIAN_BASE_SPEED
				runTimer.Text = string.format("GUARD ~%.0fs", eta)
				runTimer.TextColor3 = Color3.fromRGB(255, 226, 214)
			else
				runTimer.Text = ""
			end
		end
	end
	if state.divine and state.divine.open then
		local left = math.max(0, (state.divine.endsAt or 0) - os.clock())
		if left <= 0 then
			state.divine.open = false
			divineBanner.Visible = false
			actionButton.Visible = false
			if HUD.layout then HUD.layout() end
			return
		end
		divineLabel.Text = "DIVINE REALM OPEN  ·  " .. Util.formatTime(left) .. "  ·  EGGS " .. tostring(state.divine.remaining or 0)
	end
end

return HUD
