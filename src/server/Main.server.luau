-- Einstiegspunkt des Servers (Übungsmodus):
-- Arena bauen, jeden Spieler mit einer AK in der Arena spawnen, Übungspuppen aufstellen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ArenaBuilder = require(script.Parent:WaitForChild("ArenaBuilder"))
local WeaponService = require(script.Parent:WaitForChild("WeaponService"))
local TrainingDummies = require(script.Parent:WaitForChild("TrainingDummies"))

-- Immer First Person, kein Shift-Lock (Shift ist bei uns "langsam gehen")
StarterPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
StarterPlayer.EnableMouseLockOption = false
Players.RespawnTime = Config.RespawnTime

local arena = ArenaBuilder.build()
WeaponService.init()
if arena.Center then
	TrainingDummies.spawn(arena.Center, arena.SpawnA.Position)
end

local useSpawnA = false

local function onCharacterAdded(player: Player, char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	char:WaitForChild("HumanoidRootPart")
	hum.MaxHealth = Config.MaxHealth
	hum.Health = Config.MaxHealth
	hum.UseJumpPower = false
	hum.JumpHeight = Config.Movement.JumpHeight

	task.wait() -- Roblox positioniert den Charakter erst, dann setzen wir ihn um
	for _, child in char:GetChildren() do
		if child:IsA("ForceField") then
			child:Destroy()
		end
	end
	useSpawnA = not useSpawnA
	local spawnPart = if useSpawnA then arena.SpawnA else arena.SpawnB
	char:PivotTo(spawnPart.CFrame + Vector3.new(0, 3, 0))

	WeaponService.give(player)
end

local function onPlayerAdded(player: Player)
	player.DevEnableMouseLock = false
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	player.CharacterAdded:Connect(function(char)
		onCharacterAdded(player, char)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

print("[FPS] Server gestartet (Übungsmodus)")
