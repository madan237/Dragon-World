--!strict
-- Lightweight client effects: expanding shock rings, sparkle bursts and egg
-- drop puffs. All particles are Roblox built-ins with tuned styling.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local Net = require(ReplicatedStorage.Shared.Net)
local Sfx = require(script.Parent.Sfx)

local Effects = {}

local localPlayer = Players.LocalPlayer

local function ring(position: Vector3, color: Color3, radius: number)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(0.4, radius, radius)
	part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 0.25
	part.Parent = workspace
	local tween = game:GetService("TweenService"):Create(part, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.4, radius * 7, radius * 7),
		Transparency = 1,
	})
	tween:Play()
	Debris:AddItem(part, 1)
end

local function burst(position: Vector3, color: Color3, count: number)
	local anchor = Instance.new("Part")
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Position = position
	anchor.Parent = workspace
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.Lifetime = NumberRange.new(0.6, 1.3)
	emitter.Speed = NumberRange.new(8, 20)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.1),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Parent = anchor
	emitter:Emit(count)
	Debris:AddItem(anchor, 2)
end

function Effects.onEvent(kind: string, payload: any)
	if kind ~= Net.EV.FX or not payload then return end
	local position = payload.position
	if typeof(position) ~= "Vector3" then return end
	if payload.kind == "egg_drop" then
		Sfx.play("wobble")
	elseif payload.kind == "power" then
		Sfx.play("reward")
	end
	if payload.kind == "guardian_roar" then
		ring(position, Color3.fromRGB(255, 113, 56), 10)
		burst(position + Vector3.new(0, 8, 0), Color3.fromRGB(255, 180, 90), 24)
	elseif payload.kind == "egg_drop" then
		burst(position + Vector3.new(0, 2, 0), Color3.fromRGB(245, 196, 81), 16)
	elseif payload.kind == "power" then
		local color = Color3.fromRGB(56, 239, 210)
		if payload.powerId == "ember_dash" then color = Color3.fromRGB(255, 113, 56)
		elseif payload.powerId == "frost_snap" then color = Color3.fromRGB(169, 231, 255)
		elseif payload.powerId == "shadow_step" then color = Color3.fromRGB(177, 140, 255)
		elseif payload.powerId == "storm_call" then color = Color3.fromRGB(244, 228, 85) end
		ring(position, color, 6)
		burst(position + Vector3.new(0, 4, 0), color, 30)
	elseif payload.kind == "arena_clash" then
		-- Colosseum battle VFX: each exchange throws a coloured shock ring and
		-- spark burst across the arena floor (gold for side 1, violet for side 2).
		local color = payload.side == 1 and Color3.fromRGB(245, 196, 81) or Color3.fromRGB(177, 140, 255)
		Sfx.play("click", 0.25)
		ring(position, color, 12)
		burst(position + Vector3.new(0, 6, 0), color, 26)
		if typeof(payload.round) == "number" and payload.round % 4 == 0 then
			ring(position + Vector3.new(0, 1, 0), Color3.fromRGB(255, 255, 255), 6)
			burst(position + Vector3.new(0, 10, 0), Color3.fromRGB(255, 240, 200), 18)
		end
	end
end

return Effects
