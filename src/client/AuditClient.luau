--!strict
-- Live client-side HUD & audio self-audit. Triggered by setting Workspace attribute:
--   workspace:SetAttribute("DKAudit", true)
-- Prints [AUDIT] PASS / WARN lines for AudioListener health, overlapping HUD
-- frames in PlayerGui, and giant onboarding BillboardGuis.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local AudioSpatial = require(script.Parent.AudioSpatial)

local AuditClient = {}

local localPlayer = Players.LocalPlayer

local function logAudit(ok: boolean, category: string, detail: string)
	print(string.format("[AUDIT] %-4s %-20s %s", ok and "PASS" or "WARN", category, detail))
end

local function overlapArea(aPos: Vector2, aSize: Vector2, bPos: Vector2, bSize: Vector2): number
	local x1 = math.max(aPos.X, bPos.X)
	local y1 = math.max(aPos.Y, bPos.Y)
	local x2 = math.min(aPos.X + aSize.X, bPos.X + bSize.X)
	local y2 = math.min(aPos.Y + aSize.Y, bPos.Y + bSize.Y)
	if x2 <= x1 or y2 <= y1 then return 0 end
	return (x2 - x1) * (y2 - y1)
end

function AuditClient.run(): number
	print("[AUDIT] === CLIENT HUD & AUDIO SELF-AUDIT ===")
	local warnings = 0

	-- 1. AudioListener health
	local listenerOk = AudioSpatial.isListenerActive()
	if listenerOk then
		logAudit(true, "audio-listener", "AudioListener/AudioDeviceOutput active and wired")
	else
		warnings += 1
		logAudit(false, "audio-listener", "AudioListener not active (using legacy 3D Sound fallback)")
	end

	-- 2. Check for overlapping top-level HUD frames in DK_HUD
	local pg = localPlayer:FindFirstChild("PlayerGui")
	local hud = pg and pg:FindFirstChild("DK_HUD")
	if hud then
		local root = hud:FindFirstChildOfClass("Frame")
		local checkNames = {
			DK_TopBar = true,
			DK_Rail = true,
			DK_StatsBar = true,
			DK_EventTimer = true,
			DK_LuckBanner = true,
			DK_FriendBadge = true,
			DK_RunBanner = true,
			DK_RunButtons = true,
		}
		local rects: { { name: string, pos: Vector2, size: Vector2 } } = {}
		if root then
			for _, child in root:GetChildren() do
				if child:IsA("GuiObject") and child.Visible and checkNames[child.Name] then
					local s = child.AbsoluteSize
					if s.X > 10 and s.Y > 10 then
						table.insert(rects, { name = child.Name, pos = child.AbsolutePosition, size = s })
					end
				end
			end
		end
		local overlaps = 0
		for i = 1, #rects do
			for j = i + 1, #rects do
				local a = rects[i]
				local b = rects[j]
				local area = overlapArea(a.pos, a.size, b.pos, b.size)
				if area > 16 then
					overlaps += 1
					warnings += 1
					logAudit(false, "hud-overlap", string.format("%s overlaps %s (%.0f px^2)", a.name, b.name, area))
				end
			end
		end
		if overlaps == 0 then
			logAudit(true, "hud-overlap", string.format("0 overlaps across %d visible HUD frames", #rects))
		end
	else
		warnings += 1
		logAudit(false, "hud-missing", "DK_HUD ScreenGui not found in PlayerGui")
	end

	-- 3. Check no giant onboarding BillboardGui remains in workspace
	local giantBoxes = 0
	for _, desc in Workspace:GetDescendants() do
		if desc:IsA("BillboardGui") and (string.find(desc.Name, "Onboarding", 1, true) or string.find(desc.Name, "StealFirst", 1, true)) then
			if desc.Size.X.Offset > 120 or desc.Size.Y.Offset > 40 then
				giantBoxes += 1
				warnings += 1
				logAudit(false, "onboarding-box", string.format("%s size=(%d, %d) is oversized", desc:GetFullName(), desc.Size.X.Offset, desc.Size.Y.Offset))
			end
		end
	end
	if giantBoxes == 0 then
		logAudit(true, "onboarding-box", "no oversized onboarding BillboardGui found")
	end

	-- 4. Check no permanent Divine Realm banner/button is visible during normal play
	local divineVisible = 0
	if hud then
		for _, desc in hud:GetDescendants() do
			if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and desc.Visible then
				if string.find(string.upper(desc.Text), "DIVINE REALM", 1, true) then
					local parentFrame = desc.Parent
					if parentFrame and parentFrame:IsA("GuiObject") and parentFrame.Visible then
						divineVisible += 1
						warnings += 1
						logAudit(false, "divine-hud", string.format("visible Divine Realm UI element: %s", desc:GetFullName()))
					end
				end
			end
		end
	end
	if divineVisible == 0 then
		logAudit(true, "divine-hud", "no permanent Divine Realm HUD button or banner visible")
	end

	print(string.format("[AUDIT] === CLIENT AUDIT COMPLETE (%d warnings) ===", warnings))
	return warnings
end

return AuditClient
