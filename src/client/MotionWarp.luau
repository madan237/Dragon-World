--!strict
-- Client-side animation motion warping + native IKControl head/jaw tracking.
-- Syncs `AnimationTrack:GetMarkerReachedSignal("WarpStart")` to smoothly warp
-- a rig's root CFrame toward a target position within clamped distance limits,
-- and configures native `IKControl` for guardian head/jaw look-at tracking.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local MotionWarp = {}

export type WarpOptions = {
	minDistance: number?,
	maxDistance: number?,
	stopOffset: number?,
	duration: number?,
	preserveY: boolean?,
	faceTarget: boolean?,
	easingStyle: Enum.EasingStyle?,
	easingDirection: Enum.EasingDirection?,
}

export type LookIKOptions = {
	endEffectorName: string?,
	chainRootName: string?,
	weight: number?,
	smoothTime: number?,
	priority: number?,
	blendInSeconds: number?,
}

export type LookIKHandle = {
	control: IKControl?,
	setTarget: (newTarget: Instance?) -> (),
	setWeight: (weight: number, blendSeconds: number?) -> (),
	detach: (blendOutSeconds: number?) -> (),
}

export type WarpBinding = {
	disconnect: () -> (),
	cancel: () -> (),
}

local DEFAULT_MIN_DISTANCE = 1.5
local DEFAULT_MAX_DISTANCE = 22
local DEFAULT_STOP_OFFSET = 3.5
local DEFAULT_DURATION = 0.28

local function findRootPart(rig: Model): BasePart?
	if rig.PrimaryPart then
		return rig.PrimaryPart
	end
	local hrp = rig:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	local root = rig:FindFirstChild("Root")
	if root and root:IsA("BasePart") then
		return root
	end
	return rig:FindFirstChildWhichIsA("BasePart")
end

local function findRigController(rig: Model): Instance?
	local hum = rig:FindFirstChildOfClass("Humanoid")
	if hum then return hum end
	local ac = rig:FindFirstChildOfClass("AnimationController")
	if ac then return ac end
	return nil
end

local function findPartByNames(rig: Model, names: { string }): BasePart?
	for _, name in names do
		local found = rig:FindFirstChild(name, true)
		if found and found:IsA("BasePart") then
			return found
		end
	end
	return nil
end

local function resolveTargetPosition(target: Vector3 | BasePart | Model | (() -> Vector3?)): Vector3?
	if typeof(target) == "Vector3" then
		return target
	elseif typeof(target) == "function" then
		return (target :: () -> Vector3?)()
	elseif typeof(target) == "Instance" then
		if target:IsA("BasePart") then
			return target.Position
		elseif target:IsA("Model") then
			return target:GetPivot().Position
		end
	end
	return nil
end

-- Smoothly warps `rig`'s root CFrame toward `targetPosition` within clamped
-- min/max distance limits. Returns a cancel function.
function MotionWarp.warpTo(rig: Model, targetPosition: Vector3, options: WarpOptions?): () -> ()
	local root = findRootPart(rig)
	if not root then
		return function() end
	end

	local opts = options or {}
	local minDist = opts.minDistance or DEFAULT_MIN_DISTANCE
	local maxDist = opts.maxDistance or DEFAULT_MAX_DISTANCE
	local stopOffset = opts.stopOffset or DEFAULT_STOP_OFFSET
	local duration = math.max(0.05, opts.duration or DEFAULT_DURATION)
	local preserveY = if opts.preserveY ~= nil then opts.preserveY else true
	local faceTarget = if opts.faceTarget ~= nil then opts.faceTarget else true

	local startCF = root.CFrame
	local startPos = startCF.Position
	local rawTarget = if preserveY
		then Vector3.new(targetPosition.X, startPos.Y, targetPosition.Z)
		else targetPosition

	local delta = rawTarget - startPos
	local dist = delta.Magnitude
	if dist < 0.05 then
		return function() end
	end

	local desiredTravel = math.max(0, dist - stopOffset)
	if desiredTravel < minDist then
		return function() end
	end
	local clampedTravel = math.min(desiredTravel, maxDist)
	local dir = delta.Unit
	local endPos = startPos + dir * clampedTravel

	local endCF: CFrame
	if faceTarget then
		local lookAt = Vector3.new(rawTarget.X, endPos.Y, rawTarget.Z)
		if (lookAt - endPos).Magnitude > 0.05 then
			endCF = CFrame.lookAt(endPos, lookAt)
		else
			endCF = CFrame.new(endPos) * (startCF - startCF.Position)
		end
	else
		endCF = CFrame.new(endPos) * (startCF - startCF.Position)
	end

	local elapsed = 0
	local cancelled = false
	local style = opts.easingStyle or Enum.EasingStyle.Quad
	local direction = opts.easingDirection or Enum.EasingDirection.Out

	local conn: RBXScriptConnection? = nil
	conn = RunService.Heartbeat:Connect(function(dt: number)
		if cancelled or not root.Parent then
			if conn then conn:Disconnect() end
			return
		end
		elapsed += dt
		local rawAlpha = math.clamp(elapsed / duration, 0, 1)
		local alpha = TweenService:GetValue(rawAlpha, style, direction)
		root.CFrame = startCF:Lerp(endCF, alpha)
		if rawAlpha >= 1 and conn then
			conn:Disconnect()
			conn = nil
		end
	end)

	return function()
		cancelled = true
		if conn then
			conn:Disconnect()
			conn = nil
		end
	end
end

-- Syncs `AnimationTrack:GetMarkerReachedSignal("WarpStart")` to smoothly warp
-- a rig's root CFrame toward a target position within clamped distance limits.
-- Also stops early if a `"WarpEnd"` marker is reached or the track stops.
function MotionWarp.bind(
	track: AnimationTrack,
	rig: Model,
	target: Vector3 | BasePart | Model | (() -> Vector3?),
	options: WarpOptions?
): WarpBinding
	local activeCancel: (() -> ())? = nil
	local connections: { RBXScriptConnection } = {}

	local function cancelActive()
		if activeCancel then
			activeCancel()
			activeCancel = nil
		end
	end

	local startConn = track:GetMarkerReachedSignal("WarpStart"):Connect(function()
		cancelActive()
		local pos = resolveTargetPosition(target)
		if pos then
			activeCancel = MotionWarp.warpTo(rig, pos, options)
		end
	end)
	table.insert(connections, startConn)

	local endConn = track:GetMarkerReachedSignal("WarpEnd"):Connect(function()
		cancelActive()
	end)
	table.insert(connections, endConn)

	local stopConn = track.Stopped:Connect(function()
		cancelActive()
	end)
	table.insert(connections, stopConn)

	return {
		cancel = cancelActive,
		disconnect = function()
			cancelActive()
			for _, conn in connections do
				conn:Disconnect()
			end
			table.clear(connections)
		end,
	}
end

-- Configures native `IKControl` for guardian head/jaw look-at tracking during
-- lunges. Safely resolves Head/Jaw end effectors and Neck/Torso chain roots.
function MotionWarp.attachLookIK(rig: Model, target: Instance?, options: LookIKOptions?): LookIKHandle
	local opts = options or {}
	local controller = findRigController(rig)
	local endEffectorNames = if opts.endEffectorName
		then { opts.endEffectorName, "Head", "Jaw", "UpperJaw", "DragonHead" }
		else { "Head", "Jaw", "UpperJaw", "DragonHead" }
	local chainRootNames = if opts.chainRootName
		then { opts.chainRootName, "Neck", "UpperTorso", "Torso", "HumanoidRootPart" }
		else { "Neck", "UpperTorso", "Torso", "HumanoidRootPart" }

	local endEffector = findPartByNames(rig, endEffectorNames)
	local chainRoot = findPartByNames(rig, chainRootNames)

	local ik: IKControl? = nil
	if controller and endEffector and chainRoot then
		local existing = controller:FindFirstChild("DK_LungeLookIK")
		if existing and existing:IsA("IKControl") then
			ik = existing
		else
			local created = Instance.new("IKControl")
			created.Name = "DK_LungeLookIK"
			created.Parent = controller
			ik = created
		end
	end

	if ik then
		ik.Type = Enum.IKControlType.LookAt
		ik.EndEffector = endEffector
		ik.ChainRoot = chainRoot
		ik.Target = target
		ik.SmoothTime = opts.smoothTime or 0.08
		ik.Priority = opts.priority or 10
		ik.Enabled = true

		local targetWeight = math.clamp(opts.weight or 0.85, 0, 1)
		local blendIn = opts.blendInSeconds or 0.12
		if blendIn > 0 then
			ik.Weight = 0
			TweenService:Create(
				ik,
				TweenInfo.new(blendIn, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Weight = targetWeight }
			):Play()
		else
			ik.Weight = targetWeight
		end
	end

	return {
		control = ik,
		setTarget = function(newTarget: Instance?)
			if ik and ik.Parent then
				ik.Target = newTarget
			end
		end,
		setWeight = function(weight: number, blendSeconds: number?)
			if not ik or not ik.Parent then return end
			local clamped = math.clamp(weight, 0, 1)
			local dur = blendSeconds or 0.1
			if dur > 0 then
				TweenService:Create(
					ik,
					TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Weight = clamped }
				):Play()
			else
				ik.Weight = clamped
			end
		end,
		detach = function(blendOutSeconds: number?)
			if not ik or not ik.Parent then return end
			local ref = ik
			local dur = blendOutSeconds or 0.15
			if dur > 0 then
				local tw = TweenService:Create(
					ref,
					TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Weight = 0 }
				)
				tw:Play()
				task.delay(dur + 0.02, function()
					if ref.Parent then
						ref.Enabled = false
						ref:Destroy()
					end
				end)
			else
				ref.Enabled = false
				ref:Destroy()
			end
		end,
	}
end

-- Convenience helper: binds `WarpStart` root warping AND enables guardian
-- head/jaw `IKControl` look-at tracking for the duration of the lunge track.
function MotionWarp.lungeWithLook(
	track: AnimationTrack,
	rig: Model,
	target: BasePart | Model,
	warpOptions: WarpOptions?,
	ikOptions: LookIKOptions?
): WarpBinding
	local lookHandle = MotionWarp.attachLookIK(rig, target, ikOptions)
	local warpBinding = MotionWarp.bind(track, rig, target, warpOptions)

	local released = false
	local function releaseAll()
		if released then return end
		released = true
		warpBinding.disconnect()
		lookHandle.detach(0.15)
	end

	local stopConn = track.Stopped:Connect(releaseAll)

	return {
		cancel = function()
			warpBinding.cancel()
			lookHandle.setWeight(0, 0.1)
		end,
		disconnect = function()
			stopConn:Disconnect()
			releaseAll()
		end,
	}
end

return MotionWarp
