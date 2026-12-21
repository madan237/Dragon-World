--!strict
-- Automated acceptance harness used during development verification. It only
-- runs when Workspace has the DKAutoTest attribute set, so it is inert in a
-- normal session. Each stage prints [ACCEPT] lines to the Studio output.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Profiles = require(script.Parent.Data.Profiles)
local World = require(script.Parent.Game.World)
local Kingdoms = require(script.Parent.Game.Kingdoms)
local Inventory = require(script.Parent.Game.Inventory)
local Divine = require(script.Parent.Game.Divine)
local Arena = require(script.Parent.Game.Arena)
local Products = require(script.Parent.Game.Products)
local Session = require(script.Parent.Game.Session)
local AtmosphereService = require(script.Parent.World.Atmosphere)
local Events = require(script.Parent.Game.Events)
local Retention = require(script.Parent.Game.Retention)
local Runtime = require(script.Parent.Game.Runtime)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Eggs = require(game:GetService("ReplicatedStorage").Shared.Eggs)
local Species = require(game:GetService("ReplicatedStorage").Shared.Species)
local Families = require(game:GetService("ReplicatedStorage").Shared.Families)
local Util = require(game:GetService("ReplicatedStorage").Shared.Util)

local Acceptance = {}

local function log(stage: string, ok: boolean, detail: string)
	print(string.format("[ACCEPT] %-22s %s  %s", stage, ok and "PASS" or "FAIL", detail))
end

function Acceptance.run()
	if Workspace:GetAttribute("DKAutoTest") ~= true then return end
	local player = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
	local char = player.Character or player.CharacterAdded:Wait()
	local root = char:WaitForChild("HumanoidRootPart", 10) :: BasePart
	local profile = Profiles.get(player) or Profiles.load(player)
	profile.coins = 60000
	task.wait(4)

	-- Auto-claimed Kingdom on join
	local autoClaimedPlot = profile.kingdom and Kingdoms.plots[profile.kingdom.plotId]
	log("auto-claim-on-join", autoClaimedPlot ~= nil and autoClaimedPlot.ownerUserId == player.UserId,
		"plot=" .. tostring(profile.kingdom and profile.kingdom.plotId) .. " name=" .. tostring(profile.kingdom and profile.kingdom.name))

	local nest = nil
	for _ = 1, 40 do
		nest = World.nests["n1_1"]
		if nest then break end
		task.wait(0.5)
	end
	if not nest then
		log("nest-exists", false, "nest never appeared")
		return
	end
	log("nest-exists", true, nest.id .. " family=" .. nest.familyId)

	-- Egg scale & sleeping guardian idle state
	local shell = nest.egg and nest.egg.model and nest.egg.model:FindFirstChild("Shell") :: BasePart?
	local maxDim = shell and math.max(shell.Size.X, shell.Size.Y, shell.Size.Z) or 99
	log("egg-scale", shell ~= nil and maxDim <= 4.5, string.format("maxDim=%.2f", maxDim))
	local guardState = nest.guardian and nest.guardian.model and nest.guardian.model:GetAttribute("GuardianState")
	log("guardian-sleep-idle", guardState == "sleep" or guardState == "patrol", "state=" .. tostring(guardState))

	-- Steal
	root.CFrame = CFrame.new(nest.position + Vector3.new(0, 5, 10))
	task.wait(0.3)
	local stole = World.steal(player, "n1_1")
	log("steal", stole and World.carried[player.UserId] ~= nil, "guardian=" .. nest.guardian.state)
	log("guardian-wakes", nest.guardian.state == "wake", "state=" .. nest.guardian.state)

	-- Guardian takes flight
	task.wait(1.7)
	local pursuing = nest.guardian.state == "pursue" or profile.stats.catches > 0
	log("guardian-pursues", pursuing, "state=" .. nest.guardian.state)

	-- Capture physically drops the egg
	root.CFrame = CFrame.new(nest.guardian.root.Position + Vector3.new(0, 5, 4))
	task.wait(2.0)
	log("capture-drops-egg", World.carried[player.UserId] == nil, "catches=" .. tostring(profile.stats.catches) .. " guardian=" .. nest.guardian.state)

	-- Pick up the dropped egg; pursuit transfers to the new carrier
	local eggId = nil
	for uid, egg in World.eggById do
		if egg.grounded and not egg.secured then eggId = uid end
	end
	if eggId then
		root.CFrame = CFrame.new(World.eggById[eggId].model:GetPivot().Position + Vector3.new(0, 5, 4))
		task.wait(0.3)
		local picked = World.pickupEgg(player, eggId)
		log("pickup-dropped", picked and World.carried[player.UserId] ~= nil, "guardianTarget=" .. tostring(nest.guardian.target == player.UserId))
		-- Stack a second egg: the pile slows the runner and leaves as a whole.
		nest.egg = nil
		World.restockNest(nest, true)
		nest.guardian.stunUntil = os.clock() + 30
		local stole2 = World.steal(player, "n1_1")
		task.wait(0.3)
		local pile = World.carried[player.UserId]
		log("steal-stack", stole2 and pile ~= nil and #pile == 2, "count=" .. tostring(pile and #pile) .. " mult=" .. tostring(pile and pile[1] and string.format("%.2f", pile[1].carryMultiplier)))

		-- Bear trap: drop one, pin the pursuing guardian on it, let the live
		-- tick snap it shut.
		local countBefore = World.trapCount[player.UserId] or Config.BEAR_TRAP_COUNT
		local placedTrap = World.placeTrap(player)
		local trap = nil
		for _, tr in World.traps do trap = tr end
		local trapped = false
		if trap then
			root.CFrame = CFrame.new(trap.position + Vector3.new(0, 3, 30))
			nest.guardian.target = player.UserId
			nest.guardian.state = "pursue"
			nest.guardian.stunUntil = os.clock() + 1.2
			nest.guardian.root.CFrame = CFrame.new(trap.position + Vector3.new(0, 4, 2))
			task.wait(0.5)
			-- The trap may already have snapped during the pin window; only
			-- release the guardian if it has not.
			if nest.guardian.stunUntil > os.clock() + 3 then
				trapped = true
			else
				nest.guardian.stunUntil = 0
				for _ = 1, 20 do
					if nest.guardian.stunUntil > os.clock() + 3 then trapped = true break end
					task.wait(0.1)
				end
			end
		end
		local countAfter = World.trapCount[player.UserId] or Config.BEAR_TRAP_COUNT
		log("bear-trap", placedTrap and trapped and countAfter == countBefore - 1, "placed=" .. tostring(placedTrap) .. " trapped=" .. tostring(trapped) .. " traps=" .. tostring(countAfter))

		-- Crossing the safe line stops guardian pursuit WITHOUT auto-banking;
		-- the player keeps physically carrying the eggs to their Kingdom pen.
		local eggsBeforePlace = #profile.eggs
		root.CFrame = CFrame.new(0, 22, 30)
		task.wait(1.0)
		local stillCarrying = World.carried[player.UserId] ~= nil and #(World.carried[player.UserId] :: any) == 2
		local safeCleared = stillCarrying and World.carried[player.UserId][1].safeCleared == true
		log("safe-line-keeps-carry", stillCarrying and safeCleared, "carried=" .. tostring(stillCarrying) .. " safeCleared=" .. tostring(safeCleared) .. " guardian=" .. nest.guardian.state)

		-- Stepping into own Kingdom pen auto-deposits all carried eggs.
		local myPlotId = (profile.kingdom and profile.kingdom.plotId) or 1
		local penPos = Kingdoms.penPosition(myPlotId)
		if penPos then
			root.CFrame = CFrame.new(penPos + Vector3.new(0, 3, 0))
			task.wait(1.0)
		end
		local deposited = World.carried[player.UserId] == nil and #profile.eggs == eggsBeforePlace + 2
		log("pen-auto-deposit", deposited, "carried=" .. tostring(World.carried[player.UserId] ~= nil) .. " eggs=" .. #profile.eggs)
	else
		log("pickup-dropped", false, "no grounded egg")
	end

	-- Kingdom ownership (auto-claimed on join, or free claim if none).
	local coinsBeforeClaim = profile.coins
	local plotId = (profile.kingdom and profile.kingdom.plotId) or 1
	local claimed = (profile.kingdom ~= nil) or Kingdoms.claim(player, plotId)
	local plot = Kingdoms.plots[plotId]
	log("kingdom-claim", claimed and plot.ownerUserId == player.UserId and profile.coins == coinsBeforeClaim,
		"tier=" .. tostring(plot.tier) .. " spent=" .. tostring(coinsBeforeClaim - profile.coins) .. " name=" .. tostring(plot.name))

	-- Starter compound: the tier-1 pen holds 4 eggs (5 placed eggs share 4
	-- nests) and the gate board carries the owner's username.
	local savedEggs = profile.eggs
	local capSpecies = (profile.eggs[1] and profile.eggs[1].speciesId) or (profile.dragons[1] and profile.dragons[1].speciesId)
	if capSpecies and plot then
		local fake = {}
		for i = 1, 5 do
			table.insert(fake, { uid = "accept_cap_" .. i, speciesId = capSpecies, rarity = "Common", sizeClass = "Small", placed = true, hatched = false })
		end
		profile.eggs = fake
		Kingdoms.rebuild(plot.id)
		task.wait(0.2)
		local seen = {}
		local gateNamed = false
		local uname = string.upper(player.Name)
		for _, d in plot.court:GetDescendants() do
			if d:IsA("BasePart") and d.Name == "PlacedEgg" then
				local p = d.Position
				seen[string.format("%.0f,%.0f,%.0f", p.X, p.Y, p.Z)] = true
			elseif d:IsA("TextLabel") and string.find(d.Text, uname, 1, true) then
				gateNamed = true
			end
		end
		local distinct = 0
		for _ in seen do distinct += 1 end
		profile.eggs = savedEggs
		Kingdoms.rebuild(plot.id)
		log("starter-compound", distinct == 4 and gateNamed, "5 eggs -> " .. distinct .. " nests, gateNamed=" .. tostring(gateNamed))
	end

	-- Banked eggs live in the profile; placing one is rejected unless the
	-- player stands inside their own kingdom's fenced egg pen. Then hatch it.
	if plot and plot.ownerUserId == player.UserId then
		local pen = Kingdoms.penPosition(1)
		local bankedUid = nil
		for _, e in profile.eggs do
			if e.placed ~= true and not e.hatched and not e.incubating then bankedUid = e.uid end
		end
		if bankedUid and pen then
			local rejectedOutside = not Inventory.placeFromInventory(player, bankedUid)
			root.CFrame = CFrame.new(pen + Vector3.new(0, 3, 0))
			task.wait(0.25)
			local placedOk = Inventory.placeFromInventory(player, bankedUid)
			local placedEgg = nil
			for _, e in profile.eggs do
				if e.uid == bankedUid and e.placed == true and not e.hatched then placedEgg = e end
			end
			log("place-in-pen", rejectedOutside and placedOk and placedEgg ~= nil,
				"outsideRejected=" .. tostring(rejectedOutside) .. " placed=" .. tostring(placedOk) .. " egg=" .. tostring(placedEgg and placedEgg.speciesId))
			if placedEgg then
				local started = Inventory.startHatch(player, placedEgg.uid)
				placedEgg.readyAt = os.time()
				local before = #profile.dragons
				local finished = Inventory.finishHatch(player, placedEgg.uid)
				log("hatch-at-pen", started and finished and #profile.dragons == before + 1,
					"dragons=" .. #profile.dragons .. " collection=" .. tostring(Profiles.collectionCount(profile)))
			else
				log("hatch-at-pen", false, "no placed egg")
			end
		else
			log("place-in-pen", false, "no banked egg to place")
			log("hatch-at-pen", false, "no banked egg to hatch")
		end
	else
		log("place-in-pen", false, "kingdom claim failed")
		log("hatch-at-pen", false, "no kingdom")
	end

	-- Visible upgrade
	local upgraded = Kingdoms.upgrade(player)
	log("kingdom-upgrade", upgraded and plot.tier >= 2, "tier=" .. tostring(plot.tier))

	-- Treadmill training: only counts while standing on the belt; stepping
	-- off stops it. Start away from the belt must be refused.
	local stand = Kingdoms.treadmillStandPosition(plot.id)
	root.CFrame = CFrame.new(plot.center + Vector3.new(0, 6, 0))
	local startedOffBelt = Kingdoms.startTraining(player)
	log("treadmill-off-belt", startedOffBelt == false and (player:GetAttribute("TreadmillSpeed") or 0) == 0, "refused away from belt")
	if stand then root.CFrame = stand end
	task.wait(0.4) -- let the character land on the belt deck
	local ptsBefore = profile.speedPoints
	local startedOnBelt = Kingdoms.startTraining(player)
	for _ = 1, 20 do
		Kingdoms.trainTick(0.5)
	end
	local runSpeed = player:GetAttribute("TreadmillSpeed") or 0
	log("treadmill", startedOnBelt and profile.speedPoints > ptsBefore and runSpeed > 0, string.format("points %.1f -> %.1f level=%d runSpeed=%.1f", ptsBefore, profile.speedPoints, profile.speedLevel, runSpeed))
	-- Step off the belt: the next tick must end training.
	root.CFrame = CFrame.new(plot.center + Vector3.new(0, 6, 0))
	Kingdoms.trainTick(0.5)
	log("treadmill-step-off", (player:GetAttribute("TreadmillSpeed") or 0) == 0 and not Kingdoms.isTraining(player), "runSpeed=" .. tostring(player:GetAttribute("TreadmillSpeed")))
	Kingdoms.stopTraining(player)

	-- Income
	local coinsBefore = profile.coins
	Kingdoms.incomeTick()
	log("income", profile.coins >= coinsBefore, coinsBefore .. " -> " .. profile.coins)

	-- Divine realm: limited supply + anti-rejoin
	while #profile.dragons < 6 do
		local sp = Species.List[#profile.dragons + 3]
		table.insert(profile.dragons, { uid = Util.uid("dragon"), speciesId = sp.id, name = sp.name, element = sp.element, rarity = sp.rarity, sizeClass = sp.sizeClass })
	end
	Divine.startEvent()
	task.wait(0.2)
	local entered = Divine.enter(player)
	local eggObj = Divine.eggs[1]
	if eggObj then Divine.take(player, eggObj) end
	local carried = Divine.carried[player.UserId] ~= nil
	local eggsBefore = #profile.eggs
	Divine.leave(player)
	local secured = #profile.eggs == eggsBefore + 1
	local reenter = Divine.enter(player)
	Divine.endEvent()
	log("divine-realm", entered and carried and secured and not reenter, "entered=" .. tostring(entered) .. " carried=" .. tostring(carried) .. " secured=" .. tostring(secured) .. " rejoinBlocked=" .. tostring(not reenter))

	-- Colosseum practice battle
	Arena.build()
	local coinsBeforeArena = profile.coins
	Arena.start(player, "practice", nil)
	local battleId = Arena.playerBattle[player.UserId]
	local battle = battleId and Arena.battles[battleId]
	task.wait(4)
	local roundNow = battle and battle.round or 0
	if battle then
		local power = "ember_dash"
		Arena.ability(player, power)
		for _, f in battle.fighters[2].team do f.hp = 0 end
	end
	task.wait(3)
	log("colosseum", battleId ~= nil and roundNow > 1 and Arena.battles[battleId] == nil, "round=" .. roundNow .. " reward=" .. (profile.coins - coinsBeforeArena))

	-- Sell and team management
	local dragon = profile.dragons[1]
	if dragon then
		Inventory.equipTeam(player, { dragon.uid })
		local coinsBeforeSell = profile.coins
		Inventory.sellDragon(player, dragon.uid)
		log("sell-dragon", profile.coins > coinsBeforeSell, "coins=" .. profile.coins)
	end

	-- Monetization suite (0-ID hiding, idempotent receipts, gamepass perks)
	local shippedZero = Config.ROBUX_PRODUCTS.treadmill == 0
		and Config.ROBUX_PRODUCTS.starterPack == 0
		and Config.ROBUX_PRODUCTS.instantHatch == 0
		and Config.ROBUX_PRODUCTS.serverLuckBoost == 0
		and Config.ROBUX_GAMEPASSES.extraSlots == 0
		and Config.ROBUX_GAMEPASSES.vip == 0
		and Config.ROBUX_GAMEPASSES.autoCollect == 0
	log("monetization-zero-ids", shippedZero, "all product/gamepass IDs default to 0")

	local savedProducts = {
		treadmill = Config.ROBUX_PRODUCTS.treadmill,
		starterPack = Config.ROBUX_PRODUCTS.starterPack,
		instantHatch = Config.ROBUX_PRODUCTS.instantHatch,
		serverLuckBoost = Config.ROBUX_PRODUCTS.serverLuckBoost,
	}
	local savedPassMap = Products._testPasses[player.UserId]
	local savedReceipts = profile.processedReceipts
	local savedClaimed = profile.starterPackClaimed
	local savedTokens = profile.instantHatchTokens
	local savedSpeedUntil = profile.speedBoostUntil
	local savedLuckEnds = Products.serverLuckEndsAt
	local savedLuckBy = Products.serverLuckBy
	local savedTreadTier = profile.kingdom and profile.kingdom.treadmillTier or 1

	local mOk, mErr = pcall(function()
		-- Unconfigured rejects receipts
		local unconf = Products.applyReceipt(profile, 777, "accept_unconf")
		log("receipt-unconfigured", unconf.status == "unconfigured", "status=" .. unconf.status)

		-- Temporarily assign fake IDs in memory for verification
		Config.ROBUX_PRODUCTS.treadmill = 701
		Config.ROBUX_PRODUCTS.starterPack = 702
		Config.ROBUX_PRODUCTS.instantHatch = 703
		Config.ROBUX_PRODUCTS.serverLuckBoost = 704

		local badProd = Products.applyReceipt(profile, 999, "accept_bad")
		local badRec = Products.applyReceipt(profile, 701, "")
		log("receipt-validation", badProd.status == "invalid_product" and badRec.status == "invalid_receipt",
			"badProd=" .. badProd.status .. " badRec=" .. badRec.status)

		-- Starter pack: 1 Rare dragon + 2x speed boost + 1 instant hatch token
		profile.starterPackClaimed = false
		profile.instantHatchTokens = 0
		profile.speedBoostUntil = 0
		local dragonsBeforePack = #profile.dragons
		local pack1 = Products.applyReceipt(profile, 702, "accept_pack_1")
		local packDup = Products.applyReceipt(profile, 702, "accept_pack_1")
		local packAgain = Products.applyReceipt(profile, 702, "accept_pack_2")
		local starterOk = pack1.status == "granted"
			and pack1.dragon ~= nil
			and pack1.dragon.rarity == "Rare"
			and #profile.dragons == dragonsBeforePack + 1
			and profile.instantHatchTokens == 1
			and Products.speedBoostActive(profile)
			and packDup.status == "duplicate"
			and packAgain.status == "already_claimed"
		log("starter-pack", starterOk,
			"status=" .. pack1.status .. " dup=" .. packDup.status .. " second=" .. packAgain.status .. " tokens=" .. tostring(profile.instantHatchTokens))

		-- Instant hatch product + no-active-egg guard
		local noEgg = Products.applyReceipt(profile, 703, "accept_hatch_none")
		local testEgg = { uid = "accept_inst_1", speciesId = Species.List[1].id, rarity = "Common", sizeClass = "Small", placed = true, incubating = true, readyAt = os.time() + 300, hatched = false }
		table.insert(profile.eggs, testEgg)
		local ihStatus = Session.applyProductReceipt(player, 703, "accept_hatch_1")
		local ihDup = Products.applyReceipt(profile, 703, "accept_hatch_1")
		log("instant-hatch", noEgg.status == "no_active_egg" and ihStatus == "granted" and ihDup.status == "duplicate",
			"noEgg=" .. noEgg.status .. " status=" .. ihStatus .. " dup=" .. ihDup.status)

		-- Instant hatch token consumption
		local tokEgg = { uid = "accept_tok_1", speciesId = Species.List[1].id, rarity = "Common", sizeClass = "Small", placed = true, incubating = true, readyAt = os.time() + 300, hatched = false }
		table.insert(profile.eggs, tokEgg)
		local tokOk = Inventory.useInstantHatchToken(player, tokEgg.uid)
		log("instant-hatch-token", tokOk and profile.instantHatchTokens == 0, "tokensLeft=" .. tostring(profile.instantHatchTokens))

		-- Server luck boost
		Products.resetServerLuck()
		local luckStatus = Session.applyProductReceipt(player, 704, "accept_luck_1")
		local luckMult = Products.serverLuckMultiplier()
		log("server-luck-boost", luckStatus == "granted" and luckMult == Config.SERVER_LUCK_MULTIPLIER,
			"status=" .. luckStatus .. " mult=" .. tostring(luckMult))

		-- Treadmill product idempotency
		if profile.kingdom then
			profile.kingdom.treadmillTier = 1
			local tm1 = Products.applyReceipt(profile, 701, "accept_tm_1")
			local tmDup = Products.applyReceipt(profile, 701, "accept_tm_1")
			log("treadmill-product", tm1.status == "granted" and tm1.tier == 2 and tmDup.status == "duplicate",
				"status=" .. tm1.status .. " tier=" .. tostring(tm1.tier) .. " dup=" .. tmDup.status)
		end

		-- Gamepass perks via test seam
		Products._testPasses[player.UserId] = { extraSlots = true, vip = true, autoCollect = true }
		while #profile.dragons < Config.TEAM_SIZE + Config.EXTRA_SLOTS_BONUS do
			local sp = Species.List[#profile.dragons + 1]
			table.insert(profile.dragons, { uid = Util.uid("dragon"), speciesId = sp.id, name = sp.name, element = sp.element, rarity = sp.rarity, sizeClass = sp.sizeClass })
		end
		local fiveUids = {}
		for i = 1, Config.TEAM_SIZE + Config.EXTRA_SLOTS_BONUS do
			table.insert(fiveUids, profile.dragons[i].uid)
		end
		Inventory.equipTeam(player, fiveUids)
		Session.syncVipTag(player)
		local head = player.Character and player.Character:FindFirstChild("Head")
		local hasTag = head ~= nil and head:FindFirstChild("DK_VipTag") ~= nil
		local vipMult = Products.incomeMultiplier(player)
		local autoOk = Products.hasAutoCollect(player)
		log("gamepass-perks", #profile.team == Config.TEAM_SIZE + Config.EXTRA_SLOTS_BONUS and vipMult == Config.VIP_INCOME_MULTIPLIER and hasTag and autoOk,
			"team=" .. #profile.team .. " vipMult=" .. tostring(vipMult) .. " vipTag=" .. tostring(hasTag) .. " autoCollect=" .. tostring(autoOk))
	end)
	if not mOk then
		log("monetization-suite", false, tostring(mErr))
	end

	-- Restore mutated state cleanly
	Config.ROBUX_PRODUCTS.treadmill = savedProducts.treadmill
	Config.ROBUX_PRODUCTS.starterPack = savedProducts.starterPack
	Config.ROBUX_PRODUCTS.instantHatch = savedProducts.instantHatch
	Config.ROBUX_PRODUCTS.serverLuckBoost = savedProducts.serverLuckBoost
	Products._testPasses[player.UserId] = savedPassMap
	Session.syncVipTag(player)
	profile.processedReceipts = savedReceipts
	profile.starterPackClaimed = savedClaimed
	profile.instantHatchTokens = savedTokens
	profile.speedBoostUntil = savedSpeedUntil
	Products.serverLuckEndsAt = savedLuckEnds
	Products.serverLuckBy = savedLuckBy
	if profile.kingdom then
		profile.kingdom.treadmillTier = savedTreadTier
		if Kingdoms.plots[profile.kingdom.plotId] then
			Kingdoms.plots[profile.kingdom.plotId].treadmillTier = savedTreadTier
		end
	end

	-- AnalyticsService onboarding funnel verification
	Session.logOnboarding(player, "OpenedShop")
	local expectedSteps = { "Joined", "StoleFirstEgg", "HatchedFirstDragon", "BoughtFirstUpgrade", "OpenedShop" }
	local missing = {}
	for _, stepName in expectedSteps do
		if not (profile.onboarding and profile.onboarding[stepName] == true) then
			table.insert(missing, stepName)
		end
	end
	local dupLogged = Session.logOnboarding(player, "Joined")
	log("onboarding-funnel", #missing == 0 and dupLogged == false,
		#missing == 0 and "all 5 steps logged idempotently" or ("missing=" .. table.concat(missing, ",")))

	-- Sprint 2: Automated 15-min server mutation events & egg mutations
	local evOk, evErr = pcall(function()
		-- 1. Mutation tier multipliers
		local multOk = Eggs.mutationMultiplier("Volcanic") == 2
			and Eggs.mutationMultiplier("Frost") == 3
			and Eggs.mutationMultiplier("Void") == 5
			and Eggs.mutationMultiplier(nil) == 1
		log("mutation-multipliers", multOk,
			string.format("Volcanic=%gx Frost=%gx Void=%gx nil=%gx",
				Eggs.mutationMultiplier("Volcanic"),
				Eggs.mutationMultiplier("Frost"),
				Eggs.mutationMultiplier("Void"),
				Eggs.mutationMultiplier(nil)))

		-- 2. 15-minute countdown + 3-minute rotating event schedule
		local t0 = 10000
		Events.reset(t0)
		local p0 = Events.payload(t0)
		local t1 = t0 + Config.MUTATION_EVENT_INTERVAL
		Events.tick(t1)
		local p1 = Events.payload(t1)
		local t2 = t1 + Config.MUTATION_EVENT_DURATION
		Events.tick(t2)
		local p2 = Events.payload(t2)
		local t3 = t2 + Config.MUTATION_EVENT_INTERVAL
		Events.tick(t3)
		local p3 = Events.payload(t3)
		local t4 = t3 + Config.MUTATION_EVENT_DURATION
		Events.tick(t4)
		local t5 = t4 + Config.MUTATION_EVENT_INTERVAL
		Events.tick(t5)
		local p5 = Events.payload(t5)
		local t6 = t5 + Config.MUTATION_EVENT_DURATION
		Events.tick(t6)
		local p6 = Events.payload(t6)
		local rotOk = p0.active == false
			and p0.nextEventIn == Config.MUTATION_EVENT_INTERVAL
			and p0.nextEventName == "Dragon Storm"
			and p1.active == true
			and p1.eventName == "Dragon Storm"
			and p1.remaining == Config.MUTATION_EVENT_DURATION
			and p2.active == false
			and p2.nextEventName == "Blood Moon"
			and p3.active == true
			and p3.eventName == "Blood Moon"
			and p5.active == true
			and p5.eventName == "Frost Rift"
			and p6.active == false
			and p6.nextEventName == "Dragon Storm"
		log("event-rotation-timer", rotOk,
			string.format("1st=%s 2nd=%s 3rd=%s wrap=%s", tostring(p1.eventName), tostring(p3.eventName), tostring(p5.eventName), tostring(p6.nextEventName)))

		-- 3. Atmosphere / lighting shift during event + restore on end
		local hubClock = Lighting.ClockTime
		local evNow = os.time()
		Events.trigger(2, evNow)
		local bloodClock = Lighting.ClockTime
		local grade = Lighting:FindFirstChild("DK_Grade") :: ColorCorrectionEffect?
		local bloodTint = grade and grade.TintColor or Color3.new(1, 1, 1)
		Events.endEvent(evNow + 1)
		local restoredClock = Lighting.ClockTime
		local atmoOk = math.abs(bloodClock - hubClock) > 0.5
			and bloodTint.R > bloodTint.B
			and math.abs(restoredClock - hubClock) < 0.5
		log("event-atmosphere-shift", atmoOk,
			string.format("hub=%.1f blood=%.1f restored=%.1f", hubClock, bloodClock, restoredClock))

		-- 3b. Psychology-driven atmosphere presets & Sprint 2 event override guard
		local hubApplied = AtmosphereService.applyPreset("HubSafe", 0)
		local wildApplied = AtmosphereService.applyPreset("WildTension", 0)
		local wildCC = Lighting:FindFirstChild("DK_Grade") :: ColorCorrectionEffect?
		local wildContrastOk = wildCC ~= nil and math.abs(wildCC.Contrast - 0.12) < 0.02
		local chaseApplied = AtmosphereService.applyPreset("ChaseAdrenaline", 0)
		local chaseSatOk = wildCC ~= nil and wildCC.Contrast >= 0.10 and Lighting.Brightness >= 1.9
		local tintApplied = AtmosphereService.applyEscapeTint(Color3.fromRGB(255, 160, 60), 0)
		AtmosphereService.pulseHatchDopamine(0.05, 0.05, 0.05)
		chaseApplied = chaseApplied and tintApplied
		-- Verify Sprint 2 event override is not clobbered by normal zone preset calls
		Events.trigger(2, os.time())
		local blockedDuringEvent = not AtmosphereService.applyPreset("HubSafe", 0)
		Events.endEvent(os.time() + 1)
		AtmosphereService.applyHub(0)
		log("atmosphere-presets", hubApplied and wildApplied and wildContrastOk and chaseApplied and chaseSatOk and blockedDuringEvent,
			string.format("hub=%s wild=%s chase=%s eventGuard=%s", tostring(hubApplied), tostring(wildContrastOk), tostring(chaseSatOk), tostring(blockedDuringEvent)))

		-- 4. Boosted mutation roll & distinct egg VFX/highlight during active event
		local activeNow = os.time()
		Events.trigger(2, activeNow)
		local seqIdx = 0
		local seqVals = { 0.25, 0.10 }
		local boostedMut = Events.rollEggMutation(function()
			seqIdx += 1
			return seqVals[seqIdx] or 0.10
		end, activeNow)
		nest.egg = nil
		local forcedIdx = 0
		World.restockNest(nest, true, function()
			forcedIdx += 1
			return 0.05
		end)
		local spawnedEgg = nest.egg
		local spawnedModel = spawnedEgg and spawnedEgg.model
		local hasAttr = spawnedModel ~= nil and type(spawnedModel:GetAttribute("Mutation")) == "string"
		local hasHighlight = spawnedModel ~= nil and spawnedModel:FindFirstChild("MutationHighlight", true) ~= nil
		local hasVfx = spawnedModel ~= nil and spawnedModel:FindFirstChild("MutationVFX", true) ~= nil
		local hasBadge = spawnedModel ~= nil and spawnedModel:FindFirstChild("MutationBadge", true) ~= nil
		Events.endEvent(activeNow + 1)
		log("event-egg-mutation-vfx", boostedMut ~= nil and hasAttr and hasHighlight and hasVfx and hasBadge,
			string.format("rolled=%s attr=%s highlight=%s vfx=%s badge=%s",
				tostring(boostedMut), tostring(hasAttr), tostring(hasHighlight), tostring(hasVfx), tostring(hasBadge)))

		-- 5. Mutated egg hatch persists mutation in ProfileStore & applies 5x income
		local savedDragonsForMut = profile.dragons
		local savedCoinsForMut = profile.coins
		local savedTeamForMut = profile.team
		local baseSpecies = Species.List[1]
		local mutEgg = {
			uid = "accept_mut_void_1",
			speciesId = baseSpecies.id,
			rarity = baseSpecies.rarity,
			sizeClass = "Small",
			mutation = "Void",
			placed = true,
			incubating = true,
			readyAt = os.time(),
			hatched = false,
		}
		profile.dragons = {}
		profile.team = {}
		table.insert(profile.eggs, mutEgg)
		local hatchedOk = Inventory.finishHatch(player, mutEgg.uid)
		local hatchedDragon = profile.dragons[1]
		Profiles.sanitize(profile)
		local persistedMut = hatchedDragon ~= nil and hatchedDragon.mutation == "Void"
		-- Compare 1x baseline dragon vs 5x Void dragon income
		profile.coins = 0
		Kingdoms.incomeTick()
		local voidIncome = profile.coins
		profile.dragons = {
			{ uid = "accept_mut_plain_1", speciesId = baseSpecies.id, name = baseSpecies.name, element = baseSpecies.element, rarity = baseSpecies.rarity, sizeClass = "Small" },
		}
		profile.coins = 0
		Kingdoms.incomeTick()
		local plainIncome = profile.coins
		profile.dragons = savedDragonsForMut
		profile.team = savedTeamForMut
		profile.coins = savedCoinsForMut
		local incomeOk = plainIncome > 0 and math.abs(voidIncome - (plainIncome * 5)) <= 1
		log("mutation-hatch-persist", hatchedOk and persistedMut and incomeOk,
			string.format("hatched=%s mut=%s plain=%d void=%d", tostring(hatchedOk), tostring(hatchedDragon and hatchedDragon.mutation), plainIncome, voidIncome))
	end)
	if not evOk then
		log("sprint2-events", false, tostring(evErr))
	end
	Events.reset()

	-- Sprint 3: First-60s Onboarding + Retention + Progression Sinks
	local s3Saved = {
		coins = profile.coins,
		dragons = profile.dragons,
		eggs = profile.eggs,
		team = profile.team,
		rebirths = profile.rebirths,
		streak = profile.streak,
		dragonIndex = profile.dragonIndex,
		instantHatchTokens = profile.instantHatchTokens,
		speedBoostUntil = profile.speedBoostUntil,
		onboarding = profile.onboarding,
		hatches = profile.stats.hatches,
		treadmillTier = profile.kingdom and profile.kingdom.treadmillTier or 1,
		kingdomTier = profile.kingdom and profile.kingdom.tier or 1,
		passMap = Products._testPasses[player.UserId],
		sessionStart = Retention.sessionStart[player.UserId],
		sessionClaimed = Retention.sessionClaimed[player.UserId],
		testFriends = Retention._testFriends[player.UserId],
	}
	local s3Ok, s3Err = pcall(function()
		-- 1. Very first egg hatch duration = 5 seconds
		profile.stats.hatches = 0
		profile.onboarding = {}
		local firstEgg = {
			uid = "accept_first_hatch_5s",
			speciesId = Species.List[1].id,
			rarity = "Common",
			sizeClass = "Small",
			placed = true,
			incubating = false,
			hatched = false,
		}
		profile.eggs = { firstEgg }
		local tStart = os.time()
		local startedFirst = Inventory.startHatch(player, firstEgg.uid)
		local duration = (firstEgg.readyAt or 0) - tStart
		log("first-hatch-5s", startedFirst and duration >= Config.FIRST_HATCH_SECONDS - 1 and duration <= Config.FIRST_HATCH_SECONDS + 1,
			string.format("started=%s duration=%ds expected=%ds", tostring(startedFirst), duration, Config.FIRST_HATCH_SECONDS))

		-- 2. Playtime rewards: timing + idempotency + 60m instant-hatch token
		local ptBase = 200000
		Retention.initPlayer(player, ptBase)
		profile.instantHatchTokens = 0
		local coinsBeforePt = profile.coins
		local earlyOk, earlyReason = Retention.claimPlaytime(player, "pt_5m", ptBase + 60)
		local c5Ok, c5Reason = Retention.claimPlaytime(player, "pt_5m", ptBase + 300)
		local dupOk, dupReason = Retention.claimPlaytime(player, "pt_5m", ptBase + 305)
		local c60Ok, c60Reason = Retention.claimPlaytime(player, "pt_60m", ptBase + 3600)
		local ptPass = (not earlyOk) and earlyReason == "not_ready"
			and c5Ok and c5Reason == "claimed"
			and (not dupOk) and dupReason == "already_claimed"
			and c60Ok and c60Reason == "claimed"
			and profile.coins > coinsBeforePt
			and profile.instantHatchTokens == 1
		log("playtime-rewards", ptPass,
			string.format("early=%s 5m=%s dup=%s 60m=%s tokens=%d", earlyReason, c5Reason, dupReason, c60Reason, profile.instantHatchTokens))

		-- 3. 7-Day Login Streak: UTC day progression + duplicate guard + Day 7 Rare dragon
		profile.streak = { count = 0, lastClaimDay = 0 }
		profile.dragons = {}
		profile.team = {}
		local day0 = 1700000000
		local streakAllOk = true
		local day7Dragon: any = nil
		for d = 1, 7 do
			local tDay = day0 + (d - 1) * 86400
			local okClaim, _, granted = Retention.claimStreak(player, tDay)
			if not okClaim then streakAllOk = false end
			if d == 1 then
				local sameDayOk, sameDayReason = Retention.claimStreak(player, tDay + 60)
				if sameDayOk or sameDayReason ~= "already_claimed" then streakAllOk = false end
			end
			if d == 7 then day7Dragon = granted end
		end
		local streakPass = streakAllOk and profile.streak.count == 7 and day7Dragon ~= nil and day7Dragon.rarity == "Rare"
		log("login-streak-7day", streakPass,
			string.format("count=%d day7Rare=%s", profile.streak.count, tostring(day7Dragon and day7Dragon.rarity)))

		-- 4. Friend Boost: +10% passive income per friend stacking in Kingdoms.incomeTick
		local baseSp = Species.List[1]
		profile.dragons = {
			{ uid = "accept_fb_1", speciesId = baseSp.id, name = baseSp.name, element = baseSp.element, rarity = baseSp.rarity, sizeClass = "Small" },
		}
		profile.rebirths = 0
		Products._testPasses[player.UserId] = { extraSlots = false, vip = false, autoCollect = false }
		Retention._testFriends[player.UserId] = 0
		profile.coins = 0
		Kingdoms.incomeTick()
		local soloIncome = profile.coins
		Retention._testFriends[player.UserId] = 2
		profile.coins = 0
		Kingdoms.incomeTick()
		local friendIncome = profile.coins
		local friendMult = Retention.friendIncomeMultiplier(player.UserId)
		local fbPass = soloIncome > 0 and math.abs(friendMult - 1.2) < 0.001 and friendIncome >= math.floor(soloIncome * 1.15)
		log("friend-boost-income", fbPass,
			string.format("mult=%.2fx solo=%d friends2=%d", friendMult, soloIncome, friendIncome))
		Retention._testFriends[player.UserId] = 0

		-- 5. Dragon Index discovery + mutation tracking + Family 1 +10% walkspeed perk
		profile.dragonIndex = { species = {}, mutations = {} }
		local baseSpeed = Runtime.speed(profile)
		local fam1 = Families.List[1]
		local fam1Members = Species.forFamily(fam1.id)
		local completedFam: string? = nil
		for idxM, sp in fam1Members do
			local _, _, doneFam = Retention.recordDiscovery(profile, sp.id, idxM == 1 and "Void" or nil)
			if doneFam then completedFam = doneFam end
		end
		Profiles.sanitize(profile)
		local boostedSpeed = Runtime.speed(profile)
		local idxStats = Retention.indexStats(profile)
		local idxPass = completedFam ~= nil
			and idxStats.speedBonus >= 0.099
			and idxStats.mutationCounts.Void >= 1
			and boostedSpeed > baseSpeed
		log("dragon-index-set-bonus", idxPass,
			string.format("completed=%s speed %.2f->%.2f voidMuts=%d", tostring(completedFam), baseSpeed, boostedSpeed, idxStats.mutationCounts.Void))

		-- 6. Rebirth reset + permanent stacking income multiplier + DK_RankTag alongside DK_VipTag
		profile.rebirths = 0
		if profile.kingdom then
			profile.kingdom.tier = math.max(2, profile.kingdom.tier or 2)
			profile.kingdom.treadmillTier = 3
		end
		profile.coins = Retention.rebirthCost(0) + 500
		local rebOk, rebReason = Retention.performRebirth(player)
		Products._testPasses[player.UserId] = { extraSlots = false, vip = true, autoCollect = false }
		Session.syncVipTag(player)
		local head = player.Character and player.Character:FindFirstChild("Head")
		local vipTag = head and head:FindFirstChild("DK_VipTag") :: BillboardGui?
		local rankTag = head and head:FindFirstChild("DK_RankTag") :: BillboardGui?
		local tagsCoexist = vipTag ~= nil and rankTag ~= nil and math.abs(rankTag.StudsOffset.Y - vipTag.StudsOffset.Y) > 0.5
		-- Check income with rebirth multiplier (1.5x) + VIP (2x) = 3x solo
		profile.coins = 0
		Kingdoms.incomeTick()
		local rebVipIncome = profile.coins
		local rebPass = rebOk
			and rebReason == "rebirthed"
			and profile.rebirths == 1
			and (profile.kingdom == nil or profile.kingdom.treadmillTier == 1)
			and Retention.rebirthIncomeMultiplier(profile) == 1.5
			and tagsCoexist
			and rebVipIncome > soloIncome * 2
		log("rebirth-progression", rebPass,
			string.format("rebirths=%d mult=%.1fx tagsCoexist=%s income=%d", profile.rebirths, Retention.rebirthIncomeMultiplier(profile), tostring(tagsCoexist), rebVipIncome))
	end)
	if not s3Ok then
		log("sprint3-retention", false, tostring(s3Err))
	end

	-- Restore Sprint 3 mutated state cleanly
	profile.coins = s3Saved.coins
	profile.dragons = s3Saved.dragons
	profile.eggs = s3Saved.eggs
	profile.team = s3Saved.team
	profile.rebirths = s3Saved.rebirths
	profile.streak = s3Saved.streak
	profile.dragonIndex = s3Saved.dragonIndex
	profile.instantHatchTokens = s3Saved.instantHatchTokens
	profile.speedBoostUntil = s3Saved.speedBoostUntil
	profile.onboarding = s3Saved.onboarding
	profile.stats.hatches = s3Saved.hatches
	if profile.kingdom then
		profile.kingdom.treadmillTier = s3Saved.treadmillTier
		profile.kingdom.tier = s3Saved.kingdomTier
		if Kingdoms.plots[profile.kingdom.plotId] then
			Kingdoms.plots[profile.kingdom.plotId].treadmillTier = s3Saved.treadmillTier
			Kingdoms.rebuild(profile.kingdom.plotId)
		end
	end
	Products._testPasses[player.UserId] = s3Saved.passMap
	Retention.sessionStart[player.UserId] = s3Saved.sessionStart
	Retention.sessionClaimed[player.UserId] = s3Saved.sessionClaimed
	Retention._testFriends[player.UserId] = s3Saved.testFriends
	Session.syncVipTag(player)
	Retention.sync(player)

	-- Multiplayer-only stages (need two real clients in the same server).
	local players = Players:GetPlayers()
	if #players < 2 then
		log("multiplayer", false, "only " .. #players .. " client(s) in this playtest")
	else
		local p1, p2 = players[1], players[2]
		local prof1 = Profiles.get(p1) or Profiles.load(p1)
		local prof2 = Profiles.get(p2) or Profiles.load(p2)
		prof1.coins = 60000
		prof2.coins = 60000
		local nest2 = nil
		for _ = 1, 24 do
			nest2 = World.nests["n1_2"]
			if nest2 and nest2.egg then break end
			task.wait(0.5)
		end
		if not nest2 or not nest2.egg then
			log("second-player-theft", false, "no egg available at n1_2")
		else
			local c1 = p1.Character or p1.CharacterAdded:Wait()
			local c2 = p2.Character or p2.CharacterAdded:Wait()
			local r1 = c1:WaitForChild("HumanoidRootPart", 10)
			local r2 = c2:WaitForChild("HumanoidRootPart", 10)
			r1.CFrame = CFrame.new(nest2.position + Vector3.new(0, 5, 10))
			task.wait(0.3)
			local stole2 = World.steal(p1, "n1_2")
			local eggId2 = nil
			for _ = 1, 30 do
				for uid, egg in World.eggById do
					if egg.grounded and not egg.secured2 then eggId2 = uid end
				end
				if eggId2 then break end
				task.wait(0.5)
			end
			local dropped = eggId2 ~= nil
			local picked, transfers, secured2 = false, false, false
			if eggId2 then
				local eggPos = World.eggById[eggId2].model:GetPivot().Position
				r2.CFrame = CFrame.new(eggPos + Vector3.new(0, 5, 4))
				task.wait(0.3)
				picked = World.pickupEgg(p2, eggId2)
				transfers = nest2.guardian.target == p2.UserId
				local eggsBefore2 = #prof2.eggs
				if picked then
					if prof2.kingdom == nil then Kingdoms.claim(p2, 2) end
					local plot2Id = prof2.kingdom and prof2.kingdom.plotId
					local pen2 = plot2Id and Kingdoms.penPosition(plot2Id)
					if pen2 then
						-- Reaching the pen also crosses the safe line, so the egg
						-- may be banked into the profile before placeEgg runs
						-- (World.bankCarried). Either way the egg must end up in
						-- the second player's profile exactly once.
						r2.CFrame = CFrame.new(pen2 + Vector3.new(0, 3, 0))
						task.wait(0.4)
						World.placeEgg(p2)
						secured2 = #prof2.eggs > eggsBefore2
					end
				end
			end
			log("second-player-theft", stole2 and dropped and picked and transfers and secured2,
				"stole=" .. tostring(stole2) .. " dropped=" .. tostring(dropped) .. " picked=" .. tostring(picked)
				.. " pursuitTransferred=" .. tostring(transfers) .. " secured2=" .. tostring(secured2))
		end
		-- Kingdom Conquest between two rulers.
		if prof1.kingdom == nil then Kingdoms.claim(p1, 1) end
		if prof2.kingdom == nil then Kingdoms.claim(p2, 2) end
		local t1a, t2a = prof1.trophies, prof2.trophies
		local challenged = Arena.challenge(p1, p2.UserId)
		local challengeId = nil
		for id in Arena.conquestChallenges do challengeId = id end
		local accepted = challengeId ~= nil and Arena.respond(p2, challengeId, true)
		-- Wait for the conquest battle2 to exist, then force the enemy team down.
		local battle2 = nil
		for _ = 1, 40 do
			local battleId2 = Arena.playerBattle[p1.UserId]
			battle2 = battleId2 and Arena.battles[battleId2]
			if battle2 then break end
			task.wait(0.25)
		end
		local hadBattle = battle2 ~= nil
		local roundAtKill = battle2 and battle2.round or 0
		if battle2 then
			for _, f in battle2.fighters[2].team do f.hp = 0 end
		end
		-- Poll until the settlement moves trophies (or we run out of time).
		local settled = false
		for _ = 1, 40 do
			if prof1.trophies ~= t1a or prof2.trophies ~= t2a then settled = true break end
			if battle2 and not battle2.finished then
				for _, f in battle2.fighters[2].team do f.hp = 0 end
			end
			task.wait(0.5)
		end
		log("conquest-2p", challenged and accepted and hadBattle and settled,
			"challenge=" .. tostring(challenged) .. " accept=" .. tostring(accepted) .. " battle2=" .. tostring(hadBattle)
			.. " round=" .. roundAtKill .. " settled=" .. tostring(settled)
			.. " trophies " .. t1a .. "/" .. t2a .. "->" .. prof1.trophies .. "/" .. prof2.trophies)
	end

	-- Phase 2 core-loop verification: visible grounded nest eggs (no Halo),
	-- strictly sleeping idle guardians, step-on treadmill (no [E] Train prompt),
	-- rare Divine Realm schedule, and auto-displayed habitat dragons.
	local p2EggVisible = false
	local p2NoHalo = true
	local p2NoPatrol = true
	for _, p2Nest in World.nests do
		if p2Nest.egg and p2Nest.egg.model and not p2Nest.egg.carrier then
			local p2Shell = p2Nest.egg.model:FindFirstChild("Shell")
			if p2Shell and p2Shell:IsA("BasePart") and p2Shell.Transparency < 0.5 then
				p2EggVisible = true
			end
			if p2Nest.egg.model:FindFirstChild("Halo") then
				p2NoHalo = false
			end
		end
		if p2Nest.guardian and p2Nest.guardian.state == "patrol" then
			p2NoPatrol = false
		end
	end
	local p2TreadmillClean = true
	for _, p2Plot in Kingdoms.plots do
		if p2Plot.treadmill then
			for _, desc in p2Plot.treadmill:GetDescendants() do
				if desc:IsA("ProximityPrompt") and desc.ActionText == "Train" then
					p2TreadmillClean = false
				end
			end
		end
	end
	local p2DivineRare = Config.DIVINE_FIRST_DELAY >= 1800
	log(
		"phase2-core-loop",
		p2EggVisible and p2NoHalo and p2NoPatrol and p2TreadmillClean and p2DivineRare,
		"eggVisible=" .. tostring(p2EggVisible)
			.. " noHalo=" .. tostring(p2NoHalo)
			.. " noPatrol=" .. tostring(p2NoPatrol)
			.. " treadmillClean=" .. tostring(p2TreadmillClean)
			.. " divineRare=" .. tostring(p2DivineRare)
	)

	log("done", true, "all stages executed")
end

return Acceptance
