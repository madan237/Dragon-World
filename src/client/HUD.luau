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
local Net = require(Shared.Net)
local Species = require(Shared.Species)
local Eggs = require(Shared.Eggs)
local Sizes = require(Shared.Sizes)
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
}

local gui: ScreenGui
local root: Frame
local topBar: Frame
local topGrid: UIGridLayout
local rail: Frame
local railGrid: UIGridLayout
local stats: Frame
local coinLabel: TextLabel
local eggLabel: TextLabel
local collectionLabel: TextLabel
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
local panelTitle: TextLabel
local panelBody: ScrollingFrame
local battleFrame: Frame
local divineBanner: Frame
local divineLabel: TextLabel
local challengeFrame: Frame
local challengeLabel: TextLabel
local sprintButton: TextButton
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
	return new("UIStroke", { Color = color, Thickness = thickness, Transparency = transparency, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
end
local function pad(px: number, parent: Instance)
	new("UIPadding", { PaddingLeft = UDim.new(0, px), PaddingRight = UDim.new(0, px), PaddingTop = UDim.new(0, px), PaddingBottom = UDim.new(0, px) }, parent)
end

local function request(kind: string, data: any?)
	Net.request(localPlayer, kind, data)
end

local function pill(parent: Instance, accent: Color3, iconId: string?): Frame
	local f = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0,
	}, parent)
	corner(20, f)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(72, 56, 128), Color3.fromRGB(30, 24, 62)),
	}, f)
	stroke(accent, 3, 0, f)
	local plate = new("Frame", {
		Size = UDim2.fromOffset(40, 40),
		Position = UDim2.new(0, 8, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.8,
		ZIndex = 2,
	}, f)
	corner(20, plate)
	stroke(accent, 1.5, 0.3, plate)
	if iconId then
		new("ImageLabel", {
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.new(0, 14, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundTransparency = 1,
			Image = iconId,
			ZIndex = 3,
		}, f)
	else
		local dot = new("Frame", {
			Size = UDim2.fromOffset(12, 12),
			Position = UDim2.new(0, 22, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundColor3 = accent,
			ZIndex = 3,
		}, f)
		corner(6, dot)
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

-- Two-line pill text: big bold value on top, small fixed-size cap label
-- underneath. Never relies on a single scaled label that clips mid-word.
local function pillTexts(p: Frame, accent: Color3): (TextLabel, TextLabel)
	local value = textLabel(p, {
		Size = UDim2.new(1, -58, 0, 26),
		Position = UDim2.new(0, 54, 0, 6),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 251, 240),
		ZIndex = 3,
	})
	stroke(INK, 2, 0.3, value)
	local cap = textLabel(p, {
		Size = UDim2.new(1, -58, 0, 14),
		Position = UDim2.new(0, 54, 1, -21),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextScaled = false,
		TextSize = 12,
		Font = Enum.Font.GothamBold,
		TextColor3 = accent,
		ZIndex = 3,
	})
	return value, cap
end

local function button(parent: Instance, label: string, color: Color3, height: number, onClick: () -> ()): TextButton
	local b = new("TextButton", {
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = color,
		BackgroundTransparency = 0.06,
		Text = "",
		AutoButtonColor = true,
	}, parent)
	corner(12, b)
	textLabel(b, { Text = label, Size = UDim2.fromScale(1, 1), TextColor3 = INK, Font = Enum.Font.GothamBlack, TextScaled = true })
	pad(6, b:FindFirstChildOfClass("TextLabel") :: Instance)
	b.MouseButton1Click:Connect(function() Sfx.play("ui_click") onClick() end)
	return b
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
	gui = new("ScreenGui", {
		Name = "DK_HUD",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 10,
	}, localPlayer:WaitForChild("PlayerGui"))
	root = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, gui)

	-- Top bar: 4 tall value+label pills in a row on landscape/desktop, 2x2
	-- grid on narrow portrait screens (positioned by HUD.layout).
	local PILL_H = 58
	topBar = new("Frame", {
		Size = UDim2.new(1, -20, 0, PILL_H),
		Position = UDim2.fromOffset(10, 8),
		BackgroundTransparency = 1,
	}, root)
	topGrid = new("UIGridLayout", {
		CellSize = UDim2.new(0.25, -6, 0, PILL_H),
		CellPadding = UDim2.new(0, 8, 0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		FillDirectionMaxCells = 4,
	}, topBar)
	local coinPill = pill(topBar, GOLD, Config.ICONS.coin)
	coinPill.LayoutOrder = 1
	local coinCap
	coinLabel, coinCap = pillTexts(coinPill, GOLD)
	coinCap.Text = "GOLD"
	local eggPill = pill(topBar, TEAL, Config.ICONS.egg)
	eggPill.LayoutOrder = 2
	local eggCap
	eggLabel, eggCap = pillTexts(eggPill, TEAL)
	eggCap.Text = "EGGS"
	local colPill = pill(topBar, PURPLE, Config.ICONS.dragon)
	colPill.LayoutOrder = 3
	local colCap
	collectionLabel, colCap = pillTexts(colPill, Color3.fromRGB(206, 176, 255))
	colCap.Text = "SPECIES"
	local trophyPill = pill(topBar, CORAL, Config.ICONS.trophy)
	trophyPill.LayoutOrder = 4
	local trophyCap
	trophyLabel, trophyCap = pillTexts(trophyPill, Color3.fromRGB(255, 170, 130))
	trophyCap.Text = "TROPHY"

	-- Contextual hint (dark backing keeps it readable over bright grass; it
	-- stays fully transparent until HUD.hint writes a message).
	hintLabel = textLabel(root, {
		Text = "",
		Size = UDim2.new(1, -232, 0, 24),
		Position = UDim2.fromOffset(216, 74),
		TextColor3 = Color3.fromRGB(255, 252, 240),
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTransparency = 1,
		BackgroundTransparency = 1,
		BackgroundColor3 = INK,
	})
	corner(10, hintLabel)
	pad(6, hintLabel)

	-- Quick rail: 3x2 grid of big bright icon tiles on the left, clear of the
	-- thumbstick zone.
	rail = new("Frame", {
		Size = UDim2.fromOffset(204, 132),
		Position = UDim2.fromOffset(10, 74),
		BackgroundTransparency = 1,
	}, root)
	railGrid = new("UIGridLayout", {
		CellSize = UDim2.fromOffset(66, 64),
		CellPadding = UDim2.fromOffset(3, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		FillDirectionMaxCells = 3,
	}, rail)
	local railButtons = {
		{ "SHOP", GOLD, function() HUD.open("shop") end, Config.ICONS.shop },
		{ "KINGDOM", CORAL, function() HUD.open("kingdom") end, Config.ICONS.castle },
		{ "DRAGONS", PURPLE, function() HUD.open("dragons") end, Config.ICONS.dragon },
		{ "EGGS", TEAL, function() HUD.open("eggs") end, Config.ICONS.egg },
		{ "POWERS", GREEN, function() HUD.open("powers") end, Config.ICONS.sword },
		{ "TROPHY", GOLD, function() HUD.open("trophies") end, Config.ICONS.trophy },
	}
	for i, entry in railButtons do
		local accent = entry[2]
		local b = new("TextButton", {
			Size = UDim2.fromOffset(66, 64),
			BackgroundColor3 = accent,
			BackgroundTransparency = 0,
			Text = "",
			AutoButtonColor = true,
			LayoutOrder = i,
		}, rail)
		corner(14, b)
		new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.28), accent:Lerp(INK, 0.38)),
		}, b)
		stroke(Color3.fromRGB(255, 250, 240), 2.5, 0, b)
		new("ImageLabel", {
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.new(0.5, 0, 0, 3),
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundTransparency = 1,
			Image = entry[4],
		}, b)
		local lbl = textLabel(b, {
			Text = entry[1],
			Size = UDim2.new(1, -6, 0, 17),
			Position = UDim2.new(0, 3, 1, -20),
			TextColor3 = Color3.fromRGB(255, 252, 244),
			Font = Enum.Font.GothamBlack,
			TextScaled = true,
		})
		stroke(INK, 2, 0.1, lbl)
		local action = entry[3]
		b.MouseButton1Click:Connect(function() Sfx.play("ui_click") action() end)
	end

	-- Stats bottom-left/centre, above the thumbstick / jump zones on phones.
	stats = new("Frame", {
		Size = UDim2.fromOffset(236, 74),
		Position = UDim2.new(0, 10, 1, -10),
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.06,
	}, root)
	corner(14, stats)
	stroke(TEAL, 2, 0.25, stats)
	pad(7, stats)
	new("ImageLabel", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(0, 0), BackgroundTransparency = 1, Image = Config.ICONS.speed }, stats)
	speedLabel = textLabel(stats, { Text = "SPEED  Lv 0", Size = UDim2.new(1, -22, 0, 17), Position = UDim2.fromOffset(21, 0), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
	local speedTrack = new("Frame", { Size = UDim2.new(1, 0, 0, 9), Position = UDim2.fromOffset(0, 20), BackgroundColor3 = INK }, stats)
	corner(5, speedTrack)
	speedBar = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = TEAL }, speedTrack)
	corner(5, speedBar)
	new("ImageLabel", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(0, 32), BackgroundTransparency = 1, Image = Config.ICONS.strength }, stats)
	strengthLabel = textLabel(stats, { Text = "STRENGTH  Lv 0", Size = UDim2.new(1, -22, 0, 17), Position = UDim2.fromOffset(21, 32), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
	local strengthTrack = new("Frame", { Size = UDim2.new(1, 0, 0, 9), Position = UDim2.fromOffset(0, 52), BackgroundColor3 = INK }, stats)
	corner(5, strengthTrack)
	strengthBar = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = CORAL }, strengthTrack)
	corner(5, strengthBar)

	-- Toast feed: anchored above the stats / cargo area.
	toastFrame = new("Frame", {
		Size = UDim2.new(1, -32, 0, 116),
		Position = UDim2.new(0.5, 0, 1, -100),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundTransparency = 1,
	}, root)
	new("UIListLayout", { Padding = UDim.new(0, 4), VerticalAlignment = Enum.VerticalAlignment.Bottom, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, toastFrame)

	-- Cargo indicator
	cargoFrame = new("Frame", {
		Size = UDim2.fromOffset(380, 38),
		Position = UDim2.new(0.5, 0, 0, 72),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.12,
		Visible = false,
	}, root)
	corner(19, cargoFrame)
	stroke(GOLD, 2.5, 0, cargoFrame)
	cargoLabel = textLabel(cargoFrame, { Text = "", Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold })
	pad(6, cargoLabel)

	-- Reward popup
	rewardLabel = textLabel(root, {
		Text = "",
		Size = UDim2.new(0.92, 0, 0, 48),
		Position = UDim2.new(0.5, 0, 0.32, 0),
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
		Size = UDim2.fromOffset(230, 58),
		Position = UDim2.new(0.5, 0, 0.24, 0),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = RED,
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 4,
	}, root)
	corner(16, runBanner)
	stroke(Color3.fromRGB(255, 240, 232), 3, 0, runBanner)
	local runLabel = textLabel(runBanner, {
		Text = "RUN!!",
		Size = UDim2.new(1, 0, 0, 38),
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 252, 244),
		ZIndex = 5,
	})
	stroke(INK, 2.5, 0.05, runLabel)
	runTimer = textLabel(runBanner, {
		Name = "DK_RunTimer",
		Text = "",
		Size = UDim2.new(1, -14, 0, 16),
		Position = UDim2.fromOffset(7, 40),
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
	stroke(INK, 2.5, 0.1, dropButton)
	-- White trash icon drawn from frames (nothing uploaded).
	local trash = new("Frame", { Size = UDim2.fromOffset(22, 24), Position = UDim2.new(0, 18, 0.5, -4), AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 1, ZIndex = 6 }, dropButton)
	new("Frame", { Size = UDim2.fromOffset(18, 3), Position = UDim2.fromOffset(2, 0), BackgroundColor3 = Color3.fromRGB(255, 252, 244), ZIndex = 6 }, trash)
	new("Frame", { Size = UDim2.fromOffset(8, 3), Position = UDim2.fromOffset(7, -3), BackgroundColor3 = Color3.fromRGB(255, 252, 244), ZIndex = 6 }, trash)
	local bin = new("Frame", { Size = UDim2.fromOffset(14, 17), Position = UDim2.fromOffset(4, 5), BackgroundColor3 = Color3.fromRGB(255, 252, 244), ZIndex = 6 }, trash)
	corner(3, bin)
	new("Frame", { Size = UDim2.fromOffset(2, 11), Position = UDim2.fromOffset(4, 3), BackgroundColor3 = RED, ZIndex = 7 }, bin)
	new("Frame", { Size = UDim2.fromOffset(2, 11), Position = UDim2.fromOffset(8, 3), BackgroundColor3 = RED, ZIndex = 7 }, bin)
	local dropLabel = textLabel(dropButton, {
		Text = "DROP",
		Size = UDim2.new(1, -46, 1, 0),
		Position = UDim2.fromOffset(44, 0),
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 252, 244),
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
		new("Frame", { Size = UDim2.fromOffset(3, 8), Position = UDim2.new(0, i * 5 + 1, 0, -4), BackgroundColor3 = Color3.fromRGB(210, 204, 196), ZIndex = 6 }, trapIcon)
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

	-- Action button (divine / arena context)
	sprintButton = new("TextButton", {
		Size = UDim2.fromOffset(132, 44),
		Position = UDim2.new(1, -144, 1, -186),
		BackgroundColor3 = CARD,
		Text = "",
	}, root)
	corner(22, sprintButton)
	stroke(TEAL, 1.5, 0.3, sprintButton)
	new("ImageLabel", { Size = UDim2.fromOffset(22, 22), Position = UDim2.fromOffset(12, 11), BackgroundTransparency = 1, Image = Config.ICONS.speed }, sprintButton)
	local sprintLabel = textLabel(sprintButton, {
		Text = "SPRINT",
		Size = UDim2.new(1, -44, 1, 0),
		Position = UDim2.fromOffset(38, 0),
		TextColor3 = TEAL,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
	})
	pad(8, sprintLabel)
	local sprinting = false
	sprintButton.MouseButton1Click:Connect(function()
		sprinting = not sprinting
		sprintButton.BackgroundColor3 = sprinting and TEAL or CARD
		sprintLabel.TextColor3 = sprinting and INK or TEAL
		request(Net.REQ.SPRINT, { on = sprinting })
	end)

	actionButton = new("TextButton", {
		Size = UDim2.fromOffset(132, 52),
		Position = UDim2.new(1, -144, 1, -244),
		BackgroundColor3 = PURPLE,
		Text = "",
		Visible = false,
	}, root)
	corner(26, actionButton)
	actionButtonLabel = textLabel(actionButton, { Text = "", Size = UDim2.fromScale(1, 1), TextColor3 = INK, Font = Enum.Font.GothamBlack })
	pad(8, actionButtonLabel)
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
		Position = UDim2.new(0.5, 0, 0.45, 0),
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

	-- Overlay / panel
	overlay = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Visible = false,
	}, root)
	panelCard = new("Frame", {
		Size = UDim2.new(0.92, 0, 0.86, 0),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = CARD,
	}, overlay)
	corner(18, panelCard)
	stroke(GOLD, 1.5, 0.35, panelCard)
	pad(14, panelCard)
	panelTitle = textLabel(panelCard, { Text = "", Size = UDim2.new(1, -48, 0, 30), Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left })
	local close = new("TextButton", {
		Size = UDim2.fromOffset(46, 46),
		Position = UDim2.new(1, -46, 0, -4),
		BackgroundColor3 = CARD2,
		Text = "X",
		Font = Enum.Font.GothamBlack,
		TextColor3 = TEXT,
		TextScaled = true,
	}, panelCard)
	corner(23, close)
	close.MouseButton1Click:Connect(function() HUD.close() end)
	panelBody = new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, -42),
		Position = UDim2.fromOffset(0, 42),
		BackgroundTransparency = 1,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = GOLD,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, panelCard)
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, panelBody)

	-- Responsive layout. Landscape phones (the default, locked via
	-- ScreenOrientation = LandscapeSensor) get a single row of 4 pills, a
	-- 3x2 icon rail on the left, and action buttons on the right, leaving the
	-- centre of the screen open. Narrow portrait (tablets in portrait or the
	-- Studio emulator before rotating) falls back to a 2x2 top bar and 2x3 rail.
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
		-- Short landscape windows (small Studio viewports, split-screen) use a
		-- compact arrangement so the rail, stats and action buttons never overlap.
		local compact = (not narrow) and h < 340
		-- On very short or portrait layouts only one toast is shown at once so
		-- the feed stays inside its clear band.
		compactUi = compact or narrow
		local topH = narrow and (PILL_H * 2 + 8) or PILL_H
		topBar.Size = UDim2.new(1, -20, 0, topH)
		topGrid.CellSize = narrow and UDim2.new(0.5, -4, 0, PILL_H) or UDim2.new(0.25, -6, 0, PILL_H)
		topGrid.CellPadding = UDim2.new(0, 8, 0, 8)
		topGrid.FillDirectionMaxCells = narrow and 2 or 4
		local topBottom = 8 + topH
		local divine = divineBanner.Visible
		hintLabel.Size = UDim2.new(1, -32, 0, 24)
		if narrow then
			railGrid.CellSize = UDim2.fromOffset(62, 58)
			railGrid.FillDirectionMaxCells = 2
			rail.Size = UDim2.fromOffset(128, 184)
			divineBanner.Position = UDim2.new(0.5, 0, 0, topBottom + 4)
			divineBanner.Size = UDim2.new(1, -32, 0, 34)
			hintLabel.Visible = true
			hintLabel.Position = UDim2.fromOffset(16, topBottom + (divine and 44 or 4))
			rail.Position = UDim2.fromOffset(12, topBottom + (divine and 74 or 34))
			-- Portrait fallback: stack cargo, sprint and action above the
			-- bottom-centre stats card (and above each other) so nothing
			-- overlaps on a narrow screen.
			sprintButton.Position = UDim2.new(1, -144, 1, -240)
			actionButton.Position = UDim2.new(1, -144, 1, -300)
			stats.Position = UDim2.new(0.5, 0, 1, -70)
			stats.AnchorPoint = Vector2.new(0.5, 1)
			toastFrame.Position = UDim2.new(0.5, 0, 1, -316)
			toastFrame.Size = UDim2.new(1, -32, 0, 40)
			cargoFrame.Size = UDim2.new(0, math.clamp(w - 24, 180, 380), 0, 38)
			cargoFrame.Position = UDim2.new(0.5, 0, 1, -188)
		elseif compact then
			railGrid.CellSize = UDim2.fromOffset(60, 56)
			railGrid.FillDirectionMaxCells = 3
			rail.Size = UDim2.fromOffset(186, 116)
			divineBanner.Position = UDim2.new(0.5, 70, 0, topBottom + 2)
			divineBanner.Size = UDim2.fromOffset(260, 30)
			-- Compact screens still show the onboarding hint: it sits in the
			-- clear centre band between the rail and the action buttons, and
			-- drops below the Divine banner while that banner is up.
			hintLabel.Visible = true
			hintLabel.Position = UDim2.fromOffset(214, topBottom + (divine and 36 or 2))
			hintLabel.Size = UDim2.new(1, -232, 0, 22)
			rail.Position = UDim2.fromOffset(12, topBottom + 4)
			sprintButton.Position = UDim2.new(1, -144, 1, -52)
			actionButton.Position = UDim2.new(1, -144, 1, -108)
			stats.Position = UDim2.new(0, 12, 1, -6)
			stats.AnchorPoint = Vector2.new(0, 1)
			toastFrame.Position = UDim2.new(0.5, 0, 1, -128)
			toastFrame.Size = UDim2.new(1, -32, 0, 40)
			-- Keep the cargo pill clear of the right-hand action column.
			cargoFrame.Size = UDim2.new(0, math.clamp(w - 320, 220, 380), 0, 38)
			cargoFrame.Position = UDim2.new(0.5, 0, 1, -124)
		else
			railGrid.CellSize = UDim2.fromOffset(62, 58)
			railGrid.FillDirectionMaxCells = 3
			rail.Size = UDim2.fromOffset(192, 120)
			divineBanner.Position = UDim2.new(0.5, 0, 0, topBottom + 2)
			divineBanner.Size = UDim2.fromOffset(300, 30)
			-- Keep the hint clear of the left rail and, while the Divine banner
			-- is up, below it and short of the right-hand action button.
			hintLabel.Visible = true
			hintLabel.Position = UDim2.fromOffset(216, topBottom + (divine and 36 or 4))
			hintLabel.Size = divine and UDim2.new(1, -382, 0, 22) or UDim2.new(1, -232, 0, 24)
			rail.Position = UDim2.fromOffset(12, topBottom + 8)
			sprintButton.Position = UDim2.new(1, -144, 1, -170)
			actionButton.Position = UDim2.new(1, -144, 1, -226)
			stats.Position = UDim2.new(0.5, 0, 1, -70)
			stats.AnchorPoint = Vector2.new(0.5, 1)
			toastFrame.Position = UDim2.new(0.5, 0, 1, -182)
			toastFrame.Size = UDim2.new(1, -32, 0, 80)
			cargoFrame.Size = UDim2.new(0, math.clamp(w - 24, 180, 380), 0, 38)
			cargoFrame.Position = UDim2.new(0.5, 0, 1, -182)
		end
		panelCard.Size = narrow and UDim2.new(0.94, 0, 0.9, 0) or UDim2.new(0.92, 0, 0.88, 0)
		-- Run controls share the stats slot; the RUN banner stays clear of the
		-- left rail by shrinking on narrow / short screens.
		runButtons.Position = stats.Position
		runButtons.AnchorPoint = stats.AnchorPoint
		runBanner.Size = narrow and UDim2.fromOffset(170, 50) or (compact and UDim2.fromOffset(180, 48) or UDim2.fromOffset(230, 58))
		runBanner.Position = narrow and UDim2.new(0.5, 0, 0.34, 0) or (compact and UDim2.new(0.5, 0, 0.30, 0) or UDim2.new(0.5, 0, 0.24, 0))
	end
	HUD.layout = layout
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()

	HUD.refreshAll()
end

-- Content ---------------------------------------------------------------------

local function row(parent: Instance, height: number): Frame
	local r = new("Frame", { Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = CARD2, BackgroundTransparency = 0.15 }, parent)
	corner(12, r)
	return r
end

local function emptyNote(parent: Instance, text: string)
	textLabel(parent, { Text = text, Size = UDim2.new(1, 0, 0, 60), TextColor3 = MUTED, Font = Enum.Font.GothamMedium, TextWrapped = true })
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

local function renderEggs()
	local eggs = state.inventory.eggs or {}
	if #eggs == 0 then
		emptyNote(panelBody, "No eggs yet. Find a nest in the wilderness and steal one.")
		return
	end
	local compact = isCompact()
	local rowH = compact and 74 or 118
	local totalW = 280
	for i, egg in eggs do
		local r = row(panelBody, rowH)
		r.LayoutOrder = i
		local sp = Species.get(egg.speciesId)
		local design = Eggs.design(egg.speciesId)
		local swatch = new("Frame", { Size = UDim2.fromOffset(44, 54), Position = UDim2.fromOffset(10, compact and 10 or 12), BackgroundColor3 = design.shellColor }, r)
		corner(22, swatch)
		stroke(design.accentColor, 2, 0.1, swatch)
		local tw = compact and UDim2.new(1, -(64 + totalW + 22), 0, 22) or UDim2.new(1, -74, 0, 22)
		textLabel(r, { Text = (egg.mutation and (egg.mutation .. " ") or "") .. sp.name, Size = tw, Position = UDim2.fromOffset(64, compact and 12 or 10), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
		textLabel(r, { Text = sp.rarity .. "  ·  " .. egg.sizeClass .. "  ·  " .. egg.rarity, Size = UDim2.new(tw.X.Scale, tw.X.Offset, 0, 18), Position = UDim2.fromOffset(64, compact and 36 or 32), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rarityColor(egg.rarity), Font = Enum.Font.GothamMedium })
		local status = egg.incubating and "READY" or (egg.placed and "HATCH" or "PLACE")
		if egg.incubating and egg.readyAt and egg.readyAt > os.time() then
			status = Util.formatTime(egg.readyAt - os.time())
		end
		local actionColor = egg.incubating and GOLD or (egg.placed and GREEN or TEAL)
		local btnRow = buttonStrip(r, rowH, totalW)
		local action = new("TextButton", { Size = UDim2.fromOffset(96, 44), BackgroundColor3 = actionColor, Text = status, Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, btnRow)
		corner(10, action)
		pad(6, action)
		local uid = egg.uid
		action.MouseButton1Click:Connect(function()
			if egg.incubating or egg.placed then
				request(Net.REQ.HATCH, { uid = uid })
			else
				request(Net.REQ.PLACE_EGG, { uid = uid })
			end
		end)
		local sell = new("TextButton", { Size = UDim2.fromOffset(96, 44), BackgroundColor3 = CARD, Text = "SELL", Font = Enum.Font.GothamBold, TextColor3 = CORAL, TextScaled = true }, btnRow)
		corner(10, sell)
		pad(6, sell)
		sell.MouseButton1Click:Connect(function()
			Sfx.play("coin", 0.75)
			request(Net.REQ.SELL_EGG, { uid = uid })
		end)
		if egg.incubating then
			local speed = new("TextButton", { Size = UDim2.fromOffset(72, 44), BackgroundColor3 = TEAL, Text = "SPEED", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, btnRow)
			corner(10, speed)
			pad(6, speed)
			speed.MouseButton1Click:Connect(function()
				request(Net.REQ.HATCH_SPEED, { uid = uid })
			end)
		end
	end
end

local function renderDragons()
	local dragons = state.inventory.dragons or {}
	if #dragons == 0 then
		emptyNote(panelBody, "No dragons yet. Hatch an egg to meet your first companion.")
		return
	end
	local compact = isCompact()
	local rowH = compact and 74 or 118
	local totalW = 276
	local team = state.profile.team or {}
	local displayed = state.profile.displayed or {}
	for i, d in dragons do
		local r = row(panelBody, rowH)
		r.LayoutOrder = i
		local sp = Species.get(d.speciesId)
		local swatch = new("Frame", { Size = UDim2.fromOffset(40, 40), Position = UDim2.fromOffset(10, compact and 17 or 12), BackgroundColor3 = sp.colors.primary }, r)
		corner(20, swatch)
		stroke(sp.colors.accent, 2, 0.1, swatch)
		local tw = compact and UDim2.new(1, -(60 + totalW + 24), 0, 22) or UDim2.new(1, -74, 0, 22)
		textLabel(r, { Text = d.name, Size = tw, Position = UDim2.fromOffset(60, compact and 14 or 10), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
		textLabel(r, { Text = sp.rarity .. "  ·  " .. d.sizeClass .. "  ·  " .. sp.element, Size = UDim2.new(tw.X.Scale, tw.X.Offset, 0, 18), Position = UDim2.fromOffset(60, compact and 38 or 32), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rarityColor(sp.rarity), Font = Enum.Font.GothamMedium })
		local btnRow = buttonStrip(r, rowH, totalW)
		local inTeam = table.find(team, d.uid) ~= nil
		local teamBtn = new("TextButton", { Size = UDim2.fromOffset(92, 44), BackgroundColor3 = inTeam and GOLD or CARD, Text = "TEAM", Font = Enum.Font.GothamBlack, TextColor3 = inTeam and INK or TEXT, TextScaled = true }, btnRow)
		corner(10, teamBtn)
		pad(6, teamBtn)
		teamBtn.MouseButton1Click:Connect(function()
			local newTeam = {}
			for _, uid in team do if uid ~= d.uid then table.insert(newTeam, uid) end end
			if not inTeam then table.insert(newTeam, d.uid) end
			request(Net.REQ.EQUIP_TEAM, { uids = newTeam })
		end)
		local inDisplay = table.find(displayed, d.uid) ~= nil
		local dispBtn = new("TextButton", { Size = UDim2.fromOffset(92, 44), BackgroundColor3 = inDisplay and PURPLE or CARD, Text = "SHOW", Font = Enum.Font.GothamBlack, TextColor3 = inDisplay and INK or TEXT, TextScaled = true }, btnRow)
		corner(10, dispBtn)
		pad(6, dispBtn)
		dispBtn.MouseButton1Click:Connect(function()
			request(Net.REQ.DISPLAY_DRAGON, { uid = d.uid })
		end)
		local sellBtn = new("TextButton", { Size = UDim2.fromOffset(76, 44), BackgroundColor3 = CARD, Text = "SELL", Font = Enum.Font.GothamBold, TextColor3 = CORAL, TextScaled = true }, btnRow)
		corner(10, sellBtn)
		pad(6, sellBtn)
		sellBtn.MouseButton1Click:Connect(function()
			Sfx.play("coin", 0.75)
			request(Net.REQ.SELL_DRAGON, { uid = d.uid })
		end)
	end
end

local function renderShop()
	local compact = isCompact()
	local rowH = compact and 86 or 112
	textLabel(panelBody, { Text = "SUPPLIES", Size = UDim2.new(1, 0, 0, 20), TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack })
	for i, item in Upgrades.Shop do
		local r = row(panelBody, rowH)
		r.LayoutOrder = i
		textLabel(r, { Text = item.name, Size = UDim2.new(1, -140, 0, 20), Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
		textLabel(r, { Text = item.description, Size = UDim2.new(1, -140, 0, 46), Position = UDim2.fromOffset(10, 30), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium, TextWrapped = true, TextScaled = false, TextSize = 13 })
		local buy = new("TextButton", { Size = UDim2.fromOffset(110, 44), Position = UDim2.new(1, -10, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = GOLD, Text = Util.formatNumber(item.cost) .. " G", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, r)
		corner(10, buy)
		pad(6, buy)
		local id = item.id
		buy.MouseButton1Click:Connect(function()
			Sfx.play("coin", 0.85)
			request(Net.REQ.SHOP_BUY, { itemId = id })
		end)
	end
end

local function renderKingdom()
	local profile = state.profile
	local k = profile.kingdom
	if not k then
		textLabel(panelBody, { Text = "You hold no kingdom yet.", Size = UDim2.new(1, 0, 0, 24), Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left })
		emptyNote(panelBody, "Walk to a kingdom plot beside the central road and use the Claim pedestal. The first charter costs " .. Util.formatNumber(Config.KINGDOM_CLAIM_COST) .. " gold.")
		return
	end
	local tier = Upgrades.kingdom(k.tier)
	local next = Upgrades.kingdomNext(k.tier)
	local r = row(panelBody, 92)
	textLabel(r, { Text = k.name, Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack, TextColor3 = GOLD })
	textLabel(r, { Text = "Tier " .. k.tier .. "  ·  " .. tier.name, Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(10, 34), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium })
	textLabel(r, { Text = string.format("Income bonus +%d%%   ·   Hatchery %d   ·   Habitats %d   ·   Display %d", math.floor(tier.bonus * 100), tier.hatchery, tier.habitats, tier.display), Size = UDim2.new(1, -20, 0, 32), Position = UDim2.fromOffset(10, 54), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = TEXT, Font = Enum.Font.GothamMedium, TextWrapped = true })
	if next then
		local up = new("TextButton", { Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = CORAL, Text = "UPGRADE TO " .. string.upper(next.name) .. "  ·  " .. Util.formatNumber(next.cost) .. " G", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, panelBody)
		corner(10, up)
		pad(8, up)
		up.MouseButton1Click:Connect(function() request(Net.REQ.UPGRADE_KINGDOM, {}) end)
	end
	local compact = isCompact()
	local treadmill = Upgrades.treadmill(k.treadmillTier or 1)
	local nextTread = Upgrades.treadmill((k.treadmillTier or 1) + 1)
	local r2 = row(panelBody, compact and 78 or 108)
	local tw = compact and UDim2.new(1, -180, 0, 22) or UDim2.new(1, -20, 0, 22)
	textLabel(r2, { Text = "TREADMILL  ·  " .. treadmill.name, Size = tw, Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
	textLabel(r2, { Text = "Training rate " .. string.format("%.1f", treadmill.rate) .. " points/s", Size = UDim2.new(tw.X.Scale, tw.X.Offset, 0, 18), Position = UDim2.fromOffset(10, 32), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium })
	if nextTread then
		local buy = new("TextButton", {
			Size = UDim2.fromOffset(compact and 160 or 150, 44),
			Position = compact and UDim2.new(1, -10, 0.5, 0) or UDim2.fromOffset(10, 54),
			AnchorPoint = compact and Vector2.new(1, 0.5) or Vector2.new(0, 0),
			BackgroundColor3 = TEAL,
			Text = "UPGRADE  ·  " .. Util.formatNumber(nextTread.cost - treadmill.cost) .. " G",
			Font = Enum.Font.GothamBlack,
			TextColor3 = INK,
			TextScaled = true,
		}, r2)
		corner(10, buy)
		pad(6, buy)
		buy.MouseButton1Click:Connect(function() request(Net.REQ.BUY_TREADMILL, {}) end)
	end
	local productId = Config.ROBUX_PRODUCTS and Config.ROBUX_PRODUCTS.treadmill or 0
	if nextTread and productId > 0 then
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
			MarketplaceService:PromptProductPurchase(localPlayer, productId)
		end)
	end
	local rename = new("TextBox", { Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = CARD2, Text = k.name, PlaceholderText = "Rename your kingdom", Font = Enum.Font.GothamMedium, TextColor3 = TEXT, ClearTextOnFocus = false, TextSize = 16 }, panelBody)
	corner(10, rename)
	pad(10, rename)
	rename.FocusLost:Connect(function()
		if #rename.Text > 0 then request(Net.REQ.RENAME_KINGDOM, { name = rename.Text }) end
	end)
	local income = 0
	for _, d in state.inventory.dragons or {} do income += Species.get(d.speciesId).incomePerMinute end
	emptyNote(panelBody, "Your roost earns about " .. Util.formatNumber(math.floor(income)) .. " gold per minute before bonuses.")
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
			local readyAt = state.powerReady[power.id] or 0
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
	emptyNote(panelBody, "Enter the Colosseum to practice, duel other rulers, or fight the arena boss. Conquest challenges can be sent to another kingdom holder for bounded rewards; your castle is always protected.")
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
		local opens = state.divine and state.divine.closesAt or nil
		emptyNote(panelBody, "The Divine Realm is sealed. It opens on a timer for a limited window; the HUD will announce it. Raise at least " .. Config.DIVINE_MIN_DRAGONS .. " dragons to be accepted.")
	end
end

local function renderPanel()
	clearChildren(panelBody)
	local kind = state.panel
	if kind == "eggs" then renderEggs()
	elseif kind == "dragons" then renderDragons()
	elseif kind == "shop" then renderShop()
	elseif kind == "kingdom" then renderKingdom()
	elseif kind == "powers" then renderPowers()
	elseif kind == "trophies" then renderTrophies()
	elseif kind == "divine" then renderDivine()
	end
end

function HUD.open(kind: string)
	Sfx.play("ui_open")
	state.panel = kind
	overlay.Visible = true
	panelTitle.Text = string.upper(kind)
	panelBody.CanvasPosition = Vector2.zero
	renderPanel()
end

function HUD.close()
	Sfx.play("ui_close")
	state.panel = nil
	overlay.Visible = false
	clearChildren(panelBody)
end

-- Live updates ----------------------------------------------------------------

function HUD.refreshAll()
	local p = state.profile
	if not p then return end
	coinLabel.Text = Util.formatNumber(p.coins or 0)
	eggLabel.Text = tostring(p.eggCount or 0)
	collectionLabel.Text = tostring(p.collection or 0) .. "/300"
	trophyLabel.Text = tostring(p.trophies or 0)
	speedLabel.Text = "SPEED  Lv " .. (p.speedLevel or 0)
	strengthLabel.Text = "STRENGTH  Lv " .. (p.strengthLevel or 0)
	local need = Config.TRAIN_POINTS_PER_LEVEL
	local sp = (p.speedPoints or 0) / need
	local st = (p.strengthPoints or 0) / need
	speedBar.Size = UDim2.fromScale(math.clamp(sp, 0, 1), 1)
	strengthBar.Size = UDim2.fromScale(math.clamp(st, 0, 1), 1)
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
	local holderW = (w > h) and math.clamp(w - 420, 160, 420) or math.clamp(w - 32, 160, 420)
	-- Keep the feed short: at most two toasts on normal screens and one on very
	-- short ones, oldest first out, so a burst of events cannot grow the stack
	-- up over the hint or the rail.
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
	local holder = new("Frame", { Size = UDim2.fromOffset(holderW, 34), BackgroundColor3 = CARD, BackgroundTransparency = 0.15, LayoutOrder = toastSeq }, toastFrame)
	corner(17, holder)
	local border = stroke(TOAST_COLORS[kind or "info"] or TEAL, 1.5, 0.2, holder)
	local label = textLabel(holder, { Text = message, Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), Font = Enum.Font.GothamMedium, TextScaled = true })
	pad(8, label)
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
	rewardLabel.Position = UDim2.new(0.5, 0, 0.32, 0)
	local goal = UDim2.new(0.5, 0, 0.24, 0)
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
		label.Text = "You stole " .. sp.name .. " <font color=\"#FFE14D\">EGG!</font>"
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

-- RUN!! state: banner pulse, red screen pulse, Drop/Trap controls.
function HUD.setRun(count: number)
	local was = running
	running = count > 0
	runBanner.Visible = running
	runButtons.Visible = running
	stats.Visible = not running
	if running and not was then
		if runPulse then runPulse:Cancel() end
		runPulse = TweenService:Create(runBanner, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.35 })
		runPulse:Play()
		if runVignette then runVignette:Cancel() end
		guardianVignette.BackgroundTransparency = 0.74
		runVignette = TweenService:Create(guardianVignette, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.86 })
		runVignette:Play()
	elseif not running and was then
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
	if cargo and cargo.traps ~= nil and trapLabel then
		trapLabel.Text = "x" .. tostring(cargo.traps)
	end
	HUD.setRun(count)
	if count > lastCarryCount and eggs[1] then
		stealPopup(eggs[1])
	end
	lastCarryCount = count
	if count > 0 then
		local first = eggs[1] or (cargo and cargo.egg)
		local sp = first and Species.get(first.speciesId) or nil
		cargoFrame.Visible = true
		cargoLabel.Text = "CARRYING " .. count .. (count == 1 and " EGG" or " EGGS") .. (sp and ("  ·  " .. string.upper(sp.name)) or "") .. "  ·  RUN TO THE SAFE LINE"
		cargoLabel.TextColor3 = GOLD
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
	local names = {}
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

function HUD.divine(payload: any)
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
	if payload.profile then state.profile = payload.profile end
	if payload.inventory then state.inventory = payload.inventory end
	if payload.powers then state.powers = payload.powers end
	HUD.refreshAll()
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
		if state.panel == "eggs" then renderPanel() end
	elseif kind == Net.EV.DRAGON then
		if payload.action == "hatched" then
			table.insert(state.inventory.dragons, payload.dragon)
			HUD.toast("Hatched " .. payload.dragon.name .. "!", "good")
			HUD.reward(0, payload.dragon.name .. " joined your roost")
		elseif payload.action == "removed" then
			for i, d in state.inventory.dragons do if d.uid == payload.uid then table.remove(state.inventory.dragons, i) break end end
		end
		if state.panel == "dragons" then renderPanel() end
	elseif kind == Net.EV.CARGO then
		HUD.setCargo(payload)
	elseif kind == Net.EV.GUARDIAN then
		if typeof(payload.position) == "Vector3" then
			state.guard = { position = payload.position, stun = tonumber(payload.stun) or 0 }
		end
		if payload.state == "pursue" then
			local char = localPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local position = payload.position
			-- The RUN pulse owns the vignette while carrying; only warn when idle.
			if not running and root and typeof(position) == "Vector3" and (root.Position - position).Magnitude < 260 then
				HUD.warnGuardian()
			end
		end
	elseif kind == Net.EV.KINGDOM then
		state.profile.kingdom = payload.kingdom
		if state.panel == "kingdom" then renderPanel() end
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
	elseif kind == Net.EV.FX then
		-- Effects are handled by the Effects module.
	end
end

function HUD.tick()
	if running then
		local stun = state.guard and state.guard.stun or 0
		if stun > 0 then
			runTimer.Text = "TRAPPED " .. math.ceil(stun) .. "s"
			runTimer.TextColor3 = TEAL
		else
			local char = localPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local gp = state.guard and state.guard.position
			if root and typeof(gp) == "Vector3" then
				local eta = math.max(0, (gp - root.Position).Magnitude - Config.GUARDIAN_CATCH_RADIUS) / Config.GUARDIAN_BASE_SPEED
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
