--!strict
-- Dragon Colosseum and Kingdom Conquest. Battles are server-authoritative:
-- the client only sends ability requests; damage, cooldowns, rewards and
-- conquest settlements are computed here. Kingdom assets are never traded.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Species = require(Shared.Species)
local Rarities = require(Shared.Rarities)
local Eggs = require(Shared.Eggs)
local Powers = require(Shared.Powers)
local Util = require(Shared.Util)
local Net = require(Shared.Net)
local Build = require(script.Parent.Parent.World.Build)
local Models = require(Shared.Models)
local Kingdoms = require(script.Parent.Kingdoms)
local Inventory = require(script.Parent.Inventory)
local Runtime = require(script.Parent.Runtime)
local Profiles = require(script.Parent.Parent.Data.Profiles)

local Arena = {}

type Fighter = { speciesId: string, name: string, hp: number, maxHp: number, atk: number, speed: number, owner: number }

type Battle = {
	id: string,
	kind: string, -- practice | pvp | boss | conquest
	fighters: { { owner: number, team: { Fighter }, powerCooldown: number, shield: number, boost: number } },
	round: number,
	endsAt: number,
	finished: boolean,
	winner: number?,
	conquest: any?,
	leavers: { [number]: boolean }?,
}

Arena.battles = {} :: { [string]: Battle }
Arena.stages = {} :: { [string]: any }
Arena.playerBattle = {} :: { [number]: string }
Arena.queue = {} :: { number }
Arena.eggDuelQueue = {} :: { number }
Arena.conquestChallenges = {} :: { [string]: any }
Arena.conquestCooldown = {} :: { [number]: number }
Arena.built = false

local function teamFighters(profile): { Fighter }
	local fighters = {}
	local uids = profile.team
	local list = {}
	for _, uid in uids do
		for _, d in profile.dragons do
			if d.uid == uid then table.insert(list, d) end
		end
	end
	if #list == 0 then
		for i = 1, math.min(Config.TEAM_SIZE, #profile.dragons) do table.insert(list, profile.dragons[i]) end
	end
	for _, d in list do
		local sp = Species.get(d.speciesId)
		table.insert(fighters, {
			speciesId = sp.id,
			name = sp.name,
			hp = sp.hp,
			maxHp = sp.hp,
			atk = sp.atk,
			speed = sp.speed,
			owner = profile.userId,
		})
	end
	if #fighters == 0 then
		-- Default whelp so an empty collection can still practice.
		local sp = Species.get(Species.List[1].id)
		table.insert(fighters, { speciesId = sp.id, name = sp.name, hp = sp.hp, maxHp = sp.hp, atk = sp.atk, speed = sp.speed, owner = profile.userId })
	end
	return fighters
end

local function publicBattle(battle: Battle)
	local out = { id = battle.id, kind = battle.kind, round = battle.round, endsAt = battle.endsAt, finished = battle.finished, winner = battle.winner, sides = {} }
	for i, side in battle.fighters do
		local team = {}
		for _, f in side.team do
			table.insert(team, { speciesId = f.speciesId, name = f.name, hp = math.max(0, math.floor(f.hp)), maxHp = f.maxHp, atk = f.atk, owner = f.owner })
		end
		out.sides[i] = { owner = side.owner, team = team, shield = side.shield, boost = side.boost }
	end
	return out
end

local function sendBattle(battle: Battle)
	local payload = publicBattle(battle)
	for _, side in battle.fighters do
		local player = Players:GetPlayerByUserId(side.owner)
		if player then Net.send(player, Net.EV.BATTLE, payload) end
	end
end

-- Send a client FX payload to every player participating in a battle.
local function sendFx(battle: Battle, payload: any)
	for _, side in battle.fighters do
		if side.owner ~= 0 then
			local viewer = Players:GetPlayerByUserId(side.owner)
			if viewer then Net.send(viewer, Net.EV.FX, payload) end
		end
	end
end

-- Arena staging: an invisible root per side that Render.luau turns into a
-- visible dragon rig. The battle loop lunges them at each other so the
-- Colosseum bout is visible to the players in the stands.
function Arena.homeFor(side: number): Vector3
	return Config.ARENA_CENTER + Vector3.new(side == 1 and -24 or 24, 7, 4)
end

function Arena.spawnStage(battle: Battle)
	local folder = Workspace:FindFirstChild("DK_Arena")
	if not folder then return end
	local roots: { BasePart } = {}
	local homes: { CFrame } = {}
	for i, side in battle.fighters do
		local lead = side.team[1]
		local speciesId = lead and lead.speciesId or Species.List[1].id
		local pos = Arena.homeFor(i)
		local enemy = Arena.homeFor(i == 1 and 2 or 1)
		local root = Instance.new("Part")
		root.Name = "ArenaFighter"
		root.Size = Vector3.new(2, 2, 2)
		root.Transparency = 1
		root.Anchored = true
		root.CanCollide = false
		root.CanQuery = false
		root.CanTouch = false
		root.CastShadow = false
		root:SetAttribute("SpeciesId", speciesId)
		root.CFrame = CFrame.lookAt(pos, Vector3.new(enemy.X, pos.Y, enemy.Z))
		root.Parent = folder
		CollectionService:AddTag(root, "DK_DragonRig")
		roots[i] = root
		homes[i] = root.CFrame
	end
	Arena.stages[battle.id] = { roots = roots, homes = homes }
end

function Arena.cleanStage(battleId: string, delay: number)
	local stage = Arena.stages[battleId]
	Arena.stages[battleId] = nil
	if not stage then return end
	local function remove()
		for _, root in stage.roots do
			if root.Parent then root:Destroy() end
		end
	end
	if delay > 0 then
		task.delay(delay, remove)
	else
		remove()
	end
end

-- Lunge the attacker's dragon rig toward its opponent, then settle back.
local function lunge(root: BasePart, home: CFrame)
	if not root or not root.Parent then return end
	local strike = home * CFrame.new(0, 1.2, -Config.VFX.FX_ARENA_LUNGE_STUDS)
	TweenService:Create(root, TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = strike }):Play()
	task.delay(0.3, function()
		if root.Parent then
			TweenService:Create(root, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { CFrame = home }):Play()
		end
	end)
end

-- Arena world ----------------------------------------------------------------

function Arena.build()
	if Arena.built then return end
	Arena.built = true
	local old = Workspace:FindFirstChild("DK_Arena")
	if old then old:Destroy() end
	local c = Config.ARENA_CENTER
	local folder = Instance.new("Folder")
	folder.Name = "DK_Arena"
	folder.Parent = Workspace
	-- The sand oval: 260 studs across, wider than the old ring so titans
	-- have room to circle each other.
	local floor = Build.cyl(folder, CFrame.new(c), 8, 260, Color3.fromRGB(198, 164, 112), Enum.Material.Sandstone)
	floor.CanCollide = true
	floor.CanQuery = true
	Build.cyl(folder, CFrame.new(c + Vector3.new(0, -3, 0)), 12, 305, Color3.fromRGB(120, 102, 84), Enum.Material.Rock)

	-- Ancient amphitheatre: stepped stone stands, a colonnade and a covered
	-- canopy ring, so spectators watch the beast battles from above.
	local SEGMENTS = 28
	local function ringCframe(radius: number, y: number, a: number): CFrame
		return CFrame.new(c + Vector3.new(math.cos(a) * radius, y, math.sin(a) * radius)) * CFrame.Angles(0, -(a + math.pi / 2), 0)
	end
	local seatColors = {
		Color3.fromRGB(196, 176, 140),
		Color3.fromRGB(170, 152, 128),
		Color3.fromRGB(146, 128, 106),
	}
	for tier = 1, 3 do
		local radius = 130 + tier * 11
		local y = 2 + tier * 5
		for i = 0, SEGMENTS - 1 do
			local a = i / SEGMENTS * math.pi * 2
			Build.box(folder, ringCframe(radius, y, a), Vector3.new(21, 5, 13), seatColors[tier], Enum.Material.Marble)
			-- Step face between tiers.
			Build.box(folder, ringCframe(radius + 5.5, y - 2.5, a), Vector3.new(21, 5, 2), seatColors[tier]:Lerp(Color3.new(0.85, 0.8, 0.7), 0.4), Enum.Material.Marble)
		end
	end
	-- Back wall and the pillars carrying the canopy.
	for i = 0, SEGMENTS - 1 do
		local a = i / SEGMENTS * math.pi * 2
		Build.box(folder, ringCframe(168, 9, a), Vector3.new(22, 30, 6), Color3.fromRGB(184, 158, 120), Enum.Material.Limestone)
		Build.cyl(folder, CFrame.new((ringCframe(164, 17, a)).Position), 34, 5, Color3.fromRGB(214, 196, 160), Enum.Material.Marble)
		-- Hanging banner in alternating house colours.
		local bannerColor = (i % 2 == 0) and Color3.fromRGB(178, 42, 48) or Color3.fromRGB(52, 96, 150)
		Build.box(folder, ringCframe(161, 26, a), Vector3.new(9, 14, 0.6), bannerColor, Enum.Material.Fabric)
		-- Torch braziers between pillars keep the ancient-arena read at night.
		if i % 2 == 0 then
			local torchPos = c + Vector3.new(math.cos(a) * 126, 10, math.sin(a) * 126)
			Build.cyl(folder, CFrame.new(torchPos), 5, 3, Color3.fromRGB(96, 84, 70), Enum.Material.Metal)
			-- Sculpted ember crystal in each brazier, tinted warm orange.
			local flame = Models.place("crystal", folder, torchPos + Vector3.new(0, 1.6, 0), 5.4, a, Color3.fromRGB(255, 140, 50))
			if not flame then
				Build.ball(folder, CFrame.new(torchPos + Vector3.new(0, 3.4, 0)), Vector3.new(2.4, 2.4, 2.4), Color3.fromRGB(255, 156, 64), Enum.Material.Neon)
			end
			Build.glow(folder, CFrame.new(torchPos + Vector3.new(0, 5.4, 0)), Vector3.new(2.6, 2.6, 2.6), Color3.fromRGB(255, 156, 64))
		end
	end
	-- Canopy roof ring, tilted up toward the outside like an awning.
	for i = 0, SEGMENTS - 1 do
		local a = i / SEGMENTS * math.pi * 2
		local cf = ringCframe(152, 38, a) * CFrame.Angles(math.rad(9), 0, 0)
		Build.box(folder, cf, Vector3.new(34, 1.6, 34), Color3.fromRGB(140, 62, 54), Enum.Material.ClayRoofTiles)
	end
	-- Inner palisade between sand and seats.
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2 + 0.26
		local p = c + Vector3.new(math.cos(a) * 108, 0, math.sin(a) * 108)
		Build.box(folder, CFrame.new(p + Vector3.new(0, 6, 0)) * CFrame.Angles(0, -(a + math.pi / 2), 0), Vector3.new(16, 12, 5), Color3.fromRGB(120, 96, 76), Enum.Material.WoodPlanks)
	end
	-- Beast cages flanking the gate: the "animals" the ancient crowds came for.
	for side = -1, 1, 2 do
		local cageAt = c + Vector3.new(side * 84, 0, 92)
		Build.box(folder, CFrame.new(cageAt + Vector3.new(0, 7, 0)), Vector3.new(18, 14, 16), Color3.fromRGB(60, 52, 46), Enum.Material.Metal)
		for k = -1, 1 do
			Build.cyl(folder, CFrame.new(cageAt + Vector3.new(k * 6, 7, 8.2)), 14, 0.8, Color3.fromRGB(150, 140, 120), Enum.Material.Metal)
		end
		Build.glow(folder, CFrame.new(cageAt + Vector3.new(0, 6, 7.4)), Vector3.new(1.6, 1.6, 1.6), side < 0 and Color3.fromRGB(255, 96, 64) or Color3.fromRGB(150, 232, 255))
	end
	-- Throne dais with the Colosseum crown, flanked by sculpted imperial towers.
	Build.cyl(folder, CFrame.new(c + Vector3.new(0, 2, -70)), 6, 40, Color3.fromRGB(140, 120, 96), Enum.Material.Marble)
	Build.cyl(folder, CFrame.new(c + Vector3.new(0, 8, -70)), 8, 12, Color3.fromRGB(196, 176, 140), Enum.Material.Marble)
	Build.ball(folder, CFrame.new(c + Vector3.new(0, 16, -70)), Vector3.new(8, 6, 8), Color3.fromRGB(245, 196, 81), Enum.Material.Neon)
	for side = -1, 1, 2 do
		local towerPos = c + Vector3.new(side * 30, 0, -76)
		local sculpted = Models.create("castle")
		if sculpted then
			local native = Models.assetSize("castle") or Vector3.new(10.4, 26, 10.4)
			local w = 13
			local h = w / native.X * native.Y
			sculpted.Name = "ImperialTower"
			sculpted.Size = Vector3.new(w, h, w * (native.Z / native.X))
			sculpted.CFrame = CFrame.new(towerPos + Vector3.new(0, h * 0.5, 0))
			sculpted.Color = Models.tintFor(Color3.fromRGB(200, 164, 120), 0.22)
			sculpted.Parent = folder
			Build.glow(folder, CFrame.new(towerPos + Vector3.new(0, h + 2, 0)), Vector3.new(1.8, 1.8, 1.8), Color3.fromRGB(245, 196, 81))
		else
			Build.cyl(folder, CFrame.new(towerPos + Vector3.new(0, 14, 0)), 28, 9, Color3.fromRGB(196, 176, 140), Enum.Material.Marble)
			Build.ball(folder, CFrame.new(towerPos + Vector3.new(0, 30, 0)), Vector3.new(12, 10, 12), Color3.fromRGB(178, 42, 48), Enum.Material.Slate)
		end
	end
	Build.sign(folder, CFrame.new(c + Vector3.new(0, 24, -70)), Vector2.new(34, 5), "THE DRAGON COLOSSEUM", Color3.fromRGB(42, 36, 34), Color3.fromRGB(245, 196, 81))

	-- The Champion's Waygate: an arch of stone and gold around a swirling
	-- portal that carries you back to your own compound.
	local gate = c + Vector3.new(0, 0, 118)
	for side = -1, 1, 2 do
		Build.box(folder, CFrame.new(gate + Vector3.new(side * 8, 11, 0)), Vector3.new(4, 22, 4), Color3.fromRGB(206, 198, 180), Enum.Material.Marble)
		Build.glow(folder, CFrame.new(gate + Vector3.new(side * 8, 22, 0)), Vector3.new(2, 2, 2), Color3.fromRGB(245, 196, 81))
		-- Sculpted gate towers flanking the Champion's Waygate.
		local gateTower = Models.create("castle")
		if gateTower then
			local native = Models.assetSize("castle") or Vector3.new(10.4, 26, 10.4)
			local w = 8.5
			local h = w / native.X * native.Y
			gateTower.Name = "WaygateTower"
			gateTower.Size = Vector3.new(w, h, w * (native.Z / native.X))
			gateTower.CFrame = CFrame.new(gate + Vector3.new(side * 16, h * 0.5, 0))
			gateTower.Color = Models.tintFor(Color3.fromRGB(206, 198, 180), 0.2)
			gateTower.Parent = folder
		end
	end
	Build.box(folder, CFrame.new(gate + Vector3.new(0, 23, 0)), Vector3.new(20, 3, 4), Color3.fromRGB(196, 176, 140), Enum.Material.Marble)
	Build.sign(folder, CFrame.new(gate + Vector3.new(0, 26.5, 0)), Vector2.new(16, 2.4), "YOUR COMPOUND", Color3.fromRGB(42, 36, 34), Color3.fromRGB(245, 196, 81))
	local returnPart = Build.cyl(folder, CFrame.new(gate + Vector3.new(0, 10, 0)), 18, 12, Color3.fromRGB(56, 239, 210), Enum.Material.ForceField)
	returnPart.Transparency = 0.25
	returnPart.CanCollide = false
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Return to Kingdom"
	prompt.ObjectText = "Champion's Waygate"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 16
	prompt.Parent = returnPart
	prompt.Triggered:Connect(function(player)
		Arena.leave(player)
	end)

	-- Egg-Stakes Duel Pedestal: players leave their dragons to fight for the loser's best stolen egg.
	local wagerPos = c + Vector3.new(0, 0, 56)
	Build.cyl(folder, CFrame.new(wagerPos + Vector3.new(0, 1.5, 0)), 3, 14, Color3.fromRGB(54, 38, 78), Enum.Material.Marble)
	local wagerOrb = Build.ball(folder, CFrame.new(wagerPos + Vector3.new(0, 6.2, 0)), Vector3.new(4.2, 5.2, 4.2), Color3.fromRGB(255, 206, 86), Enum.Material.Neon)
	wagerOrb.Name = "EggDuelOrb"
	wagerOrb.CanCollide = false
	Build.sign(folder, CFrame.new(wagerPos + Vector3.new(0, 11.5, 0)), Vector2.new(24, 3.6), "EGG-STAKES DUEL · WIN BEST EGG", Color3.fromRGB(36, 22, 52), Color3.fromRGB(255, 222, 112))
	local wagerPrompt = Instance.new("ProximityPrompt")
	wagerPrompt.ActionText = "Enter Egg-Stakes Duel"
	wagerPrompt.ObjectText = "Winner Takes Loser's Best Egg"
	wagerPrompt.HoldDuration = 0.5
	wagerPrompt.MaxActivationDistance = 16
	wagerPrompt.RequiresLineOfSight = false
	wagerPrompt.Parent = wagerOrb
	wagerPrompt.Triggered:Connect(function(player)
		Arena.enterEggDuel(player)
	end)
end

function Arena.stageFighter(speciesId: string, position: Vector3, _facing: Vector3): Model
	local sp = Species.get(speciesId)
	local model = Instance.new("Model")
	model.Name = sp.name
	model.Parent = workspace
	local root = Build.part({ name = "Root", size = Vector3.new(4, 4, 4), cf = CFrame.new(position), color = Color3.new(1, 1, 1), transparency = 1 }, model)
	root.CanCollide = false
	root.CanQuery = false
	root:SetAttribute("SpeciesId", speciesId)
	root:SetAttribute("Fighter", true)
	return model
end

local function hasUnhatchedEgg(profile: any): boolean
	for _, egg in profile.eggs do
		if not egg.hatched then return true end
	end
	return false
end

local function bestUnhatchedEggIndex(profile: any): number?
	local bestIdx: number? = nil
	local bestScore = -1
	for i, egg in profile.eggs do
		if not egg.hatched then
			local tier = Rarities.get(egg.rarity).tier
			local mutMult = Eggs.mutationMultiplier(egg.mutation)
			local score = tier * 100 + mutMult * 10
			if score > bestScore then
				bestScore = score
				bestIdx = i
			end
		end
	end
	return bestIdx
end

function Arena.enterEggDuel(player: Player): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	if Arena.playerBattle[player.UserId] then
		Runtime.toast(player, "You are already in a battle.", "bad")
		return false
	end
	if #profile.dragons == 0 then
		Runtime.toast(player, "Hatch at least 1 dragon before entering an Egg-Stakes Duel!", "bad")
		return false
	end
	if not hasUnhatchedEgg(profile) then
		Runtime.toast(player, "You need at least 1 unhatched egg to wager in the Egg-Stakes Duel!", "bad")
		return false
	end
	Arena.build()
	local opponentId: number? = nil
	for i, uid in Arena.eggDuelQueue do
		local p = Players:GetPlayerByUserId(uid)
		local op = p and Runtime.profile(uid)
		if p and op and uid ~= player.UserId and hasUnhatchedEgg(op) and not Arena.playerBattle[uid] then
			opponentId = uid
			table.remove(Arena.eggDuelQueue, i)
			break
		end
	end
	if not opponentId then
		if not table.find(Arena.eggDuelQueue, player.UserId) then
			table.insert(Arena.eggDuelQueue, player.UserId)
		end
		Runtime.toast(player, "Queued for Egg-Stakes Dragon Duel! Waiting for a rival with an egg...", "info")
		return true
	end
	local opponent = Players:GetPlayerByUserId(opponentId)
	if not opponent then return Arena.enterEggDuel(player) end
	Runtime.toast(player, "Egg-Stakes Duel vs " .. opponent.DisplayName .. "! Winner claims the best egg!", "good")
	Runtime.toast(opponent, "Egg-Stakes Duel vs " .. player.DisplayName .. "! Winner claims the best egg!", "good")
	Arena.start(player, "egg_duel", opponent)
	return true
end

function Arena.modesign(player: Player): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	local battleId = Arena.playerBattle[player.UserId]
	if battleId then
		Runtime.toast(player, "You are already in a battle.", "bad")
		return false
	end
	Arena.build()
	-- Pair with a waiting player for PvP, else practice.
	local opponentId = nil
	for i, userId in Arena.queue do
		local p = Players:GetPlayerByUserId(userId)
		if p and userId ~= player.UserId then
			opponentId = userId
			table.remove(Arena.queue, i)
			break
		end
	end
	if not opponentId then
		table.insert(Arena.queue, player.UserId)
		-- Give the queue a moment, then fall back to practice.
		task.delay(4, function()
			for i, userId in Arena.queue do
				if userId == player.UserId then
					table.remove(Arena.queue, i)
					if not Arena.playerBattle[player.UserId] then
						Arena.start(player, "practice", nil)
					end
				end
			end
		end)
		Runtime.toast(player, "Searching for an opponent...", "info")
		return true
	end
	local opponent = Players:GetPlayerByUserId(opponentId)
	if not opponent then return Arena.modesign(player) end
	Arena.start(player, "pvp", opponent)
	return true
end

function Arena.start(player: Player, kind: string, opponent: Player?)
	local profile = Runtime.profile(player.UserId)
	if not profile then return end
	local battle: Battle = {
		id = Util.uid("battle"),
		kind = kind,
		fighters = {},
		round = 1,
		endsAt = os.time() + Config.BATTLE_MAX_SECONDS,
		finished = false,
		winner = nil,
	}
	table.insert(battle.fighters, { owner = player.UserId, team = teamFighters(profile), powerCooldown = 0, shield = 0, boost = 1 })
	if opponent then
		local oppProfile = Runtime.profile(opponent.UserId)
		if oppProfile then
			table.insert(battle.fighters, { owner = opponent.UserId, team = teamFighters(oppProfile), powerCooldown = 0, shield = 0, boost = 1 })
		end
	else
		-- Practice / boss team scaled to the player.
		local bossBoost = kind == "boss" and 1.35 or 0.85
		local team = {}
		for i = 1, Config.TEAM_SIZE do
			local sp = Species.List[((i * 37 + math.floor(os.time() / 60)) % #Species.List) + 1]
			table.insert(team, { speciesId = sp.id, name = sp.name, hp = math.floor(sp.hp * bossBoost), maxHp = math.floor(sp.hp * bossBoost), atk = math.floor(sp.atk * bossBoost), speed = sp.speed, owner = 0 })
		end
		table.insert(battle.fighters, { owner = 0, team = team, powerCooldown = 0, shield = 0, boost = 1 })
	end
	Arena.battles[battle.id] = battle
	Arena.playerBattle[player.UserId] = battle.id
	if opponent then Arena.playerBattle[opponent.UserId] = battle.id end
	-- Move players into the arena stands and stage the fighting dragons.
	Arena.build()
	Arena.spawnStage(battle)
	for i, side in battle.fighters do
		local p = Players:GetPlayerByUserId(side.owner)
		if p and p.Character then
			local root = p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				root.CFrame = CFrame.new(Config.ARENA_CENTER + Vector3.new((i == 1) and -26 or 26, 8, 70))
			end
		end
	end
	sendBattle(battle)
	task.spawn(function() Arena.run(battle) end)
end

function Arena.ability(player: Player, powerId: string): boolean
	local battleId = Arena.playerBattle[player.UserId]
	local battle = battleId and Arena.battles[battleId]
	if not battle or battle.finished then return false end
	local profile = Runtime.profile(player.UserId)
	if not profile then return false end
	local sideIndex = nil
	for i, side in battle.fighters do
		if side.owner == player.UserId then sideIndex = i end
	end
	if not sideIndex then return false end
	local side = battle.fighters[sideIndex]
	if os.clock() < side.powerCooldown then
		Runtime.toast(player, "Ability is recharging.", "bad")
		return false
	end
	local power = Powers.ById[powerId]
	if not power or not table.find(Powers.unlockedFor(profile.dragons), powerId) then return false end
	side.powerCooldown = os.clock() + power.cooldown
	if power.kind == "combat" or power.kind == "both" then
		if powerId == "stone_skin" or powerId == "crystal_ward" or powerId == "tide_shield" then
			side.shield = power.power
		elseif powerId == "verdant_bloom" then
			for _, f in side.team do f.hp = math.min(f.maxHp, f.hp + f.maxHp * power.power) end
		else
			side.boost = 1 + power.power
			for _, f in side.team do
				local other = battle.fighters[sideIndex == 1 and 2 or 1]
				if other and #other.team > 0 then
					local target = other.team[1]
					target.hp -= f.atk * power.power
				end
			end
		end
	end
	Net.send(player, Net.EV.POWER, { powerId = powerId, used = true })
	local stage = Arena.stages[battle.id]
	local sidePos = stage and stage.roots[sideIndex] and stage.roots[sideIndex].Parent and stage.roots[sideIndex].Position or Arena.homeFor(sideIndex)
	sendFx(battle, { kind = "battle_power", powerId = powerId, position = sidePos, side = sideIndex })
	sendBattle(battle)
	return true
end

function Arena.run(battle: Battle)
	while not battle.finished do
		task.wait(Config.BATTLE_TICK)
		if os.time() > battle.endsAt then
			battle.finished = true
			battle.winner = 0
			break
		end
		battle.round += 1
		for i, side in battle.fighters do
			local otherIndex = i == 1 and 2 or 1
			local other = battle.fighters[otherIndex]
			if other then
				local alive = {}
				for _, f in side.team do
					if f.hp > 0 then table.insert(alive, f) end
				end
				local targetAlive = {}
				for _, f in other.team do
					if f.hp > 0 then table.insert(targetAlive, f) end
				end
				if #alive > 0 and #targetAlive > 0 then
					local attacker = alive[(battle.round + i) % #alive + 1]
					local target = targetAlive[(battle.round + i) % #targetAlive + 1]
					local damage = attacker.atk * (0.8 + math.random() * 0.4) * side.boost * (1 - math.min(0.6, other.shield))
					target.hp -= damage
					side.boost = math.max(1, side.boost - 0.05)
					-- Colosseum chase-cam beat: the attacker lunges across the
					-- floor while both clients play an elemental slash + impact
					-- at the defender's position (every Nth round is a big hit).
					local stage = Arena.stages[battle.id]
					local attackerRoot = stage and stage.roots[i]
					local targetRoot = stage and stage.roots[otherIndex]
					if attackerRoot and targetRoot and attackerRoot.Parent and targetRoot.Parent then
						lunge(attackerRoot, stage.homes[i])
					end
					local fromPos = attackerRoot and attackerRoot.Parent and stage.homes[i].Position or Arena.homeFor(i)
					local hitPos = targetRoot and targetRoot.Parent and (targetRoot.Position + Vector3.new(0, 3, 0)) or Arena.homeFor(otherIndex)
					local species = Species.get(attacker.speciesId)
					sendFx(battle, {
						kind = "arena_clash",
						position = hitPos,
						from = fromPos,
						side = i,
						round = battle.round,
						element = species.element,
						speciesId = species.id,
						big = (battle.round % Config.VFX.FX_ARENA_BIG_EVERY == 0),
					})
				end
				if #targetAlive == 0 then
					battle.finished = true
					battle.winner = side.owner
					break
				end
			end
		end
		if battle.winner == nil then
			-- no team alive check
			local alive1, alive2 = false, false
			for _, f in battle.fighters[1].team do if f.hp > 0 then alive1 = true end end
			if battle.fighters[2] then for _, f in battle.fighters[2].team do if f.hp > 0 then alive2 = true end end end
			if not alive1 then battle.finished = true; battle.winner = battle.fighters[2] and battle.fighters[2].owner or 0
			elseif not alive2 then battle.finished = true; battle.winner = battle.fighters[1].owner end
		end
		sendBattle(battle)
	end
	Arena.finish(battle)
end

function Arena.finish(battle: Battle)
	-- Finishing blow: big elemental burst at the losing side's dragon.
	local stage = Arena.stages[battle.id]
	local loserSide = 2
	local winSide: number? = nil
	for i, side in battle.fighters do
		if side.owner ~= 0 and battle.winner == side.owner then winSide = i end
	end
	if winSide then loserSide = winSide == 1 and 2 or 1 end
	local loserRoot = stage and stage.roots[loserSide]
	local winnerLead = winSide and battle.fighters[winSide].team[1] or nil
	sendFx(battle, {
		kind = "arena_finish",
		position = loserRoot and loserRoot.Parent and loserRoot.Position or Arena.homeFor(loserSide),
		element = winnerLead and Species.get(winnerLead.speciesId).element or nil,
		winner = battle.winner,
		loserSide = loserSide,
	})
	Arena.cleanStage(battle.id, 1.6)
	for _, side in battle.fighters do
		if side.owner ~= 0 then
			local player = Players:GetPlayerByUserId(side.owner)
			Arena.playerBattle[side.owner] = nil
			-- A player who walked out forfeits the bout reward.
			local left = battle.leavers ~= nil and battle.leavers[side.owner] == true
			if player and not left then
				local won = battle.winner == side.owner
				local reward = battle.kind == "practice" and Config.PRACTICE_REWARD or Config.PVP_REWARD
				if not won then reward = math.floor(reward * 0.4) end
				Runtime.reward(player, reward, won and "Colosseum victory!" or "Colosseum bout complete")
				Net.send(player, Net.EV.BATTLE_END, { won = won, reward = reward, kind = battle.kind })
			end
		end
	end
	if battle.kind == "egg_duel" and battle.winner and battle.winner > 0 then
		local winnerId = battle.winner :: number
		local loserId = 0
		for _, side in battle.fighters do
			if side.owner ~= 0 and side.owner ~= winnerId then
				loserId = side.owner
				break
			end
		end
		local winnerProf = Runtime.profile(winnerId)
		local loserProf = loserId > 0 and Runtime.profile(loserId) or nil
		if winnerProf and loserProf then
			local bestIdx = bestUnhatchedEggIndex(loserProf)
			if bestIdx then
				local wonEgg = table.remove(loserProf.eggs, bestIdx)
				if wonEgg then
					wonEgg.placed = false
					wonEgg.incubating = false
					wonEgg.readyAt = nil
					Inventory.addEgg(winnerId, {
						uid = wonEgg.uid,
						speciesId = wonEgg.speciesId,
						rarity = wonEgg.rarity,
						sizeClass = wonEgg.sizeClass,
						mutation = wonEgg.mutation,
						mutationRolled = true,
					}, "egg_duel")
					Profiles.markDirty(loserId)
					Profiles.markDirty(winnerId)
					if loserProf.kingdom then
						Kingdoms.rebuild(loserProf.kingdom.plotId)
					end
					Inventory.send(loserProf)
					Inventory.send(winnerProf)
					local winPlr = Players:GetPlayerByUserId(winnerId)
					local losePlr = Players:GetPlayerByUserId(loserId)
					local sp = Species.get(wonEgg.speciesId)
					local wName = winPlr and winPlr.DisplayName or "Champion"
					local lName = losePlr and losePlr.DisplayName or "Rival"
					Net.broadcast(Net.EV.TOAST, {
						text = string.format("%s won the Egg-Stakes Duel and claimed %s's %s %s Egg!", wName, lName, wonEgg.rarity, sp.name),
						kind = "good",
					})
				end
			end
		end
	end
	if battle.conquest then
		Arena.settleConquest(battle)
	end
	Arena.battles[battle.id] = nil
end

function Arena.leave(player: Player)
	local battleId = Arena.playerBattle[player.UserId]
	if battleId then
		local battle = Arena.battles[battleId]
		if battle then
			battle.finished = true
			if battle.conquest then
				-- Forfeit: the ruler who stays wins the conquest.
				local c = battle.conquest
				battle.winner = (player.UserId == c.challenger) and c.defender or c.challenger
			else
				battle.winner = 0
			end
			battle.leavers = battle.leavers or {}
			battle.leavers[player.UserId] = true
		else
			Arena.cleanStage(battleId, 0)
		end
		Arena.playerBattle[player.UserId] = nil
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- Leaving the Colosseum returns you to your own compound when you hold
	-- one; otherwise you land back at the hub gate.
	local profile = Runtime.profile(player.UserId)
	local plotId = profile and profile.kingdom and profile.kingdom.plotId
	local pen = plotId and Kingdoms.penPosition(plotId)
	if root then
		root.CFrame = CFrame.new(pen or Config.ARENA_RETURN)
	end
	Net.send(player, Net.EV.BATTLE_END, { left = true })
end

-- Conquest -------------------------------------------------------------------

function Arena.challenge(player: Player, targetUserId: number): boolean
	local profile = Runtime.profile(player.UserId)
	if not profile or not profile.kingdom then
		Runtime.toast(player, "You need a kingdom to wage conquest.", "bad")
		return false
	end
	if type(targetUserId) ~= "number" or targetUserId == player.UserId then
		Runtime.toast(player, "Choose another ruler to challenge.", "bad")
		return false
	end
	if os.clock() < (Arena.conquestCooldown[player.UserId] or 0) then
		Runtime.toast(player, "Conquest is on cooldown.", "bad")
		return false
	end
	local target = Runtime.profile(targetUserId)
	if not target or not target.kingdom then
		Runtime.toast(player, "That ruler does not hold a kingdom.", "bad")
		return false
	end
	local targetPlayer = Players:GetPlayerByUserId(targetUserId)
	if not targetPlayer then
		Runtime.toast(player, "That ruler is not in this realm right now.", "bad")
		return false
	end
	local id = Util.uid("conquest")
	Arena.conquestChallenges[id] = {
		id = id,
		challenger = player.UserId,
		challengerName = player.DisplayName,
		defender = targetUserId,
		defenderName = targetPlayer.DisplayName,
		expiresAt = os.time() + Config.CONQUEST_TIMEOUT,
	}
	Net.send(targetPlayer, Net.EV.CONQUEST, { action = "challenge", id = id, from = player.DisplayName, expiresAt = os.time() + Config.CONQUEST_TIMEOUT })
	Net.send(player, Net.EV.CONQUEST, { action = "sent", id = id, to = targetPlayer.DisplayName })
	return true
end

function Arena.respond(player: Player, id: string, accept: boolean): boolean
	local challenge = Arena.conquestChallenges[id]
	if not challenge or challenge.defender ~= player.UserId then return false end
	Arena.conquestChallenges[id] = nil
	if os.time() > challenge.expiresAt then
		Runtime.toast(player, "That challenge expired.", "bad")
		return false
	end
	local challenger = Players:GetPlayerByUserId(challenge.challenger)
	if not challenger then
		Runtime.toast(player, "The challenger has left.", "bad")
		return false
	end
	if not accept then
		Net.send(challenger, Net.EV.CONQUEST, { action = "declined", id = id })
		return true
	end
	if Arena.playerBattle[player.UserId] or Arena.playerBattle[challenger.UserId] then
		Runtime.toast(player, "One of the rulers is already in a battle.", "bad")
		return false
	end
	local profile = Runtime.profile(player.UserId)
	local challengerProfile = Runtime.profile(challenger.UserId)
	if not profile or not challengerProfile then return false end
	-- Protected assets: kingdoms never change hands; only bounded rewards.
	local battle: Battle = {
		id = Util.uid("battle"),
		kind = "conquest",
		fighters = {
			{ owner = challenger.UserId, team = teamFighters(challengerProfile), powerCooldown = 0, shield = 0, boost = 1 },
			{ owner = player.UserId, team = teamFighters(profile), powerCooldown = 0, shield = 0, boost = 1 },
		},
		round = 1,
		endsAt = os.time() + Config.BATTLE_MAX_SECONDS,
		finished = false,
		winner = nil,
		conquest = { challenger = challenger.UserId, defender = player.UserId },
	}
	Arena.battles[battle.id] = battle
	Arena.playerBattle[challenger.UserId] = battle.id
	Arena.playerBattle[player.UserId] = battle.id
	Net.send(challenger, Net.EV.CONQUEST, { action = "accepted", id = id, by = player.DisplayName })
	sendBattle(battle)
	task.spawn(function() Arena.run(battle) end)
	return true
end

function Arena.settleConquest(battle: Battle)
	local c = battle.conquest
	if not c then return end
	local winnerId = battle.winner
	local loserId = (winnerId == c.challenger) and c.defender or c.challenger
	if winnerId == 0 or winnerId == nil then
		winnerId = c.defender
		loserId = c.challenger
	end
	local winnerProfile = Runtime.profile(winnerId)
	local loserProfile = Runtime.profile(loserId)
	if winnerProfile then
		winnerProfile.trophies += Config.CONQUEST_TROPHY_WIN
		winnerProfile.conquestWins += 1
		Runtime.addCoins(winnerId, Config.CONQUEST_REWARD_WIN)
		Profiles.markDirty(winnerId)
	end
	if loserProfile then
		loserProfile.trophies = math.max(0, loserProfile.trophies - Config.CONQUEST_TROPHY_LOSS)
		loserProfile.conquestLosses += 1
		Runtime.addCoins(loserId, Config.CONQUEST_REWARD_LOSS)
		Profiles.markDirty(loserId)
	end
	Arena.conquestCooldown[c.challenger] = os.clock() + Config.CONQUEST_COOLDOWN
	Arena.conquestCooldown[c.defender] = os.clock() + Config.CONQUEST_COOLDOWN
	for _, userId in { c.challenger, c.defender } do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			Net.send(player, Net.EV.CONQUEST, {
				action = "settled",
				won = userId == winnerId,
				trophy = userId == winnerId and Config.CONQUEST_TROPHY_WIN or -Config.CONQUEST_TROPHY_LOSS,
				coins = userId == winnerId and Config.CONQUEST_REWARD_WIN or Config.CONQUEST_REWARD_LOSS,
			})
		end
	end
end

function Arena.tick()
	-- expire challenges
	for id, c in pairs(Arena.conquestChallenges) do
		if os.time() > c.expiresAt then
			Arena.conquestChallenges[id] = nil
			local challenger = Players:GetPlayerByUserId(c.challenger)
			if challenger then Net.send(challenger, Net.EV.CONQUEST, { action = "expired", id = id }) end
		end
	end
end

-- Clear per-player state when a player leaves the server.
function Arena.releasePlayer(userId: number)
	Arena.playerBattle[userId] = nil
	Arena.conquestCooldown[userId] = nil
	local queued = table.find(Arena.queue, userId)
	if queued then table.remove(Arena.queue, queued) end
	local duelQueued = table.find(Arena.eggDuelQueue, userId)
	if duelQueued then table.remove(Arena.eggDuelQueue, duelQueued) end
end

return Arena
