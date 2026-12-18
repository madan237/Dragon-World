--!strict
-- Dragon Colosseum and Kingdom Conquest. Battles are server-authoritative:
-- the client only sends ability requests; damage, cooldowns, rewards and
-- conquest settlements are computed here. Kingdom assets are never traded.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Species = require(Shared.Species)
local Powers = require(Shared.Powers)
local Util = require(Shared.Util)
local Net = require(Shared.Net)
local Build = require(script.Parent.Parent.World.Build)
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
Arena.playerBattle = {} :: { [number]: string }
Arena.queue = {} :: { number }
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
	local floor = Build.cyl(folder, CFrame.new(c), 8, 180, Color3.fromRGB(198, 164, 112), Enum.Material.Sandstone)
	floor.CanCollide = true
	floor.CanQuery = true
	Build.cyl(folder, CFrame.new(c + Vector3.new(0, -3, 0)), 12, 220, Color3.fromRGB(120, 102, 84), Enum.Material.Rock)
	for i = 0, 15 do
		local a = i / 16 * math.pi * 2
		local p = c + Vector3.new(math.cos(a) * 92, 0, math.sin(a) * 92)
		Build.cyl(folder, CFrame.new(p + Vector3.new(0, 7, 0)), 14, 8, Color3.fromRGB(170, 152, 128), Enum.Material.Marble)
		Build.glow(folder, CFrame.new(p + Vector3.new(0, 15, 0)), Vector3.new(2, 2, 2), (i % 2 == 0) and Color3.fromRGB(245, 196, 81) or Color3.fromRGB(177, 140, 255))
	end
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2 + 0.26
		local p = c + Vector3.new(math.cos(a) * 74, 0, math.sin(a) * 74)
		Build.box(folder, CFrame.new(p + Vector3.new(0, 4, 0)) * CFrame.Angles(0, -a, 0), Vector3.new(16, 8, 5), Color3.fromRGB(120, 96, 76), Enum.Material.WoodPlanks)
	end
	-- Throne dais with the Colosseum crown.
	Build.cyl(folder, CFrame.new(c + Vector3.new(0, 2, -70)), 6, 40, Color3.fromRGB(140, 120, 96), Enum.Material.Marble)
	Build.cyl(folder, CFrame.new(c + Vector3.new(0, 8, -70)), 8, 12, Color3.fromRGB(196, 176, 140), Enum.Material.Marble)
	Build.ball(folder, CFrame.new(c + Vector3.new(0, 16, -70)), Vector3.new(8, 6, 8), Color3.fromRGB(245, 196, 81), Enum.Material.Neon)
	Build.sign(folder, CFrame.new(c + Vector3.new(0, 24, -70)), Vector2.new(34, 5), "THE DRAGON COLOSSEUM", Color3.fromRGB(42, 36, 34), Color3.fromRGB(245, 196, 81))
	-- Return portal.
	local returnPart = Build.cyl(folder, CFrame.new(c + Vector3.new(0, 6, 96)), 10, 14, Color3.fromRGB(56, 239, 210), Enum.Material.ForceField)
	returnPart.Transparency = 0.2
	returnPart.CanCollide = false
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Return to Kingdom"
	prompt.ObjectText = "Waygate"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 14
	prompt.Parent = returnPart
	prompt.Triggered:Connect(function(player)
		Arena.leave(player)
	end)
end

function Arena.stageFighter(speciesId: string, position: Vector3, facing: Vector3): Model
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
	-- Move players into the arena stands.
	Arena.build()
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
					-- Colosseum clash VFX: alternating gold / violet rings and bursts
					-- around the arena floor so the stands see every exchange.
					local angle = (battle.round * 1.7) + i * math.pi
					local fxPos = Config.ARENA_CENTER + Vector3.new(math.cos(angle) * 26, 6, math.sin(angle) * 26)
					for _, viewSide in battle.fighters do
						local viewer = viewSide.owner ~= 0 and Players:GetPlayerByUserId(viewSide.owner) or nil
						if viewer then
							Net.send(viewer, Net.EV.FX, {
								kind = "arena_clash",
								position = fxPos,
								side = i,
								round = battle.round,
							})
						end
					end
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
		end
		Arena.playerBattle[player.UserId] = nil
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CFrame = CFrame.new(Config.ARENA_RETURN)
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
end

return Arena
