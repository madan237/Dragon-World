--!strict
-- Session orchestration: join/leave, character tuning, request routing with
-- rate limits, hub stall interactions and respawn checkpoints.

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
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

local Session = {}

Session.lastRequest = {} :: { [number]: number }
Session.hubHook = nil
Session.sprint = {} :: { [number]: boolean }
Session.stamina = {} :: { [number]: number }
-- Per-player timestamp for requests that rebuild a whole kingdom model.
Session.heavyAt = {} :: { [number]: number }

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
		root.CFrame = CFrame.new(Config.SPAWN + Vector3.new(math.random(-6, 6), 4, math.random(-6, 6)))
	end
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
		Arena.modesign(player)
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
			if root then root.CFrame = CFrame.new(Config.SPAWN + Vector3.new(0, 4, 0)) end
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
		Session.sprint[player.UserId] = data and data.on == true
	elseif kind == Net.REQ.DROP_CARRIED then
		World.dropEgg(player, "manual")
	elseif kind == Net.REQ.PLACE_TRAP then
		World.placeTrap(player)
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

-- Optional Robux direct treadmill speed-up receipt. Grants only through
-- Products.applyReceipt (validated product id, idempotent PurchaseId) and
-- returns the status so Studio audits can exercise the path without a live
-- product; ProcessReceipt maps "granted"/"duplicate" to PurchaseGranted.
function Session.applyProductReceipt(player: Player, productId: number, purchaseId: string): string
	local profile = Runtime.profile(player.UserId)
	if not profile then return "no_profile" end
	local result = Products.applyReceipt(profile, productId, purchaseId)
	if result.status == "granted" then
		Profiles.markDirty(player.UserId)
		Profiles.save(player.UserId)
		if profile.kingdom then
			local plot = Kingdoms.plots[profile.kingdom.plotId]
			if plot and plot.ownerUserId == player.UserId then
				plot.treadmillTier = profile.kingdom.treadmillTier
				Kingdoms.rebuild(plot.id)
			end
			Net.send(player, Net.EV.KINGDOM, { kingdom = profile.kingdom, tier = profile.kingdom.tier or 1 })
		end
		Runtime.toast(player, "Treadmill upgraded: " .. tostring(result.name) .. "!", "good")
	end
	return result.status
end

function Session.start()
	Kingdoms.hatchHook = handleHatch
	Kingdoms.penHook = handlePlace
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
	Players.PlayerAdded:Connect(function(player)
		local profile = Profiles.load(player)
		if player.Parent == nil then return end
		if player.Character then
			task.defer(setCharacter, player, player.Character)
		end
		player.CharacterAdded:Connect(function(char) setCharacter(player, char) end)
		player.CharacterRemoving:Connect(function() World.dropEgg(player, "respawn") end)
		Kingdoms.restore(player)
		Net.send(player, Net.EV.SNAPSHOT, {
			profile = Profiles.summary(profile),
			inventory = Inventory.summary(profile),
			powers = Powers.unlockedFor(profile.dragons),
			hub = { spawn = Util.vecToArray(Config.SPAWN) },
		})
		Runtime.toast(player, "Steal eggs. Raise dragons. Build your kingdom.", "info")
	end)
	for _, player in Players:GetPlayers() do
		-- Players already in the session when the server script starts.
		if not Profiles.get(player) then
			local profile = Profiles.load(player)
			if player.Parent == nil then continue end
			player.CharacterAdded:Connect(function(char) setCharacter(player, char) end)
			player.CharacterRemoving:Connect(function() World.dropEgg(player, "respawn") end)
			Kingdoms.restore(player)
			if player.Character then setCharacter(player, player.Character) end
			Net.send(player, Net.EV.SNAPSHOT, {
				profile = Profiles.summary(profile),
				inventory = Inventory.summary(profile),
				powers = Powers.unlockedFor(profile.dragons),
				hub = { spawn = Util.vecToArray(Config.SPAWN) },
			})
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		World.dropEgg(player, "left")
		Kingdoms.stopTraining(player)
		Session.lastRequest[player.UserId] = nil
		Session.heavyAt[player.UserId] = nil
		Session.sprint[player.UserId] = nil
		Session.stamina[player.UserId] = nil
		World.releasePlayer(player.UserId)
		Arena.releasePlayer(player.UserId)
		Profiles.release(player)
	end)
	task.spawn(function()
		while true do
			local dt = task.wait(0.1)
			local ok, err = pcall(function()
				for _, player in Players:GetPlayers() do
					local profile = Runtime.profile(player.UserId)
					local char = player.Character
					local humanoid = char and char:FindFirstChildOfClass("Humanoid")
					if profile and humanoid then
						local stack = World.carried[player.UserId]
						local mult = stack and stack[1] and stack[1].carryMultiplier or 1
						local base = Runtime.speed(profile) * mult
						local stamina = Session.stamina[player.UserId] or Config.STAMINA_MAX
						local sprinting = Session.sprint[player.UserId] == true and stamina > 1
						if sprinting then
							stamina = math.max(0, stamina - Config.SPRINT_STAMINA_DRAIN * dt)
						else
							stamina = math.min(Config.STAMINA_MAX, stamina + Config.SPRINT_STAMINA_REGEN * dt)
						end
						Session.stamina[player.UserId] = stamina
						local speed = sprinting and math.max(base, Config.SPRINT_SPEED * mult) or base
						if Kingdoms.isTraining(player) then
							-- Held on the treadmill belt: no walking, but jumping
							-- keeps air control so the runner can hop off.
							local state = humanoid:GetState()
							local airborne = state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall
							humanoid.WalkSpeed = airborne and base or 0
						else
							humanoid.WalkSpeed = speed
						end
					end
				end
			end)
			if not ok then warn("[Speed] " .. tostring(err)) end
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
