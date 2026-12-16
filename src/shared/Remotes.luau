--!strict
-- Single validated remote surface. Server creates the folder/event; client
-- waits for it. Keeping one event makes request logging/rate limiting simple.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

Remotes.FOLDER = "DK"
Remotes.NET = "Net"

function Remotes.getOrCreate(): Folder
	local folder = ReplicatedStorage:FindFirstChild(Remotes.FOLDER)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = Remotes.FOLDER
		folder.Parent = ReplicatedStorage
	end
	local net = folder:FindFirstChild(Remotes.NET)
	if not net then
		local event = Instance.new("RemoteEvent")
		event.Name = Remotes.NET
		event.Parent = folder
	end
	return folder :: Folder
end

function Remotes.server(): RemoteEvent
	Remotes.getOrCreate()
	return ReplicatedStorage:WaitForChild(Remotes.FOLDER):WaitForChild(Remotes.NET) :: RemoteEvent
end

function Remotes.client(): RemoteEvent
	if RunService:IsServer() then
		return Remotes.server()
	end
	return ReplicatedStorage:WaitForChild(Remotes.FOLDER, 30):WaitForChild(Remotes.NET, 30) :: RemoteEvent
end

return Remotes
