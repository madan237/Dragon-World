--!strict
-- The Secret Divine Realm: a separate world that opens on a timer, holds a
-- strictly limited number of Divine eggs per event, and is guarded by elite
-- guardians. Each player may enter an event once, and eggs are removed from the
-- event pool the moment they are taken, so rejoining cannot farm them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Families = require(Shared.Families)
local Species = require(Shared.Species)
local Net = require(Shared.Net)
local Build = require(script.Parent.Parent.World.Build)
local Models = require(Shared.Models)
local Runtime = require(script.Parent.Runtime)
local Inventory = require(script.Parent.Inventory)

local Divine = {}

Divine.built = false
Divine.open = false
Divine.eventIndex = 0
Divine.closesAt = 0
Divine.opensAt = 0
Divine.eggs = {} :: { any }
Divine.entries = {} :: { [number]: number }
Divine.inside = {} :: { [number]: boolean }
Divine.carried = {} :: { [number]: any }
Divine.guardian = nil :: any
Divine.folder = nil :: Folder?

local CENTER = Config.DIVINE_REALM_CENTER
local RETURN_SPOT = Vector3.new(0, 906, 35984)
local EGG_SPOTS = {
	Vector3.new(-58, 906, 36014),
	Vector3.new(46, 906, 36022),
	Vector3.new(0, 906, 36042),
	Vector3.new(28, 906, 35994),
}

function Divine.build()
	if Divine.built then return end
	Divine.built = true
	local existing = Workspace:FindFirstChild("DK_DivineRealm")
	if existing then existing:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "DK_DivineRealm"
	folder.Parent = Workspace
	Divine.folder = folder
	-- Floating astral island.
	Build.ball(folder, CFrame.new(CENTER), Vector3.new(230, 40, 200), Color3.fromRGB(86, 78, 118), Enum.Material.Slate)
	Build.ball(folder, CFrame.new(CENTER + Vector3.new(0, 6, 0)), Vector3.new(210, 10, 180), Color3.fromRGB(206, 198, 230), Enum.Material.Marble)
	Build.cyl(folder, CFrame.new(CENTER + Vector3.new(0, 9, 0)), 2, 150, Color3.fromRGB(240, 236, 255), Enum.Material.Marble)
	for i = 0, 15 do
		local a = i / 16 * math.pi * 2
		local r = 96 + (i % 3) * 10
		local p = CENTER + Vector3.new(math.cos(a) * r, 8, math.sin(a) * r)
		Build.cyl(folder, CFrame.new(p + Vector3.new(0, 10, 0)), 22, 3.2, Color3.fromRGB(178, 168, 214), Enum.Material.Glass)
		local accent = (i % 2 == 0) and Color3.fromRGB(255, 240, 166) or Color3.fromRGB(169, 139, 255)
		-- Sculpted astral crystal crowning each halo pillar.
		local crystal = Models.place("crystal", folder, p + Vector3.new(0, 20.5, 0), 12, a, Models.tintFor(accent, 0.55))
		if crystal then
			crystal.Name = "HaloCrystal"
		else
			Build.ball(folder, CFrame.new(p + Vector3.new(0, 23, 0)), Vector3.new(3.2, 4.4, 3.2), accent, Enum.Material.Glass)
		end
		Build.glow(folder, CFrame.new(p + Vector3.new(0, 30, 0)), Vector3.new(1.8, 1.8, 1.8), accent)
	end
	-- Central halo.
	local ring = Instance.new("Folder")
	ring.Name = "Halo"
	ring.Parent = folder
	for i = 0, 23 do
		local a = i / 24 * math.pi * 2
		Build.part({ size = Vector3.new(1.6, 1.6, 7), cf = CFrame.new(CENTER + Vector3.new(math.cos(a) * 30, 32, math.sin(a) * 30)) * CFrame.Angles(0, -a, 0), color = Color3.fromRGB(255, 240, 166), material = Enum.Material.Neon }, ring)
	end
	-- Return portal, flanked by two sculpted astral spires.
	local portal = Build.cyl(folder, CFrame.new(RETURN_SPOT + Vector3.new(0, 6, 0)), 10, 12, Color3.fromRGB(169, 139, 255), Enum.Material.ForceField)
	portal.Transparency = 0.15
	portal.Name = "ReturnPortal"
	for side = -1, 1, 2 do
		local spirePos = RETURN_SPOT + Vector3.new(side * 9.5, 0, 0)
		local spire = Models.place("crystal", folder, spirePos, 15, side * 0.4, Models.tintFor(Color3.fromRGB(169, 139, 255), 0.5))
		if spire then
			spire.Name = "AstralSpire"
		else
			Build.cyl(folder, CFrame.new(spirePos + Vector3.new(0, 7.5, 0)), 15, 2.6, Color3.fromRGB(178, 168, 214), Enum.Material.Glass)
		end
		Build.glow(folder, CFrame.new(spirePos + Vector3.new(0, 17, 0)), Vector3.new(1.8, 1.8, 1.8), Color3.fromRGB(255, 240, 166))
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Return"
	prompt.ObjectText = "Astral Gate"
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 16
	prompt.Parent = portal
	prompt.Triggered:Connect(function(player)
		Divine.leave(player)
	end)
	-- Pedestals for eggs.
	for _, spot in EGG_SPOTS do
		Build.cyl(folder, CFrame.new(spot + Vector3.new(0, 1.4, 0)), 2.8, 9, Color3.fromRGB(210, 202, 232), Enum.Material.Marble)
		Build.glow(folder, CFrame.new(spot + Vector3.new(0, 4.6, 0)), Vector3.new(1.2, 1.2, 1.2), Color3.fromRGB(255, 240, 166))
	end
	-- Elite guardian marker.
	local gRoot = Build.part({ name = "DivineGuardianRoot", size = Vector3.new(6, 6, 6), cf = CFrame.new(CENTER + Vector3.new(0, 14, 0)), color = Color3.new(1, 1, 1), transparency = 1 }, folder)
	gRoot.CanCollide = false
	gRoot.CanQuery = false
	Divine.guardian = {
		root = gRoot,
		home = CENTER + Vector3.new(0, 10, 0),
		target = nil,
		speed = Config.DIVINE_GUARDIAN_SPEED,
		stunUntil = 0,
		state = "sleep",
	}
end

function Divine.schedule()
	Divine.opensAt = os.clock() + Config.DIVINE_FIRST_DELAY
	Divine.closesAt = 0
end

function Divine.startEvent()
	Divine.eventIndex += 1
	Divine.open = true
	Divine.closesAt = os.clock() + Config.DIVINE_DURATION
	Divine.eggs = {}
	Divine.entries = {}
	Divine.carried = {}
	Divine.inside = {}
	Divine.build()
	-- Fill the limited pool with distinct Divine species.
	local pool = {}
	for _, family in Families.Divine do
		table.insert(pool, Species.forFamily(family.id)[1])
	end
	for i = 1, math.min(Config.DIVINE_EGG_COUNT, #pool) do
		local sp = pool[((i - 1 + Divine.eventIndex) % #pool) + 1]
		local spot = EGG_SPOTS[i]
		local model = Instance.new("Model")
		model.Name = "DivineEgg_" .. i
		model.Parent = Divine.folder
		local design = require(Shared.Eggs).design(sp.id)
		local sculpted = Models.egg(model, spot + Vector3.new(0, 2.8, 0), 6.8, Models.tintFor(design.shellColor, 0.4), false)
		if sculpted then
			sculpted.Name = "DivineEggShell"
			Build.glow(model, CFrame.new(spot + Vector3.new(0, 9.8, 0)), Vector3.new(2, 2, 2), design.accentColor)
		else
			Build.ball(model, CFrame.new(spot + Vector3.new(0, 5, 0)), Vector3.new(4.6, 6, 4.6), design.shellColor, Enum.Material.Marble)
			Build.ball(model, CFrame.new(spot + Vector3.new(0, 7.6, 0)), Vector3.new(4.8, 1.4, 4.8), design.bandColor, Enum.Material.Neon)
			Build.glow(model, CFrame.new(spot + Vector3.new(0, 9, 0)), Vector3.new(2, 2, 2), design.accentColor)
		end
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Take Divine Egg"
		prompt.ObjectText = sp.name
		prompt.HoldDuration = 1.2
		prompt.MaxActivationDistance = 14
		prompt.Parent = model:FindFirstChildWhichIsA("BasePart")
		local egg = { index = i, speciesId = sp.id, spot = spot, model = model, taken = false, carrier = nil }
		table.insert(Divine.eggs, egg)
		prompt.Triggered:Connect(function(player)
			Divine.take(player, egg)
		end)
	end
	Net.broadcast(Net.EV.DIVINE, { open = true, eventIndex = Divine.eventIndex, closesAt = Divine.closesAt, remaining = #Divine.eggs })
end

function Divine.endEvent()
	Divine.open = false
	for userId in Divine.carried do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			Runtime.toast(player, "The Divine Realm fades. Your egg slips into the astral sea.", "bad")
		end
	end
	Divine.carried = {}
	for userId in Divine.inside do
		local player = Players:GetPlayerByUserId(userId)
		if player then Divine.toHub(player) end
	end
	Divine.inside = {}
	for _, egg in Divine.eggs do
		if egg.model then egg.model:Destroy() end
	end
	Divine.eggs = {}
	if Divine.guardian then
		Divine.guardian.target = nil
		Divine.guardian.state = "sleep"
		Divine.guardian.root.CFrame = CFrame.new(Divine.guardian.home)
	end
	Net.broadcast(Net.EV.DIVINE, { open = false, eventIndex = Divine.eventIndex })
	Divine.opensAt = os.clock() + Config.DIVINE_INTERVAL
end

function Divine.enter(player: Player): boolean
	if not Divine.open then
		Runtime.toast(player, "The Divine Realm is sealed. It opens again soon.", "bad")
		return false
	end
	if Divine.entries[player.UserId] == Divine.eventIndex then
		Runtime.toast(player, "You have already entered this Divine event.", "bad")
		return false
	end
	local profile = Runtime.profile(player.UserId)
	if not profile or #profile.dragons < Config.DIVINE_MIN_DRAGONS then
		Runtime.toast(player, "The realm rejects you. Raise " .. Config.DIVINE_MIN_DRAGONS .. " dragons first.", "bad")
		return false
	end
	Divine.entries[player.UserId] = Divine.eventIndex
	Divine.inside[player.UserId] = true
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CFrame = CFrame.new(RETURN_SPOT + Vector3.new(6, 8, 10))
		-- Arrival reveal: the client opens a tear, floods gold light in and
		-- plays the power stinger. Purely cosmetic, sent to the visitor only.
		Net.send(player, Net.EV.FX, { kind = "divine_reveal", position = root.Position })
	end
	Runtime.toast(player, "You step into the Secret Divine Realm.", "good")
	return true
end

function Divine.leave(player: Player)
	local egg = Divine.carried[player.UserId]
	Divine.carried[player.UserId] = nil
	if egg then
		egg.carried = nil
		egg.carrier = nil
		-- Secured by leaving with it: it is added to the inventory.
		Inventory.addEgg(player.UserId, { speciesId = egg.speciesId, rarity = "Divine", sizeClass = "Titan" }, "divine")
		Runtime.toast(player, "A Divine egg hums in your satchel.", "good")
	end
	Divine.toHub(player)
end

function Divine.toHub(player: Player)
	Divine.inside[player.UserId] = nil
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CFrame = CFrame.new(Config.SPAWN + Vector3.new(0, 4, 0))
	end
end

function Divine.take(player: Player, egg: any)
	if egg.taken or not Divine.open then return end
	if Divine.carried[player.UserId] then
		Runtime.toast(player, "You already carry a Divine egg.", "bad")
		return
	end
	egg.taken = true
	egg.carrier = player.UserId
	Divine.carried[player.UserId] = egg
	Divine.entries[player.UserId] = Divine.eventIndex
	if egg.model then
		for _, d in egg.model:GetDescendants() do
			if d:IsA("ProximityPrompt") then d.Enabled = false end
		end
	end
	if Divine.guardian then
		Divine.guardian.target = player.UserId
		Divine.guardian.state = "pursue"
	end
	Net.broadcast(Net.EV.DIVINE, { open = true, eventIndex = Divine.eventIndex, closesAt = Divine.closesAt, remaining = #Divine.eggs - 1 })
	Runtime.toast(player, "The guardian wakes. Reach the Astral Gate!", "bad")
end

function Divine.tick()
	local t = os.clock()
	if Divine.open and t >= Divine.closesAt then
		Divine.endEvent()
	elseif not Divine.open and t >= Divine.opensAt and Divine.opensAt > 0 then
		Divine.startEvent()
	end
	if not Divine.open then return end
	local g = Divine.guardian
	if not g then return end
	for userId, egg in pairs(Divine.carried) do
		local player = Players:GetPlayerByUserId(userId)
		local char = player and player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not player then
			-- Carrier disconnected: put the egg back on its pedestal.
			Divine.carried[userId] = nil
			egg.taken = false
			egg.carrier = nil
			if egg.model then
				egg.model:PivotTo(CFrame.new(egg.spot + Vector3.new(0, 5, 0)))
				for _, d in egg.model:GetDescendants() do
					if d:IsA("ProximityPrompt") then d.Enabled = true end
				end
			end
		elseif root then
			egg.model:PivotTo(root.CFrame * CFrame.new(0, 4, -3))
			if g.target == userId then
				local delta = root.Position - g.root.Position
				local dist = delta.Magnitude
				if t > g.stunUntil and dist > 1 then
					local step = math.min(g.speed * 0.1, dist)
					g.root.CFrame = CFrame.lookAt(g.root.Position + delta.Unit * step, root.Position)
				end
				if dist < 8 and t > g.stunUntil then
					-- Caught: the egg returns to its pedestal for another player.
					Divine.carried[userId] = nil
					egg.taken = false
					egg.carrier = nil
					egg.model:PivotTo(CFrame.new(egg.spot + Vector3.new(0, 5, 0)))
					for _, d in egg.model:GetDescendants() do
						if d:IsA("ProximityPrompt") then d.Enabled = true end
					end
					g.target = nil
					g.state = "sleep"
					g.root.CFrame = CFrame.new(g.home)
					Runtime.toast(player, "The elite guardian reclaims the egg.", "bad")
					Divine.toHub(player)
				end
				if dist > Config.DIVINE_GUARDIAN_TERRITORY * 2 then
					g.target = nil
					g.state = "sleep"
				end
			end
		end
	end
end

return Divine
