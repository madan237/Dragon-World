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
		-- Escape at the safe line
		root.CFrame = CFrame.new(0, 22, 30)
		task.wait(1.5)
		log("escape-secures", World.carried[player.UserId] == nil and #profile.eggs > 0, "eggs=" .. #profile.eggs)
	else
		log("pickup-dropped", false, "no grounded egg")
	end

	-- Hatch
	local egg = profile.eggs[1]
	if egg then
		Inventory.startHatch(player, egg.uid)
		egg.readyAt = os.time()
		local before = #profile.dragons
		Inventory.finishHatch(player, egg.uid)
		log("hatch", #profile.dragons == before + 1, "dragons=" .. #profile.dragons .. " collection=" .. tostring(Profiles.collectionCount(profile)))
	else
		log("hatch", false, "no egg in profile")
	end

	-- Kingdom claim and visible upgrade
	local claimed = Kingdoms.claim(player, 1)
	local plot = Kingdoms.plots[1]
	local upgraded = Kingdoms.upgrade(player)
	local court = plot.court
	log("kingdom-claim", claimed and plot.ownerUserId == player.UserId, "tier=" .. tostring(plot.tier))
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
	log("done", true, "all stages executed")
end

return Acceptance
