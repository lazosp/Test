-- Erstellt (Server) bzw. findet (Client) alle RemoteEvents an einem Ort.
--   Fire        Client -> Server   (origin: Vector3, direction: Vector3)
--   Reload      Client -> Server
--   Ammo        Server -> Client   (ammo: number, reloading: boolean)
--   HitConfirm  Server -> Client   (headshot: boolean, killed: boolean)
--   Tracer      Server -> Clients  (from: Vector3, to: Vector3)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = { "Fire", "Reload", "Ammo", "HitConfirm", "Tracer" }

local folder: Instance
if RunService:IsServer() then
	folder = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
	folder.Name = "Remotes"
	for _, name in NAMES do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild("Remotes")
end

local Remotes = {}
for _, name in NAMES do
	Remotes[name] = folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
