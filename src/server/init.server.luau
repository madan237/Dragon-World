--!strict
-- Dragon Kingdom bootstrap (smoke scaffold; replaced during Phase 1)
print("[DK TEST] SMOKE SERVER ONLINE")

local Players = game:GetService("Players")

Players.PlayerAdded:Connect(function(player)
	print("[DK TEST] player joined", player.Name)
end)

local part = Instance.new("Part")
part.Name = "SmokeMarker"
part.Size = Vector3.new(24, 1, 24)
part.Position = Vector3.new(0, 6, 0)
part.Anchored = true
part.Material = Enum.Material.Neon
part.Color = Color3.fromRGB(255, 170, 40)
part.Parent = workspace
