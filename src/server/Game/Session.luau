--!strict
-- Session orchestration: join/leave, character tuning, request routing with
-- rate limits, hub stall interactions and respawn checkpoints.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local AnalyticsService = game:GetService("AnalyticsService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Regions = require(Shared.Regions)
local Species = require(Shared.Species)
local Rarities = require(Shared.Rarities)
local Net = require(Shared.Net)
local Util = require(Shared.Util)
local Powers = require(Shared.Powers)
local Profiles = require(script.Parent.Parent.Data.Profiles)
local Runtime = require(script.Parent.Runtime)
local World = require(script.Parent.World)
local Kingdoms = require(script.Parent.Kingdoms)
local Inventory = require(script.Parent.Inventory)
local Arena = require(script.Parent.Arena)
local Divine = require(script.Parent.Divine)
local Products = require(script.Parent.Products)
local Events = require(script.Parent.Events)
local Retention = require(script.Parent.Retention)

local Session = {}

Session.lastRequest = {} :: { [number]: number }
Session.hubHook = nil
Session.sprint = {} :: { [number]: boolean }
Session.dashEndAt = {} :: { [number]: number }
Session.dashReadyAt = {} :: { [number]: number }
Session.stamina = {} :: { [number]: number }
Session.slowMode = {} :: { [number]: boolean }
Session.mounted = {} :: { [number]: { root: BasePart, speciesId: string, speedBonus: number, jumpBonus: number, element: string, origHipHeight: number } }
Session.strikeReadyAt = {} :: { [number]: number }
-- Per-player timestamp for requests that rebuild a whole kingdom model.
Session.heavyAt = {} :: { [number]: number }

local function leadDragonFor(profile: any): any?
	if not profile or type(profile.dragons) ~= "table" or #profile.dragons == 0 then
		return nil
	end
	if type(profile.team) == "table" and #profile.team > 0 then
		local firstUid = profile.team[1]
		for _, d in profile.dragons do
			if d.uid == firstUid then return d end
		end
	end
	return profile.dragons[1]
end

function Session.dismount(player: Player, silent: boolean?)
	local m = Session.mounted[player.UserId]
	if not m then return end
	Session.mounted[player.UserId] = nil
	if m.root and m.root.Parent then
		m.root:Destroy()
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and m.origHipHeight then
		hum.HipHeight = m.origHipHeight
	end
	player:SetAttribute("RidingDragon", false)
	player:SetAttribute("RidingSpecies", nil)
	if not silent then
		Runtime.toast(player, "Dismounted your dragon.", "info")
	end
end

function Session.toggleMount(player: Player)
	if Session.mounted[player.UserId] then
		Session.dismount(player, false)
		return
	end
	if Kingdoms.isTraining(player) then
		Runtime.toast(player, "Step off the treadmill before riding your dragon.", "bad")
		return
	end
	local profile = Runtime.profile(player.UserId)
	local lead = leadDragonFor(profile)
	if not lead then
		Runtime.toast(player, "Hatch your first dragon before riding!", "bad")
		return
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum then return end
	local origHipHeight = hum.HipHeight
	hum.HipHeight = origHipHeight + 3.2
	local sp = Species.get(lead.speciesId)
	local tier = Rarities.get(sp.rarity).tier
	local speedBonus = 8 + tier * 2.5 + math.min(10, sp.speed * 0.15)
	local jumpBonus = 10 + tier * 3.0
	local mountRoot = Instance.new("Part")
	mountRoot.Name = "MountRoot"
	mountRoot.Size = Vector3.new(3, 3, 3)
	mountRoot.Transparency = 1
	mountRoot.Anchored = true
	mountRoot.CanCollide = false
	mountRoot.CanQuery = false
	mountRoot.CanTouch = false
	mountRoot.CastShadow = false
	mountRoot.CFrame = hrp.CFrame * CFrame.new(0, -4.8, 0.35)
	mountRoot:SetAttribute("SpeciesId", sp.id)
	mountRoot:SetAttribute("RigScale", 1.18)
	mountRoot:SetAttribute("RidingOwner", player.UserId)
	mountRoot.Parent = Workspace
	CollectionService:AddTag(mountRoot, "DK_DragonRig")
	Session.mounted[player.UserId] = {
		root = mountRoot,
		speciesId = sp.id,
		speedBonus = speedBonus,
		jumpBonus = jumpBonus,
		element = sp.element,
		origHipHeight = origHipHeight,
	}
	player:SetAttribute("RidingDragon", true)
	player:SetAttribute("RidingSpecies", sp.id)
	local power = Powers.ByElement[sp.element]
	local pName = power and power.name or sp.element
	Runtime.toast(player, "Riding " .. sp.name .. " (" .. sp.element .. " · [F] " .. pName .. " Strike)!", "good")
end

function Session.dragonStrike(player: Player)
	local nowT = os.clock()
	if nowT < (Session.strikeReadyAt[player.UserId] or 0) then
		Runtime.toast(player, "Dragon Strike recharging...", "info")
		return
	end
	local profile = Runtime.profile(player.UserId)
	local lead = leadDragonFor(profile)
	if not lead then
		Runtime.toast(player, "Hatch a dragon to unleash a Dragon Strike!", "bad")
		return
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then return end
	Session.strikeReadyAt[player.UserId] = nowT + 4.0
	local sp = Species.get(lead.speciesId)
	local power = Powers.ByElement[sp.element] or Powers.List[1]
	Net.broadcast(Net.EV.FX, {
		kind = "power",
		powerId = power.id,
		position = hrp.Position,
		userId = player.UserId,
	})
	-- Also trigger the species power's PvE effect on nearby chasing guardians.
	World.usePower(player, power.id)
	-- Check for nearby rival carrying a Divine or wild stolen egg (within 30 studs).
	local attPower = sp.atk + sp.speed * 0.5 + Rarities.get(sp.rarity).tier * 12 + (Session.mounted[player.UserId] and 15 or 0)
	local bestTarget: Player? = nil
	local bestDist = 30
	for _, other in Players:GetPlayers() do
		if other ~= player and (Divine.carried[other.UserId] or (World.carried[other.UserId] and #World.carried[other.UserId] > 0)) then
			local oChar = other.Character
			local oHrp = oChar and oChar:FindFirstChild("HumanoidRootPart") :: BasePart?
			if oHrp then
				local d = (oHrp.Position - hrp.Position).Magnitude
				if d <= bestDist then
					bestDist = d
					bestTarget = other
				end
			end
		end
	end
	if not bestTarget then return end
	local oChar = bestTarget.Character
	local oHrp = oChar and oChar:FindFirstChild("HumanoidRootPart") :: BasePart?
	local defProf = Runtime.profile(bestTarget.UserId)
	local defLead = leadDragonFor(defProf)
	local defPower = 0
	if defLead then
		local dsp = Species.get(defLead.speciesId)
		defPower = dsp.atk + dsp.speed * 0.5 + Rarities.get(dsp.rarity).tier * 12
	end
	if oHrp then
		Net.broadcast(Net.EV.FX, {
			kind = "arena_clash",
			position = oHrp.Position + Vector3.new(0, 2, 0),
			from = hrp.Position,
			element = sp.element,
			speciesId = sp.id,
			big = true,
		})
	end
	if attPower >= defPower * 0.85 then
		if Divine.carried[bestTarget.UserId] then
			Divine.stealCarried(player, bestTarget)
		elseif World.carried[bestTarget.UserId] then
			World.stealCarriedFromPlayer(player, bestTarget)
		end
	else
		Runtime.toast(player, bestTarget.DisplayName .. "'s dragon blocked your strike! Hatch a stronger species!", "bad")
		Runtime.toast(bestTarget, "Your dragon blocked " .. player.DisplayName .. "'s steal strike!", "good")
	end
end

-- AnalyticsService onboarding funnel steps (strict order, idempotent per player).
Session.ONBOARDING_STEPS = {
	Joined = 1,
	StoleFirstEgg = 2,
	HatchedFirstDragon = 3,
	BoughtFirstUpgrade = 4,
	OpenedShop = 5,
}

function Session.logOnboarding(player: Player, stepName: string): boolean
	local stepNumber = Session.ONBOARDING_STEPS[stepName]
	if not stepNumber then return false end
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	if type(profile.onboarding) ~= "table" then profile.onboarding = {} end
	if profile.onboarding[stepName] == true then return false end
	profile.onboarding[stepName] = true
	Profiles.markDirty(player.UserId)
	local ok, err = pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, stepNumber, stepName)
	end)
	if not ok then
		warn("[Analytics] onboarding step failed: " .. tostring(stepName) .. " " .. tostring(err))
	end
	print(string.format("[Analytics] %s onboarding step %d: %s", player.Name, stepNumber, stepName))
	if stepName == "StoleFirstEgg" or stepName == "HatchedFirstDragon" then
		Retention.sync(player)
	end
	return true
end

-- Attach or update the overhead Rebirth rank title (stacked cleanly with DK_VipTag).
function Session.syncRankTag(player: Player)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then return end
	local existing = head:FindFirstChild("DK_RankTag")
	local profile = Runtime.profile(player.UserId)
	local rebirths = profile and math.max(0, math.floor(tonumber(profile.rebirths) or 0)) or 0
	local rank = Retention.rebirthRank(rebirths)
	if not rank then
		if existing then existing:Destroy() end
		return
	end
	local isVip = Products.isVip(player)
	local offset = Vector3.new(0, isVip and 4.1 or 2.8, 0)
	local accent = Color3.fromHex(rank.colorHex)
	local text = string.format("✦ %s [R%d]", rank.title, rebirths)
	if existing and existing:IsA("BillboardGui") then
		existing.StudsOffset = offset
		local lbl = existing:FindFirstChild("RankLabel", true)
		if lbl and lbl:IsA("TextLabel") then
			lbl.Text = text
			lbl.TextColor3 = accent
		end
		local stroke = existing:FindFirstChild("RankStroke", true)
		if stroke and stroke:IsA("UIStroke") then
			stroke.Color = accent
		end
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "DK_RankTag"
	bb.Size = UDim2.fromOffset(172, 26)
	bb.StudsOffset = offset
	bb.AlwaysOnTop = false
	bb.MaxDistance = 85
	bb.Adornee = head
	local pill = Instance.new("Frame")
	pill.Size = UDim2.fromScale(1, 1)
	pill.BackgroundColor3 = Color3.fromRGB(22, 16, 36)
	pill.BackgroundTransparency = 0.14
	pill.Parent = bb
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 13)
	c.Parent = pill
	local st = Instance.new("UIStroke")
	st.Name = "RankStroke"
	st.Color = accent
	st.Thickness = 2
	st.Parent = pill
	local lbl = Instance.new("TextLabel")
	lbl.Name = "RankLabel"
	lbl.Size = UDim2.new(1, -12, 1, 0)
	lbl.Position = UDim2.fromOffset(6, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = text
	lbl.TextColor3 = accent
	lbl.TextScaled = true
	lbl.Parent = pill
	bb.Parent = head
end

-- Attach or remove the overhead VIP tag on a player's character head.
function Session.syncVipTag(player: Player)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then return end
	local existing = head:FindFirstChild("DK_VipTag")
	if not Products.isVip(player) then
		if existing then existing:Destroy() end
		Session.syncRankTag(player)
		return
	end
	if not existing then
		local bb = Instance.new("BillboardGui")
		bb.Name = "DK_VipTag"
		bb.Size = UDim2.fromOffset(92, 26)
		bb.StudsOffset = Vector3.new(0, 2.8, 0)
		bb.AlwaysOnTop = false
		bb.MaxDistance = 80
		bb.Adornee = head
		local pill = Instance.new("Frame")
		pill.Size = UDim2.fromScale(1, 1)
		pill.BackgroundColor3 = Color3.fromRGB(24, 18, 36)
		pill.BackgroundTransparency = 0.12
		pill.Parent = bb
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 13)
		c.Parent = pill
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(245, 196, 81)
		st.Thickness = 2
		st.Parent = pill
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBlack
		lbl.Text = "★ VIP"
		lbl.TextColor3 = Color3.fromRGB(255, 224, 112)
		lbl.TextScaled = true
		lbl.Parent = pill
		bb.Parent = head
	end
	Session.syncRankTag(player)
end

function Session.syncGamepasses(player: Player)
	local access, paid = Products.refreshPasses(player)
	player:SetAttribute("VIP", access.vip)
	player:SetAttribute("AutoCollect", access.autoCollect)
	player:SetAttribute("ExtraSlots", access.extraSlots)
	Session.syncVipTag(player)
	local profile = Runtime.profile(player.UserId)
	if profile and profile.kingdom then
		local plot = Kingdoms.plots[profile.kingdom.plotId]
		if plot and plot.ownerUserId == player.UserId then
			Kingdoms.rebuild(plot.id)
		end
	end
	Net.send(player, Net.EV.GAMEPASSES, { access = access, paid = paid })
end

local function sendMonetization(player: Player, profile: any)
	Net.send(player, Net.EV.MONETIZATION, {
		starterPackClaimed = profile.starterPackClaimed == true,
		starterPackRemaining = Products.starterPackRemaining(profile),
		instantHatchTokens = math.max(0, math.floor(tonumber(profile.instantHatchTokens) or 0)),
		speedBoostUntil = tonumber(profile.speedBoostUntil) or 0,
		speedBoostRemaining = math.max(0, (tonumber(profile.speedBoostUntil) or 0) - os.time()),
	})
end

local HEAVY_REQUESTS: { [string]: boolean } = {
	[Net.REQ.RENAME_KINGDOM] = true,
	[Net.REQ.DISPLAY_DRAGON] = true,
	[Net.REQ.DISPLAY_TOGGLE] = true,
	[Net.REQ.PLACE_EGG] = true,
}

local function handleHatch(player: Player, uid: string)
	local profile = Runtime.profile(player.UserId)
	if not profile then return end
	local egg = nil
	for _, e in profile.eggs do
		if e.uid == uid then egg = e end
	end
	if egg and egg.incubating then
		Inventory.finishHatch(player, uid)
	else
		Inventory.startHatch(player, uid)
	end
end

local function handlePlace(player: Player)
	if World.carried[player.UserId] then
		World.placeEgg(player)
	else
		Inventory.placeFromInventory(player, nil)
	end
end

local function setCharacter(player: Player, char: Model)
	-- A fresh character means a respawn: any egg in hand is lost, otherwise a
	-- reset would teleport the carrier into the hub and secure the egg for free.
	World.dropEgg(player, "respawn")
	local profile = Runtime.profile(player.UserId)
	local humanoid = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid then
		humanoid.WalkSpeed = profile and Runtime.speed(profile) or Config.WALK_SPEED
		humanoid.JumpPower = Config.JUMP_POWER
		humanoid.UseJumpPower = true
		humanoid.MaxHealth = 100
		humanoid.Health = 100
	end
	local root = char:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if root then
		local kingdomSpawn = Kingdoms.spawnCFrameFor(player)
		if kingdomSpawn then
			root.CFrame = kingdomSpawn
		else
			local spawnPos = Config.SPAWN + Vector3.new(math.random(-4, 4), 4, math.random(-4, 4))
			-- Orient the player cleanly facing north toward the Wilderness Gate loop.
			root.CFrame = CFrame.lookAt(spawnPos, Vector3.new(0, spawnPos.Y, 20))
		end
	end
	Session.syncVipTag(player)
end

local function route(player: Player, kind: string, data: any)
	local userId = player.UserId
	local profile = Runtime.profile(userId)
	if not profile then return end
	-- Requests may arrive with no payload or a non-table payload; normalise so
	-- the per-kind field reads below never index nil.
	if type(data) ~= "table" then data = {} end
	if kind == Net.REQ.STEAL then
		World.steal(player, data and data.nestId or "")
	elseif kind == Net.REQ.PLACE_EGG then
		if World.carried[userId] then
			World.placeEgg(player)
		else
			Inventory.placeFromInventory(player, type(data.uid) == "string" and data.uid or nil)
		end
	elseif kind == Net.REQ.HATCH then
		local uid = data and data.uid
		if type(uid) ~= "string" then return end
		handleHatch(player, uid)
	elseif kind == Net.REQ.HATCH_SPEED then
		Inventory.speedUp(player, data.uid)
	elseif kind == Net.REQ.WARM_EGG then
		if type(data.uid) == "string" then
			Inventory.warmEgg(player, data.uid)
		end
	elseif kind == Net.REQ.SELL_EGG then
		Inventory.sellEgg(player, data.uid)
	elseif kind == Net.REQ.SELL_DRAGON then
		Inventory.sellDragon(player, data.uid)
	elseif kind == Net.REQ.EQUIP_TEAM then
		Inventory.equipTeam(player, data.uids or {})
	elseif kind == Net.REQ.DISPLAY_DRAGON or kind == Net.REQ.DISPLAY_TOGGLE then
		Inventory.displayDragon(player, data.uid)
	elseif kind == Net.REQ.TRAIN_START then
		Kingdoms.toggleTraining(player)
	elseif kind == Net.REQ.TRAIN_STOP then
		Kingdoms.pauseTraining(player)
	elseif kind == Net.REQ.BUY_TREADMILL then
		Kingdoms.buyTreadmill(player)
	elseif kind == Net.REQ.CLAIM_KINGDOM then
		Kingdoms.claim(player, data and data.plotId or 1)
	elseif kind == Net.REQ.UPGRADE_KINGDOM then
		Kingdoms.upgrade(player)
	elseif kind == Net.REQ.ENTER_ARENA then
		-- Teleporting into the Colosseum must not smuggle a wilderness egg.
		if World.carried[userId] then World.dropEgg(player, "left") end
		Session.dismount(player, true)
		Arena.modesign(player)
	elseif kind == Net.REQ.ENTER_EGG_DUEL then
		if World.carried[userId] then World.dropEgg(player, "left") end
		Session.dismount(player, true)
		Arena.enterEggDuel(player)
	elseif kind == Net.REQ.TOGGLE_MOUNT then
		Session.toggleMount(player)
	elseif kind == Net.REQ.DRAGON_STRIKE then
		Session.dragonStrike(player)
	elseif kind == Net.REQ.LEAVE_ARENA then
		if World.carried[userId] then World.dropEgg(player, "left") end
		Arena.leave(player)
	elseif kind == Net.REQ.BATTLE_ABILITY then
		Arena.ability(player, data.powerId)
	elseif kind == Net.REQ.CONQUEST_CHALLENGE then
		Arena.challenge(player, data.userId)
	elseif kind == Net.REQ.CONQUEST_RESPOND then
		Arena.respond(player, data.id, data.accept == true)
	elseif kind == Net.REQ.POWER_USE then
		World.usePower(player, data.powerId)
	elseif kind == Net.REQ.ENTER_DIVINE then
		if World.carried[userId] then World.dropEgg(player, "left") end
		Divine.enter(player)
	elseif kind == Net.REQ.RETURN_HUB then
		-- Returning to the hub is a teleport; while carrying an egg it would
		-- let the carrier skip the run home to their kingdom pen.
		if World.carried[userId] or Arena.playerBattle[userId] then
			Runtime.toast(player, "Carry your egg home on foot first!", "bad")
		else
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local kingdomSpawn = Kingdoms.spawnCFrameFor(player)
				if kingdomSpawn then
					root.CFrame = kingdomSpawn
				else
					local spawnPos = Config.SPAWN + Vector3.new(0, 4, 0)
					root.CFrame = CFrame.lookAt(spawnPos, Vector3.new(0, spawnPos.Y, 20))
				end
			end
		end
	elseif kind == Net.REQ.SHOP_BUY then
		Session.shopBuy(player, data.itemId)
	elseif kind == Net.REQ.RENAME_KINGDOM then
		if profile.kingdom and type(data.name) == "string" and #data.name > 0 and #data.name <= 24 then
			profile.kingdom.name = data.name
			Profiles.markDirty(userId)
			local plot = Kingdoms.plots[profile.kingdom.plotId]
			if plot and plot.ownerUserId == userId then
				plot.name = data.name
				Kingdoms.rebuild(plot.id)
				Kingdoms.broadcastPlot(plot.id)
			end
			Net.send(player, Net.EV.KINGDOM, { kingdom = profile.kingdom, tier = profile.kingdom.tier })
		end
	elseif kind == Net.REQ.SPRINT then
		-- SPD-scaled Dash burst (1.5s duration, 6.0s cooldown); blocked while training on the treadmill.
		local trigger = data and (data.dash == true or data.on == true)
		if not trigger or Kingdoms.isTraining(player) then return end
		local now = os.clock()
		local readyAt = Session.dashReadyAt[userId] or 0
		if now < readyAt then return end
		local dur = Config.DASH_DURATION or 1.5
		local cd = Config.DASH_COOLDOWN or 6.0
		Session.dashEndAt[userId] = now + dur
		Session.dashReadyAt[userId] = now + cd
		player:SetAttribute("DashActive", true)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			local stack = World.carried[userId]
			local mult = stack and stack[1] and stack[1].carryMultiplier or 1
			local base = Runtime.speed(profile) * mult
			local boostMult = Products.speedBoostActive(profile) and (Config.STARTER_PACK_SPEED_MULTIPLIER or 2) or 1
			local spdBonus = 8 + math.min(20, (profile.speedLevel or 0) * 0.35)
			local dashSpeed = (base + spdBonus * mult) * boostMult
			if Session.slowMode[userId] then
				dashSpeed = math.min(dashSpeed, Config.WALK_SPEED)
			end
			hum.WalkSpeed = dashSpeed
		end
	elseif kind == Net.REQ.SLOW_MODE then
		Session.slowMode[player.UserId] = data and data.on == true
	elseif kind == Net.REQ.DROP_CARRIED then
		World.dropEgg(player, "manual")
	elseif kind == Net.REQ.PLACE_TRAP then
		World.placeTrap(player)
	elseif kind == Net.REQ.USE_INSTANT_HATCH_TOKEN then
		Inventory.useInstantHatchToken(player, type(data.uid) == "string" and data.uid or nil)
	elseif kind == Net.REQ.SHOP_OPENED then
		Session.logOnboarding(player, "OpenedShop")
	elseif kind == Net.REQ.CHECK_GAMEPASSES then
		Session.syncGamepasses(player)
	elseif kind == Net.REQ.CLAIM_PLAYTIME then
		Retention.claimPlaytime(player, type(data.rewardId) == "string" and data.rewardId or "")
	elseif kind == Net.REQ.CLAIM_STREAK then
		Retention.claimStreak(player)
	elseif kind == Net.REQ.REBIRTH then
		Retention.performRebirth(player)
	elseif kind == Net.REQ.SYNC_RETENTION then
		Retention.sync(player)
	elseif kind == Net.REQ.TELEPORT_REGION then
		local regionId = math.floor(tonumber(data and data.regionId) or 0)
		if regionId < 1 or regionId > Config.REGION_COUNT then return end
		if not profile then return end
		local highest = math.max(1, tonumber(profile.highestRegion) or 1)
		if regionId > highest then
			Runtime.toast(player, "Reach Region " .. tostring(regionId) .. " on foot first to unlock fast-travel!", "bad")
			return
		end
		if World.carriedCount(player.UserId) > 0 then
			Runtime.toast(player, "Bank or drop carried eggs before teleporting!", "bad")
			return
		end
		if Divine.isInRealm(player) then
			Divine.onCharacterRemoving(player)
		end
		local reg = Regions.get(regionId)
		if not reg then return end
		World.ensureRegion(regionId)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local safeZ = reg.safeZ
			local safeX = Regions.pathCenter(regionId, safeZ)
			local safeY = Regions.heightAt(regionId, safeX, safeZ) + 5
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = CFrame.new(safeX, safeY, safeZ)
			Runtime.toast(player, "Teleported to Region " .. tostring(regionId) .. " · " .. reg.name, "good")
		end
	end
end

function Session.shopBuy(player: Player, itemId: string)
	local profile = Runtime.profile(player.UserId)
	local Upgrades = require(Shared.Upgrades)
	local item = Upgrades.ShopById[itemId]
	if not profile or not item then return end
	-- Kingdom decorations need a plot to be placed on.
	if item.category == "Kingdom" and not profile.kingdom then
		Runtime.toast(player, "Claim a kingdom first.", "bad")
		return
	end
	if itemId == "egg_basket" then
		if #profile.eggs >= Config.EGG_MAX_INVENTORY + 4 then
			Runtime.toast(player, "Egg storage is already at its limit.", "bad")
			return
		end
		if Runtime.spend(player.UserId, item.cost) then
			Runtime.toast(player, "Woven basket purchased (+4 egg slots).", "good")
		end
		return
	end
	if profile.kingdom and profile.kingdom.purchased[itemId] then
		Runtime.toast(player, "Already owned.", "bad")
		return
	end
	if not Runtime.spend(player.UserId, item.cost) then
		Runtime.toast(player, "Not enough gold.", "bad")
		return
	end
	if profile.kingdom then
		profile.kingdom.purchased[itemId] = true
		Kingdoms.rebuild(profile.kingdom.plotId)
	end
	if itemId == "trail_rations" then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then hum.WalkSpeed += 2 end
	end
	Runtime.toast(player, item.name .. " purchased!", "good")
end

-- Optional Robux developer-product receipt handler. Grants only through
-- Products.applyReceipt (validated product id, idempotent PurchaseId) and
-- returns the status so Studio audits can exercise every path without live
-- products; ProcessReceipt maps "granted"/"duplicate" to PurchaseGranted.
function Session.applyProductReceipt(player: Player, productId: number, purchaseId: string, opts: any?): string
	local profile = Runtime.profile(player.UserId)
	if not profile then return "no_profile" end
	local mergedOpts = {
		now = opts and opts.now or os.time(),
		buyerName = player.DisplayName,
		targetEggUid = opts and opts.targetEggUid or nil,
		extraTeamSlots = Products.extraDragonSlots(player),
	}
	local result = Products.applyReceipt(profile, productId, purchaseId, mergedOpts)
	if result.status == "granted" then
		Profiles.markDirty(player.UserId)
		Profiles.save(player.UserId)
		local key = result.productKey or "treadmill"
		if key == "treadmill" then
			if profile.kingdom then
				local plot = Kingdoms.plots[profile.kingdom.plotId]
				if plot and plot.ownerUserId == player.UserId then
					plot.treadmillTier = profile.kingdom.treadmillTier
					Kingdoms.rebuild(plot.id)
				end
				Net.send(player, Net.EV.KINGDOM, { kingdom = profile.kingdom, tier = profile.kingdom.tier or 1 })
			end
			Runtime.toast(player, "Treadmill upgraded: " .. tostring(result.name) .. "!", "good")
			Session.logOnboarding(player, "BoughtFirstUpgrade")
		elseif key == "starterPack" then
			Inventory.send(profile)
			sendMonetization(player, profile)
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if hum and not Kingdoms.isTraining(player) then
				hum.WalkSpeed = Runtime.speed(profile)
			end
			if result.dragon then
				Runtime.toast(player, "Starter Pack claimed! " .. result.dragon.name .. " + 2x Speed (15m) + 1 Instant Hatch token!", "good")
			else
				Runtime.toast(player, "Starter Pack claimed!", "good")
			end
		elseif key == "instantHatch" then
			if result.eggUid then
				local hatched = Inventory.instantFinishHatch(player, result.eggUid)
				if hatched then
					Runtime.toast(player, "Instant Hatch complete!", "good")
				else
					Runtime.toast(player, "Your egg is ready to hatch in your pen!", "good")
				end
			end
		elseif key == "serverLuckBoost" then
			Products.activateServerLuck(player.DisplayName, mergedOpts.now)
			local payload = Products.serverLuckPayload(mergedOpts.now)
			Net.broadcast(Net.EV.SERVER_LUCK, payload)
			Net.broadcast(Net.EV.TOAST, {
				text = player.DisplayName .. " activated 2x Rare & Mythical Egg Luck for 15 minutes!",
				kind = "good",
			})
		end
	end
	return result.status
end

function Session.start()
	Kingdoms.hatchHook = handleHatch
	Kingdoms.penHook = handlePlace
	Kingdoms.warmHook = function(player: Player, uid: string)
		Inventory.warmEgg(player, uid)
	end
	World.onSteal = function(player: Player)
		Session.logOnboarding(player, "StoleFirstEgg")
	end
	Inventory.onHatch = function(player: Player)
		Session.logOnboarding(player, "HatchedFirstDragon")
	end
	Kingdoms.onUpgrade = function(player: Player)
		Session.logOnboarding(player, "BoughtFirstUpgrade")
	end
	Runtime.speedMultiplierHook = Retention.walkspeedMultiplier
	Retention.onRebirth = function(player: Player)
		local profile = Runtime.profile(player.UserId)
		if profile and profile.kingdom then
			local plot = Kingdoms.plots[profile.kingdom.plotId]
			if plot and plot.ownerUserId == player.UserId then
				plot.treadmillTier = profile.kingdom.treadmillTier or 1
				Kingdoms.rebuild(plot.id)
			end
			Net.send(player, Net.EV.KINGDOM, { kingdom = profile.kingdom, tier = profile.kingdom.tier or 1 })
		end
		Session.syncRankTag(player)
	end
	Retention.onGrantDragon = function(player: Player)
		local profile = Runtime.profile(player.UserId)
		if profile then
			Inventory.send(profile)
		end
	end
	MarketplaceService.ProcessReceipt = function(receipt)
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		if not player then return Enum.ProductPurchaseDecision.NotProcessedYet end
		local ok, status = pcall(Session.applyProductReceipt, player, receipt.ProductId, receipt.PurchaseId)
		if ok and (status == "granted" or status == "duplicate") then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		if not ok then warn("[Products] receipt failed: " .. tostring(status)) end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- Treat PromptGamePassPurchaseFinished strictly as a cue to re-verify on the server.
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, _passId, _purchased)
		if player and player.Parent ~= nil then
			task.spawn(Session.syncGamepasses, player)
		end
	end)
	local function onPlayerReady(player: Player, profile: any)
		Retention.initPlayer(player)
		Net.send(player, Net.EV.SNAPSHOT, {
			profile = Profiles.summary(profile),
			inventory = Inventory.summary(profile),
			powers = Powers.unlockedFor(profile.dragons),
			hub = { spawn = Util.vecToArray(Config.SPAWN) },
		})
		sendMonetization(player, profile)
		Net.send(player, Net.EV.SERVER_LUCK, Products.serverLuckPayload())
		Events.syncPlayer(player)
		Session.logOnboarding(player, "Joined")
		Retention.sync(player)
		task.spawn(Session.syncGamepasses, player)
		task.spawn(Retention.refreshFriends)
	end
	Players.PlayerAdded:Connect(function(player)
		local profile = Profiles.load(player)
		if player.Parent == nil then return end
		Kingdoms.restore(player)
		Kingdoms.autoClaim(player)
		if player.Character then
			task.defer(setCharacter, player, player.Character)
		end
		player.CharacterAdded:Connect(function(char) setCharacter(player, char) end)
		player.CharacterRemoving:Connect(function()
			Session.dismount(player, true)
			World.dropEgg(player, "respawn")
			Divine.onCharacterRemoving(player)
		end)
		onPlayerReady(player, profile)
		Runtime.toast(player, "Your Kingdom is ready! Run north to steal your first dragon egg.", "info")
	end)
	for _, player in Players:GetPlayers() do
		-- Players already in the session when the server script starts.
		if not Profiles.get(player) then
			local profile = Profiles.load(player)
			if player.Parent == nil then continue end
			player.CharacterAdded:Connect(function(char) setCharacter(player, char) end)
			player.CharacterRemoving:Connect(function()
				World.dropEgg(player, "respawn")
				Divine.onCharacterRemoving(player)
			end)
			Kingdoms.restore(player)
			Kingdoms.autoClaim(player)
			if player.Character then setCharacter(player, player.Character) end
			onPlayerReady(player, profile)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		World.dropEgg(player, "left")
		Kingdoms.stopTraining(player)
		Session.lastRequest[player.UserId] = nil
		Session.heavyAt[player.UserId] = nil
		Session.sprint[player.UserId] = nil
		Session.dashEndAt[player.UserId] = nil
		Session.dashReadyAt[player.UserId] = nil
		Session.stamina[player.UserId] = nil
		Session.dismount(player, true)
		Session.strikeReadyAt[player.UserId] = nil
		Session.slowMode[player.UserId] = nil
		Products.releasePlayer(player.UserId)
		Retention.releasePlayer(player.UserId)
		World.releasePlayer(player.UserId)
		Arena.releasePlayer(player.UserId)
		Divine.releasePlayer(player.UserId)
		Profiles.release(player)
		task.defer(Retention.refreshFriends)
	end)
	task.spawn(function()
		while true do
			task.wait(0.1)
			local ok, err = pcall(function()
				for _, player in Players:GetPlayers() do
					local profile = Runtime.profile(player.UserId)
					local char = player.Character
					local humanoid = char and char:FindFirstChildOfClass("Humanoid")
					if profile and humanoid then
						local stack = World.carried[player.UserId]
						local mult = stack and stack[1] and stack[1].carryMultiplier or 1
						local base = Runtime.speed(profile) * mult
						local nowT = os.clock()
						local dashing = (Session.dashEndAt[player.UserId] or 0) > nowT and not Kingdoms.isTraining(player)
						if not dashing and player:GetAttribute("DashActive") == true then
							player:SetAttribute("DashActive", false)
						end
						local boostMult = Products.speedBoostActive(profile) and (Config.STARTER_PACK_SPEED_MULTIPLIER or 2) or 1
						local spdBonus = 8 + math.min(20, (profile.speedLevel or 0) * 0.35)
						local speed = dashing and ((base + spdBonus * mult) * boostMult) or base
						if Session.slowMode[player.UserId] then
							speed = math.min(speed, Config.WALK_SPEED)
						end
						local jumpPower = Config.JUMP_POWER
						local mount = Session.mounted[player.UserId]
						if mount then
							speed += mount.speedBonus
							jumpPower += mount.jumpBonus
						end
						if Divine.isInRealm(player) then
							local speedDelta, climbJump = Divine.climbModifiers(player, profile)
							speed = math.max(12, speed + speedDelta)
							jumpPower = climbJump
						end
						if Kingdoms.isTraining(player) then
							-- Held on the treadmill belt: no walking, but jumping
							-- keeps air control so the runner can hop off.
							local state = humanoid:GetState()
							local airborne = state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall
							humanoid.WalkSpeed = airborne and base or 0
						else
							humanoid.WalkSpeed = speed
						end
						if humanoid.JumpPower ~= jumpPower then
							humanoid.UseJumpPower = true
							humanoid.JumpPower = jumpPower
						end
					end
				end
			end)
			if not ok then warn("[Speed] " .. tostring(err)) end
		end
	end)
	RunService.Heartbeat:Connect(function()
		for uid, mount in pairs(Session.mounted) do
			local plr = Players:GetPlayerByUserId(uid)
			local char = plr and plr.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not plr or not hrp or not mount.root or not mount.root.Parent then
				if mount.root and mount.root.Parent then mount.root:Destroy() end
				Session.mounted[uid] = nil
			else
				mount.root.CFrame = hrp.CFrame * CFrame.new(0, -4.8, 0.35)
			end
		end
	end)
	local event = Net.event()
	event.OnServerEvent:Connect(function(player, kind, payload)
		if kind ~= Net.REQUEST or type(payload) ~= "table" then return end
		local t = os.clock()
		local last = Session.lastRequest[player.UserId] or 0
		if t - last < 0.06 then return end
		Session.lastRequest[player.UserId] = t
		local requestKind = tostring(payload.kind)
		-- Rebuild-heavy requests are throttled harder: each one destroys and
		-- rebuilds an entire kingdom model.
		if HEAVY_REQUESTS[requestKind] then
			local heavy = Session.heavyAt[player.UserId] or 0
			if t - heavy < 0.5 then return end
			Session.heavyAt[player.UserId] = t
		end
		local ok, err = pcall(route, player, requestKind, payload.data)
		if not ok then warn("[Request] " .. requestKind .. ": " .. tostring(err)) end
	end)
end

-- Hub stall hook: called by Hub when a stall prompt is triggered.
function Session.hubInteract(player: Player, title: string)
	if title == "COLOSSEUM" then
		Arena.modesign(player)
	elseif title == "EGG MARKET" then
		Net.send(player, Net.EV.HINT, { panel = "eggs" })
	elseif title == "SUPPLY POST" then
		Session.logOnboarding(player, "OpenedShop")
		Net.send(player, Net.EV.HINT, { panel = "shop" })
	elseif title == "DRAGON EXCHANGE" then
		Net.send(player, Net.EV.HINT, { panel = "dragons" })
	elseif title == "TROPHY HALL" then
		Net.send(player, Net.EV.HINT, { panel = "trophies" })
	elseif title == "EGG_PEN" then
		handlePlace(player)
	end
end

return Session
