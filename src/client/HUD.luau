--!strict
-- Mobile-first HUD. One ScreenGui, scale-aware layout, big touch targets, and
-- modal panels for eggs, dragons, shop, kingdom, powers, trophies, divine and
-- battle. Contextual: panels only appear when asked for.

local Players = game:GetService("Players")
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
local actionButton: TextButton
local actionButtonLabel: TextLabel
local guardianVignette: Frame
local contextLabel: TextLabel

local TOAST_COLORS = { good = GREEN, bad = RED, info = TEAL }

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
local function stroke(color: Color3, thickness: number, transparency: number, parent: Instance)
	new("UIStroke", { Color = color, Thickness = thickness, Transparency = transparency, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
end
local function pad(px: number, parent: Instance)
	new("UIPadding", { PaddingLeft = UDim.new(0, px), PaddingRight = UDim.new(0, px), PaddingTop = UDim.new(0, px), PaddingBottom = UDim.new(0, px) }, parent)
end

local function request(kind: string, data: any?)
	Net.request(localPlayer, kind, data)
end

local function pill(parent: Instance, width: number, accent: Color3, iconId: string?): Frame
	local f = new("Frame", {
		Size = UDim2.fromOffset(width, 42),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.12,
	}, parent)
	corner(21, f)
	stroke(accent, 1.5, 0.3, f)
	if iconId then
		new("ImageLabel", {
			Size = UDim2.fromOffset(22, 22),
			Position = UDim2.fromOffset(10, 10),
			BackgroundTransparency = 1,
			Image = iconId,
		}, f)
	else
		local dot = new("Frame", {
			Size = UDim2.fromOffset(10, 10),
			Position = UDim2.fromOffset(14, 16),
			BackgroundColor3 = accent,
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
	b.MouseButton1Click:Connect(function() Sfx.play("click") onClick() end)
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
	gui = new("ScreenGui", { Name = "DK_HUD", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 10 }, localPlayer:WaitForChild("PlayerGui"))
	root = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, gui)

	-- Top bar
	topBar = new("Frame", {
		Size = UDim2.new(1, -24, 0, 46),
		Position = UDim2.fromOffset(12, 10),
		BackgroundTransparency = 1,
	}, root)
	local topLayout = new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Center }, topBar)
	local coinPill = pill(topBar, 168, GOLD, Config.ICONS.coin)
	coinLabel = textLabel(coinPill, { Text = "0", Size = UDim2.new(1, -38, 1, 0), Position = UDim2.fromOffset(30, 0), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack })
	textLabel(coinPill, { Text = "GOLD", Size = UDim2.new(1, -38, 0, 10), Position = UDim2.new(0, 30, 1, -13), TextColor3 = MUTED, Font = Enum.Font.GothamMedium })
	local eggPill = pill(topBar, 120, TEAL, Config.ICONS.egg)
	eggLabel = textLabel(eggPill, { Text = "0 EGGS", Size = UDim2.new(1, -34, 1, 0), Position = UDim2.fromOffset(30, 0), TextXAlignment = Enum.TextXAlignment.Left })
	local colPill = pill(topBar, 150, PURPLE, Config.ICONS.dragon)
	collectionLabel = textLabel(colPill, { Text = "0/300", Size = UDim2.new(1, -34, 1, 0), Position = UDim2.fromOffset(30, 0), TextXAlignment = Enum.TextXAlignment.Left })
	local trophyPill = pill(topBar, 124, CORAL, Config.ICONS.trophy)
	trophyLabel = textLabel(trophyPill, { Text = "0", Size = UDim2.new(1, -34, 1, 0), Position = UDim2.fromOffset(30, 0), TextXAlignment = Enum.TextXAlignment.Left })

	-- Contextual hint
	hintLabel = textLabel(root, {
		Text = "",
		Size = UDim2.new(1, -32, 0, 26),
		Position = UDim2.fromOffset(16, 62),
		TextColor3 = TEXT,
		Font = Enum.Font.GothamMedium,
		TextScaled = true,
		TextTransparency = 1,
	})

	-- Left quick rail
	local rail = new("Frame", {
		Size = UDim2.fromOffset(92, 300),
		Position = UDim2.new(0, 12, 0.5, -60),
		BackgroundTransparency = 1,
	}, root)
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, rail)
	local railButtons = {
		{ "SHOP", GOLD, function() HUD.open("shop") end, Config.ICONS.shop },
		{ "KINGDOM", CORAL, function() HUD.open("kingdom") end, Config.ICONS.castle },
		{ "DRAGONS", PURPLE, function() HUD.open("dragons") end, Config.ICONS.dragon },
		{ "EGGS", TEAL, function() HUD.open("eggs") end, Config.ICONS.egg },
		{ "POWERS", GREEN, function() HUD.open("powers") end, Config.ICONS.sword },
	}
	for _, entry in railButtons do
		local b = new("TextButton", {
			Size = UDim2.fromOffset(88, 46),
			BackgroundColor3 = CARD,
			BackgroundTransparency = 0.1,
			Text = entry[1],
			Font = Enum.Font.GothamBlack,
			TextColor3 = entry[2],
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Right,
			LayoutOrder = #rail:GetChildren(),
		}, rail)
		corner(10, b)
		stroke(entry[2], 1.5, 0.35, b)
		pad(6, b)
		new("ImageLabel", {
			Size = UDim2.fromOffset(24, 24),
			Position = UDim2.new(0, 8, 0.5, -12),
			BackgroundTransparency = 1,
			Image = entry[4],
		}, b)
		local label = b:FindFirstChildOfClass("TextLabel")
		local padding = label and label:FindFirstChildOfClass("UIPadding")
		if padding then padding.PaddingLeft = UDim.new(0, 30) end
		local action = entry[3]
		b.MouseButton1Click:Connect(function() action() end)
	end

	-- Stats bottom-left
	local stats = new("Frame", {
		Size = UDim2.fromOffset(220, 64),
		Position = UDim2.new(0, 12, 1, -78),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.12,
	}, root)
	corner(12, stats)
	stroke(TEAL, 1, 0.5, stats)
	pad(8, stats)
	new("ImageLabel", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(0, 0), BackgroundTransparency = 1, Image = Config.ICONS.speed }, stats)
	speedLabel = textLabel(stats, { Text = "SPEED  Lv 0", Size = UDim2.new(1, -22, 0, 14), Position = UDim2.fromOffset(22, 0), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
	local speedTrack = new("Frame", { Size = UDim2.new(1, 0, 0, 8), Position = UDim2.fromOffset(0, 18), BackgroundColor3 = INK }, stats)
	corner(4, speedTrack)
	speedBar = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = TEAL }, speedTrack)
	corner(4, speedBar)
	new("ImageLabel", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(0, 32), BackgroundTransparency = 1, Image = Config.ICONS.strength }, stats)
	strengthLabel = textLabel(stats, { Text = "STRENGTH  Lv 0", Size = UDim2.new(1, -22, 0, 14), Position = UDim2.fromOffset(22, 32), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
	local strengthTrack = new("Frame", { Size = UDim2.new(1, 0, 0, 8), Position = UDim2.fromOffset(0, 50), BackgroundColor3 = INK }, stats)
	corner(4, strengthTrack)
	strengthBar = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = CORAL }, strengthTrack)
	corner(4, strengthBar)

	-- Toast feed
	toastFrame = new("Frame", {
		Size = UDim2.new(1, -200, 0, 120),
		Position = UDim2.new(0.5, 0, 1, -170),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
	}, root)
	local toastLayout = new("UIListLayout", { Padding = UDim.new(0, 4), VerticalAlignment = Enum.VerticalAlignment.Bottom, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, toastFrame)

	-- Cargo indicator
	cargoFrame = new("Frame", {
		Size = UDim2.fromOffset(260, 36),
		Position = UDim2.new(0.5, 0, 1, -64),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.2,
		Visible = false,
	}, root)
	corner(18, cargoFrame)
	stroke(GOLD, 1.5, 0.2, cargoFrame)
	cargoLabel = textLabel(cargoFrame, { Text = "", Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold })

	-- Reward popup
	rewardLabel = textLabel(root, {
		Text = "",
		Size = UDim2.fromOffset(400, 56),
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
	local vignetteGradient = new("UIGradient", { Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.35, 1),
		NumberSequenceKeypoint.new(1, 1),
	}) }, guardianVignette)

	-- Divine banner
	divineBanner = new("Frame", {
		Size = UDim2.fromOffset(300, 38),
		Position = UDim2.new(0.5, 0, 0, 64),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.1,
		Visible = false,
	}, root)
	corner(19, divineBanner)
	stroke(PURPLE, 1.5, 0.2, divineBanner)
	divineLabel = textLabel(divineBanner, { Text = "", Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold })

	-- Action button (divine / arena context)
	local sprintButton = new("TextButton", {
		Size = UDim2.fromOffset(132, 44),
		Position = UDim2.new(1, -144, 1, -136),
		BackgroundColor3 = CARD,
		Text = "SPRINT",
		Font = Enum.Font.GothamBlack,
		TextColor3 = TEAL,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, root)
	corner(22, sprintButton)
	stroke(TEAL, 1.5, 0.3, sprintButton)
	pad(6, sprintButton)
	new("ImageLabel", { Size = UDim2.fromOffset(22, 22), Position = UDim2.fromOffset(10, 11), BackgroundTransparency = 1, Image = Config.ICONS.speed }, sprintButton)
	local sprinting = false
	sprintButton.MouseButton1Click:Connect(function()
		sprinting = not sprinting
		sprintButton.BackgroundColor3 = sprinting and TEAL or CARD
		sprintButton.TextColor3 = sprinting and INK or TEAL
		request(Net.REQ.SPRINT, { on = sprinting })
	end)

	actionButton = new("TextButton", {
		Size = UDim2.fromOffset(132, 52),
		Position = UDim2.new(1, -144, 1, -78),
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
		Size = UDim2.fromOffset(320, 110),
		Position = UDim2.new(0.5, 0, 0.5, -220),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = CARD,
		Visible = false,
	}, root)
	corner(14, challengeFrame)
	stroke(CORAL, 2, 0.1, challengeFrame)
	pad(12, challengeFrame)
	challengeLabel = textLabel(challengeFrame, { Text = "", Size = UDim2.new(1, 0, 0, 40), TextWrapped = true, Font = Enum.Font.GothamBold, TextScaled = true })
	local acceptRow = new("Frame", { Size = UDim2.new(1, 0, 0, 46), Position = UDim2.fromOffset(0, 54), BackgroundTransparency = 1 }, challengeFrame)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center }, acceptRow)
	local accept = new("TextButton", { Size = UDim2.fromOffset(140, 46), BackgroundColor3 = GREEN, Text = "ACCEPT", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, acceptRow)
	corner(10, accept)
	local decline = new("TextButton", { Size = UDim2.fromOffset(140, 46), BackgroundColor3 = CARD2, Text = "DECLINE", Font = Enum.Font.GothamBlack, TextColor3 = TEXT, TextScaled = true }, acceptRow)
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
		Size = UDim2.new(1, -120, 0, 128),
		Position = UDim2.new(0.5, 0, 1, -150),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundColor3 = CARD,
		BackgroundTransparency = 0.08,
		Visible = false,
	}, root)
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
		Size = UDim2.new(0.92, 0, 0.82, 0),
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

	-- Context label above prompts on mobile
	contextLabel = textLabel(root, {
		Text = "",
		Size = UDim2.new(1, -32, 0, 22),
		Position = UDim2.new(0, 16, 1, -120),
		TextColor3 = MUTED,
		Font = Enum.Font.GothamMedium,
		TextScaled = true,
	})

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

local function renderEggs()
	local eggs = state.inventory.eggs or {}
	if #eggs == 0 then
		emptyNote(panelBody, "No eggs yet. Find a nest in the wilderness and steal one.")
		return
	end
	for i, egg in eggs do
		local r = row(panelBody, 76)
		r.LayoutOrder = i
		local sp = Species.get(egg.speciesId)
		local design = Eggs.design(egg.speciesId)
		local swatch = new("Frame", { Size = UDim2.fromOffset(44, 54), Position = UDim2.fromOffset(10, 11), BackgroundColor3 = design.shellColor }, r)
		corner(22, swatch)
		stroke(design.accentColor, 2, 0.1, swatch)
		textLabel(r, { Text = (egg.mutation and (egg.mutation .. " ") or "") .. sp.name, Size = UDim2.new(1, -170, 0, 22), Position = UDim2.fromOffset(64, 10), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
		textLabel(r, { Text = sp.rarity .. "  ·  " .. egg.sizeClass .. "  ·  " .. egg.rarity, Size = UDim2.new(1, -170, 0, 16), Position = UDim2.fromOffset(64, 32), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rarityColor(egg.rarity), Font = Enum.Font.GothamMedium })
		local status = egg.incubating and ("READY" ) or "HATCH"
		if egg.incubating and egg.readyAt > os.time() then
			status = Util.formatTime(egg.readyAt - os.time())
		end
		local action = new("TextButton", { Size = UDim2.fromOffset(96, 34), Position = UDim2.new(1, -108, 0, 8), BackgroundColor3 = egg.incubating and GOLD or GREEN, Text = status, Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, r)
		corner(9, action)
		pad(4, action)
		local uid = egg.uid
		action.MouseButton1Click:Connect(function()
			request(Net.REQ.HATCH, { uid = uid })
		end)
		local sell = new("TextButton", { Size = UDim2.fromOffset(96, 28), Position = UDim2.new(1, -108, 0, 44), BackgroundColor3 = CARD, Text = "SELL", Font = Enum.Font.GothamBold, TextColor3 = CORAL, TextScaled = true }, r)
		corner(8, sell)
		sell.MouseButton1Click:Connect(function()
			request(Net.REQ.SELL_EGG, { uid = uid })
		end)
		if egg.incubating then
			local speed = new("TextButton", { Size = UDim2.fromOffset(60, 22), Position = UDim2.new(1, -174, 0, 12), BackgroundColor3 = TEAL, Text = "⚡", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, r)
			corner(8, speed)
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
	local team = state.profile.team or {}
	local displayed = state.profile.displayed or {}
	for i, d in dragons do
		local r = row(panelBody, 72)
		r.LayoutOrder = i
		local sp = Species.get(d.speciesId)
		local swatch = new("Frame", { Size = UDim2.fromOffset(40, 40), Position = UDim2.fromOffset(10, 16), BackgroundColor3 = sp.colors.primary }, r)
		corner(20, swatch)
		stroke(sp.colors.accent, 2, 0.1, swatch)
		textLabel(r, { Text = d.name, Size = UDim2.new(1, -160, 0, 22), Position = UDim2.fromOffset(60, 10), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
		textLabel(r, { Text = sp.rarity .. "  ·  " .. d.sizeClass .. "  ·  " .. sp.element, Size = UDim2.new(1, -160, 0, 16), Position = UDim2.fromOffset(60, 32), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rarityColor(sp.rarity), Font = Enum.Font.GothamMedium })
		local inTeam = table.find(team, d.uid) ~= nil
		local teamBtn = new("TextButton", { Size = UDim2.fromOffset(48, 26), Position = UDim2.new(1, -116, 0, 8), BackgroundColor3 = inTeam and GOLD or CARD, Text = "TEAM", Font = Enum.Font.GothamBlack, TextColor3 = inTeam and INK or TEXT, TextScaled = true }, r)
		corner(8, teamBtn)
		teamBtn.MouseButton1Click:Connect(function()
			local newTeam = {}
			for _, uid in team do if uid ~= d.uid then table.insert(newTeam, uid) end end
			if not inTeam then table.insert(newTeam, d.uid) end
			request(Net.REQ.EQUIP_TEAM, { uids = newTeam })
		end)
		local inDisplay = table.find(displayed, d.uid) ~= nil
		local dispBtn = new("TextButton", { Size = UDim2.fromOffset(48, 26), Position = UDim2.new(1, -116, 0, 38), BackgroundColor3 = inDisplay and PURPLE or CARD, Text = "SHOW", Font = Enum.Font.GothamBlack, TextColor3 = inDisplay and INK or TEXT, TextScaled = true }, r)
		corner(8, dispBtn)
		dispBtn.MouseButton1Click:Connect(function()
			request(Net.REQ.DISPLAY_DRAGON, { uid = d.uid })
		end)
		local sellBtn = new("TextButton", { Size = UDim2.fromOffset(44, 26), Position = UDim2.new(1, -60, 0, 8), BackgroundColor3 = CARD, Text = "SELL", Font = Enum.Font.GothamBold, TextColor3 = CORAL, TextScaled = true }, r)
		corner(8, sellBtn)
		sellBtn.MouseButton1Click:Connect(function()
			request(Net.REQ.SELL_DRAGON, { uid = d.uid })
		end)
	end
end

local function renderShop()
	local profile = state.profile
	textLabel(panelBody, { Text = "SUPPLIES", Size = UDim2.new(1, 0, 0, 20), TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack })
	for i, item in Upgrades.Shop do
		local r = row(panelBody, 58)
		r.LayoutOrder = i
		textLabel(r, { Text = item.name, Size = UDim2.new(1, -150, 0, 20), Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
		textLabel(r, { Text = item.description, Size = UDim2.new(1, -150, 0, 24), Position = UDim2.fromOffset(10, 28), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium, TextWrapped = true })
		local buy = new("TextButton", { Size = UDim2.fromOffset(110, 34), Position = UDim2.new(1, -120, 0.5, -17), BackgroundColor3 = GOLD, Text = Util.formatNumber(item.cost) .. " G", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, r)
		corner(9, buy)
		local id = item.id
		buy.MouseButton1Click:Connect(function() request(Net.REQ.SHOP_BUY, { itemId = id }) end)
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
		local up = new("TextButton", { Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = CORAL, Text = "UPGRADE TO " .. string.upper(next.name) .. "  ·  " .. Util.formatNumber(next.cost) .. " G", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, panelBody)
		corner(10, up)
		pad(6, up)
		up.MouseButton1Click:Connect(function() request(Net.REQ.UPGRADE_KINGDOM, {}) end)
	end
	local treadmill = Upgrades.treadmill(k.treadmillTier)
	local nextTread = Upgrades.treadmill(k.treadmillTier + 1)
	local r2 = row(panelBody, 84)
	textLabel(r2, { Text = "TREADMILL  ·  " .. treadmill.name, Size = UDim2.new(1, -20, 0, 22), Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
	textLabel(r2, { Text = "Training rate " .. string.format("%.1f", treadmill.rate) .. " points/s", Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(10, 32), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium })
	if nextTread then
		local buy = new("TextButton", { Size = UDim2.fromOffset(150, 30), Position = UDim2.new(0, 10, 1, -38), BackgroundColor3 = TEAL, Text = "UPGRADE  ·  " .. Util.formatNumber(nextTread.cost - treadmill.cost) .. " G", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, r2)
		corner(8, buy)
		buy.MouseButton1Click:Connect(function() request(Net.REQ.BUY_TREADMILL, {}) end)
	end
	local rename = new("TextBox", { Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = CARD2, Text = k.name, PlaceholderText = "Rename your kingdom", Font = Enum.Font.GothamMedium, TextColor3 = TEXT, ClearTextOnFocus = false }, panelBody)
	corner(8, rename)
	pad(8, rename)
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
		local r = row(panelBody, 62)
		r.LayoutOrder = i
		textLabel(r, { Text = power.name .. "  ·  " .. power.element, Size = UDim2.new(1, -20, 0, 22), Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold, TextColor3 = have and TEXT or MUTED })
		textLabel(r, { Text = have and power.description or ("Collect a " .. power.element .. " dragon to awaken this power."), Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 30), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = have and MUTED or CARD2, Font = Enum.Font.GothamMedium, TextWrapped = true })
		if have then
			local readyAt = state.powerReady[power.id] or 0
			local use = new("TextButton", { Size = UDim2.fromOffset(70, 28), Position = UDim2.new(1, -80, 0, 16), BackgroundColor3 = GREEN, Text = "USE", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, r)
			corner(8, use)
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
		local go = new("TextButton", { Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = PURPLE, Text = "ENTER THE DIVINE REALM", Font = Enum.Font.GothamBlack, TextColor3 = INK, TextScaled = true }, panelBody)
		corner(10, go)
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
	Sfx.play("open")
	state.panel = kind
	overlay.Visible = true
	panelTitle.Text = string.upper(kind)
	renderPanel()
end

function HUD.close()
	Sfx.play("close")
	state.panel = nil
	overlay.Visible = false
	clearChildren(panelBody)
end

-- Live updates ----------------------------------------------------------------

function HUD.refreshAll()
	local p = state.profile
	if not p then return end
	coinLabel.Text = Util.formatNumber(p.coins or 0)
	eggLabel.Text = tostring(p.eggCount or 0) .. " EGGS"
	collectionLabel.Text = tostring(p.collection or 0) .. "/300"
	trophyLabel.Text = tostring(p.trophies or 0)
	speedLabel.Text = "SPEED  Lv " .. (p.speedLevel or 0)
	strengthLabel.Text = "STRENGTH  Lv " .. (p.strengthLevel or 0)
	local need = Config.TRAIN_POINTS_PER_LEVEL
	local sp = (p.speedPoints or 0) / need
	local st = (p.strengthPoints or 0) / need
	speedBar.Size = UDim2.fromScale(math.clamp(sp, 0, 1), 1)
	strengthBar.Size = UDim2.fromScale(math.clamp(st, 0, 1), 1)
	if state.panel then renderPanel() end
end

function HUD.toast(message: string, kind: string?)
	local holder = new("Frame", { Size = UDim2.fromOffset(420, 30), BackgroundColor3 = CARD, BackgroundTransparency = 0.15 }, toastFrame)
	corner(15, holder)
	stroke(TOAST_COLORS[kind or "info"] or TEAL, 1.5, 0.2, holder)
	local label = textLabel(holder, { Text = message, Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), Font = Enum.Font.GothamMedium, TextScaled = true })
	pad(6, label)
	task.delay(4.2, function()
		if holder.Parent then
			TweenService:Create(holder, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(label, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			task.wait(0.45)
			holder:Destroy()
		end
	end)
end

function HUD.hint(message: string)
	hintLabel.Text = message
	hintLabel.TextTransparency = 0
	TweenService:Create(hintLabel, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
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

function HUD.setCargo(cargo: any)
	state.cargo = cargo
	if cargo and cargo.egg then
		local sp = Species.get(cargo.egg.speciesId)
		cargoFrame.Visible = true
		cargoLabel.Text = "CARRYING: " .. string.upper(sp.name) .. " EGG  ·  RUN TO THE SAFE LINE"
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
	for i, side in sides do
		local team = side.team or {}
		local totalHp, maxHp = 0, 0
		for _, f in team do totalHp += math.max(0, f.hp); maxHp += f.maxHp end
		local frac = maxHp > 0 and totalHp / maxHp or 0
		local barW = (battleFrame.AbsoluteSize.X - 30) / math.max(1, #sides)
		local x = 10 + (i - 1) * (barW + 10)
		local label = textLabel(battleFrame, { Text = (i == 1 and "YOU" or "FOE") .. "  " .. math.floor(totalHp) .. "/" .. math.floor(maxHp), Size = UDim2.fromOffset(barW, 18), Position = UDim2.fromOffset(x, 6), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold })
		label.TextScaled = true
		local track = new("Frame", { Size = UDim2.fromOffset(barW, 12), Position = UDim2.fromOffset(x, 28), BackgroundColor3 = INK }, battleFrame)
		corner(6, track)
		local fill = new("Frame", { Size = UDim2.fromScale(math.clamp(frac, 0, 1), 1), BackgroundColor3 = i == 1 and GREEN or CORAL }, track)
		corner(6, fill)
		local namesRow = {}
		for _, f in team do table.insert(namesRow, f.name) end
		textLabel(battleFrame, { Text = table.concat(namesRow, " · "), Size = UDim2.fromOffset(barW, 30), Position = UDim2.fromOffset(x, 44), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, Font = Enum.Font.GothamMedium, TextWrapped = true, TextScaled = true })
	end
	textLabel(battleFrame, { Text = "ROUND " .. (payload.round or 1) .. "  ·  " .. string.upper(payload.kind or ""), Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(10, 78), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = GOLD, Font = Enum.Font.GothamBold })
	local abilityRow = new("Frame", { Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 98), BackgroundTransparency = 1 }, battleFrame)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }, abilityRow)
	for _, powerId in state.powers do
		local power = Powers.ById[powerId]
		if power and (power.kind == "combat" or power.kind == "both") then
			local b = new("TextButton", { Size = UDim2.fromOffset(80, 26), BackgroundColor3 = CARD2, Text = power.name, Font = Enum.Font.GothamBold, TextColor3 = GREEN, TextScaled = true }, abilityRow)
			corner(8, b)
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
	if state.panel == "divine" then renderPanel() end
end

function HUD.snapshot(payload: any)
	if payload.profile then state.profile = payload.profile end
	if payload.inventory then state.inventory = payload.inventory end
	if payload.powers then state.powers = payload.powers end
	HUD.refreshAll()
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
			Sfx.play("wobble")
			HUD.setCargo(nil)
			HUD.hint("Egg secured. Hatch it in your kingdom.")
			request(Net.REQ.HATCH, { uid = payload.egg.uid })
		elseif payload.action == "added" then
			table.insert(state.inventory.eggs, payload.egg)
		elseif payload.action == "incubating" then
			for _, egg in state.inventory.eggs do
				if egg.uid == payload.egg.uid then egg.incubating = true; egg.readyAt = payload.egg.readyAt end
			end
		elseif payload.action == "ready" then
			HUD.toast("An egg is ready to hatch!", "good")
		elseif payload.action == "removed" then
			for i, egg in state.inventory.eggs do if egg.uid == payload.uid then table.remove(state.inventory.eggs, i) break end end
		end
		if payload.egg and payload.egg.uid then
			local found = false
			for _, egg in state.inventory.eggs do if egg.uid == payload.egg.uid then found = true end end
			if not found and payload.action ~= "secured" then table.insert(state.inventory.eggs, payload.egg) end
		end
		if state.panel == "eggs" then renderPanel() end
	elseif kind == Net.EV.DRAGON then
		if payload.action == "hatched" then
			Sfx.play("hatch")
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
		if payload.state == "pursue" then
			local char = localPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local position = payload.position
			if root and typeof(position) == "Vector3" and (root.Position - position).Magnitude < 260 then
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
		if payload.panel then HUD.open(payload.panel) end
	elseif kind == Net.EV.FX then
		-- Effects are handled by the Effects module.
	end
end

function HUD.tick()
	if state.divine and state.divine.open then
		local left = math.max(0, (state.divine.endsAt or 0) - os.clock())
		if left <= 0 then
			state.divine.open = false
			divineBanner.Visible = false
			actionButton.Visible = false
			return
		end
		divineLabel.Text = "DIVINE REALM OPEN  ·  " .. Util.formatTime(left) .. "  ·  EGGS " .. tostring(state.divine.remaining or 0)
	end
end

return HUD
