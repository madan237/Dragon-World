--!strict
-- Automated acceptance harness used during development verification. It only
-- runs when Workspace has the DKAutoTest attribute set, so it is inert in a
-- normal session. Each stage prints [ACCEPT] lines to the Studio output.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Profiles = require(script.Parent.Data.Profiles)
local Runtime = require(script.Parent.Game.Runtime)
local World = require(script.Parent.Game.World)
local Kingdoms = require(script.Parent.Game.Kingdoms)
local Inventory = require(script.Parent.Game.Inventory)
local Divine = require(script.Parent.Game.Divine)
local Arena = require(script.Parent.Game.Arena)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Species = require(game:GetService("ReplicatedStorage").Shared.Species)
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

		-- Crossing the safe line banks the whole pile and the guardian gives up.
		local eggsBeforePlace = #profile.eggs
		root.CFrame = CFrame.new(0, 22, 30)
		task.wait(1.2)
		local banked = World.carried[player.UserId] == nil and #profile.eggs == eggsBeforePlace + 2
		log("safe-line-banks", banked, "carried=" .. tostring(World.carried[player.UserId] ~= nil) .. " eggs=" .. #profile.eggs .. " guardian=" .. nest.guardian.state)
	else
		log("pickup-dropped", false, "no grounded egg")
	end

	-- Kingdom claim
	local claimed = Kingdoms.claim(player, 1)
	local plot = Kingdoms.plots[1]
	log("kingdom-claim", claimed and plot.ownerUserId == player.UserId, "tier=" .. tostring(plot.tier))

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
	local court = plot.court
	log("kingdom-upgrade", upgraded and plot.tier >= 2, "tier=" .. tostring(plot.tier))

	-- Treadmill training
	root.CFrame = CFrame.new(plot.center + Vector3.new(0, 6, 0))
	Kingdoms.startTraining(player)
	local ptsBefore = profile.speedPoints
	for _ = 1, 20 do
		Kingdoms.trainTick(0.5)
	end
	log("treadmill", profile.speedPoints > ptsBefore, string.format("points %.1f -> %.1f level=%d", ptsBefore, profile.speedPoints, profile.speedLevel))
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
		local nest = nil
		for _ = 1, 24 do
			nest = World.nests["n1_2"]
			if nest and nest.egg then break end
			task.wait(0.5)
		end
		if not nest or not nest.egg then
			log("second-player-theft", false, "no egg available at n1_2")
		else
			local c1 = p1.Character or p1.CharacterAdded:Wait()
			local c2 = p2.Character or p2.CharacterAdded:Wait()
			local r1 = c1:WaitForChild("HumanoidRootPart", 10)
			local r2 = c2:WaitForChild("HumanoidRootPart", 10)
			r1.CFrame = CFrame.new(nest.position + Vector3.new(0, 5, 10))
			task.wait(0.3)
			local stole = World.steal(p1, "n1_2")
			local eggId = nil
			for _ = 1, 30 do
				for uid, egg in World.eggById do
					if egg.grounded and not egg.secured then eggId = uid end
				end
				if eggId then break end
				task.wait(0.5)
			end
			local dropped = eggId ~= nil
			local picked, transfers, secured = false, false, false
			if eggId then
				local eggPos = World.eggById[eggId].model:GetPivot().Position
				r2.CFrame = CFrame.new(eggPos + Vector3.new(0, 5, 4))
				task.wait(0.3)
				picked = World.pickupEgg(p2, eggId)
				transfers = nest.guardian.target == p2.UserId
				local eggsBefore = #prof2.eggs
				if picked then
					if prof2.kingdom == nil then Kingdoms.claim(p2, 2) end
					local plot2Id = prof2.kingdom and prof2.kingdom.plotId
					local pen2 = plot2Id and Kingdoms.penPosition(plot2Id)
					if pen2 then
						-- Second player must also carry the egg into their own pen.
						r2.CFrame = CFrame.new(pen2 + Vector3.new(0, 3, 0))
						task.wait(0.25)
						secured = World.placeEgg(p2) and #prof2.eggs > eggsBefore
					end
				end
			end
			log("second-player-theft", stole and dropped and picked and transfers and secured,
				"stole=" .. tostring(stole) .. " dropped=" .. tostring(dropped) .. " picked=" .. tostring(picked)
				.. " pursuitTransferred=" .. tostring(transfers) .. " secured=" .. tostring(secured))
		end
		-- Kingdom Conquest between two rulers.
		if prof1.kingdom == nil then Kingdoms.claim(p1, 1) end
		if prof2.kingdom == nil then Kingdoms.claim(p2, 2) end
		local t1a, t2a = prof1.trophies, prof2.trophies
		local challenged = Arena.challenge(p1, p2.UserId)
		local challengeId = nil
		for id in Arena.conquestChallenges do challengeId = id end
		local accepted = challengeId ~= nil and Arena.respond(p2, challengeId, true)
		-- Wait for the conquest battle to exist, then force the enemy team down.
		local battle = nil
		for _ = 1, 40 do
			local battleId = Arena.playerBattle[p1.UserId]
			battle = battleId and Arena.battles[battleId]
			if battle then break end
			task.wait(0.25)
		end
		local hadBattle = battle ~= nil
		local roundAtKill = battle and battle.round or 0
		if battle then
			for _, f in battle.fighters[2].team do f.hp = 0 end
		end
		-- Poll until the settlement moves trophies (or we run out of time).
		local settled = false
		for _ = 1, 40 do
			if prof1.trophies ~= t1a or prof2.trophies ~= t2a then settled = true break end
			if battle and not battle.finished then
				for _, f in battle.fighters[2].team do f.hp = 0 end
			end
			task.wait(0.5)
		end
		log("conquest-2p", challenged and accepted and hadBattle and settled,
			"challenge=" .. tostring(challenged) .. " accept=" .. tostring(accepted) .. " battle=" .. tostring(hadBattle)
			.. " round=" .. roundAtKill .. " settled=" .. tostring(settled)
			.. " trophies " .. t1a .. "/" .. t2a .. "->" .. prof1.trophies .. "/" .. prof2.trophies)
	end

	log("done", true, "all stages executed")
end

return Acceptance
