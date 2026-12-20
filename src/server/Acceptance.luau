--!strict
-- Automated acceptance harness used during development verification. It only
-- runs when Workspace has the DKAutoTest attribute set, so it is inert in a
-- normal session. Each stage prints [ACCEPT] lines to the Studio output.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Profiles = require(script.Parent.Data.Profiles)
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

	-- Kingdom claim: the starter compound is free, so a brand-new player with
	-- 250 gold can claim immediately.
	local coinsBeforeClaim = profile.coins
	local claimed = Kingdoms.claim(player, 1)
	local plot = Kingdoms.plots[1]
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

	log("done", true, "all stages executed")
end

return Acceptance
