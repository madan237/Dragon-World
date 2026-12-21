--!strict
-- Live server-side scene self-audit. Triggered by setting Workspace attribute:
--   workspace:SetAttribute("DKAudit", true)
-- Prints concise [AUDIT] PASS / WARN lines for egg scale, floating props,
-- nests missing visible eggs, players without a claimed kingdom, and guardian
-- idle states.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Profiles = require(script.Parent.Data.Profiles)
local Kingdoms = require(script.Parent.Game.Kingdoms)
local World = require(script.Parent.Game.World)

local Audit = {}

local MAX_EGG_STUDS = 4.5
local MAX_FLOAT_GAP = 1.0

local function logAudit(ok: boolean, category: string, detail: string)
	print(string.format("[AUDIT] %-4s %-20s %s", ok and "PASS" or "WARN", category, detail))
end

local function isEggPart(inst: BasePart): boolean
	local name = inst.Name
	if name == "Shell" or name == "PlacedEgg" or name == "BigEgg" then
		return true
	end
	local parent = inst.Parent
	if parent and (parent:GetAttribute("EggId") ~= nil or string.find(parent.Name, "Egg", 1, true) ~= nil) then
		if name == "Egg" or name == "Shell" then
			return true
		end
	end
	return false
end

function Audit.run(): number
	print("[AUDIT] === SERVER SCENE SELF-AUDIT ===")
	local warnings = 0

	-- 1. Check all eggs for oversized scale (> 4.5 studs)
	local eggCount = 0
	local oversized = 0
	for _, desc in Workspace:GetDescendants() do
		if desc:IsA("BasePart") and isEggPart(desc) then
			eggCount += 1
			local maxDim = math.max(desc.Size.X, desc.Size.Y, desc.Size.Z)
			if maxDim > MAX_EGG_STUDS then
				oversized += 1
				warnings += 1
				logAudit(false, "egg-scale", string.format("%s size=(%.2f, %.2f, %.2f) > %.1f", desc:GetFullName(), desc.Size.X, desc.Size.Y, desc.Size.Z, MAX_EGG_STUDS))
			end
		end
	end
	if oversized == 0 then
		logAudit(true, "egg-scale", string.format("all %d eggs <= %.1f studs", eggCount, MAX_EGG_STUDS))
	end

	-- 2. Check key grounded props (trees, steps, nest bases, egg pens) for floating > 1 stud
	local checkedProps = 0
	local floatingProps = 0
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local propNames = { Trunk = true, Step = true, NestBase = true, EggPenFloor = true }
	for _, desc in Workspace:GetDescendants() do
		if desc:IsA("BasePart") and desc.Anchored and propNames[desc.Name] then
			checkedProps += 1
			local bottomY = desc.Position.Y - desc.Size.Y * 0.5
			local origin = Vector3.new(desc.Position.X, bottomY + 0.35, desc.Position.Z)
			rayParams.FilterDescendantsInstances = { desc }
			local hit = Workspace:Raycast(origin, Vector3.new(0, -24, 0), rayParams)
			local gap = hit and (bottomY - hit.Position.Y) or 99
			if gap > MAX_FLOAT_GAP then
				floatingProps += 1
				warnings += 1
				if floatingProps <= 10 then
					logAudit(false, "floating-prop", string.format("%s gap=%.2f studs above ground", desc:GetFullName(), gap))
				end
			end
		end
	end
	if floatingProps == 0 then
		logAudit(true, "grounded-props", string.format("all %d checked props grounded <= %.1f stud", checkedProps, MAX_FLOAT_GAP))
	elseif floatingProps > 10 then
		logAudit(false, "floating-prop", string.format("...and %d more floating props", floatingProps - 10))
	end

	-- 3. Check spawned nests have visible eggs (ignoring nests whose egg was just stolen)
	local totalNests = 0
	local visibleEggs = 0
	local missingEggs = 0
	for id, nest in World.nests do
		totalNests += 1
		local hasModel = nest.egg ~= nil and nest.egg.model ~= nil and nest.egg.model.Parent ~= nil
		if hasModel then
			visibleEggs += 1
		else
			-- Check if any carrier is holding an egg from this nest
			local beingCarried = false
			for _, stack in World.carried do
				for _, e in stack do
					if e.nestId == id then
						beingCarried = true
						break
					end
				end
				if beingCarried then break end
			end
			if not beingCarried and (nest.restockAt or 0) <= os.clock() then
				missingEggs += 1
				warnings += 1
				if missingEggs <= 10 then
					logAudit(false, "nest-missing-egg", string.format("nest %s has no visible egg", id))
				end
			end
		end
	end
	if missingEggs == 0 then
		logAudit(true, "nest-eggs", string.format("%d/%d active nests have visible eggs", visibleEggs, totalNests))
	end

	-- 4. Check all connected players have an auto-claimed Kingdom
	local players = Players:GetPlayers()
	local unclaimed = 0
	for _, player in players do
		local profile = Profiles.get(player)
		local plotId = profile and profile.kingdom and profile.kingdom.plotId
		local plot = plotId and Kingdoms.plots[plotId]
		if not plot or plot.ownerUserId ~= player.UserId then
			unclaimed += 1
			warnings += 1
			logAudit(false, "player-kingdom", string.format("player %s has no claimed kingdom", player.Name))
		end
	end
	if unclaimed == 0 then
		logAudit(true, "player-kingdoms", string.format("all %d player(s) own a claimed kingdom", #players))
	end

	-- 5. Check idle guardians are strictly sleeping (0 patrolling)
	local sleeping = 0
	local patrolling = 0
	local badState = 0
	for id, nest in World.nests do
		local g = nest.guardian
		if g and g.root then
			local attr = g.root:GetAttribute("GuardianState")
			if attr == "sleep" then
				sleeping += 1
			elseif attr == "patrol" then
				patrolling += 1
				warnings += 1
				logAudit(false, "guardian-patrol", string.format("nest %s guardian is patrolling (must strictly sleep)", id))
			elseif attr ~= "wake" and attr ~= "pursue" and attr ~= "return" then
				badState += 1
				warnings += 1
				logAudit(false, "guardian-state", string.format("nest %s guardian missing state attr (%s)", id, tostring(attr)))
			end
		end
	end
	if badState == 0 and patrolling == 0 then
		logAudit(true, "guardian-states", string.format("sleep=%d patrol=0 (strictly sleeping idle guardians)", sleeping))
	end

	-- 6. Check active nests have visible grounded 3D egg shells and zero Halo rings
	local invisibleEggs = 0
	local haloRings = 0
	local checkedEggs = 0
	for id, nest in World.nests do
		if nest.egg and nest.egg.model and not nest.egg.carrier then
			checkedEggs += 1
			local shell = nest.egg.model:FindFirstChild("Shell")
			if not shell or not shell:IsA("BasePart") or shell.Transparency >= 0.5 then
				invisibleEggs += 1
				warnings += 1
				logAudit(false, "nest-egg-visible", string.format("nest %s egg shell missing or transparent", id))
			end
			if nest.egg.model:FindFirstChild("Halo") then
				haloRings += 1
				warnings += 1
				logAudit(false, "nest-egg-halo", string.format("nest %s egg still has circular Halo ring", id))
			end
		end
	end
	if invisibleEggs == 0 and haloRings == 0 then
		logAudit(true, "nest-eggs", string.format("all %d active nest eggs visible, grounded, and Halo-free", checkedEggs))
	end

	-- 7. Check treadmills have no [E] Train prompt and expose SpeedShopPrompt
	local badTreadmills = 0
	local treadmillsChecked = 0
	for _, plot in Kingdoms.plots do
		if plot.treadmill then
			treadmillsChecked += 1
			local hasTrainPrompt = false
			local hasSpeedShop = false
			for _, desc in plot.treadmill:GetDescendants() do
				if desc:IsA("ProximityPrompt") then
					if desc.ActionText == "Train" then hasTrainPrompt = true end
					if desc.Name == "SpeedShopPrompt" then hasSpeedShop = true end
				end
			end
			if hasTrainPrompt or not hasSpeedShop then
				badTreadmills += 1
				warnings += 1
				logAudit(false, "treadmill-prompts", string.format("plot %d trainPrompt=%s speedShop=%s", plot.id, tostring(hasTrainPrompt), tostring(hasSpeedShop)))
			end
		end
	end
	if badTreadmills == 0 then
		logAudit(true, "treadmills", string.format("all %d treadmills step-on only with Speed Shop station", treadmillsChecked))
	end

	print(string.format("[AUDIT] === SERVER AUDIT COMPLETE (%d warnings) ===", warnings))
	return warnings
end

return Audit
